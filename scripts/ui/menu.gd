extends Control
## 主菜单：开始新的旅程 / 继续 / 设置 / 关于。

func _ready() -> void:
	Audio.play_bgm("menu")
	_build()
	UIKit.fade_in(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if get_node_or_null("Modal") == null:
			_confirm_exit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		# 弹窗已经打开时，ESC 不再叠加新弹窗
		if get_node_or_null("Modal") == null:
			_confirm_exit()


func _confirm_exit() -> void:
	UIKit.show_modal(self, "退出游戏？", "确定要关闭《列棋》吗？", [
		{"text": "退出", "primary": true, "callback": func() -> void: get_tree().quit()},
		{"text": "继续游戏", "callback": func() -> void: pass},
	])


## 有存档时必须先确认，避免一键覆盖掉玩家进度
func _on_start_pressed() -> void:
	if not GameSettings.has_save():
		_start_new_journey()
		return
	var stage := clampi(GameSettings.story_stage, 1, 5)
	var where := "第 %d 幕" % clampi(stage, 1, 3)
	if stage == 4:
		where = "尾声"
	elif stage >= 5:
		where = "旅途的终点"
	UIKit.show_modal(self, "开始新的旅程？",
		"当前进度「%s」会被覆盖，无法恢复。\n想保留进度，点下面的「继续当前进度」。" % where,
		[{"text": "覆盖并重来", "primary": true, "callback": _start_new_journey},
		 {"text": "继续当前进度", "callback": _continue_journey}],
		"icon_play")


func _start_new_journey() -> void:
	GameSettings.start_new_run()
	UIKit.goto_scene("res://scenes/story.tscn")


## 填补按钮区与底部战绩之间的空白：一句话玩法 + 三幕结构
func _make_hint_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UIKit.panel_style(
		Color(0.05, 0.10, 0.13, 0.55), 16, Color(UIKit.COL_BORDER, 0.55), 1, false))
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 16)
	pad.add_theme_constant_override("margin_right", 16)
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_bottom", 10)
	card.add_child(pad)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	pad.add_child(box)
	box.add_child(UIKit.make_label("点金色光圈部署，用夹子净化侵蚀",
		16, UIKit.COL_ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(UIKit.make_label("第一幕 村子的求救 · 第二幕 村外遭遇 · 第三幕 蘑菇大王",
		14, UIKit.COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	return card


func _continue_journey() -> void:
	if GameSettings.story_phase == "battle":
		UIKit.goto_scene("res://scenes/game.tscn")
	else:
		UIKit.goto_scene("res://scenes/story.tscn")


func _build() -> void:
	UIKit.add_background(self, "res://assets/art/bg_menu.png", 0.10)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 44)
	margin.add_theme_constant_override("margin_right", 44)
	margin.add_theme_constant_override("margin_top", 124)
	margin.add_theme_constant_override("margin_bottom", 48)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 13)
	margin.add_child(col)

	var cover_row := CenterContainer.new()
	col.add_child(cover_row)
	var cover := TextureRect.new()
	cover.texture = UIKit.tex("res://assets/art/cover/cover_16.png")
	cover.custom_minimum_size = Vector2(144, 144)
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cover.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cover_row.add_child(cover)

	col.add_child(UIKit.vspace(8))
	col.add_child(UIKit.make_title("列 棋", 66))
	col.add_child(UIKit.make_label("L I E   Q I", 18, UIKit.COL_ACCENT,
		HORIZONTAL_ALIGNMENT_CENTER))
	col.add_child(UIKit.make_label("村子被侵蚀了，用村民与小动物净化它", 19, UIKit.COL_MUTED,
		HORIZONTAL_ALIGNMENT_CENTER))
	col.add_child(UIKit.vspace(4))

	var line := ColorRect.new()
	line.color = Color(UIKit.COL_ACCENT, 0.55)
	line.custom_minimum_size = Vector2(88, 3)
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(line)
	col.add_child(UIKit.vspace(34))

	var start_btn := UIKit.make_button("开始新的旅程", true, 28)
	start_btn.custom_minimum_size = Vector2(0, 76)
	start_btn.pressed.connect(_on_start_pressed)
	col.add_child(start_btn)

	if GameSettings.has_save():
		var stage := clampi(GameSettings.story_stage, 1, 5)
		var label := "继续 · 第 %d 幕" % clampi(stage, 1, 3)
		if stage == 4:
			label = "继续 · 尾声"
		elif stage >= 5:
			label = "继续 · 旅途的终点"
		var cont := UIKit.make_button(label, false, 24, "icon_play")
		cont.custom_minimum_size = Vector2(0, 62)
		cont.pressed.connect(_continue_journey)
		col.add_child(cont)

	var settings_btn := UIKit.make_button("设 置", false, 26, "icon_gear")
	settings_btn.custom_minimum_size = Vector2(0, 62)
	settings_btn.pressed.connect(func() -> void: UIKit.goto_scene("res://scenes/settings.tscn"))
	col.add_child(settings_btn)

	var about_btn := UIKit.make_button("关 于", false, 26, "icon_info")
	about_btn.custom_minimum_size = Vector2(0, 62)
	about_btn.pressed.connect(func() -> void: UIKit.goto_scene("res://scenes/about.tscn"))
	col.add_child(about_btn)

	# 首页「6 元礼包」：看着像充值入口，但点了永远没有反应
	var gift_btn := UIKit.make_button("6 元礼包", false, 19, "res://assets/art/coin_medal.png")
	gift_btn.custom_minimum_size = Vector2(240, 52)
	gift_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	gift_btn.pressed.connect(func() -> void: pass)
	col.add_child(gift_btn)

	col.add_child(UIKit.vspace(18))
	col.add_child(_make_hint_card())

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	if GameSettings.has_save():
		var stage := clampi(GameSettings.story_stage, 1, 5)
		var progress := "当前进度：第 %d 幕（共 3 幕）" % clampi(stage, 1, 3)
		if stage == 4:
			progress = "当前进度：尾声"
		elif stage >= 5:
			progress = "当前进度：旅途已经结束"
		col.add_child(UIKit.make_label(progress, 18, UIKit.COL_ACCENT, HORIZONTAL_ALIGNMENT_CENTER))
	col.add_child(UIKit.make_label("战绩　胜 %d　·　负 %d　·　净化 %d 个单位" % [
		GameSettings.wins, GameSettings.losses, GameSettings.total_cleansed],
		17, UIKit.COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	var version: String = str(ProjectSettings.get_setting("application/config/version", "4.3.0"))
	col.add_child(UIKit.make_label("v%s · Godot 4.6.3" % version, 15,
		Color(UIKit.COL_MUTED, 0.75), HORIZONTAL_ALIGNMENT_CENTER))
