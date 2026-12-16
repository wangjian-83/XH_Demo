extends "res://Assets/Scripts/Input/InputBase.gd"

## 世界地图的专有键位单元：M 大地图 / B 角色 / E 交互 / A 移动范围 / Esc 关大地图。
## 只覆写世界关心的动作；其余动作落回 InputBase 的 false，顺位让给别的单元。
## 具体规则仍在 world_view 里（加载状态、雷击定身、直走模式这些只有它知道）。

const INPUT_MGR_SCRIPT := preload("res://Assets/Scripts/Input/InputMgr.gd")

var view: Node = null


func _ready() -> void:
	view = get_parent()
	INPUT_MGR_SCRIPT.Instance.Register(self)


func _exit_tree() -> void:
	INPUT_MGR_SCRIPT.Instance.Unregister(self)


func InputPriority() -> int:
	return InputModel.PRIORITY_WORLD


func InputActive() -> bool:
	if view == null or not is_instance_valid(view):
		return false
	return bool(view.call("inputReady"))


func OnMap(_event: InputEvent) -> bool:
	return view != null and bool(view.call("inputToggleBigMap"))


func OnCharacter(_event: InputEvent) -> bool:
	if view == null:
		return false
	view.call("inputOpenCharacter")
	return true


func OnTeamEdit(_event: InputEvent) -> bool:
	return view != null and bool(view.call("inputToggleTeamEdit"))


func OnInteract(_event: InputEvent) -> bool:
	return view != null and bool(view.call("inputInteract"))


func OnMoveRange(_event: InputEvent) -> bool:
	return view != null and bool(view.call("inputToggleMoveRange"))


func OnCancel(_event: InputEvent) -> bool:
	return view != null and bool(view.call("inputCancel"))
