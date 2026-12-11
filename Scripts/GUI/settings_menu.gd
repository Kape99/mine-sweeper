## Settings menu screen: visual effects toggle and touch timing.
class_name SettingsMenu
extends Control

@onready var _effects_toggle: CheckButton = %EffectsToggle
@onready var _long_press_slider: HSlider = %LongPressSlider
@onready var _long_press_value: Label = %LongPressValue
@onready var _double_tap_slider: HSlider = %DoubleTapSlider
@onready var _double_tap_value: Label = %DoubleTapValue
@onready var _reset_button: Button = %ResetButton
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	_sync_from_settings()
	_connect_signals()


func _sync_from_settings() -> void:
	_effects_toggle.button_pressed = Settings.effects_enabled
	_long_press_slider.value = Settings.long_press_threshold_ms
	_double_tap_slider.value = Settings.double_tap_window_ms
	_update_value_labels()


func _connect_signals() -> void:
	_effects_toggle.toggled.connect(func(v: bool) -> void: Settings.effects_enabled = v)
	_long_press_slider.value_changed.connect(
		func(v: float) -> void:
			Settings.long_press_threshold_ms = int(v)
			_update_value_labels()
	)
	_double_tap_slider.value_changed.connect(
		func(v: float) -> void:
			Settings.double_tap_window_ms = int(v)
			_update_value_labels()
	)
	_reset_button.pressed.connect(_on_reset_pressed)
	_back_button.pressed.connect(_on_back_pressed)


func _update_value_labels() -> void:
	_long_press_value.text = "%d ms" % int(_long_press_slider.value)
	_double_tap_value.text = "%d ms" % int(_double_tap_slider.value)


func _on_reset_pressed() -> void:
	Settings.reset_to_defaults()
	_sync_from_settings()


func _on_back_pressed() -> void:
	var sm: ScreenManager = get_tree().root.find_child("ScreenManager", true, false)
	if sm:
		sm.pop()
