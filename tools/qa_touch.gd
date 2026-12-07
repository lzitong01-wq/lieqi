extends Node
## 真实触摸输入门禁。
## 旧 QA 全用 emit_signal("pressed") / call() 直接触发逻辑，绕过输入层，
## 因此 project.godot 把 emulate_mouse_from_touch 关掉后 QA 依然全绿，
## 但真机上首页所有 Button 都点不了。本脚本用 InputEventScreenTouch 经
## Input.parse_input_event + flush_buffered_events 走完整输入路径
## （含 Godot 的触摸转鼠标模拟），确保这类回归不会再溜过去。
##
## 必须在窗口模式运行（--path . --resolution 720x1280），headless 下 GUI 不分发输入。
## 反向验证：把 emulate_mouse_from_touch 改成 false，两项断言都会失败。

var _fails := 0
var _checks := 0
var _gui_events := 0
var _hits := 0


func _ok(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("  [PASS] ", msg)
	else:
		_fails += 1
		print("  [FAIL] ", msg)


func _ready() -> void:
	GameSettings.enable_qa_save()
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame

	# 1) 配置门禁：手机 Button 依赖触摸转鼠标，必须开启。
	_ok(bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", false)),
		"project.godot 开启 emulate_mouse_from_touch（手机 Button 可点击的必要条件）")

	# 预热鼠标到 (2,2)：窗口模式首个事件前输入分发未就绪，真实设备一直活跃。
	var wdown := InputEventMouseButton.new()
	wdown.button_index = MOUSE_BUTTON_LEFT
	wdown.pressed = true
	wdown.position = Vector2(2, 2)
	Input.parse_input_event(wdown)
	Input.flush_buffered_events()
	await get_tree().process_frame
	var wup := InputEventMouseButton.new()
	wup.button_index = MOUSE_BUTTON_LEFT
	wup.pressed = false
	wup.position = Vector2(2, 2)
	Input.parse_input_event(wup)
	Input.flush_buffered_events()
	await get_tree().process_frame

	# 2) 输入层本身：真实触摸能否触发标准 Button 的 pressed。
	#    这是核心——直接证明"手机触摸 → Button 点击"链路可用。
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_tree().root.add_child(layer)
	var btn := Button.new()
	btn.text = "touch"
	btn.position = Vector2(120, 160)
	btn.size = Vector2(240, 90)
	layer.add_child(btn)
	btn.pressed.connect(func() -> void: _hits += 1)
	btn.gui_input.connect(func(e: InputEvent) -> void:
		_gui_events += 1
		print("  [event] ", e.get_class()))
	await get_tree().process_frame
	await get_tree().process_frame
	var c := btn.get_global_rect().get_center()

	var td := InputEventScreenTouch.new()
	td.index = 0
	td.pressed = true
	td.position = c
	Input.parse_input_event(td)
	Input.flush_buffered_events()
	await get_tree().process_frame
	var tu := InputEventScreenTouch.new()
	tu.index = 0
	tu.pressed = false
	tu.position = c
	Input.parse_input_event(tu)
	Input.flush_buffered_events()
	await get_tree().process_frame
	_ok(_hits >= 1, "InputEventScreenTouch 经触摸转鼠标可触发 Button.pressed（手机按钮可点）")
	_ok(_gui_events >= 4, "同一次触摸产生 ScreenTouch + 模拟 MouseButton 两组事件（命中正常）")

	print("[TOUCH] 共 %d 项断言，fails=%d" % [_checks, _fails])
	get_tree().quit(0 if _fails == 0 else 1)
