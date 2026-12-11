extends Control

@onready var _final_title: Label = $BlurPanel/CenterContainer/VBoxContainer/MainTitle
@onready var _final_recap: Label = $BlurPanel/CenterContainer/VBoxContainer/RecapLabel
@onready var _leaderboard_box: BoxContainer = $BlurPanel/CenterContainer/VBoxContainer/LeaderBoard
@onready var _score_status: Label = $BlurPanel/CenterContainer/VBoxContainer/LeaderBoard/ScoreStatus
@onready var _score_button: Button = $BlurPanel/CenterContainer/VBoxContainer/LeaderBoard/ScoreButton
@onready var _leaderboard_scroll: ScrollContainer = $BlurPanel/CenterContainer/VBoxContainer/ScrollContainer
@onready var _leaderboard: VBoxContainer = $BlurPanel/CenterContainer/VBoxContainer/ScrollContainer/Leaderboard

@export var _entry: PackedScene

## Emitted when the player presses the reset button.
signal reset

## Emitted when the player presses Continue after losing a daily challenge.
signal continue_requested

const TALO_LEADERBOARD : String = "daily"
var time = 0;

func _ready() -> void:
	%BackToMenu.pressed.connect(_reset)
	%Continue.pressed.connect(continue_requested.emit)
	_score_status.text = "Account required to submit"
	_score_button.text = "Submit score"
	_score_button.pressed.connect(_submit_score)
	Talo.players.identified.connect(_on_player_identified)
	$BlurPanel.gui_input.connect(_on_panel_gui_input)

## Wheel and pan-gesture events pass through MOUSE_FILTER_STOP controls
## unless one accepts them (that's how nested scroll areas work). The
## leaderboard stops accepting them once it reaches its end, so without
## this they'd fall through to the camera and zoom the board behind.
func _on_panel_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventGesture:
		accept_event()

## Shows the result of a game. Only the daily challenge has a leaderboard:
## its entries are shown win or lose, but a score can only be submitted
## after a win. A lost daily can be continued: retried until it's won.
var _daily_date: String = ""
var _is_daily: bool = false


func _is_today_daily() -> bool:
	return _is_daily and _daily_date == Time.get_date_string_from_system(true)


func game_finished(is_win: bool, _time: int, _mines: int, _defused: int, is_daily: bool = false, daily_date: String = "") -> void:
	time = _time
	_is_daily = is_daily
	_daily_date = daily_date if not daily_date.is_empty() else Time.get_date_string_from_system(true)
	var is_today_daily: bool = _is_today_daily()
	_final_title.text = "Good job!" if is_win else "Oh no!"
	$BlurPanel.modulate.a = 0.0
	create_tween().tween_property($BlurPanel, "modulate:a", 1.0, 0.18)
	var time_text: String = BoardGUI.format_time(_time)
	%Continue.visible = is_daily and not is_win
	_leaderboard_box.visible = is_today_daily and is_win
	_leaderboard_scroll.visible = is_daily
	if is_win:
		_final_recap.text = "All %d mines found in %s" % [_mines, time_text]
	else:
		_final_recap.text = "%d of %d mines found in %s" % [_defused, _mines, time_text]
	if is_daily:
		_refresh_leaderboard()
		if is_today_daily:
			var signed_in := Talo.current_alias != null and Talo.current_alias.service == "talo"
			_score_button.text = "Retry score" if signed_in else "Sign in to submit"
			_score_status.text = "Signed in as %s" % Talo.current_alias.identifier if signed_in else "Account required to submit"
			if is_win and signed_in:
				_score_status.text = "Signed in as %s · submitting score…" % Talo.current_alias.identifier
				call_deferred("_submit_score")

func _reset() -> void:
	reset.emit()

var _score_submission_pending := false


func _submit_score() -> void:
	if not _is_today_daily():
		return
	if Talo.current_alias == null or Talo.current_alias.service != "talo":
		_score_submission_pending = true
		var container := get_tree().root.find_child("ScreensContainer", true, false) as Control
		if container:
			container.add_child(load("res://Scenes/Menu/AccountScreen.tscn").instantiate())
		return
	_score_submission_pending = false
	_score_button.disabled = true
	var result = await Talo.leaderboards.add_entry(TALO_LEADERBOARD, time, { "date": _daily_date })
	_score_button.disabled = false
	_score_button.text = "Score submitted" if result.success else "Retry score"
	_score_status.text = "Score submitted" if result.success else "Score submission failed. Tap to retry."
	_refresh_leaderboard()


func _on_player_identified(alias: TaloPlayerAlias) -> void:
	if _score_submission_pending and alias.service == "talo":
		await get_tree().process_frame
		await _submit_score()

func _refresh_leaderboard() -> void:
	# Drop the previous game's rows (and the scene's placeholder row) first.
	for child in _leaderboard.get_children():
		child.queue_free()

	var opts: LeaderboardsAPI.GetEntriesOptions = LeaderboardsAPI.GetEntriesOptions.new()
	opts.prop_key = "date"
	opts.prop_value = _daily_date
	var leaderboard = await Talo.leaderboards.get_entries(TALO_LEADERBOARD, opts)
	if leaderboard == null:  # offline or request failed
		return

	for result in leaderboard.entries:
		var entry_instance: Entry = _entry.instantiate()
		_leaderboard.add_child(entry_instance)
		var player_id: String = result.player_alias.identifier if result.player_alias else "Unknown"
		var score: String = str(int(result.score))
		entry_instance.set_entry(player_id, score)
