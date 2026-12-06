extends Node
## 对话自动跳转：文本播完 5 秒未点击 → 自动下一句。

func _ready() -> void:
	await get_tree().process_frame
	GameSettings.story_stage = 1
	GameSettings.story_phase = "dialogue"
	GameSettings.tutorial_done = true
	var story := (load("res://scenes/story.tscn") as PackedScene).instantiate()
	add_child(story)
	await _wait(0.8)
	var label: Label = story.get("_text_label")
	var first := String(label.text)
	story.call("_on_click")   # 补全
	await _wait(5.4)
	var second := String(label.text)
	print("[AUTO] first=", first, " second=", second)
	if first != second and second != "":
		print("  [PASS] 5 秒后自动进入下一句")
	else:
		print("  [FAIL] 自动跳转失败")
	get_tree().quit(0)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
