class_name MainMenu
extends Control

signal start_requested(board: int, cols: int, rows: int, mine_perc: float, board_wrap: bool, board_seed: String, is_daily: bool)
signal settings_requested
signal wrap_mode_changed(wrap: bool)

## Canonical board indices stay Triangle=0, Square=1, Hexagon=2 because they
## are persisted in settings and select entries in Base._board_scenes.
const BOARD_TYPE_NAMES: PackedStringArray = ["Triangle", "Square", "Hexagon"]
## Display order in the menu only: Hexagon, Square, Triangle.
const BOARD_TYPE_ORDER: PackedInt32Array = [2, 1, 0]
const BOARD_MODE_NAMES: PackedStringArray = ["Solid", "Wrap"]
const DIFFICULTY_CHIPS: PackedStringArray = ["Easy", "Medium", "Hard"]

const DAILY_TIME_URL: String = "https://timeapi.io/api/v1/time/current/utc"
const DAILY_TIME_TIMEOUT: float = 3.0

const DAILY_MIN_SIZE: int = 10
const DAILY_MAX_SIZE: int = 25
const DAILY_MIN_MINES: float = 0.10
const DAILY_MAX_MINES: float = 0.20

@onready var _background: ColorRect = $Background
@onready var _title_label: Label = $TopBar/TitleLabel
@onready var _help_button: Button = $TopBar/HelpButton
@onready var _settings_button: Button = $TopBar/SettingsButton
@onready var _account_button: Button = $TopBar/AccountButton
@onready var _daily_label: Label = $CenterContainer/Panel/DailyCard/DailyVBox/DailyLabel
@onready var _daily_summary: Label = $CenterContainer/Panel/DailyCard/DailyVBox/DailySummary
@onready var _streak_badge: Label = $CenterContainer/Panel/DailyCard/DailyVBox/StreakBadge
@onready var _daily_button: Button = $CenterContainer/Panel/DailyCard/DailyVBox/DailyPlayRow/DailyChallenge
@onready var _leaderboard_button: Button = $CenterContainer/Panel/DailyCard/DailyVBox/DailyPlayRow/LeaderboardButton
@onready var _https: HTTPRequest = $CenterContainer/Panel/DailyCard/DailyVBox/DailyPlayRow/DailyChallenge/HTTPRequest
@onready var _board_type_buttons: Array[Button] = [
	$CenterContainer/Panel/SettingsCard/SettingsVBox/BoardTypeButtons/HexagonButton,
	$CenterContainer/Panel/SettingsCard/SettingsVBox/BoardTypeButtons/SquareButton,
	$CenterContainer/Panel/SettingsCard/SettingsVBox/BoardTypeButtons/TriangleButton,
]
@onready var _difficulty_buttons: Array[Button] = [
	$CenterContainer/Panel/SettingsCard/SettingsVBox/DifficultyButtons/EasyButton,
	$CenterContainer/Panel/SettingsCard/SettingsVBox/DifficultyButtons/MediumButton,
	$CenterContainer/Panel/SettingsCard/SettingsVBox/DifficultyButtons/HardButton,
]
@onready var _edges_buttons: Array[Button] = [
	$CenterContainer/Panel/SettingsCard/SettingsVBox/EdgesPlayRow/EdgesButtons/SolidButton,
	$CenterContainer/Panel/SettingsCard/SettingsVBox/EdgesPlayRow/EdgesButtons/WrapButton,
]
@onready var _difficulty_summary: Label = $CenterContainer/Panel/SettingsCard/SettingsVBox/DifficultySummary
@onready var _start_button: Button = $CenterContainer/Panel/SettingsCard/SettingsVBox/EdgesPlayRow/StartButton
@onready var _theme_button: Button = $ThemeButton



func _ready() -> void:
	_apply_theme_colors()
	if Engine.is_editor_hint():
		return
	GlobalState.theme_changed.connect(_apply_theme_colors)
	Settings.setting_changed.connect(_on_setting_changed)
	Talo.players.identified.connect(func(_alias: TaloPlayerAlias) -> void: _update_account_button())
	visibility_changed.connect(_on_visibility_changed)
	_sync_from_global_state()
	_update_account_button()
	_connect_signals()
	_https.timeout = DAILY_TIME_TIMEOUT
	_update_daily_date_label()


