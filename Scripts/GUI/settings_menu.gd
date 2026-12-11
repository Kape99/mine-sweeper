## Settings menu screen: theme picker, timer tuning, and custom board settings.
class_name SettingsMenu
extends Control

@onready var _theme_grid: GridContainer = %ThemeGrid
@onready var _effects_toggle: CheckButton = %EffectsToggle
@onready var _rows_spin: SpinBox = %RowsSpin
@onready var _cols_spin: SpinBox = %ColsSpin
@onready var _bombs_spin: SpinBox = %BombsSpin
@onready var _seed_edit: LineEdit = %SeedEdit
@onready var _tap_slider: HSlider = %TapSlider
@onready var _long_press_slider: HSlider = %LongPressSlider
@onready var _double_tap_slider: HSlider = %DoubleTapSlider
@onready var _back_button: Button = %BackButton

## Theme preview card buttons, keyed by scheme key (e.g. "modern", "midnight").
var _theme_cards: Dictionary = {}


func _ready() -> void:
	WebTextInput.attach(_seed_edit, "Seed", "off")
	_build_theme_cards()
	_sync_from_settings()
	_connect_signals()
	GlobalState.theme_changed.connect(_refresh_theme_cards)


func _exit_tree() -> void:
	if GlobalState.theme_changed.is_connected(_refresh_theme_cards):
		GlobalState.theme_changed.disconnect(_refresh_theme_cards)


func _build_theme_cards() -> void:
	for child: Node in _theme_grid.get_children():
		child.queue_free()
	_theme_cards.clear()

	for key: String in GlobalState.SCHEME_ORDER:
		var scheme: ColorScheme = GlobalState.color_schemes[key]
		var card := Button.new()
		card.name = "ThemeCard_%s" % key
		card.custom_minimum_size = Vector2(0, 54)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.focus_mode = Control.FOCUS_NONE
		card.pressed.connect(_on_theme_selected.bind(key))

		var margin := MarginContainer.new()
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 10)
		margin.add_theme_constant_override("margin_right", 10)
		margin.add_theme_constant_override("margin_top", 6)
		margin.add_theme_constant_override("margin_bottom", 6)
		card.add_child(margin)
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

		var vbox := VBoxContainer.new()
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 4)
		margin.add_child(vbox)

		var name_label := Label.new()
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_label.text = scheme.display_name
		name_label.add_theme_font_size_override("font_size", 14)
		name_label.add_theme_color_override("font_color", scheme.hud_text)
		vbox.add_child(name_label)

		var swatches := HBoxContainer.new()
		swatches.mouse_filter = Control.MOUSE_FILTER_IGNORE
		swatches.add_theme_constant_override("separation", 5)
		vbox.add_child(swatches)
		for swatch_color: Color in [scheme.background, scheme.unrevealed, scheme.card_dark, scheme.primary]:
			swatches.add_child(_make_swatch(swatch_color, scheme.border))

		_theme_grid.add_child(card)
		_theme_cards[key] = card

	_refresh_theme_cards()


func _make_swatch(color: Color, border_color: Color) -> Panel:
	var panel := Panel.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size = Vector2(14, 14)
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(7)
	style.set_border_width_all(1)
	style.border_color = border_color
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _refresh_theme_cards() -> void:
	for key: String in _theme_cards:
		var card: Button = _theme_cards[key]
		if not is_instance_valid(card):
			continue
		var scheme: ColorScheme = GlobalState.color_schemes[key]
		var selected: bool = key == GlobalState.selected_scheme

		var style := StyleBoxFlat.new()
		style.bg_color = scheme.surface
		style.set_corner_radius_all(10)
		style.set_border_width_all(3 if selected else 1)
		style.border_color = scheme.primary if selected else scheme.border

		var hover: StyleBoxFlat = style.duplicate()
		hover.bg_color = scheme.surface.lightened(0.05) if scheme.surface.get_luminance() < 0.5 else scheme.surface.darkened(0.04)

		card.add_theme_stylebox_override("normal", style)
		card.add_theme_stylebox_override("hover", hover)
		card.add_theme_stylebox_override("pressed", hover)
		card.add_theme_stylebox_override("focus", style)


func _on_theme_selected(scheme_key: String) -> void:
	Settings.save_scheme(scheme_key)


func _sync_from_settings() -> void:
	_tap_slider.value = Settings.tap_threshold
	_long_press_slider.value = Settings.long_press_threshold_ms
	_double_tap_slider.value = Settings.double_tap_window_ms
	_effects_toggle.button_pressed = Settings.effects_enabled

	_rows_spin.value = GlobalState.board_rows
	_cols_spin.value = GlobalState.board_cols
	_bombs_spin.value = GlobalState.bomb_percentage * 100.0
	_seed_edit.text = GlobalState.board_seed
	_update_bomb_max()
	_refresh_theme_cards()


func _connect_signals() -> void:
	_tap_slider.value_changed.connect(func(v): Settings.tap_threshold = v)
	_long_press_slider.value_changed.connect(func(v): Settings.long_press_threshold_ms = int(v))
	_double_tap_slider.value_changed.connect(func(v): Settings.double_tap_window_ms = int(v))
	_effects_toggle.toggled.connect(func(v: bool) -> void: Settings.effects_enabled = v)

	_rows_spin.value_changed.connect(_on_dimensions_changed)
	_cols_spin.value_changed.connect(_on_dimensions_changed)
	_bombs_spin.value_changed.connect(_on_bombs_changed)
	_seed_edit.text_changed.connect(_on_seed_changed)
	_back_button.pressed.connect(_on_back_pressed)


func _on_dimensions_changed(_value: float) -> void:
	GlobalState.board_rows = int(_rows_spin.value)
	GlobalState.board_cols = int(_cols_spin.value)
	_update_bomb_max()
	Settings.save_menu_state()


func _on_bombs_changed(value: float) -> void:
	GlobalState.bomb_percentage = value / 100.0
	Settings.save_menu_state()


func _on_seed_changed(text: String) -> void:
	GlobalState.board_seed = text.strip_edges().to_upper()
	Settings.save_menu_state()


func _update_bomb_max() -> void:
	var cells: int = GlobalState.board_rows * GlobalState.board_cols
	var max_mines: int = maxi(1, cells - 9)
	var max_percent: float = floorf(max_mines * 100.0 / cells)
	_bombs_spin.max_value = clampf(max_percent, 1.0, 99.0)
	_bombs_spin.value = minf(_bombs_spin.value, _bombs_spin.max_value)
	GlobalState.bomb_percentage = _bombs_spin.value / 100.0


func _on_back_pressed() -> void:
	var sm: ScreenManager = get_tree().root.find_child("ScreenManager", true, false)
	if sm:
		sm.pop()
