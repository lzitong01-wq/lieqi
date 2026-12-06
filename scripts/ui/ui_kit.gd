class_name UIKit
extends RefCounted
## 统一样式与常用控件工厂（深色 + 青绿棋盘 + 金色强调的现代桌游风格）。

const COL_BG := Color("#0B1720")
const COL_PANEL := Color("#132731")
const COL_PANEL_HI := Color("#1A3541")
const COL_BORDER := Color("#2A4B57")
const COL_TEXT := Color("#ECF3F6")
const COL_MUTED := Color("#93AEBB")
const COL_ACCENT := Color("#F4C95D")
const COL_ACCENT_DEEP := Color("#C89B32")
const COL_TEAL := Color("#59B7C4")
const COL_DANGER := Color("#E8796F")
const COL_WIN := Color("#79D39A")
const COL_BOARD := Color("#2A7382")

static var _cache := {}


static func tex(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path]
	if not ResourceLoader.exists(path):
		return null
	var t := load(path) as Texture2D
	_cache[path] = t
	return t


static func icon(icon_name: String) -> Texture2D:
	if icon_name.begins_with("res://"):
		return tex(icon_name)
	return tex("res://assets/art/icons/%s.svg" % icon_name)


## 像素素材显示：统一最近邻，避免缩放模糊。
static func pixel_filter(node: CanvasItem) -> void:
	node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


static func disc_tex(color: int) -> Texture2D:
	if color == 1:
		return tex("res://assets/art/disc_black.png")
	return tex("res://assets/art/disc_white.png")


static func font_regular() -> Font:
	return load("res://assets/fonts/NotoSansSC-Regular.ttf")


static func font_bold() -> Font:
	return load("res://assets/fonts/NotoSansSC-Bold.ttf")


static func panel_style(bg: Color = COL_PANEL, radius: int = 20,
		border: Color = COL_BORDER, border_width: int = 1, shadow: bool = true) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(border_width)
	if shadow:
		s.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
		s.shadow_size = 12
		s.shadow_offset = Vector2(0, 5)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


static func make_label(text: String, size: int = 24, color: Color = COL_TEXT,
		align: int = HORIZONTAL_ALIGNMENT_LEFT, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_font_override("font", font_bold())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func make_title(text: String, size: int = 44) -> Label:
	var l := make_label(text, size, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER, true)
	l.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.45))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 3)
	return l


static func button_styles(primary: bool, disabled: bool = false) -> Dictionary:
	var normal: StyleBoxFlat
	var hover: StyleBoxFlat
	var pressed: StyleBoxFlat
	if primary:
		normal = panel_style(COL_ACCENT, 18, COL_ACCENT.lightened(0.12), 1)
		hover = panel_style(COL_ACCENT.lightened(0.10), 18, COL_ACCENT.lightened(0.25), 1)
		pressed = panel_style(COL_ACCENT_DEEP, 18, COL_ACCENT_DEEP, 1)
	else:
		normal = panel_style(COL_PANEL_HI, 18, COL_BORDER, 1)
		hover = panel_style(COL_PANEL_HI.lightened(0.06), 18, COL_TEAL.darkened(0.15), 1)
		pressed = panel_style(COL_PANEL.darkened(0.10), 18, COL_BORDER, 1)
	if disabled:
		normal = panel_style(COL_PANEL, 18, COL_BORDER.darkened(0.15), 1, false)
		hover = normal
		pressed = normal
	return {"normal": normal, "hover": hover, "pressed": pressed}


static func make_button(text: String, primary: bool = false, font_size: int = 26,
		icon_name: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_font_override("font", font_bold() if primary else font_regular())
	var styles := button_styles(primary)
	b.add_theme_stylebox_override("normal", styles["normal"])
	b.add_theme_stylebox_override("hover", styles["hover"])
	b.add_theme_stylebox_override("pressed", styles["pressed"])
	b.add_theme_color_override("font_color", Color("#16232A") if primary else COL_TEXT)
	b.add_theme_color_override("font_hover_color", Color("#16232A") if primary else Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color("#3A2C08") if primary else COL_MUTED)
	b.add_theme_color_override("font_disabled_color", Color(0.60, 0.70, 0.75, 0.85))
	if icon_name != "":
		b.icon = icon(icon_name)
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 26)
	b.pressed.connect(func() -> void:
		if Audio != null:
			Audio.play_sfx("click")
	)
	return b


