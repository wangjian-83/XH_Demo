class_name WorldSimModel
extends RefCounted

## WorldSim 协议常量（E2-S1）：世界专属命令、事件、状态键、错误码与 RNG 流。
## E1 的 AuthorityModel 基础常量（CMD_MOVE / CMD_INTERACT / STATE_HERO / STATE_CLOCK ...）
## 继续按原名直接复用，本文件只补世界专属项，统一 WCMD_ / WEVT_ / WKEY_ 前缀避免抢名。
## 纯常量 + 纯函数：无模块引用、无场景依赖（scene-free）。

const PROTOCOL := preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")

## 状态文档版本（与 B4 RunSnapshot 的 v=1 对齐）。
const STATE_VERSION := 1


## 世界专属命令 kinds（视图 → 权威）。
## move / interact / use_skill / tick 用 E1 的 Protocol.CMD_*，这里不重定义。
const WCMD_HERO_STEP := "heroStep"
const WCMD_HERO_SETTLE := "heroSettle"
const WCMD_HERO_TELEPORT := "heroTeleport"
const WCMD_CONTROL_SWITCH := "controlSwitch"
const WCMD_MEMBER_AI := "memberAi"
## S4：分离队员走一步上报（跟随件由视图控制器推进，落格归 sim）。
const WCMD_MEMBER_STEP := "memberStep"
const WCMD_DIG := "dig"
const WCMD_GATHER_CANCEL := "gatherCancel"
const WCMD_DIALOGUE := "dialogue"
const WCMD_EMOTION := "emotion"
const WCMD_SPAWN := "spawn"
const WCMD_DESPAWN := "despawn"
const WCMD_TRIGGER_DISASTER := "TriggerDisaster"
const WCMD_SET_WEATHER := "SetWeather"
const WCMD_BATTLE_FINISHED := "BattleFinished"
const WCMD_QUERY_MOVE_RANGE := "QueryMoveRange"
const WCMD_QUERY_PATH := "query_path"
const WCMD_SNAPSHOT := "snapshot"
const WCMD_LOAD_CHECKPOINT := "LoadCheckpoint"
## S3：雾/时钟命令（视图与探针的显式入口；规则全在 sim）。
const WCMD_REVEAL := "reveal"
const WCMD_REVEAL_BUILDINGS := "RevealBuildings"
const WCMD_CLOCK_CONTROL := "clockControl"
const WCMD_CRAFT_CAPABILITY := "craftCapability"


## 事件 kinds（权威 → 视图）。
## E1 实物只有 state_changed / object_added / object_removed，其余两个基础事件暂放这里；
## added/removed 给视图一份同值别名，视图不用为事件名再引 E1 文件。
const WEVT_OBJECT_ADDED := "ObjectAdded"
const WEVT_OBJECT_REMOVED := "ObjectRemoved"
const WEVT_OBJECT_MOVED := "ObjectMoved"
const WEVT_FOOTPRINT_CHANGED := "FootprintChanged"
const WEVT_HERO_MOVED := "heroMoved"
const WEVT_HERO_PATH_STARTED := "heroPathStarted"
const WEVT_HERO_PATH_FINISHED := "heroPathFinished"
const WEVT_HERO_BLOCKED := "heroBlocked"
const WEVT_MEMBER_MOVED := "memberMoved"
const WEVT_HERO_STUN_START := "heroStunStart"
const WEVT_HERO_STUN_END := "heroStunEnd"
const WEVT_UNIT_STUNNED := "unitStunned"
const WEVT_MONSTER_STEP := "monsterStep"
const WEVT_NPC_STEP := "npcStep"
const WEVT_NPC_FACING := "npcFacing"
const WEVT_FOG_REVEALED := "fogRevealed"
const WEVT_INTERACTION_RESULT := "interactionResult"
const WEVT_INTERACTION_TIMED_BEGIN := "interactionTimedBegin"
const WEVT_INTERACTION_TIMED_END := "interactionTimedEnd"
const WEVT_BATTLE_REQUEST := "battleRequest"
const WEVT_MONSTER_DIED := "MONSTERDIED"
const WEVT_NPC_TALK := "npcTalk"
const WEVT_EMOTION := "emotion"
const WEVT_RESOURCE_GATHERED := "RESOURCEGATHERED"
const WEVT_WORLD_EVENT_TEXT := "worldEventText"
const WEVT_CLOCK_DAY_CHANGED := "CLOCKDAYCHANGED"
const WEVT_CLOCK_MINUTE_CHANGED := "clockMinuteChanged"
const WEVT_CLOCK_RUNNING_CHANGED := "CLOCKRUNNINGCHANGED"
const WEVT_WEATHER_CHANGED := "weatherChanged"
const WEVT_DISASTER_STARTED := "disasterStarted"
const WEVT_DISASTER_ENDED := "disasterEnded"
const WEVT_RESPAWNED := "respawned"
const WEVT_NOTICE := "notice"


