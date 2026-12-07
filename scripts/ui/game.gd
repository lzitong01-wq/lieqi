extends Control
## 关卡内：棋盘 + 进度条 + 货币 + 道具 + 小动物 + 商店 + 新手教程。

const DIFF_NAMES := ["简单", "普通", "困难"]
const BOARD_SIZES := [8, 10, 10]
const FIXED_CELLS := [1, 2, 2]
const TURBULENT_CELLS := [1, 1, 2]
const HINT_COUNTS := [5, 3, 1]

const TURN_SECONDS := 45.0
const WARN_SECONDS := 7.0
const MAX_TIMEOUTS := 4

const ACT_NAMES := ["第一幕 · 村子的求救", "第二幕 · 村外遭遇", "第三幕 · 蘑菇大王"]

var act := 1
var difficulty := 0
var engine: ReversiEngine
var ai: AIPlayer

var player_color := ReversiEngine.WHITE
var enemy_color := ReversiEngine.BLACK
var current_color := ReversiEngine.BLACK
var coins := Catalog.START_COINS
var hints_left := 5
## 同一轮次提示只生效一次：重复点击不扣次数、不改结果
var hint_used_turn := false
var hint_cell_turn := -1
var timeout_count := 0
var turn_time := TURN_SECONDS
var match_over := false
var anim_busy := false
var timer_running := false
var warn_played := false
var focused := true
var moves_played := 0
var extra_turn_next := false
var ui_blocked := false
## 对局纪元：每次开局递增。所有长 await 恢复后都要校验，
## 否则「胜利后立刻重开」「跳过回合动画期间重开」会让旧协程操作新局。
var _match_epoch := 0

## 悔棋 / 广告复活用：玩家落子前的局面快照
var _undo_snapshot: Dictionary = {}
## 金币充值页（纯展示，充值选项无实际效果）
var _recharge_panel: Control = null
var _undo_btn: Button
## 计时器样式缓存（避免每帧 new StyleBoxFlat）
var _timer_style_normal: StyleBoxFlat = null
var _timer_style_warn: StyleBoxFlat = null
var _timer_warning := false

var pending_item := ""
var pending_item_index := -1
var pending_animal := ReversiEngine.UNIT_VILLAGER
var post_place_item := ""

var items: Array[String] = []
var item_qty: Array[int] = []
var animal_types: Array[int] = []
var animal_uses := {}
var ai_items: Array[String] = []
var ai_item_qty: Array[int] = []
var ai_animal_types: Array[int] = []
var ai_animal_uses := {}

var shop_panel: ShopPanel = null
var tutorial_active := false
var tutorial_stage := 0
var tutorial_first_move_done := false
var tutorial_shop_prompted := false
var tutorial_bought := false
var tutorial_swapped := false
var _tutorial_complete_pending := false
var _tutorial_overlay: TutorialOverlay = null
var _tutorial_waiting_move := false

var _rng := RandomNumberGenerator.new()
var _board: BoardView
var _board_holder: CenterContainer
var _progress: MatchProgress
var _coin_label: Label
var _timer_label: Label
var _timer_panel: PanelContainer
var _hint_btn: Button
var _restart_btn: Button
var _shop_btn: Button
var _status_label: Label
var _objective_label: Label
var _tip_label: Label
var _coin_chip: Control
var _board_box: VBoxContainer
var _fx_layer: Control
var _turn_label: Label
var _item_slots: Array[Dictionary] = []
var _animal_slots: Array[Dictionary] = []
var _item_row: HBoxContainer
var _animal_row: HBoxContainer
var _header: HBoxContainer
var _tools: HBoxContainer

# 长按道具/小动物查看效果
var _lp_timer: Timer
var _lp_kind := ""
var _lp_index := -1
var _lp_active := false
var _lp_suppress := false
var _lp_panel: Control = null


func _ready() -> void:
	act = clampi(GameSettings.battle_act, 1, 3)
	difficulty = 0 if act == 1 else clampi(GameSettings.last_difficulty, 0, 2)
	_rng.randomize()
	focused = true
	Audio.play_bgm("game")
	_build_ui()
	_lp_timer = Timer.new()
	_lp_timer.one_shot = true
	_lp_timer.wait_time = 0.45
	_lp_timer.timeout.connect(_on_long_press)
	add_child(_lp_timer)
	UIKit.fade_in(self)
	tutorial_active = (act == 1 and not GameSettings.tutorial_done)
	_start_match()
	if tutorial_active:
		_tutorial_begin()


func _exit_tree() -> void:
	if Audio != null:
		Audio.stop_warn()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			focused = false
		NOTIFICATION_APPLICATION_FOCUS_IN:
			focused = true
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_handle_back()


## ESC 与 Android 返回键统一走这里，避免两条路径行为分叉
func _handle_back() -> void:
	# 充值页打开时，返回键只关闭充值页
	if _recharge_panel != null and is_instance_valid(_recharge_panel):
		_close_recharge()
		return
	# 商店等面板期间不弹「返回菜单」，避免叠加状态
	if ui_blocked or shop_panel != null:
		return
	# 弹窗已经打开时不再叠加新弹窗
	if get_node_or_null("Modal") == null:
		_confirm_leave()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_handle_back()


