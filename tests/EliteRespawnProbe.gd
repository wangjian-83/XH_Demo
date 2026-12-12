extends Node

## 精英补刷保真探针：
## 槽位必须保存 world_ai / team_id / team_kind / team_leader / target_kind / target_id，
## 补刷只按槽位重造物件；漏带 world_ai 会让精英复活后退化成普通野怪。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/EliteRespawnProbe.tscn

const WORLD_STORE := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")
const LEDGER := preload("res://Assets/Scripts/Adventure/WorldMonsterLedger.gd")

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _store = WORLD_STORE.new()
	var _day := {"value": 1}
	var _ledger = LEDGER.new()
	# 补刷桩复刻 spawn_object → spawner.spawn：data 键原样抄到物件上。
	_ledger.Setup(_store, func() -> int: return int(_day["value"]),
		func(cell: Vector2i) -> bool:
			return not _store.RemoveAt(cell).is_empty(),
		func(cell: Vector2i, data: Dictionary) -> bool:
			if _store.Has(cell):
				return false
			var _wanted := str(data.get("id", ""))
			var _obj := {"id": _wanted if not _wanted.is_empty() else _store.MakeId("monster"),
				"type": "monster", "x": cell.x, "y": cell.y}
			for _key in data.keys():
				var _k := str(_key)
				if _k == "x" or _k == "y" or _k == "id" or _k == "type":
					continue
				_obj[_k] = data[_key]
			return _store.Add(_obj))
	var _elite := {
		"id": "monsterEliteT", "type": "monster", "x": 30, "y": 30,
		"name": "妖姬", "enemyId": "妖姬", "level": 6,
		"respawnDays": 2,
		"worldAi": "enemyHeroBt",
		"teamId": "eliteT", "teamKind": "elite", "teamLeader": true,
		"targetKind": "object", "targetId": "resource1",
		"engageMode": "active",
	}
	Check(_store.Add(_elite), "投放精英测试怪（入槽）")
	var _wild := {
		"id": "monsterWildT", "type": "monster", "x": 32, "y": 30,
		"name": "白泽", "enemyId": "白泽", "level": 3, "respawnDays": 2,
	}
	Check(_store.Add(_wild), "投放普通怪（对照）")

	_day["value"] = 3
	Check(_ledger.HandleDeath({"id": "monsterEliteT"}), "杀精英（第 3 天）")
	Check(_ledger.HandleDeath({"id": "monsterWildT"}), "杀普通怪（第 3 天）")
	Check(_ledger.RespawnDue(4) == 0, "第 4 天：差 1 天不补")
	Check(_ledger.RespawnDue(5) == 2, "第 5 天：精英与普通怪各补回一只")
	var _back: Dictionary = _store.At(Vector2i(30, 30))
	var _backWild: Dictionary = _store.At(Vector2i(32, 30))
	Check(not _back.is_empty() and str(_back.get("id", "")) == "monsterEliteT",
		"精英按原 id 回出生格")
	Check(str(_back.get("worldAi", "")) == "enemyHeroBt", "复活后仍是精英 AI（world_ai 保真）")
	Check(str(_back.get("teamId", "")) == "eliteT"
		and str(_back.get("teamKind", "")) == "elite"
		and bool(_back.get("teamLeader", false)),
		"复活后队伍字段保真")
	Check(str(_back.get("targetKind", "")) == "object"
		and str(_back.get("targetId", "")) == "resource1",
		"复活后目标覆盖字段保真")
	Check(str(_back.get("engageMode", "")) == "active", "复活后交战模式保真")
	Check(int(_back.get("respawnDays", -1)) == 2 and int(_back.get("level", 0)) == 6,
		"复活后刷新频率与等级保真")
	Check(str(_backWild.get("worldAi", "")) == "", "普通怪复活不带 world_ai（对照）")
	Check(str(_backWild.get("enemyId", "")) == "白泽", "普通怪敌人保真（对照）")
	Finish()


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