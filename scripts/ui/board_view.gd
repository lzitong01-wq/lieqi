class_name BoardView
extends Control
## 像素风棋盘：底板 / 格子 / 棋子 / 蘑菇 / 道具挂载点 / 提示光圈。
## 全部素材按整数倍最近邻放大，保证像素清晰、格子无缝隙。

signal cell_clicked(index: int)

const NATIVE := {8: 138, 10: 170}
const CELL := 16
const BORDER := 5

var engine: ReversiEngine
var player_color := ReversiEngine.BLACK
var legal: PackedInt32Array = PackedInt32Array()
var hint_cell := -1
var last_cell := -1
var interactive := true
var target_item := ""
var target_cells: PackedInt32Array = PackedInt32Array()

var _pulse := 0.0
var _anims := {}
var _pops := {}
var _removals := {}
var _flashes := {}
var _hover := -1
var _last_touch_msec := 0
var _board_tex: Texture2D
var _tile_normal: Texture2D
var _tile_special: Texture2D
var _piece_tex := {}
var _mushroom_tex: Texture2D
## 仅用于自动化验收：统计收到的指针事件与发出的格子点击。
var debug_events := 0
var debug_cells := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_tile_normal = UIKit.tex("res://assets/art/pixel/tiles/tile_01.png")
	_tile_special = UIKit.tex("res://assets/art/pixel/tiles/tile_02.png")
	_mushroom_tex = UIKit.tex(Catalog.MUSHROOM_TEXTURE)
	for unit in [ReversiEngine.UNIT_VILLAGER, ReversiEngine.UNIT_FROG, ReversiEngine.UNIT_DOG,
			ReversiEngine.UNIT_FOX, ReversiEngine.UNIT_WOLF]:
		_piece_tex[unit] = {
			ReversiEngine.WHITE: UIKit.tex(Catalog.piece_path(unit, ReversiEngine.WHITE)),
			ReversiEngine.BLACK: UIKit.tex(Catalog.piece_path(unit, ReversiEngine.BLACK)),
		}
	_apply_min_size()


func _apply_min_size() -> void:
	if engine != null and engine.n > 0:
		custom_minimum_size = Vector2(320, 320)


func set_engine(e: ReversiEngine, side: int) -> void:
	engine = e
	player_color = side
	_anims.clear()
	_pops.clear()
	_removals.clear()
	_flashes.clear()
	last_cell = -1
	hint_cell = -1
	legal = PackedInt32Array()
	_board_tex = UIKit.tex("res://assets/art/pixel/boards/board_%d.png" % (8 if e.n == 8 else 10))
	queue_redraw()


func set_legal(moves: PackedInt32Array) -> void:
	legal = moves
	queue_redraw()


func set_hint(cell: int) -> void:
	hint_cell = cell
	queue_redraw()


func clear_hint() -> void:
	hint_cell = -1
	queue_redraw()


func set_target(item: String, cells: PackedInt32Array) -> void:
	target_item = item
	target_cells = cells
	queue_redraw()


func clear_target() -> void:
	target_item = ""
	target_cells = PackedInt32Array()
	queue_redraw()


func mark_last(cell: int) -> void:
	last_cell = cell
	queue_redraw()


func animate_place(cell: int, special: bool = false) -> void:
	_pops[cell] = {"t": 0.0, "dur": 0.20}
	if special:
		_flashes[cell] = {"t": 0.0, "dur": 0.65}
	queue_redraw()


func animate_flips(cells: PackedInt32Array, stagger: float = 0.035) -> void:
	for i in cells.size():
		_anims[cells[i]] = {"t": -stagger * i, "dur": 0.30}
	queue_redraw()


func animate_destroy(cells: PackedInt32Array, color: int, units: Dictionary = {}, colors: Dictionary = {}) -> void:
	for c in cells:
		_removals[c] = {
			"t": 0.0, "dur": 0.34,
			"color": int(colors.get(c, color)),
			"unit": int(units.get(c, ReversiEngine.UNIT_VILLAGER)),
		}
	queue_redraw()


func animate_shield_break(cell: int) -> void:
	_flashes[cell] = {"t": 0.0, "dur": 0.5}
	queue_redraw()


