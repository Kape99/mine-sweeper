class_name LeaderboardScreen
extends Control

## Full-screen overlay showing the daily-challenge leaderboard, opened from
## the main menu. Reads Talo's "daily" leaderboard filtered by UTC date
## ("date" prop); the layout lives in Scenes/Menu/LeaderboardScreen.tscn.

signal play_day_requested(date: String)

const TALO_LEADERBOARD: String = "daily"
const ENTRY_SCENE: PackedScene = preload("res://Scenes/Menu/entry.tscn")
const SECONDS_PER_DAY: int = 86400
const MONTH_NAMES: PackedStringArray = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const WEEKDAY_NAMES: PackedStringArray = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

@onready var _status: Label = %Status
@onready var _retry: Button = %RetryButton
@onready var _play_day: Button = %PlayDayButton
@onready var _back: Button = %BackButton
@onready var _list: VBoxContainer = %List
@onready var _prev_day: Button = %PrevDayButton
@onready var _next_day: Button = %NextDayButton
@onready var _date_label: Label = %DateLabel
@onready var _daily_summary: Label = %DailySummary

## Tests set this to false to inspect the screen without hitting the network.
var auto_load: bool = true

var _loading: bool = false
var _selected_date: String = ""


func _ready() -> void:
	_back.pressed.connect(_close)
	_retry.pressed.connect(_load)
	_play_day.pressed.connect(_on_play_day)
	_prev_day.pressed.connect(_on_prev_day)
	_next_day.pressed.connect(_on_next_day)
	$Background.gui_input.connect(_on_background_gui_input)
	_selected_date = _today_utc()
	_update_date_header()
	$CenterContainer/Panel.modulate.a = 0.0
	create_tween().tween_property($CenterContainer/Panel, "modulate:a", 1.0, 0.16)
	if auto_load:
		call_deferred("_load")


## Wheel and pan-gesture events that fall through the overlay's STOP controls
## would reach the camera and zoom/pan the board behind (same guard the final
## screen uses). The background accepts them whenever the list can't.
func _on_background_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventGesture:
		accept_event()


## Selects [param date] (YYYY-MM-DD, clamped to today UTC) and refreshes the header.
func select_date(date: String) -> void:
	var today: String = _today_utc()
	_selected_date = today if date > today else date
	_update_date_header()
	if auto_load:
		_loading = false
		_load()


## Builds the Talo query options for the currently selected UTC date.
func build_entries_options() -> LeaderboardsAPI.GetEntriesOptions:
	var opts: LeaderboardsAPI.GetEntriesOptions = LeaderboardsAPI.GetEntriesOptions.new()
	opts.prop_key = "date"
	opts.prop_value = _selected_date
	return opts


func _on_prev_day() -> void:
	select_date(_shift_date(_selected_date, -1))


func _on_next_day() -> void:
	select_date(_shift_date(_selected_date, 1))


func _on_play_day() -> void:
	play_day_requested.emit(_selected_date)
	_close()


func _update_date_header() -> void:
	var today: String = _today_utc()
	var yesterday: String = _shift_date(today, -1)
	var dt: Dictionary = Time.get_datetime_dict_from_datetime_string(_selected_date + "T00:00:00", true)
	var short_date: String = "%d %s" % [dt.day, MONTH_NAMES[dt.month - 1]]
	if _selected_date == today:
		_date_label.text = "Today · %s" % short_date
	elif _selected_date == yesterday:
		_date_label.text = "Yesterday · %s" % short_date
	else:
		_date_label.text = "%s %s %d" % [WEEKDAY_NAMES[dt.weekday], short_date, dt.year]
	_next_day.disabled = _selected_date >= today
	_daily_summary.text = MainMenu.daily_summary_text(_selected_date)


static func _today_utc() -> String:
	return Time.get_date_string_from_system(true)


static func _shift_date(date_str: String, days: int) -> String:
	var unix: int = Time.get_unix_time_from_datetime_string(date_str + "T12:00:00")
	return Time.get_date_string_from_unix_time(unix + days * SECONDS_PER_DAY)


func _load() -> void:
	if _loading:
		return
	_loading = true
	_retry.visible = false
	_status.visible = true
	_status.text = "Loading scores…"
	_clear_rows()

	var requested_date: String = _selected_date
	var page: LeaderboardsAPI.EntriesPage = await Talo.leaderboards.get_entries(TALO_LEADERBOARD, build_entries_options())
	_loading = false
	if not is_inside_tree() or requested_date != _selected_date:
		return  # closed or date changed while the request was in flight

	if page == null:  # offline or request failed
		_show_error("Couldn't load the leaderboard. Check your connection and try again.")
		return
	if page.entries.is_empty():
		_status.text = "No scores for this day."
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