# ------------------------------------------------------------------ 界面
func _build_ui() -> void:
	UIKit.add_background(self, "res://assets/art/bg_game.png", 0.30)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 15)
	margin.add_theme_constant_override("margin_right", 15)
	margin.add_theme_constant_override("margin_top", 44)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)

	var page := VBoxContainer.new()
	margin.add_child(page)
	var top_spacer := Control.new()
	top_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(top_spacer)
	var col := VBoxContainer.new()
	# 收紧棋盘与上/下 UI 之间的空隙（屏幕边距保持原样）
	col.add_theme_constant_override("separation", 2)
	page.add_child(col)
	var bottom_spacer := Control.new()
	bottom_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(bottom_spacer)

	# 顶部：退出 + 进度条 + 货币
	_header = HBoxContainer.new()
	_header.custom_minimum_size = Vector2(0, 44)
	_header.add_theme_constant_override("separation", 8)
	col.add_child(_header)
	var exit_btn := UIKit.make_icon_button("icon_back", 44)
	exit_btn.pressed.connect(_confirm_leave)
	_header.add_child(exit_btn)
	_progress = MatchProgress.new()
	_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress.custom_minimum_size = Vector2(0, 34)
	_progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header.add_child(_progress)

	var coin_chip := PanelContainer.new()
	_coin_chip = coin_chip
	coin_chip.custom_minimum_size = Vector2(130, 36)
	coin_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin_chip.add_theme_stylebox_override("panel", UIKit.panel_style(Color("#132731"), 14, UIKit.COL_BORDER, 1, false))
	_header.add_child(coin_chip)
	var coin_row := HBoxContainer.new()
	coin_row.add_theme_constant_override("separation", 5)
	coin_row.alignment = BoxContainer.ALIGNMENT_CENTER
	coin_chip.add_child(coin_row)
	var coin_icon := TextureRect.new()
	coin_icon.texture = UIKit.tex("res://assets/art/coin_medal.png")
	coin_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	coin_icon.custom_minimum_size = Vector2(24, 24)
	coin_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin_row.add_child(coin_icon)
	_coin_label = UIKit.make_label("8", 19, UIKit.COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER, true)
	coin_row.add_child(_coin_label)
	# 金币旁的加号：打开金币充值页（纯展示）
	var add_btn := Button.new()
	add_btn.text = "+"
	add_btn.focus_mode = Control.FOCUS_NONE
	add_btn.custom_minimum_size = Vector2(26, 28)
	add_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	add_btn.add_theme_font_size_override("font_size", 20)
	add_btn.add_theme_color_override("font_color", UIKit.COL_ACCENT)
	add_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	add_btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	add_btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	add_btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	add_btn.pressed.connect(_open_recharge)
	coin_row.add_child(add_btn)

	# 工具：提示 / 悔棋 / 倒计时 / 重新开始
	_tools = HBoxContainer.new()
	_tools.custom_minimum_size = Vector2(0, 44)
	_tools.add_theme_constant_override("separation", 8)
	col.add_child(_tools)
	_hint_btn = UIKit.make_button("提示 5", false, 19, "icon_bulb")
	_hint_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_btn.custom_minimum_size = Vector2(0, 44)
	_hint_btn.pressed.connect(_on_hint_pressed)
	_tools.add_child(_hint_btn)
	# 悔棋：点一下询问是否看广告回到我方上一步
	_undo_btn = UIKit.make_button("悔棋", false, 17, "icon_back")
	_undo_btn.custom_minimum_size = Vector2(84, 44)
	_undo_btn.pressed.connect(_confirm_undo)
	_tools.add_child(_undo_btn)
	_timer_panel = PanelContainer.new()
	_timer_panel.custom_minimum_size = Vector2(128, 44)
	_timer_panel.add_theme_stylebox_override("panel", UIKit.panel_style(Color("#12242C"), 14, UIKit.COL_BORDER, 1, false))
	_tools.add_child(_timer_panel)
	var timer_row := HBoxContainer.new()
	timer_row.add_theme_constant_override("separation", 6)
	timer_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_timer_panel.add_child(timer_row)
	var clock := TextureRect.new()
	clock.texture = UIKit.icon("icon_clock")
	clock.custom_minimum_size = Vector2(20, 20)
	clock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	clock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	clock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	clock.modulate = UIKit.COL_MUTED
	timer_row.add_child(clock)
	_timer_label = UIKit.make_label("45", 24, UIKit.COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER, true)
	timer_row.add_child(_timer_label)
	_restart_btn = UIKit.make_icon_button("icon_restart", 44)
	_restart_btn.pressed.connect(_confirm_restart)
	_tools.add_child(_restart_btn)

	# 棋盘 + 状态卡（填补棋盘下方的空白）
	_board_holder = CenterContainer.new()
	_board_holder.custom_minimum_size = Vector2(0, 820)
	_board_holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_child(_board_holder)
	_board_box = VBoxContainer.new()
	_board_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_board_box.add_theme_constant_override("separation", 2)
	_board_holder.add_child(_board_box)
	_board = BoardView.new()
	_board.custom_minimum_size = Vector2(320, 320)
	_board.cell_clicked.connect(_on_cell_clicked)
	_board_box.add_child(_board)
	var status_card := PanelContainer.new()
	status_card.custom_minimum_size = Vector2(0, 96)
	status_card.add_theme_stylebox_override("panel",
		UIKit.panel_style(Color(0.05, 0.08, 0.10, 0.92), 18, UIKit.COL_BORDER, 1, true))
	_board_box.add_child(status_card)
	var status_pad := MarginContainer.new()
	status_pad.add_theme_constant_override("margin_left", 16)
	status_pad.add_theme_constant_override("margin_right", 16)
	status_pad.add_theme_constant_override("margin_top", 10)
	status_pad.add_theme_constant_override("margin_bottom", 10)
	status_card.add_child(status_pad)
	var status_col := VBoxContainer.new()
	status_col.add_theme_constant_override("separation", 4)
	status_pad.add_child(status_col)
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 10)
	status_col.add_child(status_row)
	_status_label = UIKit.make_label("", 18, UIKit.COL_TEXT)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(_status_label)
	_turn_label = UIKit.make_label("", 16, UIKit.COL_ACCENT, HORIZONTAL_ALIGNMENT_RIGHT)
	status_row.add_child(_turn_label)
	_objective_label = UIKit.make_label("", 15, UIKit.COL_MUTED)
	status_col.add_child(_objective_label)
	_tip_label = UIKit.make_label("长按道具 / 小动物可查看效果 · 进入商店会暂停计时", 14, Color(UIKit.COL_MUTED, 0.8))
	status_col.add_child(_tip_label)
	_board_holder.resized.connect(_fit_board)

	# 道具 + 商店（底下是像素道具底座）
	var item_wrap := Control.new()
	item_wrap.custom_minimum_size = Vector2(0, 68)
	col.add_child(item_wrap)
	_add_shelf(item_wrap, 472.0, Color.WHITE)
	_item_row = HBoxContainer.new()
	_item_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_item_row.offset_bottom = 58
	_item_row.add_theme_constant_override("separation", 6)
	item_wrap.add_child(_item_row)
	for i in 3:
		var slot := _make_item_slot(i)
		_item_slots.append(slot)
		_item_row.add_child(slot["button"])
	_shop_btn = UIKit.make_button("商店", false, 16, "icon_shop")
	_shop_btn.custom_minimum_size = Vector2(66, 58)
	_shop_btn.pressed.connect(_open_shop)
	_item_row.add_child(_shop_btn)

	# 小动物（底下是像素小动物底座）
	var animal_wrap := Control.new()
	animal_wrap.custom_minimum_size = Vector2(0, 72)
	col.add_child(animal_wrap)
	_add_shelf(animal_wrap, 472.0, Color(0.86, 1.0, 0.88))
	_animal_row = HBoxContainer.new()
	_animal_row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_animal_row.offset_bottom = 62
	_animal_row.add_theme_constant_override("separation", 6)
	animal_wrap.add_child(_animal_row)
	for i in 3:
		var slot := _make_animal_slot(i)
		_animal_slots.append(slot)
		_animal_row.add_child(slot["button"])

	# 顶部特效层（金币飞行动画）
	_fx_layer = Control.new()
	_fx_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fx_layer)


func _fit_board() -> void:
	if _board == null or _board_holder == null:
		return
	var s := minf(_board_holder.size.x, _board_holder.size.y - 100.0)
	s = maxf(s, 240.0)
	_board.custom_minimum_size = Vector2(s, s)


## 像素底座：铺在道具/小动物栏下方，宽度固定、高度 24，按最近邻显示。
func _add_shelf(parent: Control, width: float, tint: Color) -> void:
	var shelf := TextureRect.new()
	shelf.texture = UIKit.tex(Catalog.ITEM_BASE)
	shelf.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shelf.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shelf.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shelf.modulate = tint
	parent.add_child(shelf)
	shelf.anchor_left = 0.5
	shelf.anchor_right = 0.5
	shelf.anchor_top = 1.0
	shelf.anchor_bottom = 1.0
	shelf.offset_left = -width * 0.5
	shelf.offset_right = width * 0.5
	shelf.offset_top = -24.0
	shelf.offset_bottom = 0.0


