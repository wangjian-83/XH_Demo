extends Node

const BATTLE_SERVICE_SCRIPT := preload("res://Assets/Scripts/Battle/BattleService.gd")
const STORE_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")
const LEDGER_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldTeamLedger.gd")

var passCount := 0
var fail := 0
var firstFail := ""


class FakeMeta extends RefCounted:
	var enemyUids: Array = []

	func BuildWorldParty() -> Array:
		return [{"uid": "hero:captain", "name": "队长"}]

	func BuildEnemy(enemyId: String, levelOverride: int = 0, uid: String = "",
		_equipment: Array = []) -> Dictionary:
		enemyUids.append(uid)
		return {
			"uid": uid if not uid.is_empty() else "enemy:%s:fallback" % enemyId,
			"enemyId": enemyId,
			"level": levelOverride,
			"side": "red",
		}


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	TestTeamUnits()
	TestExplicitTeams()
	TestLegacyRequest()
	Finish()


func TestTeamUnits() -> void:
	var _store = STORE_SCRIPT.new()
	_store.LoadFrom([
		{"id": "a", "type": "monster", "x": 1, "y": 1, "enemyId": "e1", "level": 2,
			"teamId": "heroTeam", "teamKind": "elite", "teamLeader": true},
		{"id": "b", "type": "monster", "x": 2, "y": 1, "enemyId": "e2", "level": 3,
			"teamId": "heroTeam", "teamKind": "elite"},
		{"id": "n", "type": "npc", "x": 3, "y": 1, "teamId": "neutralTeam"},
	])
	var _ledger = LEDGER_SCRIPT.new()
	_ledger.Setup(_store)
	Check(_ledger.has_method("BattleUnits"), "队伍账本提供战斗单位展开")
	if not _ledger.has_method("BattleUnits"):
		return
	var _units: Array = _ledger.call("BattleUnits", "heroTeam")
	Check(_units.size() == 2, "战斗单位只收有敌人 id 的成员（%d）" % _units.size())
	if _units.size() == 2:
		var _first: Dictionary = _units[0]
		var _second: Dictionary = _units[1]
		Check(str(_first.get("uid", "")) == "world:a", "第一名成员使用稳定 uid")
		Check(str(_first.get("worldMemberId", "")) == "a", "第一名成员保留世界 id")
		Check(str(_first.get("enemyId", "")) == "e1" and int(_first.get("level", 0)) == 2,
			"第一名成员保留敌人与等级")
		Check(str(_second.get("uid", "")) == "world:b", "第二名成员使用稳定 uid")
		Check(str(_second.get("worldMemberId", "")) == "b", "第二名成员保留世界 id")


func TestExplicitTeams() -> void:
	var _service = BATTLE_SERVICE_SCRIPT.new()
	Check(_service.has_method("ResolveRequestTeams"), "战斗服务提供显式双方解析")
	if not _service.has_method("ResolveRequestTeams"):
		return
	var _meta := FakeMeta.new()
	var _request := {
		"attackerTeam": {"id": "player", "kind": "player"},
		"defenderTeam": {"id": "heroTeam", "kind": "enemy", "units": [
			{"uid": "world:a", "worldMemberId": "a", "enemyId": "e1", "level": 2},
			{"uid": "world:b", "worldMemberId": "b", "enemyId": "e2", "level": 3},
		]},
		"ownerTeam": "player",
		"headless": false,
		"worldMonsterIds": ["a", "b"],
	}
	var _resolved: Dictionary = _service.call("ResolveRequestTeams", _request, _meta)
	var _party: Array = _resolved.get("party", [])
	var _enemies: Array = _resolved.get("enemies", [])
	Check(_party.size() == 1 and str((_party[0] as Dictionary).get("uid", "")) == "hero:captain",
		"玩家一方仍取世界出场队")
	Check(str((_party[0] as Dictionary).get("side", "")) == "blue", "玩家一方映射到核心蓝方")
	Check(_enemies.size() == 2, "守方展开两名成员（%d）" % _enemies.size())
	if _enemies.size() == 2:
		Check(str((_enemies[0] as Dictionary).get("uid", "")) == "world:a",
			"守方第一名保留稳定 uid")
		Check(str((_enemies[1] as Dictionary).get("uid", "")) == "world:b",
			"守方第二名保留稳定 uid")
		Check(str((_enemies[0] as Dictionary).get("worldMemberId", "")) == "a",
			"战斗单位保留世界成员 id")
	Check(_meta.enemyUids == ["world:a", "world:b"], "构建敌人时传入稳定 uid")

	var _reverse := {
		"attackerTeam": {"id": "heroTeam", "kind": "enemy", "units": [
			{"uid": "world:a", "worldMemberId": "a", "enemyId": "e1", "level": 2},
		]},
		"defenderTeam": {"id": "player", "kind": "player"},
		"ownerTeam": "heroTeam",
	}
	var _reversed: Dictionary = _service.call("ResolveRequestTeams", _reverse, _meta)
	Check((_reversed.get("party", []) as Array).size() == 1
		and (_reversed.get("enemies", []) as Array).size() == 1,
		"怪物先攻击时玩家仍映射蓝方、怪物仍映射红方")


func TestLegacyRequest() -> void:
	var _service = BATTLE_SERVICE_SCRIPT.new()
	if not _service.has_method("ResolveRequestTeams"):
		return
	var _meta := FakeMeta.new()
	var _resolved: Dictionary = _service.call("ResolveRequestTeams", {
		"party": [{"uid": "hero:raw", "name": "旧队伍"}],
		"enemies": ["e1"],
		"level": 4,
	}, _meta)
	var _party: Array = _resolved.get("party", [])
	var _enemies: Array = _resolved.get("enemies", [])
	Check(_party.size() == 1 and str((_party[0] as Dictionary).get("uid", "")) == "hero:raw",
		"旧 party 请求保持兼容")
	Check(str((_party[0] as Dictionary).get("side", "")) == "blue", "旧 party 仍强制蓝方")
	Check(_enemies.size() == 1 and str((_enemies[0] as Dictionary).get("enemyId", "")) == "e1",
		"旧 enemies 请求保持兼容")
	Check(int((_enemies[0] as Dictionary).get("level", 0)) == 4, "旧等级字段保持兼容")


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
