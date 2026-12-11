## Infinite scrolling board with toroidal (wrap-around) topology.
## A single logical board (cols × rows) of interactive cells is the source
## of truth. In wrap mode it is surrounded by a block of visual copies,
## drawn by a [BoardCopyRenderer] straight from the logical cells
## (no node per copied cell), so the camera always has buffer content
## around it. The block size is computed per axis from the viewport size
## and the camera's minimum zoom (see [method _get_tile_grid_counts]), so
## the copies cover the visible area at any zoom. When the camera drifts
## past a single board's edge, the whole
## block is shifted by one board dimension — giving seamless infinite
## scrolling without ever spawning or freeing nodes during gameplay.
class_name BaseBoard
extends Control

const REVEAL_DELAY_FACTOR: float = 0.02

const GRID_H_SEPARATION: int = 4
const GRID_V_SEPARATION: int = 4

## Minimum number of tile copies per axis surrounding (and including) the
## logical board. 3 means a 3×3 block — one ring of buffer tiles around
## the center. The actual grid is computed per axis from the viewport size
## and the camera's minimum zoom (see [method _get_tile_grid_counts]) and
## is never smaller than this.
const MIN_TILE_GRID_SIZE: int = 3

## Fraction of a single board's size that triggers a recenter.
const RECENTER_THRESHOLD: float = 0.5

## Extra padding (pixels) added around the board bounds in classic mode,
## matching CameraController's own margin so panning feels consistent.
const PAN_MARGIN: float = 100.0

## Number of interactive cells to pre-create per variant at startup.
const POOL_PREWARM: int = 200

## Preferred radius of the mine-free zone around the first tapped cell
## (1 = the 3×3 neighborhood, as in classic Minesweeper clones). Shrinks
## automatically (down to just the tapped cell) when the board is too
## small to fit the requested mines outside it.
const SAFE_ZONE_DISTANCE: int = 1

@export var cols: int = 10
@export var rows: int = 10
@export var mines: int = 10

@export var cells: Array[PackedScene]

@export_group("Reveal Animation")
## Delay (seconds) between each expanding ring during a reveal wave.
@export_range(0.0, 0.3, 0.005) var reveal_wave_delay: float = 0.075
## Maximum total duration (seconds) of a safe-cell or chord reveal wave.
@export_range(0.0, 5.0, 0.05) var max_reveal_duration: float = 1.4
## Maximum total duration (seconds) of the game-over mine reveal wave.
@export_range(0.0, 5.0, 0.05) var max_mine_reveal_duration: float = 1.8

@onready var _board_node: Node2D = $Container

signal on_defuse_changed(defuse_value: int)
signal on_game_started(mines_number: int)
signal on_game_finished(is_win: bool, time: float)
signal on_shake_requested(intensity: float, duration: float)

## Static pool of reusable interactive cells, keyed by scene path.
static var _cell_pools: Dictionary = {}

## Whether the static pools have been pre-warmed for this board's variants.
static var _pools_warmed: bool = false

## The logical board — 2D array [row][col] of the real, interactive cells.
var board_state: Array = []

## The Control holding the interactive (logical) cells, or null. Cells
## are positioned directly rather than by a GridContainer: they're all the
## same size, and a GridContainer would re-lay out every cell each time one
## is added, which made building the board in steps quadratic.
var _tile: Control = null

## Draws the wrap-mode copies around [member _tile]; null in classic mode.
var _copy_renderer: BoardCopyRenderer = null

## Lightweight pooled particle burst renderer for reveals, chords, and explosions.
var _particles: CellParticles = null

## Tile grid size (per axis, odd) the current copies were built for.
var _tile_grid_counts: Vector2i = Vector2i.ZERO

var _cell_size: Vector2 = Vector2.ZERO
var _explored: int = 0
var _defused_count: int = 0
var _is_game_started: bool = false
var _is_game_over: bool = false
var _to_be_explored: int = 0

## Reveal animations currently running. Several waves may overlap (e.g. a
## second tap during a long flood fill) and must not cancel each other.
var _active_tweens: Array[Tween] = []

## When true (default), the board is toroidal — neighbors wrap, camera
## recenter is active, and there are no camera bounds. When false, the
## board has hard edges, the camera is clamped to the board bounds, and
## neighbor lookups stop at the edge.
var _wrap_mode: bool = true
var _is_defusing: bool = false
var _seed: String = ""

## Long-press tracking for taps on wrap-mode display copies.
var _display_touch_active: bool = false
var _display_touch_start_time: int = 0
var _display_touch_position: Vector2 = Vector2.ZERO
var _display_long_press_triggered: bool = false
var _display_logical_cell: CellBase = null

## Double-tap tracking for taps on wrap-mode display copies (mirrors CellBase).
var _display_pending_tap_time: int = 0
var _display_pending_tap_position: Vector2 = Vector2.ZERO
var _display_pending_cell: CellBase = null

