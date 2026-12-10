class_name SegmentedButton
extends HBoxContainer

## Emitted when the selected segment changes.
signal segment_selected(index: int)

const TRACK_RADIUS: int = 12
const PILL_INSET: float = 3.0
const PILL_RADIUS: int = 9

## Segment labels, left to right.
@export var segments: PackedStringArray = []:
	set(value):
		segments = value
		_rebuild()

## Index of the currently selected segment, or -1 when no segment is selected.
@export var selected_index: int = 0:
	set(value):
		if value < 0:
			selected_index = -1
		else:
			selected_index = clamp(value, 0, max(0, segments.size() - 1))
		_update_styles()

## If true, the widget captures all horizontal space and each segment expands.
@export var expand: bool = true

## Optional override for the active segment background. Leave alpha negative to use the scheme accent.
@export var active_bg_override: Color = Color(0, 0, 0, -1):
	set(value):
		active_bg_override = value
		_update_styles()
## Optional override for the active segment text color. Leave alpha negative to use the scheme hud_text.
@export var active_text_override: Color = Color(0, 0, 0, -1):
	set(value):
		active_text_override = value
		_update_styles()

var _buttons: Array[Button] = []
var _track_style: StyleBoxFlat = null


func _ready() -> void:
	add_theme_constant_override("separation", 0)
	_rebuild()


func _draw() -> void:
	if _track_style == null:
		_update_track_style()
	if size.x > 0.0 and size.y > 0.0:
		draw_style_box(_track_style, Rect2(Vector2.ZERO, size))


func _rebuild() -> void:
	for child in get_children():
		child.queue_free()
	_buttons.clear()
	for i: int in segments.size():
		var btn: Button = Button.new()
		btn.text = segments[i]
		btn.toggle_mode = true
		btn.size_flags_horizontal = SIZE_EXPAND_FILL if expand else SIZE_SHRINK_CENTER
		btn.theme_type_variation = "SegmentButton"
		btn.pressed.connect(_on_button_pressed.bind(i))
		add_child(btn)
		_buttons.append(btn)
	_update_styles()


func _update_track_style() -> void:
	var accent: Color = GlobalState.scheme.accent if is_instance_valid(GlobalState) else Color.WHITE
	_track_style = StyleBoxFlat.new()
	_track_style.bg_color = accent
	_track_style.set_corner_radius_all(TRACK_RADIUS)


func _update_styles() -> void:
	_update_track_style()
	queue_redraw()
	for i: int in _buttons.size():
		var btn: Button = _buttons[i]
		var active: bool = i == selected_index
		btn.button_pressed = active
		btn.focus_mode = Control.FOCUS_NONE
		_apply_segment_style(btn, active)


func _apply_segment_style(btn: Button, active: bool) -> void:
	var accent: Color = GlobalState.scheme.accent if is_instance_valid(GlobalState) else Color.WHITE
	var text: Color = GlobalState.scheme.hud_text if is_instance_valid(GlobalState) else Color.BLACK
	var fg: Color = text if active else Color(text.r, text.g, text.b, 0.85)
	if active and active_text_override.a >= 0.0:
		fg = active_text_override

	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.set_corner_radius_all(PILL_RADIUS)
	style.set_expand_margin_all(-PILL_INSET)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0

	var hover: StyleBoxFlat
	var pressed: StyleBoxFlat
	if active:
		var bg: Color = active_bg_override if active_bg_override.a >= 0.0 else accent.darkened(0.15)
		style.bg_color = bg
		style.shadow_color = Color(0.0627451, 0.09019608, 0.16470589, 0.18)
		style.shadow_size = 3
		style.shadow_offset = Vector2(0, 1)
		hover = _tint_style(style, 0.06)
		pressed = _tint_style(style, -0.06)
	else:
		# Transparent so the seamless continuous outer track shows behind inactive segments.
		style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		hover = style.duplicate()
		hover.bg_color = Color(text.r, text.g, text.b, 0.08)
		pressed = style.duplicate()
		pressed.bg_color = Color(text.r, text.g, text.b, 0.14)

	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("hover_pressed", hover)
	btn.add_theme_stylebox_override("disabled", style)
	btn.add_theme_stylebox_override("focus", style)
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_pressed_color", fg)
	btn.add_theme_color_override("font_hover_color", fg)
	btn.add_theme_color_override("font_hover_pressed_color", fg)
	btn.add_theme_color_override("font_disabled_color", fg)


func _tint_style(style: StyleBoxFlat, amount: float) -> StyleBoxFlat:
	var tinted: StyleBoxFlat = style.duplicate()
	tinted.bg_color = tinted.bg_color.lightened(amount) if amount >= 0.0 else tinted.bg_color.darkened(-amount)
	return tinted


func _on_button_pressed(index: int) -> void:
	if index == selected_index:
		return
	selected_index = index
	_update_styles()
	segment_selected.emit(index)


## Sets the selection without emitting the signal.
func set_selected(index: int) -> void:
	selected_index = index
	_update_styles()


## Returns the currently selected label.
func get_selected_text() -> String:
	if selected_index < 0 or selected_index >= segments.size():
		return ""
	return segments[selected_index]
