class_name ReversiEngine
extends RefCounted
## 《黑白棋 · 侵蚀》规则引擎（纯逻辑，无表现层依赖）。
##
## - 双方各有部署对象：村民与小动物（青蛙/狗/狐狸/狼），被侵蚀方使用同类的“侵蚀版”。
## - 只能在系统提示（合法点）部署；夹子结构把对手单位转化成己方单位。
## - 特殊格：固定格（不被普通转化）、乱流格（每回合开始自动转化）。
## - 优先级：道具 > 小动物 > 棋盘效果。
## - 转化分三阶段结算：①回合开始（道具保护→小动物→乱流格）②部署后夹子转化（道具→固定格）
##   ③夹子后（墙头草）。阶段①转化出的单位本轮算旧子，阶段②③的算新子。

const EMPTY := 0
const BLACK := 1
const WHITE := 2

const CELL_NORMAL := 0
const CELL_FIXED := 1
const CELL_TURBULENT := 2

const FLAG_ROCK := 1
const FLAG_SHIELD := 2
const FLAG_VANE := 4
const FLAG_SPECIAL := 8

const UNIT_VILLAGER := 0
const UNIT_FROG := 1
const UNIT_DOG := 2
const UNIT_FOX := 3
const UNIT_WOLF := 4

## 转化来源（用于优先级判定）
const SRC_STRUCTURE := 0
const SRC_ANIMAL := 1
const SRC_TURBULENT := 2
const SRC_VANE := 3

## conversion_check 的返回值
const CONV_OK := 0
const CONV_ROCK := 1
const CONV_SPECIAL := 2
const CONV_SHIELD := 3
const CONV_FIXED := 4

const DIRS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]

var n: int = 8
var cells := PackedByteArray()
var units := PackedByteArray()
var cell_kind := PackedByteArray()
var flags := PackedByteArray()
## 蘑菇（第三关 boss 机制）：占据格子，视为空格但双方都不能部署
var mushrooms := PackedByteArray()
var numbers := PackedInt32Array()
var born_turn := PackedInt32Array()
var turn_index := 0
var next_number := 1


static func opponent(color: int) -> int:
	return WHITE if color == BLACK else BLACK


func get_cell_count() -> int:
	return n * n


func setup(size: int) -> void:
	n = size
	var total := size * size
	cells.resize(total)
	cells.fill(EMPTY)
	units.resize(total)
	units.fill(UNIT_VILLAGER)
	cell_kind.resize(total)
	cell_kind.fill(CELL_NORMAL)
	flags.resize(total)
	flags.fill(0)
	mushrooms.resize(total)
	mushrooms.fill(0)
	numbers.resize(total)
	numbers.fill(0)
	born_turn.resize(total)
	born_turn.fill(-1000)
	turn_index = 0
	next_number = 1
	var c := size / 2 - 1
	var top_left := c * size + c
	var top_right := c * size + c + 1
	var bottom_left := (c + 1) * size + c
	var bottom_right := (c + 1) * size + c + 1
	cells[top_left] = WHITE
	cells[top_right] = BLACK
	cells[bottom_left] = BLACK
	cells[bottom_right] = WHITE
	numbers[top_right] = 1
	numbers[bottom_right] = 2
	numbers[bottom_left] = 3
	numbers[top_left] = 4
	next_number = 5


