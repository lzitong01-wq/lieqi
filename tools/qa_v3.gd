extends Node
## v3 对局验收：商店计时、一次购买多个、炸弹炸蘑菇、绒尾灵鼬与蘑菇生成。

var _fails := 0


func _ready() -> void:
	GameSettings.enable_qa_save()  # 隔离存档，不污染玩家进度
	await get_tree().process_frame
	GameSettings.tutorial_done = true
	GameSettings.story_phase = "battle"
	GameSettings.battle_act = 3
	GameSettings.last_difficulty = 2
	var game := (load("res://scenes/game.tscn") as PackedScene).instantiate()
	add_child(game)
	await _wait(2.0)
	await _wait_player(game, 15.0)
	var eng: ReversiEngine = game.get("engine")
	_check(eng != null, "第三关 Boss 对局已开始")

	# 商店计时：暂停后恢复剩余时间，不重置为 45
	game.set("turn_time", 30.0)
	game.call("_open_shop")
	await _wait(0.5)
	_check(game.get("shop_panel") != null, "商店可以打开")
	game.get("shop_panel").call("_close")
	await _wait(0.4)
	_check(absf(float(game.get("turn_time")) - 30.0) < 2.0, "离开商店后继续剩余计时（约 30 秒）")

	# 一次购买 3 个：扣 3 份货币、加 3 个数量
	game.set("coins", 100)
	var items: Array = game.get("items")
	var price: int = Catalog.item_price(String(items[0]))
	var qty_before: int = int(game.get("item_qty")[0])
	var coins_before: int = int(game.get("coins"))
	var bought: bool = game.call("buy_item", 0, 3)
	_check(bought and int(game.get("item_qty")[0]) == qty_before + 3, "一次买 3 个，数量 +3")
	_check(int(game.get("coins")) == coins_before - price * 3, "一次买 3 个，扣 3 份货币")

	# 炸弹炸蘑菇
	var empty := -1
	for i in eng.cells.size():
		if eng.cells[i] == ReversiEngine.EMPTY and eng.mushrooms[i] == 0:
			empty = i
			break
	if empty >= 0:
		eng.add_mushroom(empty)
		game.get("_board").queue_redraw()
		game.call("_apply_item", "bomb", empty, true)
		await _wait(0.4)
		_check(eng.mushrooms[empty] == 0, "炸弹可以炸掉蘑菇")

	# 绒尾灵鼬：直接变成敌方单位，并给额外回合（第三关同时长蘑菇）
	game.get("animal_uses")[ReversiEngine.UNIT_FOX] = 1
	game.set("pending_animal", ReversiEngine.UNIT_FOX)
	var legal: PackedInt32Array = game.get("_board").legal
	if legal.is_empty():
		_fail("没有合法落点，无法测试绒尾灵鼬")
	else:
		var cell := legal[0]
		game.call("_do_move", cell, ReversiEngine.WHITE, ReversiEngine.UNIT_FOX, false)
		await _wait(2.5)
		_check(eng.cells[cell] == ReversiEngine.BLACK and eng.units[cell] == ReversiEngine.UNIT_FOX,
			"绒尾灵鼬以敌方单位落子")
		_check(int(game.get("current_color")) == ReversiEngine.WHITE, "绒尾灵鼬后仍是我方回合（额外回合）")
		_check(eng.mushroom_count() >= 1, "第三关玩家行动结束时长出蘑菇")

		# 补足到 5 朵，再走一手：达到 5 朵后全部变成侵蚀村民
		var black_before := eng.count(ReversiEngine.BLACK)
		var added := 0
		for i in eng.cells.size():
			if added >= 4:
				break
			if eng.cells[i] == ReversiEngine.EMPTY and eng.mushrooms[i] == 0:
				eng.add_mushroom(i)
				added += 1
		var legal2: PackedInt32Array = game.get("_board").legal
		if not legal2.is_empty():
			game.call("_do_move", legal2[0], ReversiEngine.WHITE, ReversiEngine.UNIT_VILLAGER, false)
			await _wait(3.0)
			_check(eng.mushroom_count() == 0, "集齐 5 朵后蘑菇全部转化")
			_check(eng.count(ReversiEngine.BLACK) >= black_before + 5, "蘑菇变成侵蚀方村民")

	print("[V3] fails=", _fails)
	game.set("match_over", true)
	game.queue_free()
	await _wait(0.3)
	get_tree().quit(0 if _fails == 0 else 1)


func _wait_player(game: Node, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if not game.get("match_over") and int(game.get("current_color")) == ReversiEngine.WHITE \
				and not game.get("anim_busy"):
			return true
		await _wait(0.2)
		t += 0.2
	return false


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  [PASS] ", msg)
	else:
		_fail(msg)


func _fail(msg: String) -> void:
	_fails += 1
	print("  [FAIL] ", msg)
