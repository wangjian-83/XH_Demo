# 输入词表 , 动作名，通道，顺位，InputMap 名字与默认键位 .
extends RefCounted

# 取消 / 返回 .
const ACTION_CANCEL := &"cancel"
# 打开大地图 .
const ACTION_MAP := &"map"
# 打开角色面板 .
const ACTION_CHARACTER := &"character"
# 切换队伍编辑 .
const ACTION_TEAM_EDIT := &"teamEdit"
# 切换队伍槽 .
const ACTION_TEAM_SLOT := &"teamSlot"
# 交互 .
const ACTION_INTERACT := &"interact"
# 切换移动范围 .
const ACTION_MOVE_RANGE := &"moveRange"
# 确认 .
const ACTION_CONFIRM := &"confirm"
# 打开任务详情 .
const ACTION_QUEST := &"quest"
# 打开天赋面板 .
const ACTION_TALENT := &"talent"
# 打开心法面板 .
const ACTION_HEART_METHOD := &"heartMethod"
# 向左移动 .
const ACTION_MOVE_LEFT := &"moveLeft"
# 向右移动 .
const ACTION_MOVE_RIGHT := &"moveRight"
# 向上移动 .
const ACTION_MOVE_UP := &"moveUp"
# 向下移动 .
const ACTION_MOVE_DOWN := &"moveDown"

# 动作到 InputMap 动作名的映射 .
const INPUT_ACTION_NAMES := {
	# 每个动作对应的输入映射名称 .
	ACTION_CANCEL: &"gameCancel",
	ACTION_MAP: &"gameMap",
	ACTION_CHARACTER: &"gameCharacter",
	ACTION_TEAM_EDIT: &"gameTeamEdit",
	ACTION_TEAM_SLOT: &"gameTeamSlot",
	ACTION_INTERACT: &"gameInteract",
	ACTION_MOVE_RANGE: &"gameMoveRange",
	# 界面操作和方向键的输入映射名 .
	ACTION_CONFIRM: &"gameConfirm",
	ACTION_QUEST: &"gameQuest",
	ACTION_TALENT: &"gameTalent",
	ACTION_HEART_METHOD: &"gameHeartMethod",
	ACTION_MOVE_LEFT: &"gameMoveLeft",
	ACTION_MOVE_RIGHT: &"gameMoveRight",
	ACTION_MOVE_UP: &"gameMoveUp",
	ACTION_MOVE_DOWN: &"gameMoveDown",
}

# 离散动作列表 .
const DISCRETE_ACTIONS := [
	ACTION_CANCEL, ACTION_MAP, ACTION_CHARACTER, ACTION_TEAM_EDIT, ACTION_TEAM_SLOT, ACTION_INTERACT,
	ACTION_MOVE_RANGE, ACTION_CONFIRM, ACTION_QUEST, ACTION_TALENT, ACTION_HEART_METHOD,
]
# 移动动作列表 .
const MOVE_ACTIONS := [
	ACTION_MOVE_LEFT, ACTION_MOVE_RIGHT, ACTION_MOVE_UP, ACTION_MOVE_DOWN,
]
# 全部动作的展示与遍历顺序 .
const ACTION_ORDER := [
	ACTION_CANCEL, ACTION_MAP, ACTION_CHARACTER, ACTION_TEAM_EDIT, ACTION_TEAM_SLOT, ACTION_INTERACT,
	ACTION_MOVE_RANGE, ACTION_CONFIRM, ACTION_QUEST, ACTION_TALENT, ACTION_HEART_METHOD,
	ACTION_MOVE_LEFT, ACTION_MOVE_RIGHT, ACTION_MOVE_UP, ACTION_MOVE_DOWN,
]

# 动作到中文标签 .
const ACTION_LABELS := {
	# 动作在界面上的中文显示名 .
	ACTION_CANCEL: "取消 / 返回",
	ACTION_MAP: "大地图",
	ACTION_CHARACTER: "角色",
	ACTION_TEAM_EDIT: "队伍编辑",
	ACTION_TEAM_SLOT: "切换队伍（1~0）",
	ACTION_INTERACT: "交互",
	ACTION_MOVE_RANGE: "移动范围",
	ACTION_CONFIRM: "攻击确认",
	# 面板与移动动作的中文显示名 .
	ACTION_QUEST: "任务详情",
	ACTION_TALENT: "天赋",
	ACTION_HEART_METHOD: "心法",
	ACTION_MOVE_LEFT: "向左",
	ACTION_MOVE_RIGHT: "向右",
	ACTION_MOVE_UP: "向上",
	ACTION_MOVE_DOWN: "向下",
}