func setup_special_cells(fixed_count: int, turbulent_count: int, rng: RandomNumberGenerator) -> void:
	var candidates: Array[int] = []
	var mid := n / 2
	for y in n:
		for x in n:
			if absi(x - mid) <= 2 and absi(y - mid) <= 2:
				continue
			candidates.append(y * n + x)
	for i in range(candidates.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp
	var total := mini(fixed_count + turbulent_count, candidates.size())
	for k in total:
		var cell := candidates[k]
		cell_kind[cell] = CELL_FIXED if k < fixed_count else CELL_TURBULENT


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < n and y < n


func advance_turn() -> void:
	turn_index += 1


func is_old(index: int) -> bool:
	return born_turn[index] < turn_index


func unit_at(index: int) -> int:
	return units[index]


func is_immovable(index: int) -> bool:
	return (flags[index] & (FLAG_ROCK | FLAG_SPECIAL)) != 0 or cell_kind[index] == CELL_FIXED


func disc_can_flip(index: int) -> bool:
	return not is_immovable(index)


## 按优先级判定一次转化：
## 磐石(道具) > 青蛙/圣盾(道具) > 小动物 > 固定格(棋盘，仅对普通夹子/乱流生效)
func conversion_check(index: int, source: int) -> int:
	var f := flags[index]
	if (f & FLAG_ROCK) != 0:
		return CONV_ROCK
	if (f & FLAG_SPECIAL) != 0:
		return CONV_SPECIAL
	if (f & FLAG_SHIELD) != 0:
		flags[index] = f & ~FLAG_SHIELD
		return CONV_SHIELD
	if cell_kind[index] == CELL_FIXED:
		if source == SRC_STRUCTURE or source == SRC_TURBULENT:
			return CONV_FIXED
	return CONV_OK


func count(color: int) -> int:
	var amount := 0
	for i in cells.size():
		if cells[i] == color:
			amount += 1
	return amount


func empty_count() -> int:
	var amount := 0
	for i in cells.size():
		if cells[i] == EMPTY:
			amount += 1
	return amount


func flips_for(index: int, color: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if index < 0 or index >= cells.size() or cells[index] != EMPTY or mushrooms[index] != 0:
		return out
	var x := index % n
	var y := index / n
	var foe := opponent(color)
	for d in DIRS:
		var run := PackedInt32Array()
		var cx := x + d.x
		var cy := y + d.y
		while in_bounds(cx, cy) and cells[cy * n + cx] == foe:
			run.append(cy * n + cx)
			cx += d.x
			cy += d.y
		if run.is_empty() or not in_bounds(cx, cy):
			continue
		var end := cy * n + cx
		if cells[end] != color:
			continue
		if not is_old(end):
			continue
		var flippable := false
		for j in run:
			if disc_can_flip(j):
				flippable = true
				break
		if not flippable:
			continue
		for j in run:
			out.append(j)
	return out


## 狼的覆盖部署：从已有己方狼的格子出发，按夹子规则重新转化一次。
func flips_for_cover(index: int, color: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if index < 0 or index >= cells.size() or cells[index] != color or units[index] != UNIT_WOLF:
		return out
	var x := index % n
	var y := index / n
	var foe := opponent(color)
	for d in DIRS:
		var run := PackedInt32Array()
		var cx := x + d.x
		var cy := y + d.y
		while in_bounds(cx, cy) and cells[cy * n + cx] == foe:
			run.append(cy * n + cx)
			cx += d.x
			cy += d.y
		if run.is_empty() or not in_bounds(cx, cy):
			continue
		var end := cy * n + cx
		if cells[end] != color:
			continue
		if not is_old(end):
			continue
		var flippable := false
		for j in run:
			if disc_can_flip(j):
				flippable = true
				break
		if not flippable:
			continue
		for j in run:
			out.append(j)
	return out


func legal_moves(color: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in cells.size():
		if cells[i] != EMPTY or mushrooms[i] != 0:
			continue
		if not flips_for(i, color).is_empty():
			out.append(i)
	return out


func has_move(color: int) -> bool:
	for i in cells.size():
		if cells[i] == EMPTY and mushrooms[i] == 0 and not flips_for(i, color).is_empty():
			return true
	return false


## 兼容旧接口：按“村民”部署。
func place(index: int, color: int, _special: bool = false) -> Dictionary:
	return place_unit(index, color, UNIT_VILLAGER)


## 部署一个单位。cover=true 表示“狼覆盖旧狼”。
## 返回 {ok, flips, shields, cell, number, unit, cover}
func place_unit(index: int, color: int, unit_type: int, cover: bool = false) -> Dictionary:
	var result := {
		"ok": false, "cell": index, "flips": PackedInt32Array(),
		"shields": PackedInt32Array(), "number": 0, "unit": unit_type, "cover": cover,
	}
	if index < 0 or index >= cells.size():
		return result
	var flips := PackedInt32Array()
	if cover:
		if cells[index] != color or units[index] != UNIT_WOLF:
			return result
		flips = flips_for_cover(index, color)
	else:
		if cells[index] != EMPTY or mushrooms[index] != 0:
			return result
		flips = flips_for(index, color)
		if flips.is_empty():
			return result
		cells[index] = color

	units[index] = unit_type
	numbers[index] = next_number
	born_turn[index] = turn_index
	result["number"] = next_number
	next_number += 1
	if unit_type == UNIT_FROG:
		flags[index] |= FLAG_SHIELD

	var actual := PackedInt32Array()
	var shields := PackedInt32Array()
	for j in flips:
		var conv := conversion_check(j, SRC_STRUCTURE)
		if conv == CONV_OK:
			cells[j] = color
			born_turn[j] = turn_index
			actual.append(j)
		elif conv == CONV_SHIELD:
			shields.append(j)
	result["ok"] = true
	result["flips"] = actual
	result["shields"] = shields
	return result


## 狐狸：直接以敌方单位的形式落在选中的合法点上（不执行我方夹子转化），
## 随后由游戏层给予额外回合。
func place_fox(index: int, color: int) -> Dictionary:
	var result := {
		"ok": false, "cell": index, "flips": PackedInt32Array(),
		"shields": PackedInt32Array(), "number": 0, "unit": UNIT_FOX, "cover": false,
	}
	if index < 0 or index >= cells.size():
		return result
	if cells[index] != EMPTY or mushrooms[index] != 0:
		return result
	if flips_for(index, color).is_empty():
		return result
	cells[index] = opponent(color)
	units[index] = UNIT_FOX
	numbers[index] = next_number
	born_turn[index] = turn_index
	result["number"] = next_number
	next_number += 1
	result["ok"] = true
	return result


func destroy(index: int) -> bool:
	if index < 0 or index >= cells.size():
		return false
	if cells[index] == EMPTY:
		return false
	if (flags[index] & FLAG_SPECIAL) != 0:
		return false
	cells[index] = EMPTY
	units[index] = UNIT_VILLAGER
	flags[index] = 0
	numbers[index] = 0
	born_turn[index] = -1000
	return true


func neighbors(index: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var x := index % n
	var y := index / n
	for d in DIRS:
		var nx := x + d.x
		var ny := y + d.y
		if in_bounds(nx, ny):
			out.append(ny * n + nx)
	return out


## 狐狸：自身转化为敌方单位（道具可挡）。
func self_convert(index: int) -> bool:
	if index < 0 or index >= cells.size() or cells[index] == EMPTY:
		return false
	var conv := conversion_check(index, SRC_ANIMAL)
	if conv != CONV_OK:
		return false
	cells[index] = opponent(cells[index])
	born_turn[index] = turn_index
	return true


## 狗：随机把一个相邻的敌方单位转化为我方单位（仅一次）。
func dog_convert(index: int, rng: RandomNumberGenerator) -> int:
	if index < 0 or index >= cells.size() or cells[index] == EMPTY:
		return -1
	var color := cells[index]
	var foe := opponent(color)
	var targets: Array[int] = []
	for j in neighbors(index):
		if cells[j] == foe:
			targets.append(j)
	if targets.is_empty():
		return -1
	for k in range(targets.size() - 1, 0, -1):
		var j := rng.randi_range(0, k)
		var tmp := targets[k]
		targets[k] = targets[j]
		targets[j] = tmp
	for j in targets:
		var conv := conversion_check(j, SRC_ANIMAL)
		if conv == CONV_OK:
			cells[j] = color
			born_turn[j] = turn_index
			return j
	return -1


## 应用道具。返回 {ok, destroyed: PackedInt32Array, flagged: int}
func apply_item(item: String, index: int, color: int) -> Dictionary:
	var out := {"ok": false, "destroyed": PackedInt32Array(), "flagged": -1}
	if index < 0 or index >= cells.size():
		return out
	match item:
		"hammer":
			if cells[index] != EMPTY and destroy(index):
				out["ok"] = true
				out["destroyed"].append(index)
		"bomb":
			var area := neighbors(index)
			area.append(index)
			for j in area:
				# 圣光（原磐石）现在可以被炸弹炸掉
				if (flags[j] & FLAG_SPECIAL) != 0:
					continue
				if mushrooms[j] != 0:
					mushrooms[j] = 0
					out["destroyed"].append(j)
					continue
				if cells[j] == EMPTY:
					continue
				cells[j] = EMPTY
				units[j] = UNIT_VILLAGER
				flags[j] = 0
				numbers[j] = 0
				born_turn[j] = -1000
				out["destroyed"].append(j)
			# 炸弹可以在没有任何单位的空格上释放，仍然产生效果
			out["ok"] = true
		"shield", "rock", "vane":
			if cells[index] != color:
				return out
			if (flags[index] & FLAG_SPECIAL) != 0:
				return out
			if cell_kind[index] == CELL_FIXED and item != "vane":
				return out
			var bit := FLAG_SHIELD
			if item == "rock":
				bit = FLAG_ROCK
			elif item == "vane":
				bit = FLAG_VANE
			if (flags[index] & bit) != 0:
				return out
			flags[index] |= bit
			out["ok"] = true
			out["flagged"] = index
	return out


## 阶段①：回合开始效果（道具保护 → 小动物效果 → 乱流格）。
## ===== 蘑菇（第三关 Boss 机制） =====

func add_mushroom(index: int) -> bool:
	if index < 0 or index >= cells.size():
		return false
	if cells[index] != EMPTY or mushrooms[index] != 0:
		return false
	mushrooms[index] = 1
	return true


func mushroom_count() -> int:
	var amount := 0
	for i in mushrooms.size():
		amount += mushrooms[i]
	return amount


func mushroom_cells() -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in mushrooms.size():
		if mushrooms[i] != 0:
			out.append(i)
	return out


## 把所有蘑菇变成指定颜色的村民，返回变化的格子。
func convert_mushrooms(color: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in mushrooms.size():
		if mushrooms[i] == 0:
			continue
		mushrooms[i] = 0
		cells[i] = color
		units[i] = UNIT_VILLAGER
		flags[i] = 0
		numbers[i] = next_number
		born_turn[i] = turn_index
		next_number += 1
		out.append(i)
	return out


func turn_start_effects(color: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []

	# ①-2 小动物：特殊棋子位置由小动物替代，这里只处理“狼/青蛙”等持续性效果之外的棋盘效果
	# 当前小动物效果均在部署时结算；回合开始只处理乱流格。

	# ①-3 乱流格
	for i in cells.size():
		if cell_kind[i] != CELL_TURBULENT or cells[i] == EMPTY:
			continue
		var conv := conversion_check(i, SRC_TURBULENT)
		if conv == CONV_SHIELD:
			events.append({"type": "shield", "cell": i})
			continue
		if conv != CONV_OK:
			continue
		var old := cells[i]
		cells[i] = opponent(old)
		born_turn[i] = turn_index - 1
		events.append({"type": "flip", "cell": i, "from": old, "to": cells[i], "cause": "turbulent"})
	return events


## 阶段③：墙头草。周围有单位被翻面时，自身发生一次翻转。
func vane_events(changed: PackedInt32Array) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if changed.is_empty():
		return events
	var touched := {}
	for i in changed:
		if cells[i] == EMPTY:
			continue
		for j in neighbors(i):
			if (flags[j] & FLAG_VANE) == 0 or cells[j] == EMPTY:
				continue
			if touched.has(j):
				continue
			touched[j] = true
			var conv := conversion_check(j, SRC_VANE)
			if conv == CONV_SHIELD:
				events.append({"type": "shield", "cell": j})
				continue
			if conv != CONV_OK:
				continue
			var old := cells[j]
			cells[j] = opponent(old)
			born_turn[j] = turn_index
			events.append({"type": "flip", "cell": j, "from": old, "to": cells[j], "cause": "vane"})
	return events


func clone() -> ReversiEngine:
	var e := ReversiEngine.new()
	e.n = n
	e.cells = cells.duplicate()
	e.units = units.duplicate()
	e.cell_kind = cell_kind.duplicate()
	e.flags = flags.duplicate()
	e.mushrooms = mushrooms.duplicate()
	e.numbers = numbers.duplicate()
	e.born_turn = born_turn.duplicate()
	e.turn_index = turn_index
	e.next_number = next_number
	return e


func disc_score(color: int) -> int:
	return count(color) - count(opponent(color))


func corner_indices() -> PackedInt32Array:
	var out := PackedInt32Array()
	var corners: Array[int] = [0, n - 1, (n - 1) * n, n * n - 1]
	for p in corners:
		out.append(p)
	return out


func stable_count(color: int) -> int:
	var stable := PackedByteArray()
	stable.resize(n * n)
	stable.fill(0)
	var corners: Array[int] = [0, n - 1, (n - 1) * n, n * n - 1]
	for c in corners:
		if cells[c] == color:
			stable[c] = 1
			var cx: int = c % n
			var cy: int = c / n
			var dx: int = 1 if cx == 0 else -1
			var dy: int = 1 if cy == 0 else -1
			var x: int = cx + dx
			while x >= 0 and x < n and cells[cy * n + x] == color:
				stable[cy * n + x] = 1
				x += dx
			var y: int = cy + dy
			while y >= 0 and y < n and cells[y * n + cx] == color:
				stable[y * n + cx] = 1
				y += dy
	var amount := 0
	for i in stable.size():
		if stable[i] == 1:
			amount += 1
	return amount
