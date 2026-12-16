extends Node

## 输入基类（原 C# 的 IInputUnit + InputBase 在 GD 里合成一层）。
## GDScript 没有接口：契约由 InputService.register 的 has_method 认；
## 标准写法是继承本类覆写 _on_xxx，已经有父类的节点实现同名四个方法也能直接注册。
## 子类不覆写的动作落回本类的 false，路由继续找下一顺位。

const INPUT_MODEL := preload("res://Assets/Scripts/Input/InputModel.gd")

## 由 InputService 注册时注入，给需要跨模块广播的单元用。
var bus: EventBus = null


func InputStage() -> int:
	return INPUT_MODEL.STAGE_UNHANDLED


func InputPriority() -> int:
	return INPUT_MODEL.PRIORITY_BASE


## 默认跟着节点在不在树里；界面类单元自己再叠加“可见/加载完”等条件。
func InputActive() -> bool:
	return is_inside_tree()


func BindEvents(events: EventBus) -> void:
	bus = events


## 只翻译键盘。要接管鼠标/触摸的单元直接覆写本方法，路由会把所有事件都送进来。
func HandleInput(event: InputEvent) -> bool:
	var _action := INPUT_MODEL.ActionOf(event)
	if _action == &"":
		return false
	return _on_action(_action, event)


func OnAction(action: StringName, event: InputEvent) -> bool:
	match action:
		INPUT_MODEL.ACTION_CANCEL:
			return _on_cancel(event)
		INPUT_MODEL.ACTION_MAP:
			return _on_map(event)
		INPUT_MODEL.ACTION_CHARACTER:
			return _on_character(event)
		INPUT_MODEL.ACTION_TEAM_EDIT:
			return _on_team_edit(event)
		INPUT_MODEL.ACTION_INTERACT:
			return _on_interact(event)
		INPUT_MODEL.ACTION_MOVE_RANGE:
			return _on_move_range(event)
		INPUT_MODEL.ACTION_CONFIRM:
			return _on_confirm(event)
	return false


func OnCancel(_event: InputEvent) -> bool:
	return false


func OnMap(_event: InputEvent) -> bool:
	return false


func OnCharacter(_event: InputEvent) -> bool:
	return false


func OnTeamEdit(_event: InputEvent) -> bool:
	return false


func OnInteract(_event: InputEvent) -> bool:
	return false


func OnMoveRange(_event: InputEvent) -> bool:
	return false


func OnConfirm(_event: InputEvent) -> bool:
	return false
