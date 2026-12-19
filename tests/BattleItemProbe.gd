extends Node

## 棋战道具探针（2026-11-14 定案第 1 项）：阵营道具池初始化，useItem 真实结算
## （消耗 / 效果 / 目标合法非法），AI useItem 真实计划（有 / 无道具，指定 / 自动挑，
## has_item 棋战 ctx），红方自带道具，托管出招来源断言（定案第 2 项）。
## 用假 module/assets 喂图定义，不读盘（roleWarrior 例外：真图原文直接驱动），不依赖 Kernel。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/BattleItemProbe.tscn

const AISERVICE_SCRIPT := preload("res://Assets/Scripts/AI/AIService.gd")
const AILOGIC_SCRIPT := preload("res://Assets/Scripts/AI/AILogic.gd")
const GRID_SCRIPT := preload("res://Assets/Scripts/Battle/core/GridBattle.gd")

## 基础技能表：t_hit 带 attack 标签（cast tag=attack 能解析到它）。
const SKILLS := {
	"tHit": {
		"id": "tHit", "name": "撞击", "category": "basic", "targetSide": "enemy",
		"shape": "point", "gridRange": 1, "power": 1.0, "flat": 0.0, "cooldown": 0,
		"tags": ["attack"], "effects": [{"type": "damage", "ratio": 1.0, "flat": 0}],
	},
}

## 道具定义（探针内联，不读 items.json）：小血瓶 = ally + heal 60；火把无 battle_use = 棋战不可用；
## 护心丹 = self + mp 20；毒瓶 = enemy + status 2 回合。
const ITEM_DEFS := {
	"conPotion": {"tag": "conPotion", "id": 85, "name": "小血瓶",
		"battleUse": {"target": "ally", "heal": 60}},
	"conTorch": {"tag": "conTorch", "id": 86, "name": "火把"},
	"selfCharm": {"tag": "selfCharm", "name": "护心丹",
		"battleUse": {"target": "self", "mp": 20}},
	"poisonFlask": {"tag": "poisonFlask", "name": "毒瓶",
		"battleUse": {"target": "enemy", "status": "poison", "statusRounds": 2}},
}

## 图 1：血量低才喝药（叶子写 item = 面板「参数名」写法）。
const TREE_ITEM := {
	"version": 1, "type": "behaviorTree", "id": "itemTree",
	"tree": {"root": {"id": "root", "type": "selector", "props": {}, "children": [
		{"id": "healBranch", "type": "sequence", "props": {}, "children": [
			{"id": "condHp", "type": "condition", "props": {"check": "lt", "left": "hpRatio", "value": 0.5}},
			{"id": "leafItem", "type": "action", "props": {"action": "useItem", "item": "conPotion"}},
		]},
		{"id": "leafWait", "type": "action", "props": {"action": "wait"}},
	]}},
}

## 图 2：叶子指定火把（定义无 battle_use → 棋战用不了 → 待命，不许偷换别的道具）。
const TREE_TORCH := {
	"version": 1, "type": "behaviorTree", "id": "torchTree",
	"tree": {"root": {"id": "leafTorch", "type": "action",
		"props": {"action": "useItem", "item": "conTorch"}}},
}

## 图 3：叶子不写 item → 按池序自动挑第一件可用的。
const TREE_ANY := {
	"version": 1, "type": "behaviorTree", "id": "anyTree",
	"tree": {"root": {"id": "leafAny", "type": "action", "props": {"action": "useItem"}}},
}

## 图 4：写死非法目标（ally 模式写了敌方 uid）→ 兜底自动选最低血友方。
const TREE_BAD_TARGET := {
	"version": 1, "type": "behaviorTree", "id": "badTargetTree",
	"tree": {"root": {"id": "leafBad", "type": "action",
		"props": {"action": "useItem", "item": "conPotion", "targetUid": "r1"}}},
}

## 图 5：self 模式（护心丹）。
const TREE_SELF := {
	"version": 1, "type": "behaviorTree", "id": "selfTree",
	"tree": {"root": {"id": "leafSelf", "type": "action",
		"props": {"action": "useItem", "item": "selfCharm"}}},
}