## Currently highlighted neighbors (from a long-press on a revealed cell).
var _highlighted_neighbors: Array[CellBase] = []

## Incremental build progress (see [method prepare] / [method build_step]):
## row-major index of the next cell to create, and how many there are.
var _build_next: int = 0
var _build_total: int = 0


func _ready() -> void:
	_measure_cell_size()
	_warm_pools()
	_particles = CellParticles.new()
	_board_node.add_child(_particles)


## Pre-creates a pool of reusable interactive cells for each cell variant.
## Called once per board instance; static flag keeps it from repeating.
func _warm_pools() -> void:
	if _pools_warmed:
		return
	_pools_warmed = true
	for scene: PackedScene in cells:
		warm_pool(scene, POOL_PREWARM)


## Static helper to pre-warm a pool for any board cell scene.
static func warm_pool(scene: PackedScene, count: int) -> void:
	if not scene or _cell_pools.has(scene.resource_path):
		return
	var pool: Array = []
	pool.resize(count)
	for i: int in count:
		pool[i] = scene.instantiate()
	_cell_pools[scene.resource_path] = pool


## Instantiates a sample cell to determine pixel dimensions.
func _measure_cell_size() -> void:
	if cells.is_empty():
		_cell_size = Vector2(40, 40)
		return
	var sample: CellBase = cells[0].instantiate()
	_board_node.add_child(sample)
	_cell_size = sample.get_combined_minimum_size()
	if _cell_size.x <= 0:
		_cell_size.x = 40
	if _cell_size.y <= 0:
		_cell_size.y = 40
	sample.free()


## Returns the spacing between one tile's origin and the next — i.e. cell
## size plus separation, repeated per column/row. Using this (rather than
## the raw cell size) for tile placement keeps the gap between the last
## cell of one board and the first cell of the next identical to the gap
## between cells within a single board.
func get_board_size() -> Vector2:
	return Vector2(
		cols * (_cell_size.x + GRID_H_SEPARATION),
		rows * (_cell_size.y + GRID_V_SEPARATION)
	)


## Size of the cells as drawn: [method get_board_size] minus the one
## trailing separation it includes. Use this to center or frame the board.
func get_content_size() -> Vector2:
	return get_board_size() - Vector2(GRID_H_SEPARATION, GRID_V_SEPARATION)


func get_board_position() -> Vector2:
	return _board_node.position if _board_node else Vector2.ZERO


## Returns the camera bounds for this board. In wrap mode the rect is
## empty (no bounds — camera recenter handles scrolling). In classic mode
## the rect covers the board with a small margin.
func get_bounds() -> Rect2:
	if _wrap_mode:
		return Rect2()
	var board_size: Vector2 = get_board_size()
	return Rect2(
		_board_node.position - Vector2(PAN_MARGIN, PAN_MARGIN),
		board_size + Vector2(PAN_MARGIN * 2.0, PAN_MARGIN * 2.0)
	)


func clear() -> void:
	_kill_active_tweens()
	if _particles:
		_particles.clear()
	_explored = 0
	_defused_count = 0
	_is_game_started = false
	_is_game_over = false
	if _copy_renderer:
		_copy_renderer.free()
		_copy_renderer = null
	if _tile:
		for cell: Node in _tile.get_children():
			if cell is CellBase:
				_release_cell(cell)
			else:
				cell.free()
		_tile.free()
		_tile = null
	board_state = []
	_build_next = 0
	_build_total = 0
	_board_node.position = Vector2.ZERO


## Starts a game. If the board was already built for these dimensions with
## [method prepare] (e.g. in the background while the menu was open), that
## build is reused; otherwise the board is built now, in one go.
func start_game(p_cols: int, p_rows: int, p_mines: int, p_wrap: bool = true, p_seed: String = "") -> void:
	if not is_prepared_for(p_cols, p_rows, p_wrap):
		prepare(p_cols, p_rows, p_wrap)
	build_step(-1)
	var requested: Vector2i = Vector2i(p_cols, p_rows)
	mines = p_mines
	if Vector2i(cols, rows) != requested:
		# Keep the requested mine density on the enlarged board.
		mines = roundi(p_mines * float(cols * rows) / float(p_cols * p_rows))
	_to_be_explored = rows * cols - mines
	_is_defusing = true
	_seed = p_seed
	# A seeded game is meant to be shared: the mine layout is deterministic
	# for a given first cell, so open the most central one right away —
	# every player gets the same guaranteed-safe start.
	if not p_seed.is_empty():
		_on_cell_open_requested(board_state[rows / 2][cols / 2])


## Updates the defuse mode during an active game.
func set_defusing(is_defusing: bool) -> void:
	_is_defusing = is_defusing


