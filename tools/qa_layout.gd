extends Node
## 多分辨率布局检查：用当前窗口尺寸截图，验证长屏/宽屏下不溢出。

const OUT := "G:/GoDot/黑白棋/docs/screenshots"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	await get_tree().process_frame
	var vp := get_viewport().get_visible_rect().size
	var tag := "%dx%d" % [int(vp.x), int(vp.y)]
	print("[LAYOUT] viewport=", tag)

	GameSettings.last_difficulty = 0
	for scene_path in ["res://scenes/menu.tscn", "res://scenes/difficulty.tscn", "res://scenes/game.tscn"]:
		var node := (load(scene_path) as PackedScene).instantiate()
		add_child(node)
		await _wait(1.0)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var scene_name: String = String(scene_path).get_file().get_basename()
		var path := "%s/layout_%s_%s.png" % [OUT, tag, scene_name]
		img.save_png(path)
		print("[LAYOUT] ", path)
		if node.has_method("_start_match"):
			var board = node.get("_board")
			print("[LAYOUT]   board=", board.size, " holder=", node.get("_board_holder").size)
		node.queue_free()
		await _wait(0.2)
	get_tree().quit(0)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