## 图 6：红方自动挑道具（毒瓶）。
const TREE_RED := {
	"version": 1, "type": "behaviorTree", "id": "redTree",
	"tree": {"root": {"id": "leafRed", "type": "action", "props": {"action": "useItem"}}},
}


## 假资产 / 假模块：图定义喂内存，不读盘，不依赖 Kernel（与 AiGraphsProbe 同一套）。
class FakeAssets extends RefCounted:
	var trees: Dictionary = {}

	func LoadJson(path: String, fallback: Variant = null) -> Variant:
		var _id := path.get_file().get_basename()
		if trees.has(_id):
			return (trees[_id] as Dictionary).duplicate(true)
		return fallback


class FakeModule extends RefCounted:
	var assetsRef: Variant = null

	func Assets():
		return assetsRef


## 截获 AI：记录调用次数与 ctx，回复预置动作（ctx 断言 / 出招来源断言用）。
class ScriptedAI extends RefCounted:
	var calls := 0
	var lastCtx := {}
	var reply: Variant = null
	var fallbackAi := ""

	func BattleFallbackAi() -> String:
		return fallbackAi

	func ChooseAction(_actor: Dictionary, context: Dictionary) -> Dictionary:
		calls += 1
		lastCtx = context.duplicate(true)
		if reply is Dictionary:
			return (reply as Dictionary).duplicate(true)
		return {"skillId": "", "targetUid": ""}


var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestPoolInit()
	TestAiPlan()
	TestUseItemSettle()
	TestSpecialEffects()
	TestRedSide()
	TestTakeoverSource()
	Finish()


## 造一场布好的战斗：蓝一(b1, 100/300, t_hit) / 蓝二(b2, 50/300) / 红一(r1, 400/400)。
## b1(5,4)，b2(5,3)，r1(6,4) 手动落位（与 _battle_ctx_probe 同一套摆法）。
func MakeBattle(battleItems: Dictionary, enemyItems: Dictionary,
		itemDefs: Dictionary, blueAi: String) -> GridBattle:
	var _blue := {
		"uid": "b1", "name": "蓝一", "side": "blue", "ai": blueAi,
		"maxHp": 300.0, "hp": 100.0, "mp": 10.0, "maxMp": 100.0,
		"atk": 20.0, "speed": 30.0, "move": 0,
		"skills": [{"id": "tHit", "level": 1}],
	}
	var _ally := {
		"uid": "b2", "name": "蓝二", "side": "blue",
		"maxHp": 300.0, "hp": 50.0, "mp": 0.0, "maxMp": 0.0,
		"atk": 10.0, "speed": 20.0, "move": 0, "skills": [],
	}
	var _foe := {
		"uid": "r1", "name": "红一", "side": "red",
		"maxHp": 400.0, "hp": 400.0, "atk": 10.0, "speed": 10.0, "move": 0,
		"skills": [{"id": "tHit", "level": 1}],
	}
	if not enemyItems.is_empty():
		_foe["battleItems"] = enemyItems
	var _battle: GridBattle = GRID_SCRIPT.new()
	_battle.Setup([_blue, _ally], [_foe], {
		"skills": SKILLS,
		"statuses": {"poison": {"id": "poison", "name": "中毒"}},
		"combatRules": {},
		"items": itemDefs,
		"battleItems": battleItems,
	}, 1)
	_battle.Occupied.clear()
	var _b1: Dictionary = _battle.ByUid["b1"]
	_b1["pos"] = Vector2i(5, 4)
	_battle.Occupy(_b1)
	var _b2: Dictionary = _battle.ByUid["b2"]
	_b2["pos"] = Vector2i(5, 3)
	_battle.Occupy(_b2)
	var _r1: Dictionary = _battle.ByUid["r1"]
	_r1["pos"] = Vector2i(6, 4)
	_battle.Occupy(_r1)
	return _battle


## 真图 AI：AIService + 假资产（树定义在内存），set_ai_service 直接挂 AIService 本体。
func MakeAi(trees: Dictionary):
	var _service = AISERVICE_SCRIPT.new()
	var _assets := FakeAssets.new()
	_assets.trees = trees
	var _module := FakeModule.new()
	_module.assetsRef = _assets
	Check(bool(_service.Setup(_module)), "AIService.Setup(假资产) 成功")
	return _service


