## The leaderboard overlay is built from Scenes/Menu/LeaderboardScreen.tscn.
## Network fetch is not exercised here (auto_load = false): the test checks
## the screen's states (loading/error/rows) and the main-menu wiring.
extends TestCase

const SCREEN_SCENE: String = "res://Scenes/Menu/LeaderboardScreen.tscn"


func _ready() -> void:
	print("\n=== test_leaderboard_screen ===")
	await run()
	_report()


func run() -> void:
	var screen: LeaderboardScreen = load(SCREEN_SCENE).instantiate()
	screen.auto_load = false
	add_child(screen)
	await get_tree().process_frame

	assert_true(screen._status.visible, "Screen starts with a visible status label")
	assert_false(screen._retry.visible, "Retry is hidden before any error")
	assert_true(screen._date_subtitle.text.ends_with("· UTC"), "Date subtitle shows UTC day")
	assert_eq(
		LeaderboardScreen.format_utc_subtitle({"weekday": 4, "day": 10, "month": 12}),
		"Thu 10 Dec · UTC",
		"UTC subtitle formats weekday, day, and month"
	)
	var opts: LeaderboardsAPI.GetEntriesOptions = LeaderboardScreen.build_daily_options("2026-12-10")
	assert_eq(opts.prop_key, "date", "Daily query filters by date prop")
	assert_eq(opts.prop_value, "2026-12-10", "Daily query uses the requested UTC date")

	# Past-day navigation, clamping, summary, and Play This Day
	var today_date: String = screen.daily_date
	assert_true(screen._next_day.disabled, "Next day is disabled on today's leaderboard")
	assert_eq(screen._daily_summary.text, MainMenu.daily_summary_text(today_date),
		"Daily summary matches MainMenu spec for today")
	screen._prev_day.pressed.emit()
	await get_tree().process_frame
	assert_false(screen._next_day.disabled, "Stepping back enables Next day")
	var yesterday_date: String = screen.daily_date
	assert_eq(screen._daily_summary.text, MainMenu.daily_summary_text(yesterday_date),
		"Daily summary updates to yesterday's board spec")
	screen.select_date("2099-01-01")
	assert_eq(screen.daily_date, today_date, "Future dates clamp to today UTC")
	assert_true(screen._next_day.disabled, "Next day is disabled again on today")

	var played_dates: Array[String] = []
	screen.play_day_requested.connect(func(d: String) -> void: played_dates.append(d))
	screen.select_date(yesterday_date)
	screen._play_day.pressed.emit()
	await get_tree().process_frame
	assert_eq(played_dates, [yesterday_date] as Array[String], "Play This Day emits selected past date")
	assert_true(not is_instance_valid(screen) or not screen.is_inside_tree(), "Play This Day closes leaderboard")

	screen = load(SCREEN_SCENE).instantiate()
	screen.auto_load = false
	add_child(screen)
	await get_tree().process_frame

	screen._add_row("alice", "125", 1, false)
	screen._add_row("bob", "65", 2, false)
	screen._add_row("luca", "102", 3, true)
	await get_tree().process_frame
	assert_eq(screen._list.get_child_count(), 3, "Three entries are rendered")
	var row: Entry = screen._list.get_child(0)
	assert_eq(row._player_label.text, "alice", "Row shows the player alias")
	assert_eq(row._score_label.text, "2:05", "Row formats the score as m:ss")
	assert_true(row._rank_label.visible and row._rank_label.text == "#1", "First row shows #1 rank badge")
	var me_row: Entry = screen._list.get_child(2)
	assert_eq(me_row._player_label.text, "luca (You)", "Current player row appends (You)")
	assert_eq(me_row._rank_label.text, "#3", "Current player row shows #3 rank badge")
	var me_panel: StyleBoxFlat = me_row.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(me_panel.bg_color, Entry.get_highlight_bg(), "Current player row uses highlight background")

	screen._show_error("boom")
	assert_eq(screen._status.text, "boom", "Error message is displayed")
	assert_true(screen._retry.visible, "Retry is offered when loading fails")
	assert_true(screen._retry.pressed.is_connected(screen._load), "Retry reloads the leaderboard")

	screen._back.pressed.emit()
	await get_tree().process_frame
	assert_true(not is_instance_valid(screen) or not screen.is_inside_tree(), "Back closes the leaderboard screen")

	# Main-menu wiring: tapping Leaderboard adds the overlay to ScreensContainer.
	var container := Control.new()
	container.name = "ScreensContainer"
	add_child(container)
	var menu: MainMenu = load("res://Scenes/Menu/MainMenu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame

	menu._on_leaderboard()
	assert_eq(container.get_child_count(), 1, "Leaderboard button opens one overlay")
	assert_true(container.get_child(0) is LeaderboardScreen, "The overlay is the leaderboard screen")

	# Free immediately so the real fetch never starts.
	container.get_child(0).free()
	menu.free()
	container.free()
