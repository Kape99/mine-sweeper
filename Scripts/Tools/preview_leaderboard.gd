## Standalone visual preview scene for LeaderboardScreen with mock data.
## Open Scenes/Tools/preview_leaderboard.tscn and press F6 (or run via
## `godot --path . Scenes/Tools/preview_leaderboard.tscn`) to inspect all
## states (ranked scores with current-player highlight, empty, error, loading)
## without hitting Talo over the network.
extends Control

const MAIN_MENU_SCENE: PackedScene = preload("res://Scenes/Menu/MainMenu.tscn")
const LEADERBOARD_SCENE: PackedScene = preload("res://Scenes/Menu/LeaderboardScreen.tscn")

const MOCK_CURRENT_PLAYER: String = "Luca"
const MOCK_ENTRIES: Array[Dictionary] = [
	{"player": "alice", "seconds": 74},
	{"player": "bob", "seconds": 89},
	{"player": "Luca", "seconds": 102},
	{"player": "marta", "seconds": 125},
	{"player": "alex", "seconds": 138},
	{"player": "giulia", "seconds": 151},
	{"player": "marco", "seconds": 164},
	{"player": "sofia", "seconds": 179},
	{"player": "davide", "seconds": 195},
	{"player": "chiara", "seconds": 212},
	{"player": "matteo", "seconds": 230},
	{"player": "elena", "seconds": 252},
]

var _screen: LeaderboardScreen = null


func _ready() -> void:
	# Render the real MainMenu behind the modal overlay for accurate backdrop context.
	var menu: MainMenu = MAIN_MENU_SCENE.instantiate()
	add_child(menu)

	_open_mock_leaderboard()
	_build_preview_bar()


func _open_mock_leaderboard() -> void:
	if is_instance_valid(_screen):
		_screen.queue_free()
	_screen = LEADERBOARD_SCENE.instantiate()
	_screen.auto_load = false
	add_child(_screen)
	move_child(_screen, get_child_count() - 1)
	if has_node("PreviewBar"):
		move_child($PreviewBar, get_child_count() - 1)
	_show_mock_scores()


func _show_mock_scores() -> void:
	if not is_instance_valid(_screen):
		_open_mock_leaderboard()
		return
	_screen._clear_rows()
	_screen._retry.visible = false
	_screen._status.visible = false
	for i: int in MOCK_ENTRIES.size():
		var item: Dictionary = MOCK_ENTRIES[i]
		var player: String = item["player"]
		var score: String = str(item["seconds"])
		_screen._add_row(player, score, i + 1, player == MOCK_CURRENT_PLAYER)


func _show_mock_empty() -> void:
	if not is_instance_valid(_screen):
		_open_mock_leaderboard()
	_screen._clear_rows()
	_screen._retry.visible = false
	_screen._status.visible = true
	_screen._status.text = "No scores yet today."


func _show_mock_error() -> void:
	if not is_instance_valid(_screen):
		_open_mock_leaderboard()
	_screen._clear_rows()
	_screen._show_error("Couldn't load the leaderboard. Check your connection and try again.")


func _show_mock_loading() -> void:
	if not is_instance_valid(_screen):
		_open_mock_leaderboard()
	_screen._clear_rows()
	_screen._retry.visible = false
	_screen._status.visible = true
	_screen._status.text = "Loading scores…"


func _build_preview_bar() -> void:
	var bar := HBoxContainer.new()
	bar.name = "PreviewBar"
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 6)
	add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -44
	bar.offset_bottom = -8

	for spec: Array in [
		["Scores", _show_mock_scores],
		["Empty", _show_mock_empty],
		["Error", _show_mock_error],
		["Loading", _show_mock_loading],
	]:
		var btn := Button.new()
		btn.text = spec[0]
		btn.custom_minimum_size = Vector2(76, 32)
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(spec[1])
		bar.add_child(btn)
