class_name ShopPanel
extends Control
## 商店：购买道具/小动物、替换场上种类、查看详情。布局参考《黑白棋改》商店草图。

signal closed

const PANEL_W := 664

var game: Node

var _currency_label: Label
var _item_slots_box: VBoxContainer
var _animal_slots_box: VBoxContainer
var _item_all_box: GridContainer
var _animal_all_box: GridContainer
var _modal_layer: Control


func setup(game_ref: Node) -> void:
	game = game_ref
	_build()
	_refresh()


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.03, 0.05, 0.985)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	# 顶部：标题 + 货币 + 关闭
	var header := HBoxContainer.new()
	header.custom_minimum_size = Vector2(0, 60)
	header.add_theme_constant_override("separation", 10)
	col.add_child(header)
	var title := UIKit.make_label("商店", 34, UIKit.COL_TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_currency_label = UIKit.make_label("净化之气 8", 22, UIKit.COL_ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, true)
	header.add_child(_currency_label)
	var close_btn := UIKit.make_icon_button("icon_close", 52)
	close_btn.pressed.connect(_close)
	header.add_child(close_btn)

	col.add_child(UIKit.make_label(
		"点左侧槽位购买；点右侧种类查看详情并替换。只有场上已有的种类才能使用。",
		18, UIKit.COL_MUTED))

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 16)
	scroll.add_child(list)

	# 道具区
	var item_section := _make_section("道具", "场上道具种类", "所有道具种类")
	list.add_child(item_section["panel"])
	_item_slots_box = item_section["field"]
	_item_all_box = item_section["all"]

	# 小动物区
	var animal_section := _make_section("小动物", "场上小动物种类", "所有小动物种类")
	list.add_child(animal_section["panel"])
	_animal_slots_box = animal_section["field"]
	_animal_all_box = animal_section["all"]

	var footer := UIKit.make_label(
		"更换道具消耗 15 · 更换小动物消耗 11　｜　购买价格见右侧", 18, UIKit.COL_MUTED,
		HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(footer)

	_modal_layer = Control.new()
	_modal_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_modal_layer)


