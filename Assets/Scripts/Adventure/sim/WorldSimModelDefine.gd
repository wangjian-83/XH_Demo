class_name WorldSimModel
extends RefCounted

# 世界模拟用到的常量：命令，事件，状态键，错误码和随机流名称。

# 预加载公共常量脚本，复用里面的通用命令名和状态键。
const PROTOCOL := preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")

# 状态数据的版本号，固定是 1。
const STATE_VERSION := 1


# 世界专属命令类型, 由视图发给权威 .
const WCMD_HERO_STEP := "heroStep"
# 英雄落地结算命令 .
const WCMD_HERO_SETTLE := "heroSettle"
# 英雄瞬移命令 .
const WCMD_HERO_TELEPORT := "heroTeleport"
# 切换当前操控角色的命令 .
const WCMD_CONTROL_SWITCH := "controlSwitch"
# 设置队员自动行动开关的命令 .
const WCMD_MEMBER_AI := "memberAi"
# S4 分离队员走一步上报, 跟随件由视图控制器推进, 落格由 sim 决定 .
const WCMD_MEMBER_STEP := "memberStep"
# 挖掘命令 .
const WCMD_DIG := "dig"
# 取消采集命令 .
const WCMD_GATHER_CANCEL := "gatherCancel"
# 对话交互命令 .
const WCMD_DIALOGUE := "dialogue"
# 表情动作命令 .
const WCMD_EMOTION := "emotion"
# 生成物件命令 .
const WCMD_SPAWN := "spawn"
# 移除物件命令 .
const WCMD_DESPAWN := "despawn"
# 触发天灾命令 .
const WCMD_TRIGGER_DISASTER := "triggerDisaster"
# 设置天气命令 .
const WCMD_SET_WEATHER := "setWeather"
# 战斗结束回传命令 .
const WCMD_BATTLE_FINISHED := "battleFinished"
# 查询可移动范围命令 .
const WCMD_QUERY_MOVE_RANGE := "queryMoveRange"
# 查询寻路路径命令 .
const WCMD_QUERY_PATH := "queryPath"
# 请求当前世界快照命令 .
const WCMD_SNAPSHOT := "snapshot"
# 加载存档检查点命令 .
const WCMD_LOAD_CHECKPOINT := "loadCheckpoint"
# 揭雾和时钟相关的命令，是界面和测试用的入口。
const WCMD_REVEAL := "reveal"
# 揭示建筑的命令 .
const WCMD_REVEAL_BUILDINGS := "revealBuildings"
# 控制时钟暂停和继续的命令 .
const WCMD_CLOCK_CONTROL := "clockControl"
# 上报制作能力的命令 .
const WCMD_CRAFT_CAPABILITY := "craftCapability"


