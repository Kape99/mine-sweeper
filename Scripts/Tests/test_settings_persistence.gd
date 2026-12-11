## Settings persistence test.
## Covers the version stamping of configs saved by older versions.
extends TestCase

func run() -> void:
	# A pre-v1 config (no settings_version) gets stamped with the current one.
	Settings._config.erase_section_key(Settings.CONFIG_SECTION, "settings_version")
	Settings._migrate(0)
	assert_eq(Settings.get_setting("settings_version", 0), Settings.SETTINGS_VERSION,
		"Migration stamps the current settings version")

	# Already-current configs are left alone.
	Settings._migrate(Settings.get_setting("settings_version", 0))
	assert_eq(Settings.get_setting("settings_version", 0), Settings.SETTINGS_VERSION,
		"Migration is a no-op on a current config")

	# New settings defaults & scheme switching
	assert_true(Settings.default_flag_mode, "Flag-first mode is enabled by default")
	assert_true(Settings.haptics_enabled, "Haptics are enabled by default")
	Settings.selected_scheme = "soft_light"
	assert_eq(GlobalState.selected_scheme, "soft_light", "Changing Settings.selected_scheme updates GlobalState")
	for key: String in ["modern", "midnight", "forest", "warm_paper", "soft_light"]:
		assert_true(GlobalState.color_schemes.has(key), "Color scheme '%s' is registered" % key)
		Settings.selected_scheme = key
		assert_eq(GlobalState.selected_scheme, key, "Switching to '%s' updates GlobalState" % key)
	Settings.selected_scheme = "modern"

	# Stats & daily streak recording
	var prev_played: int = Settings.games_played
	var prev_won: int = Settings.games_won
	var prev_streak: int = Settings.daily_streak
	var prev_last_date: String = Settings.last_daily_win_date
	var prev_best: Dictionary = Settings.best_times.duplicate()

	Settings.games_played = 0
	Settings.games_won = 0
	Settings.daily_streak = 0
	Settings.last_daily_win_date = ""
	Settings.best_times = {}

	var today: String = Time.get_date_string_from_system(true)
	Settings.record_game_result(true, 42, "Easy", true, today)
	assert_eq(Settings.games_played, 1, "Win increments games_played")
	assert_eq(Settings.games_won, 1, "Win increments games_won")
	assert_eq(Settings.daily_streak, 1, "Winning today's daily starts a 1-day streak")
	assert_eq(Settings.best_times.get("Easy", -1), 42, "Best time recorded for Easy")

	Settings.record_game_result(true, 30, "Easy", true, today)
	assert_eq(Settings.daily_streak, 1, "Winning today's daily twice does not double-count streak")
	assert_eq(Settings.best_times.get("Easy", -1), 30, "Faster win updates best time")

	# Restore original stats
	Settings.games_played = prev_played
	Settings.games_won = prev_won
	Settings.daily_streak = prev_streak
	Settings.last_daily_win_date = prev_last_date
	Settings.best_times = prev_best
