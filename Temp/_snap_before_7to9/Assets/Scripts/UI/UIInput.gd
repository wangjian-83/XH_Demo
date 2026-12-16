extends "res://Assets/Scripts/Input/InputBase.gd"

# UI 栈专有键位: Esc 关最上层, 没有弹窗时不收, 继续让给房间与世界 .
# 压在房间之上世界之下, 世界大地图开着时 Esc 先关大地图 .

# 输入管理器脚本 .
const INPUT_MGR_SCRIPT := preload("res://Assets/Scripts/Input/InputMgr.gd")

# 界面服务 .
var ui: Node = null


# 取父节点作为界面服务并注册输入 .
func _ready() -> void:
	ui = get_parent()
	INPUT_MGR_SCRIPT.Instance.Register(self)


# 摘除时注销输入 .
func _exit_tree() -> void:
	INPUT_MGR_SCRIPT.Instance.Unregister(self)


# 输入顺位 .
func InputPriority() -> int:
	return INPUT_MODEL.PRIORITY_UI


# Esc 关闭最上层界面 .
func OnCancel(_event: InputEvent) -> bool:
	if ui == null or not is_instance_valid(ui):
		return false
	if not bool(ui.call("IsModalOpen")):
		return false
	ui.call("CloseTop")
	return true
