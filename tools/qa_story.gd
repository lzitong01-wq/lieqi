extends Node
## 剧情/对话框验收：逐字播放、点击补全、再点下一句、立绘高亮与变暗。

var _fails := 0


func _ready() -> void:
	GameSettings.enable_qa_save()  # 隔离存档，不污染玩家进度
	# 快速点击会触发剧情转场并换掉主场景；QA 必须脱离主场景、挂到 root 存活。
	process_mode = Node.PROCESS_MODE_ALWAYS
	if get_parent() != null and get_parent() != get_tree().root:
		reparent(get_tree().root)
	await get_tree().process_frame
	GameSettings.story_stage = 1
	GameSettings.story_phase = "dialogue"
	GameSettings.tutorial_done = true
	GameSettings.save_settings()
	var story := (load("res://scenes/story.tscn") as PackedScene).instantiate()
	add_child(story)
	await _wait(1.2)
	var label: Label = story.get("_text_label")
	var name_label: Label = story.get("_name_label")
	print("[STORY] speaker=", name_label.text, " text=", label.text, " visible=", label.visible_characters)
	_ok(name_label.text == "村民", "第一句说话人是村民")
	_ok(label.text.length() > 0, "第一句有文本")
	_ok(int(label.visible_characters) > 0, "逐字播放已经开始")

	# 点击一次：补全当前文本
	story.call("_on_click")
	await _wait(0.15)
	_ok(int(label.visible_characters) == -1, "第一次点击立即显示全文")
	# 再点：下一句
	var before := String(label.text)
	story.call("_on_click")
	await _wait(0.35)
	_ok(String(label.text) != before, "第二次点击进入下一句")
	_ok(str(story.get("_name_label").text) == "玩家", "第二句切换为玩家")
	var player_portrait: TextureRect = story.get("_player")
	var npc_portrait: TextureRect = story.get("_npc")
	_ok(is_equal_approx(player_portrait.scale.x, 1.1), "玩家说话时玩家立绘放大 1.1 倍")
	_ok(npc_portrait.modulate.r < 0.6, "NPC 立绘变暗")

	await _save("story_dialogue")
	# 快速点几轮，确认逐字/补全状态机不会卡住；不点到最后一句，避免触发转场。
	for i in 3:
		story.call("_on_click")
		await _wait(0.12)
		story.call("_on_click")
		await _wait(0.12)
		if not is_instance_valid(story):
			break
	if is_instance_valid(story):
		print("[STORY] after clicks stage=", story.get("_stage"), " id=", story.get("_current_id"))
	await _save("story_later")
	print("[STORY] fails=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _ok(cond: bool, msg: String) -> void:
	if cond:
		print("  [PASS] ", msg)
	else:
		_fails += 1
		print("  [FAIL] ", msg)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _save(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := "res://docs/screenshots/%s.png" % tag
	img.save_png(path)
	print("[STORY] shot ", path)