# 动作到默认物理键位 .
const DEFAULT_KEYS := {
	ACTION_CANCEL: [KEY_ESCAPE],
	ACTION_MAP: [KEY_M],
	ACTION_CHARACTER: [KEY_B],
	ACTION_TEAM_EDIT: [KEY_T],
	# 1~0 十个快捷槽，下标即队伍槽下标 .
	ACTION_TEAM_SLOT: [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0],
	# 交互，移动范围和面板动作的默认键位 .
	ACTION_INTERACT: [KEY_E],
	ACTION_MOVE_RANGE: [KEY_A],
	ACTION_CONFIRM: [KEY_SPACE],
	ACTION_QUEST: [KEY_L],
	ACTION_TALENT: [KEY_I],
	ACTION_HEART_METHOD: [KEY_J],
	# 方向移动同时支持字母键和方向键 .
	ACTION_MOVE_LEFT: [KEY_A, KEY_LEFT],
	ACTION_MOVE_RIGHT: [KEY_D, KEY_RIGHT],
	ACTION_MOVE_UP: [KEY_W, KEY_UP],
	ACTION_MOVE_DOWN: [KEY_S, KEY_DOWN],
}

# 允许跨动作共存的双绑 .
const ALLOWED_KEY_PAIRS := [
	[ACTION_MOVE_RANGE, ACTION_MOVE_LEFT],
]

# GUI 之前的输入通道 .
const STAGE_PRE_GUI := 0
# GUI 之后的输入通道 .
const STAGE_UNHANDLED := 1

# 基础顺位 .
const PRIORITY_BASE := 0
# 房间顺位 .
const PRIORITY_ROOM := 40
# UI 顺位 .
const PRIORITY_UI := 50
# 世界顺位 .
const PRIORITY_WORLD := 60
# 浮层顺位 .
const PRIORITY_OVERLAY := 100
# 改键监听顺位 .
const PRIORITY_CAPTURE := 200


# 取动作对应的 InputMap 动作名 .
static func InputActionName(action: StringName) -> StringName:
	return INPUT_ACTION_NAMES.get(action, &"")


# 取按键对应的队伍槽下标 , 不是那排键返回 -1 .
static func TeamSlotIndexOf(event: InputEvent) -> int:
	if not (event is InputEventKey):
		return -1
	# 转成按键事件 .
	var _key := event as InputEventKey
	# 物理键码或逻辑键码 .
	var _code := _key.physical_keycode if _key.physical_keycode != 0 else _key.keycode
	return (DEFAULT_KEYS[ACTION_TEAM_SLOT] as Array).find(_code)


# 取动作的中文标签 .
static func ActionLabel(action: StringName) -> String:
	return str(ACTION_LABELS.get(action, action))


# 把键码翻译成可读键名 .
static func KeyLabel(code: int) -> String:
	match code:
		# 特殊键显示为常用符号名称 .
		KEY_ESCAPE:
			return "Esc"
		KEY_SPACE:
			return "空格"
		# 方向键显示为箭头 .
		KEY_LEFT:
			return "←"
		KEY_RIGHT:
			return "→"
		KEY_UP:
			return "↑"
		KEY_DOWN:
			return "↓"
	return OS.get_keycode_string(code)


# 取动作默认键位的槽数 .
static func DefaultSlotCount(action: StringName) -> int:
	return (DEFAULT_KEYS.get(action, []) as Array).size()


# 判断某键是否允许同时绑在两个动作上 .
static func AllowsSharedKey(action: StringName, other: StringName, keycode: int) -> bool:
	if keycode != KEY_A:
		return false
	# 检查允许共享的键对 .
	for _pair in ALLOWED_KEY_PAIRS:
		if (_pair[0] == action and _pair[1] == other) or (_pair[0] == other and _pair[1] == action):
			return true
	return false


# 把一条按键事件翻译成动作 .
static func ActionOf(event: InputEvent) -> StringName:
	if not (event is InputEventKey):
		return &""
	# 转成按键事件 .
	var _key := event as InputEventKey
	if not _key.pressed or _key.echo:
		return &""
	# 遍历离散动作 .
	for _action in DISCRETE_ACTIONS:
		# 对应 InputMap 动作名 .
		var _actionName := InputActionName(_action)
		if InputMap.has_action(_actionName) and event.is_action_pressed(_actionName):
			return _action
	return &""
