extends Node
## 尾声：stage 4 对话 -> 旅途结束窗口

var _fails := 0


func _ready() -> void:
	GameSettings.enable_qa_save()  # 隔离存档，不污染玩家进度
	await get_tree().process_frame
	GameSettings.story_stage = 4
	GameSettings.story_phase = "dialogue"
	GameSettings.tutorial_done = true
	var story := (load("res://scenes/story.tscn") as PackedScene).instantiate()
	add_child(story)
	await get_tree().create_timer(0.8).timeout
	var found_modal := false
	for i in 40:
		var modal := story.get_node_or_null("Modal")
		if modal != null:
			found_modal = true
			print("[END] modal at iteration ", i, " stage=", GameSettings.story_stage, " phase=", GameSettings.story_phase)
			break
		story.call("_on_click")
		await get_tree().create_timer(0.08).timeout
	await get_tree().create_timer(0.5).timeout
	var has_modal := story.get_node_or_null("Modal") != null
	print("[END] modal=", has_modal, " stage=", GameSettings.story_stage, " phase=", GameSettings.story_phase)
	if not (found_modal or has_modal):
		_fails += 1
		print("  [FAIL] 尾声没有弹出旅途结束窗口")
	if GameSettings.story_phase != "ending":
		_fails += 1
		print("  [FAIL] 尾声阶段未标记为 ending：", GameSettings.story_phase)
	print("[END] fails=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)