# ------------------------------------------------------------------ 池初始化

func TestPoolInit() -> void:
	print("-- 阵营道具池初始化")
	var _battle := MakeBattle({"conPotion": 2}, {"poisonFlask": 1}, ITEM_DEFS, "itemTree")
	var _pools: Dictionary = _battle.GetState().get("battleItems", {}) as Dictionary
	var _bluePool: Dictionary = _pools.get("blue", {}) as Dictionary
	var _redPool: Dictionary = _pools.get("red", {}) as Dictionary
	Check(int(_bluePool.get("conPotion", 0)) == 2, "get_state 蓝方池 con_potion=2（content.battle_items 灌入）")
	Check(int(_redPool.get("poisonFlask", 0)) == 1, "get_state 红方池 poison_flask=1（敌 raw battle_items）")
	Check(_bluePool.size() == 1, "蓝方池只有 battle_use 道具（无别的键）")
	var _snap := _battle.BattleItemsOf("blue")
	_snap["conPotion"] = 99
	Check(int(_battle.BattleItemsOf("blue").get("conPotion", 0)) == 2,
		"battle_items_of 返回快照（改快照不动真池）")
	var _used := _battle.ItemsUsed()
	Check(_used.is_empty(), "开局 items_used 为空")


# ------------------------------------------------------------------ AI 计划

func TestAiPlan() -> void:
	print("-- AI useItem 计划（真 AIService + 内联图）")
	# ctx 喂道具池：ScriptedAI 截获，断言 items 键形状；has_item 条件棋战真/假分支。
	# 回复空 skill（非道具动作）→ 计划不该是 useItem（落到旧走位兜底）。
	var _battle := MakeBattle({"conPotion": 2}, {}, ITEM_DEFS, "itemTree")
	var _captor := ScriptedAI.new()
	_captor.reply = {"skillId": "", "targetUid": ""}
	_battle.SetAiService(_captor)
	var _b1: Dictionary = _battle.ByUid["b1"]
	var _plan: Dictionary = _battle.AiPlan(_b1)
	Check(not _plan.is_empty() and str(_plan.get("action", "")) != "useItem",
		"非道具回复 → 计划不是 useItem（走旧出招兜底）")
	var _ctxItems: Dictionary = _captor.lastCtx.get("items", {}) as Dictionary
	Check(int(_ctxItems.get("conPotion", -1)) == 2, "ctx.items = {con_potion: 2}（棋战 ctx 喂道具池）")
	Check(AILOGIC_SCRIPT.CheckCondition({"check": "gt", "left": "item", "key": "conPotion", "value": 0},
		_b1, _captor.lastCtx, 0.3), "大于(物品数量) 棋战真分支（池里 2 瓶）")
	Check(not AILOGIC_SCRIPT.CheckCondition({"check": "gt", "left": "item", "key": "conPotion", "value": 0},
		_b1, {}, 0.3), "大于(物品数量) 缺失落空（无 ctx.items）")

	# 真图：血量低 → 叶子 useItem(item=con_potion) → 真实计划（目标自动选最低血友方 b2）。
	var _battle2 := MakeBattle({"conPotion": 2}, {}, ITEM_DEFS, "itemTree")
	_battle2.SetAiService(MakeAi({"itemTree": TREE_ITEM}))
	var _plan2: Dictionary = _battle2.AiPlan(_battle2.ByUid["b1"])
	Check(str(_plan2.get("action", "")) == "useItem" and str(_plan2.get("itemId", "")) == "conPotion",
		"血量 0.33<0.5 → 计划 useItem(con_potion)")
	Check(str(_plan2.get("targetUid", "")) == "b2",
		"目标自动选最低血友方 b2（0.17 < 自己 0.33）")

	# 无道具池 → 落待命。
	var _battle3 := MakeBattle({}, {}, ITEM_DEFS, "itemTree")
	_battle3.SetAiService(MakeAi({"itemTree": TREE_ITEM}))
	var _plan3: Dictionary = _battle3.AiPlan(_battle3.ByUid["b1"])
	Check(str(_plan3.get("action", "")) == "wait", "池空 → useItem 计划落待命")

	# 指定火把：池里有火把但定义无 battle_use → 不偷换，落待命。
	var _battle4 := MakeBattle({"conTorch": 1, "conPotion": 2}, {}, ITEM_DEFS, "torchTree")
	_battle4.SetAiService(MakeAi({"torchTree": TREE_TORCH}))
	var _plan4: Dictionary = _battle4.AiPlan(_battle4.ByUid["b1"])
	Check(str(_plan4.get("action", "")) == "wait",
		"叶子指定火把（无 battle_use）→ 待命，不偷换池里的血瓶")

	# 叶子不写 item → 按池序自动挑第一件（con_potion）。
	var _battle5 := MakeBattle({"conPotion": 2}, {}, ITEM_DEFS, "anyTree")
	_battle5.SetAiService(MakeAi({"anyTree": TREE_ANY}))
	var _plan5: Dictionary = _battle5.AiPlan(_battle5.ByUid["b1"])
	Check(str(_plan5.get("action", "")) == "useItem" and str(_plan5.get("itemId", "")) == "conPotion",
		"叶子不写 item → 自动挑池序第一件 con_potion")

	# 写死非法目标（ally 模式写了敌方 r1）→ 兜底选最低血友方 b2。
	var _battle6 := MakeBattle({"conPotion": 2}, {}, ITEM_DEFS, "badTargetTree")
	_battle6.SetAiService(MakeAi({"badTargetTree": TREE_BAD_TARGET}))
	var _plan6: Dictionary = _battle6.AiPlan(_battle6.ByUid["b1"])
	Check(str(_plan6.get("action", "")) == "useItem" and str(_plan6.get("targetUid", "")) == "b2",
		"写死敌方目标非法 → 兜底自动选 b2")

	# self 模式：不写目标 → 用在自己身上。
	var _battle7 := MakeBattle({"selfCharm": 1}, {}, ITEM_DEFS, "selfTree")
	_battle7.SetAiService(MakeAi({"selfTree": TREE_SELF}))
	var _plan7: Dictionary = _battle7.AiPlan(_battle7.ByUid["b1"])
	Check(str(_plan7.get("action", "")) == "useItem" and str(_plan7.get("targetUid", "")) == "b1",
		"self 模式道具 → 计划目标是自己")


