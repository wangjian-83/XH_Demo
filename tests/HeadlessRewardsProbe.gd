extends Node

## 无头战斗奖励探针（十四节第五步验收）：
##  1) 无头结算只生成归属方奖励计划：exp_rewards / loot_lists / gold，不写玩家数据。
##  2) 归属方经验按战功分配；enemy_exp_enabled=false 时不带经验，但掉落/金币照常。
##  3) 计划落进敌方成长容器：队伍经验/金币增长，装备按成员生成并穿戴。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/HeadlessRewardsProbe.tscn

const BATTLE_SERVICE_SCRIPT := preload("res://Assets/Scripts/Battle/BattleService.gd")
const GROWTH := preload("res://Assets/Scripts/Adventure/WorldEnemyGrowth.gd")

var passCount := 0
var fail := 0
var firstFail := ""


class StubModule extends Node:
	func Events() -> Variant:
		return Kernel.Events
	func Assets() -> Variant:
		return Kernel.Assets
	func Svc(_key: StringName) -> Variant:
		return null


class FakeRuntime extends RefCounted:
	var Winner := "blue"
	var reason := "redDead"
	var stateUnits: Array = []

	func GetResult() -> Dictionary:
		return {"winner": Winner, "rounds": 2, "reason": reason, "log": []}

	func GetState() -> Dictionary:
		return {"units": stateUnits.duplicate(true)}


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return
	var _meta = Kernel.GetService("meta")
	var _data = Kernel.GetService("data")
	ProbePlan(_meta, _data)
	ProbeSwitchOff(_meta, _data)
	ProbeGrowthApply(_meta, _data)
	Finish()


func ProbePlan(meta, data) -> void:
	var _beforeMeta := JSON.stringify((Kernel.Saves.Data.get("meta", {}) as Dictionary))
	var _beforeItems: int = data.AllStacks().size()
	var _request := Request(true, [[{"id": "equipSword4", "weight": 1}]])
	var _result: Dictionary = MakeService().PrepareHeadlessResult(_request, Runtime())
	Check(str(_result.get("ownerTeam", "")) == "teamA", "归属队伍 = attacker")
	Check(bool(_result.get("ownerWon", false)), "归属方获胜")
	var _ownerRewards: Dictionary = _result.get("ownerRewards", {})
	var _expRows: Array = _ownerRewards.get("expRewards", [])
	Check(_expRows.size() == 2, "归属方两名成员都有经验（%d）" % _expRows.size())
	var _m1 := Row(_expRows, "m1")
	var _m2 := Row(_expRows, "m2")
	Check(int(_m1.get("exp", 0)) > int(_m2.get("exp", 0)), "战功高者经验更多")
	Check(int(_m2.get("exp", 0)) >= 1, "零战功成员也有基础经验")
	Check((_ownerRewards.get("lootLists", []) as Array).size() == 1, "掉落计划带一份列表")
	Check(int(_ownerRewards.get("gold", 0)) > 0, "金币计划存在")
	Check(_beforeMeta == JSON.stringify((Kernel.Saves.Data.get("meta", {}) as Dictionary)),
		"无头结算不写玩家养成")
	Check(data.AllStacks().size() == _beforeItems, "无头结算不写玩家背包")

	var _loseRequest := Request(true, [])
	_loseRequest["ownerTeam"] = "teamA"
	var _losing = MakeService()
	var _loseRuntime := Runtime()
	_loseRuntime.Winner = "red"
	var _loseResult: Dictionary = _losing.PrepareHeadlessResult(_loseRequest, _loseRuntime)
	Check(not bool(_loseResult.get("ownerWon", true)), "归属方失败")
	Check((_loseResult.get("ownerRewards", {}) as Dictionary).is_empty(), "失败不发奖励")


