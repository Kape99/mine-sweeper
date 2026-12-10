extends "res://Scripts/Tests/test_case.gd"

const SegmentedButton = preload("res://Scripts/GUI/Widgets/segmented_button.gd")

func run() -> void:
	var seg: SegmentedButton = SegmentedButton.new()
	seg.segments = ["Solid", "Wrap"]
	add_child(seg)
	assert_eq(seg._buttons.size(), 2, "creates two buttons")
	assert_eq(seg.selected_index, 0, "default selection is 0")
	assert_eq(seg.get_selected_text(), "Solid", "selected text matches")
	seg._on_button_pressed(1)
	assert_eq(seg.selected_index, 1, "selection updates on press")
	assert_true(seg._buttons[1].button_pressed, "active button is pressed")
	assert_false(seg._buttons[0].button_pressed, "inactive button is not pressed")
	assert_true(seg._track_style != null and seg._track_style.bg_color.a > 0.9, "draws continuous rounded outer track")
	var inactive_style: StyleBoxFlat = seg._buttons[0].get_theme_stylebox("normal") as StyleBoxFlat
	var active_style: StyleBoxFlat = seg._buttons[1].get_theme_stylebox("normal") as StyleBoxFlat
	assert_eq(inactive_style.bg_color.a, 0.0, "inactive segment is transparent over the continuous track")
	assert_true(active_style.expand_margin_left < 0.0, "active pill is inset cleanly inside the track")
	assert_eq(seg.get_selected_text(), "Wrap", "selected text updates")
	seg.set_selected(-1)
	assert_eq(seg.selected_index, -1, "supports unselected (-1) state")
	assert_eq(seg.get_selected_text(), "", "unselected state has empty text")
	assert_false(seg._buttons[0].button_pressed or seg._buttons[1].button_pressed, "no button pressed when unselected")
	seg.queue_free()