# ------------------------------------------------------------------ useItem 结算

func TestUseItemSettle() -> void:
	print("-- useItem 真实结算（消耗 / 效果 / 行动）")
	var _battle := MakeBattle({"conPotion": 2}, {}, ITEM_DEFS, "itemTree")
	_battle.CurrentUid = "b1"
	var _b2: Dictionary = _battle.ByUid["b2"]
	var _events := _battle.UseItem("conPotion")
	var _kinds: Array = []
	for _entry in _events:
		_kinds.append(str((_entry as Dictionary).get("type", "")))
	Check(_kinds.has("item"), "事件带 item 条目")
	Check(_kinds.has("heal"), "事件带 heal 条目")
	var _healAmount := 0
	for _entry in _events:
		if str((_entry as Dictionary).get("type", "")) == "heal":
			_healAmount = int((_entry as Dictionary).get("amount", 0))
	Check(_healAmount == 60, "heal 60（battle_use 数据驱动）")
	Check(absf(float(_b2.get("hp", 0.0)) - 110.0) < 0.01, "b2 血量 50 → 110")
	var _bluePool: Dictionary = _battle.BattleItemsOf("blue")
	Check(int(_bluePool.get("conPotion", 0)) == 1, "道具池 2 → 1（真实消耗）")
	var _used: Dictionary = _battle.ItemsUsed()
	Check(int(_used.get("conPotion", 0)) == 1, "items_used 记账 1 次")
	Check(bool(_battle.HasActed(_battle.ByUid["b1"])), "useItem 算行动（has_acted）")

	var _again := _battle.UseItem("conPotion")
	Check(_again.is_empty(), "同回合再用 → 空事件（已行动）")

	# 清行动再喝第二瓶：池耗尽。
	_battle.actedSet.clear()
	_battle.CurrentUid = "b1"
	var _third := _battle.UseItem("conPotion")
	Check(not _third.is_empty(), "第二回合再喝 → 成功（池 1 → 0）")
	Check(int(_battle.ItemsUsed().get("conPotion", 0)) == 2, "items_used 累计 2 次")
	var _fourth := _battle.UseItem("conPotion")
	Check(_fourth.is_empty(), "池空后再用 → 空事件")
	Check(int(_battle.ItemsUsed().get("conPotion", 0)) == 2, "失败不记账（仍 2 次）")

	# 治疗溢出封顶：b1 拉满血（1.0），b2 290/300（0.967）→ 最低血友方 = b2，只回 10。
	var _battle2 := MakeBattle({"conPotion": 1}, {}, ITEM_DEFS, "itemTree")
	var _b1b: Dictionary = _battle2.ByUid["b1"]
	_b1b["hp"] = 300.0
	var _b2b: Dictionary = _battle2.ByUid["b2"]
	_b2b["hp"] = 290.0
	_battle2.CurrentUid = "b1"
	var _events2 := _battle2.UseItem("conPotion")
	var _amount2 := 0
	for _entry in _events2:
		if str((_entry as Dictionary).get("type", "")) == "heal":
			_amount2 = int((_entry as Dictionary).get("amount", 0))
	Check(_amount2 == 10, "溢出封顶：290/300 + 60 只回 10")
	Check(absf(float(_b2b.get("hp", 0.0)) - 300.0) < 0.01, "血量封顶 300")
	Check(absf(float(_b1b.get("hp", 0.0)) - 300.0) < 0.01, "满血 b1 没被选中（比例目标）")