func _make_section(title: String, field_title: String, all_title: String) -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(
		Color(0.05, 0.10, 0.13, 0.95), 20, UIKit.COL_BORDER, 1, true))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margin)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(vbox)
	vbox.add_child(UIKit.make_label(title, 26, UIKit.COL_ACCENT, HORIZONTAL_ALIGNMENT_LEFT, true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(row)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.custom_minimum_size = Vector2(280, 0)
	left.add_theme_constant_override("separation", 10)
	row.add_child(left)
	left.add_child(UIKit.make_label(field_title, 17, UIKit.COL_MUTED))
	var field := VBoxContainer.new()
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field.add_theme_constant_override("separation", 10)
	left.add_child(field)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	row.add_child(right)
	right.add_child(UIKit.make_label(all_title, 17, UIKit.COL_MUTED))
	var all := GridContainer.new()
	all.columns = 2
	all.size_flags_vertical = Control.SIZE_EXPAND_FILL
	all.add_theme_constant_override("h_separation", 12)
	all.add_theme_constant_override("v_separation", 12)
	right.add_child(all)

	return {"panel": panel, "field": field, "all": all}


func _refresh() -> void:
	if game == null:
		return
	_currency_label.text = "净化之气 %d" % int(game.get("coins"))
	_rebuild_field_items()
	_rebuild_field_animals()
	_rebuild_all_items()
	_rebuild_all_animals()


func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _rebuild_field_items() -> void:
	_clear(_item_slots_box)
	var items: Array = game.get("items")
	var qty: Array = game.get("item_qty")
	for i in items.size():
		var id: String = items[i]
		var count := int(qty[i])
		var b := _make_type_button(Catalog.item_icon(id), Catalog.item_name(id),
			"数量 ×%d · 点此购买" % count, Color(0.09, 0.17, 0.20, 0.95))
		b.pressed.connect(func() -> void: _open_purchase("item", i))
		_item_slots_box.add_child(b)


func _rebuild_field_animals() -> void:
	_clear(_animal_slots_box)
	var animals: Array = game.get("animal_types")
	var uses: Dictionary = game.get("animal_uses")
	for i in animals.size():
		var unit: int = int(animals[i])
		var left := int(uses.get(unit, 0))
		var b := _make_type_button(Catalog.animal_icon(unit), Catalog.animal_name(unit),
			"剩余 ×%d · 点此购买" % left, Color(0.09, 0.17, 0.20, 0.95))
		b.pressed.connect(func() -> void: _open_purchase("animal", i))
		_animal_slots_box.add_child(b)


func _rebuild_all_items() -> void:
	_clear(_item_all_box)
	for id in Catalog.ITEM_ORDER:
		var b := _make_type_button(Catalog.item_icon(id), Catalog.item_name(id),
			"%d 净化之气" % Catalog.item_price(id), Color(0.07, 0.13, 0.16, 0.95))
		b.pressed.connect(func() -> void: _open_detail("item", id))
		_item_all_box.add_child(b)


func _rebuild_all_animals() -> void:
	_clear(_animal_all_box)
	for unit in Catalog.ANIMAL_ORDER:
		var b := _make_type_button(Catalog.animal_icon(unit), Catalog.animal_name(unit),
			"%d 净化之气" % Catalog.animal_price(unit), Color(0.07, 0.13, 0.16, 0.95))
		b.pressed.connect(func() -> void: _open_detail("animal", unit))
		_animal_all_box.add_child(b)


func _make_type_button(icon_name: String, title: String, subtitle: String, bg: Color) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 78)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal", UIKit.panel_style(bg, 14, UIKit.COL_BORDER, 1, false))
	b.add_theme_stylebox_override("hover", UIKit.panel_style(bg.lightened(0.08), 14, UIKit.COL_TEAL, 1, false))
	b.add_theme_stylebox_override("pressed", UIKit.panel_style(bg.darkened(0.10), 14, UIKit.COL_BORDER, 1, false))
	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 8)
	pad.add_theme_constant_override("margin_right", 8)
	b.add_child(pad)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(row)
	var icon := TextureRect.new()
	icon.texture = UIKit.icon(icon_name)
	icon.custom_minimum_size = Vector2(40, 40)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.modulate = UIKit.COL_ACCENT
	row.add_child(icon)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", -3)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)
	var name_label := UIKit.make_label(title, 21, UIKit.COL_TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(name_label)
	var sub := UIKit.make_label(subtitle, 16, UIKit.COL_MUTED)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(sub)
	b.pressed.connect(func() -> void:
		if Audio != null:
			Audio.play_sfx("click"))
	return b


# ------------------------------------------------------------------ 弹窗
func _clear_modal() -> void:
	for child in _modal_layer.get_children():
		_modal_layer.remove_child(child)
		child.queue_free()
	_modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _modal_base() -> Control:
	_clear_modal()
	_modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.03, 0.65)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim_closed := false
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if dim_closed:
			return
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			dim_closed = true
			_clear_modal()
		elif event is InputEventScreenTouch and event.pressed:
			dim_closed = true
			_clear_modal())
	_modal_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_layer.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(PANEL_W, 0)
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(Color("#122A34"), 24, UIKit.COL_BORDER, 1, true))
	center.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.name = "Box"
	margin.add_child(box)
	return box


func _close() -> void:
	if Audio != null:
		Audio.play_sfx("click")
	closed.emit()
	queue_free()


func _toast(text: String) -> void:
	UIKit.show_toast(self, text, 1.5)


