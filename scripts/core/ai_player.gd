class_name AIPlayer
extends RefCounted
## 三档 AI：简单 = 单层贪心（带走神/失误），普通 = Alpha-Beta 4 层，
## 困难 = 迭代加深 + 置换表思路的排序 + 稳定子/威胁评估（时间预算内尽量深）。
## 三档共用同一套合法点与落子结算（与“系统提示”一致）。

const DIFF_EASY := 0
const DIFF_NORMAL := 1
const DIFF_HARD := 2

const EASY_TIME_MS := 400
const NORMAL_TIME_MS := 1800
const HARD_TIME_MS := 4500
const NORMAL_NODE_CAP := 18000
const HARD_NODE_CAP := 70000

var difficulty := DIFF_NORMAL
var rng := RandomNumberGenerator.new()
## 测试/特殊场景可覆盖思考时间预算（毫秒）；<=0 时使用难度默认值。
var time_override_ms := -1

var _me := 0
var _nodes := 0
var _deadline := 0
var _aborted := false


func setup(diff: int, seed_value: int = 0) -> void:
	difficulty = clampi(diff, 0, 2)
	if seed_value == 0:
		rng.randomize()
	else:
		rng.seed = seed_value


func choose_move(e: ReversiEngine, color: int) -> int:
	var moves := e.legal_moves(color)
	if moves.is_empty():
		return -1
	_me = color
	match difficulty:
		DIFF_EASY:
			return _choose_easy(e, color, moves)
		DIFF_NORMAL:
			return _choose_search(e, color, moves, NORMAL_TIME_MS, NORMAL_NODE_CAP, 2, 4, 0.12)
		_:
			return _choose_search(e, color, moves, HARD_TIME_MS, HARD_NODE_CAP, 2, 8, 0.0)


func _is_corner(index: int, size: int) -> bool:
	return index == 0 or index == size - 1 or index == (size - 1) * size or index == size * size - 1


func _choose_easy(e: ReversiEngine, color: int, moves: PackedInt32Array) -> int:
	var scored: Array[Dictionary] = []
	for m in moves:
		var flips := e.flips_for(m, color)
		var s := 3.0 * float(flips.size())
		if _is_corner(m, e.n):
			s += 2.0
		s += rng.randf_range(-4.0, 4.0)
		scored.append({"score": s, "cell": m})
	scored.sort_custom(func(a, b): return a["score"] > b["score"])
	var roll := rng.randf()
	if roll < 0.08:
		return moves[rng.randi_range(0, moves.size() - 1)]
	if roll < 0.45:
		var top := mini(3, scored.size())
		return scored[rng.randi_range(0, top - 1)]["cell"]
	return scored[0]["cell"]


func _choose_search(e: ReversiEngine, color: int, moves: PackedInt32Array,
		time_ms: int, node_cap: int, min_depth: int, max_depth: int, blunder_chance: float) -> int:
	if time_override_ms > 0:
		time_ms = time_override_ms
	_deadline = Time.get_ticks_msec() + time_ms
	_nodes = 0
	_aborted = false
	var ordered := _order_moves(e, color, moves)
	var best_cell: int = ordered[0]
	var last_scores: Dictionary = {}
	var depth := mini(min_depth, max_depth)
	var completed := false
	while depth <= max_depth:
		var scores: Dictionary = {}
		var local_best := -INF
		var local_cell := -1
		for m in ordered:
			var child := e.clone()
			child.place(m, color)
			child.advance_turn()
			var v := -_negamax(child, depth - 1, ReversiEngine.opponent(color), -INF, INF)
			if _aborted:
				break
			scores[m] = v
			if v > local_best:
				local_best = v
				local_cell = m
		if _aborted:
			break
		completed = true
		best_cell = local_cell
		last_scores = scores
		if _nodes > node_cap:
			break
		# 用本层分数重排，提升下一层剪枝效率
		ordered = _sorted_cells(scores, ordered)
		depth += 1
	if not completed:
		# 一次完整搜索都没完成：退回“翻子最多 + 角位”的保底
		best_cell = _greedy_fallback(e, color, ordered)
	elif blunder_chance > 0.0 and last_scores.size() > 1 and rng.randf() < blunder_chance:
		best_cell = _pick_second_best(last_scores, best_cell)
	return best_cell


func _sorted_cells(scores: Dictionary, fallback: PackedInt32Array) -> PackedInt32Array:
	var pairs: Array[Dictionary] = []
	for m in scores.keys():
		pairs.append({"cell": m, "score": scores[m]})
	pairs.sort_custom(func(a, b): return a["score"] > b["score"])
	var out := PackedInt32Array()
	for p in pairs:
		out.append(p["cell"])
	if out.is_empty():
		return fallback
	return out


