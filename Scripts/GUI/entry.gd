class_name Entry
extends PanelContainer

const COLOR_GOLD := Color(0.909804, 0.658824, 0.219608, 1.0)
const COLOR_SILVER := Color(0.580392, 0.639216, 0.721569, 1.0)
const COLOR_BRONZE := Color(0.803922, 0.498039, 0.196078, 1.0)

@onready var _rank_label: Label = $Row/RankBadge
@onready var _player_label: Label = $Row/PlayerID
@onready var _score_label: Label = $Row/Score

var _rank: int = 0
var _is_current_player: bool = false


func _ready() -> void:
	_apply_row_style(false)
	GlobalState.theme_changed.connect(_on_theme_changed)


func _exit_tree() -> void:
	if GlobalState.theme_changed.is_connected(_on_theme_changed):
		GlobalState.theme_changed.disconnect(_on_theme_changed)


func set_entry(player_id: String, score: String, rank: int = 0, is_current_player: bool = false) -> void:
	_rank = rank
	_is_current_player = is_current_player
	_player_label.text = "%s (You)" % player_id if is_current_player else player_id
	var time: int = score.to_int()
	_score_label.text = BoardGUI.format_time(time)
	_apply_rank_badge(rank)
	_apply_row_style(is_current_player)


static func get_highlight_bg() -> Color:
	var s: ColorScheme = GlobalState.scheme
	return s.surface.lerp(s.primary, 0.16)


func _on_theme_changed() -> void:
	_apply_rank_badge(_rank)
	_apply_row_style(_is_current_player)


func _apply_rank_badge(rank: int) -> void:
	if rank <= 0:
		_rank_label.visible = false
		return
	_rank_label.visible = true
	_rank_label.text = "#%d" % rank

	var s: ColorScheme = GlobalState.scheme
	var badge := StyleBoxFlat.new()
	badge.set_corner_radius_all(12)
	badge.content_margin_left = 6.0
	badge.content_margin_right = 6.0
	badge.content_margin_top = 2.0
	badge.content_margin_bottom = 2.0

	var text_color := Color.WHITE
	match rank:
		1:
			badge.bg_color = COLOR_GOLD
		2:
			badge.bg_color = COLOR_SILVER
		3:
			badge.bg_color = COLOR_BRONZE
		_:
			badge.bg_color = s.accent
			text_color = s.hud_text

	_rank_label.add_theme_stylebox_override("normal", badge)
	_rank_label.add_theme_color_override("font_color", text_color)


func _apply_row_style(is_current_player: bool) -> void:
	var s: ColorScheme = GlobalState.scheme
	var panel := StyleBoxFlat.new()
	panel.set_corner_radius_all(10)
	panel.content_margin_left = 10.0
	panel.content_margin_right = 12.0
	panel.content_margin_top = 8.0
	panel.content_margin_bottom = 8.0
	if is_current_player:
		panel.bg_color = get_highlight_bg()
		panel.border_width_left = 4
		panel.border_width_top = 1
		panel.border_width_right = 1
		panel.border_width_bottom = 1
		panel.border_color = s.primary
	else:
		panel.bg_color = s.surface
		panel.set_border_width_all(1)
		panel.border_color = s.border
	add_theme_stylebox_override("panel", panel)
