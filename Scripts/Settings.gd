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

## Time (ms) between two taps to count as a double tap. A double tap
## always opens a cell, even in defuse mode or on a flagged cell.
var double_tap_window_ms: int:
	set(v):
		double_tap_window_ms = clampi(v, 150, 2000)
		_persist("double_tap_window_ms", double_tap_window_ms)

## Whether games start in Flag (defuse) mode by default (safer for mobile).
var default_flag_mode: bool = true:
	set(v):
		default_flag_mode = v
		_persist("default_flag_mode", default_flag_mode)

## Whether subtle haptic vibration is enabled on mobile devices.
var haptics_enabled: bool = true:
	set(v):
		haptics_enabled = v
		_persist("haptics_enabled", haptics_enabled)

## Active color scheme key in GlobalState.color_schemes.
var selected_scheme: String = "modern":
	set(v):
		selected_scheme = v
		if is_instance_valid(GlobalState) and GlobalState.color_schemes.has(v):
			GlobalState.selected_scheme = v
		_persist("selected_scheme", selected_scheme)

## Local gameplay statistics & daily streak.
var games_played: int = 0
var games_won: int = 0
var daily_streak: int = 0
var best_daily_streak: int = 0
var last_daily_win_date: String = ""
var best_times: Dictionary = {}


func _ready() -> void:
	_load()
	setting_changed.connect(_on_setting_changed)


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
	default_flag_mode = _config.get_value(CONFIG_SECTION, "default_flag_mode", true)
	haptics_enabled = _config.get_value(CONFIG_SECTION, "haptics_enabled", true)
	selected_scheme = _config.get_value(CONFIG_SECTION, "selected_scheme", "modern")
	_load_stats()
	_load_menu_state()
	_migrate(_config.get_value(CONFIG_SECTION, "settings_version", 0))


## Persists the current menu selections (board type, difficulty, wrap, seed).
func save_menu_state() -> void:
	_config.set_value(CONFIG_SECTION, "selected_board", GlobalState.selected_board)
	_config.set_value(CONFIG_SECTION, "board_wrap", GlobalState.board_wrap)
	_config.set_value(CONFIG_SECTION, "board_cols", GlobalState.board_cols)
	_config.set_value(CONFIG_SECTION, "board_rows", GlobalState.board_rows)
	_config.set_value(CONFIG_SECTION, "bomb_percentage", GlobalState.bomb_percentage)
	_config.set_value(CONFIG_SECTION, "board_seed", GlobalState.board_seed)
	_save()
	setting_changed.emit("menu_state", null)


func _load_menu_state() -> void:
	GlobalState.selected_board = _config.get_value(CONFIG_SECTION, "selected_board", GlobalState.selected_board)
	GlobalState.board_wrap = _config.get_value(CONFIG_SECTION, "board_wrap", GlobalState.board_wrap)
	GlobalState.board_cols = _config.get_value(CONFIG_SECTION, "board_cols", GlobalState.board_cols)
	GlobalState.board_rows = _config.get_value(CONFIG_SECTION, "board_rows", GlobalState.board_rows)
	GlobalState.bomb_percentage = _config.get_value(CONFIG_SECTION, "bomb_percentage", GlobalState.bomb_percentage)
	GlobalState.board_seed = _config.get_value(CONFIG_SECTION, "board_seed", GlobalState.board_seed)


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
	default_flag_mode = true
	haptics_enabled = true
	selected_scheme = "modern"
	_config.set_value(CONFIG_SECTION, "settings_version", SETTINGS_VERSION)


func _load_stats() -> void:
	games_played = _config.get_value("stats", "games_played", 0)
	games_won = _config.get_value("stats", "games_won", 0)
	daily_streak = _config.get_value("stats", "daily_streak", 0)
	best_daily_streak = _config.get_value("stats", "best_daily_streak", 0)
	last_daily_win_date = _config.get_value("stats", "last_daily_win_date", "")
	best_times = _config.get_value("stats", "best_times", {})


func _save_stats() -> void:
	_config.set_value("stats", "games_played", games_played)
	_config.set_value("stats", "games_won", games_won)
	_config.set_value("stats", "daily_streak", daily_streak)
	_config.set_value("stats", "best_daily_streak", best_daily_streak)
	_config.set_value("stats", "last_daily_win_date", last_daily_win_date)
	_config.set_value("stats", "best_times", best_times)
	_save()


## Records the outcome of a finished game, updating win rate, best times,
## and daily streak (when [param is_daily] is true for today's UTC date).
func record_game_result(is_win: bool, time_sec: int, difficulty: String, is_daily: bool = false, daily_date: String = "") -> void:
	games_played += 1
	if is_win:
		games_won += 1
		if not difficulty.is_empty() and difficulty != "Custom":
			var prev: int = best_times.get(difficulty, -1)
			if prev < 0 or time_sec < prev:
				best_times[difficulty] = time_sec
		if is_daily:
			var today: String = Time.get_date_string_from_system(true)
			if daily_date == today and last_daily_win_date != today:
				var yesterday_unix: int = Time.get_unix_time_from_datetime_string(today + "T12:00:00") - 86400
				var yesterday: String = Time.get_date_string_from_unix_time(yesterday_unix)
				daily_streak = (daily_streak + 1) if last_daily_win_date == yesterday else 1
				best_daily_streak = maxi(best_daily_streak, daily_streak)
				last_daily_win_date = today
	_save_stats()


## Triggers a short haptic pulse when enabled in settings.
func vibrate(duration_ms: int = 18) -> void:
	if haptics_enabled:
		Input.vibrate_handheld(duration_ms)


## Reads a stored setting by key (fallback to default if missing).
func get_setting(key: String, default: Variant = null) -> Variant:
	if _config.has_section_key(CONFIG_SECTION, key):
		return _config.get_value(CONFIG_SECTION, key)
	return default


func _on_setting_changed(key: String, _value: Variant) -> void:
	pass
