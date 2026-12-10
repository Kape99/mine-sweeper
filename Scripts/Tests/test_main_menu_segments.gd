extends "res://Scripts/Tests/test_case.gd"

const MainMenu = preload("res://Scripts/GUI/main_menu.gd")
const SegmentedButton = preload("res://Scripts/GUI/Widgets/segmented_button.gd")

func run() -> void:
	var menu: MainMenu = preload("res://Scenes/Menu/MainMenu.tscn").instantiate()
	add_child(menu)

	var original_board: int = GlobalState.selected_board
	var board_seg: SegmentedButton = menu.get_node("CenterContainer/Panel/SettingsCard/SettingsVBox/BoardTypeSegmented")
	assert_eq(board_seg._buttons.size(), 3, "board type has three segments")
	assert_eq(board_seg._buttons[0].text, "Hexagon", "Hexagon is first in the visual order")
	assert_eq(board_seg._buttons[1].text, "Square", "Square is second in the visual order")
	assert_eq(board_seg._buttons[2].text, "Triangle", "Triangle is third in the visual order")

	# The visual order must not change canonical indices used by saved settings
	# and board selection: Triangle=0, Square=1, Hexagon=2.
	menu._on_board_type_selected(0)
	assert_eq(GlobalState.selected_board, 2, "Selecting first visual item still selects canonical Hexagon index")
	menu._sync_segmented_widgets()
	assert_eq(board_seg.selected_index, 0, "Canonical Hexagon selection maps back to first visual item")
	menu._on_board_type_selected(2)
	assert_eq(GlobalState.selected_board, 0, "Selecting last visual item preserves canonical Triangle index")
	GlobalState.selected_board = original_board
	menu._sync_segmented_widgets()
	assert_true(board_seg._buttons.size() > board_seg.selected_index, "selected index is valid")

	var selected_btn: Button = board_seg._buttons[board_seg.selected_index]
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var style: StyleBoxFlat = selected_btn.get_theme_stylebox(state) as StyleBoxFlat
		assert_true(style != null, "selected button has %s style override" % state)
		if style != null:
			print("  INFO: selected board %s bg = %s" % [state, str(style.bg_color)])
			assert_true(style.bg_color.get_luminance() < 0.5, "selected board %s background is dark, not white" % state)

	for color_name: String in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_disabled_color"]:
		var text_color: Color = selected_btn.get_theme_color(color_name)
		print("  INFO: selected board %s = %s" % [color_name, str(text_color)])
		assert_true(text_color.get_luminance() > 0.8, "selected board %s is light" % color_name)

	# Icon buttons use SVG textures rather than emoji glyphs missing from Anton.
	assert_true(menu._account_button.icon != null, "AccountButton has an SVG icon")
	assert_true(menu._settings_button.icon != null, "SettingsButton has an SVG icon")
	assert_true(menu._leaderboard_button.icon != null, "LeaderboardButton has an SVG icon")
	var missing_glyphs: PackedStringArray = []
	for node: Node in menu.find_children("*", "Control", true, false):
		var text: String = ""
		if node is Button:
			text = (node as Button).text
		elif node is Label:
			text = (node as Label).text
		if text.is_empty():
			continue
		var font: Font = (node as Control).get_theme_font("font")
		for i: int in text.length():
			var cp: int = text.unicode_at(i)
			if cp > 32 and not font.has_char(cp):
				missing_glyphs.append("%s:U+%04X" % [node.name, cp])
	assert_eq(missing_glyphs, PackedStringArray(), "All MainMenu text glyphs exist in the active font")

	# Custom board settings leave difficulty chips unselected and show "Custom · ...".
	var orig_rows: int = GlobalState.board_rows
	var orig_cols: int = GlobalState.board_cols
	var orig_bomb: float = GlobalState.bomb_percentage
	GlobalState.board_cols = 20
	GlobalState.board_rows = 14
	GlobalState.bomb_percentage = 0.16
	menu.on_screen_shown()
	assert_eq(menu._difficulty_segmented.selected_index, -1, "Custom dimensions leave difficulty chips unselected")
	assert_true(menu._difficulty_summary.text.begins_with("Custom · 20×14"), "Custom summary prefixes with Custom")
	GlobalState.board_rows = orig_rows
	GlobalState.board_cols = orig_cols
	GlobalState.bomb_percentage = orig_bomb

	# Streak badge reflects persisted daily streak and hides at 0.
	var orig_streak: int = Settings.daily_streak
	var orig_date: String = Settings.last_daily_win_date
	Settings.daily_streak = 0
	Settings.last_daily_win_date = ""
	menu.on_screen_shown()
	assert_false(menu._streak_badge.visible, "Streak badge is hidden when streak is 0")
	Settings.daily_streak = 3
	Settings.last_daily_win_date = Time.get_date_string_from_system(true)
	menu.on_screen_shown()
	assert_true(menu._streak_badge.visible, "Streak badge is visible when streak > 0")
	assert_eq(menu._streak_badge.text, "3-day streak", "Streak badge shows active streak count")
	Settings.daily_streak = orig_streak
	Settings.last_daily_win_date = orig_date

	# Version label comes from project config.
	assert_eq(menu._version_label.text, "v1.1", "VersionLabel reflects application/config/version")

	menu.queue_free()
