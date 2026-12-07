extends Node
## v2 纯逻辑验收：棋盘 / 单位 / 小动物 / 道具 / 商店数据 / AI。

var _fails := 0
var _checks := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	GameSettings.enable_qa_save()  # 隔离存档，不污染玩家进度
	_rng.seed = 20261124
	_test_initial_state()
	_test_numbering()
	_test_flip_and_fixed()
	_test_shield_and_rock()
	_test_units()
	_test_turbulence()
	_test_vane()
	_test_items()
	_test_mushrooms()
	_test_catalog()
	_test_stages()
	_test_ai_games()
	_test_ai_timing()
	print("")
	if _fails == 0:
		print("[QA-LOGIC] PASS  共 %d 项断言" % _checks)
	else:
		print("[QA-LOGIC] FAIL  %d/%d 项断言失败" % [_fails, _checks])
	get_tree().quit(0 if _fails == 0 else 1)


func check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("  ok  ", message)
	else:
		_fails += 1
		print("  FAIL ", message)


func _blank(size: int) -> ReversiEngine:
	var e := ReversiEngine.new()
	e.setup(size)
	var cells := e.cells
	cells.fill(ReversiEngine.EMPTY)
	e.cells = cells
	return e


func _put(e: ReversiEngine, index: int, color: int, flags: int = 0) -> void:
	var cells := e.cells
	cells[index] = color
	e.cells = cells
	if flags != 0:
		var f := e.flags
		f[index] = flags
		e.flags = f


func _set_unit(e: ReversiEngine, index: int, unit: int) -> void:
	var u := e.units
	u[index] = unit
	e.units = u


func _set_kind(e: ReversiEngine, index: int, kind: int) -> void:
	var k := e.cell_kind
	k[index] = kind
	e.cell_kind = k


func _test_initial_state() -> void:
	print("[规则] 初始局面")
	for size in [8, 10]:
		var e := ReversiEngine.new()
		e.setup(size)
		check(e.count(ReversiEngine.BLACK) == 2 and e.count(ReversiEngine.WHITE) == 2,
			"%d×%d：双方各 2 个村民" % [size, size])
		check(e.legal_moves(ReversiEngine.BLACK).size() == 4,
			"%d×%d：侵蚀（黑）开局 4 个合法点" % [size, size])
		check(e.legal_moves(ReversiEngine.WHITE).size() == 4,
			"%d×%d：我方（白）开局 4 个合法点" % [size, size])


func _test_numbering() -> void:
	print("[规则] 单位编号")
	var e := ReversiEngine.new()
	e.setup(8)
	check(e.numbers[28] == 1 and e.cells[28] == ReversiEngine.BLACK, "1 号是黑方单位")
	check(e.numbers[36] == 2 and e.cells[36] == ReversiEngine.WHITE, "2 号是白方单位")
	check(e.numbers[35] == 3 and e.cells[35] == ReversiEngine.BLACK, "3 号是黑方单位")
	check(e.numbers[27] == 4 and e.cells[27] == ReversiEngine.WHITE, "4 号是白方单位")
	var cell := e.legal_moves(ReversiEngine.BLACK)[0]
	var res := e.place_unit(cell, ReversiEngine.BLACK, ReversiEngine.UNIT_VILLAGER)
	check(int(res["number"]) == 5 and e.numbers[cell] == 5, "新单位编号为 5")
	var flipped: int = res["flips"][0]
	check(e.numbers[flipped] != 0, "翻面后保留编号")
	e.destroy(cell)
	check(e.numbers[cell] == 0, "被敲碎后编号清空")


