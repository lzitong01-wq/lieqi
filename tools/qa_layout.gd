extends Node
## 多分辨率布局检查：用当前窗口尺寸截图，验证长屏/宽屏下不溢出。

## 输出目录使用工程相对路径，换机器也能跑。
const OUT := "res://docs/screenshots"

var _fails := 0


func _ready() -> void:
	GameSettings.enable_qa_save()  # 隔离存档，不污染玩家进度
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
		var err := img.save_png(path)
		if err != OK:
			_fails += 1
			print("  [FAIL] 截图写入失败：", path, " err=", err)
		print("[LAYOUT] ", path)
		# 根节点不得超出可视区域（1px 容差，避免浮点误差误报）
		if node is Control:
			var root := node as Control
			if root.size.x > vp.x + 1.0 or root.size.y > vp.y + 1.0:
				_fails += 1
				print("  [FAIL] %s 根节点超出视口：%s" % [scene_name, root.size])
		if node.has_method("_start_match"):
			var board = node.get("_board")
			print("[LAYOUT]   board=", board.size, " holder=", node.get("_board_holder").size)
		node.free()
		await _wait(0.2)
	print("[LAYOUT] fails=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