func _pick_second_best(scores: Dictionary, best: int) -> int:
	var pairs: Array[Dictionary] = []
	for m in scores.keys():
		if m == best:
			continue
		pairs.append({"cell": m, "score": scores[m]})
	if pairs.is_empty():
		return best
	pairs.sort_custom(func(a, b): return a["score"] > b["score"])
	# 跳过与最优等值的点，避免“失误”其实没失误
	var best_score: float = scores[best]
	var candidates: Array[int] = []
	for p in pairs:
		if p["score"] < best_score - 0.001:
			candidates.append(p["cell"])
	# 只取评分第二档的前两个候选之一
	var pick_from := mini(2, candidates.size())
	if pick_from <= 0:
		return pairs[0]["cell"]
	return candidates[rng.randi_range(0, pick_from - 1)]


func _greedy_fallback(e: ReversiEngine, color: int, moves: PackedInt32Array) -> int:
	var best_cell := moves[0]
	var best_score := -INF
	for m in moves:
		var child := e.clone()
		var flips := child.flips_for(m, color)
		var s := float(flips.size()) + (2.0 if _is_corner(m, e.n) else 0.0)
		if s > best_score:
			best_score = s
			best_cell = m
	return best_cell


func _order_moves(e: ReversiEngine, color: int, moves: PackedInt32Array) -> PackedInt32Array:
	var scored: Array[Dictionary] = []
	for m in moves:
		var s := float(e.flips_for(m, color).size())
		if _is_corner(m, e.n):
			s += 4.0
		scored.append({"score": s, "cell": m})
	scored.sort_custom(func(a, b): return a["score"] > b["score"])
	var out := PackedInt32Array()
	for p in scored:
		out.append(p["cell"])
	return out


func _negamax(e: ReversiEngine, depth: int, color: int, alpha: float, beta: float) -> float:
	_nodes += 1
	if (_nodes & 127) == 0 and Time.get_ticks_msec() > _deadline:
		_aborted = true
		return 0.0
	var moves := e.legal_moves(color)
	if moves.is_empty():
		var foe := ReversiEngine.opponent(color)
		if e.legal_moves(foe).is_empty():
			var diff := e.count(_me) - e.count(ReversiEngine.opponent(_me))
			return float(diff) * 1000.0
		return -_negamax(e, depth, foe, -beta, -alpha)
	if depth <= 0:
		return _evaluate(e, color)
	var ordered := _order_moves(e, color, moves)
	var best := -INF
	for m in ordered:
		var child := e.clone()
		child.place(m, color)
		child.advance_turn()
		var v := -_negamax(child, depth - 1, ReversiEngine.opponent(color), -beta, -alpha)
		if _aborted:
			return best
		if v > best:
			best = v
		if v > alpha:
			alpha = v
		if alpha >= beta:
			break
	return best


func _evaluate(e: ReversiEngine, color: int) -> float:
	var foe := ReversiEngine.opponent(color)
	var total := float(e.get_cell_count())
	var empties := e.empty_count()
	var empty_ratio := float(empties) / total

	var dm := e.count(color)
	var df := e.count(foe)
	var disc := float(dm - df) / float(dm + df + 1)

	var my_mob := e.legal_moves(color).size()
	var op_mob := e.legal_moves(foe).size()
	var mob := 0.0
	if my_mob + op_mob > 0:
		mob = float(my_mob - op_mob) / float(my_mob + op_mob)

	var cm := 0
	var cf := 0
	for c in [0, e.n - 1, (e.n - 1) * e.n, e.n * e.n - 1]:
		if e.cells[c] == color:
			cm += 1
		elif e.cells[c] == foe:
			cf += 1
	var corner := float(cm - cf) / 4.0

	var stable := 0.0
	if empty_ratio < 0.9:
		stable = float(e.stable_count(color) - e.stable_count(foe)) / total

	var xc := _xc_penalty(e, color)

	var score := 0.0
	if empty_ratio > 0.6:
		# 开局：行动力 > 角 > 稳定子 > 子力
		score = 0.35 * mob + 0.25 * corner + 0.20 * stable + 0.15 * disc + 0.05 * xc
	elif empty_ratio > 0.2:
		# 中局：稳定子为主
		score = 0.30 * stable + 0.25 * mob + 0.22 * corner + 0.18 * disc + 0.05 * xc
	else:
		# 终局：子力与稳定子
		score = 0.45 * disc + 0.30 * stable + 0.18 * corner + 0.07 * mob

	if difficulty == DIFF_HARD:
		# 困难额外：威胁点（对手角位附近可落点）与奇偶
		var threat := _corner_threats(e, foe) - _corner_threats(e, color)
		score += 0.06 * threat * (0.4 + 1.0 - empty_ratio)
		var parity := 1.0 if empties % 2 == 1 else -1.0
		score += 0.02 * parity * (1.0 - empty_ratio)

	return score * 100.0


