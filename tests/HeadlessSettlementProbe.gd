extends Node

const BATTLE_SERVICE_SCRIPT := preload("res://Assets/Scripts/Battle/BattleService.gd")
const TOPICS := preload("res://Assets/Scripts/Core/events/Topics.gd")

var passCount := 0
var fail := 0
var firstFail := ""
var deaths: Array = []


class FakeRuntime extends RefCounted:
	var Winner := "blue"
	var reason := "redDead"
	var state: Dictionary = {}

	func GetResult() -> Dictionary:
		return {"winner": Winner, "rounds": 3, "reason": reason, "log": []}
	func GetState() -> Dictionary:
		return state
	func ItemsUsed() -> Dictionary:
		return {}


class FakeData extends RefCounted:
	var calls: Array = []
	func GrantLoot(key: String, count: int) -> Array:
		calls.append("loot:%s:%d" % [key, count])
		return []
	func AddCurrency(key: String, value: int) -> void:
		calls.append("currency:%s:%d" % [key, value])
	func AddStat(key: String, value: int) -> void:
		calls.append("stat:%s:%d" % [key, value])
	func TakeItem(_key: String, _value: int) -> void:
		calls.append("item")


class StubModule extends Node:
	func Events() -> Variant:
		return Kernel.Events


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	if not await Kernel.Boot():
		Finish()
		return
	Kernel.Events.Subscribe(TOPICS.MONSTER_DIED, CaptureDeath, 0, false, self)
	var _service = BATTLE_SERVICE_SCRIPT.new()
	Check(_service.has_method("PrepareHeadlessResult"), "战斗服务提供无头结算入口")
	if not _service.has_method("PrepareHeadlessResult"):
		Finish()
		return
	var _data := FakeData.new()
	_service.set("ModuleRef", StubModule.new())
	_service.set("data", _data)
	var _runtime := FakeRuntime.new()
	_runtime.state = {"units": [
		{"uid": "world:heroA", "worldMemberId": "heroA", "side": "blue", "hp": 0},
		{"uid": "world:heroB", "worldMemberId": "heroB", "side": "blue", "hp": 5},
		{"uid": "world:wildA", "worldMemberId": "wildA", "side": "red", "hp": 0},
		{"uid": "world:wildB", "worldMemberId": "wildB", "side": "red", "hp": 2},
	]}
	var _request := {
		"title": "无头结算",
		"level": 2,
		"loot": "battleCommon",
		"lootCount": 1,
		"source": "worldMonster",
		"headless": true,
		"ownerTeam": "heroTeam",
		"worldMonsterIds": ["heroA", "heroB", "wildA", "wildB"],
		"attackerTeam": {"id": "heroTeam", "kind": "enemy"},
		"defenderTeam": {"id": "wildTeam", "kind": "enemy"},
	}
	var _result: Dictionary = _service.call("PrepareHeadlessResult", _request, _runtime)
	Check(bool(_result.get("ok", false)) and bool(_result.get("headless", false)),
		"无头结算返回成功")
	Check(bool(_result.get("ownerWon", false)), "攻方归属方获胜")
	Check(str(_result.get("ownerTeam", "")) == "heroTeam", "结果保留归属队伍")
	var _rewards: Dictionary = _result.get("ownerRewards", {})
	Check(str(_rewards.get("loot", "")) == "battleCommon" and int(_rewards.get("gold", 0)) == 28,
		"生成归属奖励计划")
	Check(_data.calls.is_empty(), "无头结算不写玩家数据")
	Check(deaths.size() == 2, "只判实际阵亡成员死亡（%d）" % deaths.size())
	var _deathIds: Array = []
	for _entry in deaths:
		_deathIds.append(str((_entry as Dictionary).get("id", "")))
	Check(_deathIds.has("heroA") and _deathIds.has("wildA")
		and not _deathIds.has("heroB") and not _deathIds.has("wildB"),
		"死亡事件按世界成员 id 精确发送")

	deaths.clear()
	_runtime.Winner = "red"
	_runtime.reason = "blueDead"
	var _lost: Dictionary = _service.call("PrepareHeadlessResult", _request, _runtime)
	Check(not bool(_lost.get("ownerWon", true)), "守方获胜时归属方未获胜")
	Check((_lost.get("ownerRewards", {}) as Dictionary).is_empty(), "归属方失败不发奖励")
	Check(_data.calls.is_empty(), "失败无头结算仍不写玩家数据")
	Finish()


func CaptureDeath(payload: Variant) -> void:
	if payload is Dictionary:
		deaths.append(payload)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("PROBE %s FAIL" % label)


func Finish() -> void:
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
