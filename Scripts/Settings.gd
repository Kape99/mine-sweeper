## Persistent settings store for the game.
## Registered as an autoload named "Settings".
## Values are saved to and loaded from user://settings.cfg via ConfigFile.
extends Node

const CONFIG_PATH: String = "user://settings.cfg"
const CONFIG_SECTION: String = "settings"

## Bump when a stored setting needs a one-time upgrade; see [method _migrate].
const SETTINGS_VERSION: int = 1

signal setting_changed(key: String, value: Variant)

var _config: ConfigFile = ConfigFile.new()

## Maximum distance (px) between touch-down and touch-up to register a tap.
var tap_threshold: float:
	set(v):
		tap_threshold = clampf(v, 1.0, 100.0)
		_persist("tap_threshold", tap_threshold)

## Time (ms) a finger must stay down to trigger a long-press defuse toggle.
var long_press_threshold_ms: int:
	set(v):
		long_press_threshold_ms = clampi(v, 50, 5000)
		_persist("long_press_threshold_ms", long_press_threshold_ms)

## Max time (ms) between two taps to count as a double tap. A double tap
## always opens a cell, even in defuse mode or on a flagged cell.
var double_tap_window_ms: int:
	set(v):
		double_tap_window_ms = clampi(v, 150, 2000)
		_persist("double_tap_window_ms", double_tap_window_ms)

## Whether theme-driven visual effects (reveal animations, particles, screen
## shake) are enabled. Colors and rounded cell shapes always apply.
var effects_enabled: bool = true:
	set(v):
		effects_enabled = v
		_persist("effects_enabled", effects_enabled)


## Consecutive UTC days with a completed daily challenge.
var daily_streak: int = 0

## UTC date ("YYYY-MM-DD") of the most recent daily challenge win, or empty.
var last_daily_win_date: String = ""


func _ready() -> void:
	_load()


## Internal setter that persists and emits the signal.
func _persist(key: String, value: Variant) -> void:
	_config.set_value(CONFIG_SECTION, key, value)
	_save()
	setting_changed.emit(key, value)


## Save config to disk.
func _save() -> void:
	var err: Error = _config.save(CONFIG_PATH)
	if err != OK:
		push_warning("Settings: failed to save config (%s)" % error_string(err))


## Load config from disk, falling back to current in-code defaults for
## anything that isn't stored yet.
func _load() -> void:
	var err: Error = _config.load(CONFIG_PATH)
	if err == ERR_FILE_NOT_FOUND:
		_apply_defaults()
		_save()
		return
	if err != OK:
		push_warning("Settings: failed to load config (%s)" % error_string(err))
		return

	tap_threshold = _config.get_value(CONFIG_SECTION, "tap_threshold", 15.0)
	long_press_threshold_ms = _config.get_value(CONFIG_SECTION, "long_press_threshold_ms", 400)
	double_tap_window_ms = _config.get_value(CONFIG_SECTION, "double_tap_window_ms", 350)
	effects_enabled = _config.get_value(CONFIG_SECTION, "effects_enabled", true)
	daily_streak = maxi(0, int(_config.get_value(CONFIG_SECTION, "daily_streak", 0)))
	last_daily_win_date = str(_config.get_value(CONFIG_SECTION, "last_daily_win_date", ""))
	_load_menu_state()
	_migrate(_config.get_value(CONFIG_SECTION, "settings_version", 0))


## Records a daily-challenge win on [param utc_date] ("YYYY-MM-DD"),
## updating [member daily_streak] and persisting to disk. Idempotent for
## repeated wins on the same UTC date.
func record_daily_win(utc_date: String) -> int:
	var date: String = utc_date.strip_edges().to_upper()
	if date.is_empty():
		date = Time.get_date_string_from_system(true)
	if date == last_daily_win_date:
		return daily_streak
	if not last_daily_win_date.is_empty() and last_daily_win_date == previous_utc_date(date):
		daily_streak = maxi(1, daily_streak + 1)
	else:
		daily_streak = 1
	last_daily_win_date = date
	_config.set_value(CONFIG_SECTION, "daily_streak", daily_streak)
	_config.set_value(CONFIG_SECTION, "last_daily_win_date", last_daily_win_date)
	_save()
	return daily_streak