# 事件类型, 由权威发给视图 .
const WEVT_OBJECT_ADDED := "objectAdded"
# 物件被移除的事件 .
const WEVT_OBJECT_REMOVED := "objectRemoved"
# 物件位置变化的事件 .
const WEVT_OBJECT_MOVED := "objectMoved"
# 物件占地范围变化的事件 .
const WEVT_FOOTPRINT_CHANGED := "footprintChanged"
# 英雄移动的事件 .
const WEVT_HERO_MOVED := "heroMoved"
# 英雄开始沿路径行走的事件 .
const WEVT_HERO_PATH_STARTED := "heroPathStarted"
# 英雄沿路径行走结束的事件 .
const WEVT_HERO_PATH_FINISHED := "heroPathFinished"
# 英雄移动受阻的事件 .
const WEVT_HERO_BLOCKED := "heroBlocked"
# 队员移动的事件 .
const WEVT_MEMBER_MOVED := "memberMoved"
# 英雄开始眩晕的事件 .
const WEVT_HERO_STUN_START := "heroStunStart"
# 英雄眩晕结束的事件 .
const WEVT_HERO_STUN_END := "heroStunEnd"
# 单位被眩晕的事件 .
const WEVT_UNIT_STUNNED := "unitStunned"
# 怪物移动一步的事件 .
const WEVT_MONSTER_STEP := "monsterStep"
# NPC 移动一步的事件 .
const WEVT_NPC_STEP := "npcStep"
# NPC 朝向变化的事件 .
const WEVT_NPC_FACING := "npcFacing"
# 迷雾格子被揭示的事件 .
const WEVT_FOG_REVEALED := "fogRevealed"
# 交互请求返回结果的事件 .
const WEVT_INTERACTION_RESULT := "interactionResult"
# 计时交互开始的事件 .
const WEVT_INTERACTION_TIMED_BEGIN := "interactionTimedBegin"
# 计时交互结束的事件 .
const WEVT_INTERACTION_TIMED_END := "interactionTimedEnd"
# 请求进入战斗的事件 .
const WEVT_BATTLE_REQUEST := "battleRequest"
# 怪物死亡的事件 .
const WEVT_MONSTER_DIED := "monsterDied"
# NPC 发起对话的事件 .
const WEVT_NPC_TALK := "npcTalk"
# 单位表情动作的事件 .
const WEVT_EMOTION := "emotion"
# 资源采集完成的事件 .
const WEVT_RESOURCE_GATHERED := "resourceGathered"
# 世界事件文字提示的事件 .
const WEVT_WORLD_EVENT_TEXT := "worldEventText"
# 时钟跨天的事件 .
const WEVT_CLOCK_DAY_CHANGED := "clockDayChanged"
# 时钟分钟变化的事件 .
const WEVT_CLOCK_MINUTE_CHANGED := "clockMinuteChanged"
# 时钟运行状态变化的事件 .
const WEVT_CLOCK_RUNNING_CHANGED := "clockRunningChanged"
# 天气变化的事件 .
const WEVT_WEATHER_CHANGED := "weatherChanged"
# 天灾开始的事件 .
const WEVT_DISASTER_STARTED := "disasterStarted"
# 天灾结束的事件 .
const WEVT_DISASTER_ENDED := "disasterEnded"
# 怪物重新刷出的事件 .
const WEVT_RESPAWNED := "respawned"
# 通用提示通知的事件 .
const WEVT_NOTICE := "notice"


# 状态数据里的键名，hero，objects，clock，fog 沿用公共常量里的 STATE 系列。
const WKEY_V := "v"
# 跑局基础信息键 .
const WKEY_RUN := "run"
# 世界配置键 .
const WKEY_CONFIG := "config"
# 地图数据键 .
const WKEY_MAP := "map"
# 队伍数据键 .
const WKEY_PARTY := "party"
# NPC 列表键 .
const WKEY_NPCS := "npcs"
# 怪物列表键 .
const WKEY_MONSTERS := "monsters"
# 资源点列表键 .
const WKEY_RESOURCES := "resources"
# 天气状态键 .
const WKEY_WEATHER := "weather"
# 天灾列表键 .
const WKEY_DISASTERS := "disasters"
# 世界事件列表键 .
const WKEY_WORLD_EVENTS := "worldEvents"
# 遭遇战数据键 .
const WKEY_ENCOUNTER := "encounter"
# 世界标记位键 .
const WKEY_FLAGS := "flags"
# 制作能力列表键 .
const WKEY_CRAFT_CAPABILITIES := "craftCapabilities"
# RNG 状态键 .
const WKEY_RNG := "rng"


# 揭雾半径 S3, 每步默认揭示 6 格, 开局那一次 4 格 .
const WREVEAL_RADIUS_DEFAULT := 6
# 开局揭雾的半径 .
const WREVEAL_START_RADIUS := 4


# 行走网格分帧阶段 S2, 规则和游标都在 sim 里, 视图只按阶段显示读条文字 .
const WGRID_STAGE_IDLE := "idle"
# 水面分帧阶段 .
const WGRID_STAGE_WATER := "water"
# 地形分帧阶段 .
const WGRID_STAGE_TERRAIN := "terrain"
# 物件分帧阶段 .
const WGRID_STAGE_OBJECTS := "objects"
# 道路分帧阶段 .
const WGRID_STAGE_ROADS := "roads"
# 分帧全部完成阶段 .
const WGRID_STAGE_DONE := "done"