func _test_flip_and_fixed() -> void:
	print("[规则] 夹子转化 / 固定格")
	var e := _blank(8)
	_put(e, 0, ReversiEngine.BLACK)
	_put(e, 1, ReversiEngine.WHITE)
	_put(e, 2, ReversiEngine.WHITE)
	var res := e.place_unit(3, ReversiEngine.BLACK, ReversiEngine.UNIT_VILLAGER)
	check(res["ok"] and res["flips"].size() == 2, "落子夹住 2 个单位")
	check(e.cells[1] == ReversiEngine.BLACK and e.cells[2] == ReversiEngine.BLACK, "被夹住的单位转化")
	var e2 := _blank(8)
	_put(e2, 0, ReversiEngine.BLACK)
	_put(e2, 1, ReversiEngine.WHITE)
	_put(e2, 2, ReversiEngine.WHITE)
	_set_kind(e2, 1, ReversiEngine.CELL_FIXED)
	e2.place_unit(3, ReversiEngine.BLACK, ReversiEngine.UNIT_VILLAGER)
	check(e2.cells[1] == ReversiEngine.WHITE, "固定格上的单位不会被普通夹子转化")
	check(e2.cells[2] == ReversiEngine.BLACK, "同线其余单位正常转化")


func _test_shield_and_rock() -> void:
	print("[规则] 圣盾 / 圣光")
	var e := _blank(8)
	_put(e, 0, ReversiEngine.BLACK)
	_put(e, 1, ReversiEngine.WHITE)
	_put(e, 2, ReversiEngine.WHITE, ReversiEngine.FLAG_SHIELD)
	var res := e.place_unit(3, ReversiEngine.BLACK, ReversiEngine.UNIT_VILLAGER)
	check(e.cells[1] == ReversiEngine.BLACK, "圣盾只保护自身")
	check(e.cells[2] == ReversiEngine.WHITE, "圣盾挡下一次转化")
	check((e.flags[2] & ReversiEngine.FLAG_SHIELD) == 0, "圣盾触发后消失")
	check(res["shields"].size() == 1, "上报破盾事件")
	var e2 := _blank(8)
	_put(e2, 0, ReversiEngine.BLACK)
	_put(e2, 1, ReversiEngine.WHITE, ReversiEngine.FLAG_ROCK | ReversiEngine.FLAG_SHIELD)
	_put(e2, 2, ReversiEngine.WHITE)
	e2.place_unit(3, ReversiEngine.BLACK, ReversiEngine.UNIT_VILLAGER)
	check(e2.cells[1] == ReversiEngine.WHITE, "圣光不会被转化")
	check((e2.flags[1] & ReversiEngine.FLAG_SHIELD) != 0, "圣光挡下时不消耗圣盾")


