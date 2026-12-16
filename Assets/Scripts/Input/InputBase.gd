# 输入单元基类 , 统一动作翻译与默认处理 .
extends Node

# 输入词表 .
const INPUT_MODEL := preload("res://Assets/Scripts/Input/InputModel.gd")

# 跨模块事件总线 , 由输入服务注册时注入 .
var Bus: EventBus = null


# 默认在 GUI 之后收键 .
func InputStage() -> int:
	return INPUT_MODEL.STAGE_UNHANDLED


# 默认基础顺位 .
func InputPriority() -> int:
	return INPUT_MODEL.PRIORITY_BASE


# 默认跟着节点是否在树里 .
func InputActive() -> bool:
	return is_inside_tree()


# 注入事件总线 .
func BindEvents(events: EventBus) -> void:
	Bus = events


# 把事件翻译成动作并交给对应处理器 .
func HandleInput(event: InputEvent) -> bool:
	# 事件翻译出的动作 .
	var _action := INPUT_MODEL.ActionOf(event)
	if _action == &"":
		return false
	return OnAction(_action, event)


# 按动作分发到具体处理器 .
func OnAction(action: StringName, event: InputEvent) -> bool:
	match action:
		# 取消，地图和角色面板动作 .
		INPUT_MODEL.ACTION_CANCEL:
			return OnCancel(event)
		INPUT_MODEL.ACTION_MAP:
			return OnMap(event)
		INPUT_MODEL.ACTION_CHARACTER:
			return OnCharacter(event)
		# 队伍编辑和队伍槽位切换 .
		INPUT_MODEL.ACTION_TEAM_EDIT:
			return OnTeamEdit(event)
		INPUT_MODEL.ACTION_TEAM_SLOT:
			return OnTeamSlot(event)
		# 交互，移动范围和确认动作 .
		INPUT_MODEL.ACTION_INTERACT:
			return OnInteract(event)
		INPUT_MODEL.ACTION_MOVE_RANGE:
			return OnMoveRange(event)
		INPUT_MODEL.ACTION_CONFIRM:
			return OnConfirm(event)
		# 任务，天赋和心法面板动作 .
		INPUT_MODEL.ACTION_QUEST:
			return OnQuest(event)
		INPUT_MODEL.ACTION_TALENT:
			return OnTalent(event)
		INPUT_MODEL.ACTION_HEART_METHOD:
			return OnHeartMethod(event)
	return false


# 取消 / 返回 , 子类覆盖 .
func OnCancel(_event: InputEvent) -> bool:
	return false


# 打开大地图 , 子类覆盖 .
func OnMap(_event: InputEvent) -> bool:
	return false


# 打开角色面板 , 子类覆盖 .
func OnCharacter(_event: InputEvent) -> bool:
	return false


# 切换队伍编辑 , 子类覆盖 .
func OnTeamEdit(_event: InputEvent) -> bool:
	return false


# 切换队伍槽 , 子类覆盖 .
func OnTeamSlot(_event: InputEvent) -> bool:
	return false


# 交互 , 子类覆盖 .
func OnInteract(_event: InputEvent) -> bool:
	return false


# 切换移动范围 , 子类覆盖 .
func OnMoveRange(_event: InputEvent) -> bool:
	return false


# 确认 , 子类覆盖 .
func OnConfirm(_event: InputEvent) -> bool:
	return false


# 打开任务详情 , 子类覆盖 .
func OnQuest(_event: InputEvent) -> bool:
	return false


# 打开天赋面板 , 子类覆盖 .
func OnTalent(_event: InputEvent) -> bool:
	return false


# 打开心法面板 , 子类覆盖 .
func OnHeartMethod(_event: InputEvent) -> bool:
	return false
