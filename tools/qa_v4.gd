extends Node
## v4 验收：商店 UI 一次买多个、长按效果、炸弹空格、重新开始弹窗、对话框尖尖、Boss 立绘（P2）。

var _fails := 0


func _ready() -> void:
	GameSettings.enable_qa_save()  # 隔离存档，不污染玩家进度
	await get_tree().process_frame
	GameSettings.tutorial_done = true
	GameSettings.story_phase = "battle"
	GameSettings.battle_act = 1
	GameSettings.last_difficulty = 0
	var game := (load("res://scenes/game.tscn") as PackedScene).instantiate()
	add_child(game)
	await _wait(2.0)
	await _wait_player(game, 15.0)

	# 商店 UI：+ 两次后确认，应买 3 个、扣 3 份
	game.set("coins", 100)
	game.call("_open_shop")
	await _wait(0.4)
	var shop = game.get("shop_panel")
	_check(shop != null, "商店打开")
	var items: Array = game.get("items")
	var price: int = Catalog.item_price(String(items[0]))
	var qty_before: int = int(game.get("item_qty")[0])
	shop.call("_open_purchase", "item", 0)
	await _wait(0.3)
	var plus := _find_button(shop, "+")
	_check(plus != null, "购买弹窗有 + 按钮")
	if plus != null:
		plus.emit_signal("pressed")
		plus.emit_signal("pressed")
	await _wait(0.2)
	var confirm := _find_button(shop, "确认购买")
	_check(confirm != null, "购买弹窗有确认按钮")
	if confirm != null:
		confirm.emit_signal("pressed")
	await _wait(0.3)
	_check(int(game.get("item_qty")[0]) == qty_before + 3,
		"商店 UI 一次购买 3 个（数量 +3）")
	_check(int(game.get("coins")) == 100 - price * 3, "商店 UI 扣 3 份货币")
	shop.call("_close")
	await _wait(0.3)

	# 长按道具/小动物显示效果，计时继续
	game.set("turn_time", 30.0)
	game.call("_on_slot_down", "item", 0)
	await _wait(0.6)
	_check(game.get("_lp_panel") != null, "长按道具显示效果气泡")
	_check(bool(game.get("timer_running")), "查看效果时倒计时不停止")
	game.call("_on_slot_up")
	await _wait(0.2)
	_check(game.get("_lp_panel") == null, "松手关闭效果气泡")
	game.call("_on_slot_down", "animal", 0)
	await _wait(0.6)
	_check(game.get("_lp_panel") != null, "长按小动物显示效果气泡")
	game.call("_on_slot_up")
	await _wait(0.4)

	# 炸弹可以放在空格并炸掉相邻单位
	var eng: ReversiEngine = game.get("engine")
	var empty := -1
	var neighbor_unit := -1
	for i in eng.cells.size():
		if eng.cells[i] != ReversiEngine.EMPTY:
			continue
		for j in eng.neighbors(i):
			if eng.cells[j] != ReversiEngine.EMPTY:
				empty = i
				neighbor_unit = j
				break
		if empty >= 0:
			break
	if empty >= 0:
		# items 是 Array[String]，必须用同类型数组赋值，否则 set() 会静默失败
		var bomb_items: Array[String] = ["bomb", String(items[1]), String(items[2])]
		game.set("items", bomb_items)
		var qty_arr: Array[int] = game.get("item_qty")
		qty_arr[0] = 1
		game.set("item_qty", qty_arr)
		game.set("pending_item", "bomb")
		game.set("pending_item_index", 0)
		game.call("_on_item_target", empty)
		await _wait(0.5)
		_check(eng.cells[neighbor_unit] == ReversiEngine.EMPTY, "炸弹在空格释放并炸掉相邻单位")
		var qty_after: Array = game.get("item_qty")
		_check(int(qty_after[0]) == 0, "炸弹空格释放会消耗道具")

	# 炸弹可能把场上单位炸光，导致双方都无处可下而直接结束对局。
	# 这种情况下先重开一局，再测「重新开始」弹窗。
	if bool(game.get("match_over")):
		print("  [INFO] 炸弹清场导致对局结束，先重开一局再测弹窗")
		game.call("_restart_match")
		await _wait(2.5)
		await _wait_player(game, 15.0)

	# 重新开始弹窗：切换难度 + 关闭按钮
	# 先等到「玩家回合 + 无动画 + 无残留弹窗」，避免时序抖动导致误判
	await _wait_player(game, 10.0)
	for i in 30:
		if game.get_node_or_null("Modal") != null:
			game.get_node("Modal").free()   # 立即释放，避免同名节点导致新弹窗被改名
			await _wait(0.1)
			continue
		if not game.get("anim_busy") \
				and int(game.get("current_color")) == int(game.get("player_color")):
			break
		await _wait(0.1)
	game.call("_confirm_restart")
	await _wait(0.6)
	var modal := game.get_node_or_null("Modal")
	_check(modal != null, "重新开始弹窗出现")
	var switch_btn := _find_button(modal, "切换难度")
	_check(switch_btn != null, "弹窗有“切换难度”")
	var close_btn := _find_button(modal, "")
	if close_btn != null:
		_check(true, "弹窗有关闭按钮")
	else:
		_check(false, "弹窗缺少关闭按钮")
	# 点击弹窗外区域应关闭
	var dim := _find_dim(modal)
	if dim != null:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = true
		dim.emit_signal("gui_input", ev)
		await _wait(0.2)
		_check(game.get_node_or_null("Modal") == null, "点击弹窗外区域关闭弹窗")
	else:
		_check(false, "找不到弹窗外层")

	# 对话框尖尖与 Boss 立绘
	GameSettings.story_stage = 3
	GameSettings.story_phase = "dialogue"
	var story := (load("res://scenes/story.tscn") as PackedScene).instantiate()
	add_child(story)
	await _wait(0.6)
	_check(story.get("_tail") != null, "对话框有小尖尖")
	for i in 30:
		if not is_instance_valid(story):
			break
		if String(story.get("_name_label").text) == "蘑菇大王":
			break
		story.call("_on_click")
		await _wait(0.12)
	var npc: TextureRect = story.get("_npc")
	_check(npc.texture != null and npc.texture.resource_path.ends_with("boss_mushroom.png")
		and npc.texture.get_size() == Vector2(16, 21),
		"蘑菇大王使用 P2 立绘（16×21）")
	var tail = story.get("_tail")
	_check(is_equal_approx(float(tail.get("tip_x")), 88.0), "NPC 说话时尖尖指向左侧")
	story.queue_free()
	await _wait(0.2)

	print("[V4] fails=", _fails)
	game.set("match_over", true)
	game.queue_free()
	await _wait(0.2)
	get_tree().quit(0 if _fails == 0 else 1)


func _find_button(root: Node, text: String) -> Button:
	if root == null:
		return null
	for ch in root.get_children():
		if ch is Button:
			var b := ch as Button
			if text == "":
				if b.text.strip_edges() == "":
					return b
			elif String(b.text).find(text) >= 0:
				return b
	for ch in root.get_children():
		var found := _find_button(ch, text)
		if found != null:
			return found
	return null


func _find_dim(root: Node) -> ColorRect:
	if root == null:
		return null
	for ch in root.get_children():
		if ch is ColorRect:
			return ch
	for ch in root.get_children():
		var found := _find_dim(ch)
		if found != null:
			return found
	return null


func _wait_player(game: Node, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if not game.get("match_over") and int(game.get("current_color")) == ReversiEngine.WHITE \
				and not game.get("anim_busy") and game.get("shop_panel") == null:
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
		_fails += 1
		print("  [FAIL] ", msg)