## Active streak count as of [param today_utc] ("YYYY-MM-DD", defaults to
## today UTC). Returns 0 if the player has no streak or missed yesterday.
func get_active_daily_streak(today_utc: String = "") -> int:
	if daily_streak <= 0 or last_daily_win_date.is_empty():
		return 0
	var today: String = today_utc.strip_edges().to_upper()
	if today.is_empty():
		today = Time.get_date_string_from_system(true)
	if last_daily_win_date == today or last_daily_win_date == previous_utc_date(today):
		return daily_streak
	return 0


## Returns the UTC calendar date ("YYYY-MM-DD") immediately before [param date_str].
static func previous_utc_date(date_str: String) -> String:
	var parts: PackedStringArray = date_str.strip_edges().split("-")
	if parts.size() != 3:
		return ""
	var dt := {
		"year": int(parts[0]),
		"month": int(parts[1]),
		"day": int(parts[2]),
		"hour": 12,
		"minute": 0,
		"second": 0,
	}
	var prev_unix: int = Time.get_unix_time_from_datetime_dict(dt) - 86400
	var prev: Dictionary = Time.get_datetime_dict_from_unix_time(prev_unix)
	return "%04d-%02d-%02d" % [int(prev["year"]), int(prev["month"]), int(prev["day"])]


## Persists the current menu selections (board type, difficulty, wrap, seed, theme).
func save_menu_state() -> void:
	_config.set_value(CONFIG_SECTION, "selected_board", GlobalState.selected_board)
	_config.set_value(CONFIG_SECTION, "board_wrap", GlobalState.board_wrap)
	_config.set_value(CONFIG_SECTION, "board_cols", GlobalState.board_cols)
	_config.set_value(CONFIG_SECTION, "board_rows", GlobalState.board_rows)
	_config.set_value(CONFIG_SECTION, "bomb_percentage", GlobalState.bomb_percentage)
	_config.set_value(CONFIG_SECTION, "board_seed", GlobalState.board_seed)
	_config.set_value(CONFIG_SECTION, "selected_scheme", GlobalState.selected_scheme)
	_save()


## Persists the active color scheme key immediately.
func save_scheme(scheme_key: String) -> void:
	GlobalState.selected_scheme = scheme_key
	_config.set_value(CONFIG_SECTION, "selected_scheme", GlobalState.selected_scheme)
	_save()
	setting_changed.emit("selected_scheme", GlobalState.selected_scheme)


func _load_menu_state() -> void:
	GlobalState.selected_board = _config.get_value(CONFIG_SECTION, "selected_board", GlobalState.selected_board)
	GlobalState.board_wrap = _config.get_value(CONFIG_SECTION, "board_wrap", GlobalState.board_wrap)
	GlobalState.board_cols = _config.get_value(CONFIG_SECTION, "board_cols", GlobalState.board_cols)
	GlobalState.board_rows = _config.get_value(CONFIG_SECTION, "board_rows", GlobalState.board_rows)
	GlobalState.bomb_percentage = _config.get_value(CONFIG_SECTION, "bomb_percentage", GlobalState.bomb_percentage)
	GlobalState.board_seed = _config.get_value(CONFIG_SECTION, "board_seed", GlobalState.board_seed)
	GlobalState.selected_scheme = str(_config.get_value(CONFIG_SECTION, "selected_scheme", GlobalState.DEFAULT_SCHEME))


## One-time upgrades for configs saved by older versions. Currently only
## stamps the current version (no value migrations).
func _migrate(from_version: int) -> void:
	if from_version >= SETTINGS_VERSION:
		return
	_config.set_value(CONFIG_SECTION, "settings_version", SETTINGS_VERSION)
	_save()


## Reset all settings to their in-code defaults and persist.
func reset_to_defaults() -> void:
	_apply_defaults()
	_save()


func _apply_defaults() -> void:
	tap_threshold = 15.0
	long_press_threshold_ms = 400
	double_tap_window_ms = 350
	effects_enabled = true
	_config.set_value(CONFIG_SECTION, "settings_version", SETTINGS_VERSION)


## Reads a stored setting by key (fallback to default if missing).
func get_setting(key: String, default: Variant = null) -> Variant:
	if _config.has_section_key(CONFIG_SECTION, key):
		return _config.get_value(CONFIG_SECTION, key)
	return default