func _open_purchase(kind: String, slot: int) -> void:
	var box := _modal_base()
	var id := ""
	var unit := 0
	var title := ""
	var icon_name := ""
	var price := 0
	var current := 0
	if kind == "item":
		var items: Array = game.get("items")
		id = items[slot]
		title = Catalog.item_name(id)
		icon_name = Catalog.item_icon(id)
		price = Catalog.item_price(id)
		var qty_arr: Array = game.get("item_qty")
		current = int(qty_arr[slot])
	else:
		var animals: Array = game.get("animal_types")
		unit = int(animals[slot])
		title = Catalog.animal_name(unit)
		icon_name = Catalog.animal_icon(unit)
		price = Catalog.animal_price(unit)
		var uses: Dictionary = game.get("animal_uses")
		current = int(uses.get(unit, 0))

	var icon_rect := TextureRect.new()
	icon_rect.texture = UIKit.icon(icon_name)
	icon_rect.custom_minimum_size = Vector2(56, 56)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.modulate = UIKit.COL_ACCENT
	var icon_wrap := CenterContainer.new()
	icon_wrap.add_child(icon_rect)
	box.add_child(icon_wrap)
	box.add_child(UIKit.make_label(title, 30, UIKit.COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER, true))
	box.add_child(UIKit.make_label(
		"当前数量 %d　｜　单价 %d 净化之气" % [current, price], 18, UIKit.COL_MUTED,
		HORIZONTAL_ALIGNMENT_CENTER))

	var qty_state := {"value": 1}
	var coins := int(game.get("coins"))
	var affordable := coins / maxi(price, 1)
	var max_qty := maxi(1, affordable)
	var qty_label := UIKit.make_label("购买数量 1", 20, UIKit.COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER, true)
	var limit_text := "（最多 %d 个）" % max_qty if affordable > 0 else "（货币不足）"
	var total_label := UIKit.make_label("合计 %d%s" % [price, limit_text], 18, UIKit.COL_ACCENT,
		HORIZONTAL_ALIGNMENT_CENTER)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	var minus := UIKit.make_button("-", false, 24)
	minus.custom_minimum_size = Vector2(58, 48)
	row.add_child(minus)
	qty_label.custom_minimum_size = Vector2(120, 48)
	row.add_child(qty_label)
	var plus := UIKit.make_button("+", false, 24)
	plus.custom_minimum_size = Vector2(58, 48)
	row.add_child(plus)
	box.add_child(total_label)

	minus.pressed.connect(func() -> void:
		qty_state["value"] = maxi(1, int(qty_state["value"]) - 1)
		var q := int(qty_state["value"])
		qty_label.text = "购买数量 %d" % q
		total_label.text = "合计 %d%s" % [price * q, limit_text])
	plus.disabled = affordable <= 1
	plus.pressed.connect(func() -> void:
		qty_state["value"] = mini(max_qty, int(qty_state["value"]) + 1)
		var q := int(qty_state["value"])
		qty_label.text = "购买数量 %d" % q
		total_label.text = "合计 %d%s" % [price * q, limit_text])

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	var cancel := UIKit.make_button("取消", false, 22)
	cancel.custom_minimum_size = Vector2(140, 54)
	cancel.pressed.connect(_clear_modal)
	buttons.add_child(cancel)
	var confirm := UIKit.make_button("确认购买", true, 22)
	confirm.custom_minimum_size = Vector2(160, 54)
	confirm.pressed.connect(func() -> void:
		var ok := false
		var q := int(qty_state["value"])
		if kind == "item":
			ok = game.call("buy_item", slot, q)
		else:
			ok = game.call("buy_animal", unit, q)
		if ok:
			if Audio != null:
				# 商店交易的电子提示音，与对局金币入袋声区分开。
				Audio.play_sfx("coin_game_touch")
			_toast("购买成功")
			_clear_modal()
			_refresh()
		else:
			if Audio != null:
				Audio.play_sfx("error")
			_toast("货币不足，购买失败"))
	buttons.add_child(confirm)


