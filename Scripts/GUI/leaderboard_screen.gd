class_name LeaderboardScreen
extends Control

## Full-screen overlay showing today's daily-challenge leaderboard, opened
## from the main menu. Queries Talo's "daily" leaderboard filtered by the
## UTC date prop ("date" = "YYYY-MM-DD"); layout lives in
## Scenes/Menu/LeaderboardScreen.tscn.

signal play_day_requested(date: String)

const TALO_LEADERBOARD: String = "daily"
const DAILY_DATE_PROP_KEY: String = "date"
const ENTRY_SCENE: PackedScene = preload("res://Scenes/Menu/entry.tscn")
const SECONDS_PER_DAY: int = 86400

const _MONTH_NAMES: PackedStringArray = [
	"Jan", "Feb", "Mar", "Apr", "May", "Jun",
	"Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
]
const _WEEKDAY_NAMES: PackedStringArray = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

@onready var _date_subtitle: Label = %DateSubtitle
@onready var _prev_day: Button = %PrevDayButton
@onready var _next_day: Button = %NextDayButton
@onready var _daily_summary: Label = %DailySummary
@onready var _status: Label = %Status
@onready var _retry: Button = %RetryButton
@onready var _play_day: Button = %PlayDayButton
@onready var _back: Button = %BackButton
@onready var _list: VBoxContainer = %List

## Tests set this to false to inspect the screen without hitting the network.
var auto_load: bool = true

## UTC date ("YYYY-MM-DD") to query; defaults to today UTC.
var daily_date: String = ""

var _loading: bool = false


func _ready() -> void:
	if daily_date.is_empty():
		daily_date = current_utc_date()
	_update_date_header()
	_back.pressed.connect(_close)
	_retry.pressed.connect(_load)
	_play_day.pressed.connect(_on_play_day)
	_prev_day.pressed.connect(_on_prev_day)
	_next_day.pressed.connect(_on_next_day)
	$Background.gui_input.connect(_on_background_gui_input)
	if auto_load:
		call_deferred("_load")


## Selects [param date_str] ("YYYY-MM-DD", clamped to today UTC), updates the
## header & daily summary, and reloads entries when [member auto_load] is true.
func select_date(date_str: String) -> void:
	var today: String = current_utc_date()
	var normalized: String = date_str.strip_edges().to_upper()
	daily_date = today if normalized > today else normalized
	_update_date_header()
	if auto_load:
		_loading = false
		_load()


func _on_prev_day() -> void:
	select_date(_shift_date(daily_date, -1))


func _on_next_day() -> void:
	select_date(_shift_date(daily_date, 1))


func _on_play_day() -> void:
	play_day_requested.emit(daily_date)
	_close()


func _update_date_header() -> void:
	var today: String = current_utc_date()
	var dt: Dictionary = Time.get_datetime_dict_from_datetime_string(daily_date + "T00:00:00", true)
	_date_subtitle.text = format_utc_subtitle(dt)
	_next_day.disabled = daily_date >= today
	_daily_summary.text = MainMenu.daily_summary_text(daily_date)


static func _shift_date(date_str: String, days: int) -> String:
	var unix: int = Time.get_unix_time_from_datetime_string(date_str + "T12:00:00")
	return Time.get_date_string_from_unix_time(unix + days * SECONDS_PER_DAY)


## Today's UTC date formatted as "YYYY-MM-DD" (matches daily challenge seeds).
static func current_utc_date() -> String:
	return Time.get_date_string_from_system(true)


## Formats a UTC datetime dictionary as e.g. "Thu 10 Dec · UTC".
static func format_utc_subtitle(dt: Dictionary) -> String:
	var weekday_idx: int = clampi(int(dt.get("weekday", 0)), 0, _WEEKDAY_NAMES.size() - 1)
	var month_idx: int = clampi(int(dt.get("month", 1)) - 1, 0, _MONTH_NAMES.size() - 1)
	return "%s %d %s · UTC" % [_WEEKDAY_NAMES[weekday_idx], int(dt.get("day", 1)), _MONTH_NAMES[month_idx]]


## Builds Talo query options filtered to one UTC day ("YYYY-MM-DD").
static func build_daily_options(date_str: String) -> LeaderboardsAPI.GetEntriesOptions:
	var options := LeaderboardsAPI.GetEntriesOptions.new()
	options.prop_key = DAILY_DATE_PROP_KEY
	options.prop_value = date_str.strip_edges().to_upper()
	return options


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

	var requested_date: String = daily_date
	var options: LeaderboardsAPI.GetEntriesOptions = build_daily_options(requested_date)
	var page: LeaderboardsAPI.EntriesPage = await Talo.leaderboards.get_entries(TALO_LEADERBOARD, options)
	_loading = false
	if not is_inside_tree() or requested_date != daily_date:
		return  # closed or date changed while the request was in flight

	if page == null:  # offline or request failed
		_show_error("Couldn't load the leaderboard. Check your connection and try again.")
		return
	if page.entries.is_empty():
		_status.text = "No scores yet today." if daily_date == current_utc_date() else "No scores for this day."
		return
	_status.visible = false
	var current_user: String = Talo.current_alias.identifier if AccountScreen.is_signed_in() else ""
	for i: int in page.entries.size():
		var entry: TaloLeaderboardEntry = page.entries[i]
		var player_id: String = entry.player_alias.identifier if entry.player_alias else "Unknown"
		var is_me: bool = not current_user.is_empty() and player_id == current_user
		_add_row(player_id, str(int(entry.score)), i + 1, is_me)


func _add_row(player_id: String, score: String, rank: int = 0, is_current_player: bool = false) -> void:
	var row: Entry = ENTRY_SCENE.instantiate()
	_list.add_child(row)
	row.set_entry(player_id, score, rank, is_current_player)


func _show_error(message: String) -> void:
	_status.text = message
	_status.visible = true
	_retry.visible = true


func _clear_rows() -> void:
	for child: Node in _list.get_children():
		child.queue_free()


func _close() -> void:
	queue_free()
