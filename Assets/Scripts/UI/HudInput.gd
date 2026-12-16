extends "res://Assets/Scripts/Input/InputBase.gd"

# 世界底栏专有键位: 聊天弹窗开着时 Esc 只收聊天, 不关大地图或弹窗 .
# 顺位最高, 聊天是临时浮层先于世界和 UI 栈收 Esc .

# 输入管理器脚本 .
const INPUT_MGR_SCRIPT := preload("res://Assets/Scripts/Input/InputMgr.gd")

# 底栏 HUD .
var hud: Node = null


# 取父节点作为 HUD 并注册输入 .
func _ready() -> void:
	hud = get_parent()
	INPUT_MGR_SCRIPT.Instance.Register(self)


# 摘除时注销输入 .
func _exit_tree() -> void:
	INPUT_MGR_SCRIPT.Instance.Unregister(self)


# 输入顺位 .
func InputPriority() -> int:
	return INPUT_MODEL.PRIORITY_OVERLAY


# 回车快速打开聊天, 其余交给基类 .
func HandleInput(event: InputEvent) -> bool:
	if event is InputEventKey:
		# 按键事件本体 .
		var _key := event as InputEventKey
		if _key.pressed and not _key.echo \
				and (_key.keycode == KEY_ENTER or _key.keycode == KEY_KP_ENTER):
			return hud != null and bool(hud.call("InputOpenChat"))
	return super.HandleInput(event)


# Esc 关闭聊天 .
func OnCancel(_event: InputEvent) -> bool:
	return hud != null and bool(hud.call("InputCloseChat"))
