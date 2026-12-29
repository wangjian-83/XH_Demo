extends Node

## 精英穿戴掉落探针：
##  1) 四名队员逐个匹配：人人有穿戴（武器+头盔），没有背包/备用池。
##  2) 玩家击败精英：每件已穿戴装备按概率掉进玩家装备库，属性/词条/技能原样保留。
##  3) 掉落率 0 不掉；非精英队伍不掉；敌方成长容器不受影响。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/EliteDropProbe.tscn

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


class FakeData extends RefCounted:
	func GrantLoot(_key: String, _count: int) -> Array:
		return []
	func GrantLootEntries(_entries: Array, _count: int = 1) -> Array:
		return []
	func AddCurrency(_key: String, _value: int) -> void:
		pass
	func AddStat(_key: String, _value: int) -> void:
		pass
	func TakeItem(_key: String, _count: int) -> bool:
		return true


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
	# 断网 + 默认档：不碰真实账号存档。
	Kernel.Saves.Backend = null
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	var _rules: Dictionary = Kernel.Assets.LoadJson("data/combatRules.json", {})
	Check(is_equal_approx(float(_rules.get("eliteEquipDropChance", -1.0)), 0.3),
		"战斗规则表带精英装备掉落率（0.3）")
	var _meta = Kernel.GetService("meta")
	var _growth = GROWTH.new()
	_growth.Setup(true, true)
	var _squad := [
		{"worldMemberId": "m1", "level": 3},
		{"worldMemberId": "m2", "level": 3},
		{"worldMemberId": "m3", "level": 3},
		{"worldMemberId": "m4", "level": 3},
	]
	for _i in range(4):
		_growth.ApplyReward("eliteA", {"lootLists": [[{"id": "青锋剑", "weight": 1}]]}, _squad)
	for _i in range(4):
		_growth.ApplyReward("eliteA", {"lootLists": [[{"id": "铁盔", "weight": 1}]]}, _squad)
	Check(EveryMemberEquipped(_growth, "eliteA", _squad.size()),
		"四名队员全部自动穿戴（武器+头盔，无背包）")
	var _units: Array = _growth.DecorateUnits("eliteA", MemberUnits(_squad))
	var _wornTotal := 0
	for _rawUnit in _units:
		_wornTotal += ((_rawUnit as Dictionary).get("equipped", []) as Array).size()
	Check(_wornTotal == _squad.size() * 2, "战斗单位带出全部穿戴（%d 件）" % _wornTotal)
	Check(DecoratedFull(_units), "穿戴条目带完整实例字段（def_id/stats/affixes）")

	var _before: int = _meta.OwnedEquipment().size()
	var _result: Dictionary = await PlayerVictory(_meta, _units, "elite", 1.0)
	var _afterItems: Array = _meta.OwnedEquipment()
	Check(_afterItems.size() == _before + _wornTotal,
		"击败精英：穿戴按 100%% 概率进入玩家装备库（%d→%d）" % [_before, _afterItems.size()])
	var _rewards: Array = _result.get("rewards", [])
	Check(_rewards.size() == _wornTotal, "结算奖励列出全部掉落（%d）" % _rewards.size())
	var _firstWorn: Array = (_units[0] as Dictionary).get("equipped", [])
	var _sourceItem: Dictionary = _firstWorn[0] if not _firstWorn.is_empty() else {}
	var _imported := FindImported(_afterItems, _sourceItem)
	Check(not _imported.is_empty(), "掉落实例可找到（def_id=%s）" % str(_sourceItem.get("defId", "")))
	Check(not _imported.is_empty()
		and JSON.stringify(_imported.get("stats", {})) == JSON.stringify(_sourceItem.get("stats", {}))
		and JSON.stringify(_imported.get("affixes", [])) == JSON.stringify(_sourceItem.get("affixes", []))
		and JSON.stringify(_imported.get("skillIds", [])) == JSON.stringify(_sourceItem.get("skillIds", [])),
		"掉落实例属性/词条/技能原样保留")
	Check(not _imported.is_empty() and str(_imported.get("uid", "")).begins_with("eq_"),
		"玩家侧 uid 重新编号")
	Check(not _imported.is_empty() and not _imported.has("mods"), "玩家实例不带敌方预解析 mods")

	var _beforeZero: int = _meta.OwnedEquipment().size()
	var _zeroResult: Dictionary = await PlayerVictory(_meta, _units, "elite", 0.0)
	Check(_meta.OwnedEquipment().size() == _beforeZero, "掉落率 0：一件不掉")
	Check(((_zeroResult.get("eliteEquipTaken", {}) as Dictionary).get("uids", []) as Array).is_empty(),
		"掉落率 0：没有可扣除的敌方实例")
	var _beforeWild: int = _meta.OwnedEquipment().size()
	await PlayerVictory(_meta, _units, "enemy", 1.0)
	Check(_meta.OwnedEquipment().size() == _beforeWild, "非精英队伍：不掉装备")
	# 掉走的件从敌方容器移除（桥接侧同一出口），补刷不会带着同一件装备回来。
	var _taken: Dictionary = _result.get("eliteEquipTaken", {})
	Check(str(_taken.get("teamId", "")) == "eliteA"
		and (_taken.get("uids", []) as Array).size() == _wornTotal,
		"结算回传掉走的敌方实例清单（%d）" % (_taken.get("uids", []) as Array).size())
	_growth.RemoveEquipped(str(_taken.get("teamId", "")), _taken.get("uids", []))
	var _rowAfter: Dictionary = _growth.TeamGrowth("eliteA")
	var _wornLeft := 0
	for _mid in (_rowAfter.get("members", {}) as Dictionary).keys():
		_wornLeft += (((_rowAfter.get("members", {}) as Dictionary)[_mid] as Dictionary)
			.get("equipped", {}) as Dictionary).size()
	Check(_wornLeft == 0, "掉走的穿戴从敌方容器移除（剩 %d 件）" % _wornLeft)
	var _unitsAfter: Array = _growth.DecorateUnits("eliteA", MemberUnits(_squad))
	var _decoratedLeft := 0
	for _rawUnit in _unitsAfter:
		_decoratedLeft += ((_rawUnit as Dictionary).get("equipped", []) as Array).size()
	Check(_decoratedLeft == 0, "补刷前的战斗单位不再带已掉落装备")
	var _row: Dictionary = _growth.TeamGrowth("eliteA")
	Check((_row.get("members", {}) as Dictionary).size() == _squad.size(), "敌方成长容器其他数据不受影响")
	Finish()