func snap() -> void:
	_anims.clear()
	_pops.clear()
	_removals.clear()
	_flashes.clear()
	queue_redraw()


func anim_busy() -> bool:
	return not _anims.is_empty() or not _pops.is_empty() or not _removals.is_empty()


func _process(delta: float) -> void:
	var busy := false
	for key in _anims.keys():
		var a: Dictionary = _anims[key]
		a["t"] += delta / float(a["dur"])
		if a["t"] >= 1.0:
			_anims.erase(key)
		else:
			busy = true
	for key in _pops.keys():
		var p: Dictionary = _pops[key]
		p["t"] += delta / float(p["dur"])
		if p["t"] >= 1.0:
			_pops.erase(key)
		else:
			busy = true
	for key in _removals.keys():
		var r: Dictionary = _removals[key]
		r["t"] += delta / float(r["dur"])
		if r["t"] >= 1.0:
			_removals.erase(key)
		else:
			busy = true
	for key in _flashes.keys():
		var f: Dictionary = _flashes[key]
		f["t"] += delta / float(f["dur"])
		if f["t"] >= 1.0:
			_flashes.erase(key)
		else:
			busy = true
	_pulse = fmod(_pulse + delta * 2.2, TAU)
	if busy or not legal.is_empty() or not target_cells.is_empty() or hint_cell >= 0 or _has_self_converting():
		queue_redraw()


# ------------------------------------------------------------------ 几何
func _board_scale() -> int:
	if engine == null or engine.n <= 0:
		return 1
	var native: int = int(NATIVE.get(engine.n, 138))
	return maxi(1, int(floor(minf(size.x, size.y) / float(native))))


func _board_size() -> float:
	var native: int = int(NATIVE.get(engine.n, 138))
	return float(native * _board_scale())


func _board_rect() -> Rect2:
	var s := _board_size()
	return Rect2(Vector2((size.x - s) * 0.5, (size.y - s) * 0.5), Vector2(s, s))


func _cell_size() -> float:
	return float(CELL * _board_scale())


func _grid_origin() -> Vector2:
	return _board_rect().position + Vector2(BORDER * _board_scale(), BORDER * _board_scale())


func _cell_rect(index: int, cs: float) -> Rect2:
	var o := _grid_origin()
	var x := index % engine.n
	var y := index / engine.n
	return Rect2(o + Vector2(x * cs, y * cs), Vector2(cs, cs))


func _cell_at(pos: Vector2) -> int:
	if engine == null:
		return -1
	var cs := _cell_size()
	if cs <= 0.0:
		return -1
	var local := pos - _grid_origin()
	var x := int(floor(local.x / cs))
	var y := int(floor(local.y / cs))
	if x < 0 or y < 0 or x >= engine.n or y >= engine.n:
		return -1
	return y * engine.n + x


## 返回某个格子在屏幕坐标下的中心点（供自动化测试/辅助功能使用）。
func cell_center(index: int) -> Vector2:
	var cs := _cell_size()
	if cs <= 0.0 or engine == null:
		return global_position
	return global_position + _cell_rect(index, cs).get_center()


# ------------------------------------------------------------------ 输入
func _gui_input(event: InputEvent) -> void:
	debug_events += 1
	if not interactive:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			var now := Time.get_ticks_msec()
			if now - _last_touch_msec < 60:
				return
			_last_touch_msec = now
			var cell := _cell_at(event.position)
			if cell >= 0:
				debug_cells += 1
				accept_event()
				cell_clicked.emit(cell)
		return
	if event is InputEventMouseMotion:
		var hover := _cell_at(event.position)
		if hover != _hover:
			_hover = hover
			queue_redraw()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# 与触摸分支共用 60ms 去抖，防止残余的双发路径落子两次
		var now := Time.get_ticks_msec()
		if now - _last_touch_msec < 60:
			return
		_last_touch_msec = now
		var cell := _cell_at(event.position)
		if cell >= 0:
			debug_cells += 1
			accept_event()
			cell_clicked.emit(cell)