## Clears the board and sets it up for a [param p_cols] × [param p_rows]
## game without creating any cells yet; [method build_step] creates them.
func prepare(p_cols: int, p_rows: int, p_wrap: bool) -> void:
	clear()
	_wrap_mode = p_wrap
	var dims: Vector2i = _get_dimensions(p_cols, p_rows, p_wrap)
	cols = dims.x
	rows = dims.y
	_begin_build()


## Creates cells for at most [param budget_usec] microseconds (all remaining
## cells if negative). Returns true once the board is fully built.
func build_step(budget_usec: int) -> bool:
	if _tile == null:
		return false
	var start: int = Time.get_ticks_usec()
	while _build_next < _build_total:
		_add_cell(_build_next)
		_build_next += 1
		# Checking the clock every few cells keeps its cost negligible.
		if budget_usec >= 0 and _build_next % 4 == 0 and Time.get_ticks_usec() - start >= budget_usec:
			return false
	if not _wrap_mode:
		return true
	if _copy_renderer == null:
		# Built in one go: draw every copy right away. Built in steps: let
		# the copies appear a few chunks per frame (their first draw is the
		# single most expensive part of the build).
		_add_copy_renderer(budget_usec >= 0)
	var remaining: int = budget_usec - (Time.get_ticks_usec() - start) if budget_usec >= 0 else -1
	return _copy_renderer.show_step(maxi(remaining, 0) if budget_usec >= 0 else -1)


## True once every cell exists (and, in wrap mode, every copy is shown).
func is_built() -> bool:
	if _tile == null or _build_next < _build_total:
		return false
	return not _wrap_mode or (_copy_renderer != null and _copy_renderer.is_fully_shown())


## True if this board was prepared for exactly these settings and no game
## has been played on it yet, so [method start_game] can reuse it.
func is_prepared_for(p_cols: int, p_rows: int, p_wrap: bool) -> bool:
	return (
		_tile != null
		and not _is_game_started
		and not _is_game_over
		and p_wrap == _wrap_mode
		and _get_dimensions(p_cols, p_rows, p_wrap) == Vector2i(cols, rows)
	)


## Actual board dimensions for the requested ones (wrap mode may round up).
func _get_dimensions(p_cols: int, p_rows: int, p_wrap: bool) -> Vector2i:
	var requested: Vector2i = Vector2i(p_cols, p_rows)
	return _wrap_safe_dimensions(requested) if p_wrap else requested


## In wrap mode each dimension must be a multiple of this so the cell
## parity pattern (hex row stagger, triangle up/down) stays consistent
## across the seam — otherwise the neighbor relation becomes asymmetric
## there and the displayed numbers stop matching the flood fill / chord
## logic. Override in subclasses whose topology depends on parity.
func _get_wrap_dimension_multiple() -> Vector2i:
	return Vector2i.ONE


## Rounds [param dims] up to the nearest valid wrap-mode size.
func _wrap_safe_dimensions(dims: Vector2i) -> Vector2i:
	var m: Vector2i = _get_wrap_dimension_multiple()
	return Vector2i(ceili(dims.x / float(m.x)) * m.x, ceili(dims.y / float(m.y)) * m.y)


## Rebuilds the board (same dimensions) for a new game, in one go.
func reset() -> void:
	prepare(cols, rows, _wrap_mode)
	build_step(-1)


func _connect_signals(cell: CellBase) -> void:
	if not cell.cell_pressed.is_connected(_on_cell_pressed):
		cell.cell_pressed.connect(_on_cell_pressed)
	if not cell.cell_open_requested.is_connected(_on_cell_open_requested):
		cell.cell_open_requested.connect(_on_cell_open_requested)
	if not cell.cell_explored.is_connected(_handle_explored):
		cell.cell_explored.connect(_handle_explored)
	if not cell.cell_defused.is_connected(_handle_defuse):
		cell.cell_defused.connect(_handle_defuse)
	if not cell.cell_exploded.is_connected(_handle_explosion):
		cell.cell_exploded.connect(_handle_explosion)
	if not cell.cell_highlight_requested.is_connected(_on_cell_highlight_requested):
		cell.cell_highlight_requested.connect(_on_cell_highlight_requested)
	if not cell.cell_highlight_cleared.is_connected(_clear_neighbor_highlight):
		cell.cell_highlight_cleared.connect(_clear_neighbor_highlight)


## Pulls a reusable cell from the static pool, or instantiates a new one.
func _acquire_cell(p_idx: int) -> CellBase:
	var scene: PackedScene = cells[p_idx]
	var pool: Array = _cell_pools.get(scene.resource_path, [])
	if not pool.is_empty():
		return pool.pop_back()
	return scene.instantiate()


