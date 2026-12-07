extends Control
## 竖屏剧情对话：
## - 逐字播放（10 字/秒），点击立即显示全文，再点进入下一句
## - 文本播放完 5 秒未点击则自动下一句
## - 说话角色立绘放大 1.1 倍，另一侧变暗
## - 左侧 NPC、右侧玩家；对话结束进入战斗/难度/结局

const TYPE_INTERVAL := 0.1
const AUTO_ADVANCE := 5.0

const STAGE_TITLES := {
	1: "第一幕 · 村子的求救",
	2: "第二幕 · 村外遭遇",
	3: "第三幕 · 蘑菇大王",
	4: "尾声 · 雾散了",
}

const NPC_PORTRAITS := {
	0: "res://assets/art/pixel/portraits/portrait_villager.png",
	2: "res://assets/art/pixel/pieces/piece_10.png",
	3: "res://assets/art/boss_mushroom.png",
}
const PLAYER_PORTRAIT := "res://assets/art/pixel/portraits/portrait_player.png"

var _stage := 1
var _segments: Array[int] = []
var _seg_index := 0
var _data := {}
var _current_id := 0
var _typing := false
var _busy := false
var _finishing := false
var _auto_left := 0.0
var _arrow_t := 0.0
var _npc_aff := 0
var _last_click_msec := 0

var _bg_path := "res://assets/art/bg_story.png"
var _npc: TextureRect
var _player: TextureRect
var _tail: Tail
var _panel: PanelContainer
var _name_label: Label
var _text_label: Label
var _arrow: Label
var _arrow_holder: Control
var _act_label: Label
var _type_timer: Timer
var _click_layer: Control


func _ready() -> void:
	_stage = clampi(GameSettings.story_stage, 1, 5)
	_bg_path = "res://assets/art/bg_story_corrupt.png" if _stage in [2, 3, 4] else "res://assets/art/bg_story.png"
	GameSettings.story_bg = _bg_path
	var bgm := "peace"
	if _stage == 2:
		bgm = "depart"
	elif _stage >= 3:
		bgm = "truth"
	Audio.play_bgm(bgm)
	_build_ui()
	UIKit.fade_in(self)
	if _stage >= 5:
		_show_ending()
		return
	_segments = _segments_for(_stage)
	if _segments.is_empty():
		_show_ending()
		return
	_act_label.text = str(STAGE_TITLES.get(_stage, ""))
	# 默认立绘：第一幕村民，第二幕魔物，第三幕与尾声蘑菇大王
	_npc_aff = 0 if _stage == 1 else (2 if _stage == 2 else 3)
	_npc.texture = UIKit.icon(str(NPC_PORTRAITS.get(_npc_aff, NPC_PORTRAITS[0])))
	_npc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_load_segment(0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		UIKit.goto_scene("res://scenes/menu.tscn")


func _segments_for(stage: int) -> Array[int]:
	match stage:
		1: return [0]
		2: return [1, 2]
		3: return [3, 4]
		4: return [5]
	return []


# ------------------------------------------------------------------ 界面
func _build_ui() -> void:
	UIKit.add_background(self, _bg_path, 0.28)

	_act_label = UIKit.make_label("", 20, UIKit.COL_MUTED)
	_act_label.position = Vector2(24, 54)
	_act_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_act_label)

	_npc = _make_portrait(Vector2(24, 790))
	_player = _make_portrait(Vector2(536, 790))
	_player.texture = UIKit.icon(PLAYER_PORTRAIT)
	add_child(_npc)
	add_child(_player)

	# 全屏点击层（透明），放在最上面接收点击
	_click_layer = Control.new()
	_click_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_click_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_click_layer.gui_input.connect(_on_click_input)
	add_child(_click_layer)

	_panel = PanelContainer.new()
	_panel.position = Vector2(16, 992)
	_panel.size = Vector2(688, 272)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel",
		UIKit.panel_style(Color(0.05, 0.08, 0.10, 0.94), 22, UIKit.COL_BORDER, 1, true))
	add_child(_panel)
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 22)
	pad.add_theme_constant_override("margin_right", 22)
	pad.add_theme_constant_override("margin_top", 16)
	pad.add_theme_constant_override("margin_bottom", 14)
	_panel.add_child(pad)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(box)
	_name_label = UIKit.make_label("", 20, UIKit.COL_ACCENT, HORIZONTAL_ALIGNMENT_LEFT, true)
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_name_label)
	_text_label = UIKit.make_label("", 22, UIKit.COL_TEXT)
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_text_label.add_theme_constant_override("line_spacing", 8)
	_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_text_label)

	_tail = Tail.new()
	_tail.position = Vector2(16, 974)
	_tail.size = Vector2(688, 18)
	_tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tail)

	_arrow_holder = Control.new()
	_arrow_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_arrow_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_arrow_holder)
	_arrow = UIKit.make_label("▼", 24, UIKit.COL_ACCENT, HORIZONTAL_ALIGNMENT_RIGHT)
	_arrow.size = Vector2(40, 30)
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow_holder.add_child(_arrow)

	_type_timer = Timer.new()
	_type_timer.one_shot = false
	_type_timer.wait_time = TYPE_INTERVAL
	_type_timer.timeout.connect(_on_type_tick)
	add_child(_type_timer)