func _apply_theme_colors() -> void:
	_background.color = GlobalState.scheme.background
	_sync_selection_buttons()
	_update_difficulty_summary()
	_refresh_theme_button()


func _connect_signals() -> void:
	_start_button.pressed.connect(_on_start)
	_theme_button.pressed.connect(_on_theme_button_pressed)
	_daily_button.pressed.connect(_on_daily)
	_leaderboard_button.pressed.connect(_on_leaderboard)
	_settings_button.pressed.connect(_on_settings)
	_help_button.pressed.connect(_on_help)
	_account_button.pressed.connect(_on_account)
	_https.request_completed.connect(_on_request_completed)
	for i: int in _board_type_buttons.size():
		_board_type_buttons[i].pressed.connect(_on_board_type_selected.bind(i))
	for i: int in _difficulty_buttons.size():
		_difficulty_buttons[i].pressed.connect(_on_difficulty_selected.bind(i))
	for i: int in _edges_buttons.size():
		_edges_buttons[i].pressed.connect(_on_edges_selected.bind(i))


func _sync_from_global_state() -> void:
	_sync_selection_buttons()
	_update_difficulty_summary()
	_update_streak_badge()


func _sync_selection_buttons() -> void:
	var board_display_index: int = BOARD_TYPE_ORDER.find(GlobalState.selected_board)
	_style_button_group(_board_type_buttons, board_display_index if board_display_index >= 0 else 0)

	var diff: String = GlobalState.get_difficulty()
	var diff_index: int = DIFFICULTY_CHIPS.find(diff)
	if diff_index < 0:
		diff_index = 1  # default Medium
	_style_button_group(_difficulty_buttons, diff_index)

	var edge_index: int = 1 if GlobalState.board_wrap else 0
	_style_button_group(_edges_buttons, edge_index)


func _style_button_group(buttons: Array[Button], selected_index: int) -> void:
	var active_bg: Color = GlobalState.scheme.hud_text
	var active_fg: Color = GlobalState.scheme.inverse_text
	var inactive_bg: Color = GlobalState.scheme.accent
	var inactive_fg: Color = GlobalState.scheme.hud_text

	for i: int in buttons.size():
		var btn: Button = buttons[i]
		var active: bool = i == selected_index
		var bg: Color = active_bg if active else inactive_bg
		var fg: Color = active_fg if active else inactive_fg
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = bg
		style.set_corner_radius_all(8)
		style.content_margin_left = 8
		style.content_margin_right = 8
		style.content_margin_top = 6
		style.content_margin_bottom = 6
		var hover: StyleBoxFlat = style.duplicate()
		hover.bg_color = bg.lightened(0.08)
		var pressed: StyleBoxFlat = style.duplicate()
		pressed.bg_color = bg.darkened(0.08)
		btn.add_theme_stylebox_override("normal", style)
		btn.add_theme_stylebox_override("hover", hover)
		btn.add_theme_stylebox_override("pressed", pressed)
		btn.add_theme_stylebox_override("disabled", style)
		btn.add_theme_stylebox_override("focus", style)
		btn.add_theme_color_override("font_color", fg)
		btn.add_theme_color_override("font_pressed_color", fg)
		btn.add_theme_color_override("font_hover_color", fg)
		btn.add_theme_color_override("font_disabled_color", fg)

func _on_board_type_selected(index: int) -> void:
	if index < 0 or index >= BOARD_TYPE_ORDER.size():
		return
	GlobalState.selected_board = BOARD_TYPE_ORDER[index]
	_sync_selection_buttons()
	Settings.save_menu_state()


func _on_difficulty_selected(index: int) -> void:
	GlobalState.apply_difficulty(DIFFICULTY_CHIPS[index])
	_sync_selection_buttons()
	_update_difficulty_summary()
	Settings.save_menu_state()


func _on_edges_selected(index: int) -> void:
	GlobalState.board_wrap = index == 1
	_sync_selection_buttons()
	wrap_mode_changed.emit(GlobalState.board_wrap)
	Settings.save_menu_state()


