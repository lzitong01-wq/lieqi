extends Control
## 选择本幕难度（第一幕固定简单）。

const DIFFS := [
	{
		"name": "简单", "tag": "熟悉规则", "size": "8 × 8",
		"cells": "1 固定格 · 1 乱流格", "hints": 5,
		"ai": "低级 AI：不会使用商店",
		"desc": "第一次进入侵蚀区。AI 只顾抢子，了解规则后就能通过。",
	},
	{
		"name": "普通", "tag": "势均力敌", "size": "10 × 10",
		"cells": "2 固定格 · 1 乱流格", "hints": 3,
		"ai": "中级 AI：会使用商店补强",
		"desc": "AI 会换道具、换小动物，按正常玩家的思路经营局面。",
	},
	{
		"name": "困难", "tag": "极限挑战", "size": "10 × 10",
		"cells": "2 固定格 · 2 乱流格", "hints": 1,
		"ai": "高级 AI：商店 + 长考",
		"desc": "AI 会算稳定子、利用乱流与商店，高玩也要打起精神。",
	},
]

var _act := 1
var _cards: Array[PanelContainer] = []
var _last_card_click_msec := 0


func _ready() -> void:
	_act = clampi(GameSettings.battle_act, 1, 3)
	var bgm := "peace"
	if _act == 2:
		bgm = "depart"
	elif _act >= 3:
		bgm = "truth"
	Audio.play_bgm(bgm)
	_build()
	UIKit.fade_in(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_go_back()


func _go_back() -> void:
	# 回到这一幕的剧情开头，避免跳过对话
	UIKit.goto_scene("res://scenes/story.tscn")


func _build() -> void:
	# 与对话使用同一张背景图：进入难度选择时只换掉立绘和对话框
	var bg := GameSettings.story_bg
	if bg == "":
		bg = "res://assets/art/bg_story.png"
	UIKit.add_background(self, bg, 0.34)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 44)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	var header := HBoxContainer.new()
	header.custom_minimum_size = Vector2(0, 54)
	header.add_theme_constant_override("separation", 12)
	col.add_child(header)
	var back := UIKit.make_icon_button("icon_back", 52)
	back.pressed.connect(_go_back)
	header.add_child(back)
	var title := UIKit.make_label("第 %d 幕 · 选择难度" % _act, 30, UIKit.COL_TEXT,
		HORIZONTAL_ALIGNMENT_LEFT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	col.add_child(UIKit.make_label("棋盘越大、AI 越强，提示与小动物次数也越多", 17, UIKit.COL_MUTED))
	if _act == 1:
		var note := UIKit.make_label("第一幕固定为简单难度（新手教程）", 17, UIKit.COL_ACCENT,
			HORIZONTAL_ALIGNMENT_CENTER)
		col.add_child(note)
	col.add_child(UIKit.vspace(2))

	for i in DIFFS.size():
		var card := _make_card(i)
		_cards.append(card)
		col.add_child(card)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	var rules_btn := UIKit.make_button("游戏规则", false, 22, "icon_info")
	rules_btn.custom_minimum_size = Vector2(0, 56)
	rules_btn.pressed.connect(func() -> void:
		GameSettings.rules_back_scene = "res://scenes/difficulty.tscn"
		UIKit.goto_scene("res://scenes/rules.tscn"))
	col.add_child(rules_btn)


func _make_card(index: int) -> PanelContainer:
	var data: Dictionary = DIFFS[index]
	var forced := _act == 1 and index != 0
	var selected := (GameSettings.last_difficulty == index or (_act == 1 and index == 0)) and not forced

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(
		Color("#15333E") if not selected else Color("#1B3E49"), 22,
		UIKit.COL_ACCENT if selected else UIKit.COL_BORDER, 2 if selected else 1, true))
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	panel.modulate = Color(1, 1, 1, 0.55) if forced else Color.WHITE

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)

	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(88, 88)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override("panel", UIKit.panel_style(
		Color("#0E232B"), 18, Color(UIKit.COL_TEAL, 0.35), 1, false))
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(badge)
	var badge_box := VBoxContainer.new()
	badge_box.alignment = BoxContainer.ALIGNMENT_CENTER
	badge_box.add_theme_constant_override("separation", -4)
	badge_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(badge_box)
	var num := UIKit.make_label(str(index + 1), 36, UIKit.COL_ACCENT if selected else UIKit.COL_TEXT,
		HORIZONTAL_ALIGNMENT_CENTER, true)
	num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_box.add_child(num)
	var tag := UIKit.make_label(data["tag"], 13, UIKit.COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_box.add_child(tag)

	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 3)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(name_row)
	var name_label := UIKit.make_label(data["name"], 28, UIKit.COL_TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_child(name_label)
	var meta := UIKit.make_label("%s · 提示 %d" % [data["size"], data["hints"]],
		15, UIKit.COL_ACCENT, HORIZONTAL_ALIGNMENT_LEFT)
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_child(meta)
	var desc := UIKit.make_label(data["desc"], 17, UIKit.COL_TEXT)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(desc)
	var detail := UIKit.make_label("%s　|　%s" % [data["cells"], data["ai"]], 14, UIKit.COL_MUTED)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(detail)

	panel.gui_input.connect(func(event: InputEvent) -> void:
		var pressed := false
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			pressed = true
		elif event is InputEventScreenTouch and event.pressed:
			pressed = true
		if not pressed:
			return
		# 触摸会同时产生 ScreenTouch 与模拟 MouseButton，去抖避免进入对局两次
		var now := Time.get_ticks_msec()
		if now - _last_card_click_msec < 80:
			return
		_last_card_click_msec = now
		if forced:
			UIKit.show_toast(self, "第一幕固定为简单难度", 1.5)
		else:
			_start(index)
	)
	return panel


func _start(index: int) -> void:
	if Audio != null:
		Audio.play_sfx("click")
	var chosen := 0 if _act == 1 else index
	GameSettings.last_difficulty = chosen
	GameSettings.story_phase = "battle"
	GameSettings.save_settings()
	UIKit.goto_scene("res://scenes/game.tscn")
