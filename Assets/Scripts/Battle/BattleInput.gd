extends "res://Assets/Scripts/Input/InputBase.gd"

# 战斗界面专有键位: Esc 取消选点, 空格原地放技能 .
# 走 GUI 之前通道, 避免技能按钮焦点抢走空格 .

# 输入管理器脚本 .
const INPUT_MGR_SCRIPT := preload("res://Assets/Scripts/Input/InputMgr.gd")

# 战斗场景根 .
var view: Node = null


# 向上找到带脚本的战斗场景根并注册输入 .
func _ready() -> void:
	view = get_parent()
	while view != null and (view as Node).get_script() == null:
		view = (view as Node).get_parent()
	INPUT_MGR_SCRIPT.Instance.Register(self)


# 摘除时注销输入 .
func _exit_tree() -> void:
	INPUT_MGR_SCRIPT.Instance.Unregister(self)


# 输入阶段, GUI 之前 .
func InputStage() -> int:
	return INPUT_MODEL.STAGE_PRE_GUI


# 仅战斗场景可见时激活 .
func InputActive() -> bool:
	if view == null or not is_instance_valid(view):
		return false
	if not (view is CanvasItem):
		return true
	return (view as CanvasItem).is_visible_in_tree()


# Esc 取消选点 .
func OnCancel(_event: InputEvent) -> bool:
	return view != null and bool(view.call("InputCancel"))


# 空格原地放技能 .
func OnConfirm(_event: InputEvent) -> bool:
	return view != null and bool(view.call("InputCastInPlace"))