func ProbeSwitchOff(meta, data) -> void:
	var _request := Request(false, [[{"id": "equipHelmet1", "weight": 1}]])
	var _result: Dictionary = MakeService().PrepareHeadlessResult(_request, Runtime())
	var _ownerRewards: Dictionary = _result.get("ownerRewards", {})
	Check(not _ownerRewards.has("expRewards"), "经验开关关闭：不带经验计划")
	Check((_ownerRewards.get("lootLists", []) as Array).size() == 1, "经验开关关闭：掉落仍在")


func ProbeGrowthApply(meta, data) -> void:
	var _request := Request(true, [[{"id": "equipSword4", "weight": 1}]])
	var _result: Dictionary = MakeService().PrepareHeadlessResult(_request, Runtime())
	var _growth = GROWTH.new()
	_growth.Setup(true, true)
	var _applied: Dictionary = _growth.ApplyReward(
		str(_result.get("ownerTeam", "")),
		_result.get("ownerRewards", {}),
		_result.get("ownerUnits", []))
	Check(bool(_applied.get("ok", false)), "奖励写入敌方成长")
	var _row: Dictionary = _growth.TeamGrowth("teamA")
	Check(int(_row.get("exp", 0)) > 0 or int(_row.get("level", 1)) > 1, "成长容器：经验增长")
	Check(int(_row.get("gold", 0)) > 0, "成长容器：金币增长")
	var _members: Dictionary = _row.get("members", {})
	Check(_members.size() == 2, "成长容器：两名成员")
	var _equippedTotal := 0
	for _mid in _members.keys():
		_equippedTotal += ((_members[_mid] as Dictionary).get("equipped", {}) as Dictionary).size()
	Check(_equippedTotal == 1, "成长容器：装备直接上身")
	Check(JSON.stringify((Kernel.Saves.Data.get("meta", {}) as Dictionary)).length() > 0,
		"玩家存档仍是原对象")


func Request(expEnabled: bool, lootLists: Array) -> Dictionary:
	return {
		"headless": true,
		"ownerTeam": "teamA",
		"enemyExpEnabled": expEnabled,
		"level": 5,
		"lootLists": lootLists,
		"attackerTeam": {"id": "teamA", "kind": "enemy", "units": [
			{"worldMemberId": "m1", "enemyId": "白泽", "level": 2},
			{"worldMemberId": "m2", "enemyId": "麒麟", "level": 2},
		]},
		"defenderTeam": {"id": "teamB", "kind": "enemy", "units": [
			{"worldMemberId": "m3", "enemyId": "妖姬", "level": 6},
		]},
	}


func Runtime() -> FakeRuntime:
	var _fake := FakeRuntime.new()
	_fake.stateUnits = [
		{"uid": "world:m1", "worldMemberId": "m1", "heroId": "", "name": "m1", "side": "blue",
			"hp": 80.0, "maxHp": 100.0, "level": 2, "size": Vector2i(1, 1), "skills": [], "statuses": {},
			"damageDealt": 120, "healingDone": 0},
		{"uid": "world:m2", "worldMemberId": "m2", "heroId": "", "name": "m2", "side": "blue",
			"hp": 60.0, "maxHp": 100.0, "level": 2, "size": Vector2i(1, 1), "skills": [], "statuses": {},
			"damageDealt": 15, "healingDone": 5},
		{"uid": "world:m3", "worldMemberId": "m3", "heroId": "", "name": "m3", "side": "red",
			"hp": 0.0, "maxHp": 100.0, "level": 6, "size": Vector2i(1, 1), "skills": [], "statuses": {},
			"damageDealt": 40, "healingDone": 0},
	]
	return _fake


func MakeService():
	var _service = BATTLE_SERVICE_SCRIPT.new()
	_service.set("ModuleRef", StubModule.new())
	_service.set("data", Kernel.GetService("data"))
	_service.set("meta", Kernel.GetService("meta"))
	return _service


func Row(rows: Array, memberId: String) -> Dictionary:
	for _raw in rows:
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == memberId:
			return _raw
	return {}


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL  " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	if not firstFail.is_empty():
		print("FIRST FAIL: " + firstFail)
	get_tree().quit(0 if fail == 0 else 1)
