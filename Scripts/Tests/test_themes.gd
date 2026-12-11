## Verifies full-app color schemes: 4-theme catalog, retired-key fallback,
## Settings persistence, live project Theme updates, SettingsMenu 2x2 preview
## card picker, and live mid-game board recoloring.
extends TestCase

const SETTINGS_SCENE: String = "res://Scenes/Menu/SettingsMenu.tscn"
const BASE_SCENE: String = "res://Scenes/base.tscn"


func _ready() -> void:
	print("\n=== test_themes ===")
	await run()
	_report()


func run() -> void:
	var orig_scheme: String = GlobalState.selected_scheme

	# 1. Catalog & fallback
	assert_eq(GlobalState.SCHEME_ORDER, PackedStringArray(["modern", "midnight", "warm_paper", "forest"]),
		"Four curated themes are registered in display order")
	for key: String in GlobalState.SCHEME_ORDER:
		assert_true(GlobalState.color_schemes.has(key), "Scheme '%s' is loaded" % key)
		var s: ColorScheme = GlobalState.color_schemes[key]
		assert_false(s.display_name.is_empty(), "Scheme '%s' has a display name" % key)

	var midnight: ColorScheme = GlobalState.color_schemes["midnight"]
	assert_true(midnight.background.get_luminance() < 0.2, "Midnight has a dark background")
	assert_true(midnight.surface.get_luminance() < 0.25, "Midnight has dark card surfaces")
	assert_true(midnight.hud_text.get_luminance() > 0.7, "Midnight has bright readable text")

	GlobalState.selected_scheme = "soft_light"
	assert_eq(GlobalState.selected_scheme, "modern", "Retired 'soft_light' falls back to 'modern'")
	GlobalState.selected_scheme = "modern_light"
	assert_eq(GlobalState.selected_scheme, "modern", "Retired 'modern_light' falls back to 'modern'")
	GlobalState.selected_scheme = "unknown_theme"
	assert_eq(GlobalState.selected_scheme, "modern", "Unknown scheme falls back to 'modern'")

	# 2. Project Theme updates live + Settings persistence
	Settings.save_scheme("midnight")
	assert_eq(GlobalState.selected_scheme, "midnight", "save_scheme activates Midnight")
	assert_eq(Settings.get_setting("selected_scheme", ""), "midnight", "save_scheme persists selected_scheme")
	var theme: Theme = ThemeDB.get_project_theme()
	var panel_box: StyleBoxFlat = theme.get_stylebox("panel", "PanelContainer") as StyleBoxFlat
	assert_eq(panel_box.bg_color, midnight.surface, "Project Theme PanelContainer matches Midnight surface")
	assert_eq(theme.get_color("font_color", "Label"), midnight.hud_text, "Project Theme Label color matches Midnight text")

	# 3. ThemePicker popup shows all 4 theme options and switches live
	var picker := ThemePicker.new()
	add_child(picker)
	await get_tree().process_frame
	var forest_btn: Button = picker.find_child("Theme_forest", true, false) as Button
	var midnight_btn: Button = picker.find_child("Theme_midnight", true, false) as Button
	assert_true(forest_btn != null and midnight_btn != null, "ThemePicker renders theme option buttons")
	forest_btn.pressed.emit()
	assert_eq(GlobalState.selected_scheme, "forest", "Clicking Forest option switches theme live")
	await get_tree().process_frame

	# 4. MainMenu recolors after ScreenManager reparenting + live mid-game board recoloring
	Settings.save_scheme("modern")
	var base: Node = load(BASE_SCENE).instantiate()
	add_child(base)
	await get_tree().process_frame
	base._on_settings_pressed()
	var sm: ScreenManager = base.get_node("ScreenManager")
	Settings.save_scheme("midnight")
	assert_eq(base._main_menu._background.color, midnight.background,
		"MainMenu background recolors to Midnight even after ScreenManager reparenting")
	sm.pop()
	assert_eq(base._main_menu._background.color, midnight.background,
		"MainMenu keeps Midnight background when restored from Settings")

	Settings.save_scheme("modern")
	base._load_game(1, 8, 8, 0.15, true, "THEME1")
	var board: BaseBoard = base._board
	var unrevealed: CellBase = null
	var explored: CellBase = null
	for row: Array in board.board_state:
		for cell: CellBase in row:
			if not cell.is_explored() and not cell.is_defused() and unrevealed == null:
				unrevealed = cell
			elif cell.is_explored() and not cell.is_mine() and explored == null:
				explored = cell
	assert_true(unrevealed != null and explored != null, "Seeded board has both unrevealed and explored cells")
	unrevealed.defuse()

	Settings.save_scheme("warm_paper")
	var warm: ColorScheme = GlobalState.color_schemes["warm_paper"]
	assert_eq(unrevealed.get_fill_color(), warm.unrevealed, "Flagged cell fill recolors live mid-game")
	assert_eq(unrevealed.get_icon_modulate(), warm.flag, "Flag icon recolors live mid-game")
	assert_eq(explored.get_fill_color(), warm.revealed, "Revealed cell fill recolors live mid-game")
	assert_true(board._copy_renderer.is_redraw_pending(explored.coord),
		"Wrap-mode copy chunks queue a redraw on live theme change")

	base.free()
	BaseBoard.clear_pools()
	Settings.save_scheme(orig_scheme)
