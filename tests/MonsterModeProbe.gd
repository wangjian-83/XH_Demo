extends Node

## 怪物三档自测：random / partial / fixed 在同 seed 下只改怪，地形与其它物件照旧。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/MonsterModeProbe.tscn

const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _base := {
		"width": 64, "height": 64, "players": 1,
		"water": 0.2, "rock": 0.08, "forest": 0.16, "sea": 0.5,
		"zoneLandCells": GEN.ZONE_LAND_CELLS_DEFAULT,
		"seed": 20261103,
	}
	var _roster := [
		{"enemyId": "白泽", "levelMin": 2, "levelMax": 4, "countMin": 2, "countMax": 2},
		{"enemyId": "妖蛮", "levelMin": 3, "levelMax": 3, "countMin": 1, "countMax": 1},
	]
	var _randomMap: Dictionary = GEN.Generate(_base)

	var _randomWithRoster := _base.duplicate()
	_randomWithRoster["contentMode"] = "random"
	_randomWithRoster["fixedMonsters"] = _roster
	_randomWithRoster["monsterRoster"] = [
		{"enemyId": "白泽", "levelMin": 1, "levelMax": 9, "countMin": 5, "countMax": 9},
	]
	var _randomMap2: Dictionary = GEN.Generate(_randomWithRoster)

	var _partialOptions := _base.duplicate()
	_partialOptions["contentMode"] = "partial"
	_partialOptions["fixedMonsters"] = _roster
	var _partialMap: Dictionary = GEN.Generate(_partialOptions)

	var _fixedOptions := _base.duplicate()
	_fixedOptions["contentMode"] = "fixed"
	_fixedOptions["fixedMonsters"] = _roster
	var _fixedMap: Dictionary = GEN.Generate(_fixedOptions)

	var _randomMonsters := Monsters(_randomMap)
	var _partialMonsters := Monsters(_partialMap)
	var _fixedMonsters := Monsters(_fixedMap)
	Check(_randomMonsters.size() > 0, "随机档有怪（%d）" % _randomMonsters.size())
	Check(CountFixed(_randomMonsters) == 0, "随机档不带清单怪")
	Check(SameObjects(_randomMap, _randomMap2), "随机档忽略两份清单，结果与不带清单一致")
	Check(CountFixed(_partialMonsters) == 3, "部分随机档清单 3 只都在")
	Check(_partialMonsters.size() > 3, "部分随机档还有随机怪（%d）" % _partialMonsters.size())
	Check(_fixedMonsters.size() == 3, "固定档只有清单 3 只（%d）" % _fixedMonsters.size())
	Check(CountFixed(_fixedMonsters) == 3, "固定档三只都带 fixed")
	Check(FieldsOk(_fixedMonsters), "固定档 enemy_id/等级齐全")
	Check(CellsUnique(_fixedMonsters), "固定档无重格")
	Check(TerrainOk(_fixedMap, _fixedMonsters), "固定怪都落在非水地形上")
	Check(RosterHits(_fixedMonsters), "白泽×2 + 山魈×1 等级对得上")
	Check(SameTiles(_randomMap, _fixedMap), "固定档地形与随机档一致")
	Check(SameTiles(_randomMap, _partialMap), "部分随机地形与随机档一致")
	Finish()


func Monsters(map: Dictionary) -> Array:
	var _result: Array = []
	for _raw in map.get("objects", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "monster":
			_result.append(_raw)
	return _result


func CountFixed(list: Array) -> int:
	var _count := 0
	for _raw in list:
		if bool((_raw as Dictionary).get("fixed", false)):
			_count += 1
	return _count


func FieldsOk(list: Array) -> bool:
	for _raw in list:
		var _obj: Dictionary = _raw
		if str(_obj.get("enemyId", "")).is_empty():
			return false
		if int(_obj.get("level", 0)) < 1:
			return false
	return true


func CellsUnique(list: Array) -> bool:
	var _seen: Dictionary = {}
	for _raw in list:
		var _obj: Dictionary = _raw
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _seen.has(_cell):
			return false
		_seen[_cell] = true
	return true


func TerrainOk(map: Dictionary, list: Array) -> bool:
	var _tiles: Array = map.get("tiles", [])
	for _raw in list:
		var _obj: Dictionary = _raw
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _cell.y < 0 or _cell.y >= _tiles.size():
			return false
		var _row: Array = _tiles[_cell.y]
		if _cell.x < 0 or _cell.x >= _row.size():
			return false
		var _terrain := int(_row[_cell.x])
		if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.LAVA:
			return false
	return true


func RosterHits(list: Array) -> bool:
	var _wolf := 0
	var _bandit := 0
	for _raw in list:
		var _obj: Dictionary = _raw
		var _level := int(_obj.get("level", 0))
		if str(_obj.get("enemyId", "")) == "白泽" and _level >= 2 and _level <= 4:
			_wolf += 1
		elif str(_obj.get("enemyId", "")) == "妖蛮" and _level == 3:
			_bandit += 1
	return _wolf == 2 and _bandit == 1


func SameObjects(a: Dictionary, b: Dictionary) -> bool:
	return JSON.stringify(a.get("objects", [])) == JSON.stringify(b.get("objects", []))


func SameTiles(a: Dictionary, b: Dictionary) -> bool:
	return JSON.stringify(a.get("tiles", [])) == JSON.stringify(b.get("tiles", []))


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)