extends Control
## 设置：音乐/音效音量、静音、震动、重置战绩。

var _bgm_value_label: Label
var _sfx_value_label: Label
var _stats_label: Label


func _ready() -> void:
	Audio.play_bgm("menu")
	_build()
	UIKit.fade_in(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		UIKit.goto_scene("res://scenes/menu.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		UIKit.goto_scene("res://scenes/menu.tscn")


func _build() -> void:
	UIKit.add_background(self, "res://assets/art/bg_menu.png", 0.48)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 44)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	margin.add_child(col)

	var header := HBoxContainer.new()
	header.custom_minimum_size = Vector2(0, 54)
	header.add_theme_constant_override("separation", 12)
	col.add_child(header)
	var back := UIKit.make_icon_button("icon_back", 52)
	back.pressed.connect(func() -> void: UIKit.goto_scene("res://scenes/menu.tscn"))
	header.add_child(back)
	var title := UIKit.make_label("设置", 32, UIKit.COL_TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	# 音频
	var audio_panel := _make_panel("音频")
	col.add_child(audio_panel)
	var audio_box: VBoxContainer = audio_panel.get_meta("box")

	var bgm_row := _make_slider_row("音乐音量", GameSettings.bgm_volume, func(v: float) -> void:
		GameSettings.bgm_volume = v
		GameSettings.save_settings()
		Audio.refresh_volumes()
	)
	_bgm_value_label = bgm_row["value"]
	audio_box.add_child(bgm_row["row"])

	var sfx_row := _make_slider_row("音效音量", GameSettings.sfx_volume, func(v: float) -> void:
		GameSettings.sfx_volume = v
		GameSettings.save_settings()
		Audio.play_sfx("click")
	)
	_sfx_value_label = sfx_row["value"]
	audio_box.add_child(sfx_row["row"])

	audio_box.add_child(_make_toggle_row("静音", "关闭全部声音", GameSettings.muted, func(on: bool) -> void:
		GameSettings.muted = on
		GameSettings.save_settings()
		Audio.refresh_volumes()
	))

	# 游戏
	var game_panel := _make_panel("游戏")
	col.add_child(game_panel)
	var game_box: VBoxContainer = game_panel.get_meta("box")
	game_box.add_child(_make_toggle_row("震动反馈", "落子与提示时轻微震动", GameSettings.vibration, func(on: bool) -> void:
		GameSettings.vibration = on
		GameSettings.save_settings()
		if on:
			GameSettings.vibrate(30)
	))

	var reset_row := HBoxContainer.new()
	reset_row.add_theme_constant_override("separation", 12)
	game_box.add_child(reset_row)
	_stats_label = UIKit.make_label("战绩：胜 %d · 负 %d" % [GameSettings.wins, GameSettings.losses],
		20, UIKit.COL_MUTED)
	_stats_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_row.add_child(_stats_label)
	var reset_btn := UIKit.make_button("重置战绩", false, 20)
	reset_btn.custom_minimum_size = Vector2(140, 54)
	reset_btn.pressed.connect(_confirm_reset)
	reset_row.add_child(reset_btn)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	var tip := UIKit.make_label("音乐与音效设置会立即生效，并自动保存。", 17, UIKit.COL_MUTED,
		HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(tip)

	var back_btn := UIKit.make_button("返回主菜单", true, 24)
	back_btn.custom_minimum_size = Vector2(0, 66)
	back_btn.pressed.connect(func() -> void: UIKit.goto_scene("res://scenes/menu.tscn"))
	col.add_child(back_btn)


func _make_panel(title: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(UIKit.COL_PANEL, 22, UIKit.COL_BORDER, 1, true))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	margin.add_child(box)
	var head := UIKit.make_label(title, 22, UIKit.COL_ACCENT, HORIZONTAL_ALIGNMENT_LEFT, true)
	box.add_child(head)
	var divider := ColorRect.new()
	divider.color = Color(UIKit.COL_BORDER, 0.8)
	divider.custom_minimum_size = Vector2(0, 1)
	box.add_child(divider)
	panel.set_meta("box", box)
	return panel


func _make_slider_row(title: String, value: float, on_change: Callable) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var label := UIKit.make_label(title, 20, UIKit.COL_TEXT)
	label.custom_minimum_size = Vector2(120, 0)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 1.0
	slider.value = clampf(value * 100.0, 0.0, 100.0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(0, 40)
	slider.focus_mode = Control.FOCUS_NONE
	row.add_child(slider)
	var value_label := UIKit.make_label("%d%%" % int(round(slider.value)), 18, UIKit.COL_MUTED,
		HORIZONTAL_ALIGNMENT_RIGHT)
	value_label.custom_minimum_size = Vector2(58, 0)
	row.add_child(value_label)
	slider.value_changed.connect(func(v: float) -> void:
		value_label.text = "%d%%" % int(round(v))
		on_change.call(v / 100.0)
	)
	return {"row": row, "value": value_label, "slider": slider}


func _make_toggle_row(title: String, subtitle: String, value: bool, on_toggle: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(box)
	box.add_child(UIKit.make_label(title, 20, UIKit.COL_TEXT))
	box.add_child(UIKit.make_label(subtitle, 15, UIKit.COL_MUTED))
	var cb := CheckButton.new()
	cb.button_pressed = value
	cb.focus_mode = Control.FOCUS_NONE
	cb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cb.toggled.connect(func(on: bool) -> void:
		if Audio != null:
			Audio.play_sfx("click")
		on_toggle.call(on)
	)
	row.add_child(cb)
	return row


func _confirm_reset() -> void:
	UIKit.show_modal(self, "重置战绩？", "胜场与负场记录将清零，此操作不可撤销。", [
		{"text": "重置", "primary": true, "callback": func() -> void: _do_reset_stats()},
		{"text": "取消", "callback": func() -> void: pass},
	])


func _do_reset_stats() -> void:
	GameSettings.reset_stats()
	if _stats_label != null:
		_stats_label.text = "战绩：胜 0 · 负 0"
	UIKit.show_toast(self, "战绩已重置", 1.2)