static func make_icon_button(icon_name: String, btn_size: int = 52) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(btn_size, btn_size)
	b.icon = icon(icon_name)
	b.expand_icon = true
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var normal := panel_style(Color(COL_PANEL_HI, 0.72), 14, COL_BORDER, 1, false)
	var hover := panel_style(Color(COL_PANEL_HI.lightened(0.08), 0.9), 14, COL_TEAL, 1, false)
	var pressed := panel_style(COL_PANEL.darkened(0.08), 14, COL_BORDER, 1, false)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	# 图标略小于按钮
	var pad := int(btn_size * 0.28)
	b.add_theme_constant_override("icon_max_width", btn_size - pad)
	b.pressed.connect(func() -> void:
		if Audio != null:
			Audio.play_sfx("click")
	)
	return b


static func add_background(root: Control, path: String, dim: float = 0.0) -> void:
	var bg := TextureRect.new()
	bg.texture = tex(path)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	if dim > 0.0:
		var tint := ColorRect.new()
		tint.color = Color(0.0, 0.0, 0.0, dim)
		tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(tint)


static func fade_in(root: Control, duration: float = 0.28) -> void:
	var cover := ColorRect.new()
	cover.color = Color(0.02, 0.05, 0.07, 1.0)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cover)
	var tween := root.create_tween()
	tween.tween_property(cover, "color:a", 0.0, duration)
	tween.tween_callback(cover.queue_free)


static func goto_scene(path: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.change_scene_to_file(path)


static func vspace(height: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func hspace(width: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(width, 0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func full_rect(child: Control) -> Control:
	child.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return child


static func make_scroll_text(body: String, font_size: int = 24) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 14)
	var label := UIKit.make_label(body, font_size, UIKit.COL_TEXT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	list.add_child(label)
	scroll.add_child(list)
	return scroll


## 通用模态框。buttons: [{text, primary, callback}]
## show_close: 右上角关闭按钮；outside_close: 点击弹窗外部关闭。
static func show_modal(root: Control, title: String, body: String,
		buttons: Array, icon_name: String = "", show_close: bool = false,
		outside_close: bool = true) -> Control:
	# 先清掉已有弹窗：否则新旧同名，Godot 会把新节点改名成 Modal2，
	# 之后按名字查找/关闭都会失准，表现为弹窗叠着、按钮点不动。
	for ch in root.get_children():
		if ch.name == "Modal":
			root.remove_child(ch)
			ch.queue_free()
	var overlay := Control.new()
	overlay.name = "Modal"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.03, 0.05, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if not outside_close:
			return
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			overlay.queue_free()
		elif event is InputEventScreenTouch and event.pressed:
			overlay.queue_free())
	overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", panel_style(Color("#122A34"), 26, COL_BORDER, 1))
	panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	margin.add_child(box)

	if show_close:
		var top := HBoxContainer.new()
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(spacer)
		var close_btn := make_icon_button("icon_close", 40)
		close_btn.pressed.connect(func() -> void: overlay.queue_free())
		top.add_child(close_btn)
		box.add_child(top)

	if icon_name != "":
		var icon_rect := TextureRect.new()
		icon_rect.texture = icon(icon_name)
		icon_rect.custom_minimum_size = Vector2(64, 64)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.modulate = COL_ACCENT
		var icon_wrap := CenterContainer.new()
		icon_wrap.add_child(icon_rect)
		box.add_child(icon_wrap)

	box.add_child(make_label(title, 34, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER, true))
	if body != "":
		var body_label := make_label(body, 23, COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(body_label)
	box.add_child(vspace(4))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	for spec in buttons:
		var b := make_button(String(spec.get("text", "确定")), bool(spec.get("primary", false)), 24)
		b.custom_minimum_size = Vector2(0, 62)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var callback: Callable = spec.get("callback", Callable())
		if callback.is_valid():
			b.pressed.connect(func() -> void:
				overlay.queue_free()
				callback.call()
			)
		else:
			b.pressed.connect(func() -> void:
				overlay.queue_free()
			)
		row.add_child(b)

	overlay.modulate.a = 0.0
	var tween := overlay.create_tween()
	tween.tween_property(overlay, "modulate:a", 1.0, 0.18)
	return overlay


static func show_toast(root: Control, text: String, duration: float = 1.6) -> void:
	var holder := MarginContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_theme_constant_override("margin_top", 248)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_BEGIN
	holder.add_child(column)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", panel_style(Color(0.05, 0.12, 0.16, 0.92), 30, COL_BORDER, 1, true))
	row.add_child(panel)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)
	margin.add_child(make_label(text, 23, COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER))

	var tween := root.create_tween()
	tween.tween_interval(duration)
	tween.tween_property(holder, "modulate:a", 0.0, 0.28)
	tween.tween_callback(holder.queue_free)