## 状态键（hero / objects / clock / fog 用 E1 的 Protocol.STATE_*）。
const WKEY_V := "v"
const WKEY_RUN := "run"
const WKEY_CONFIG := "config"
const WKEY_MAP := "map"
const WKEY_PARTY := "party"
const WKEY_NPCS := "npcs"
const WKEY_MONSTERS := "monsters"
const WKEY_RESOURCES := "resources"
const WKEY_WEATHER := "weather"
const WKEY_DISASTERS := "disasters"
const WKEY_WORLD_EVENTS := "WorldEvents"
const WKEY_ENCOUNTER := "encounter"
const WKEY_FLAGS := "flags"
const WKEY_CRAFT_CAPABILITIES := "CraftCapabilities"
const WKEY_RNG := "rng"


## 揭雾半径（S3）：默认每步 6 格、开局那一次 4 格；Editor 的 tuning 可覆盖默认值。
## 与 fog_minimap_layer 的展示常量同口径，规则判定只认这里的数。
const WREVEAL_RADIUS_DEFAULT := 6
const WREVEAL_START_RADIUS := 4


## 行走网格分帧阶段（S2）：规则与游标都在 sim，视图只按阶段配读条文字。
const WGRID_STAGE_IDLE := "idle"
const WGRID_STAGE_WATER := "water"
const WGRID_STAGE_TERRAIN := "terrain"
const WGRID_STAGE_OBJECTS := "objects"
const WGRID_STAGE_ROADS := "roads"
const WGRID_STAGE_DONE := "done"


## 命令错误码固定（plan §3.3）；not_implemented 只用于“kind 已知、本轮尚未实现”。
const ERR_BAD_COMMAND := "badCommand"
const ERR_NOT_LOADED := "notLoaded"
const ERR_OUT_OF_RANGE := "outOfRange"
const ERR_BLOCKED := "blocked"
const ERR_NO_PATH := "noPath"
const ERR_NO_TARGET := "noTarget"
const ERR_BUSY := "busy"
const ERR_BATTLE_BUSY := "battleBusy"
const ERR_STALE_REV := "staleRev"
const ERR_NOT_OWNER := "notOwner"
const ERR_NOT_IMPLEMENTED := "NotImplemented"

## 错误码 → 稳定数字（返回字典的 code 字段）；探针会核对每个 ERR_* 都能取到正数。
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


## RNG 流：seed 由 run seed 派生，tick / 命令一律不用全局随机。
const RNG_MAP := "map"
const RNG_AI := "ai"
const RNG_EVENTS := "events"
const RNG_DISASTER := "disaster"
const RNG_STREAMS := ["map", "ai", "events", "disaster"]
## 派生偏移固定写死：同 run seed 在任何机器/进程都得同一条流。
const RNG_SEED_OFFSETS := {
	"map": 0x51ED270B,
	"ai": 0x9E3779B9,
	"events": 0x85EBCA6B,
	"disaster": 0xC2B2AE35,
}


static func CodeOf(err: String) -> int:
	return int(ERROR_CODE.get(err, -1))


## 已知命令全集（E1 + 世界专属）：用于区分 bad_command（不认识）与 not_implemented（认识未实现）。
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


static func IsKnownCmd(kind: String) -> bool:
	return kind in KnownCmdKinds()