func EveryMemberEquipped(growth, teamId: String, count: int) -> bool:
	var _members: Dictionary = growth.TeamGrowth(teamId).get("members", {})
	if _members.size() != count:
		return false
	for _rawId in _members.keys():
		var _member: Dictionary = _members[_rawId]
		var _worn: Dictionary = _member.get("equipped", {})
		if not _worn.has("weapon") or not _worn.has("helmet"):
			return false
		if _member.has("items") or _member.has("equipment"):
			return false
	return true


func MemberUnits(squad: Array) -> Array:
	var _units: Array = []
	for _raw in squad:
		_units.append({"worldMemberId": str((_raw as Dictionary).get("worldMemberId", "")),
			"enemyId": "白泽", "level": 3})
	return _units


func DecoratedFull(units: Array) -> bool:
	for _rawUnit in units:
		for _rawItem in ((_rawUnit as Dictionary).get("equipped", []) as Array):
			var _item: Dictionary = _rawItem
			if str(_item.get("defId", "")).is_empty() or not (_item.get("stats") is Dictionary) \
					or not (_item.get("affixes") is Array) or str(_item.get("slot", "")).is_empty():
				return false
	return true


func PlayerVictory(meta, enemyUnits: Array, kind: String, chance: float) -> Dictionary:
	var _service = BATTLE_SERVICE_SCRIPT.new()
	_service.set("ModuleRef", StubModule.new())
	_service.set("data", FakeData.new())
	_service.set("meta", meta)
	var _request := {
		"title": "精英掉落探针",
		"level": 3,
		"source": "probe",
		"eliteEquipDropChance": chance,
		"attackerTeam": {"id": "player", "kind": "player", "units": [
			{"heroId": "剑客", "uid": "hero:heroSword", "level": 1},
		]},
		"defenderTeam": {"id": "eliteA", "kind": kind, "units": enemyUnits},
	}
	_service.set("request", _request)
	var _fake := FakeRuntime.new()
	_fake.stateUnits = [{
		"uid": "hero:heroSword", "heroId": "剑客", "name": "剑客",
		"side": "blue", "hp": 100.0, "maxHp": 100.0, "level": 1,
		"size": Vector2i(1, 1), "skills": [], "statuses": {},
		"damageDealt": 100, "healingDone": 0,
	}]
	_service.set("Runtime", _fake)
	return await _service.PrepareResult()


func FindImported(items: Array, source: Dictionary) -> Dictionary:
	if source.is_empty():
		return {}
	for _raw in items:
		if not (_raw is Dictionary):
			continue
		var _item: Dictionary = _raw
		if str(_item.get("defId", "")) == str(source.get("defId", "")) \
				and JSON.stringify(_item.get("stats", {})) == JSON.stringify(source.get("stats", {})) \
				and str(_item.get("uid", "")).begins_with("eq_"):
			return _item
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