## Returns an interactive cell to the static pool for reuse.
func _release_cell(cell: CellBase) -> void:
	if cell.cell_pressed.is_connected(_on_cell_pressed):
		cell.cell_pressed.disconnect(_on_cell_pressed)
	if cell.cell_open_requested.is_connected(_on_cell_open_requested):
		cell.cell_open_requested.disconnect(_on_cell_open_requested)
	if cell.cell_explored.is_connected(_handle_explored):
		cell.cell_explored.disconnect(_handle_explored)
	if cell.cell_defused.is_connected(_handle_defuse):
		cell.cell_defused.disconnect(_handle_defuse)
	if cell.cell_exploded.is_connected(_handle_explosion):
		cell.cell_exploded.disconnect(_handle_explosion)
	if cell.cell_highlight_requested.is_connected(_on_cell_highlight_requested):
		cell.cell_highlight_requested.disconnect(_on_cell_highlight_requested)
	if cell.cell_highlight_cleared.is_connected(_clear_neighbor_highlight):
		cell.cell_highlight_cleared.disconnect(_clear_neighbor_highlight)
	var parent: Node = cell.get_parent()
	if parent:
		parent.remove_child(cell)
	cell.reset_state()
	var pool: Array = _cell_pools.get(cell.scene_file_path, [])
	pool.append(cell)
	_cell_pools[cell.scene_file_path] = pool


## Frees every pooled cell. Useful for tests that would otherwise leak
## CanvasItem RIDs held by off-tree pooled nodes.
static func clear_pools() -> void:
	for pool: Array in _cell_pools.values():
		for cell: CellBase in pool:
			cell.free()
	_cell_pools.clear()
	_pools_warmed = false


## Creates the (empty) interactive tile. Cells are then added by
## [method _add_cell], all at once or spread over frames.
func _begin_build() -> void:
	_tile = Control.new()
	_tile.mouse_filter = Control.MOUSE_FILTER_PASS
	_tile.size = get_content_size()
	_board_node.add_child(_tile)
	board_state = []
	_build_next = 0
	_build_total = cols * rows


## Creates the cell at row-major [param index]. Cells are created in order,
## so a new row starts exactly when its first cell is added.
func _add_cell(index: int) -> void:
	var col: int = index % cols
	var row: int = index / cols
	if col == 0:
		board_state.append([])
	var cell_instance: CellBase = _acquire_cell(_get_cell_type_idx(col, row))
	# Same layout a GridContainer would produce: a uniform grid of
	# cell size + separation.
	cell_instance.position = Vector2(
		col * (_cell_size.x + GRID_H_SEPARATION),
		row * (_cell_size.y + GRID_V_SEPARATION)
	)
	cell_instance.size = _cell_size
	_tile.add_child(cell_instance)
	cell_instance.coord = Vector2i(col, row)
	_connect_signals(cell_instance)
	board_state[row].append(cell_instance)


## Adds the renderer that draws the copies around the tile (wrap mode).
## Only done once every cell exists, since it draws from all of them.
func _add_copy_renderer(hidden: bool) -> void:
	_tile_grid_counts = _get_tile_grid_counts()
	_create_copy_renderer(_get_copy_offsets(_tile_grid_counts), hidden)
	if not get_viewport().size_changed.is_connected(_on_viewport_size_changed):
		get_viewport().size_changed.connect(_on_viewport_size_changed)


func _create_copy_renderer(offsets: Array[Vector2], hidden: bool) -> void:
	_copy_renderer = BoardCopyRenderer.new()
	_board_node.add_child(_copy_renderer)
	# First child, so the copies draw beneath the interactive tile.
	_board_node.move_child(_copy_renderer, 0)
	_copy_renderer.setup(self, offsets, hidden)


## Tiles needed per axis (odd, ≥ [constant MIN_TILE_GRID_SIZE]) so the copy
## block covers the whole viewport at any zoom, plus the recenter drift.
## Worst case is the camera's minimum zoom (largest visible world rect).
## Between recenters the camera may drift up to [constant RECENTER_THRESHOLD]
## × board from the block's center, so the block must extend half the view
## plus half a board from its center on every side: n/2 × board ≥ view/2 +
## board/2, i.e. n ≥ 1 + view/board.
func _get_tile_grid_counts() -> Vector2i:
	var board_size: Vector2 = get_board_size()
	var view: Vector2 = get_viewport().get_visible_rect().size / CameraController.MIN_ZOOM
	return Vector2i(
		_odd(maxi(MIN_TILE_GRID_SIZE, ceili(1.0 + view.x / board_size.x))),
		_odd(maxi(MIN_TILE_GRID_SIZE, ceili(1.0 + view.y / board_size.y)))
	)


## Smallest odd integer ≥ [param n].
static func _odd(n: int) -> int:
	return n if n % 2 == 1 else n + 1


## The copy grid is sized for the viewport: if the viewport grew enough to
## need a larger grid, rebuild the copies. A shrink needs no rebuild —
## extra copies are harmless (viewport culling skips the off-screen ones).
func _on_viewport_size_changed() -> void:
	if _copy_renderer == null:
		return
	var needed: Vector2i = _get_tile_grid_counts()
	if needed.x <= _tile_grid_counts.x and needed.y <= _tile_grid_counts.y:
		return
	_copy_renderer.free()
	_tile_grid_counts = needed
	_create_copy_renderer(_get_copy_offsets(needed), false)