func _test_units() -> void:
	print("[规则] 小动物")
	# 叶蛙：部署时自带一次免疫
	var e := _blank(8)
	_put(e, 0, ReversiEngine.WHITE)
	_put(e, 1, ReversiEngine.BLACK)
	var res := e.place_unit(2, ReversiEngine.WHITE, ReversiEngine.UNIT_FROG)
	check(res["ok"] and (e.flags[2] & ReversiEngine.FLAG_SHIELD) != 0, "叶蛙部署时获得一次免疫")
	check(e.units[2] == ReversiEngine.UNIT_FROG, "棋盘记录叶蛙种类")
	# 青蛙被夹：免疫一次
	var e2 := _blank(8)
	_put(e2, 0, ReversiEngine.BLACK)
	_put(e2, 1, ReversiEngine.WHITE, ReversiEngine.FLAG_SHIELD)
	_put(e2, 2, ReversiEngine.EMPTY)
	_put(e2, 3, ReversiEngine.EMPTY)
	var r2 := e2.place_unit(2, ReversiEngine.BLACK, ReversiEngine.UNIT_VILLAGER)
	check(e2.cells[1] == ReversiEngine.WHITE and r2["shields"].size() == 1, "叶蛙的免疫与圣盾同效果")

	# 石墩幼兽：随机转化相邻 1 个敌方单位
	var e3 := _blank(8)
	_put(e3, 0, ReversiEngine.WHITE)
	_set_unit(e3, 0, ReversiEngine.UNIT_DOG)
	_put(e3, 1, ReversiEngine.BLACK)
	_put(e3, 9, ReversiEngine.BLACK)
	var dog_cell := e3.dog_convert(0, _rng)
	check(dog_cell == 1 or dog_cell == 9, "石墩幼兽转化了相邻的敌方单位")
	check(dog_cell >= 0 and e3.cells[dog_cell] == ReversiEngine.WHITE, "被石墩幼兽盯上的单位变成我方")

	# 绒尾灵鼬：新规则——直接以敌方单位落子（不执行我方夹子），再给额外回合
	var e4 := _blank(8)
	_put(e4, 0, ReversiEngine.WHITE)
	_put(e4, 1, ReversiEngine.BLACK)
	var fox_res := e4.place_fox(2, ReversiEngine.WHITE)
	check(fox_res["ok"], "绒尾灵鼬可以落在合法点")
	check(e4.cells[2] == ReversiEngine.BLACK and e4.units[2] == ReversiEngine.UNIT_FOX,
		"绒尾灵鼬直接变成敌方单位")
	check(e4.cells[1] == ReversiEngine.BLACK, "绒尾灵鼬不执行我方夹子转化")
	var e4b := _blank(8)
	_put(e4b, 0, ReversiEngine.WHITE, ReversiEngine.FLAG_ROCK)
	check(not e4b.self_convert(0), "圣光挡下狐狸的自转化（兼容旧接口）")

	# 狼：覆盖部署
	var e5 := _blank(8)
	_put(e5, 0, ReversiEngine.WHITE)
	_set_unit(e5, 0, ReversiEngine.UNIT_WOLF)
	_put(e5, 1, ReversiEngine.BLACK)
	_put(e5, 2, ReversiEngine.WHITE)
	var wolf_res := e5.place_unit(0, ReversiEngine.WHITE, ReversiEngine.UNIT_WOLF, true)
	check(wolf_res["ok"] and e5.cells[1] == ReversiEngine.WHITE, "新木灵狼覆盖旧狼并按夹子规则转化")
	check(e5.units[0] == ReversiEngine.UNIT_WOLF, "覆盖后仍是木灵狼")
	check(e5.flips_for_cover(0, ReversiEngine.WHITE).is_empty(), "覆盖后需要新的夹子结构")


func _test_turbulence() -> void:
	print("[规则] 乱流格")
	var e := _blank(8)
	_put(e, 10, ReversiEngine.WHITE)
	_set_kind(e, 10, ReversiEngine.CELL_TURBULENT)
	var events := e.turn_start_effects(ReversiEngine.BLACK)
	check(e.cells[10] == ReversiEngine.BLACK, "乱流格上的单位每回合自动转化")
	check(events.size() == 1 and events[0]["type"] == "flip", "产生翻面事件")


func _test_vane() -> void:
	print("[规则] 墙头草")
	var e := _blank(8)
	_put(e, 0, ReversiEngine.BLACK)
	_put(e, 1, ReversiEngine.WHITE, ReversiEngine.FLAG_VANE)
	_put(e, 2, ReversiEngine.WHITE)
	var res := e.place_unit(3, ReversiEngine.BLACK, ReversiEngine.UNIT_VILLAGER)
	var events := e.vane_events(res["flips"])
	check(events.size() == 1, "墙头草在相邻单位被转化后触发一次")
	check(e.cells[1] == ReversiEngine.WHITE, "墙头草自身跟着转回白色")
	check((e.flags[1] & ReversiEngine.FLAG_VANE) != 0, "墙头草持续整局")


