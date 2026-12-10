class_name Entry
extends PanelContainer

const COLOR_GOLD := Color(0.909804, 0.658824, 0.219608, 1.0)
const COLOR_SILVER := Color(0.580392, 0.639216, 0.721569, 1.0)
const COLOR_BRONZE := Color(0.803922, 0.498039, 0.196078, 1.0)
const COLOR_RANK_BG := Color(0.909804, 0.933333, 0.964706, 1.0)
const COLOR_RANK_TEXT := Color(0.101961, 0.133333, 0.188235, 1.0)
const COLOR_ROW_BG := Color(1.0, 1.0, 1.0, 1.0)
const COLOR_ROW_BORDER := Color(0.886275, 0.909804, 0.941176, 1.0)
const COLOR_HIGHLIGHT_BG := Color(0.992157, 0.952941, 0.862745, 1.0)

@onready var _rank_label: Label = $Row/RankBadge
@onready var _player_label: Label = $Row/PlayerID
@onready var _score_label: Label = $Row/Score


func _ready() -> void:
	_apply_row_style(false)


func set_entry(player_id: String, score: String, rank: int = 0, is_current_player: bool = false) -> void:
	_player_label.text = "%s (You)" % player_id if is_current_player else player_id
	var time: int = score.to_int()
	_score_label.text = BoardGUI.format_time(time)
	_apply_rank_badge(rank)
	_apply_row_style(is_current_player)


func _apply_rank_badge(rank: int) -> void:
	if rank <= 0:
		_rank_label.visible = false
		return
	_rank_label.visible = true
	_rank_label.text = "#%d" % rank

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
			badge.bg_color = COLOR_RANK_BG
			text_color = COLOR_RANK_TEXT

	_rank_label.add_theme_stylebox_override("normal", badge)
	_rank_label.add_theme_color_override("font_color", text_color)


func _apply_row_style(is_current_player: bool) -> void:
	var panel := StyleBoxFlat.new()
	panel.set_corner_radius_all(10)
	panel.content_margin_left = 10.0
	panel.content_margin_right = 12.0
	panel.content_margin_top = 8.0
	panel.content_margin_bottom = 8.0
	if is_current_player:
		panel.bg_color = COLOR_HIGHLIGHT_BG
		panel.border_width_left = 4
		panel.border_width_top = 1
		panel.border_width_right = 1
		panel.border_width_bottom = 1
		panel.border_color = COLOR_GOLD
	else:
		panel.bg_color = COLOR_ROW_BG
		panel.set_border_width_all(1)
		panel.border_color = COLOR_ROW_BORDER
	add_theme_stylebox_override("panel", panel)
