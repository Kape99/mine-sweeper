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
	assert_true(screen._next_day.disabled, "Next day is disabled on today's leaderboard")
	assert_true(screen._date_label.text.begins_with("Today"), "Header starts on Today")
	var today_date: String = screen._selected_date
	assert_eq(screen._daily_summary.text, MainMenu.daily_summary_text(today_date),
		"Daily summary matches MainMenu spec for today")

	var opts_today: LeaderboardsAPI.GetEntriesOptions = screen.build_entries_options()
	assert_eq(opts_today.prop_key, "date", "Query filters by date prop")
	assert_eq(opts_today.prop_value, today_date, "Query prop_value matches selected date")

	screen._prev_day.pressed.emit()
	await get_tree().process_frame
	assert_false(screen._next_day.disabled, "Stepping back enables Next day")
	assert_true(screen._date_label.text.begins_with("Yesterday"), "Header shows Yesterday after stepping back 1 day")
	var yesterday_date: String = screen._selected_date
	assert_eq(screen._daily_summary.text, MainMenu.daily_summary_text(yesterday_date),
		"Daily summary updates to yesterday's board spec")
	assert_eq(screen.build_entries_options().prop_value, yesterday_date,
		"Query prop_value updates to yesterday's date")

	screen._next_day.pressed.emit()
	await get_tree().process_frame
	assert_eq(screen._selected_date, today_date, "Stepping forward returns to today")
	assert_true(screen._next_day.disabled, "Next day is disabled again on today")

	screen.select_date("2099-01-01")
	assert_eq(screen._selected_date, today_date, "Future dates clamp to today UTC")

	var played_dates: Array[String] = []
	screen.play_day_requested.connect(func(d: String) -> void: played_dates.append(d))
	screen.select_date(yesterday_date)
	screen._play_day.pressed.emit()
	await get_tree().process_frame
	assert_eq(played_dates, [yesterday_date] as Array[String], "Play This Day emits selected past date")
	assert_true(not is_instance_valid(screen) or not screen.is_inside_tree(), "Play This Day closes leaderboard")

	# Re-instantiate for remaining row/error/back checks.
	screen = load(SCREEN_SCENE).instantiate()
	screen.auto_load = false
	add_child(screen)
	await get_tree().process_frame

	screen._add_row("alice", "125")
	screen._add_row("bob", "65")
	await get_tree().process_frame
	assert_eq(screen._list.get_child_count(), 2, "Two entries are rendered")
	var row: Entry = screen._list.get_child(0)
	assert_eq(row._player_label.text, "alice", "Row shows the player alias")
	assert_eq(row._score_label.text, "2:05", "Row formats the score as m:ss")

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