## Offsets of the copies around the logical tile, in board-node space.
## [param counts] is the odd per-axis tile count (including the center).
func _get_copy_offsets(counts: Vector2i) -> Array[Vector2]:
	var board_size: Vector2 = get_board_size()
	var half: Vector2i = counts / 2
	var offsets: Array[Vector2] = []
	for dy: int in range(-half.y, half.y + 1):
		for dx: int in range(-half.x, half.x + 1):
			if dx != 0 or dy != 0:
				offsets.append(Vector2(dx * board_size.x, dy * board_size.y))
	return offsets


## Returns the index into the `cells` array for a given (col, row).
## Override in subclasses that use multiple cell types. Copies reuse the
## logical cell's variant, which is consistent across seams because wrap
## mode enforces even dimensions where the pattern depends on parity
## (see [method _get_wrap_dimension_multiple]).
func _get_cell_type_idx(_col: int, _row: int) -> int:
	return 0


## Maps any clicked cell (copy or the real one) back to the logical cell.
func _get_center_cell(cell: CellBase) -> CellBase:
	if board_state.is_empty():
		return cell
	return board_state[cell.coord.y][cell.coord.x]


func _process(_delta: float) -> void:
	if not _display_touch_active or _display_long_press_triggered:
		return
	var elapsed: int = Time.get_ticks_msec() - _display_touch_start_time
	if elapsed <= Settings.long_press_threshold_ms:
		return
	_display_long_press_triggered = true
	_display_pending_cell = null
	if _display_logical_cell and _display_logical_cell.is_explored() and _display_logical_cell.nearby > 0:
		_highlight_neighbors(_display_logical_cell)


## Handles taps and long-presses on non-center display tiles.
func _unhandled_input(event: InputEvent) -> void:
	if not _wrap_mode or _copy_renderer == null or board_state.is_empty():
		return

	var is_press: bool = (
		(event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed)
		or (event is InputEventScreenTouch and event.pressed)
	)
	var is_release: bool = (
		(event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed)
		or (event is InputEventScreenTouch and not event.pressed)
	)

	if is_press:
		var cell: CellBase = _find_display_logical_cell(event.position)
		if cell:
			_display_touch_active = true
			_display_touch_start_time = Time.get_ticks_msec()
			_display_touch_position = event.position
			_display_long_press_triggered = false
			_display_logical_cell = cell
		return

	if is_release and _display_touch_active:
		_display_touch_active = false
		var cell: CellBase = _display_logical_cell
		_display_logical_cell = null
		var had_long_press: bool = _display_long_press_triggered
		_display_long_press_triggered = false
		_clear_neighbor_highlight()
		if had_long_press:
			if cell and not cell.is_explored() and _display_touch_position.distance_to(event.position) < Settings.tap_threshold:
				cell.defuse()
			return
		if cell and _display_touch_position.distance_to(event.position) < Settings.tap_threshold:
			_on_display_tap(cell, event.position)


## Same tap rules as [method CellBase._on_area_2d_input_event], for taps on
## wrap-mode display copies: a double tap always opens; a single tap goes to
## [method _on_cell_pressed], which decides what it does.
func _on_display_tap(cell: CellBase, pos: Vector2) -> void:
	var now: int = Time.get_ticks_msec()
	var is_double_tap: bool = (
		_display_pending_cell == cell
		and now - _display_pending_tap_time <= Settings.double_tap_window_ms
		and _display_pending_tap_position.distance_to(pos) < Settings.tap_threshold
	)
	if is_double_tap:
		_display_pending_cell = null
		_on_cell_open_requested(cell)
		return
	_display_pending_cell = cell
	_display_pending_tap_time = now
	_display_pending_tap_position = pos
	_on_cell_pressed(cell, cell.nearby)


