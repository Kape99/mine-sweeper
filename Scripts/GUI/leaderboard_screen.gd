class_name LeaderboardScreen
extends Control

## Full-screen overlay showing the daily-challenge leaderboard, opened from
## the main menu. Reads the first page of Talo's "daily" leaderboard; the
## layout lives in Scenes/Menu/LeaderboardScreen.tscn.
##
## Note: scores submitted before per-entry date tagging all share one board,
## and multi-day browsing is intentionally not implemented yet.

const TALO_LEADERBOARD: String = "daily"
const ENTRY_SCENE: PackedScene = preload("res://Scenes/Menu/entry.tscn")

@onready var _status: Label = %Status
@onready var _retry: Button = %RetryButton
@onready var _back: Button = %BackButton
@onready var _list: VBoxContainer = %List

## Tests set this to false to inspect the screen without hitting the network.
var auto_load: bool = true

var _loading: bool = false


func _ready() -> void:
	_back.pressed.connect(_close)
	_retry.pressed.connect(_load)
	$Background.gui_input.connect(_on_background_gui_input)
	if auto_load:
		call_deferred("_load")


## Wheel and pan-gesture events that fall through the overlay's STOP controls
## would reach the camera and zoom/pan the board behind (same guard the final
## screen uses). The background accepts them whenever the list can't.
func _on_background_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventGesture:
		accept_event()


func _load() -> void:
	if _loading:
		return
	_loading = true
	_retry.visible = false
	_status.visible = true
	_status.text = "Loading scores…"
	_clear_rows()

	var page: LeaderboardsAPI.EntriesPage = await Talo.leaderboards.get_entries(TALO_LEADERBOARD)
	_loading = false
	if not is_inside_tree():
		return  # closed while the request was in flight

	if page == null:  # offline or request failed
		_show_error("Couldn't load the leaderboard. Check your connection and try again.")
		return
	if page.entries.is_empty():
		_status.text = "No scores yet."
		return
	_status.visible = false
	for entry: TaloLeaderboardEntry in page.entries:
		var player_id: String = entry.player_alias.identifier if entry.player_alias else "Unknown"
		_add_row(player_id, str(int(entry.score)))


func _add_row(player_id: String, score: String) -> void:
	var row: Entry = ENTRY_SCENE.instantiate()
	_list.add_child(row)
	row.set_entry(player_id, score)


func _show_error(message: String) -> void:
	_status.text = message
	_status.visible = true
	_retry.visible = true


func _clear_rows() -> void:
	for child: Node in _list.get_children():
		child.queue_free()


func _close() -> void:
	queue_free()