# 命令错误码固定字符串。
const ERR_BAD_COMMAND := "badCommand"
# 错误码, 世界还未装载 .
const ERR_NOT_LOADED := "notLoaded"
# 错误码, 参数超出范围 .
const ERR_OUT_OF_RANGE := "outOfRange"
# 错误码, 目标被阻挡 .
const ERR_BLOCKED := "blocked"
# 错误码, 找不到可达路径 .
const ERR_NO_PATH := "noPath"
# 错误码, 找不到目标 .
const ERR_NO_TARGET := "noTarget"
# 错误码, 世界正忙 .
const ERR_BUSY := "busy"
# 错误码, 战斗进行中不能执行 .
const ERR_BATTLE_BUSY := "battleBusy"
# 错误码, 版本号过期需要重读状态 .
const ERR_STALE_REV := "staleRev"
# 错误码, 不是该单位的所有者 .
const ERR_NOT_OWNER := "notOwner"
# 错误码, 命令认识但尚未实现 .
const ERR_NOT_IMPLEMENTED := "notImplemented"

# 错误码到稳定数字的映射, 用作返回字典里的 code 字段 .
const ERROR_CODE := {
	"": 0,
	"badCommand": 1,
	"notLoaded": 2,
	"outOfRange": 3,
	"blocked": 4,
	"noPath": 5,
	# 各项错误码依次映射到数字, 未知错误码由调用方按负一处理 .
	"noTarget": 6,
	"busy": 7,
	"battleBusy": 8,
	"staleRev": 9,
	"notOwner": 10,
	"notImplemented": 11,
}


# RNG 流名称, seed 由跑局 seed 派生, tick 和命令一律不使用全局随机 .
const RNG_MAP := "map"
# 怪物 AI 专用的随机流 .
const RNG_AI := "ai"
# 世界事件用的随机流 .
const RNG_EVENTS := "events"
# 天灾用的随机流 .
const RNG_DISASTER := "disaster"
# 全部 RNG 流的名称列表 .
const RNG_STREAMS := ["map", "ai", "events", "disaster"]
# 派生偏移固定写死, 同一个跑局 seed 在任何机器和进程都要得到同一条流 .
const RNG_SEED_OFFSETS := {
	"map": 0x51ED270B,
	"ai": 0x9E3779B9,
	"events": 0x85EBCA6B,
	"disaster": 0xC2B2AE35,
}


# 把错误码字符串转成稳定数字, 未知错误码返回负一 .
static func CodeOf(err: String) -> int:
	return int(ERROR_CODE.get(err, -1))


# 已知命令全集, 含 E1 通用命令和世界专属命令, 用来区分不认识的 badCommand 和认识但未实现的 notImplemented .
static func KnownCmdKinds() -> Array:
	return [
		PROTOCOL.CMD_MOVE, PROTOCOL.CMD_INTERACT, PROTOCOL.CMD_USE_SKILL, PROTOCOL.CMD_TICK,
		WCMD_HERO_STEP, WCMD_HERO_SETTLE, WCMD_HERO_TELEPORT,
		WCMD_CONTROL_SWITCH, WCMD_MEMBER_AI, WCMD_MEMBER_STEP,
		WCMD_DIG, WCMD_GATHER_CANCEL,
		# 世界专属命令按名称逐个列出, 顺序不影响判断结果 .
		WCMD_DIALOGUE, WCMD_EMOTION, WCMD_SPAWN, WCMD_DESPAWN,
		WCMD_TRIGGER_DISASTER, WCMD_SET_WEATHER, WCMD_BATTLE_FINISHED,
		WCMD_QUERY_MOVE_RANGE, WCMD_QUERY_PATH,
		WCMD_SNAPSHOT, WCMD_LOAD_CHECKPOINT,
		WCMD_REVEAL, WCMD_REVEAL_BUILDINGS, WCMD_CLOCK_CONTROL,
		WCMD_CRAFT_CAPABILITY,
	]


# 判断命令类型是否属于已知命令 .
static func IsKnownCmd(kind: String) -> bool:
	return kind in KnownCmdKinds()
