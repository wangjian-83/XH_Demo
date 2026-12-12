# 权威插座协议 , 统一命令、事件与状态键 .
class_name AuthorityModel
extends RefCounted

# 本地权威模式 .
const AUTH_LOCAL := "local"
# 远端权威模式 .
const AUTH_REMOTE := "remote"

# 移动命令 .
const CMD_MOVE := "move"
# 交互命令 .
const CMD_INTERACT := "interact"
# 使用技能命令 .
const CMD_USE_SKILL := "useSkill"
# 推进一拍命令 .
const CMD_TICK := "tick"

# 状态变化事件 .
const EVENT_STATE_CHANGED := "stateChanged"
# 物件新增事件 .
const EVENT_OBJECT_ADDED := "objectAdded"
# 物件移除事件 .
const EVENT_OBJECT_REMOVED := "objectRemoved"

# 英雄状态键 .
const STATE_HERO := "hero"
# 物件状态键 .
const STATE_OBJECTS := "objects"
# 时钟状态键 .
const STATE_CLOCK := "clock"
# 迷雾状态键 .
const STATE_FOG := "fog"


# 从特性开关里读权威模式 , 缺省或非法值回本地 .
static func ModeFromFlags(flags: Dictionary, key: String) -> String:
	var _value := str(flags.get(key, AUTH_LOCAL))
	if _value == AUTH_REMOTE:
		return AUTH_REMOTE
	return AUTH_LOCAL