func _make_item_slot(index: int) -> Dictionary:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 58)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal", UIKit.panel_style(UIKit.COL_PANEL, 14, UIKit.COL_BORDER, 1, true))
	b.add_theme_stylebox_override("hover", UIKit.panel_style(UIKit.COL_PANEL_HI, 14, UIKit.COL_TEAL, 1, true))
	b.add_theme_stylebox_override("pressed", UIKit.panel_style(UIKit.COL_PANEL.darkened(0.08), 14, UIKit.COL_BORDER, 1, false))
	b.add_theme_stylebox_override("disabled", UIKit.panel_style(UIKit.COL_PANEL.darkened(0.06), 14,
		UIKit.COL_BORDER.darkened(0.25), 1, false))
	b.pressed.connect(func() -> void: _on_item_pressed(index))
	b.button_down.connect(func() -> void: _on_slot_down("item", index))
	b.button_up.connect(_on_slot_up)
	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 7)
	pad.add_theme_constant_override("margin_right", 5)
	b.add_child(pad)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	pad.add_child(row)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(28, 28)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(icon)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)
	var name_label := UIKit.make_label("—", 15, UIKit.COL_TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(name_label)
	var qty_label := UIKit.make_label("", 12, UIKit.COL_MUTED)
	qty_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(qty_label)
	return {"button": b, "icon": icon, "name": name_label, "qty": qty_label}


func _make_animal_slot(index: int) -> Dictionary:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 62)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal", UIKit.panel_style(UIKit.COL_PANEL, 14, UIKit.COL_BORDER, 1, true))
	b.add_theme_stylebox_override("hover", UIKit.panel_style(UIKit.COL_PANEL_HI, 14, UIKit.COL_TEAL, 1, true))
	b.add_theme_stylebox_override("pressed", UIKit.panel_style(UIKit.COL_PANEL.darkened(0.08), 14, UIKit.COL_BORDER, 1, false))
	b.add_theme_stylebox_override("disabled", UIKit.panel_style(UIKit.COL_PANEL.darkened(0.06), 14,
		UIKit.COL_BORDER.darkened(0.25), 1, false))
	b.add_theme_stylebox_override("hover_pressed", UIKit.panel_style(UIKit.COL_PANEL_HI, 14, UIKit.COL_TEAL, 1, true))
	b.pressed.connect(func() -> void: _on_animal_pressed(index))
	b.button_down.connect(func() -> void: _on_slot_down("animal", index))
	b.button_up.connect(_on_slot_up)
	var pad := MarginContainer.new()
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 7)
	pad.add_theme_constant_override("margin_right", 5)
	b.add_child(pad)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	pad.add_child(row)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(28, 28)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(icon)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info)
	var name_label := UIKit.make_label("—", 15, UIKit.COL_TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(name_label)
	var uses_label := UIKit.make_label("", 12, UIKit.COL_MUTED)
	uses_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(uses_label)
	return {"button": b, "icon": icon, "name": name_label, "uses": uses_label}


# ------------------------------------------------------------------ 开局
func _start_match() -> void:
	_match_epoch += 1
	# 任何新对局都必须作废旧快照，否则可以把上一局棋盘恢复进新局，
	# 并回滚 total_cleansed 等持久化统计。
	_undo_snapshot = {}
	difficulty = 0 if act == 1 else clampi(GameSettings.last_difficulty, 0, 2)
	var size: int = BOARD_SIZES[difficulty]
	engine = ReversiEngine.new()
	engine.setup(size)
	engine.setup_special_cells(FIXED_CELLS[difficulty], TURBULENT_CELLS[difficulty], _rng)
	player_color = ReversiEngine.WHITE
	enemy_color = ReversiEngine.BLACK
	current_color = ReversiEngine.BLACK
	ai = AIPlayer.new()
	ai.setup(difficulty, _rng.randi())
	coins = Catalog.START_COINS
	hints_left = HINT_COUNTS[difficulty]
	hint_used_turn = false
	hint_cell_turn = -1
	timeout_count = 0
	turn_time = TURN_SECONDS
	match_over = false
	anim_busy = false
	ui_blocked = false
	moves_played = 0
	extra_turn_next = false
	warn_played = false
	timer_running = false
	if Audio != null:
		Audio.stop_warn()
	pending_item = ""
	pending_item_index = -1
	pending_animal = ReversiEngine.UNIT_VILLAGER
	post_place_item = ""
	_draw_items()
	_draw_animals()
	_draw_ai_loadout()
	_board.set_engine(engine, player_color)
	_board.interactive = true
	_board.set_legal(PackedInt32Array())
	_board.clear_hint()
	_board.clear_target()
	_fit_board()
	_refresh_ui()
	_set_status("%s · 侵蚀先手，部署单位净化它" % ACT_NAMES[clampi(act - 1, 0, 2)])
	await _wait(0.6)
	_begin_turn()


func _draw_items() -> void:
	items = Catalog.random_item_types(_rng, 3)
	item_qty = [0, 0, 0]


func _draw_animals() -> void:
	var pool: Array[int] = Catalog.ANIMAL_ORDER.duplicate()
	for i in range(pool.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp := pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	animal_types = [pool[0], pool[1], pool[2]]
	animal_uses = {}
	for unit in animal_types:
		animal_uses[unit] = 1


func _draw_ai_loadout() -> void:
	ai_items = []
	ai_item_qty = []
	ai_animal_types = []
	ai_animal_uses = {}
	if difficulty == 0:
		return
	if difficulty == 1:
		ai_items = ["shield"]
		ai_item_qty = [1]
		ai_animal_types = [Catalog.ANIMAL_ORDER[_rng.randi_range(0, Catalog.ANIMAL_ORDER.size() - 1)]]
		ai_animal_uses = {ai_animal_types[0]: 1}
	else:
		var low := ["hammer", "vane", "shield"]
		ai_items = [low[_rng.randi_range(0, 2)], "rock" if _rng.randf() < 0.5 else "bomb"]
		ai_item_qty = [1, 1]
		var pool: Array[int] = Catalog.ANIMAL_ORDER.duplicate()
		for i in range(pool.size() - 1, 0, -1):
			var j := _rng.randi_range(0, i)
			var tmp := pool[i]
			pool[i] = pool[j]
			pool[j] = tmp
		ai_animal_types = [pool[0], pool[1]]
		ai_animal_uses = {pool[0]: 2, pool[1]: 2}


# ------------------------------------------------------------------ 回合流程
func _begin_turn() -> void:
	if match_over:
		return
	var epoch := _match_epoch

	# 阶段①：回合开始（道具保护 → 小动物 → 乱流格）
	var events := engine.turn_start_effects(current_color)
	if not events.is_empty():
		var flips := PackedInt32Array()
		var shields := PackedInt32Array()
		for e in events:
			if e["type"] == "flip":
				flips.append(e["cell"])
			elif e["type"] == "shield":
				shields.append(e["cell"])
		if not flips.is_empty():
			_board.animate_flips(flips, 0.05)
			Audio.play_sfx("flip")
		for s in shields:
			_board.animate_shield_break(s)
		await _wait(0.35 + flips.size() * 0.05)
		if not _epoch_alive(epoch):
			return
		_refresh_ui()
		if match_over:
			return

	if not engine.has_move(current_color):
		if not engine.has_move(ReversiEngine.opponent(current_color)):
			_finish_by_count()
			return
		_set_status("%s无处部署，跳过回合" % ("我方" if current_color == player_color else "侵蚀"))
		Audio.play_sfx("tick")
		await _wait(0.7)
		if not _epoch_alive(epoch):
			return
		if match_over:
			return
		engine.advance_turn()
		current_color = ReversiEngine.opponent(current_color)
		_begin_turn()
		return

	_board.set_legal(engine.legal_moves(current_color))
	_refresh_ui()

	if current_color == player_color:
		hint_used_turn = false
		hint_cell_turn = -1
		_board.clear_hint()
		_set_status("轮到我方 · 点击金色光圈部署单位")
		_board.interactive = true
		_start_timer()
		if tutorial_active and tutorial_stage >= 5 and not tutorial_first_move_done:
			_tutorial_waiting_move = true
			_tutorial_show_board_hint("点击金色光圈，部署你的第一个村民。")
	else:
		_stop_timer()
		_board.interactive = false
		_ai_turn()


func _start_timer() -> void:
	turn_time = TURN_SECONDS
	warn_played = false
	timer_running = true
	_update_timer_ui()


func _stop_timer() -> void:
	timer_running = false
	if Audio != null:
		Audio.stop_warn()


func _update_timer_ui() -> void:
	if _timer_label == null:
		return
	var secs := int(ceil(maxf(turn_time, 0.0)))
	_timer_label.text = str(secs)
	var warning := secs <= int(WARN_SECONDS) and timer_running
	# 样式只创建一次并复用：原实现每帧新建 StyleBoxFlat，移动端持续 GC 抖动
	if _timer_style_normal == null:
		_timer_style_normal = UIKit.panel_style(Color("#12242C"), 14, UIKit.COL_BORDER, 1, false)
		_timer_style_warn = UIKit.panel_style(Color("#3A1B1B"), 14, UIKit.COL_DANGER, 2, false)
	if _timer_warning != warning:
		_timer_warning = warning
		if warning:
			_timer_label.add_theme_color_override("font_color", UIKit.COL_DANGER)
			_timer_label.add_theme_font_size_override("font_size", 28)
			_timer_panel.add_theme_stylebox_override("panel", _timer_style_warn)
		else:
			_timer_label.add_theme_color_override("font_color", UIKit.COL_TEXT)
			_timer_label.add_theme_font_size_override("font_size", 24)
			_timer_panel.add_theme_stylebox_override("panel", _timer_style_normal)


func _process(delta: float) -> void:
	if not timer_running or match_over or not focused or ui_blocked:
		return
	if _tutorial_overlay != null and is_instance_valid(_tutorial_overlay):
		return
	if current_color != player_color or anim_busy:
		return
	if get_node_or_null("Modal") != null:
		return
	turn_time -= delta
	if turn_time <= WARN_SECONDS and not warn_played:
		warn_played = true
		Audio.play_sfx("warn")
	_update_timer_ui()
	if turn_time <= 0.0:
		timer_running = false
		_on_timeout()


func _on_timeout() -> void:
	if match_over or current_color != player_color or anim_busy:
		return
	timeout_count += 1
	if timeout_count >= MAX_TIMEOUTS:
		_finish_match(false, "思考超时达到 %d 次，本局判负" % MAX_TIMEOUTS)
		return
	UIKit.show_toast(self, "时间到！自动部署（%d/%d）" % [timeout_count, MAX_TIMEOUTS - 1], 1.4)
	var auto := AIPlayer.new()
	auto.setup(mini(difficulty + 1, 2), _rng.randi())
	var cell := auto.choose_move(engine, player_color)
	if cell < 0:
		_begin_turn()
		return
	_do_move(cell, player_color, ReversiEngine.UNIT_VILLAGER, false)


# ------------------------------------------------------------------ 输入：落子
func _on_cell_clicked(cell: int) -> void:
	if match_over or anim_busy or ui_blocked:
		return
	if current_color != player_color:
		return
	if shop_panel != null:
		return
	if pending_item != "":
		_on_item_target(cell)
		return
	if _is_wolf_cover_target(cell):
		_do_move(cell, player_color, ReversiEngine.UNIT_WOLF, true)
		return
	if not _board.legal.has(cell):
		Audio.play_sfx("tick")
		_board.animate_shield_break(cell)
		_set_status("只能部署在金色光圈提示的格子上")
		return
	_do_move(cell, player_color, pending_animal, false)


func _is_wolf_cover_target(cell: int) -> bool:
	if pending_animal != ReversiEngine.UNIT_WOLF:
		return false
	if int(animal_uses.get(ReversiEngine.UNIT_WOLF, 0)) <= 0:
		return false
	if engine.cells[cell] != player_color or engine.units[cell] != ReversiEngine.UNIT_WOLF:
		return false
	# 引擎已拒绝零转化的空覆盖，UI 也要保持一致，不要白点一次浪费回合
	return not engine.flips_for_cover(cell, player_color).is_empty()


func _do_move(cell: int, color: int, unit_type: int, cover: bool) -> void:
	if match_over:
		return
	_capture_snapshot(color)
	# 绒尾灵鼬：先直接变成敌方单位，再给我方一个额外回合
	if unit_type == ReversiEngine.UNIT_FOX and not cover:
		_do_fox_move(cell, color)
		return
	anim_busy = true
	_stop_timer()
	_board.clear_hint()
	_board.clear_target()
	_board.set_legal(PackedInt32Array())

	var result := engine.place_unit(cell, color, unit_type, cover)
	if not result["ok"]:
		anim_busy = false
		_begin_turn()
		return
	moves_played += 1
	_board.mark_last(cell)
	_board.animate_place(cell, false)
	GameSettings.vibrate(14)
	Audio.play_sfx("place")
	await _wait(0.16)

	# 消耗小动物次数
	if unit_type != ReversiEngine.UNIT_VILLAGER:
		if color == player_color:
			animal_uses[unit_type] = maxi(0, int(animal_uses.get(unit_type, 0)) - 1)
			pending_animal = ReversiEngine.UNIT_VILLAGER
		else:
			ai_animal_uses[unit_type] = maxi(0, int(ai_animal_uses.get(unit_type, 0)) - 1)

	# 部署后立刻挂道具（先点道具再落子）
	if post_place_item != "" and color == player_color:
		var item := post_place_item
		post_place_item = ""
		_apply_item(item, cell, true)

	var flips: PackedInt32Array = result["flips"]
	_board.animate_flips(flips)
	if not flips.is_empty():
		Audio.play_sfx("flip")
	for s in result["shields"]:
		_board.animate_shield_break(s)
	await _wait(0.26 + flips.size() * 0.035)

	var changed := flips.duplicate()
	var gained := flips.size()

	# 狗：随机转化一个相邻敌方单位
	if unit_type == ReversiEngine.UNIT_DOG:
		var dog_cell := engine.dog_convert(cell, _rng)
		if dog_cell >= 0:
			_board.animate_flips(PackedInt32Array([dog_cell]), 0.0)
			Audio.play_sfx("flip")
			changed.append(dog_cell)
			if color == player_color:
				gained += 1
			await _wait(0.45)

	# 狐狸：自身转化为敌方单位，换取额外回合
	var fox_used := false
	if unit_type == ReversiEngine.UNIT_FOX:
		fox_used = engine.self_convert(cell)
		if fox_used:
			_board.animate_flips(PackedInt32Array([cell]), 0.0)
			Audio.play_sfx("special")
			changed.append(cell)
			await _wait(0.5)
	# 阶段③：墙头草
	var vanes := engine.vane_events(changed)
	if not vanes.is_empty():
		var vcells := PackedInt32Array()
		for e in vanes:
			vcells.append(e["cell"])
			if color == player_color and int(e.get("to", 0)) == player_color:
				gained += 1
		_board.animate_flips(vcells, 0.05)
		Audio.play_sfx("flip")
		await _wait(0.3 + vcells.size() * 0.05)

	# 货币：每转化一个敌方单位 +1
	if color == player_color and gained > 0:
		coins += gained
		GameSettings.total_cleansed += gained
		var coin_cells: Array[int] = []
		for c in changed:
			if engine.cells[c] == player_color:
				coin_cells.append(c)
		_fly_coins(coin_cells, gained, cell)
		_set_status("净化了 %d 个单位，净化之气 +%d" % [gained, gained])
		if tutorial_active:
			_check_tutorial_coin()
	extra_turn_next = fox_used

	_refresh_ui()
	anim_busy = false
	# 第三关 Boss：玩家本轮转化 ≤4 时，行动结束长出一朵蘑菇
	if color == player_color and act == 3 and not match_over:
		anim_busy = true
		await _boss_mushroom_step(gained)
		anim_busy = false
	if tutorial_active and color == player_color and not tutorial_first_move_done:
		_tutorial_after_first_move()
	else:
		_check_end_or_next()


## 绒尾灵鼬：不执行我方夹子转化，直接以敌方单位落子，然后获得额外回合。
func _do_fox_move(cell: int, color: int) -> void:
	# 快照已由 _do_move 在派发前抓取，这里不要重复抓
	anim_busy = true
	_stop_timer()
	_board.clear_hint()
	_board.clear_target()
	_board.set_legal(PackedInt32Array())
	var result := engine.place_fox(cell, color)
	if not result["ok"]:
		anim_busy = false
		_begin_turn()
		return
	moves_played += 1
	# 灵鼬分支无法挂「先点道具再落子」的道具，必须明确告知，不能静默吞掉
	if post_place_item != "" and color == player_color:
		UIKit.show_toast(self, "绒尾灵鼬的额外回合不能附加道具", 1.6)
	post_place_item = ""
	_board.mark_last(cell)
	_board.animate_place(cell, true)
	GameSettings.vibrate(14)
	Audio.play_sfx("special")
	if color == player_color:
		animal_uses[ReversiEngine.UNIT_FOX] = maxi(0, int(animal_uses.get(ReversiEngine.UNIT_FOX, 0)) - 1)
		pending_animal = ReversiEngine.UNIT_VILLAGER
		_set_status("绒尾灵鼬变成了侵蚀单位，你获得一个额外回合")
	else:
		ai_animal_uses[ReversiEngine.UNIT_FOX] = maxi(0, int(ai_animal_uses.get(ReversiEngine.UNIT_FOX, 0)) - 1)
	await _wait(0.55)
	extra_turn_next = true
	_refresh_ui()
	anim_busy = false
	if color == player_color and act == 3 and not match_over:
		anim_busy = true
		await _boss_mushroom_step(0)
		anim_busy = false
	# 教程首手若是灵鼬，也要走首手后的教学分支，否则教程会延迟一手
	if tutorial_active and color == player_color and not tutorial_first_move_done:
		_tutorial_after_first_move()
	else:
		_check_end_or_next()


## 蘑菇大王：玩家行动结束时，若本轮转化 ≤4，随机长出一朵蘑菇；
## 蘑菇 ≥5 时全部变成侵蚀村民。
func _boss_mushroom_step(gained: int) -> void:
	if act != 3 or engine == null or match_over:
		return
	if gained > 4:
		return
	var empties: Array[int] = []
	for i in engine.cells.size():
		if engine.cells[i] == ReversiEngine.EMPTY and engine.mushrooms[i] == 0:
			empties.append(i)
	if empties.is_empty():
		return
	var cell := empties[_rng.randi_range(0, empties.size() - 1)]
	engine.add_mushroom(cell)
	_board.animate_place(cell, true)
	Audio.play_sfx("special")
	_set_status("蘑菇大王长出了一朵蘑菇（%d/5）" % engine.mushroom_count())
	_refresh_ui()
	await _wait(0.55)
	if engine.mushroom_count() >= 5:
		var cells := engine.convert_mushrooms(enemy_color)
		_board.animate_flips(cells, 0.06)
		Audio.play_sfx("flip")
		_set_status("五朵蘑菇全部变成了侵蚀村民！")
		_refresh_ui()
		await _wait(0.75)


func _check_end_or_next() -> void:
	if engine.legal_moves(player_color).is_empty() and engine.legal_moves(enemy_color).is_empty():
		_finish_by_count()
		return
	if extra_turn_next:
		extra_turn_next = false
		engine.advance_turn()
		_begin_turn()
		return
	engine.advance_turn()
	current_color = ReversiEngine.opponent(current_color)
	_begin_turn()


# ------------------------------------------------------------------ AI
func _ai_turn() -> void:
	if match_over:
		return
	var epoch := _match_epoch
	_set_status("侵蚀正在部署…")
	await _wait(0.35 + _rng.randf() * 0.4)
	if not _epoch_alive(epoch):
		return
	if match_over:
		return
	# 道具
	if not ai_items.is_empty():
		var usable: Array[String] = []
		for i in ai_items.size():
			if int(ai_item_qty[i]) > 0:
				usable.append(ai_items[i])
		if not usable.is_empty():
			var action := ai.choose_item_action(engine, enemy_color, usable, [false, false])
			if not action.is_empty():
				var item: String = action["item"]
				var idx := ai_items.find(item)
				if idx >= 0 and int(ai_item_qty[idx]) > 0:
					await _ai_use_item(item, int(action["cell"]), idx)
					if match_over:
						return
	# 小动物 / 落子
	var unit_info: Dictionary = {}
	if not ai_animal_uses.is_empty():
		unit_info = ai.choose_unit(engine, enemy_color, ai_animal_uses)
	var cell := -1
	var unit_type := ReversiEngine.UNIT_VILLAGER
	var cover := false
	if not unit_info.is_empty():
		cell = int(unit_info.get("cell", -1))
		unit_type = int(unit_info.get("unit", ReversiEngine.UNIT_VILLAGER))
		cover = bool(unit_info.get("cover", false))
	if cell < 0:
		cell = ai.choose_move(engine, enemy_color)
		unit_type = ReversiEngine.UNIT_VILLAGER
		cover = false
	if cell < 0:
		engine.advance_turn()
		current_color = player_color
		_begin_turn()
		return
	_do_move(cell, enemy_color, unit_type, cover)


func _ai_use_item(item: String, cell: int, idx: int) -> void:
	if item == "" or cell < 0:
		return
	var before := {}
	var units_before := {}
	for c in engine.neighbors(cell):
		if engine.cells[c] != ReversiEngine.EMPTY:
			before[c] = engine.cells[c]
		units_before[c] = engine.units[c]
	if engine.cells[cell] != ReversiEngine.EMPTY:
		before[cell] = engine.cells[cell]
	units_before[cell] = engine.units[cell]
	var res := engine.apply_item(item, cell, enemy_color)
	if not res["ok"]:
		return
	ai_item_qty[idx] = maxi(0, int(ai_item_qty[idx]) - 1)
	UIKit.show_toast(self, "侵蚀使用了「%s」" % Catalog.item_name(item), 1.5)
	if item == "bomb":
		Audio.play_sfx("bomb")
	elif item == "hammer":
		Audio.play_sfx("crush")
	else:
		Audio.play_sfx("item")
	var destroyed: PackedInt32Array = res["destroyed"]
	if not destroyed.is_empty():
		_board.animate_destroy(destroyed, enemy_color, units_before, before)
	await _wait(0.5)
	_refresh_ui()


# ------------------------------------------------------------------ 玩家：提示 / 道具 / 小动物
func _on_hint_pressed() -> void:
	if match_over or anim_busy or ui_blocked:
		return
	if current_color != player_color:
		UIKit.show_toast(self, "现在不是你的回合", 1.2)
		return
	if hint_used_turn:
		if hint_cell_turn >= 0:
			_board.set_hint(hint_cell_turn)
		_set_status("本轮提示已生效，结果不会改变")
		return
	if hints_left <= 0:
		UIKit.show_toast(self, "本局提示次数已用完", 1.4)
		return
	var helper := AIPlayer.new()
	helper.setup(mini(difficulty + 1, 2), _rng.randi())
	var cell := helper.choose_move(engine, player_color)
	if cell < 0:
		UIKit.show_toast(self, "当前没有可部署的位置", 1.4)
		return
	hints_left -= 1
	hint_used_turn = true
	hint_cell_turn = cell
	_board.set_hint(cell)
	Audio.play_sfx("hint")
	_set_status("提示：深黑色光圈就是建议落点")
	_refresh_ui()




# ------------------------------------------------------------------ 长按查看效果
func _on_slot_down(kind: String, index: int) -> void:
	if match_over:
		return
	_lp_suppress = false
	_lp_kind = kind
	_lp_index = index
	_lp_timer.start()


func _on_slot_up() -> void:
	_lp_timer.stop()
	if _lp_active:
		_lp_active = false
		_hide_long_tip()


func _on_long_press() -> void:
	if match_over or _lp_kind == "" or _lp_index < 0:
		return
	var text := ""
	if _lp_kind == "item" and _lp_index < items.size():
		text = Catalog.item_desc(items[_lp_index])
	elif _lp_kind == "animal" and _lp_index < animal_types.size():
		text = Catalog.animal_desc(animal_types[_lp_index])
	if text.is_empty():
		return
	_lp_active = true
	_lp_suppress = true
	_show_long_tip(text, _lp_index, _lp_kind)


func _show_long_tip(text: String, index: int, kind: String) -> void:
	_hide_long_tip()
	var slots: Array[Dictionary] = _item_slots if kind == "item" else _animal_slots
	if index < 0 or index >= slots.size():
		return
	var button: Button = slots[index]["button"]
	var btn_rect := button.get_global_rect()
	var root_origin := get_global_rect().position
	var local_center := btn_rect.get_center() - root_origin
	var local_top := btn_rect.position.y - root_origin.y
	var panel_w := 330.0
	var x := clampf(local_center.x - panel_w * 0.5, 8.0, size.x - panel_w - 8.0)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size = Vector2(panel_w, 0)
	panel.add_theme_stylebox_override("panel",
		UIKit.panel_style(Color(0.05, 0.08, 0.10, 0.96), 16, UIKit.COL_BORDER, 1, true))
	holder.add_child(panel)
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 16)
	pad.add_theme_constant_override("margin_right", 16)
	pad.add_theme_constant_override("margin_top", 12)
	pad.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(pad)
	var label := RichTextLabel.new()
	label.bbcode_enabled = false
	label.fit_content = true
	label.scroll_active = false
	label.custom_minimum_size = Vector2(panel_w - 32.0, 0)
	label.add_theme_font_override("normal_font", UIKit.font_regular())
	label.add_theme_font_size_override("normal_font_size", 18)
	label.add_theme_color_override("default_color", UIKit.COL_TEXT)
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(label)
	var h := panel.get_combined_minimum_size().y
	holder.position = Vector2(x, local_top - h - 18.0)
	var tail := TipTail.new()
	tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tail.size = Vector2(28, 14)
	tail.position = Vector2(clampf(local_center.x - x - 14.0, 12.0, panel_w - 40.0), h - 1.0)
	holder.add_child(tail)
	_lp_panel = holder


func _hide_long_tip() -> void:
	if _lp_panel != null and is_instance_valid(_lp_panel):
		_lp_panel.queue_free()
	_lp_panel = null

func _on_animal_pressed(index: int) -> void:
	if _lp_suppress:
		_lp_suppress = false
		return
	if match_over or anim_busy or ui_blocked:
		return
	if current_color != player_color:
		UIKit.show_toast(self, "现在不是你的回合", 1.2)
		return
	if index < 0 or index >= animal_types.size():
		return
	var unit := animal_types[index]
	if int(animal_uses.get(unit, 0)) <= 0:
		UIKit.show_toast(self, "「%s」已经用完了，去商店购买" % Catalog.animal_name(unit), 1.4)
		return
	pending_animal = ReversiEngine.UNIT_VILLAGER if pending_animal == unit else unit
	_refresh_ui()
	if pending_animal == ReversiEngine.UNIT_VILLAGER:
		_set_status("下一手部署村民")
	else:
		_set_status("下一手部署「%s」" % Catalog.animal_name(pending_animal))


func _on_item_pressed(index: int) -> void:
	if _lp_suppress:
		_lp_suppress = false
		return
	if match_over or anim_busy or ui_blocked:
		return
	if current_color != player_color:
		UIKit.show_toast(self, "现在不是你的回合", 1.2)
		return
	if pending_item != "":
		pending_item = ""
		pending_item_index = -1
		_board.clear_target()
		_set_status("已取消道具")
		return
	if index < 0 or index >= items.size():
		return
	if int(item_qty[index]) <= 0:
		UIKit.show_toast(self, "「%s」还没购买，先去商店" % Catalog.item_name(items[index]), 1.5)
		return
	pending_item = items[index]
	pending_item_index = index
	_board.set_target(pending_item, _item_targets(pending_item))
	_set_status("点击目标使用「%s」（再点一次道具取消）" % Catalog.item_name(pending_item))


func _on_item_target(cell: int) -> void:
	if pending_item == "":
		return
	var item := pending_item
	# 高亮与点击共用同一套合法性判定，杜绝「高亮了却点不了 / 没高亮却能点」
	if not _item_target_ok(item, cell):
		Audio.play_sfx("tick")
		UIKit.show_toast(self, "这个位置不是合法目标", 1.2)
		return
	if Catalog.item_target(item) == "unit" and engine.cells[cell] == ReversiEngine.EMPTY:
		# 先点道具再落子：部署后把效果挂在刚部署的单位上
		post_place_item = item
		pending_item = ""
		pending_item_index = -1
		_board.clear_target()
		_do_move(cell, player_color, pending_animal, false)
		return
	# 直接作用在已有单位 / 棋盘格上；引擎拒绝时保留道具选择
	if not _apply_item(item, cell, true):
		return
	pending_item = ""
	pending_item_index = -1
	_board.clear_target()
	_after_item_use()
	UIKit.show_toast(self, "这个位置不是合法目标", 1.2)


func _after_item_use() -> void:
	_board.set_legal(engine.legal_moves(player_color))
	_refresh_ui()
	if engine.legal_moves(player_color).is_empty():
		if engine.legal_moves(enemy_color).is_empty():
			_finish_by_count()
			return
		engine.advance_turn()
		current_color = enemy_color
		_begin_turn()
		return
	_set_status("道具已生效，继续部署")


func _apply_item(item: String, cell: int, consume: bool) -> bool:
	# 事前快照必须在 engine.apply_item 修改棋盘之前构造，
	# 否则被炸格读到 EMPTY、特殊单位退化成村民，动画历史数据错误。
	var before_cells := {}
	var before_units := {}
	for c in engine.neighbors(cell):
		before_cells[c] = engine.cells[c]
		before_units[c] = engine.units[c]
	before_cells[cell] = engine.cells[cell]
	before_units[cell] = engine.units[cell]

	var res := engine.apply_item(item, cell, player_color)
	if not res["ok"]:
		UIKit.show_toast(self, "道具使用失败", 1.2)
		return false
	if consume:
		var idx := items.find(item)
		if idx >= 0:
			item_qty[idx] = maxi(0, int(item_qty[idx]) - 1)
	if item == "bomb":
		Audio.play_sfx("bomb")
	elif item == "hammer":
		Audio.play_sfx("crush")
	else:
		Audio.play_sfx("item")
	var destroyed: PackedInt32Array = res["destroyed"]
	if not destroyed.is_empty():
		_board.animate_destroy(destroyed, player_color, before_units, before_cells)
	var flagged := int(res["flagged"])
	if flagged >= 0:
		_board.animate_shield_break(flagged)
	return true


## 道具目标合法性：高亮与点击共用这一处判定
func _item_target_ok(item: String, cell: int) -> bool:
	if engine == null or cell < 0 or cell >= engine.cells.size():
		return false
	if Catalog.item_target(item) == "board":
		if item == "bomb":
			return true
		# 非炸弹的棋盘道具必须有单位或蘑菇作为目标
		return engine.cells[cell] != ReversiEngine.EMPTY or engine.mushrooms[cell] != 0
	if engine.cells[cell] == ReversiEngine.EMPTY:
		# 单位类道具可“先点道具再落子”：只有合法空点才算目标
		return not engine.flips_for(cell, player_color).is_empty()
	if engine.cells[cell] != player_color:
		return false
	if engine.cell_kind[cell] == ReversiEngine.CELL_FIXED and item != "vane":
		return false
	if item == "shield" and (engine.flags[cell] & ReversiEngine.FLAG_SHIELD) != 0:
		return false
	if item == "rock" and (engine.flags[cell] & ReversiEngine.FLAG_ROCK) != 0:
		return false
	if item == "vane" and (engine.flags[cell] & ReversiEngine.FLAG_VANE) != 0:
		return false
	return true


func _item_targets(item: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in engine.cells.size():
		if _item_target_ok(item, i):
			out.append(i)
	return out


# ------------------------------------------------------------------ 商店
func _open_shop() -> void:
	if match_over or ui_blocked:
		return
	if anim_busy:
		UIKit.show_toast(self, "等部署动画结束再进商店", 1.4)
		return
	if current_color != player_color:
		UIKit.show_toast(self, "现在不是你的回合", 1.2)
		return
	if shop_panel != null:
		return
	ui_blocked = true
	_stop_timer()
	shop_panel = ShopPanel.new()
	shop_panel.setup(self)
	shop_panel.closed.connect(_on_shop_closed)
	add_child(shop_panel)
	if tutorial_active:
		_show_shop_banner()


func _on_shop_closed() -> void:
	shop_panel = null
	ui_blocked = false
	if current_color == player_color and not match_over:
		# 商店只暂停计时，出来以后接着走，不重置回 45 秒
		if turn_time <= WARN_SECONDS:
			warn_played = false
		timer_running = true
		_update_timer_ui()
	_refresh_ui()
	if _tutorial_complete_pending:
		_tutorial_complete_pending = false
		_show_tutorial_complete()


func _show_shop_banner() -> void:
	UIKit.show_toast(self, "新手教程：购买一件道具、并替换一种小动物", 3.0)


func buy_item(slot: int, qty: int) -> bool:
	var id: String = items[slot]
	var cost := Catalog.item_price(id) * qty
	if coins < cost:
		return false
	coins -= cost
	item_qty[slot] = int(item_qty[slot]) + qty
	if tutorial_active:
		tutorial_bought = true
		_check_tutorial_shop()
	_refresh_ui()
	return true


func buy_animal(unit: int, qty: int) -> bool:
	var cost := Catalog.animal_price(unit) * qty
	if cost <= 0:
		return false
	if coins < cost:
		return false
	coins -= cost
	animal_uses[unit] = int(animal_uses.get(unit, 0)) + qty
	if tutorial_active:
		tutorial_bought = true
		_check_tutorial_shop()
	_refresh_ui()
	return true


func swap_item(slot: int, new_type: String) -> bool:
	if coins < Catalog.SWAP_ITEM_COST:
		return false
	coins -= Catalog.SWAP_ITEM_COST
	items[slot] = new_type
	item_qty[slot] = 0
	if tutorial_active:
		tutorial_swapped = true
		_check_tutorial_shop()
	_refresh_ui()
	return true


func swap_animal(slot: int, unit: int) -> bool:
	if coins < Catalog.SWAP_ANIMAL_COST:
		return false
	coins -= Catalog.SWAP_ANIMAL_COST
	animal_types[slot] = unit
	animal_uses[unit] = 0
	if tutorial_active:
		tutorial_swapped = true
		_check_tutorial_shop()
	_refresh_ui()
	return true


# ------------------------------------------------------------------ 教学
func _tutorial_begin() -> void:
	tutorial_stage = 0
	await _wait(0.5)
	_tutorial_step_0()


func _tutorial_overlay_show(rect: Rect2, text: String, show_button: bool = true,
		button_text: String = "知道了", on_next: Callable = Callable()) -> void:
	if _tutorial_overlay != null and is_instance_valid(_tutorial_overlay):
		_tutorial_overlay.queue_free()
	_tutorial_overlay = TutorialOverlay.new()
	_tutorial_overlay.setup(rect, text, show_button, button_text, on_next)
	add_child(_tutorial_overlay)


func _tutorial_step_0() -> void:
	tutorial_stage = 0
	_tutorial_overlay_show(_board.get_global_rect(),
		"这是棋盘。你和侵蚀轮流在金色光圈处部署单位，把对方夹住的单位转化成自己人。",
		true, "下一步", _tutorial_step_1)


func _tutorial_step_1() -> void:
	tutorial_stage = 1
	_tutorial_overlay_show(_hint_btn.get_global_rect(),
		"提示：每局有限次数，会调用高一级的 AI 给你一个建议落点。",
		true, "下一步", _tutorial_step_2)


func _tutorial_step_2() -> void:
	tutorial_stage = 2
	_tutorial_overlay_show(_timer_panel.get_global_rect(),
		"倒计时：每回合 45 秒。剩 7 秒时数字会变红并响提示音，超时会自动帮你落子。",
		true, "下一步", _tutorial_step_3)


func _tutorial_step_3() -> void:
	tutorial_stage = 3
	_tutorial_overlay_show(_item_row.get_global_rect(),
		"道具：有特殊效果。先在商店购买，再点道具、点目标使用。",
		true, "下一步", _tutorial_step_4)


func _tutorial_step_4() -> void:
	tutorial_stage = 4
	_tutorial_overlay_show(_animal_row.get_global_rect(),
		"小动物：各有绝技。点图标选中，再在光圈落子就会部署成小动物；再点一次取消。",
		true, "下一步", _tutorial_step_5)


func _tutorial_step_5() -> void:
	tutorial_stage = 5
	_tutorial_waiting_move = true
	_tutorial_show_board_hint("试着部署第一个村民：点击任意金色光圈。")


func _tutorial_show_board_hint(text: String) -> void:
	if _tutorial_overlay != null and is_instance_valid(_tutorial_overlay):
		_tutorial_overlay.queue_free()
	_tutorial_overlay = TutorialOverlay.new()
	_tutorial_overlay.setup(_board.get_global_rect(), text, false, "", Callable(), true)
	add_child(_tutorial_overlay)


func _tutorial_after_first_move() -> void:
	tutorial_first_move_done = true
	tutorial_stage = 6
	# 0.4 秒弹窗窗口内锁住棋盘，避免二次落子导致 _check_end_or_next 双触发
	anim_busy = true
	if _tutorial_overlay != null and is_instance_valid(_tutorial_overlay):
		_tutorial_overlay.queue_free()
	var epoch := _match_epoch
	await _wait(0.4)
	# 只判断局次与阶段：tutorial_first_move_done 在本函数开头已置 true，不能拿它当守卫。
	if not _epoch_alive(epoch) or tutorial_stage != 6:
		anim_busy = false
		return
	UIKit.show_modal(self, "村民得救了！",
		"被夹住的侵蚀单位已经转化回我方。\n继续这样部署，就能净化整片棋盘。",
		[{"text": "继续", "primary": true, "callback": _tutorial_resume}], "icon_villager")


func _tutorial_resume() -> void:
	anim_busy = false
	_tutorial_step_7()
	_check_end_or_next()


func _tutorial_step_7() -> void:
	tutorial_stage = 7
	_tutorial_show_board_hint("刚才有村民被侵蚀转化了。继续部署，把它净化回来。")
	var epoch := _match_epoch
	var overlay := _tutorial_overlay
	await _wait(5.0)
	# 5 秒内可能已重开，或教程提示被后续步骤替换——只关自己那一张浮层
	if not _epoch_alive(epoch) or tutorial_stage != 7:
		return
	if overlay != null and is_instance_valid(overlay) and overlay == _tutorial_overlay:
		overlay.queue_free()
		_tutorial_overlay = null


func _check_tutorial_coin() -> void:
	if not tutorial_active or tutorial_shop_prompted:
		return
	if coins >= 25:
		tutorial_shop_prompted = true
		_tutorial_overlay_show(_shop_btn.get_global_rect(),
			"净化之气已经 25 了！点「商店」购买道具、替换小动物，商店里能用货币补强你的队伍。",
			true, "去看看", func() -> void: _open_shop())


func _check_tutorial_shop() -> void:
	if not tutorial_active:
		return
	if tutorial_bought and tutorial_swapped:
		tutorial_active = false
		GameSettings.tutorial_done = true
		GameSettings.save_settings()
		if shop_panel != null:
			_tutorial_complete_pending = true
		else:
			_show_tutorial_complete()


func _show_tutorial_complete() -> void:
	UIKit.show_modal(self, "新手教程结束",
		"你已经学会了部署、转化、道具和商店。\n接下来独立作战，把村子从侵蚀里救回来吧！",
		[{"text": "出发", "primary": true, "callback": func() -> void: pass}], "icon_star")


# ------------------------------------------------------------------ 悔棋 / 广告复活（无真实广告，点了直接生效）
func _capture_snapshot(color: int) -> void:
	## 只在玩家落子前留快照；AI 自己的回合不覆盖，保证「回到我方上一步」。
	if color != player_color or engine == null:
		return
	var saved_items: Array[String] = []
	for id in items:
		saved_items.append(String(id))
	var saved_qty: Array[int] = []
	for q in item_qty:
		saved_qty.append(int(q))
	var saved_animals: Array[int] = []
	for u in animal_types:
		saved_animals.append(int(u))
	_undo_snapshot = {
		"engine": engine.clone(),
		"coins": coins,
		"hints_left": hints_left,
		"hint_used_turn": hint_used_turn,
		"hint_cell_turn": hint_cell_turn,
		"timeout_count": timeout_count,
		"current_color": current_color,
		"moves_played": moves_played,
		"extra_turn_next": extra_turn_next,
		"items": saved_items,
		"item_qty": saved_qty,
		"animal_types": saved_animals,
		"animal_uses": animal_uses.duplicate(),
		"pending_item": pending_item,
		"pending_item_index": pending_item_index,
		"pending_animal": pending_animal,
		"post_place_item": post_place_item,
		"total_cleansed": GameSettings.total_cleansed,
	}


func _restore_snapshot() -> bool:
	if _undo_snapshot.is_empty() or engine == null:
		return false
	var s: Dictionary = _undo_snapshot
	engine = (s["engine"] as ReversiEngine).clone()
	coins = int(s["coins"])
	hints_left = int(s["hints_left"])
	hint_used_turn = bool(s["hint_used_turn"])
	hint_cell_turn = int(s["hint_cell_turn"])
	timeout_count = int(s["timeout_count"])
	current_color = int(s["current_color"])
	moves_played = int(s["moves_played"])
	extra_turn_next = bool(s["extra_turn_next"])
	# 类型化数组必须逐项构造，直接赋无类型数组会被 Godot 静默忽略
	var restored_items: Array[String] = []
	for id in (s["items"] as Array):
		restored_items.append(String(id))
	items = restored_items
	var restored_qty: Array[int] = []
	for q in (s["item_qty"] as Array):
		restored_qty.append(int(q))
	item_qty = restored_qty
	var restored_animals: Array[int] = []
	for u in (s["animal_types"] as Array):
		restored_animals.append(int(u))
	animal_types = restored_animals
	animal_uses = (s["animal_uses"] as Dictionary).duplicate()
	pending_item = String(s["pending_item"])
	pending_item_index = int(s["pending_item_index"])
	pending_animal = int(s["pending_animal"])
	post_place_item = String(s["post_place_item"])
	GameSettings.total_cleansed = int(s["total_cleansed"])
	GameSettings.save_settings()

	match_over = false
	anim_busy = false
	ui_blocked = false
	Audio.stop_warn()
	_board.snap()
	_board.set_engine(engine, player_color)
	_board.set_legal(engine.legal_moves(player_color))
	_board.clear_hint()
	_board.clear_target()
	_board.interactive = true
	_refresh_ui()
	_set_status("已回到你的上一步，请重新落子")
	_start_timer()
	_undo_snapshot = {}
	return true


func _confirm_undo() -> void:
	if match_over or anim_busy or ui_blocked:
		return
	if current_color != player_color:
		UIKit.show_toast(self, "当前还不是你的回合", 1.2)
		return
	if _undo_snapshot.is_empty():
		UIKit.show_toast(self, "本局还没有可以悔棋的步骤", 1.4)
		return
	if get_node_or_null("Modal") != null:
		return
	UIKit.show_modal(self, "看广告悔棋？", "观看广告后回到你的上一步，棋盘与货币都会还原。", [
		{"text": "看广告并悔棋", "primary": true, "callback": _ad_undo},
		{"text": "取消", "callback": func() -> void: pass},
	], "icon_back")


func _ad_undo() -> void:
	_restore_snapshot()


func _ad_revive() -> void:
	var restored := _restore_snapshot()
	# 刚才那次失败已经记进战绩，无论走哪条复活路径都撤销这次记录
	GameSettings.losses = maxi(0, GameSettings.losses - 1)
	GameSettings.save_settings()
	if not restored:
		_restart_match()


# ------------------------------------------------------------------ 金币充值（纯展示，选项无实际效果）
func _open_recharge() -> void:
	if match_over or ui_blocked:
		return
	if anim_busy:
		UIKit.show_toast(self, "等部署动画结束再充值", 1.4)
		return
	if current_color != player_color:
		UIKit.show_toast(self, "现在不是你的回合", 1.2)
		return
	if _recharge_panel != null and is_instance_valid(_recharge_panel):
		return
	ui_blocked = true
	_stop_timer()

	var layer := Control.new()
	layer.name = "RechargePanel"
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(layer)
	_recharge_panel = layer

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.03, 0.05, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 0)
	panel.add_theme_stylebox_override("panel", UIKit.panel_style(Color("#122A34"), 24, UIKit.COL_BORDER, 1, true))
	center.add_child(panel)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 24)
	pad.add_theme_constant_override("margin_right", 24)
	pad.add_theme_constant_override("margin_top", 22)
	pad.add_theme_constant_override("margin_bottom", 22)
	panel.add_child(pad)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	pad.add_child(box)
	box.add_child(UIKit.make_title("金币充值", 34))
	box.add_child(UIKit.make_label("选择充值金额", 18, UIKit.COL_MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	box.add_child(grid)
	for spec in [["6 元", "60 金币"], ["30 元", "300 金币"],
			["68 元", "680 金币"], ["128 元", "1280 金币"]]:
		var b := Button.new()
		b.text = "%s · %s" % [spec[0], spec[1]]
		b.custom_minimum_size = Vector2(0, 68)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 21)
		b.add_theme_font_override("font", UIKit.font_bold())
		b.add_theme_color_override("font_color", UIKit.COL_TEXT)
		b.add_theme_stylebox_override("normal", UIKit.panel_style(UIKit.COL_PANEL_HI, 16, UIKit.COL_BORDER, 1, false))
		b.add_theme_stylebox_override("hover", UIKit.panel_style(Color("#1B3E49"), 16, UIKit.COL_ACCENT, 1, false))
		b.add_theme_stylebox_override("pressed", UIKit.panel_style(UIKit.COL_PANEL_HI, 16, UIKit.COL_BORDER, 1, false))
		# 故意不连接任何信号：选哪个金额都没有反应
		grid.add_child(b)
	var back_btn := UIKit.make_button("返回", true, 24)
	back_btn.custom_minimum_size = Vector2(0, 60)
	back_btn.pressed.connect(_close_recharge)
	box.add_child(back_btn)


func _close_recharge() -> void:
	if _recharge_panel != null and is_instance_valid(_recharge_panel):
		_recharge_panel.queue_free()
	_recharge_panel = null
	ui_blocked = false
	if current_color == player_color and not match_over:
		timer_running = true
		_update_timer_ui()


# ------------------------------------------------------------------ 结算
func _finish_by_count() -> void:
	var p := engine.count(player_color)
	var e := engine.count(enemy_color)
	_finish_match(p > e, "双方都无子可下，我方 %d · 侵蚀 %d" % [p, e])


func _finish_match(won: bool, reason: String) -> void:
	if match_over:
		return
	match_over = true
	_stop_timer()
	anim_busy = false
	ui_blocked = false
	pending_item = ""
	pending_item_index = -1
	_board.interactive = false
	_board.set_legal(PackedInt32Array())
	_board.clear_hint()
	_board.clear_target()
	GameSettings.record_result(won)
	Audio.play_sfx("win" if won else "lose")

	var p := engine.count(player_color)
	var e := engine.count(enemy_color)
	var lines: Array[String] = []
	if reason != "":
		lines.append(reason)
	lines.append("我方 %d 格  ·  侵蚀 %d 格" % [p, e])
	lines.append("净化之气 %d · 难度 %s" % [coins, DIFF_NAMES[difficulty]])
	_set_status("净化成功" if won else "任务失败")
	_turn_label.text = ""

	if won:
		# 通关存档：进入下一段剧情，停在下一段对话开头
		GameSettings.story_stage = act + 1
		GameSettings.story_phase = "dialogue"
		GameSettings.story_bg = "res://assets/art/bg_story.png" if act + 1 != 3 else "res://assets/art/bg_story_corrupt.png"
		GameSettings.save_settings()
		UIKit.show_toast(self, "净化成功！", 1.2)
		var epoch := _match_epoch
		await _wait(1.0)
		# 玩家可能已在这 1 秒内点了「重新挑战」，旧协程不得再跳场景
		if _epoch_alive(epoch):
			UIKit.goto_scene("res://scenes/story.tscn")
	else:
		UIKit.show_modal(self, "失败",
			"\n".join(lines),
			[{"text": "看广告复活", "primary": true, "callback": _ad_revive},
			 {"text": "重新挑战", "callback": _restart_match},
			 {"text": "调整难度", "callback": _open_difficulty},
			 {"text": "返回菜单", "callback": func() -> void: UIKit.goto_scene("res://scenes/menu.tscn")}],
			"icon_info")


func _open_difficulty() -> void:
	GameSettings.story_phase = "battle"
	GameSettings.save_settings()
	UIKit.goto_scene("res://scenes/difficulty.tscn")


func _restart_match() -> void:
	# 清掉上一局残留的浮层/长按提示，避免新局被旧教程或提示卡挡住
	_hide_long_tip()
	_lp_active = false
	if _tutorial_overlay != null and is_instance_valid(_tutorial_overlay):
		_tutorial_overlay.queue_free()
	_tutorial_overlay = null
	if get_node_or_null("Modal") != null:
		get_node("Modal").queue_free()
	if _recharge_panel != null and is_instance_valid(_recharge_panel):
		_recharge_panel.queue_free()
	_recharge_panel = null
	_board.snap()
	tutorial_active = (act == 1 and not GameSettings.tutorial_done)
	tutorial_stage = 0
	tutorial_first_move_done = false
	tutorial_shop_prompted = false
	tutorial_bought = false
	tutorial_swapped = false
	_start_match()
	if tutorial_active:
		_tutorial_begin()


func _confirm_restart() -> void:
	if match_over:
		_restart_match()
		return
	if anim_busy or current_color != player_color:
		UIKit.show_toast(self, "等侵蚀行动结束再重新开始", 1.4)
		return
	UIKit.show_modal(self, "重新开始？", "本局的进度和货币会重置。", [
		{"text": "重新开始", "primary": true, "callback": _restart_match},
		{"text": "切换难度", "callback": _open_difficulty},
	], "icon_restart", true)


func _confirm_leave() -> void:
	if match_over:
		UIKit.goto_scene("res://scenes/menu.tscn")
		return
	if anim_busy or current_color != player_color:
		UIKit.show_toast(self, "等侵蚀行动结束再退出", 1.4)
		return
	UIKit.show_modal(self, "返回菜单？", "本局进度不会保存，返回后可以从本关开头重新开始。", [
		{"text": "返回菜单", "primary": true, "callback": func() -> void: UIKit.goto_scene("res://scenes/menu.tscn")},
		{"text": "继续游戏", "callback": func() -> void: pass},
	], "icon_back")


# ------------------------------------------------------------------ 刷新
func _refresh_ui() -> void:
	if engine == null:
		return
	_progress.set_counts(engine.count(player_color), engine.count(enemy_color))
	_coin_label.text = str(coins)
	_hint_btn.text = "提示 %d" % hints_left
	if _objective_label != null and engine != null:
		_objective_label.text = "目标：净化侵蚀 · 本关 %d×%d · %s · 提示 %d" % [
			engine.n, engine.n, DIFF_NAMES[difficulty], hints_left]
	_hint_btn.disabled = hints_left <= 0 or current_color != player_color or match_over
	if _undo_btn != null:
		_undo_btn.disabled = _undo_snapshot.is_empty() or current_color != player_color or match_over
	_turn_label.text = ""
	if not match_over:
		_turn_label.text = "我方回合" if current_color == player_color else "侵蚀回合"
		if act == 3:
			_turn_label.text += " · 蘑菇 %d/5" % engine.mushroom_count()
	_update_timer_ui()
	_update_item_slots()
	_update_animal_slots()
	if pending_item != "":
		_board.set_target(pending_item, _item_targets(pending_item))
	elif pending_animal == ReversiEngine.UNIT_WOLF and int(animal_uses.get(ReversiEngine.UNIT_WOLF, 0)) > 0:
		_board.set_target("wolf", _wolf_targets())
	else:
		_board.clear_target()


func _update_item_slots() -> void:
	for i in _item_slots.size():
		if i >= items.size():
			continue
		var slot := _item_slots[i]
		var button: Button = slot["button"]
		var icon: TextureRect = slot["icon"]
		var name_label: Label = slot["name"]
		var qty_label: Label = slot["qty"]
		var id: String = items[i]
		var count := int(item_qty[i])
		icon.texture = UIKit.icon(Catalog.item_icon(id))
		icon.modulate = Color.WHITE if count > 0 else Color(1, 1, 1, 0.35)
		name_label.text = Catalog.item_name(id)
		name_label.add_theme_color_override("font_color", UIKit.COL_TEXT if count > 0 else UIKit.COL_MUTED)
		qty_label.text = ("数量 ×%d" % count) if count > 0 else "未购买"
		qty_label.add_theme_color_override("font_color", UIKit.COL_ACCENT if count > 0 else UIKit.COL_MUTED)
		button.disabled = match_over
		if pending_item == id:
			button.add_theme_stylebox_override("normal",
				UIKit.panel_style(Color("#1B3E49"), 14, UIKit.COL_ACCENT, 2, true))
		else:
			button.add_theme_stylebox_override("normal",
				UIKit.panel_style(UIKit.COL_PANEL, 14, UIKit.COL_BORDER, 1, true))
# ------------------------------------------------------------------ 小动物刷新
func _update_animal_slots() -> void:
	for i in _animal_slots.size():
		if i >= animal_types.size():
			continue
		var slot := _animal_slots[i]
		var button: Button = slot["button"]
		var icon: TextureRect = slot["icon"]
		var name_label: Label = slot["name"]
		var uses_label: Label = slot["uses"]
		var unit := animal_types[i]
		var uses := int(animal_uses.get(unit, 0))
		icon.texture = UIKit.icon(Catalog.animal_icon(unit))
		icon.modulate = Color.WHITE if uses > 0 else Color(1, 1, 1, 0.35)
		name_label.text = Catalog.animal_name(unit)
		name_label.add_theme_color_override("font_color", UIKit.COL_TEXT if uses > 0 else UIKit.COL_MUTED)
		uses_label.text = "剩余 ×%d" % uses if uses > 0 else "已用完"
		uses_label.add_theme_color_override("font_color", UIKit.COL_ACCENT if uses > 0 else UIKit.COL_MUTED)
		button.disabled = match_over
		if pending_animal == unit:
			button.add_theme_stylebox_override("normal",
				UIKit.panel_style(Color("#1B3E49"), 14, UIKit.COL_ACCENT, 2, true))
		else:
			button.add_theme_stylebox_override("normal",
				UIKit.panel_style(UIKit.COL_PANEL, 14, UIKit.COL_BORDER, 1, true))


func _wolf_targets() -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in engine.cells.size():
		if engine.cells[i] == player_color and engine.units[i] == ReversiEngine.UNIT_WOLF \
				and not engine.flips_for_cover(i, player_color).is_empty():
			out.append(i)
	return out


func _set_status(text: String) -> void:
	if _status_label != null:
		_status_label.text = text


func _epoch_alive(epoch: int) -> bool:
	## await 恢复后调用：节点还在树里且对局没有被重开过，才允许继续操作。
	return is_inside_tree() and epoch == _match_epoch


func _wait(seconds: float) -> void:
	## 用子节点 Timer 而不是 SceneTreeTimer：场景被释放时计时器一起释放，
	## 协程不会在已释放的节点上恢复（避免切场景时的崩溃）。
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = maxf(seconds, 0.01)
	add_child(timer)
	timer.start()
	await timer.timeout
	if is_instance_valid(timer):
		timer.queue_free()


class TipTail extends Control:
	var fill := Color(0.05, 0.08, 0.10, 0.96)

	func _draw() -> void:
		var pts := PackedVector2Array([
			Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x * 0.5, size.y),
		])
		draw_colored_polygon(pts, fill)
		draw_line(pts[0], pts[2], UIKit.COL_BORDER, 2.0, true)
		draw_line(pts[1], pts[2], UIKit.COL_BORDER, 2.0, true)


