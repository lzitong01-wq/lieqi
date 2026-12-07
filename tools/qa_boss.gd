extends Node

var _fails := 0


func _ready() -> void:
	GameSettings.enable_qa_save()  # 隔离存档，不污染玩家进度
	await get_tree().process_frame
	GameSettings.story_stage = 3
	GameSettings.story_phase = "dialogue"
	GameSettings.tutorial_done = true
	var story := (load("res://scenes/story.tscn") as PackedScene).instantiate()
	add_child(story)
	await get_tree().create_timer(0.8).timeout
	var found_boss := false
	for i in 30:
		if not is_instance_valid(story):
			print("[BOSS] story freed at ", i); break
		var name := String(story.get("_name_label").text)
		print("[BOSS] ", i, " name=", name, " id=", story.get("_current_id"), " busy=", story.get("_busy"))
		if name == "蘑菇大王":
			found_boss = true
			await RenderingServer.frame_post_draw
			var err := get_viewport().get_texture().get_image().save_png("res://docs/screenshots/04_story_act3.png")
			if err != OK:
				_fails += 1
				print("  [FAIL] Boss 截图写入失败：", err)
			else:
				print("[BOSS] saved")
			break
		story.call("_on_click")
		await get_tree().create_timer(0.12).timeout
	if not found_boss:
		_fails += 1
		print("  [FAIL] 第三幕没有出现蘑菇大王")
	print("[BOSS] fails=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)