func _xc_penalty(e: ReversiEngine, color: int) -> float:
	var foe := ReversiEngine.opponent(color)
	var v := 0.0
	var corners: Array[int] = [0, e.n - 1, (e.n - 1) * e.n, e.n * e.n - 1]
	for corner in corners:
		if e.cells[corner] != ReversiEngine.EMPTY:
			continue
		var cx: int = corner % e.n
		var cy: int = corner / e.n
		var dx: int = 1 if cx == 0 else -1
		var dy: int = 1 if cy == 0 else -1
		var offsets: Array[Vector2i] = [Vector2i(dx, 0), Vector2i(0, dy), Vector2i(dx, dy)]
		for d in offsets:
			var x: int = cx + d.x
			var y: int = cy + d.y
			if x < 0 or y < 0 or x >= e.n or y >= e.n:
				continue
			var idx: int = y * e.n + x
			if e.cells[idx] == color:
				v -= 1.0
			elif e.cells[idx] == foe:
				v += 1.0
	return v / 12.0


func _corner_threats(e: ReversiEngine, color: int) -> float:
	## 对手在空角周围的可落点数量（越多说明角位越危险）
	var count := 0
	var moves := e.legal_moves(color)
	var corners := [0, e.n - 1, (e.n - 1) * e.n, e.n * e.n - 1]
	for m in moves:
		var mx := m % e.n
		var my := m / e.n
		for corner in corners:
			if e.cells[corner] != ReversiEngine.EMPTY:
				continue
			var cx: int = corner % e.n
			var cy: int = corner / e.n
			if absi(mx - cx) <= 1 and absi(my - cy) <= 1:
				count += 1
				break
	return float(count) / 4.0


## 特殊棋子旧接口（v1 用）；v2 由小动物接管，保留以免旧引用报错。
func should_use_special(e: ReversiEngine, color: int, cell: int, remaining: int) -> bool:
	return false


## 小动物选择：返回 {unit, cell, cover}；不使用则返回 {}。
func choose_unit(e: ReversiEngine, color: int, available: Dictionary) -> Dictionary:
	if difficulty == DIFF_EASY:
		return {}
	var moves := e.legal_moves(color)
	if moves.is_empty():
		return {}
	var foe := ReversiEngine.opponent(color)
	var corners: Array[int] = [0, e.n - 1, (e.n - 1) * e.n, e.n * e.n - 1]

	# 狗：优先放在相邻敌人多的位置
	if int(available.get(ReversiEngine.UNIT_DOG, 0)) > 0:
		var dog_cell := -1
		var dog_gain := 0
		for m in moves:
			var gain := 0
			for j in e.neighbors(m):
				if e.cells[j] == foe:
					gain += 1
			if gain > dog_gain:
				dog_gain = gain
				dog_cell = m
		if dog_cell >= 0 and dog_gain >= 2 and rng.randf() < 0.65:
			return {"unit": ReversiEngine.UNIT_DOG, "cell": dog_cell}

	# 青蛙：优先占角
	if int(available.get(ReversiEngine.UNIT_FROG, 0)) > 0:
		for m in moves:
			if corners.has(m) and rng.randf() < 0.55:
				return {"unit": ReversiEngine.UNIT_FROG, "cell": m}

	# 狼覆盖：能转化 2 个以上时使用
	if int(available.get(ReversiEngine.UNIT_WOLF, 0)) > 0:
		for i in e.cells.size():
			if e.cells[i] == color and e.units[i] == ReversiEngine.UNIT_WOLF:
				if e.flips_for_cover(i, color).size() >= 2 and rng.randf() < 0.45:
					return {"unit": ReversiEngine.UNIT_WOLF, "cell": i, "cover": true}

	# 狐狸：困难难度偶尔用来抢额外回合
	if int(available.get(ReversiEngine.UNIT_FOX, 0)) > 0 and difficulty == DIFF_HARD and rng.randf() < 0.12:
		return {"unit": ReversiEngine.UNIT_FOX, "cell": moves[rng.randi_range(0, moves.size() - 1)]}

	return {}