## 金币飞行动画：从产生来源飞向顶部货币槽
func _fly_coins(cells: Array, count: int, fallback_cell: int) -> void:
	if _fx_layer == null or _coin_chip == null:
		return
	var n := mini(count, 10)
	if n <= 0:
		return
	var cells_arr: Array = cells.duplicate()
	if cells_arr.is_empty():
		cells_arr.append(fallback_cell)
	var origin := _fx_layer.get_global_rect().position
	var target := _coin_chip.get_global_rect().get_center() - origin
	# 金币入袋的真实碰撞声，与飞行 0.72s 的时长贴合；原样 MP3，不额外增益。
	Audio.play_sfx("coin_clink")
	for i in n:
		var cell: int = int(cells_arr[i % cells_arr.size()])
		var from := _board.cell_center(cell) - origin
		var fly := CoinFly.new()
		fly.texture = UIKit.tex("res://assets/art/coin_medal.png")
		fly.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fly.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		fly.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		fly.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fly.size = Vector2(46, 46)
		fly.pivot_offset = Vector2(23, 23)
		fly.position = from - fly.size * 0.5
		fly.z_index = 60
		_fx_layer.add_child(fly)
		fly.setup(from, target, i * 0.055, Callable(self, "_pulse_coin_chip") if i == 0 else Callable())


