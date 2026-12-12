extends Node

## 棋战 AI ctx 探针：AILogic 四个新条件（dialogueActive / mp_below / status_count_gt /
## enemyTypeBoss）在纯 ctx 下的真/假分支 + GridBattle 真的把 mp / statusCount /
## enemyBoss / dialogue 喂进 choose_action。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/BattleCtxProbe.tscn

const AILOGIC_SCRIPT := preload("res://Assets/Scripts/AI/AILogic.gd")
const GRID_SCRIPT := preload("res://Assets/Scripts/Battle/core/GridBattle.gd")


## 假 AI 服务：只记录收到的 ctx，并回一个合法出招让 _tree_ai_plan 一次走通。
class CtxCaptor:
	var calls := 0
	var lastCtx := {}

	func ChooseAction(_actor: Dictionary, context: Dictionary) -> Dictionary:
		calls += 1
		lastCtx = context.duplicate(true)
		return {"skillId": "tHit", "targetUid": "r1"}


var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestPureConditions()
	TestBattleCtxFeed()
	Finish()


# ------------------------------------------------------------------ 纯 ctx 条件

func TestPureConditions() -> void:
	print("-- 纯 ctx 条件判定")
	var _actor := {"uid": "a", "hp": 100.0, "maxHp": 100.0}

	Check(AILOGIC_SCRIPT.CheckCondition({"check": "dialogueActive"}, _actor, {"dialogue": true}, 0.3),
		"dialogueActive 真分支（ctx.dialogue=true）")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "dialogueActive"}, _actor, {"dialogue": false}, 0.3),
		"dialogueActive 假分支（ctx.dialogue=false）")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "dialogueActive"}, _actor, {}, 0.3),
		"dialogueActive 缺失落空")

	Check(AILOGIC_SCRIPT.CheckCondition({"check": "lt", "left": "mpRatio", "value": 0.3}, _actor,
		{"mp": 10.0, "maxMp": 100.0}, 0.3), "小于(法力比例) 真分支（10/100 < 0.3）")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "lt", "left": "mpRatio", "value": 0.3}, _actor,
		{"mp": 50.0, "maxMp": 100.0}, 0.3), "小于(法力比例) 假分支（50/100 >= 0.3）")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "lt", "left": "mpRatio", "value": 0.3}, _actor, {}, 0.3),
		"小于(法力比例) 缺失落空（无 ctx 当满）")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "lt", "left": "mpRatio", "value": 0.3}, _actor,
		{"mp": 0.0, "maxMp": 0.0}, 0.3), "小于(法力比例) 无蓝单位落空（max_mp=0 当满）")
	Check(AILOGIC_SCRIPT.CheckCondition({"check": "lt", "left": "mpRatio", "value": 0.3}, _actor,
		{"mp": 10.0, "maxMp": 100.0}, 0.3), "左值=法力比例 时按 0~1 写（value 0.3）")

	Check(AILOGIC_SCRIPT.CheckCondition({"check": "gt", "left": "statusCount", "value": 1}, _actor,
		{"statusCount": 2}, 0.3), "大于(状态条数) 真分支（2 > 1）")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "gt", "left": "statusCount", "value": 2}, _actor,
		{"statusCount": 2}, 0.3), "大于(状态条数) 假分支（2 不大于 2）")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "gt", "left": "statusCount", "value": 0}, _actor, {}, 0.3),
		"大于(状态条数) 缺失落空（0 > 0 不成立）")

	Check(AILOGIC_SCRIPT.CheckCondition({"check": "enemyTypeBoss"}, _actor, {"enemyBoss": true}, 0.3),
		"enemyTypeBoss 真分支（ctx.enemyBoss=true）")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "enemyTypeBoss"}, _actor, {}, 0.3),
		"enemyTypeBoss 缺失落空")
	Check(AILOGIC_SCRIPT.CheckCondition({"check": "enemyTypeRanged"}, _actor,
		{"enemyRanged": true}, 0.3), "enemyTypeRanged 真分支")
	Check(AILOGIC_SCRIPT.CheckCondition({"check": "enemyTypeHealer"}, _actor,
		{"enemyHealer": true}, 0.3), "enemyTypeHealer 真分支")

	Check(AILOGIC_SCRIPT.CheckCondition({"check": "randomChance", "value": 50}, _actor,
		{"roll": 0.1}, 0.3), "randomChance 真分支（roll 0.1 < 50%）")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "randomChance", "value": 50}, _actor,
		{"roll": 0.9}, 0.3), "randomChance 假分支（roll 0.9 >= 50%）")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "randomChance", "value": 50}, _actor, {}, 0.3),
		"randomChance 缺失落空")

	Check(AILOGIC_SCRIPT.CheckCondition({"check": "exists", "left": "status", "key": "poison"}, _actor,
		{"statusIds": ["poison", "burn"]}, 0.3), "存在(自身状态) 真分支")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "exists", "left": "status", "key": "stun"}, _actor,
		{"statusIds": ["poison"]}, 0.3), "存在(自身状态) 假分支")
	Check(AILOGIC_SCRIPT.CheckCondition({"check": "exists", "left": "targetStatus", "key": "poison"}, _actor,
		{"targetStatusIds": ["poison"]}, 0.3), "存在(目标状态) 真分支")
	Check(AILOGIC_SCRIPT.CheckCondition({"check": "exists", "left": "skill", "key": "tHit"}, _actor,
		{"readySkills": ["tHit"]}, 0.3), "存在(技能可用) 真分支")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "exists", "left": "skill", "key": "tHit"}, _actor,
		{"readySkills": []}, 0.3), "存在(技能可用) 假分支")

	Check(AILOGIC_SCRIPT.CheckCondition({"check": "gt", "left": "gold", "value": 100}, _actor,
		{"gold": 150}, 0.3), "大于(金币) 真分支")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "gt", "left": "gold", "value": 100}, _actor, {}, 0.3),
		"gold_gt 缺失落空")
	Check(AILOGIC_SCRIPT.CheckCondition({"check": "gt", "left": "item", "key": "83", "value": 3}, _actor,
		{"items": {"83": 5}}, 0.3), "大于(物品数量) 真分支（5 > 3）")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "gt", "left": "item", "key": "83", "value": 5}, _actor,
		{"items": {"83": 5}}, 0.3), "has_item 假分支（5 不大于 5）")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "gt", "left": "item", "key": "83"}, _actor, {}, 0.3),
		"大于(物品数量) 缺失落空")
	Check(AILOGIC_SCRIPT.CheckCondition({"check": "eq", "left": "quest", "key": "1", "value": 2}, _actor,
		{"quests": {"1": 2}}, 0.3), "等于(任务状态) 真分支（已完成=2）")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "eq", "left": "quest", "key": "1", "value": 1}, _actor,
		{"quests": {"1": 2}}, 0.3), "等于(任务状态) 假分支（2 != 1）")


