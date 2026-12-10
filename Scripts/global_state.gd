## Global singleton managing game configuration, board type, and full-app color schemes.
## Registered as an autoload named "GlobalState".
extends Node


## Whether the player is currently in defuse (flag) mode.
var is_defusing: bool = false

## Index of the currently selected board shape (0 = Triangle, 1 = Square, 2 = Hexagon).
var selected_board: int = 0

## Difficulty presets shown in the main menu, in cycle order. Each value
## is [rows, cols, bomb percentage 0–1]. Board settings not matching any
## preset report as "Custom" (see [method get_difficulty]).
const DIFFICULTY_NAMES: PackedStringArray = ["Easy", "Medium", "Hard"]
const DIFFICULTY_PRESETS: Dictionary = {
	"Easy": [9, 9, 0.12],
	"Medium": [16, 16, 0.16],
	"Hard": [24, 24, 0.20],
}

## Custom board dimensions, bomb density, and random seed. Editable raw
## in the debug settings; defaults are the Medium preset.
var board_rows: int = 16
var board_cols: int = 16
var bomb_percentage: float = 0.16  # 0.0 - 1.0
## Seed for a shared, repeatable board, as a short alphanumeric string
## (e.g. "ZURU7"). Empty = random board each game. A non-empty seed
## gives everyone the same layout and the same center opening.
var board_seed: String = ""

## Whether the board wraps on itself (toroidal) or has hard edges (classic).
var board_wrap: bool = true

## Ordered theme keys shown in the Settings picker.
const SCHEME_ORDER: PackedStringArray = ["modern", "midnight", "warm_paper", "forest"]
const DEFAULT_SCHEME: String = "modern"

## Available full-app color schemes, by key. See [ColorScheme] for tokens.
var color_schemes: Dictionary = {
	"modern": preload("res://Asset/ColorSchemes/modern_scheme.tres"),
	"midnight": preload("res://Asset/ColorSchemes/midnight.tres"),
	"warm_paper": preload("res://Asset/ColorSchemes/warm_paper.tres"),
	"forest": preload("res://Asset/ColorSchemes/forest.tres"),
}

## Emitted after [member selected_scheme] changes, so UI and active boards can recolor.
signal theme_changed

## Key into [member color_schemes] for the active scheme. Unknown or retired
## keys fall back gracefully to [constant DEFAULT_SCHEME].
var selected_scheme: String = DEFAULT_SCHEME:
	set(value):
		var resolved: String = value if color_schemes.has(value) else DEFAULT_SCHEME
		selected_scheme = resolved
		_apply_active_scheme()
		theme_changed.emit()

## The active color scheme.
var scheme: ColorScheme:
	get: return color_schemes[selected_scheme]


func _ready() -> void:
	_apply_active_scheme()