func _pulse_coin_chip() -> void:
	if _coin_chip == null:
		return
	_coin_chip.pivot_offset = _coin_chip.size * 0.5
	var tw := create_tween()
	tw.tween_property(_coin_chip, "scale", Vector2(1.10, 1.10), 0.08)
	tw.tween_property(_coin_chip, "scale", Vector2.ONE, 0.12)


class CoinFly extends TextureRect:
	var start := Vector2.ZERO
	var end := Vector2.ZERO
	var control := Vector2.ZERO
	var delay := 0.0
	var t := 0.0
	var dur := 0.72
	var arrived := false
	var on_arrive := Callable()

	func setup(from: Vector2, to: Vector2, d: float, callback: Callable) -> void:
		start = from
		end = to
		control = (from + to) * 0.5 + Vector2(0, -150)
		delay = d
		on_arrive = callback
		visible = false

	func _process(delta: float) -> void:
		if delay > 0.0:
			delay -= delta
			return
		visible = true
		t += delta / dur
		var u := clampf(t, 0.0, 1.0)
		var inv := 1.0 - u
		position = (inv * inv * start + 2.0 * inv * u * control + u * u * end) - size * 0.5
		var s := 0.55 + 0.75 * minf(u * 3.0, 1.0)
		if u > 0.78:
			s = lerpf(1.0, 0.55, (u - 0.78) / 0.22)
		scale = Vector2(s, s)
		rotation = u * TAU * 1.41
		if t >= 1.0 and not arrived:
			arrived = true
			if on_arrive.is_valid():
				on_arrive.call()
			queue_free()