func _set_chip_active(chip: Button, active: bool) -> void:
	chip.toggle_mode = true
	chip.button_pressed = active
	var accent: Color = GlobalState.scheme.accent
	var text: Color = GlobalState.scheme.hud_text
	if active:
		chip.add_theme_color_override("font_color", text)
		chip.add_theme_stylebox_override("normal", _chip_stylebox(accent))
		chip.add_theme_stylebox_override("hover", _chip_stylebox(accent.lightened(0.1)))
		chip.add_theme_stylebox_override("pressed", _chip_stylebox(accent.darkened(0.1)))
	else:
		chip.add_theme_color_override("font_color", text.darkened(0.35))
		chip.add_theme_stylebox_override("normal", _chip_stylebox(accent.lightened(0.45)))
		chip.add_theme_stylebox_override("hover", _chip_stylebox(accent.lightened(0.5)))
		chip.add_theme_stylebox_override("pressed", _chip_stylebox(accent.lightened(0.4)))


func _update_difficulty_summary() -> void:
	var mines: int = max(1, int(round(GlobalState.board_cols * GlobalState.board_rows * GlobalState.bomb_percentage)))
	var summary: String = "%d×%d · %d mines" % [GlobalState.board_cols, GlobalState.board_rows, mines]
	var diff: String = GlobalState.get_difficulty()
	var best: int = Settings.best_times.get(diff, -1)
	if best >= 0:
		summary += " · Best %s" % BoardGUI.format_time(best)
	_difficulty_summary.text = summary


func _update_streak_badge() -> void:
	if Settings.daily_streak > 0:
		_streak_badge.text = "🔥 %d-day streak" % Settings.daily_streak
	elif Settings.games_won > 0:
		_streak_badge.text = "%d wins · %d%% win rate" % [Settings.games_won, roundi(100.0 * Settings.games_won / maxi(1, Settings.games_played))]
	else:
		_streak_badge.text = "Same puzzle for everyone"


