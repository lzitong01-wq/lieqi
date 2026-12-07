extends Node
## 全流程验收（挂在 root 下，跨场景存活）：
## 第一幕对话 → 战斗 → 第二幕对话 → 难度 → 战斗 → 第三幕对话 → 难度 → 战斗 → 尾声。

var _fails := 0
var _monitor: Node


func _ready() -> void:
	GameSettings.enable_qa_save()  # 隔离存档，不污染玩家进度
	process_mode = Node.PROCESS_MODE_ALWAYS
	_monitor = load("res://tools/qa_flow_monitor.gd").new()
	get_tree().root.add_child.call_deferred(_monitor)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
