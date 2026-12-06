extends Control
## 游戏说明：按“名称 + 详情”的手风琴结构呈现，点名称才展开详情。

const SECTIONS := [
	{
		"title": "一、故事与目标",
		"body": "村子周围突然出现了侵蚀：被侵蚀的村民与小动物会变成魔物，而且还会人传人。你要带着村民与小动物在棋盘上净化侵蚀，把被转化的村民救回来。\n全流程共三幕：[b]村子的求救 → 村外遭遇 → 蘑菇大王[/b]。每幕的战斗前后都有剧情对话，胜利后推进剧情；失败可以重新挑战或调整难度。",
	},
	{
		"title": "二、回合与先手",
		"body": "关卡开始时，双方各有 2 个村民，在棋盘中央摆成「×」形：[b]黑色是侵蚀，白色是我方[/b]。\n每关都由[b]侵蚀先手[/b]，之后双方交替部署，直到双方都无处可下。\n部署对象是村民与小动物；被侵蚀的村民/小动物也是同一类单位，效果没有区别，只是阵营不同。",
	},
	{
		"title": "三、系统提示与部署",
		"body": "轮到你时，所有合法落子点都会亮起[color=#F4C95D]金色光圈[/color]，你只能在光圈处部署单位。\n使用「提示」会调用高一级 AI 给出建议落点（[color=#F4C95D]深黑光圈 + 金色星标[/color]），并消耗一次提示机会。",
	},
	{
		"title": "四、夹子转化（旧子 / 新子）",
		"body": "部署后沿横、竖、斜八个方向检查：若「[b]己方旧子 + 连续若干对手单位 + 己方新子[/b]」连成一线且中间没有空格，这些对手单位全部转化为我方。\n中间有空格、或贴边方向没有己方旧子接应时，不构成夹子。\n[b]旧子 / 新子[/b]：阶段①转化出的单位本轮算旧子；阶段②③转化出的本轮算新子，到下一回合才成为旧子。",
	},
	{
		"title": "五、转化阶段与优先级",
		"body": "每个回合按三个阶段结算：\n[b]阶段①[/b] 回合开始：道具保护 → 小动物 → 乱流格；\n[b]阶段②[/b] 部署后：夹子转化前，按 道具 → 固定格 判定不可转化的单位；\n[b]阶段③[/b] 夹子转化后：风车触发。\n优先级：[b]道具 > 小动物 > 棋盘效果[/b]；[b]高价值道具 > 低价值道具[/b]。\n· 圣光挡下时不会白白消耗圣盾；\n· 石墩幼兽、绒尾灵鼬等小动物效果可以转化固定格上的单位；\n· 固定格只挡普通夹子与乱流。",
	},
	{
		"title": "六、特殊格",
		"body": "[b]固定格[/b]（锁形标记）：该格上的单位不会被普通夹子或乱流转化，但可以被锤子、炸弹销毁，也会被小动物效果转化。\n[b]乱流格[/b]（旋涡标记）：每个回合开始时，该格上的单位自动转化一次。\n数量：简单 1 + 1、普通 2 + 1、困难 2 + 2（固定格 + 乱流格）。",
	},
	{
		"title": "七、小动物",
		"body": "每关开局随机给出 3 种小动物，每种初始 1 次使用。点图标选中后再部署，就会部署成该小动物；再点同一个图标则取消、恢复村民。用完后可以到商店购买次数。\n[b]村民[/b]：没有特殊效果。\n[b]叶蛙[/b]（5）：免疫一次转化。\n[b]石墩幼兽[/b]（3）：以自身为中心，随机把相邻的 1 个敌方单位转化为我方单位（只触发一次）。\n[b]绒尾灵鼬[/b]（15）：部署时直接变成敌方单位，随后我方获得一个额外回合。\n[b]木灵狼[/b]（8）：可以把新的木灵狼放到旧的木灵狼所在位置覆盖它，新狼按夹子规则部署。\n棋子上直接绘制小动物形象；侵蚀方使用紫色调的棋子。",
	},
	{
		"title": "八、道具",
		"body": "道具需要在商店购买，初始数量都是 0，买多少用多少。\n[b]锤子[/b]（5 · 棋盘）：敲碎棋盘上的任意一个单位（圣光也能敲碎）。\n[b]风车[/b]（4 · 单位）：周围 8 格内发生转变时自身跟着转变一次，持续整局。\n[b]圣盾[/b]（5 · 单位）：免疫一次转变，触发后消失。\n[b]圣光[/b]（13 · 单位）：永远无法被转变，但会被锤子敲碎，也会被炸弹炸掉。\n[b]炸弹[/b]（20 · 棋盘）：清除自身及周围 8 格的所有单位与蘑菇（特殊单位除外，圣光会被炸掉）。\n用法：点道具再点目标；单位类道具也可以先点道具、再部署单位，效果会直接挂在刚部署的单位上。",
	},
	{
		"title": "九、蘑菇大王（第三关）",
		"body": "在与蘑菇大王的战斗中，如果玩家一轮行动转化的敌方单位不超过 4 个，本轮行动结束时会随机长出一朵[b]蘑菇[/b]。\n蘑菇占据的格子视为空格，但双方都不能在蘑菇上部署；蘑菇不能被转化，可以被[b]炸弹[/b]炸掉。\n当场上蘑菇达到 [b]5 朵[/b] 时，全部变成侵蚀方的村民单位，然后进入下一轮。\n对局右下角会显示当前蘑菇数量（x/5）。",
	},
	{
		"title": "十、净化之气与商店",
		"body": "货币：[b]净化之气[/b]。每转化 1 个敌方单位获得 1 枚，开局 8 枚。\n商店：左侧是场上道具 / 小动物（点它购买数量），右侧是所有种类（点它查看详情并替换）。\n替换道具消耗 15、替换小动物消耗 11；替换后新种类的数量从 0 开始，需要再购买。\n进入商店会暂停关卡计时，离开商店后接着走剩余时间。\n只有场上已有的种类才能使用；购买数量可以自由加减，货币不足会提示购买失败。",
	},
	{
		"title": "十一、进度条与胜负",
		"body": "页面顶部是[b]进度条[/b]：左侧长度 = 我方占格数 / 双方占格总数，右侧为侵蚀占比，中间实时显示双方数量。\n双方都无处部署时，占格多的一方获胜。失败会弹出失败窗口（重新挑战 / 调整难度）。",
	},
	{
		"title": "十二、计时与提示",
		"body": "每次轮到你行动都有 [b]45 秒[/b]思考时间；剩 7 秒时数字变红加粗并响提示音。\n超时会自动帮你部署；累计 3 次后，第 4 次超时直接判负。\n提示次数：简单 5 / 普通 3 / 困难 1。\n同一轮次内提示只生效一次：重复点击不会消耗提示次数，也不会改变提示结果。\n第一幕带新手教程：依次介绍棋盘、提示、倒计时、道具、小动物，并引导你完成一次部署、一次商店购买与替换。",
	},
	{
		"title": "十三、难度",
		"body": "[b]简单[/b]：8×8 · 1 固定格 + 1 乱流格；低级 AI 不使用商店。\n[b]普通[/b]：10×10 · 2 固定格 + 1 乱流格；中级 AI 会使用商店补强。\n[b]困难[/b]：10×10 · 2 固定格 + 2 乱流格；高级 AI 会使用商店并长考。\n第二、三幕的对话结束后进入难度选择；第一幕固定简单难度。",
	},
	{
		"title": "十四、剧情对话与存档",
		"body": "对话逐字播放（每秒 10 个字）：播放中点击一次立即显示全文，再点一次进入下一句；文本播完 5 秒未点击会自动进入下一句。\n左侧是 NPC 立绘、右侧是玩家立绘；正在说话的一方放大到 1.1 倍，另一方变暗。\n剧情结束进入战斗前会存一次档，每关通关后也会存一次档；主菜单的「继续」会从存档的对话或关卡继续，不会重复已经看过的对话。\n第三关通关后弹出「旅途已经结束」：可以再次踏上旅途，或退出游戏。",
	},
]


