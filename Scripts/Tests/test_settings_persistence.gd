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

	# Daily streak UTC date arithmetic and progression.
	assert_eq(Settings.previous_utc_date("2026-03-01"), "2026-02-28",
		"previous_utc_date crosses month boundaries cleanly")
	assert_eq(Settings.previous_utc_date("2026-01-01"), "2025-12-31",
		"previous_utc_date crosses year boundaries cleanly")

	var orig_streak: int = Settings.daily_streak
	var orig_date: String = Settings.last_daily_win_date
	Settings.daily_streak = 0
	Settings.last_daily_win_date = ""
	assert_eq(Settings.get_active_daily_streak("2026-12-10"), 0, "Empty streak reports 0")
	assert_eq(Settings.record_daily_win("2026-12-08"), 1, "First daily win starts a 1-day streak")
	assert_eq(Settings.record_daily_win("2026-12-08"), 1, "Repeating same-day win does not double count")
	assert_eq(Settings.record_daily_win("2026-12-09"), 2, "Consecutive UTC win increments streak")
	assert_eq(Settings.get_active_daily_streak("2026-12-10"), 2, "Yesterday's win keeps streak active today")
	assert_eq(Settings.get_active_daily_streak("2026-12-11"), 0, "Skipping a day expires the active streak")
	assert_eq(Settings.record_daily_win("2026-12-12"), 1, "Win after a gap resets streak to 1")
	Settings.daily_streak = orig_streak
	Settings.last_daily_win_date = orig_date