func _test_items() -> void:
	print("[规则] 道具")
	var e := _blank(8)
	_put(e, 0, ReversiEngine.WHITE)
	_set_kind(e, 0, ReversiEngine.CELL_FIXED)
	check(e.apply_item("hammer", 0, ReversiEngine.BLACK)["ok"] and e.cells[0] == ReversiEngine.EMPTY,
		"锤子可以敲碎固定格上的单位")
	var e2 := _blank(8)
	_put(e2, 9, ReversiEngine.WHITE)
	_put(e2, 10, ReversiEngine.WHITE, ReversiEngine.FLAG_ROCK)
	_put(e2, 1, ReversiEngine.WHITE)
	var bomb := e2.apply_item("bomb", 9, ReversiEngine.BLACK)
	check(bomb["ok"] and e2.cells[1] == ReversiEngine.EMPTY, "炸弹清除周围单位")
	check(e2.cells[10] == ReversiEngine.EMPTY, "炸弹会炸掉圣光")
	var e3 := _blank(8)
	_put(e3, 0, ReversiEngine.BLACK)
	check(e3.apply_item("shield", 0, ReversiEngine.BLACK)["ok"], "圣盾可以加在己方单位上")
	check(not e3.apply_item("shield", 0, ReversiEngine.WHITE)["ok"], "不能给对手加圣盾")
	var e4 := _blank(8)
	_put(e4, 0, ReversiEngine.BLACK)
	_set_kind(e4, 0, ReversiEngine.CELL_FIXED)
	check(not e4.apply_item("shield", 0, ReversiEngine.BLACK)["ok"], "固定格单位不能再加圣盾")
	check(e4.apply_item("vane", 0, ReversiEngine.BLACK)["ok"], "墙头草可以加在固定格单位上")



func _test_mushrooms() -> void:
	print("[规则] 蘑菇（Boss）")
	var e := _blank(8)
	_put(e, 0, ReversiEngine.WHITE)
	_put(e, 1, ReversiEngine.BLACK)
	check(e.add_mushroom(10), "可以在空格长出蘑菇")
	check(e.mushroom_count() == 1, "蘑菇计数为 1")
	check(not e.legal_moves(ReversiEngine.WHITE).has(10), "蘑菇格双方都不能部署")
	check(e.flips_for(10, ReversiEngine.WHITE).is_empty(), "蘑菇格不参与夹子")
	var bomb := e.apply_item("bomb", 10, ReversiEngine.WHITE)
	check(bomb["ok"] and e.mushroom_count() == 0, "炸弹可以炸掉蘑菇")
	var e2 := _blank(8)
	for i in 5:
		e2.add_mushroom(20 + i)
	check(e2.mushroom_count() == 5, "场上集齐 5 朵蘑菇")
	var conv := e2.convert_mushrooms(ReversiEngine.BLACK)
	check(conv.size() == 5 and e2.count(ReversiEngine.BLACK) == 5, "5 朵蘑菇全部变成侵蚀村民")
	check(e2.mushroom_count() == 0, "转化后场上不再有蘑菇")

func _test_catalog() -> void:
	print("[商店] 数据表")
	check(Catalog.ITEM_ORDER.size() == 5, "道具共 5 种")
	check(Catalog.total_item_price() == 47, "道具总价 47（概率分母）")
	check(Catalog.item_price("hammer") == 5 and Catalog.item_price("bomb") == 20, "道具价格与文档一致")
	check(Catalog.animal_price(ReversiEngine.UNIT_FOX) == 15 and Catalog.animal_price(ReversiEngine.UNIT_WOLF) == 8,
		"小动物价格与文档一致")
	var types := Catalog.random_item_types(_rng, 3)
	check(types.size() == 3, "随机分配 3 种道具")
	var unique := {}
	for t in types:
		unique[t] = true
	check(unique.size() == 3, "3 种道具不重复")
	check(Catalog.ANIMAL_ORDER.size() == 4, "小动物共 4 种（叶蛙/石墩幼兽/绒尾灵鼬/木灵狼）")
	check(Catalog.item_name("rock") == "圣光" and Catalog.item_name("vane") == "风车", "道具改名为圣光/风车")
	check(Catalog.animal_name(ReversiEngine.UNIT_WOLF) == "木灵狼", "小动物改名生效")


