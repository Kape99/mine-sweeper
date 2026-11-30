extends "res://Scripts/Tests/test_case.gd"

const MainMenu = preload("res://Scripts/GUI/main_menu.gd")
const SegmentedButton = preload("res://Scripts/GUI/Widgets/segmented_button.gd")

func run() -> void:
	var menu: MainMenu = preload("res://Scenes/Menu/MainMenu.tscn").instantiate()
	add_child(menu)

	var board_seg: SegmentedButton = menu.get_node("CenterContainer/Panel/SettingsCard/SettingsVBox/BoardTypeSegmented")
	assert_eq(board_seg._buttons.size(), 3, "board type has three segments")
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

	menu.queue_free()
