extends Node
## 本轮修复专项回归：BGM 淡入淡出、AI 终局符号、狗转化单次判定、
## 悔棋快照跨局清空 / 广告恢复、充值页纯展示。
## 这些点原有 QA 全部没覆盖，单独留一份门禁避免以后改回去。

var _fails := 0
var _checks := 0
var _game: Node


func _ready() -> void:
	GameSettings.enable_qa_save()  # 隔离存档，不污染玩家进度
	process_mode = Node.PROCESS_MODE_ALWAYS
	if get_parent() != null and get_parent() != get_tree().root:
		reparent(get_tree().root)
	await get_tree().process_frame

	await _test_bgm()
	_test_ai_terminal()
	_test_dog_single_judgement()
	await _test_game_fixes()
	_test_coin_sfx()

	print("[FIXES] PASS 共 %d 项断言，fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _ok(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("  [PASS] ", msg)
	else:
		_fails += 1
		print("  [FAIL] ", msg)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


# ---------------------------------------------------------------- BGM 交叉淡入
func _test_bgm() -> void:
	GameSettings.muted = false
	GameSettings.bgm_volume = 0.55
	Audio.refresh_volumes()
	Audio.play_bgm("peace")
	await _wait(1.2)
	var active := _active_bgm()
	_ok(active != null and active.playing, "第一首 BGM 正在播放")
	_ok(active != null and active.volume_db > -30.0, "淡入完成后新曲音量非静音")

	Audio.play_bgm("battle")
	await _wait(1.2)
	var next := _active_bgm()
	_ok(next != null and next != active, "切换 BGM 后播放器已交替")
	_ok(next != null and next.playing and next.volume_db > -30.0, "切换后新曲音量非静音（旧 Bug：被两条 Tween 压到 -80dB）")
	var old := _idle_bgm()
	_ok(old == null or not old.playing, "旧曲淡出结束后已停止")


func _active_bgm() -> AudioStreamPlayer:
	return Audio.get("_bgm_a") if bool(Audio.get("_bgm_active_a")) else Audio.get("_bgm_b")


func _idle_bgm() -> AudioStreamPlayer:
	return Audio.get("_bgm_b") if bool(Audio.get("_bgm_active_a")) else Audio.get("_bgm_a")


# ---------------------------------------------------------------- AI 终局符号
func _test_ai_terminal() -> void:
	# 棋盘全满，没有合法步，直接进入终局评分。
	var e := ReversiEngine.new()
	e.setup(8)
	for i in e.get_cell_count():
		e.cells[i] = ReversiEngine.BLACK
	var ai := AIPlayer.new()
	ai.setup(AIPlayer.DIFF_EASY, 1)
	ai.set("_deadline", Time.get_ticks_msec() + 10000)
	ai.set("_aborted", false)
	ai.set("_nodes", 0)
	var win := float(ai.call("_negamax", e, 1, ReversiEngine.BLACK, -1.0e9, 1.0e9))
	_ok(win > 0.0, "终局从当前行动方视角计价：黑方大优为正")
	var lose := float(ai.call("_negamax", e, 1, ReversiEngine.WHITE, -1.0e9, 1.0e9))
	_ok(lose < 0.0, "同一终局换视角后符号反转（旧 Bug：固定用 _me，AI 会躲开胜利）")

	# pass 分支递归要消耗深度，否则会无限递归；这里至少证明它能正常返回。
	var pass_e := ReversiEngine.new()
	pass_e.setup(8)
	for i in pass_e.get_cell_count():
		pass_e.cells[i] = ReversiEngine.EMPTY
	pass_e.cells[27] = ReversiEngine.BLACK
	pass_e.cells[28] = ReversiEngine.WHITE
	ai.set("_nodes", 0)
	var passed := float(ai.call("_negamax", pass_e, 2, ReversiEngine.BLACK, -1.0e9, 1.0e9))
	_ok(is_finite(passed), "无子可下时的 pass 递归能正常返回")


# ---------------------------------------------------------------- 狗单次判定
func _test_dog_single_judgement() -> void:
	var e := ReversiEngine.new()
	e.setup(8)
	# setup() 自带标准开局，必须清空，否则 36 号格的无盾敌子会干扰判定。
	for i in e.get_cell_count():
		e.cells[i] = ReversiEngine.EMPTY
		e.units[i] = ReversiEngine.UNIT_VILLAGER
		e.flags[i] = 0
	# 27 号放狗，左右两个邻居都是带盾的敌方单位。
	e.cells[27] = ReversiEngine.BLACK
	e.units[27] = ReversiEngine.UNIT_DOG
	for idx in [26, 28]:
		e.cells[idx] = ReversiEngine.WHITE
		e.flags[idx] = ReversiEngine.FLAG_SHIELD
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261207
	var picked := int(e.dog_convert(27, rng))
	_ok(picked == -1, "狗撞盾时本次转化落空")
	var consumed := 0
	if e.flags[26] == 0:
		consumed += 1
	if e.flags[28] == 0:
		consumed += 1
	_ok(consumed == 1, "每次只消耗一个圣盾，不重试其余目标（旧 Bug：破盾+转化双重结算）")


# ---------------------------------------------------------------- 悔棋 / 充值
func _test_game_fixes() -> void:
	GameSettings.tutorial_done = true
	GameSettings.story_phase = "battle"
	GameSettings.battle_act = 1
	GameSettings.last_difficulty = 0
	var scene := load("res://scenes/game.tscn") as PackedScene
	_game = scene.instantiate()
	add_child(_game)
	await _wait(1.2)
	var pc := int(_game.get("player_color"))

	_game.call("_capture_snapshot", pc)
	_ok(not (_game.get("_undo_snapshot") as Dictionary).is_empty(), "玩家回合可建立悔棋快照")
	var before_coins := int(_game.get("coins"))
	_game.set("coins", before_coins + 777)
	_game.call("_ad_undo")
	_ok(int(_game.get("coins")) == before_coins, "看广告悔棋恢复金币")
	_ok((_game.get("_undo_snapshot") as Dictionary).is_empty(), "悔棋后快照清空，不能重复悔同一手")

	_game.call("_capture_snapshot", pc)
	_ok(not (_game.get("_undo_snapshot") as Dictionary).is_empty(), "重开前重新建立快照")
	_game.call("_start_match")
	_ok((_game.get("_undo_snapshot") as Dictionary).is_empty(), "新对局作废旧快照（旧 Bug：跨局恢复棋盘污染统计）")

	# 充值页：四个金额按钮故意不接信号，点了不应有任何反应。
	_game.set("current_color", pc)
	_game.set("anim_busy", false)
	_game.set("match_over", false)
	_game.call("_open_recharge")
	var panel := _game.get_node_or_null("RechargePanel")
	_ok(panel != null, "金币「+」可打开充值页")
	var coins0 := int(_game.get("coins"))
	if panel != null:
		var amount_buttons := 0
		for b in _all_buttons(panel):
			if String(b.text).contains("元"):
				amount_buttons += 1
				b.emit_signal("pressed")
		_ok(amount_buttons == 4, "充值页有 4 档金额可选")
	await _wait(0.2)
	_ok(int(_game.get("coins")) == coins0, "选择任意金额都没有实际效果")
	_ok(_game.get_node_or_null("RechargePanel") != null, "点了金额后仍停留在充值页")

	_game.call("_close_recharge")
	await _wait(0.2)
	_ok(not bool(_game.get("ui_blocked")), "返回后解除 UI 封锁")
	_ok(_game.get_node_or_null("RechargePanel") == null, "充值页可正常返回")

	# 金币飞行动画必须播放新的真实金币音效，而不是旧的合成 coin
	for p in (Audio.get("_sfx_pool") as Array):
		if p is AudioStreamPlayer:
			p.stop()
	_game.call("_fly_coins", [0], 1, 0)
	await _wait(0.1)
	var coin_playing := false
	for p in (Audio.get("_sfx_pool") as Array):
		if p is AudioStreamPlayer and p.playing and p.stream != null:
			if String(p.stream.resource_path).contains("coin_clink"):
				coin_playing = true
	_ok(coin_playing, "金币飞行动画播放 coin_clink 真实金币入袋音效")

	_game.set("match_over", true)
	_game.free()


# ---------------------------------------------------------------- 金币原样音效
func _test_coin_sfx() -> void:
	for key in ["coin_clink", "coin_game_touch"]:
		var path := String(Audio.SFX_FILES.get(key, ""))
		var stream: AudioStream = null
		if ResourceLoader.exists(path):
			stream = load(path) as AudioStream
		_ok(stream is AudioStreamMP3, "%s 原样 MP3 可加载为 AudioStream" % key)
		if stream is AudioStreamMP3:
			print("[COIN] %s length=%.2fs" % [key, (stream as AudioStreamMP3).get_length()])


func _all_buttons(root: Node) -> Array[Button]:
	var out: Array[Button] = []
	if root == null:
		return out
	for ch in root.get_children():
		if ch is Button:
			out.append(ch)
		out.append_array(_all_buttons(ch))
	return out
