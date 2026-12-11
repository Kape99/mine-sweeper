## Verifies theme-driven cell geometry (procedural corner rounding & borders),
## capped CellParticles bursts, CameraController screen shake decay, and the
## Settings.effects_enabled gate.
extends TestCase


func _ready() -> void:
	print("\n=== test_theme_effects ===")
	await run()
	_report()


func run() -> void:
	var prev_scheme: String = GlobalState.selected_scheme
	var prev_effects: bool = Settings.effects_enabled

	# 1. Procedural polygon rounding
	var square := PackedVector2Array([
		Vector2(20, -20), Vector2(-20, -20), Vector2(-20, 20), Vector2(20, 20),
	])
	assert_eq(CellBase.round_polygon(square, 0.0).size(), 4, "Radius 0 keeps original vertex count")
	var rounded: PackedVector2Array = CellBase.round_polygon(square, 4.0, 3)
	assert_eq(rounded.size(), 16, "Radius > 0 rounds all 4 corners into 16 vertices")

	# 2. Distinct theme personalities across registered schemes
	var radii: Dictionary = {}
	for key: String in GlobalState.SCHEME_ORDER:
		var s: ColorScheme = GlobalState.color_schemes[key]
		assert_gt(s.corner_radius, 0.0, "Theme '%s' has positive corner_radius" % key)
		radii[s.corner_radius] = true
	assert_gt(radii.size(), 1, "Themes use distinct corner radii")
	assert_gt((GlobalState.color_schemes["midnight"] as ColorScheme).cell_border_width, 0.0,
		"Midnight theme defines a cell border")

	# 3. Settings.effects_enabled gates particles and camera shake
	assert_true(Settings.effects_enabled, "Visual effects are enabled by default")
	var particles := CellParticles.new()
	add_child(particles)
	Settings.effects_enabled = false
	particles.burst(Vector2.ZERO, Color.WHITE, 10)
	assert_eq(particles.active_count(), 0, "Particles are skipped when effects_enabled is false")

	Settings.effects_enabled = true
	particles.burst(Vector2.ZERO, Color.WHITE, 200)
	assert_eq(particles.active_count(), CellParticles.MAX_PARTICLES,
		"Particle count is capped at MAX_PARTICLES")
	particles.clear()
	assert_eq(particles.active_count(), 0, "clear() removes all active particles")
	particles.free()

	# 4. CameraController screen shake decays cleanly without changing offset
	var cam := CameraController.new()
	add_child(cam)
	cam.offset = Vector2(120, 80)
	Settings.effects_enabled = false
	cam.shake(12.0, 0.1)
	assert_eq(cam._shake_strength, 0.0, "Camera shake is skipped when effects_enabled is false")

	Settings.effects_enabled = true
	cam.shake(12.0, 0.1)
	assert_gt(cam._shake_strength, 0.0, "Camera shake activates when effects_enabled is true")
	cam._process(0.05)
	assert_eq(cam.offset, Vector2(120, 80), "Camera shake never modifies camera.offset")
	cam._process(0.1)
	assert_eq(cam._shake_strength, 0.0, "Camera shake decays to 0")
	assert_eq(cam.position, Vector2.ZERO, "Camera position returns to Vector2.ZERO after shake")
	cam.free()

	# 5. Live theme change updates cell rounded polygon and clears BoardCopyRenderer layouts
	var board: BaseBoard = load("res://Scenes/Board/square_board.tscn").instantiate()
	add_child(board)
	board.start_game(4, 4, 2, true)
	await get_tree().process_frame
	var cell: CellBase = board.board_state[0][0]
	var modern_poly: PackedVector2Array = cell._cell_triangle.polygon.duplicate()
	GlobalState.selected_scheme = "forest"
	board.reapply_theme()
	assert_true(board._copy_renderer._layouts.is_empty(),
		"reapply_theme() clears BoardCopyRenderer layout cache")
	await get_tree().process_frame
	assert_true(cell._cell_triangle.polygon != modern_poly,
		"Switching to Forest updates cell polygon rounding live")
	board.free()
	BaseBoard.clear_pools()

	# 6. Bottom ThemeButton on MainMenu opens ThemePicker popup and switches theme
	var screens := Control.new()
	screens.name = "ScreensContainer"
	add_child(screens)
	var menu: MainMenu = load("res://Scenes/Menu/MainMenu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame
	menu._on_theme_button_pressed()
	assert_eq(screens.get_child_count(), 1, "MainMenu ThemeButton opens one ThemePicker popup")
	assert_true(screens.get_child(0) is ThemePicker, "Opened popup is ThemePicker")
	(screens.get_child(0) as ThemePicker)._on_theme_chosen("midnight")
	assert_eq(GlobalState.selected_scheme, "midnight", "ThemePicker selection updates GlobalState")
	menu.free()
	screens.free()

	# Restore original state
	Settings.effects_enabled = prev_effects
	GlobalState.selected_scheme = prev_scheme
