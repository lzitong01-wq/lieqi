extends Node
## 全局设置与剧情进度持久化。

## 存档路径。QA 脚本会切到独立文件，避免污染玩家真实进度。
var save_path := "user://settings.cfg"


## QA 专用：切换到隔离存档。只影响当前进程，不写回玩家存档。
## autoload 的 _ready() 已经读过玩家存档，切换后必须重置内存并重新加载，
## 否则 QA 会继承玩家的音量/进度，甚至把玩家数据写进隔离档导致假绿。
func enable_qa_save() -> void:
	if save_path == "user://settings_qa.cfg":
		return
	save_path = "user://settings_qa.cfg"
	_apply_defaults()
	_config = ConfigFile.new()
	load_settings()

## 所有持久化字段恢复到代码默认值。只供 QA 隔离与首次运行使用。
func _apply_defaults() -> void:
	bgm_volume = 0.55
	sfx_volume = 0.80
	muted = false
	vibration = true
	last_difficulty = 1
	wins = 0
	losses = 0
	battle_act = 1
	story_stage = 1
	story_phase = "dialogue"
	story_bg = "res://assets/art/bg_story.png"
	tutorial_done = false
	total_cleansed = 0
	rules_back_scene = "res://scenes/difficulty.tscn"

var bgm_volume: float = 0.55
var sfx_volume: float = 0.80
var muted: bool = false
var vibration: bool = true
var last_difficulty: int = 1
var wins: int = 0
var losses: int = 0
## 剧情进度：1~3 = 当前要打的幕，4 = 已通关（尾声）
var battle_act: int = 1
## 对话/关卡流程：1=第一幕对话(0000)，2=第二幕对话(0001)，
## 3=第三幕对话(0002+0003)，4=尾声对话(0005)，5=结局窗口
## （与 story.gd::_segments_for 一致：stage 4 播 0005）
var story_stage: int = 1
## dialogue = 播对话；battle = 已存档、进入战斗；ending = 结局
var story_phase: String = "dialogue"
## 当前幕使用的剧情背景（难度选择页沿用）
var story_bg: String = "res://assets/art/bg_story.png"
var tutorial_done: bool = false
var total_cleansed: int = 0
## 规则页的返回目标：从「关于」进就是关于，从「难度」进就是难度。
## 只存在内存里，不写存档。
var rules_back_scene: String = "res://scenes/difficulty.tscn"

var _config := ConfigFile.new()


func _ready() -> void:
	load_settings()


func load_settings() -> void:
	var err := _config.load(save_path)
	if err != OK:
		# 区分「首次运行没有存档」与「存档损坏」：
		# 后者直接写默认值会把玩家进度永久抹掉，先把损坏文件留一份备份。
		if FileAccess.file_exists(save_path):
			var dir := DirAccess.open("user://")
			var fname := save_path.get_file()
			if dir != null and dir.file_exists(fname):
				dir.rename(fname, fname + ".corrupt")
			push_warning("存档解析失败，已备份为 %s.corrupt，游戏使用默认设置继续。" % fname)
		_apply_defaults()
		save_settings()
		return
	bgm_volume = clampf(float(_config.get_value("audio", "bgm", 0.55)), 0.0, 1.0)
	sfx_volume = clampf(float(_config.get_value("audio", "sfx", 0.80)), 0.0, 1.0)
	muted = bool(_config.get_value("audio", "muted", false))
	vibration = bool(_config.get_value("game", "vibration", true))
	last_difficulty = clampi(int(_config.get_value("game", "last_difficulty", 1)), 0, 2)
	wins = maxi(0, int(_config.get_value("stats", "wins", 0)))
	losses = maxi(0, int(_config.get_value("stats", "losses", 0)))
	battle_act = clampi(int(_config.get_value("story", "battle_act", 1)), 1, 4)
	story_stage = clampi(int(_config.get_value("story", "story_stage", battle_act)), 1, 5)
	story_phase = str(_config.get_value("story", "story_phase", "dialogue"))
	if story_phase not in ["dialogue", "battle", "ending"]:
		story_phase = "dialogue"
	story_bg = str(_config.get_value("story", "story_bg", "res://assets/art/bg_story.png"))
	# 老档可能缺 story_bg 或指向已不存在的资源；stage>=5 是结局窗口，背景要与之一致
	if story_bg.is_empty() or not ResourceLoader.exists(story_bg):
		story_bg = "res://assets/art/bg_story_corrupt.png" if story_stage >= 5 else "res://assets/art/bg_story.png"
	tutorial_done = bool(_config.get_value("story", "tutorial_done", false))
	total_cleansed = maxi(0, int(_config.get_value("stats", "total_cleansed", 0)))


func save_settings() -> void:
	_config.set_value("audio", "bgm", bgm_volume)
	_config.set_value("audio", "sfx", sfx_volume)
	_config.set_value("audio", "muted", muted)
	_config.set_value("game", "vibration", vibration)
	_config.set_value("game", "last_difficulty", last_difficulty)
	_config.set_value("stats", "wins", wins)
	_config.set_value("stats", "losses", losses)
	_config.set_value("stats", "total_cleansed", total_cleansed)
	_config.set_value("story", "battle_act", battle_act)
	_config.set_value("story", "story_stage", story_stage)
	_config.set_value("story", "story_phase", story_phase)
	_config.set_value("story", "story_bg", story_bg)
	_config.set_value("story", "tutorial_done", tutorial_done)
	var err := _config.save(save_path)
	if err != OK:
		push_warning("存档写入失败：%s" % err)


## 存档点：对话结束进入战斗前 / 关卡通关后。
func save_checkpoint(stage: int, phase: String) -> void:
	story_stage = clampi(stage, 1, 5)
	story_phase = phase if phase in ["dialogue", "battle", "ending"] else "dialogue"
	if phase == "battle":
		battle_act = clampi(stage, 1, 3)
	save_settings()


func has_save() -> bool:
	return story_stage > 1 or story_phase == "battle" or story_phase == "ending"


func record_result(player_won: bool) -> void:
	if player_won:
		wins += 1
	else:
		losses += 1
	save_settings()


func start_new_run() -> void:
	# 新手教程只走一次：重开新旅程不重置 tutorial_done
	battle_act = 1
	story_stage = 1
	story_phase = "dialogue"
	story_bg = "res://assets/art/bg_story.png"
	save_settings()


func reset_stats() -> void:
	wins = 0
	losses = 0
	total_cleansed = 0
	save_settings()


func vibrate(ms: int = 18) -> void:
	if not vibration:
		return
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)