# ------------------------------------------------------------------ 棋战真喂 ctx

func TestBattleCtxFeed() -> void:
	print("-- 棋战真喂 ctx")
	var _skills := {
		"tHit": {
			"id": "tHit", "name": "撞击", "category": "basic", "targetSide": "enemy",
			"shape": "point", "gridRange": 1, "power": 1.0, "flat": 0.0, "cooldown": 0,
			"tags": ["attack"], "effects": [{"type": "damage", "ratio": 1.0, "flat": 0}],
		},
	}
	var _battle: GridBattle = GRID_SCRIPT.new()
	_battle.Setup(
		[{
			"uid": "b1", "name": "b1", "side": "blue", "ai": "ctxProbeTree",
			"maxHp": 300.0, "hp": 300.0, "mp": 10.0, "maxMp": 100.0,
			"atk": 20.0, "speed": 30.0, "move": 0,
			"skills": [{"id": "tHit", "level": 1}],
		}],
		[{
			"uid": "r1", "name": "r1", "side": "red", "isBoss": true,
			"maxHp": 400.0, "hp": 400.0, "atk": 10.0, "speed": 10.0, "move": 0,
			"skills": [{"id": "tHit", "level": 1}],
		}],
		{"skills": _skills, "statuses": {}, "combatRules": {}}, 1)
	var _captor := CtxCaptor.new()
	_battle.SetAiService(_captor)
	_battle.Occupied.clear()
	var _actor: Dictionary = _battle.ByUid["b1"]
	_actor["pos"] = Vector2i(5, 4)
	_battle.Occupy(_actor)
	var _foe: Dictionary = _battle.ByUid["r1"]
	_foe["pos"] = Vector2i(6, 4)
	_battle.Occupy(_foe)
	_actor["statuses"] = {"poison": {"stacks": 1, "turns": 2}, "burn": {"stacks": 1, "turns": 1}}

	var _plan: Dictionary = _battle.AiPlan(_actor)
	Check(_captor.calls == 1, "choose_action 被调用一次")
	Check(str(_plan.get("action", "")) == "skill" and str(_plan.get("skillId", "")) == "tHit"
		and str(_plan.get("targetUid", "")) == "r1", "树计划走通（t_hit → r1）")
	Check(float(_captor.lastCtx.get("mp", -1.0)) == 10.0, "ctx.mp = 10")
	Check(float(_captor.lastCtx.get("maxMp", -1.0)) == 100.0, "ctx.max_mp = 100")
	Check(int(_captor.lastCtx.get("statusCount", -1)) == 2, "ctx.statusCount = 2（身上 2 个状态）")
	Check(bool(_captor.lastCtx.get("enemyBoss", false)), "ctx.enemyBoss = true（对面有首领）")
	Check(_captor.lastCtx.get("statusIds", null) is Array,
		"ctx.statusIds 是数组")
	Check(_captor.lastCtx.get("readySkills", null) is Array,
		"ctx.readySkills 是数组")
	Check(_captor.lastCtx.has("enemyRanged") and _captor.lastCtx.get("enemyRanged") is bool,
		"ctx.enemyRanged 是布尔")
	Check(_captor.lastCtx.has("enemyHealer") and _captor.lastCtx.get("enemyHealer") is bool,
		"ctx.enemyHealer 是布尔")
	Check(_captor.lastCtx.has("dialogue") and not bool(_captor.lastCtx.get("dialogue", true)),
		"ctx.dialogue 存在且恒 false")


# ------------------------------------------------------------------ 骨架

func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func Finish() -> void:
	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
