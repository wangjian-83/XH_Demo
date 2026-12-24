extends "res://Assets/Scripts/Input/InputBase.gd"

# 世界地图的专有键位单元, M 大地图 / B 角色 / E 交互 / A 移动范围 / L 任务详情 / I 天赋 / J 心法 / Esc 关大地图 / 1 到 0 切队 .
# 输入管理脚本资源, 用它的单例把本单元注册到输入管理器 .
const INPUT_MGR_SCRIPT := preload("res://Assets/Scripts/Input/InputMgr.gd")

# 世界地图视图节点, 所有按键都转发给它处理 .
var view: Node = null


# 节点就绪时向上找到挂着脚本的视图节点, 并注册到输入管理器 .
func _ready() -> void:
	# 2026年11月11日四中心拆分, 本件挂进 OtherCenter (layer 3), 不再直挂场景根;
	# 往上走到带脚本的场景根才认视图, 挂哪层都不影响取 view .
	view = get_parent()
	while view != null and (view as Node).get_script() == null:
		view = (view as Node).get_parent()
	INPUT_MGR_SCRIPT.Instance.Register(self)


# 退出树 .
func _exit_tree() -> void:
	INPUT_MGR_SCRIPT.Instance.Unregister(self)


# 输入优先级, 世界地图在输入模型里属于最低优先级那组 .
func InputPriority() -> int:
	return INPUT_MODEL.PRIORITY_WORLD


# 输入激活 .
func InputActive() -> bool:
	if view == null or not is_instance_valid(view):
		return false
	# 聊天输入框开着时世界快捷键整组停用, 按键交给输入框打字; Esc 仍由 HudInput 收 .
	if view.has_method("InputTextCaptured") and bool(view.call("InputTextCaptured")):
		return false
	# 战斗或建筑内景等 screen 层界面接管画面时世界快捷键让位, Esc 归 UI 单元
	if UIMgr.IsLive() and UIMgr.Instance.HasScreenView():
		return false
	return bool(view.call("InputReady"))


# 当地图 .
func OnMap(_event: InputEvent) -> bool:
	return view != null and bool(view.call("InputToggleBigMap"))


# on选人 .
func OnCharacter(_event: InputEvent) -> bool:
	if view == null:
		return false
	view.call("InputOpenCharacter")
	return true


# on队伍编辑 .
func OnTeamEdit(_event: InputEvent) -> bool:
	return view != null and bool(view.call("InputToggleTeamEdit"))


# on队伍槽位 .
func OnTeamSlot(event: InputEvent) -> bool:
	if view == null:
		return false
	# 按键对应的队伍槽位编号, 取不到返回负数 .
	var _index := INPUT_MODEL.TeamSlotIndexOf(event)
	if _index < 0:
		return false
	return bool(view.call("InputTeamSlot", _index))


# on交互 .
func OnInteract(_event: InputEvent) -> bool:
	return view != null and bool(view.call("InputInteract"))


# 当移动范围 .
func OnMoveRange(_event: InputEvent) -> bool:
	return view != null and bool(view.call("InputToggleMoveRange"))


# on取消 .
func OnCancel(_event: InputEvent) -> bool:
	return view != null and bool(view.call("InputCancel"))


# 当任务 .
func OnQuest(_event: InputEvent) -> bool:
	return view != null and bool(view.call("InputToggleQuestDetail"))


# on天赋 .
func OnTalent(_event: InputEvent) -> bool:
	if view == null:
		return false
	view.call("InputOpenTalent")
	return true


# on心法 .
func OnHeartMethod(_event: InputEvent) -> bool:
	if view == null:
		return false
	view.call("InputOpenHeartMethod")
	return true
