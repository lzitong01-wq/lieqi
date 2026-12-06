extends Control
## 关于：版本、玩法特色与制作信息。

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
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	margin.add_child(col)

	var header := HBoxContainer.new()
	header.custom_minimum_size = Vector2(0, 54)
	header.add_theme_constant_override("separation", 12)
	col.add_child(header)
	var back := UIKit.make_icon_button("icon_back", 52)
	back.pressed.connect(func() -> void: UIKit.goto_scene("res://scenes/menu.tscn"))
	header.add_child(back)
	var title := UIKit.make_label("关于", 32, UIKit.COL_TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var cover_row := CenterContainer.new()
	col.add_child(cover_row)
	var cover := TextureRect.new()
	cover.texture = UIKit.tex("res://assets/art/cover/cover_16.png")
	cover.custom_minimum_size = Vector2(128, 128)
	cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cover.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cover_row.add_child(cover)

	col.add_child(UIKit.make_title("列 棋", 44))
	col.add_child(UIKit.make_label("像素黑白棋 · 竖屏版", 20, UIKit.COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER))

	var version: String = str(ProjectSettings.get_setting("application/config/version", "4.3.0"))
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(UIKit.COL_PANEL, 22, UIKit.COL_BORDER, 1, true))
	col.add_child(panel)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 18)
	pad.add_theme_constant_override("margin_right", 18)
	pad.add_theme_constant_override("margin_top", 14)
	pad.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(pad)

	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 10)
	pad.add_child(info)
	info.add_child(_kv("版本", "v%s（Godot 4.6.3）" % version))
	info.add_child(_kv("包名", "com.dsh.reversi"))
	info.add_child(_kv("玩法", "三幕剧情对话 + 列棋 + 村民/小动物 + 净化之气商店"))
	info.add_child(_kv("流程", "村口求救 → 村外遭遇 → 蘑菇大王"))
	info.add_child(_kv("棋盘", "简单 8×8 · 普通 10×10 · 困难 10×10"))
	info.add_child(_kv("操作", "纯触屏：点光圈部署，点道具/小动物再选目标；长按图标查看效果"))
	info.add_child(_kv("美术", "像素棋子/棋盘 + Boss 立绘 + 程序化背景/图标"))
	info.add_child(_kv("音乐", "四首剧情 / 对局 BGM + 真实录音音效"))
	info.add_child(_kv("音效", "Mixkit（免费）· SoundBible（CC BY 3.0：Crumbling by Mike Koenig、Blast by SoundBible.com）"))
	info.add_child(_kv("字体", "Noto Sans SC（SIL Open Font License）"))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	var thanks := UIKit.make_label(
		"谢谢你玩这款小品。愿每一手都算得清楚，也赢得漂亮。",
		18, UIKit.COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	thanks.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(thanks)

	var rules_btn := UIKit.make_button("游戏规则", false, 24, "icon_info")
	rules_btn.custom_minimum_size = Vector2(0, 62)
	rules_btn.pressed.connect(func() -> void:
		GameSettings.rules_back_scene = "res://scenes/about.tscn"
		UIKit.goto_scene("res://scenes/rules.tscn"))
	col.add_child(rules_btn)

	var back_btn := UIKit.make_button("返回主菜单", true, 24)
	back_btn.custom_minimum_size = Vector2(0, 62)
	back_btn.pressed.connect(func() -> void: UIKit.goto_scene("res://scenes/menu.tscn"))
	col.add_child(back_btn)


func _kv(key: String, value: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var k := UIKit.make_label(key, 19, UIKit.COL_ACCENT)
	k.custom_minimum_size = Vector2(76, 0)
	row.add_child(k)
	var v := UIKit.make_label(value, 18, UIKit.COL_TEXT)
	v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(v)
	return row
