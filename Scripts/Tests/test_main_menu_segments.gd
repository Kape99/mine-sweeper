extends "res://Scripts/Tests/test_case.gd"

const MainMenu = preload("res://Scripts/GUI/main_menu.gd")

func run() -> void:
	var menu: MainMenu = preload("res://Scenes/Menu/MainMenu.tscn").instantiate()
	add_child(menu)

	var original_board: int = GlobalState.selected_board
	var board_btns: HBoxContainer = menu.get_node("CenterContainer/Panel/SettingsCard/SettingsVBox/BoardTypeButtons")
	assert_eq(board_btns.get_child_count(), 3, "board type has three buttons")
	assert_eq((board_btns.get_child(0) as Button).text, "Hexagon", "Hexagon is first in the visual order")
	assert_eq((board_btns.get_child(1) as Button).text, "Square", "Square is second in the visual order")
	assert_eq((board_btns.get_child(2) as Button).text, "Triangle", "Triangle is third in the visual order")

	# The visual order must not change canonical indices used by saved settings
	# and board selection: Triangle=0, Square=1, Hexagon=2.
	menu._on_board_type_selected(0)
	assert_eq(GlobalState.selected_board, 2, "Selecting first visual item still selects canonical Hexagon index")
	var hex_style: StyleBoxFlat = (board_btns.get_child(0) as Button).get_theme_stylebox("normal") as StyleBoxFlat
	assert_true(hex_style != null and hex_style.bg_color.get_luminance() < 0.5, "Hexagon button is highlighted when selected")

	menu._on_board_type_selected(2)
	assert_eq(GlobalState.selected_board, 0, "Selecting last visual item preserves canonical Triangle index")
	GlobalState.selected_board = original_board
	menu._sync_selection_buttons()

	var selected_idx: int = MainMenu.BOARD_TYPE_ORDER.find(GlobalState.selected_board)
	var selected_btn: Button = menu._board_type_buttons[selected_idx]
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style: StyleBoxFlat = selected_btn.get_theme_stylebox(state) as StyleBoxFlat
		assert_true(style != null, "selected button has %s style override" % state)
		if style != null:
			assert_true(style.bg_color.get_luminance() < 0.5, "selected board %s background is dark, not white" % state)

	for color_name: String in ["font_color", "font_pressed_color", "font_hover_color", "font_disabled_color"]:
		var text_color: Color = selected_btn.get_theme_color(color_name)
		assert_true(text_color.get_luminance() > 0.8, "selected board %s is light" % color_name)

	# Changing board dimensions via Settings.save_menu_state() refreshes MainMenu summary.
	var prev_cols: int = GlobalState.board_cols
	var prev_rows: int = GlobalState.board_rows
	GlobalState.board_cols = 20
	GlobalState.board_rows = 20
	Settings.save_menu_state()
	assert_true(menu._difficulty_summary.text.begins_with("20×20"), "MainMenu difficulty summary updates on Settings.save_menu_state()")
	GlobalState.board_cols = prev_cols
	GlobalState.board_rows = prev_rows
	Settings.save_menu_state()

	# Theme picker button opens ThemePicker popup and switches theme.
	assert_eq(ThemePicker.preview_colors(GlobalState.scheme).size(), 4, "Theme preview has 4 color dots")
	var screens := Control.new()
	screens.name = "ScreensContainer"
	add_child(screens)
	menu._on_theme_button_pressed()
	assert_eq(screens.get_child_count(), 1, "ThemeButton opens one ThemePicker popup")
	assert_true(screens.get_child(0) is ThemePicker, "Popup is ThemePicker")
	var picker: ThemePicker = screens.get_child(0)
	picker._on_theme_chosen("forest")
	assert_eq(GlobalState.selected_scheme, "forest", "Choosing a theme in ThemePicker updates GlobalState")
	Settings.selected_scheme = "modern"
	screens.free()

	menu.queue_free()