func _make_portrait(pos: Vector2) -> TextureRect:
	var portrait := TextureRect.new()
	portrait.position = pos
	portrait.size = Vector2(160, 160)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait.pivot_offset = Vector2(80, 80)
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.modulate = Color(0.45, 0.45, 0.52, 1.0)
	return portrait


# ------------------------------------------------------------------ 数据
func _load_segment(index: int) -> void:
	if index < 0 or index >= _segments.size():
		_finish_stage()
		return
	_seg_index = index
	_data = DialogueData.load_csv(_segments[index])
	_current_id = int(_data.get("start", 0))
	if _current_id == 0:
		_finish_stage()
		return
	_show_entry(_current_id)


func _show_entry(id: int) -> void:
	var entries: Dictionary = _data.get("entries", {})
	if not entries.has(id):
		_finish_stage()
		return
	_current_id = id
	Audio.play_sfx("dialog")
	var entry: Dictionary = entries[id]
	var aff := int(entry.get("aff", 4))
	_apply_speaker(aff)
	_text_label.text = str(entry.get("text", ""))
	_text_label.visible_characters = 0
	_typing = true
	_auto_left = 0.0
	_busy = false
	_type_timer.start()


func _apply_speaker(aff: int) -> void:
	if aff == 4:
		_name_label.text = "旁白"
		_npc.modulate = Color(0.35, 0.35, 0.42, 1.0)
		_player.modulate = Color(0.35, 0.35, 0.42, 1.0)
		_set_scale(_npc, 1.0)
		_set_scale(_player, 1.0)
		if _tail != null:
			_tail.set_tip(600.0)
		return
	if aff == 1:
		_name_label.text = "玩家"
		_npc.modulate = Color(0.45, 0.45, 0.52, 1.0)
		_player.modulate = Color.WHITE
		_set_scale(_npc, 1.0)
		_set_scale(_player, 1.1)
		if _tail != null:
			_tail.set_tip(600.0)
		return
	_npc_aff = aff
	_name_label.text = DialogueData.speaker_name(aff)
	_npc.texture = UIKit.icon(str(NPC_PORTRAITS.get(aff, NPC_PORTRAITS[0])))
	_npc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_npc.modulate = Color.WHITE
	_player.modulate = Color(0.45, 0.45, 0.52, 1.0)
	_set_scale(_npc, 1.1)
	_set_scale(_player, 1.0)
	if _tail != null:
		_tail.set_tip(88.0)


func _set_scale(portrait: TextureRect, value: float) -> void:
	portrait.pivot_offset = portrait.size * 0.5
	portrait.scale = Vector2(value, value)


# ------------------------------------------------------------------ 打字机
func _on_type_tick() -> void:
	if _text_label == null:
		return
	var total := _text_label.text.length()
	if total <= 0:
		_complete_line()
		return
	var shown := int(_text_label.visible_characters)
	if shown < 0:
		shown = total
	shown += 1
	if shown >= total:
		_text_label.visible_characters = -1
		_complete_line()
	else:
		_text_label.visible_characters = shown


func _complete_line() -> void:
	_typing = false
	_type_timer.stop()
	if _text_label != null:
		_text_label.visible_characters = -1
	_auto_left = AUTO_ADVANCE


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and get_node_or_null("Modal") == null:
		UIKit.show_modal(self, "返回菜单？", "当前对话进度不会保存。", [
			{"text": "返回菜单", "primary": true, "callback": func() -> void: UIKit.goto_scene("res://scenes/menu.tscn")},
			{"text": "继续游戏", "callback": func() -> void: pass},
		], "icon_back")


func _on_click_input(event: InputEvent) -> void:
	var clicked := false
	if event is InputEventScreenTouch and event.pressed:
		clicked = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked = true
	if not clicked:
		return
	# 去抖：一次点击即使被系统模拟成两种事件，也只推进一句
	var now := Time.get_ticks_msec()
	if now - _last_click_msec < 80:
		return
	_last_click_msec = now
	_on_click()


func _on_click() -> void:
	if _busy:
		return
	if _typing:
		_complete_line()
		return
	_advance()


