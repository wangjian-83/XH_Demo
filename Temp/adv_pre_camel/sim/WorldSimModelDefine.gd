class_name WorldSimModel
extends RefCounted

# WorldSim 协议常量（E2-S1）,世界专属命令,事件,状态键,错误码与 RNG 流 .

# 常量: protocol .
const PROTOCOL := preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")

# 状态文档版本（与 B4 RunSnapshot 的 v=1 对齐） .
const STATE_VERSION := 1


# 世界专属命令 kinds（视图 → 权威） .
const WCMD_HERO_STEP := "heroStep"
# 常量: wcmd英雄settle .
const WCMD_HERO_SETTLE := "heroSettle"
# 常量: wcmd英雄teleport .
const WCMD_HERO_TELEPORT := "heroTeleport"
# 常量: wcmd控制切换 .
const WCMD_CONTROL_SWITCH := "controlSwitch"
# 常量: wcmdmemberai .
const WCMD_MEMBER_AI := "memberAi"
# S4,分离队员走一步上报（跟随件由视图控制器推进，落格归 sim） .
const WCMD_MEMBER_STEP := "memberStep"
# 常量: wcmd挖掘 .
const WCMD_DIG := "dig"
# 常量: wcmdgathercancel .
const WCMD_GATHER_CANCEL := "gatherCancel"
# 常量: wcmddialogue .
const WCMD_DIALOGUE := "dialogue"
# 常量: wcmdemotion .
const WCMD_EMOTION := "emotion"
# 常量: wcmdspawn .
const WCMD_SPAWN := "spawn"
# 常量: wcmddespawn .
const WCMD_DESPAWN := "despawn"
# 常量: wcmdtrigger天灾 .
const WCMD_TRIGGER_DISASTER := "TriggerDisaster"
# 常量: wcmd设置天气 .
const WCMD_SET_WEATHER := "SetWeather"
# 常量: wcmd战斗finished .
const WCMD_BATTLE_FINISHED := "BattleFinished"
# 常量: wcmdquery移动范围 .
const WCMD_QUERY_MOVE_RANGE := "QueryMoveRange"
# 常量: wcmdquery路径 .
const WCMD_QUERY_PATH := "query_path"
# 常量: wcmd快照 .
const WCMD_SNAPSHOT := "snapshot"
# 常量: wcmd加载checkpoint .
const WCMD_LOAD_CHECKPOINT := "LoadCheckpoint"
# S3,雾/时钟命令（视图与探针的显式入口 .
const WCMD_REVEAL := "reveal"
# 常量: wcmd揭示buildings .
const WCMD_REVEAL_BUILDINGS := "RevealBuildings"
# 常量: wcmd时钟控制 .
const WCMD_CLOCK_CONTROL := "clockControl"
# 常量: wcmd制造capability .
const WCMD_CRAFT_CAPABILITY := "craftCapability"


