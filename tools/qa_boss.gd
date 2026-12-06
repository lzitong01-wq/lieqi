extends Node

func _ready() -> void:
	await get_tree().process_frame
	GameSettings.story_stage = 3
	GameSettings.story_phase = "dialogue"
	GameSettings.tutorial_done = true
	var story := (load("res://scenes/story.tscn") as PackedScene).instantiate()
	add_child(story)
	await get_tree().create_timer(0.8).timeout
	for i in 30:
		if not is_instance_valid(story):
			print("[BOSS] story freed at ", i); break
		var name := String(story.get("_name_label").text)
		print("[BOSS] ", i, " name=", name, " id=", story.get("_current_id"), " busy=", story.get("_busy"))
		if name == "蘑菇大王":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://docs/screenshots/04_story_act3.png")
			print("[BOSS] saved")
			break
		story.call("_on_click")
		await get_tree().create_timer(0.12).timeout
	get_tree().quit(0)