func _chip_stylebox(color: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_right = 8
	style.corner_radius_bottom_left = 8
	return style


func _on_start() -> void:
	start_requested.emit(GlobalState.selected_board, GlobalState.board_cols, GlobalState.board_rows, GlobalState.bomb_percentage, GlobalState.board_wrap, GlobalState.board_seed, false)

func _on_daily() -> void:
	if _https.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	# Web builds can't reach the time API (it sends no CORS headers), so they
	# use the device clock straight away. Elsewhere, if the request can't
	# even be sent, fall back the same way.
	if OS.has_feature("web") or _https.request(DAILY_TIME_URL) != OK:
		_start_daily(Time.get_date_string_from_system(true))


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var date: String = Time.get_date_string_from_system(true)
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		var json: Variant = JSON.parse_string(body.get_string_from_utf8())
		if json is Dictionary and json.get("utc_time") is String:
			date = (json["utc_time"] as String).split("T")[0]
	_start_daily(date)

## Starts the daily challenge for [param date] (YYYY-MM-DD). The date is the
## seed for both the board settings and the mine layout. It's passed to the
## game only, never stored in [member GlobalState.board_seed], so the menu's
## own seed (and the next PLAY) are left as the player set them.
func _start_daily(date: String) -> void:
	var spec: Dictionary = daily_spec_for_date(date)
	start_requested.emit(spec.board, spec.cols, spec.rows, spec.bomb_percentage, true, spec.seed, true)


func _update_daily_date_label() -> void:
	var date: Dictionary = Time.get_datetime_dict_from_system(false)
	var month_names: PackedStringArray = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	var weekday_names: PackedStringArray = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
	_daily_label.text = "DAILY CHALLENGE · %s %d %s" % [weekday_names[date.weekday], date.day, month_names[date.month - 1]]
	_update_daily_preview()


func _update_daily_preview() -> void:
	# Use today's UTC date as the daily seed to preview the same board
	# the user will play when tapping PLAY DAILY.
	_daily_summary.text = daily_summary_text(Time.get_date_string_from_system(true))


## Deterministic daily board configuration for [param date] (YYYY-MM-DD).
static func daily_spec_for_date(date: String) -> Dictionary:
	var rng: RandomNumberGenerator = _daily_rng_for_date(date)
	var selected_board: int = rng.randi_range(0, BOARD_TYPE_NAMES.size() - 1)
	var board_rows: int = rng.randi_range(DAILY_MIN_SIZE, DAILY_MAX_SIZE)
	var board_cols: int = rng.randi_range(DAILY_MIN_SIZE, DAILY_MAX_SIZE)
	var bomb_percentage: float = rng.randf_range(DAILY_MIN_MINES, DAILY_MAX_MINES)
	var mines: int = max(1, int(round(board_cols * board_rows * bomb_percentage)))
	return {
		"seed": date.strip_edges().to_upper(),
		"board": selected_board,
		"cols": board_cols,
		"rows": board_rows,
		"bomb_percentage": bomb_percentage,
		"mines": mines,
	}


## Human-readable summary of the daily board for [param date] (YYYY-MM-DD).
static func daily_summary_text(date: String) -> String:
	var spec: Dictionary = daily_spec_for_date(date)
	var board_name: String = BOARD_TYPE_NAMES[spec.board].to_lower()
	return "%s grid · %d×%d · %d mines" % [board_name, spec.cols, spec.rows, spec.mines]


static func _daily_rng_for_date(date: String) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var seed_text: String = date.strip_edges().to_upper()
	# Match GlobalState.get_seed_value() exactly so preview and play use the same RNG sequence.
	var seed_value: int = absi(seed_text.hash()) if not seed_text.is_empty() else 0
	rng.seed = seed_value
	return rng


func _on_leaderboard() -> void:
	var container := get_tree().root.find_child("ScreensContainer", true, false) as Control
	if container:
		var lb: LeaderboardScreen = load("res://Scenes/Menu/LeaderboardScreen.tscn").instantiate()
		lb.play_day_requested.connect(_start_daily)
		container.add_child(lb)


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key == "menu_state":
		_sync_from_global_state()


func _on_visibility_changed() -> void:
	if visible:
		_update_streak_badge()
		_update_difficulty_summary()
		_update_account_button()


func _update_account_button() -> void:
	if not is_instance_valid(_account_button):
		return
	var signed_in := Talo.current_alias != null and Talo.current_alias.service == "talo"
	_account_button.visible = true
	_account_button.text = "👤 %s" % Talo.current_alias.identifier if signed_in else "👤 Account"


func _on_account() -> void:
	var container := get_tree().root.find_child("ScreensContainer", true, false) as Control
	if container:
		var acct: AccountScreen = load("res://Scenes/Menu/AccountScreen.tscn").instantiate()
		acct.tree_exited.connect(_update_account_button)
		container.add_child(acct)


func _on_settings() -> void:
	settings_requested.emit()


func _on_help() -> void:
	var container := get_tree().root.find_child("ScreensContainer", true, false) as Control
	if container:
		container.add_child(load("res://Scenes/Menu/HowToPlay.tscn").instantiate())


func _on_theme_button_pressed() -> void:
	var container := get_tree().root.find_child("ScreensContainer", true, false) as Control
	if container:
		container.add_child(ThemePicker.new())


func _refresh_theme_button() -> void:
	if not is_instance_valid(_theme_button):
		return
	for child: Node in _theme_button.get_children():
		child.queue_free()

	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.988, 0.992, 1.0, 1)
	style.set_corner_radius_all(22)
	style.set_border_width_all(1)
	style.border_color = Color(0.84, 0.88, 0.94, 1)
	style.shadow_color = Color(0.08, 0.12, 0.2, 0.1)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0, 3)
	var hover: StyleBoxFlat = style.duplicate()
	hover.bg_color = Color(0.94, 0.96, 0.99, 1)
	_theme_button.add_theme_stylebox_override("normal", style)
	_theme_button.add_theme_stylebox_override("hover", hover)
	_theme_button.add_theme_stylebox_override("pressed", hover)
	_theme_button.add_theme_stylebox_override("focus", style)

	var pad: MarginContainer = MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	_theme_button.add_child(pad)

	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	pad.add_child(row)

	row.add_child(ThemePicker.make_dots_row(ThemePicker.preview_colors(GlobalState.scheme), 13))

	var lbl: Label = Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = ThemePicker.label_for_key(GlobalState.selected_scheme)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 14)
	row.add_child(lbl)