## Finds the logical cell under a position on a non-center display tile.
## Hit-tests the cells' real tap shapes rather than their layout rects:
## hex and triangle shapes are offset from the rect (the hex stagger is
## baked into the cell scenes) and overlap their neighbors, so a plain
## grid lookup picks the wrong cell. Candidates come from every tile,
## including the center one, because shapes spill across tile seams; if
## the best hit is on the center tile, its own Area2D handles the tap.
func _find_display_logical_cell(global_pos: Vector2) -> CellBase:
	var canvas_pos: Vector2 = get_viewport().canvas_transform.affine_inverse() * global_pos
	var board_origin: Vector2 = _board_node.global_position
	var cell_step: Vector2 = Vector2(
		_cell_size.x + GRID_H_SEPARATION,
		_cell_size.y + GRID_V_SEPARATION
	)

	var best_cell: CellBase = null
	var best_offset: Vector2 = Vector2.ZERO
	var best_distance: float = INF
	var tile_offsets: Array[Vector2] = [Vector2.ZERO]
	tile_offsets.append_array(_copy_renderer.get_offsets())
	for offset: Vector2 in tile_offsets:
		var local_pos: Vector2 = canvas_pos - (board_origin + offset)
		var col: int = floori(local_pos.x / cell_step.x)
		var row: int = floori(local_pos.y / cell_step.y)
		for r: int in range(maxi(row - 1, 0), mini(row + 2, rows)):
			for c: int in range(maxi(col - 1, 0), mini(col + 2, cols)):
				var cell: CellBase = board_state[r][c]
				var distance: float = cell.get_tap_distance(local_pos - cell.position)
				if distance >= 0.0 and distance < best_distance:
					best_cell = cell
					best_offset = offset
					best_distance = distance
	if best_offset == Vector2.ZERO:
		return null
	return best_cell


## Called every frame from the main controller with the camera's current
## offset. The camera itself is never touched here — instead [member
## _board_node] (and its whole tile block) is snapped by exactly one board
## dimension once the camera drifts too far from the block's center.
## Because the surrounding tiles are visual mirrors of the center board,
## snapping the block by a full board size leaves an identical-looking tile
## under the camera, so the jump is imperceptible — giving the illusion of
## infinite scrolling.
func recenter_if_needed(camera_offset: Vector2) -> void:
	if not _wrap_mode or _tile == null or not _is_game_started:
		return

	var board_size: Vector2 = get_board_size()
	if board_size.x <= 0 or board_size.y <= 0:
		return

	# Center of the tile block, in the same space as camera_offset.
	var center: Vector2 = _board_node.position + board_size / 2.0
	var delta: Vector2 = camera_offset - center
	var threshold: Vector2 = board_size * RECENTER_THRESHOLD

	if delta.x > threshold.x:
		_board_node.position.x += board_size.x
	elif delta.x < -threshold.x:
		_board_node.position.x -= board_size.x

	if delta.y > threshold.y:
		_board_node.position.y += board_size.y
	elif delta.y < -threshold.y:
		_board_node.position.y -= board_size.y


## Redraws every copy of [param source] (wrap mode only). Copies read the
## cell's current visuals when drawn, so this only schedules the redraw.
func _sync_display_to_copies(source: CellBase) -> void:
	if _copy_renderer:
		_copy_renderer.mark_dirty(source.coord)


## Recolors every cell and copy chunk from the active [ColorScheme] without
## disrupting an active game.
func reapply_theme() -> void:
	for row: Array in board_state:
		for cell: CellBase in row:
			cell.reapply_theme()
	for neighbor: CellBase in _highlighted_neighbors:
		if is_instance_valid(neighbor):
			neighbor.set_neighbor_highlight(true)
	if _copy_renderer:
		_copy_renderer.mark_all_dirty()


## Highlights the neighbors of [param cell] and all their display copies.
func _highlight_neighbors(cell: CellBase) -> void:
	_clear_neighbor_highlight()
	for neighbor: CellBase in _get_nearby_cells(cell).keys():
		if neighbor.is_explored():
			continue
		neighbor.set_neighbor_highlight(true)
		_highlighted_neighbors.append(neighbor)
		_sync_display_to_copies(neighbor)


## Clears any active neighbor highlight.
func _clear_neighbor_highlight() -> void:
	for neighbor: CellBase in _highlighted_neighbors:
		if not is_instance_valid(neighbor):
			continue
		neighbor.set_neighbor_highlight(false)
		_sync_display_to_copies(neighbor)
	_highlighted_neighbors.clear()


func _on_cell_highlight_requested(cell: CellBase) -> void:
	_highlight_neighbors(_get_center_cell(cell))


func _handle_explored(_cell: CellBase) -> void:
	_explored += 1
	_sync_display_to_copies(_cell)
	if _to_be_explored == _explored:
		_reveal_wrong_defuses()
		on_game_finished.emit(true, 0)


func _handle_defuse(_cell: CellBase, is_defused: bool) -> void:
	if is_defused:
		_defused_count += 1
	else:
		_defused_count -= 1
	_sync_display_to_copies(_cell)
	on_defuse_changed.emit(_defused_count)


func _handle_explosion(_cell: CellBase) -> void:
	if not _is_game_over:
		_is_game_over = true
		_reveal_wrong_defuses()
		_emit_cell_particles(_cell, GlobalState.scheme.danger, 18, 170.0, 4.5)
		_emit_cell_particles(_cell, GlobalState.scheme.highlight, 10, 120.0, 3.0)
		on_shake_requested.emit(GlobalState.scheme.shake_intensity, 0.30)
		on_game_finished.emit(false, 0.0)
		_reveal_mines_from(_cell)
		_sync_display_to_copies(_cell)


