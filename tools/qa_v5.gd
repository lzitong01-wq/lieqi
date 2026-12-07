extends Node
## v5 验收：四首 BGM 切换、提示同轮只生效一次、关卡后→关卡前黑屏 1 秒。

var _fails := 0


func _ready() -> void:
	GameSettings.enable_qa_save()  # 隔离存档，不污染玩家进度
	await get_tree().process_frame

	# 音效文件齐全/加载
	var missing: Array[String] = []
	for k in Audio.SFX_FILES.keys():
		if not ResourceLoader.exists(String(Audio.SFX_FILES[k])):
			missing.append(String(k))
	_check(missing.is_empty(), "全部音效文件存在（缺 %s）" % str(missing))
	_check((Audio.get("_sfx_cache") as Dictionary).size() >= 18, "音效缓存已加载 18 个（含两个金币原样 MP3）")

	# BGM 四轨加载/切换
	for t in ["peace", "depart", "battle", "truth"]:
		Audio.play_bgm(t)
		await _wait(0.15)
		_check(String(Audio.get("_current_track")) == t, "BGM 切换到 %s" % t)
	Audio.play_bgm("game")
	await _wait(0.15)
	_check(String(Audio.get("_current_track")) == "battle", "对局 BGM 使用 battle 轨")

	# 提示同轮只生效一次
	GameSettings.tutorial_done = true
	GameSettings.story_phase = "battle"
	GameSettings.battle_act = 1
	GameSettings.last_difficulty = 0
	var game := (load("res://scenes/game.tscn") as PackedScene).instantiate()
	add_child(game)
	await _wait(2.0)
	await _wait_player(game, 10.0)
	game.set("hints_left", 3)
	game.call("_on_hint_pressed")
	await _wait(0.15)
	var h1: int = int(game.get("hints_left"))
	var c1: int = int(game.get("_board").get("hint_cell"))
	game.call("_on_hint_pressed")
	await _wait(0.15)
	var h2: int = int(game.get("hints_left"))
	var c2: int = int(game.get("_board").get("hint_cell"))
	_check(h1 == 2, "第一次提示消耗 1 次")
	_check(h2 == h1, "同轮重复点击不消耗提示次数")
	_check(c1 == c2 and c1 >= 0, "同轮重复点击不改变提示结果")
	# 进入下一轮：重置后可以再次提示
	game.set("current_color", ReversiEngine.WHITE)
	game.call("_begin_turn")
	await _wait(0.2)
	game.call("_on_hint_pressed")
	await _wait(0.15)
	_check(int(game.get("hints_left")) == h1 - 1, "下一轮可以再次使用提示")
	# 金币飞行动画 / 状态卡
	_check(String(game.get("_objective_label").text).contains("目标"), "状态卡显示本关目标")
	game.call("_fly_coins", [0], 3, 0)
	await _wait(0.18)
	_check((game.get("_fx_layer") as Control).get_child_count() >= 1, "金币飞行动画生成")
	await _wait(1.15)
	_check((game.get("_fx_layer") as Control).get_child_count() == 0, "金币到达后回收")
	game.set("match_over", true)
	game.queue_free()
	await _wait(0.3)

	# 黑屏：stage 2 = 0001（后）→ 黑屏 → 0002（前）
	GameSettings.story_stage = 2
	GameSettings.story_phase = "dialogue"
	var story := (load("res://scenes/story.tscn") as PackedScene).instantiate()
	add_child(story)
	await _wait(0.8)
	_check(String(Audio.get("_current_track")) == "depart", "第二幕剧情使用启程 BGM")
	var black_seen := false
	for i in 40:
		if story.get_node_or_null("Blackout") != null:
			black_seen = true
			break
		story.call("_on_click")
		await _wait(0.1)
	_check(black_seen, "关卡后对话结束出现黑屏")
	if black_seen:
		_check(bool(story.get("_busy")), "黑屏期间阻止点击")
		await _wait(1.3)
		_check(story.get_node_or_null("Blackout") == null, "黑屏 1 秒后消失")
		_check(int(story.get("_current_id")) == 2001001, "黑屏后进入下一关的关卡前对话")
		_check(String(story.get("_name_label").text) == "玩家", "下一段第一句是玩家")
	story.queue_free()
	await _wait(0.2)

	print("[V5] fails=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _wait_player(game: Node, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if not game.get("match_over") and int(game.get("current_color")) == ReversiEngine.WHITE \
				and not game.get("anim_busy") and game.get("shop_panel") == null:
			return true
		await _wait(0.2)
		t += 0.2
	return false


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  [PASS] ", msg)
	else:
		_fails += 1
		print("  [FAIL] ", msg)