# ------------------------------------------------------------------ 特殊效果

func TestSpecialEffects() -> void:
	print("-- self / enemy 模式与 mp / status 效果")
	# self + mp：护心丹回 20 法力；写别人名 = 失败不扣池。
	var _battle := MakeBattle({"selfCharm": 2}, {}, ITEM_DEFS, "selfTree")
	var _b1: Dictionary = _battle.ByUid["b1"]
	_battle.CurrentUid = "b1"
	var _events := _battle.UseItem("selfCharm")
	var _mpGain := 0
	for _entry in _events:
		if str((_entry as Dictionary).get("type", "")) == "resource":
			_mpGain = int((_entry as Dictionary).get("amount", 0))
	Check(_mpGain == 20, "self 道具 mp +20（resource 事件）")
	Check(absf(float(_b1.get("mp", 0.0)) - 30.0) < 0.01, "b1 法力 10 → 30")
	var _wrong := _battle.UseItem("selfCharm", "b2")
	Check(_wrong.is_empty(), "self 模式写别人 uid → 失败（不兜底）")

	# enemy + status：毒瓶丢向最近蓝方（b1 距离 1 < b2 距离 2），叠上 poison。
	var _battle2 := MakeBattle({}, {"poisonFlask": 1}, ITEM_DEFS, "redTree")
	_battle2.CurrentUid = "r1"
	var _events2 := _battle2.UseItem("poisonFlask")
	var _statusTarget := ""
	var _statusOk := false
	for _entry in _events2:
		var _entryDict: Dictionary = _entry as Dictionary
		if str(_entryDict.get("type", "")) == "status":
			_statusTarget = str(_entryDict.get("targetUid", ""))
			_statusOk = bool(_entryDict.get("applied", false))
	Check(_statusTarget == "b1", "enemy 模式自动选最近敌人 b1")
	Check(_statusOk, "status 效果施加成功（poison）")
	var _b1Status: Dictionary = (_battle2.ByUid["b1"].get("statuses", {}) as Dictionary).get("poison", {}) as Dictionary
	Check(int(_b1Status.get("duration", 0)) == 2, "poison 时长 2 回合（battle_use.status_rounds）")
	Check(int((_battle2.BattleItemsOf("red") as Dictionary).get("poisonFlask", 0)) == 0, "红方池毒瓶消耗归零")
	Check(int((_battle2.ItemsUsed() as Dictionary).get("poisonFlask", 0)) == 1, "红方消耗也进 items_used")


# ------------------------------------------------------------------ 红方 AI