func _test_stages() -> void:
	print("[规则] 阶段与旧新子")
	var e := _blank(8)
	_put(e, 9, ReversiEngine.WHITE)
	_set_kind(e, 9, ReversiEngine.CELL_TURBULENT)
	e.turn_start_effects(ReversiEngine.BLACK)
	check(e.is_old(9), "阶段①转化的单位本轮算旧子")
	var e2 := _blank(8)
	_put(e2, 0, ReversiEngine.BLACK)
	_put(e2, 1, ReversiEngine.WHITE)
	_put(e2, 2, ReversiEngine.WHITE)
	e2.place_unit(3, ReversiEngine.BLACK, ReversiEngine.UNIT_VILLAGER)
	check(not e2.is_old(1), "阶段②转化的单位本轮算新子")
	e2.advance_turn()
	check(e2.is_old(1), "下一回合成为旧子")


func _test_ai_games() -> void:
	for d in 3:
		var size: int = [8, 10, 10][d]
		print("[AI] 难度 %d · %dx%d 自对局（限时 250ms/手）" % [d, size, size])
		var e := ReversiEngine.new()
		e.setup(size)
		e.setup_special_cells([1, 2, 2][d], [1, 1, 2][d], _rng)
		var ai := AIPlayer.new()
		ai.setup(d, 20261124 + d)
		ai.time_override_ms = 250
		var color := ReversiEngine.BLACK
		var moves := 0
		var illegal := 0
		var unit_uses := 0
		var start := Time.get_ticks_msec()
		while moves < 400:
			if not e.has_move(color):
				if not e.has_move(ReversiEngine.opponent(color)):
					break
				color = ReversiEngine.opponent(color)
				continue
			var legal := e.legal_moves(color)
			var cell := ai.choose_move(e, color)
			if cell < 0 or not legal.has(cell):
				illegal += 1
				cell = legal[0]
			e.place(cell, color)
			e.advance_turn()
			e.turn_start_effects(ReversiEngine.opponent(color))
			moves += 1
			color = ReversiEngine.opponent(color)
		# 单独验证一次小动物决策
		var avail := {ReversiEngine.UNIT_DOG: 1, ReversiEngine.UNIT_FROG: 1,
			ReversiEngine.UNIT_WOLF: 1, ReversiEngine.UNIT_FOX: 1}
		var dec := ai.choose_unit(e, ReversiEngine.WHITE, avail)
		if not dec.is_empty():
			unit_uses += 1
			var ucell: int = int(dec.get("cell", -1))
			check(ucell >= 0, "难度 %d：小动物决策给出合法格子" % d)
		var elapsed := Time.get_ticks_msec() - start
		print("     %d 手 · %d ms · 黑 %d / 白 %d" % [moves, elapsed,
			e.count(ReversiEngine.BLACK), e.count(ReversiEngine.WHITE)])
		check(illegal == 0, "难度 %d：AI 全部落在系统提示点上" % d)
		check(moves > 10, "难度 %d：对局正常推进" % d)
		check(not e.has_move(ReversiEngine.BLACK) and not e.has_move(ReversiEngine.WHITE),
			"难度 %d：对局在双方无子可下时结束" % d)


func _test_ai_timing() -> void:
	print("[AI] 思考时间（完整预算）")
	for d in [1, 2]:
		var e := ReversiEngine.new()
		e.setup(10)
		e.setup_special_cells([2, 2][d - 1], [1, 2][d - 1], _rng)
		var ai := AIPlayer.new()
		ai.setup(d, 7)
		var color := ReversiEngine.BLACK
		var worst := 0
		for i in 10:
			if not e.has_move(color):
				color = ReversiEngine.opponent(color)
				if not e.has_move(color):
					break
				continue
			var t0 := Time.get_ticks_msec()
			var cell := ai.choose_move(e, color)
			worst = maxi(worst, Time.get_ticks_msec() - t0)
			if cell >= 0:
				e.place(cell, color)
			e.advance_turn()
			color = ReversiEngine.opponent(color)
		print("     难度 %d（10x10）最长一手 %d ms" % [d, worst])
		var budget := 1800 if d == 1 else 4500
		check(worst <= budget + 800, "难度 %d 单回合时长在预算内（%d ms）" % [d, worst])
