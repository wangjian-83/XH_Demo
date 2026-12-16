extends "res://Assets/Scripts/Input/InputBase.gd"

# 世界地图的专有键位单元,M 大地图 / B 角色 / E 交互 / A 移动范围 / L 任务详情 / I 天赋 / J 心法 / Esc 关大地图 / 1~0 切队 .
# 常量: inputmgrscript .
const INPUT_MGR_SCRIPT := preload("res://Assets/Scripts/Input/InputMgr.gd")

# 视图 .
var view: Node = null


# 就绪 .
func _ready() -> void:
	# 2026-11-11 四中心拆分：本件挂进 OtherCenter（layer=3），不再直挂场景根；
	# 往上走到带脚本的场景根才认视图，挂哪层都不影响取 view。
	view = get_parent()
	while view != null and (view as Node).get_script() == null:
		view = (view as Node).get_parent()
	INPUT_MGR_SCRIPT.Instance.Register(self)


# 退出树 .
func _exit_tree() -> void:
	INPUT_MGR_SCRIPT.Instance.Unregister(self)


# inputpriority .
func InputPriority() -> int:
	return INPUT_MODEL.PRIORITY_WORLD


# 输入激活 .
func InputActive() -> bool:
	if view == null or not is_instance_valid(view):
		return false
	# 聊天输入框开着：世界快捷键整组停用，按键交给输入框打字；Esc 仍由 HudInput 收。
	if view.has_method("InputTextCaptured") and bool(view.call("InputTextCaptured")):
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