## 道具决策：返回 {item, cell, } 或 {}（不使用）
func choose_item_action(e: ReversiEngine, color: int, items: Array, used: Array) -> Dictionary:
	if difficulty == DIFF_EASY:
		return {}
	var foe := ReversiEngine.opponent(color)
	var empties := e.empty_count()
	var total := e.get_cell_count()
	var turn_like := 1.0 - float(empties) / float(total)
	var candidates: Array[Dictionary] = []
	for i in items.size():
		if used[i]:
			continue
		var item: String = items[i]
		match item:
			"shield":
				if turn_like > 0.55:
					continue
				var cand := _best_flag_target(e, color, "shield")
				if cand >= 0:
					candidates.append({"item": item, "cell": cand, "score": 8.0})
			"rock":
				var cand2 := _best_flag_target(e, color, "rock")
				if cand2 >= 0:
					candidates.append({"item": item, "cell": cand2, "score": 18.0})
			"vane":
				if rng.randf() < 0.75:
					continue
				var cand3 := _best_flag_target(e, color, "vane")
				if cand3 >= 0:
					candidates.append({"item": item, "cell": cand3, "score": 4.0})
			"hammer":
				if turn_like < 0.25:
					continue
				var cand4 := _best_hammer_target(e, color)
				if cand4 >= 0:
					candidates.append({"item": item, "cell": cand4, "score": 12.0})
			"bomb":
				if turn_like < 0.30:
					continue
				var cand5 := _best_bomb_target(e, color)
				if cand5 >= 0:
					candidates.append({"item": item, "cell": cand5, "score": 16.0})
	if candidates.is_empty():
		return {}
	candidates.sort_custom(func(a, b): return a["score"] > b["score"])
	if rng.randf() > 0.55:
		return {}
	return candidates[0]


func _best_flag_target(e: ReversiEngine, color: int, kind: String) -> int:
	var best := -1
	var best_score := -INF
	var corners := [0, e.n - 1, (e.n - 1) * e.n, e.n * e.n - 1]
	for i in e.cells.size():
		if e.cells[i] != color:
			continue
		if (e.flags[i] & (ReversiEngine.FLAG_SPECIAL | ReversiEngine.FLAG_ROCK)) != 0:
			continue
		# 固定格已经有棋盘保护，圣盾/磐石加在这里没有意义（墙头草优先级高于棋盘，允许）
		if kind != "vane" and e.cell_kind[i] == ReversiEngine.CELL_FIXED:
			continue
		var score := 0.0
		var x := i % e.n
		var y := i / e.n
		if corners.has(i):
			score += 30.0
		elif x == 0 or y == 0 or x == e.n - 1 or y == e.n - 1:
			score += 18.0
		score += float(e.neighbors(i).size()) * 0.5
		if kind == "vane":
			score -= 6.0
		if kind == "shield" and (e.flags[i] & ReversiEngine.FLAG_SHIELD) != 0:
			continue
		if kind == "rock" and (e.flags[i] & ReversiEngine.FLAG_ROCK) != 0:
			continue
		if score > best_score:
			best_score = score
			best = i
	return best


func _best_hammer_target(e: ReversiEngine, color: int) -> int:
	var foe := ReversiEngine.opponent(color)
	var best := -1
	var best_score := -INF
	for i in e.cells.size():
		if e.cells[i] != foe:
			continue
		if (e.flags[i] & (ReversiEngine.FLAG_SPECIAL | ReversiEngine.FLAG_ROCK)) != 0:
			continue
		var score := 0.0
		if _is_corner(i, e.n):
			score += 26.0
		var x := i % e.n
		var y := i / e.n
		if x == 0 or y == 0 or x == e.n - 1 or y == e.n - 1:
			score += 10.0
		if (e.flags[i] & ReversiEngine.FLAG_SHIELD) != 0:
			score += 6.0
		if score > best_score:
			best_score = score
			best = i
	if best_score < 10.0:
		return -1
	return best


func _best_bomb_target(e: ReversiEngine, color: int) -> int:
	var foe := ReversiEngine.opponent(color)
	var best := -1
	var best_score := 0.0
	for i in e.cells.size():
		if e.cells[i] == ReversiEngine.EMPTY:
			continue
		if (e.flags[i] & (ReversiEngine.FLAG_SPECIAL | ReversiEngine.FLAG_ROCK)) != 0:
			continue
		var gain := 0
		var loss := 0
		for j in e.neighbors(i):
			if e.cells[j] == foe and (e.flags[j] & (ReversiEngine.FLAG_SPECIAL | ReversiEngine.FLAG_ROCK)) == 0:
				gain += 1
			elif e.cells[j] == color:
				loss += 1
		if e.cells[i] == color:
			loss += 1
		var score := float(gain) - float(loss) * 0.8
		if score > best_score:
			best_score = score
			best = i
	if best_score < 4.0:
		return -1
	return best
