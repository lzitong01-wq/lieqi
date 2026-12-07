extends Node
## 全流程驱动器：跨场景存活，自动点对话、强制胜负、检查存档。

var _fails := 0


func _ready() -> void:
	GameSettings.enable_qa_save()  # 隔离存档，不污染玩家进度
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameSettings.tutorial_done = true
	GameSettings.start_new_run()
	await _wait(0.2)
	# 从第一幕对话开始（模拟主菜单“开始新的旅程”）
	UIKit.goto_scene("res://scenes/story.tscn")
	await _scene_is("Story")
	_check(GameSettings.story_phase == "dialogue", "第一幕从对话开始")
	await _click_through_story()
	await _scene_is("Game")
	_check(GameSettings.story_phase == "battle", "第一幕对话结束后存档为战斗阶段")
	var game := get_tree().current_scene
	_check(int(game.get("act")) == 1, "第一幕进入 8×8 战斗")
	_check(GameSettings.story_phase == "battle", "对话结束已存档为战斗阶段")
	await _wait(0.8)
	game.call("_finish_match", true, "测试胜利")
	await _scene_is("Story")
	_check(GameSettings.story_stage == 2 and GameSettings.story_phase == "dialogue",
		"第一幕胜利后存档到第二幕对话")

	await _click_through_story()
	await _scene_is("Difficulty")
	_check(int(get_tree().current_scene.get("_act")) == 2, "第二幕对话结束进入难度选择")
	_check(GameSettings.story_phase == "battle" and GameSettings.story_stage == 2,
		"难度选择前已存档战斗阶段")
	get_tree().current_scene.call("_start", 1)
	await _scene_is("Game")
	_check(int(get_tree().current_scene.get("act")) == 2, "第二幕战斗为 10×10 普通/困难")
	await _wait(0.8)
	get_tree().current_scene.call("_finish_match", true, "测试胜利")
	await _scene_is("Story")
	_check(GameSettings.story_stage == 3, "第二幕胜利后进入第三幕对话")

	await _click_through_story()
	await _scene_is("Difficulty")
	_check(int(get_tree().current_scene.get("_act")) == 3, "第三幕对话结束进入难度选择")
	get_tree().current_scene.call("_start", 2)
	await _scene_is("Game")
	_check(int(get_tree().current_scene.get("act")) == 3, "第三幕为 Boss 关")
	await _wait(0.8)
	get_tree().current_scene.call("_finish_match", true, "测试胜利")
	await _scene_is("Story")
	_check(GameSettings.story_stage == 4, "第三幕胜利后进入尾声对话")

	await _click_through_story()
	await _wait(0.8)
	var story := get_tree().current_scene
	_check(story != null and story.name == "Story", "尾声后仍停留在剧情场景")
	_check(GameSettings.story_stage == 5 and GameSettings.story_phase == "ending",
		"尾声结束存档为结局阶段")
	_check(story.get_node_or_null("Modal") != null, "弹出“旅途已经结束”窗口")
	print("[FLOW] fails=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  [PASS] ", msg)
	else:
		_fails += 1
		print("  [FAIL] ", msg)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _scene_is(scene_name: String) -> void:
	var guard := 0.0
	while guard < 12.0:
		var cur := get_tree().current_scene
		if cur != null and cur.name == scene_name:
			await _wait(0.4)
			return
		await _wait(0.1)
		guard += 0.1
	_check(false, "等待场景 %s 超时" % scene_name)


func _click_through_story() -> void:
	var guard := 0.0
	while guard < 20.0:
		var cur := get_tree().current_scene
		if cur == null or cur.name != "Story":
			await _wait(0.3)
			return
		cur.call("_on_click")
		await _wait(0.06)
		cur.call("_on_click")
		await _wait(0.06)
		guard += 0.12
