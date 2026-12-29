extends Node

## 每角色独立掉落探针（十四节 D 补充验收）：
##  1) 敌人数据表每行掉落是数组，不再是共享池字符串。
##  2) 玩家战斗胜利按目标敌人自己的列表掉落；两个敌人 = 两次抽取，结果都落在各自列表内。
##  3) 交战队伍汇编掉落列表时按成员 enemy_id 取各自列表。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/EnemyLootProbe.tscn

const BATTLE_SERVICE_SCRIPT := preload("res://Assets/Scripts/Battle/BattleService.gd")
const BRIDGE_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldBattleBridge.gd")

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
	var stateUnits: Array = []

	func GetResult() -> Dictionary:
		return {"winner": "blue", "rounds": 1, "reason": "redDead", "log": []}

	func GetState() -> Dictionary:
		return {"units": stateUnits.duplicate(true)}

	func ItemsUsed() -> Dictionary:
		return {}


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return
	var _data = Kernel.GetService("data")
	var _meta = Kernel.GetService("meta")
	if _data == null or _meta == null:
		Check(false, "data/meta 服务存在")
		Finish()
		return
	ProbeEnemyRows(_data)
	await ProbeSingleDrop(_data, _meta)
	await ProbeTwoEnemies(_data, _meta)
	ProbeBridgeLists(_data)
	Finish()


func ProbeEnemyRows(data) -> void:
	# 2026-11-28 改版：enemies 表一行一支队伍（leader + 成员），单只怪的掉落配置在角色表；
	# 运行时 data.Enemy() 按队长 tag 兜底查角色表。
	var _rows: Array = data.Table("enemies")
	var _allTeams := _rows.size() >= 6
	var _leadersOk := true
	var _leaderTags: Array = []
	for _raw in _rows:
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		var _leader := str(_row.get("leader", "")).strip_edges()
		_leaderTags.append(_leader)
		if _leader.is_empty():
			_allTeams = false
			continue
		var _def: Dictionary = data.Enemy(_leader)
		if not (_def.get("loot") is Array) or (_def.get("loot") as Array).is_empty():
			_leadersOk = false
	Check(_allTeams, "数据表：敌人表按队伍配置（每行一支队伍）")
	Check(_leadersOk, "数据表：每支队伍的队长有非空掉落数组")
	Check(_leaderTags.has("白泽") and _leaderTags.has("妖姬"),
		"数据表：野怪与首领队长都在（%d 支队伍）" % _rows.size())


func ProbeSingleDrop(data, meta) -> void:
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	var _service = MakeService({"enemies": ["妖姬"]})
	var _result: Dictionary = await _service.PrepareResult()
	var _rewards: Array = _result.get("rewards", [])
	Check(_rewards.size() == 1, "玩家胜利：一只敌人抽一次（%d）" % _rewards.size())
	var _bossIds := PoolIds(data.Enemy("妖姬").get("loot", []))
	if _rewards.size() == 1:
		var _got := str((_rewards[0] as Dictionary).get("id", ""))
		Check(_bossIds.has(_got), "掉落来自该敌人自己的列表（%s）" % _got)


func ProbeTwoEnemies(data, meta) -> void:
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	var _service = MakeService({"enemies": ["妖姬", "白泽"]})
	var _result: Dictionary = await _service.PrepareResult()
	var _rewards: Array = _result.get("rewards", [])
	Check(_rewards.size() == 2, "两只敌人抽两次（%d）" % _rewards.size())
	if _rewards.size() == 2:
		var _bossIds := PoolIds(data.Enemy("妖姬").get("loot", []))
		var _wolfIds := PoolIds(data.Enemy("白泽").get("loot", []))
		Check(_bossIds.has(str((_rewards[0] as Dictionary).get("id", ""))), "第一抽来自首领列表")
		Check(_wolfIds.has(str((_rewards[1] as Dictionary).get("id", ""))), "第二抽来自野怪列表")


func ProbeBridgeLists(data) -> void:
	var _bridge = BRIDGE_SCRIPT.new()
	var _lists: Array = _bridge.call("LootListsOfUnits", [
		{"enemyId": "妖姬"},
		{"enemyId": "白泽"},
		{"enemyId": ""},
	])
	Check(_lists.size() == 2, "战斗桥：按队伍成员汇编两份掉落列表（%d）" % _lists.size())
	Check((_lists[0] as Array)[0] is Dictionary, "战斗桥：列表条目是对象")
	_bridge.free()


func MakeService(request: Dictionary):
	var _service = BATTLE_SERVICE_SCRIPT.new()
	_service.set("ModuleRef", StubModule.new())
	_service.set("data", Kernel.GetService("data"))
	_service.set("meta", Kernel.GetService("meta"))
	_service.set("request", request)
	var _fake := FakeRuntime.new()
	_fake.stateUnits = [
		{"uid": "enemy:e1", "heroId": "", "name": "敌", "side": "red", "hp": 0.0,
			"maxHp": 100.0, "level": 3, "size": Vector2i(1, 1), "skills": [], "statuses": {}},
	]
	_service.set("Runtime", _fake)
	return _service


func PoolIds(entries: Variant) -> Array:
	var _ids: Array = []
	if entries is Array:
		for _raw in entries:
			if _raw is String:
				_ids.append(str(_raw))
			elif _raw is Dictionary:
				_ids.append(str((_raw as Dictionary).get("id", "")))
	return _ids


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