# ------------------------------------------------------------------ 绘制
func _draw() -> void:
	if engine == null or engine.n <= 0:
		return
	var k := _board_scale()
	var cs := _cell_size()
	if cs <= 0.0:
		return
	var board_rect := _board_rect()
	# 柔和投影
	draw_rect(Rect2(board_rect.position + Vector2(0, 6), board_rect.size), Color(0.05, 0.10, 0.08, 0.28), true)
	if _board_tex != null:
		draw_texture_rect(_board_tex, board_rect, false)
	else:
		draw_rect(board_rect, Color(0.64, 0.75, 0.62))

	# 格子：普通 / 特殊（风车、固定格）用两套像素格子
	var normal_tile := _tile_normal
	var special_tile := _tile_special
	for i in engine.cells.size():
		var rect := _cell_rect(i, cs)
		var tile: Texture2D = special_tile if engine.cell_kind[i] != ReversiEngine.CELL_NORMAL else normal_tile
		if tile != null:
			draw_texture_rect(tile, rect, false)

	_draw_special_marks(cs)
	_draw_hover(cs)
	_draw_targets(cs)
	_draw_legal(cs)
	_draw_hint(cs)
	_draw_mushrooms(cs)
	_draw_pieces(cs)
	_draw_markers(cs)


func _draw_special_marks(cs: float) -> void:
	for i in engine.cells.size():
		var kind := engine.cell_kind[i]
		if kind == ReversiEngine.CELL_NORMAL:
			continue
		if engine.cells[i] != ReversiEngine.EMPTY:
			continue
		var rect := _cell_rect(i, cs)
		var tex: Texture2D = UIKit.icon("icon_fixed" if kind == ReversiEngine.CELL_FIXED else "icon_swirl")
		if tex == null:
			continue
		var s := cs * 0.34
		var mod := Color(0.20, 0.30, 0.26, 0.55) if kind == ReversiEngine.CELL_FIXED else Color(0.30, 0.42, 0.52, 0.55)
		draw_texture_rect(tex, Rect2(rect.get_center() - Vector2(s, s) * 0.5, Vector2(s, s)), false, mod)


func _draw_hover(cs: float) -> void:
	if _hover < 0 or engine.cells[_hover] != ReversiEngine.EMPTY:
		return
	if not legal.has(_hover):
		return
	var rect := _cell_rect(_hover, cs)
	draw_rect(rect.grow(-2.0), Color(1.0, 1.0, 1.0, 0.18), true)


func _draw_targets(cs: float) -> void:
	if target_cells.is_empty():
		return
	for i in target_cells:
		var rect := _cell_rect(i, cs)
		var pulse := 0.55 + 0.25 * sin(_pulse)
		draw_rect(rect.grow(-2.0), Color(0.10, 0.42, 0.52, 0.16), true)
		draw_arc(rect.get_center(), cs * 0.34, 0.0, TAU, 36, Color(0.06, 0.40, 0.52, pulse), 3.0, true)


func _draw_legal(cs: float) -> void:
	if legal.is_empty():
		return
	var glow: Texture2D = UIKit.tex("res://assets/art/glow.png")
	var pulse := 0.5 + 0.5 * sin(_pulse)
	for i in legal:
		if i == hint_cell:
			continue
		var rect := _cell_rect(i, cs)
		var c := rect.get_center()
		if glow != null:
			var g := cs * 1.10
			draw_texture_rect(glow, Rect2(c - Vector2(g, g) * 0.5, Vector2(g, g)), false,
				Color(1.0, 0.86, 0.42, 0.14 + 0.10 * pulse))
		draw_arc(c, cs * 0.28, 0.0, TAU, 32, Color(0.62, 0.40, 0.08, 0.75 + 0.20 * pulse), 3.0, true)
		draw_circle(c, cs * 0.07, Color(0.55, 0.34, 0.05, 0.85), true)


