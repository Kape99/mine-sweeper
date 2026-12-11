class_name HowToPlay
extends Control

## Concise controls & rules overlay, opened from MainMenu or PauseOverlay.

@onready var _close_button: Button = %CloseButton
@onready var _panel: Control = $CenterContainer/Panel


func _ready() -> void:
	_close_button.pressed.connect(_close)
	$Background.gui_input.connect(_on_background_gui_input)
	_animate_open()


func _on_background_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventGesture:
		accept_event()


func _animate_open() -> void:
	_panel.modulate.a = 0.0
	create_tween().tween_property(_panel, "modulate:a", 1.0, 0.16)


func _close() -> void:
	queue_free()
