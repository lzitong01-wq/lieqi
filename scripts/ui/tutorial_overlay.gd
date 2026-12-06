class_name TutorialOverlay
extends Control
## 新手教程的高亮遮罩 + 说明卡：只高亮目标区域，点击“知道了”继续。

var _target := Rect2()
var _text := ""
var _button_text := "知道了"
var _show_button := true
var _on_next: Callable

var _tip: PanelContainer
var _tip_label: Label
var _btn: Button
var _pass_through := false


func setup(target_rect: Rect2, text: String, show_button: bool = true,
		button_text: String = "知道了", on_next: Callable = Callable(),
		pass_through: bool = false) -> void:
	_target = target_rect
	_text = text
	_show_button = show_button
	_button_text = button_text
	_on_next = on_next
	_pass_through = pass_through


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE if _pass_through else Control.MOUSE_FILTER_STOP
	_build_tip()
	queue_redraw()
	call_deferred("_place_tip")


func _build_tip() -> void:
	_tip = PanelContainer.new()
	_tip.add_theme_stylebox_override("panel", UIKit.panel_style(
		Color(0.05, 0.12, 0.16, 0.97), 20, UIKit.COL_ACCENT, 2, true))
	_tip.custom_minimum_size = Vector2(620, 0)
	add_child(_tip)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_tip.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	_tip_label = UIKit.make_label(_text, 21, UIKit.COL_TEXT)
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_tip_label)
	if _show_button:
		_btn = UIKit.make_button(_button_text, true, 22)
		_btn.custom_minimum_size = Vector2(0, 54)
		_btn.pressed.connect(_dismiss_with_callback)
		box.add_child(_btn)
	else:
		var hint := UIKit.make_label("（按提示操作后自动继续）", 15, UIKit.COL_MUTED,
			HORIZONTAL_ALIGNMENT_CENTER)
		box.add_child(hint)


func _dismiss_with_callback() -> void:
	var cb := _on_next
	if cb.is_valid():
		cb.call()
	queue_free()


func dismiss() -> void:
	queue_free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_READY:
		_place_tip()


func _place_tip() -> void:
	if _tip == null or get_viewport() == null:
		return
	var vp := get_viewport_rect().size
	var tip_h := _tip.get_combined_minimum_size().y
	var y := 16.0
	if _target.size.y > vp.y * 0.35:
		# 目标是棋盘：说明卡放到顶部，避免遮住道具/小动物栏
		y = 48.0
	elif _target.size.y > 0.0 and _target.get_center().y < vp.y * 0.5:
		y = minf(_target.position.y + _target.size.y + 14.0, vp.y - tip_h - 110.0)
	else:
		y = maxf(110.0, _target.position.y - tip_h - 14.0)
	_tip.position = Vector2((vp.x - 620.0) * 0.5, y)
	_tip.size = Vector2(620.0, tip_h)


func _draw() -> void:
	var vp := get_viewport_rect().size
	var dim := Color(0.01, 0.02, 0.03, 0.72)
	if _target.size.x <= 0.0 or _target.size.y <= 0.0:
		draw_rect(Rect2(Vector2.ZERO, vp), dim, true)
		return
	var r := _target
	# 四块遮罩，留出目标区域
	draw_rect(Rect2(0, 0, vp.x, maxf(r.position.y, 0.0)), dim, true)
	draw_rect(Rect2(0, r.position.y + r.size.y, vp.x, maxf(vp.y - (r.position.y + r.size.y), 0.0)), dim, true)
	draw_rect(Rect2(0, r.position.y, maxf(r.position.x, 0.0), r.size.y), dim, true)
	draw_rect(Rect2(r.position.x + r.size.x, r.position.y,
		maxf(vp.x - (r.position.x + r.size.x), 0.0), r.size.y), dim, true)
	draw_rect(r.grow(2.0), Color(0.96, 0.79, 0.36, 0.95), false, 3.0)
	draw_rect(r.grow(6.0), Color(0.96, 0.79, 0.36, 0.30), false, 1.0)