# 事件 kinds（权威 → 视图） .
const WEVT_OBJECT_ADDED := "ObjectAdded"
# 常量: wevt物件removed .
const WEVT_OBJECT_REMOVED := "ObjectRemoved"
# 常量: wevt物件moved .
const WEVT_OBJECT_MOVED := "ObjectMoved"
# 常量: wevt占地changed .
const WEVT_FOOTPRINT_CHANGED := "FootprintChanged"
# 常量: wevt英雄moved .
const WEVT_HERO_MOVED := "heroMoved"
# 常量: wevt英雄路径started .
const WEVT_HERO_PATH_STARTED := "heroPathStarted"
# 常量: wevt英雄路径finished .
const WEVT_HERO_PATH_FINISHED := "heroPathFinished"
# 常量: wevt英雄受阻 .
const WEVT_HERO_BLOCKED := "heroBlocked"
# 常量: wevtmembermoved .
const WEVT_MEMBER_MOVED := "memberMoved"
# 常量: wevt英雄眩晕开始 .
const WEVT_HERO_STUN_START := "heroStunStart"
# 常量: wevt英雄眩晕end .
const WEVT_HERO_STUN_END := "heroStunEnd"
# 常量: wevtunitstunned .
const WEVT_UNIT_STUNNED := "unitStunned"
# 常量: wevt怪物步进 .
const WEVT_MONSTER_STEP := "monsterStep"
# 常量: wevtNPC步进 .
const WEVT_NPC_STEP := "npcStep"
# 常量: wevtNPC朝向 .
const WEVT_NPC_FACING := "npcFacing"
# 常量: wevt迷雾revealed .
const WEVT_FOG_REVEALED := "fogRevealed"
# 常量: wevtinteraction结果 .
const WEVT_INTERACTION_RESULT := "interactionResult"
# 常量: wevtinteractiontimed开始 .
const WEVT_INTERACTION_TIMED_BEGIN := "interactionTimedBegin"
# 常量: wevtinteractiontimedend .
const WEVT_INTERACTION_TIMED_END := "interactionTimedEnd"
# 常量: wevt战斗request .
const WEVT_BATTLE_REQUEST := "battleRequest"
# 常量: wevt怪物died .
const WEVT_MONSTER_DIED := "MONSTERDIED"
# 常量: wevtNPCtalk .
const WEVT_NPC_TALK := "npcTalk"
# 常量: wevtemotion .
const WEVT_EMOTION := "emotion"
# 常量: wevtresourcegathered .
const WEVT_RESOURCE_GATHERED := "RESOURCEGATHERED"
# 常量: wevt世界event文本 .
const WEVT_WORLD_EVENT_TEXT := "worldEventText"
# 常量: wevt时钟daychanged .
const WEVT_CLOCK_DAY_CHANGED := "CLOCKDAYCHANGED"
# 常量: wevt时钟分钟changed .
const WEVT_CLOCK_MINUTE_CHANGED := "clockMinuteChanged"
# 常量: wevt时钟runningchanged .
const WEVT_CLOCK_RUNNING_CHANGED := "CLOCKRUNNINGCHANGED"
# 常量: wevt天气changed .
const WEVT_WEATHER_CHANGED := "weatherChanged"
# 常量: wevt天灾started .
const WEVT_DISASTER_STARTED := "disasterStarted"
# 常量: wevt天灾ended .
const WEVT_DISASTER_ENDED := "disasterEnded"
# 常量: wevtrespawned .
const WEVT_RESPAWNED := "respawned"
# 常量: wevtnotice .
const WEVT_NOTICE := "notice"


# 状态键（hero / objects / clock / fog 用 E1 的 Protocol.STATE_*） .
const WKEY_V := "v"
# 常量: wkeyrun .
const WKEY_RUN := "run"
# 常量: wkeyconfig .
const WKEY_CONFIG := "config"
# 常量: wkey地图 .
const WKEY_MAP := "map"
# 常量: wkeyparty .
const WKEY_PARTY := "party"
# 常量: wkeyNPC .
const WKEY_NPCS := "npcs"
# 常量: wkeymonsters .
const WKEY_MONSTERS := "monsters"
# 常量: wkeyresources .
const WKEY_RESOURCES := "resources"
# 常量: wkey天气 .
const WKEY_WEATHER := "weather"
# 常量: wkeydisasters .
const WKEY_DISASTERS := "disasters"
# 常量: wkey世界events .
const WKEY_WORLD_EVENTS := "WorldEvents"
# 常量: wkey遭遇 .
const WKEY_ENCOUNTER := "encounter"
# 常量: wkeyflags .
const WKEY_FLAGS := "flags"
# 常量: wkey制造capabilities .
const WKEY_CRAFT_CAPABILITIES := "CraftCapabilities"
# 常量: wkeyrng .
const WKEY_RNG := "rng"


# 揭雾半径（S3）,默认每步 6 格,开局那一次 4 格 .
const WREVEAL_RADIUS_DEFAULT := 6
# 常量: wreveal开始radius .
const WREVEAL_START_RADIUS := 4