## Applies [member scheme] to the clear color and the live project [Theme],
## so all UI chrome (buttons, cards, labels, inputs, sliders) updates in place.
func _apply_active_scheme() -> void:
	var s: ColorScheme = scheme
	RenderingServer.set_default_clear_color(s.background)
	var theme: Theme = ThemeDB.get_project_theme()
	if theme == null:
		return

	# Primary buttons (PLAY DAILY, Account, Settings, Log in, Back)
	var btn_normal: StyleBoxFlat = _make_box(s.primary, 12, 10.0, 6.0)
	var btn_hover: StyleBoxFlat = _make_box(s.primary.lightened(0.08), 12, 10.0, 6.0)
	var btn_pressed: StyleBoxFlat = _make_box(s.primary.darkened(0.10), 12, 10.0, 6.0)
	var btn_disabled: StyleBoxFlat = _make_box(Color(s.primary.r, s.primary.g, s.primary.b, 0.45), 12, 10.0, 6.0)
	theme.set_stylebox("normal", "Button", btn_normal)
	theme.set_stylebox("hover", "Button", btn_hover)
	theme.set_stylebox("pressed", "Button", btn_pressed)
	theme.set_stylebox("disabled", "Button", btn_disabled)
	theme.set_stylebox("focus", "Button", btn_normal)
	for color_name: String in [
		"font_color", "font_hover_color", "font_pressed_color", "font_focus_color",
		"icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color",
	]:
		theme.set_color(color_name, "Button", s.primary_text)
	theme.set_color("font_disabled_color", "Button", Color(s.primary_text.r, s.primary_text.g, s.primary_text.b, 0.55))

	# Elevated surface cards (SettingsCard, AccountScreen, LeaderboardScreen, SettingsMenu)
	var surface_box: StyleBoxFlat = _make_box(s.surface, 16, 18.0, 18.0)
	surface_box.set_border_width_all(1)
	surface_box.border_color = s.border
	surface_box.shadow_color = Color(0.02, 0.04, 0.08, 0.14)
	surface_box.shadow_size = 10
	surface_box.shadow_offset = Vector2(0, 4)
	theme.set_stylebox("panel", "PanelContainer", surface_box)

	# Dark hero card (DailyCard)
	var daily_box: StyleBoxFlat = _make_box(s.card_dark, 16, 20.0, 20.0)
	daily_box.set_border_width_all(1)
	daily_box.border_color = Color(s.border.r, s.border.g, s.border.b, 0.35)
	daily_box.shadow_color = Color(0.02, 0.04, 0.08, 0.20)
	daily_box.shadow_size = 10
	daily_box.shadow_offset = Vector2(0, 4)
	theme.set_stylebox("panel", "DailyCard", daily_box)

	# Labels
	theme.set_color("font_color", "Label", s.hud_text)
	theme.set_color("font_color", "InverseLabel", s.inverse_text)
	theme.set_color("font_color", "MutedLabel", s.muted_text)

	# PlayButton (dark CTA)
	var play_normal: StyleBoxFlat = _make_box(s.card_dark, 10, 12.0, 6.0)
	var play_hover: StyleBoxFlat = _make_box(s.card_dark.lightened(0.12), 10, 12.0, 6.0)
	var play_pressed: StyleBoxFlat = _make_box(s.card_dark.darkened(0.10), 10, 12.0, 6.0)
	theme.set_stylebox("normal", "PlayButton", play_normal)
	theme.set_stylebox("hover", "PlayButton", play_hover)
	theme.set_stylebox("pressed", "PlayButton", play_pressed)
	for color_name: String in [
		"font_color", "font_hover_color", "font_pressed_color", "font_focus_color",
		"icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color",
	]:
		theme.set_color(color_name, "PlayButton", s.inverse_text)

	# TrophyButton (outlined primary)
	var trophy_normal: StyleBoxFlat = _make_box(Color(0, 0, 0, 0), 12, 8.0, 8.0)
	trophy_normal.set_border_width_all(2)
	trophy_normal.border_color = s.primary
	var trophy_hover: StyleBoxFlat = trophy_normal.duplicate()
	trophy_hover.bg_color = Color(s.primary.r, s.primary.g, s.primary.b, 0.22)
	var trophy_pressed: StyleBoxFlat = trophy_normal.duplicate()
	trophy_pressed.bg_color = Color(s.primary.r, s.primary.g, s.primary.b, 0.34)
	theme.set_stylebox("normal", "TrophyButton", trophy_normal)
	theme.set_stylebox("hover", "TrophyButton", trophy_hover)
	theme.set_stylebox("pressed", "TrophyButton", trophy_pressed)
	for color_name: String in [
		"font_color", "font_hover_color", "font_pressed_color", "font_focus_color",
		"icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color",
	]:
		theme.set_color(color_name, "TrophyButton", s.primary)

	# LineEdit & SpinBox text fields
	var input_normal: StyleBoxFlat = _make_box(s.background, 8, 10.0, 6.0)
	input_normal.set_border_width_all(1)
	input_normal.border_color = s.border
	var input_focus: StyleBoxFlat = input_normal.duplicate()
	input_focus.set_border_width_all(2)
	input_focus.border_color = s.primary
	theme.set_stylebox("normal", "LineEdit", input_normal)
	theme.set_stylebox("focus", "LineEdit", input_focus)
	theme.set_stylebox("read_only", "LineEdit", input_normal)
	theme.set_color("font_color", "LineEdit", s.hud_text)
	theme.set_color("font_placeholder_color", "LineEdit", s.muted_text)
	theme.set_color("caret_color", "LineEdit", s.primary)

	# Separators
	var sep := StyleBoxLine.new()
	sep.color = s.border
	sep.thickness = 1
	theme.set_stylebox("separator", "HSeparator", sep)

	# Sliders
	var slider_track: StyleBoxFlat = _make_box(s.accent, 4, 0.0, 3.0)
	var slider_fill: StyleBoxFlat = _make_box(s.primary, 4, 0.0, 3.0)
	theme.set_stylebox("slider", "HSlider", slider_track)
	theme.set_stylebox("grabber_area", "HSlider", slider_fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", slider_fill)


static func _make_box(color: Color, radius: int, margin_h: float, margin_v: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.content_margin_left = margin_h
	box.content_margin_right = margin_h
	box.content_margin_top = margin_v
	box.content_margin_bottom = margin_v
	return box


## Returns mine count computed from board dimensions and bomb percentage.
func get_mine_count() -> int:
	return maxi(1, roundi(board_rows * board_cols * bomb_percentage))


## Numeric seed derived from [member board_seed] for the RNG, or 0 when
## the game should be random (empty seed).
func get_seed_value() -> int:
	return absi(board_seed.hash()) if not board_seed.is_empty() else 0


## Applies a named difficulty preset to the board settings.
func apply_difficulty(difficulty: String) -> void:
	var preset: Array = DIFFICULTY_PRESETS[difficulty]
	board_rows = preset[0]
	board_cols = preset[1]
	bomb_percentage = preset[2]


## Name of the preset matching the current board settings, or "Custom".
func get_difficulty() -> String:
	for difficulty: String in DIFFICULTY_NAMES:
		var preset: Array = DIFFICULTY_PRESETS[difficulty]
		if board_rows == preset[0] and board_cols == preset[1] and is_equal_approx(bomb_percentage, preset[2]):
			return difficulty
	return "Custom"
