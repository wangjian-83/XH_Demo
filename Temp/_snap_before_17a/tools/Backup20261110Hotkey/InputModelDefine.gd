extends RefCounted

## 输入词表：动作名、两个事件通道、单元顺位、InputMap 名字、默认键位。
## 键位只有一个来源：这里的 DEFAULT_KEYS。改键写存档 settings/keybinds，
## 开局由 InputBindings 重放进 InputMap；离散动作和移动轮询读的是同一份 InputMap。

const ACTION_CANCEL := &"cancel"
const ACTION_MAP := &"map"
const ACTION_CHARACTER := &"character"
const ACTION_TEAM_EDIT := &"teamEdit"
const ACTION_INTERACT := &"interact"
const ACTION_MOVE_RANGE := &"moveRange"
const ACTION_CONFIRM := &"confirm"
const ACTION_MOVE_LEFT := &"moveLeft"
const ACTION_MOVE_RIGHT := &"moveRight"
const ACTION_MOVE_UP := &"moveUp"
const ACTION_MOVE_DOWN := &"moveDown"

## InputMap 动作名：全部加 game_ 前缀，避免和引擎内置 ui_* 混。
const INPUT_ACTION_NAMES := {
	ACTION_CANCEL: &"gameCancel",
	ACTION_MAP: &"gameMap",
	ACTION_CHARACTER: &"gameCharacter",
	ACTION_TEAM_EDIT: &"gameTeamEdit",
	ACTION_INTERACT: &"gameInteract",
	ACTION_MOVE_RANGE: &"gameMoveRange",
	ACTION_CONFIRM: &"gameConfirm",
	ACTION_MOVE_LEFT: &"gameMoveLeft",
	ACTION_MOVE_RIGHT: &"gameMoveRight",
	ACTION_MOVE_UP: &"gameMoveUp",
	ACTION_MOVE_DOWN: &"gameMoveDown",
}

const DISCRETE_ACTIONS := [
	ACTION_CANCEL, ACTION_MAP, ACTION_CHARACTER, ACTION_TEAM_EDIT, ACTION_INTERACT,
	ACTION_MOVE_RANGE, ACTION_CONFIRM,
]
const MOVE_ACTIONS := [
	ACTION_MOVE_LEFT, ACTION_MOVE_RIGHT, ACTION_MOVE_UP, ACTION_MOVE_DOWN,
]
const ACTION_ORDER := [
	ACTION_CANCEL, ACTION_MAP, ACTION_CHARACTER, ACTION_TEAM_EDIT, ACTION_INTERACT,
	ACTION_MOVE_RANGE, ACTION_CONFIRM,
	ACTION_MOVE_LEFT, ACTION_MOVE_RIGHT, ACTION_MOVE_UP, ACTION_MOVE_DOWN,
]

const ACTION_LABELS := {
	ACTION_CANCEL: "取消 / 返回",
	ACTION_MAP: "大地图",
	ACTION_CHARACTER: "角色",
	ACTION_TEAM_EDIT: "队伍编辑",
	ACTION_INTERACT: "交互",
	ACTION_MOVE_RANGE: "移动范围",
	ACTION_CONFIRM: "攻击确认",
	ACTION_MOVE_LEFT: "向左",
	ACTION_MOVE_RIGHT: "向右",
	ACTION_MOVE_UP: "向上",
	ACTION_MOVE_DOWN: "向下",
}

## 默认键位按物理键位绑定：InputBindings 建 InputEventKey 时写 physical_keycode，
## 不随键盘布局漂。移动键两槽 = WASD 主键 + 方向键副键。
const DEFAULT_KEYS := {
	ACTION_CANCEL: [KEY_ESCAPE],
	ACTION_MAP: [KEY_M],
	ACTION_CHARACTER: [KEY_B],
	ACTION_TEAM_EDIT: [KEY_T],
	ACTION_INTERACT: [KEY_E],
	ACTION_MOVE_RANGE: [KEY_A],
	ACTION_CONFIRM: [KEY_SPACE],
	ACTION_MOVE_LEFT: [KEY_A, KEY_LEFT],
	ACTION_MOVE_RIGHT: [KEY_D, KEY_RIGHT],
	ACTION_MOVE_UP: [KEY_W, KEY_UP],
	ACTION_MOVE_DOWN: [KEY_S, KEY_DOWN],
}

## A 是唯一允许跨组共存的默认双绑：移动范围和向左按当前移动方式二选一生效。
const ALLOWED_KEY_PAIRS := [
	[ACTION_MOVE_RANGE, ACTION_MOVE_LEFT],
]

## pre = _input（GUI 之前，战斗这类要压过按钮焦点）；unhandled = _unhandled_input（GUI 之后）。
const STAGE_PRE_GUI := 0
const STAGE_UNHANDLED := 1

## 数字大的先收。节点自己的 gui_input 在 GUI 阶段，永远比这两个通道更早。
const PRIORITY_BASE := 0
const PRIORITY_ROOM := 40
const PRIORITY_UI := 50
const PRIORITY_WORLD := 60
const PRIORITY_OVERLAY := 100
## 改键监听：比所有玩法单元都先拿键。
const PRIORITY_CAPTURE := 200


static func InputActionName(action: StringName) -> StringName:
	return INPUT_ACTION_NAMES.get(action, &"")


static func ActionLabel(action: StringName) -> String:
	return str(ACTION_LABELS.get(action, action))


## 键名显示：方向键和空格用中文/符号，其余走引擎的键名。
static func KeyLabel(code: int) -> String:
	match code:
		KEY_ESCAPE:
			return "Esc"
		KEY_SPACE:
			return "空格"
		KEY_LEFT:
			return "←"
		KEY_RIGHT:
			return "→"
		KEY_UP:
			return "↑"
		KEY_DOWN:
			return "↓"
	return OS.get_keycode_string(code)


## 这个动作的默认键位有几个槽：离散动作 1 个，移动动作 2 个（主键 + 方向键）。
static func DefaultSlotCount(action: StringName) -> int:
	return (DEFAULT_KEYS.get(action, []) as Array).size()


## 这个键是否允许同时绑在当前动作与另一个动作上（只放行 A 的默认双绑）。
static func AllowsSharedKey(action: StringName, other: StringName, keycode: int) -> bool:
	if keycode != KEY_A:
		return false
	for _pair in ALLOWED_KEY_PAIRS:
		if (_pair[0] == action and _pair[1] == other) or (_pair[0] == other and _pair[1] == action):
			return true
	return false


## 把一条按键事件翻译成动作；按动作优先级找，不是按下/是重复/不是键，一律空。
static func ActionOf(event: InputEvent) -> StringName:
	if not (event is InputEventKey):
		return &""
	var _key := event as InputEventKey
	if not _key.pressed or _key.echo:
		return &""
	for _action in DISCRETE_ACTIONS:
		var _actionName := InputActionName(_action)
		if InputMap.has_action(_actionName) and event.IsActionPressed(_actionName):
			return _action
	return &""
