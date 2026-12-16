extends "res://Assets/Scripts/Input/InputBase.gd"

# 改键监听: GUI 之前拿键, 顺位高于玩法单元, 只在点开键位后激活 .
# 不走动作翻译, 要的是原始按键 .

# 输入管理器脚本 .
const INPUT_MGR_SCRIPT := preload("res://Assets/Scripts/Input/InputMgr.gd")

# 改键界面 .
var view: Node = null


# 取父节点作为界面并注册输入 .
func _ready() -> void:
	view = get_parent()
	INPUT_MGR_SCRIPT.Instance.Register(self)


# 摘除时注销输入 .
func _exit_tree() -> void:
	INPUT_MGR_SCRIPT.Instance.Unregister(self)


# 输入阶段, GUI 之前 .
func InputStage() -> int:
	return INPUT_MODEL.STAGE_PRE_GUI


# 输入顺位, 最高优先 .
func InputPriority() -> int:
	return INPUT_MODEL.PRIORITY_CAPTURE


# 仅在改键界面可见且正在监听时激活 .
func InputActive() -> bool:
	if view == null or not is_instance_valid(view):
		return false
	if not (view is CanvasItem) or not (view as CanvasItem).is_visible_in_tree():
		return false
	return bool(view.call("IsListening"))


# 监听按键并交给界面捕获 .
func HandleInput(event: InputEvent) -> bool:
	if not (event is InputEventKey):
		return false
	# 按键事件本体 .
	var _key := event as InputEventKey
	if not _key.pressed or _key.echo:
		return false
	return bool(view.call("CaptureKey", _key))