func _emit_cell_particles(cell: CellBase, color: Color, count: int, speed: float = 110.0, size: float = 3.5) -> void:
	if _particles == null or not is_instance_valid(cell):
		return
	_particles.burst(cell.position + _cell_size / 2.0, color, count, speed, size)



func _kill_active_tweens() -> void:
	for tween: Tween in _active_tweens:
		if tween.is_valid():
			tween.kill()
	_active_tweens.clear()


## Starts a new reveal animation alongside any that are still running.
## Overlapping waves are safe: [method CellBase.explore] is a no-op on a
## cell that's already explored or flagged.
func _create_reveal_tween() -> Tween:
	var still_running: Array[Tween] = []
	for tween: Tween in _active_tweens:
		if tween.is_valid():
			still_running.append(tween)
	_active_tweens = still_running
	var new_tween: Tween = create_tween()
	_active_tweens.append(new_tween)
	return new_tween


## Number of correctly flagged mines (flags on safe cells don't count).
func count_defused_mines() -> int:
	var count: int = 0
	for row: int in rows:
		for col: int in cols:
			var cell: CellBase = board_state[row][col]
			if cell.is_defused() and cell.is_mine():
				count += 1
	return count


## At game over (win or loss), highlights every flagged cell that held
## no mine, so the player sees which of their flags were mistakes.
func _reveal_wrong_defuses() -> void:
	for row: int in rows:
		for col: int in cols:
			var cell: CellBase = board_state[row][col]
			if cell.is_defused() and not cell.is_mine():
				cell.mark_wrongly_defused()
				_sync_display_to_copies(cell)


## Animates [param waves] of cells one ring per step, capping total duration
## to [param max_duration] and sampling at most 2 particle bursts per wave so
## large 50×50 cascades stay smooth.
func _animate_reveal_waves(waves: Array, max_duration: float, sync_copies: bool = false) -> void:
	if waves.is_empty():
		return
	var step_delay: float = minf(reveal_wave_delay, max_duration / float(waves.size()))
	var tween: Tween = _create_reveal_tween()
	for wave: Array in waves:
		var batch: Array = wave
		tween.tween_callback(
			func() -> void:
				var particle_budget: int = 2
				for reveal_cell: CellBase in batch:
					if is_instance_valid(reveal_cell):
						reveal_cell.explore()
						if sync_copies:
							_sync_display_to_copies(reveal_cell)
						if particle_budget > 0:
							particle_budget -= 1
							var col: Color = GlobalState.scheme.danger if sync_copies else GlobalState.scheme.unrevealed
							_emit_cell_particles(reveal_cell, col, 4, 85.0, 2.8)
		).set_delay(step_delay)


func _reveal_mines_from(origin: CellBase) -> void:
	var origin_coord: Vector2i = origin.coord
	var buckets: Dictionary = {}
	for row: int in rows:
		var board_row: Array = board_state[row]
		for col: int in cols:
			var cel: CellBase = board_row[col]
			if cel.is_mine() and not cel.is_explored():
				var dist: int = int(cel.coord.distance_to(origin_coord))
				if not buckets.has(dist):
					buckets[dist] = []
				buckets[dist].append(cel)
	if buckets.is_empty():
		return
	var distances: Array = buckets.keys()
	distances.sort()
	var waves: Array = []
	for dist: int in distances:
		waves.append(buckets[dist])
	# Game over: stop any pending reveal waves before showing the mines.
	_kill_active_tweens()
	_animate_reveal_waves(waves, max_mine_reveal_duration, true)


func _first_move(starting_cell: CellBase) -> void:
	_is_game_started = true
	_place_mines(starting_cell, _seed)
	on_game_started.emit(mines)


func _on_cell_pressed(cell: CellBase, _p_nearby: int) -> void:
	# A board being built in the background is paused (see base.gd); it
	# must never start a game from a stray tap.
	if _is_game_over or not can_process():
		return
	# The first tap (single, or the first half of a double) always opens and
	# starts the game, whatever the mode.
	if not _is_game_started:
		_on_cell_open_requested(cell)
		return
	var logical_cell: CellBase = _get_center_cell(cell)
	if _is_defusing:
		if logical_cell.is_explored() and logical_cell.nearby > 0:
			_chord_reveal(logical_cell)
		else:
			logical_cell.defuse()
	else:
		# Normal mode: a single tap opens. A double tap also opens (and
		# works in any mode) via [method _on_cell_open_requested].
		_open_cell(logical_cell)


## Double tap: always opens the cell, in any mode. A flag is removed first —
## including the one the first tap of the pair just placed in defuse mode.
func _on_cell_open_requested(cell: CellBase) -> void:
	if _is_game_over or not can_process():
		return
	var logical_cell: CellBase = _get_center_cell(cell)
	if logical_cell.is_defused():
		logical_cell.defuse()
	_open_cell(logical_cell)