func TestRedSide() -> void:
	print("-- 红方自带道具的 AI 计划")
	var _battle := MakeBattle({}, {"poisonFlask": 1}, ITEM_DEFS, "itemTree")
	# _make_battle 的 ai 参数只管蓝方；红方在这里单独挂图。
	_battle.ByUid["r1"]["ai"] = "redTree"
	var _service = MakeAi({"redTree": TREE_RED})
	_battle.SetAiService(_service)
	var _r1: Dictionary = _battle.ByUid["r1"]
	var _plan: Dictionary = _battle.AiPlan(_r1)
	Check(str(_plan.get("action", "")) == "useItem" and str(_plan.get("itemId", "")) == "poisonFlask",
		"红方自动挑池中毒瓶 → 计划 useItem")
	Check(str(_plan.get("targetUid", "")) == "b1", "enemy 模式目标 = 最近蓝方 b1")


# ------------------------------------------------------------------ 托管出招来源（定案第 2 项）

func TestTakeoverSource() -> void:
	print("-- 托管出招来源（role 图驱动 vs 旧走位兜底）")
	var _roleText := FileAccess.get_file_as_string("res://Assets/Config/ai/roleWarrior.json")
	var _roleDef: Variant = JSON.parse_string(_roleText) if not _roleText.is_empty() else {}
	Check(_roleDef is Dictionary and not (_roleDef as Dictionary).is_empty(),
		"真图 roleWarrior.json 原文可解析（真数据驱动探针）")

	# 带分类图的蓝方单位：ai_plan 走 roleWarrior（cast tag=attack → t_hit），且真的问了一次 AI。
	var _battle := MakeBattle({"conPotion": 1}, {}, ITEM_DEFS, "roleWarrior")
	var _service = MakeAi({"roleWarrior": _roleDef})
	_battle.SetAiService(_service)
	var _plan: Dictionary = _battle.AiPlan(_battle.ByUid["b1"])
	Check(str(_plan.get("action", "")) == "skill" and str(_plan.get("skillId", "")) == "tHit"
		and str(_plan.get("targetUid", "")) == "r1",
		"ai=roleWarrior → 树计划 t_hit → r1（托管出招来自分类图）")

	# 空 ai 单位：没配战斗 AI 时走 aiSettings 的战斗兜底树（BT JSON）。
	var _battleFallback := MakeBattle({"conPotion": 1}, {}, ITEM_DEFS, "")
	var _serviceFallback = MakeAi({"roleWarrior": _roleDef, "aiSettings": {"battleAiDefault": "roleWarrior"}})
	_battleFallback.SetAiService(_serviceFallback)
	var _planFallback: Dictionary = _battleFallback.AiPlan(_battleFallback.ByUid["b1"])
	Check(str(_planFallback.get("action", "")) == "skill" and str(_planFallback.get("skillId", "")) == "tHit"
		and str(_planFallback.get("targetUid", "")) == "r1",
		"空 ai 单位 → aiSettings.battleAiDefault 兜底树出招 t_hit → r1")

	# 配了 ai 但树读不到：同样落到数据配置的战斗兜底树。
	var _battleBad := MakeBattle({"conPotion": 1}, {}, ITEM_DEFS, "noSuchTree")
	var _serviceBad = MakeAi({"roleWarrior": _roleDef, "aiSettings": {"battleAiDefault": "roleWarrior"}})
	_battleBad.SetAiService(_serviceBad)
	var _planBad: Dictionary = _battleBad.AiPlan(_battleBad.ByUid["b1"])
	Check(str(_planBad.get("action", "")) == "skill" and str(_planBad.get("skillId", "")) == "tHit"
		and str(_planBad.get("targetUid", "")) == "r1",
		"ai 树读不到 → 战斗兜底树出招 t_hit → r1")

	# 空 ai 且兜底树没配置：退回旧评分/走位逻辑，不问 AI。
	var _battle2 := MakeBattle({"conPotion": 1}, {}, ITEM_DEFS, "")
	var _captor := ScriptedAI.new()
	_battle2.SetAiService(_captor)
	var _plan2: Dictionary = _battle2.AiPlan(_battle2.ByUid["b1"])
	Check(not _plan2.is_empty(), "空 ai 且无兜底树 → 旧走位兜底仍有计划")
	Check(_captor.calls == 0, "空 ai 且无兜底树 不问 AI（choose_action 调用 0 次）")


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
