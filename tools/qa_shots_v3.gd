extends Node
## v3 截图与界面断言：主菜单 / 三幕对话 / 难度 / 像素棋盘 / 商店 / 教程 / 蘑菇 / 结局 / 规则 / 设置 / 关于 / 失败。

var _fails := 0
var _game: Node


func _ready() -> void:
	GameSettings.enable_qa_save()  # 隔离存档，不污染玩家进度
	await get_tree().process_frame
	GameSettings.tutorial_done = true
	GameSettings.story_stage = 1
	GameSettings.story_phase = "dialogue"

	# 主菜单（展示“继续”）
	GameSettings.story_stage = 2
	GameSettings.story_phase = "dialogue"
	GameSettings.save_settings()
	await _show_scene("res://scenes/menu.tscn", "01_menu")
	await _save("01_menu")
	# 三幕对话
	for stage in [1, 2, 3, 4]:
		GameSettings.story_stage = stage
		GameSettings.story_phase = "dialogue"
		var story := await _show_scene("res://scenes/story.tscn", "story_stage%d" % stage, 1.2)
		story.call("_on_click")
		await _wait(0.2)
		if stage == 3:
			for i in 30:
				if not is_instance_valid(story):
					break
				if String(story.get("_name_label").text) == "蘑菇大王":
					break
				story.call("_on_click")
				await _wait(0.12)
			await _wait(0.9)
		await _save(["02_story_act1", "03_story_act2", "04_story_act3", "05_story_epilogue"][stage - 1])

	# 难度（用剧情背景）
	GameSettings.battle_act = 2
	GameSettings.story_bg = "res://assets/art/bg_story_corrupt.png"
	await _show_scene("res://scenes/difficulty.tscn", "06_difficulty")
	await _save("06_difficulty")

	# 8×8 对局 + 商店
	GameSettings.tutorial_done = true
	GameSettings.story_phase = "battle"
	GameSettings.battle_act = 1
	GameSettings.last_difficulty = 0
	GameSettings.tutorial_done = true
	_game = await _show_scene("res://scenes/game.tscn", "07_game_8", 1.8)
	await _save("07_game_8")
	_game.call("_fly_coins", [27], 5, 27)
	await _wait(0.28)
	await _save("07c_coin_fly")
	await _wait(1.0)
	# 长按道具查看效果
	_game.call("_on_slot_down", "item", 0)
	await _wait(0.7)
	await _save("07b_longpress")
	_game.call("_on_slot_up")
	await _wait(0.3)
	await _wait_player(_game, 10.0)
	_game.set("coins", 100)
	_game.call("_refresh_ui")
	_game.call("_open_shop")
	await _wait(0.5)
	await _save("08_shop")
	var shop = _game.get("shop_panel")
	if shop != null:
		shop.call("_open_purchase", "item", 0)
		await _wait(0.4)
		await _save("08b_purchase")
		shop.call("_clear_modal")
		await _wait(0.2)
		shop.call("_close")
	await _wait(0.4)
	await _wait_player(_game, 10.0)
	# 重新开始弹窗
	_game.call("_confirm_restart")
	await _wait(0.4)
	await _save("09b_restart")
	var rmodal = _game.get_node_or_null("Modal")
	if rmodal != null:
		rmodal.queue_free()
	await _wait(0.3)
	# 失败窗口
	_game.call("_finish_match", false, "")
	await _wait(0.5)
	await _save("09_failure")
	_game.set("match_over", true)
	_free_current()

	# 10×10
	GameSettings.battle_act = 2
	GameSettings.last_difficulty = 1
	GameSettings.story_phase = "battle"
	var g2 := await _show_scene("res://scenes/game.tscn", "10_game_10", 1.8)
	await _save("10_game_10")
	g2.set("match_over", true)
	_free_current()

	# Boss 蘑菇
	GameSettings.battle_act = 3
	GameSettings.last_difficulty = 2
	var g3 := await _show_scene("res://scenes/game.tscn", "boss", 1.5)
	var eng: ReversiEngine = g3.get("engine")
	var placed := 0
	for i in eng.cells.size():
		if placed >= 5:
			break
		if eng.cells[i] == ReversiEngine.EMPTY and eng.mushrooms[i] == 0:
			eng.add_mushroom(i)
			placed += 1
	g3.call("_refresh_ui")
	g3.get("_board").queue_redraw()
	await _wait(0.4)
	await _save("11_boss_mushroom")
	g3.set("match_over", true)
	_free_current()

	# 教程
	GameSettings.tutorial_done = false
	GameSettings.battle_act = 1
	GameSettings.last_difficulty = 0
	var gt := await _show_scene("res://scenes/game.tscn", "tutorial", 1.5)
	await _save("12_tutorial")
	gt.set("match_over", true)
	_free_current()
	GameSettings.tutorial_done = true
	GameSettings.save_settings()

	# 结局窗口：stage 4 对话点到底
	GameSettings.story_stage = 4
	GameSettings.story_phase = "dialogue"
	var story4 := await _show_scene("res://scenes/story.tscn", "ending", 0.8)
	for i in 30:
		if story4.get_node_or_null("Modal") != null:
			break
		story4.call("_on_click")
		await _wait(0.08)
	await _wait(0.4)
	await _save("13_ending")
	_free_current()

	# 规则 / 设置 / 关于
	await _show_scene("res://scenes/rules.tscn", "14_rules", 0.8)
	await _save("14_rules")
	await _show_scene("res://scenes/settings.tscn", "15_settings", 0.6)
	await _save("15_settings")
	await _show_scene("res://scenes/about.tscn", "16_about", 0.6)
	await _save("16_about")

	_check(_fails == 0, "截图流程无失败")
	print("[SHOTS3] fails=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _show_scene(path: String, tag: String, delay: float = 0.9) -> Node:
	_free_current()
	var scene := (load(path) as PackedScene).instantiate()
	add_child(scene)
	_current = scene
	await _wait(delay)
	return scene


var _current: Node = null


func _free_current() -> void:
	if _current != null and is_instance_valid(_current):
		_current.queue_free()
	_current = null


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


func _save(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("res://docs/screenshots/%s.png" % tag)
	print("[SHOTS3] ", tag)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  [PASS] ", msg)
	else:
		_fails += 1
		print("  [FAIL] ", msg)