## Explores [param logical_cell], or chord-reveals it if it's a revealed number.
## Already-open blank cells are a no-op (e.g. the second half of a double tap
## whose first tap started the game).
func _open_cell(logical_cell: CellBase) -> void:
	if logical_cell.is_explored():
		if logical_cell.nearby > 0:
			_chord_reveal(logical_cell)
		return
	if not _is_game_started:
		_first_move(logical_cell)
	logical_cell.explore()
	if logical_cell.nearby == 0:
		_explore_nearby(logical_cell)


## Chord reveal: if number of defused neighbors equals cell's nearby count,
## reveal all remaining un-explored, un-defused neighbors, including any
## zero-cascade cells reachable from them. The whole set is animated in
## expanding waves so nested tweens cannot kill each other.
func _chord_reveal(cell: CellBase) -> void:
	var defused: int = 0
	var seeds: Array[CellBase] = []
	for neighbor: CellBase in _get_nearby_cells(cell).keys():
		if neighbor.is_defused():
			defused += 1
		elif not neighbor.is_explored():
			seeds.append(neighbor)
	if defused != cell.nearby or seeds.is_empty():
		return

	var visited: Dictionary = {}
	for s: CellBase in seeds:
		visited[s] = true
	var waves: Array = [seeds]
	var current_wave: Array[CellBase] = seeds
	var total_cells: int = seeds.size()

	while not current_wave.is_empty():
		var next_wave: Array[CellBase] = []
		for current: CellBase in current_wave:
			if current.nearby != 0:
				continue
			for n: CellBase in _get_nearby_cells(current).keys():
				if visited.has(n) or n.is_explored() or n.is_defused():
					continue
				visited[n] = true
				next_wave.append(n)
		if not next_wave.is_empty():
			waves.append(next_wave)
			total_cells += next_wave.size()
		current_wave = next_wave

	_emit_cell_particles(cell, GlobalState.scheme.highlight, 10, 120.0, 3.2)
	if total_cells >= 6:
		on_shake_requested.emit(GlobalState.scheme.shake_intensity * 0.25, 0.14)
	_animate_reveal_waves(waves, max_reveal_duration)


func _explore_nearby(cell: CellBase) -> void:
	var visited: Dictionary = {cell: true}
	var current_wave: Array[CellBase] = [cell]
	var waves: Array = []

	while not current_wave.is_empty():
		var next_wave: Array[CellBase] = []
		var reveal_wave: Array[CellBase] = []
		for current: CellBase in current_wave:
			for neighbor: CellBase in _get_nearby_cells(current).keys():
				if visited.has(neighbor) or neighbor.is_explored() or neighbor.is_defused():
					continue
				visited[neighbor] = true
				reveal_wave.append(neighbor)
				if neighbor.nearby == 0:
					next_wave.append(neighbor)
		if not reveal_wave.is_empty():
			waves.append(reveal_wave)
		current_wave = next_wave

	_animate_reveal_waves(waves, max_reveal_duration)


func _place_mines(cell: CellBase, seed: String) -> void:
	var valid_indices: Array[int] = _get_mine_candidates(cell)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var seed_value: int = absi(seed.hash()) if not seed.is_empty() else 0
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	# Fisher-Yates shuffle with seeded RNG for repeatable layouts
	for i: int in range(valid_indices.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = valid_indices[i]
		valid_indices[i] = valid_indices[j]
		valid_indices[j] = tmp

	# The mine count and win target must reflect what was actually placed,
	# otherwise the HUD lies and the win check fires at the wrong time.
	mines = mini(mines, valid_indices.size())
	_to_be_explored = rows * cols - mines
	for i: int in mines:
		var idx: int = valid_indices[i]
		var mine_cell: CellBase = board_state[idx / cols][idx % cols]
		mine_cell.mark_as_mine()
		for neighbor: CellBase in _get_nearby_cells(mine_cell):
			neighbor.increment_nearby()


## Returns row-major indices of cells that may hold a mine. Uses the
## largest safe zone around [param first_cell] (up to [constant
## SAFE_ZONE_DISTANCE]) that still leaves room for every requested mine;
## on tiny or dense boards it shrinks down to excluding only the tapped cell.
func _get_mine_candidates(first_cell: CellBase) -> Array[int]:
	var candidates: Array[int] = []
	for distance: int in range(SAFE_ZONE_DISTANCE, -1, -1):
		var excluded: Dictionary = _get_nearby_cells(first_cell, distance) if distance > 0 else {}
		excluded[first_cell] = true
		candidates.clear()
		for i: int in cols * rows:
			if not excluded.has(board_state[i / cols][i % cols]):
				candidates.append(i)
		if candidates.size() >= mines:
			break
	return candidates


func _get_nearby_cells(_cell: CellBase, _distance: int = 1) -> Dictionary:
	return {}