func _draw_hint(cs: float) -> void:
	if hint_cell < 0:
		return
	var rect := _cell_rect(hint_cell, cs)
	var c := rect.get_center()
	var pulse := 0.5 + 0.5 * sin(_pulse * 1.4)
	draw_circle(c, cs * 0.30, Color(0.04, 0.06, 0.06, 0.90), true)
	draw_arc(c, cs * 0.40, 0.0, TAU, 44, Color(0.95, 0.80, 0.40, 0.45 + 0.30 * pulse), 2.0, true)
	var star: Texture2D = UIKit.icon("icon_star")
	if star != null:
		var s := cs * 0.36
		draw_texture_rect(star, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false,
			Color(1.0, 0.86, 0.45, 0.75 + 0.25 * pulse))


func _is_immune(index: int) -> bool:
	if (engine.flags[index] & (ReversiEngine.FLAG_ROCK | ReversiEngine.FLAG_SHIELD | ReversiEngine.FLAG_SPECIAL)) != 0:
		return true
	return engine.cell_kind[index] == ReversiEngine.CELL_FIXED


func _is_self_converting(index: int) -> bool:
	if (engine.flags[index] & ReversiEngine.FLAG_VANE) != 0:
		return true
	return engine.cell_kind[index] == ReversiEngine.CELL_TURBULENT


func _has_self_converting() -> bool:
	if engine == null:
		return false
	for i in engine.cells.size():
		if engine.cells[i] != ReversiEngine.EMPTY and _is_self_converting(i):
			return true
	return false


func _piece_texture(unit: int, color: int) -> Texture2D:
	var by_color: Dictionary = _piece_tex.get(unit, {})
	return by_color.get(color, null)


func _draw_mushrooms(cs: float) -> void:
	if _mushroom_tex == null:
		return
	for i in engine.mushrooms.size():
		if engine.mushrooms[i] == 0:
			continue
		var rect := _cell_rect(i, cs)
		var s := cs * 0.92
		draw_texture_rect(_mushroom_tex, Rect2(rect.get_center() - Vector2(s, s) * 0.5, Vector2(s, s)), false)


func _draw_pieces(cs: float) -> void:
	# ① 免疫高光
	var glow_tex: Texture2D = UIKit.tex("res://assets/art/glow.png")
	for i in engine.cells.size():
		if engine.cells[i] == ReversiEngine.EMPTY or not _is_immune(i):
			continue
		if _removals.has(i):
			continue
		var rect := _cell_rect(i, cs)
		var c := rect.get_center()
		var pulse := 0.5 + 0.5 * sin(_pulse * 1.2 + float(i) * 0.37)
		if glow_tex != null:
			var g := cs * 1.20
			draw_texture_rect(glow_tex, Rect2(c - Vector2(g, g) * 0.5, Vector2(g, g)), false,
				Color(1.0, 0.90, 0.45, 0.22 + 0.12 * pulse))
		draw_arc(c, cs * 0.42, 0.0, TAU, 40, Color(1.0, 0.88, 0.42, 0.40 + 0.26 * pulse), 2.0, true)

	# ② 棋子本体（14/16 格宽，居中）
	for i in engine.cells.size():
		var color := engine.cells[i]
		var removal: Dictionary = _removals.get(i, {})
		if not removal.is_empty():
			var t: float = clampf(float(removal["t"]), 0.0, 1.0)
			var rr := _cell_rect(i, cs)
			var rs := cs * 0.875 * (1.0 - t * 0.5)
			var rtex := _piece_texture(int(removal.get("unit", ReversiEngine.UNIT_VILLAGER)), int(removal["color"]))
			if rtex != null:
				draw_texture_rect(rtex, Rect2(rr.get_center() - Vector2(rs, rs) * 0.5, Vector2(rs, rs)),
					false, Color(1, 1, 1, 1.0 - t))
			continue
		if color == ReversiEngine.EMPTY:
			continue
		var rect := _cell_rect(i, cs)
		var center := rect.get_center()
		var anim: Dictionary = _anims.get(i, {})
		var draw_color := color
		var scale_x := 1.0
		if not anim.is_empty():
			var at: float = float(anim["t"])
			if at < 0.0:
				draw_color = ReversiEngine.opponent(color)
			elif at < 0.5:
				draw_color = ReversiEngine.opponent(color)
				scale_x = maxf(0.06, 1.0 - at * 2.0)
			else:
				draw_color = color
				scale_x = maxf(0.06, (at - 0.5) * 2.0)
		var pop_scale := 1.0
		var pop: Dictionary = _pops.get(i, {})
		if not pop.is_empty():
			var pt: float = clampf(float(pop["t"]), 0.0, 1.0)
			pop_scale = 0.55 + 0.55 * pt
			if pt > 0.75:
				pop_scale = 1.06 - (pt - 0.75) * 0.24
		var s := cs * 0.875 * pop_scale
		var tex := _piece_texture(engine.units[i], draw_color)
		if tex == null:
			continue
		draw_texture_rect(tex, Rect2(center - Vector2(s * scale_x, s) * 0.5, Vector2(s * scale_x, s)), false)

	# ③ 道具挂载点（右上角）
	for i in engine.cells.size():
		if engine.cells[i] == ReversiEngine.EMPTY:
			continue
		_draw_item_badges(i, _cell_rect(i, cs), cs)

	# ④ 自转化标记：顺时针光环
	for i in engine.cells.size():
		if engine.cells[i] == ReversiEngine.EMPTY or not _is_self_converting(i):
			continue
		_draw_orbit_marker(_cell_rect(i, cs), cs, i)


