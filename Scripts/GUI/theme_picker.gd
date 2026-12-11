class_name ThemePicker
extends Control

## Popup overlay for choosing a board/menu color scheme, showing a 4-dot color
## preview for every option. Opened from the bottom theme button on MainMenu.

const THEME_OPTIONS: Array[Dictionary] = [
	{"key": "modern", "label": "Modern"},
	{"key": "midnight", "label": "Midnight"},
	{"key": "forest", "label": "Forest"},
	{"key": "warm_paper", "label": "Warm Paper"},
	{"key": "soft_light", "label": "Soft Light"},
]

var _panel: PanelContainer


## Returns 4 representative preview colors for [param scheme].
static func preview_colors(scheme: ColorScheme) -> Array[Color]:
	return [scheme.background, scheme.unrevealed, scheme.number_light, scheme.primary]


## Human-readable label for a scheme key in [constant THEME_OPTIONS].
static func label_for_key(key: String) -> String:
	for opt: Dictionary in THEME_OPTIONS:
		if opt.key == key:
			return opt.label
	return key.capitalize()


## Builds a non-interactive row of circular color swatch dots.
static func make_dots_row(colors: Array[Color], dot_size: int = 14) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var radius: int = ceili(dot_size / 2.0)
	for color: Color in colors:
		var dot: Panel = Panel.new()
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.custom_minimum_size = Vector2(dot_size, dot_size)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = color
		style.set_corner_radius_all(radius)
		style.set_border_width_all(1)
		style.border_color = Color(0.08, 0.12, 0.2, 0.22)
		dot.add_theme_stylebox_override("panel", style)
		row.add_child(dot)
	return row


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg: ColorRect = ColorRect.new()
	bg.name = "Background"
	bg.color = Color(0, 0, 0, 0.55)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.gui_input.connect(_on_background_gui_input)

	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.custom_minimum_size = Vector2(320, 0)
	center.add_child(_panel)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	_panel.add_child(margin)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title: Label = Label.new()
	title.text = "Choose Theme"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	for opt: Dictionary in THEME_OPTIONS:
		vbox.add_child(_make_theme_option_button(opt.key, opt.label))

	var close_btn: Button = Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "Close"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.custom_minimum_size = Vector2(0, 44)
	close_btn.pressed.connect(_close)
	vbox.add_child(close_btn)

	_panel.modulate.a = 0.0
	create_tween().tween_property(_panel, "modulate:a", 1.0, 0.16)


func _make_theme_option_button(key: String, label_text: String) -> Button:
	var btn: Button = Button.new()
	btn.name = "Theme_" + key
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(0, 48)
	var is_active: bool = GlobalState.selected_scheme == key

	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.92, 0.945, 0.985, 1) if is_active else Color(0.96, 0.97, 0.988, 1)
	style.set_corner_radius_all(12)
	style.set_border_width_all(2 if is_active else 1)
	style.border_color = Color(0.102, 0.137, 0.204, 1) if is_active else Color(0.84, 0.88, 0.93, 1)
	var hover: StyleBoxFlat = style.duplicate()
	hover.bg_color = Color(0.89, 0.925, 0.975, 1)
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", style)

	var pad: MarginContainer = MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	btn.add_child(pad)

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 10)
	pad.add_child(hbox)

	var name_lbl: Label = Label.new()
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.text = ("✓ " + label_text) if is_active else label_text
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.add_theme_font_size_override("font_size", 16)
	hbox.add_child(name_lbl)

	var scheme: ColorScheme = GlobalState.color_schemes.get(key, GlobalState.scheme)
	hbox.add_child(make_dots_row(preview_colors(scheme), 16))

	btn.pressed.connect(_on_theme_chosen.bind(key))
	return btn


func _on_theme_chosen(key: String) -> void:
	Settings.selected_scheme = key
	_close()


func _on_background_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		_close()
	elif event is InputEventMouseButton or event is InputEventGesture:
		accept_event()


func _close() -> void:
	queue_free()