func _advance() -> void:
	_busy = true
	_auto_left = 0.0
	var entries: Dictionary = _data.get("entries", {})
	var entry: Dictionary = entries.get(_current_id, {})
	var next_id := int(entry.get("next", 0))
	if next_id != 0 and entries.has(next_id):
		_show_entry(next_id)
		return
	# 当前 CSV 结束：先黑屏 1 秒，再播放下一关的关卡前对话
	if _seg_index + 1 < _segments.size():
		_blackout_to_next_segment()
		return
	_finish_stage()


func _process(delta: float) -> void:
	_arrow_t += delta
	if _arrow != null and _arrow_holder != null:
		var y := _arrow_holder.size.y - 44.0 + sin(_arrow_t * 6.0) * 4.0
		_arrow.position = Vector2(_arrow_holder.size.x - 46.0, y)
	if _typing or _busy:
		return
	if _auto_left > 0.0:
		_auto_left -= delta
		if _auto_left <= 0.0:
			_advance()


# ------------------------------------------------------------------ 阶段结束
## 关卡后对话 → 关卡前对话之间黑屏 1 秒（0.15 淡入 + 0.7 保持 + 0.15 淡出）
func _blackout_to_next_segment() -> void:
	_busy = true
	_type_timer.stop()
	Audio.play_sfx("blackout")
	var black := ColorRect.new()
	black.name = "Blackout"
	black.color = Color(0.0, 0.0, 0.0, 1.0)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_STOP
	black.modulate.a = 0.0
	add_child(black)
	var fade_in := create_tween()
	fade_in.tween_property(black, "modulate:a", 1.0, 0.15)
	await fade_in.finished
	if not _story_alive(black):
		return
	# 用子节点 Timer 而不是 SceneTreeTimer：场景释放时计时器一起释放，
	# 协程不会在已释放节点上恢复（与 game.gd::_wait 同一规范）。
	await _story_wait(0.7)
	if not _story_alive(black):
		return
	_load_segment(_seg_index + 1)
	var fade_out := create_tween()
	fade_out.tween_property(black, "modulate:a", 0.0, 0.15)
	await fade_out.finished
	if not _story_alive(black):
		return
	black.queue_free()
	_busy = false


func _story_alive(node: Node) -> bool:
	return is_inside_tree() and is_instance_valid(node)


func _story_wait(seconds: float) -> void:
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = maxf(seconds, 0.01)
	add_child(timer)
	timer.start()
	await timer.timeout
	if is_instance_valid(timer):
		timer.queue_free()


func _finish_stage() -> void:
	if _finishing:
		return
	_finishing = true
	_busy = true
	_type_timer.stop()
	match _stage:
		1:
			GameSettings.battle_act = 1
			GameSettings.story_bg = "res://assets/art/bg_story.png"
			GameSettings.save_checkpoint(1, "battle")
			UIKit.goto_scene("res://scenes/game.tscn")
		2:
			GameSettings.battle_act = 2
			GameSettings.story_bg = "res://assets/art/bg_story_corrupt.png"
			GameSettings.save_checkpoint(2, "battle")
			UIKit.goto_scene("res://scenes/difficulty.tscn")
		3:
			GameSettings.battle_act = 3
			GameSettings.story_bg = "res://assets/art/bg_story_corrupt.png"
			GameSettings.save_checkpoint(3, "battle")
			UIKit.goto_scene("res://scenes/difficulty.tscn")
		_:
			GameSettings.save_checkpoint(5, "ending")
			_show_ending()


func _show_ending() -> void:
	_busy = true
	_type_timer.stop()
	_act_label.text = "旅途已经结束"
	_name_label.text = "旁白"
	_text_label.text = "侵蚀的真相已经揭开。村子的旅途，还可以再走一次。"
	_text_label.visible_characters = -1
	_npc.modulate = Color(0.35, 0.35, 0.42, 1.0)
	_player.modulate = Color(0.35, 0.35, 0.42, 1.0)
	UIKit.show_modal(self, "旅途已经结束", "村子的故事还会继续。", [
		{"text": "再次踏上旅途", "primary": true, "callback": _restart_journey},
		{"text": "退出游戏", "callback": _quit_game},
	], "icon_star", false, false)


func _restart_journey() -> void:
	GameSettings.start_new_run()
	UIKit.goto_scene("res://scenes/story.tscn")


func _quit_game() -> void:
	get_tree().quit()


class Tail extends Control:
	var color := Color(0.05, 0.08, 0.10, 0.94)
	var tip_x := 88.0

	func set_tip(x: float) -> void:
		tip_x = x
		queue_redraw()

	func _draw() -> void:
		var pts := PackedVector2Array([
			Vector2(tip_x - 14.0, size.y),
			Vector2(tip_x + 14.0, size.y),
			Vector2(tip_x, 1.0),
		])
		draw_colored_polygon(pts, color)
		var border := UIKit.COL_BORDER
		draw_line(pts[0], pts[2], border, 2.0, true)
		draw_line(pts[1], pts[2], border, 2.0, true)