func _draw_item_badges(i: int, rect: Rect2, cs: float) -> void:
	var flags := engine.flags[i]
	if flags == 0:
		return
	var s := maxf(20.0, cs * 0.30)
	var items: Array[String] = []
	if (flags & ReversiEngine.FLAG_SHIELD) != 0:
		items.append("shield")
	if (flags & ReversiEngine.FLAG_ROCK) != 0:
		items.append("rock")
	if (flags & ReversiEngine.FLAG_VANE) != 0:
		items.append("vane")
	var slot := 0
	for id in items:
		var tex: Texture2D = UIKit.icon(Catalog.item_icon(id))
		if tex == null:
			continue
		var pos := rect.position + Vector2(cs - s - cs * 0.01 - slot * s * 0.92, cs * 0.01)
		draw_circle(pos + Vector2(s * 0.5, s * 0.5), s * 0.56, Color(0.10, 0.14, 0.12, 0.55), true)
		draw_texture_rect(tex, Rect2(pos, Vector2(s, s)), false)
		slot += 1


func _draw_orbit_marker(rect: Rect2, cs: float, i: int) -> void:
	var c := rect.get_center()
	var r := cs * 0.47
	var angle := _pulse * 1.5 + float(i) * 0.7
	draw_arc(c, r, 0.0, TAU, 40, Color(0.10, 0.45, 0.55, 0.22), 1.0, true)
	var glow_tex: Texture2D = UIKit.tex("res://assets/art/glow.png")
	var pos := c + Vector2(cos(angle), sin(angle)) * r
	if glow_tex != null:
		var g := cs * 0.36
		draw_texture_rect(glow_tex, Rect2(pos - Vector2(g, g) * 0.5, Vector2(g, g)), false,
			Color(0.25, 0.75, 0.90, 0.35))
	for k in range(1, 4):
		var a2 := angle - 0.24 * k
		var p2 := c + Vector2(cos(a2), sin(a2)) * r
		draw_circle(p2, cs * (0.038 - k * 0.006), Color(0.25, 0.75, 0.92, 0.45 - k * 0.10), true)
	draw_circle(pos, cs * 0.05, Color(0.70, 0.95, 1.0, 0.95), true)


func _draw_markers(cs: float) -> void:
	if last_cell >= 0:
		var rect := _cell_rect(last_cell, cs)
		var c := rect.position + Vector2(cs * 0.5, cs * 0.12)
		draw_circle(c, cs * 0.07, Color(1.0, 0.83, 0.36, 0.9), true)
	for cell in _flashes.keys():
		var f: Dictionary = _flashes[cell]
		var t: float = clampf(float(f["t"]), 0.0, 1.0)
		var rect := _cell_rect(cell, cs)
		var c := rect.get_center()
		draw_arc(c, cs * (0.30 + t * 0.30), 0.0, TAU, 40,
			Color(1.0, 0.86, 0.45, (1.0 - t) * 0.95), 3.0, true)