var _body_labels: Array[Control] = []
var _arrows: Array[Label] = []
var _panels: Array[PanelContainer] = []


func _ready() -> void:
	Audio.play_bgm("menu")
	_build()
	UIKit.fade_in(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_go_back()


func _build() -> void:
	UIKit.add_background(self, "res://assets/art/bg_menu.png", 0.55)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 44)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	var header := HBoxContainer.new()
	header.custom_minimum_size = Vector2(0, 54)
	header.add_theme_constant_override("separation", 12)
	col.add_child(header)
	var back := UIKit.make_icon_button("icon_back", 52)
	back.pressed.connect(_go_back)
	header.add_child(back)
	var title := UIKit.make_label("游戏规则", 32, UIKit.COL_TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	col.add_child(UIKit.make_label("点击下面的名称展开详情", 18, UIKit.COL_MUTED))

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)

	for i in SECTIONS.size():
		var section: Dictionary = SECTIONS[i]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UIKit.panel_style(
			Color(0.055, 0.11, 0.14, 0.94), 18, UIKit.COL_BORDER, 1, true))
		list.add_child(card)
		_panels.append(card)

		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		card.add_child(box)

		var head_btn := Button.new()
		head_btn.focus_mode = Control.FOCUS_NONE
		head_btn.custom_minimum_size = Vector2(0, 58)
		head_btn.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		head_btn.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		head_btn.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		head_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		box.add_child(head_btn)

		var head_row := HBoxContainer.new()
		head_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		head_row.add_theme_constant_override("margin_left", 0)
		head_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var head_pad := MarginContainer.new()
		head_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		head_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head_pad.add_theme_constant_override("margin_left", 14)
		head_pad.add_theme_constant_override("margin_right", 14)
		head_btn.add_child(head_pad)
		head_pad.add_child(head_row)

		var name_label := UIKit.make_label(section["title"], 21, UIKit.COL_TEXT, HORIZONTAL_ALIGNMENT_LEFT, true)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head_row.add_child(name_label)
		var arrow := UIKit.make_label("+", 24, UIKit.COL_ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, true)
		arrow.custom_minimum_size = Vector2(28, 0)
		head_row.add_child(arrow)
		_arrows.append(arrow)

		var detail := RichTextLabel.new()
		detail.bbcode_enabled = true
		detail.fit_content = true
		detail.scroll_active = false
		detail.custom_minimum_size = Vector2(0, 0)
		detail.add_theme_font_override("normal_font", UIKit.font_regular())
		detail.add_theme_font_override("bold_font", UIKit.font_bold())
		detail.add_theme_font_size_override("normal_font_size", 19)
		detail.add_theme_font_size_override("bold_font_size", 19)
		detail.add_theme_color_override("default_color", UIKit.COL_TEXT)
		detail.text = section["body"]
		var detail_pad := MarginContainer.new()
		detail_pad.add_theme_constant_override("margin_left", 14)
		detail_pad.add_theme_constant_override("margin_right", 14)
		detail_pad.add_theme_constant_override("margin_bottom", 14)
		detail_pad.visible = false
		detail_pad.add_child(detail)
		box.add_child(detail_pad)
		_body_labels.append(detail_pad)

		head_btn.pressed.connect(func() -> void: _toggle(i))

	var back_btn := UIKit.make_button("返回", true, 24)
	back_btn.custom_minimum_size = Vector2(0, 62)
	back_btn.pressed.connect(_go_back)
	col.add_child(back_btn)


func _toggle(index: int) -> void:
	if index < 0 or index >= _body_labels.size():
		return
	var detail: Control = _body_labels[index]
	var arrow: Label = _arrows[index]
	detail.visible = not detail.visible
	arrow.text = "-" if detail.visible else "+"
	var card: PanelContainer = _panels[index]
	card.add_theme_stylebox_override("panel", UIKit.panel_style(
		Color(0.075, 0.14, 0.175, 0.96) if detail.visible else Color(0.055, 0.11, 0.14, 0.94),
		18, UIKit.COL_ACCENT if detail.visible else UIKit.COL_BORDER, 1, true))
	if Audio != null:
		Audio.play_sfx("click")


func _go_back() -> void:
	# 回到进入规则页的那一页（关于 / 难度），而不是固定跳难度选择
	var target := GameSettings.rules_back_scene
	if target == "" or not ResourceLoader.exists(target):
		target = "res://scenes/difficulty.tscn"
	UIKit.goto_scene(target)
