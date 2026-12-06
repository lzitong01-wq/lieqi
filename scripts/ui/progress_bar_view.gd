class_name MatchProgress
extends Control
## 顶部进度条：左侧为我方占比（我方个体 / 双方总数），右侧为敌方占比。

var player_count := 0
var enemy_count := 0

var _bg: StyleBoxFlat
var _mine: StyleBoxFlat
var _foe: StyleBoxFlat
var _pill: StyleBoxFlat


func _ready() -> void:
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg = StyleBoxFlat.new()
	_bg.bg_color = Color("#0F2029")
	_bg.set_corner_radius_all(12)
	_bg.border_color = Color(1.0, 1.0, 1.0, 0.10)
	_bg.set_border_width_all(1)
	_mine = StyleBoxFlat.new()
	_mine.bg_color = Color("#DCEFF2")
	_mine.set_corner_radius_all(10)
	_foe = StyleBoxFlat.new()
	_foe.bg_color = Color("#5B3A6E")
	_foe.set_corner_radius_all(10)
	_pill = StyleBoxFlat.new()
	_pill.bg_color = Color(0.04, 0.07, 0.09, 0.72)
	_pill.set_corner_radius_all(10)


func set_counts(player_cells: int, enemy_cells: int) -> void:
	player_count = maxi(0, player_cells)
	enemy_count = maxi(0, enemy_cells)
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_style_box(_bg, rect)
	var total := player_count + enemy_count
	if total > 0:
		var frac := float(player_count) / float(total)
		var inner := rect.grow(-1.0)
		var mine_w := inner.size.x * frac
		if mine_w > 1.0:
			draw_style_box(_mine, Rect2(inner.position, Vector2(mine_w, inner.size.y)))
		if mine_w < inner.size.x - 1.0:
			draw_style_box(_foe, Rect2(inner.position + Vector2(mine_w, 0),
				Vector2(inner.size.x - mine_w, inner.size.y)))
		var split_x := inner.position.x + mine_w
		draw_line(Vector2(split_x, inner.position.y + 2), Vector2(split_x, inner.position.y + inner.size.y - 2),
			Color(0.05, 0.08, 0.10, 0.65), 2.0)
	# 数值以深色药丸衬底，保证在亮/暗两段上都清晰
	var font := UIKit.font_bold()
	var fs := 16
	var text := "我方 %d  ·  侵蚀 %d" % [player_count, enemy_count]
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var pill_size := Vector2(text_size.x + 24.0, 26.0)
	var pill_pos := Vector2((size.x - pill_size.x) * 0.5, (size.y - pill_size.y) * 0.5)
	draw_style_box(_pill, Rect2(pill_pos, pill_size))
	var pos := Vector2(pill_pos.x + 12.0, pill_pos.y + pill_size.y * 0.5 + fs * 0.36)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.95, 0.97, 0.98, 0.96))