# 行走网格分帧阶段（S2）,规则与游标都在 sim，视图只按阶段配读条文字 .
const WGRID_STAGE_IDLE := "idle"
# 常量: wgridstage水 .
const WGRID_STAGE_WATER := "water"
# 常量: wgridstage地形 .
const WGRID_STAGE_TERRAIN := "terrain"
# 常量: wgridstage物件 .
const WGRID_STAGE_OBJECTS := "objects"
# 常量: wgridstageroads .
const WGRID_STAGE_ROADS := "roads"
# 常量: wgridstagedone .
const WGRID_STAGE_DONE := "done"


# 命令错误码固定（plan §3.3） .
const ERR_BAD_COMMAND := "badCommand"
# 常量: errnotloaded .
const ERR_NOT_LOADED := "notLoaded"
# 常量: errout的范围 .
const ERR_OUT_OF_RANGE := "outOfRange"
# 常量: err受阻 .
const ERR_BLOCKED := "blocked"
# 常量: errno路径 .
const ERR_NO_PATH := "noPath"
# 常量: errno目标 .
const ERR_NO_TARGET := "noTarget"
# 常量: errbusy .
const ERR_BUSY := "busy"
# 常量: err战斗busy .
const ERR_BATTLE_BUSY := "battleBusy"
# 常量: errstalerev .
const ERR_STALE_REV := "staleRev"
# 常量: errnotowner .
const ERR_NOT_OWNER := "notOwner"
# 常量: errnotimplemented .
const ERR_NOT_IMPLEMENTED := "NotImplemented"

# 错误码 → 稳定数字（返回字典的 code 字段） .
const ERROR_CODE := {
	"": 0,
	"badCommand": 1,
	"notLoaded": 2,
	"outOfRange": 3,
	"blocked": 4,
	"noPath": 5,
	"noTarget": 6,
	"busy": 7,
	"battleBusy": 8,
	"staleRev": 9,
	"notOwner": 10,
	"NotImplemented": 11,
}


# RNG 流,seed 由 run seed 派生，tick / 命令一律不用全局随机 .
const RNG_MAP := "map"
# 常量: rngai .
const RNG_AI := "ai"
# 常量: rngevents .
const RNG_EVENTS := "events"
# 常量: rng天灾 .
const RNG_DISASTER := "disaster"
# 常量: rngstreams .
const RNG_STREAMS := ["map", "ai", "events", "disaster"]
# 派生偏移固定写死,同 run seed 在任何机器/进程都得同一条流 .
const RNG_SEED_OFFSETS := {
	"map": 0x51ED270B,
	"ai": 0x9E3779B9,
	"events": 0x85EBCA6B,
	"disaster": 0xC2B2AE35,
}


# code的 .
static func CodeOf(err: String) -> int:
	return int(ERROR_CODE.get(err, -1))


# 已知命令全集（E1 + 世界专属）,用于区分 bad_command（不认识）与 not_implemented（认识未实现） .
static func KnownCmdKinds() -> Array:
	return [
		PROTOCOL.CMD_MOVE, PROTOCOL.CMD_INTERACT, PROTOCOL.CMD_USE_SKILL, PROTOCOL.CMD_TICK,
		WCMD_HERO_STEP, WCMD_HERO_SETTLE, WCMD_HERO_TELEPORT,
		WCMD_CONTROL_SWITCH, WCMD_MEMBER_AI, WCMD_MEMBER_STEP,
		WCMD_DIG, WCMD_GATHER_CANCEL,
		WCMD_DIALOGUE, WCMD_EMOTION, WCMD_SPAWN, WCMD_DESPAWN,
		WCMD_TRIGGER_DISASTER, WCMD_SET_WEATHER, WCMD_BATTLE_FINISHED,
		WCMD_QUERY_MOVE_RANGE, WCMD_QUERY_PATH,
		WCMD_SNAPSHOT, WCMD_LOAD_CHECKPOINT,
		WCMD_REVEAL, WCMD_REVEAL_BUILDINGS, WCMD_CLOCK_CONTROL,
		WCMD_CRAFT_CAPABILITY,
	]


# 是否knowncmd .
static func IsKnownCmd(kind: String) -> bool:
	return kind in KnownCmdKinds()