func _open_detail(kind: String, key: Variant) -> void:
	var box := _modal_base()
	var title := ""
	var icon_name := ""
	var desc := ""
	var price := 0
	var on_field := false
	if kind == "item":
		title = Catalog.item_name(key)
		icon_name = Catalog.item_icon(key)
		desc = Catalog.item_desc(key)
		price = Catalog.item_price(key)
		on_field = (game.get("items") as Array).has(key)
	else:
		var unit := int(key)
		title = Catalog.animal_name(unit)
		icon_name = Catalog.animal_icon(unit)
		desc = Catalog.animal_desc(unit)
		price = Catalog.animal_price(unit)
		on_field = (game.get("animal_types") as Array).has(unit)

	var icon_rect := TextureRect.new()
	icon_rect.texture = UIKit.icon(icon_name)
	icon_rect.custom_minimum_size = Vector2(56, 56)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.modulate = UIKit.COL_ACCENT
	var icon_wrap := CenterContainer.new()
	icon_wrap.add_child(icon_rect)
	box.add_child(icon_wrap)
	box.add_child(UIKit.make_label(title, 30, UIKit.COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER, true))
	var body := UIKit.make_label(desc, 19, UIKit.COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(body)
	box.add_child(UIKit.make_label("价格 %d 净化之气" % price, 18, UIKit.COL_ACCENT,
		HORIZONTAL_ALIGNMENT_CENTER))
	var cost := Catalog.SWAP_ITEM_COST if kind == "item" else Catalog.SWAP_ANIMAL_COST
	box.add_child(UIKit.make_label("替换到场上消耗 %d 净化之气" % cost, 16, UIKit.COL_MUTED,
		HORIZONTAL_ALIGNMENT_CENTER))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	var close := UIKit.make_button("关闭", false, 22)
	close.custom_minimum_size = Vector2(120, 54)
	close.pressed.connect(_clear_modal)
	buttons.add_child(close)
	if not on_field:
		var swap := UIKit.make_button("替换", true, 22)
		swap.custom_minimum_size = Vector2(140, 54)
		swap.pressed.connect(func() -> void: _open_slot_picker(kind, key))
		buttons.add_child(swap)
	else:
		box.add_child(UIKit.make_label("该种类已在场上", 16, UIKit.COL_MUTED,
			HORIZONTAL_ALIGNMENT_CENTER))


func _open_slot_picker(kind: String, key: Variant) -> void:
	var box := _modal_base()
	box.add_child(UIKit.make_label("选择要替换的槽位", 26, UIKit.COL_TEXT,
		HORIZONTAL_ALIGNMENT_CENTER, true))
	box.add_child(UIKit.make_label("替换后，新种类的数量从 0 开始，需要再购买。", 15, UIKit.COL_MUTED,
		HORIZONTAL_ALIGNMENT_CENTER))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	box.add_child(list)
	if kind == "item":
		var items: Array = game.get("items")
		for slot in items.size():
			var id: String = items[slot]
			var b := _make_type_button(Catalog.item_icon(id), "第 %d 槽 · %s" % [slot + 1, Catalog.item_name(id)],
				"点此替换", Color(0.08, 0.15, 0.18, 0.95))
			b.pressed.connect(func() -> void: _open_swap_confirm(kind, key, slot))
			list.add_child(b)
	else:
		var animals: Array = game.get("animal_types")
		for slot in animals.size():
			var unit := int(animals[slot])
			var b := _make_type_button(Catalog.animal_icon(unit), "第 %d 槽 · %s" % [slot + 1, Catalog.animal_name(unit)],
				"点此替换", Color(0.08, 0.15, 0.18, 0.95))
			b.pressed.connect(func() -> void: _open_swap_confirm(kind, key, slot))
			list.add_child(b)
	var cancel := UIKit.make_button("取消", false, 22)
	cancel.custom_minimum_size = Vector2(0, 52)
	cancel.pressed.connect(_clear_modal)
	box.add_child(cancel)


func _open_swap_confirm(kind: String, key: Variant, slot: int) -> void:
	var box := _modal_base()
	var cost := Catalog.SWAP_ITEM_COST if kind == "item" else Catalog.SWAP_ANIMAL_COST
	var target_name := Catalog.item_name(key) if kind == "item" else Catalog.animal_name(int(key))
	box.add_child(UIKit.make_label("本次替换需要 %d 净化之气" % cost, 24, UIKit.COL_TEXT,
		HORIZONTAL_ALIGNMENT_CENTER, true))
	box.add_child(UIKit.make_label("把第 %d 槽替换为「%s」？" % [slot + 1, target_name], 18, UIKit.COL_MUTED,
		HORIZONTAL_ALIGNMENT_CENTER))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	var cancel := UIKit.make_button("取消替换", false, 20)
	cancel.custom_minimum_size = Vector2(140, 54)
	cancel.pressed.connect(_clear_modal)
	buttons.add_child(cancel)
	var confirm := UIKit.make_button("确定替换", true, 20)
	confirm.custom_minimum_size = Vector2(140, 54)
	confirm.pressed.connect(func() -> void:
		var ok := false
		if kind == "item":
			ok = game.call("swap_item", slot, key)
		else:
			ok = game.call("swap_animal", slot, int(key))
		if ok:
			_toast("替换成功")
			_clear_modal()
			_refresh()
		else:
			_toast("货币不足，替换失败"))
	buttons.add_child(confirm)
