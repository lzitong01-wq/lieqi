extends Node
## 尾声：stage 4 对话 -> 旅途结束窗口

func _ready() -> void:
	await get_tree().process_frame
	GameSettings.story_stage = 4
	GameSettings.story_phase = "dialogue"
	GameSettings.tutorial_done = true
	var story := (load("res://scenes/story.tscn") as PackedScene).instantiate()
	add_child(story)
	await get_tree().create_timer(0.8).timeout
	for i in 40:
		var modal := story.get_node_or_null("Modal")
		if modal != null:
			print("[END] modal at iteration ", i, " stage=", GameSettings.story_stage, " phase=", GameSettings.story_phase)
			break
		story.call("_on_click")
		await get_tree().create_timer(0.08).timeout
	await get_tree().create_timer(0.5).timeout
	print("[END] modal=", story.get_node_or_null("Modal") != null, " stage=", GameSettings.story_stage, " phase=", GameSettings.story_phase)
	get_tree().quit(0)
