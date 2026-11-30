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
