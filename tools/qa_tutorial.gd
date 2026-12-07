extends Node
## 新手教程全流程验收：高亮步骤 → 首次部署 → 货币提示 → 商店购买/替换 → 教程完成。

var _fails := 0


func _ready() -> void:
	GameSettings.enable_qa_save()  # 隔离存档，不污染玩家进度
	await get_tree().process_frame
	GameSettings.battle_act = 1
	GameSettings.last_difficulty = 0
	GameSettings.tutorial_done = false
	GameSettings.save_settings()
	var game := (load("res://scenes/game.tscn") as PackedScene).instantiate()
	add_child(game)
	await _wait(1.5)
	print("[TUT] active=", game.get("tutorial_active"))

	# 依次点“下一步”走完 5 个高亮步骤
	for step in 5:
		var overlay = game.get("_tutorial_overlay")
		if overlay == null:
			_fail("教程步骤 %d：没有高亮层" % step)
			break
		var btn := _find_button(overlay, "下一步")
		if btn == null:
			_fail("教程步骤 %d：没有下一步按钮" % step)
			break
		btn.emit_signal("pressed")
		await _wait(0.35)
		print("[TUT] step ", step, " -> stage ", game.get("tutorial_stage"))

	# 等玩家回合并部署第一手
	if not await _wait_player_turn(game, 12.0):
		_fail("教程：等不到玩家回合")
	else:
		var legal: PackedInt32Array = game.get("_board").get("legal")
		if legal.is_empty():
			_fail("教程：没有合法点")
		else:
			game.call("_on_cell_clicked", legal[0])
			await _wait(2.0)
			var modal := game.get_node_or_null("Modal")
			_ok(modal != null, "首次部署后弹出“村民得救了”")
			var cont := _find_button(modal, "继续")
			if cont != null:
				cont.emit_signal("pressed")
			await _wait(2.0)
			print("[TUT] first move done=", game.get("tutorial_first_move_done"),
				" stage=", game.get("tutorial_stage"))

	# 货币达到 25 时提示商店；先给足货币再走一手
	game.set("coins", 30)
	if await _wait_player_turn(game, 12.0):
		var legal2: PackedInt32Array = game.get("_board").get("legal")
		if not legal2.is_empty():
			game.call("_on_cell_clicked", legal2[1 % legal2.size()])
			await _wait(2.0)
	var prompt = game.get("_tutorial_overlay")
	if prompt != null:
		var go := _find_button(prompt, "去看看")
		if go != null:
			go.emit_signal("pressed")
			await _wait(0.8)
	print("[TUT] shop=", game.get("shop_panel") != null, " blocked=", game.get("ui_blocked"))

	var shop = game.get("shop_panel")
	if shop != null:
		game.set("coins", 100)
		var bought: bool = game.call("buy_item", 0, 1)
		var swapped: bool = game.call("swap_item", 1, "bomb")
		_ok(bought, "教程商店：购买成功")
		_ok(swapped, "教程商店：替换成功")
		shop.call("_close")
		await _wait(0.8)
	var done_modal := game.get_node_or_null("Modal")
	_ok(done_modal != null, "教程完成弹窗出现")
	_ok(bool(GameSettings.tutorial_done), "教程已标记完成并保存")
	print("[TUT] done fails=", _fails)
	game.set("match_over", true)
	game.free()
	await _wait(0.3)
	print("[TUT] exit fails=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _ok(cond: bool, msg: String) -> void:
	if cond:
		print("  [PASS] ", msg)
	else:
		_fail(msg)


func _fail(msg: String) -> void:
	_fails += 1
	print("  [FAIL] ", msg)


func _find_button(root: Node, text: String) -> Button:
	if root == null:
		return null
	for ch in root.get_children():
		if ch is Button and String(ch.text).find(text) >= 0:
			return ch
	for ch in root.get_children():
		var found := _find_button(ch, text)
		if found != null:
			return found
	return null


func _wait_player_turn(game: Node, timeout: float) -> bool:
	var elapsed := 0.0
	while elapsed < timeout:
		if game.get("match_over"):
			return false
		if game.get("current_color") == game.get("player_color") and not game.get("anim_busy"):
			return true
		await _wait(0.2)
		elapsed += 0.2
	return false


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
