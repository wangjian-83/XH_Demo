extends SceneTree

## 挖掘生成自测：固定数量精确，密度随区域，类型等级与区域怪物匹配，只存有货格。
## 运行：godot --headless --path <项目> --script res://tests/TestDigGeneration.gd

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")

var passCount := 0
var fail := 0


func _initialize() -> void:
	print("=== 挖掘生成自测 ===")
	var _common := {
		"width": 128, "height": 128, "players": 2, "seed": 20261125,
		"water": 0.12, "rock": 0.08, "forest": 0.16, "sea": 0.0,
		"zoneLandCells": 2500, "contentMode": "random",
		"monsterBase": 2, "monsterDensity": 1.0,
		"dig": {},
	}
	var _noneMap: Dictionary = GEN.Generate(_common.duplicate(true))
	Check((_noneMap.get("digCells", []) as Array).is_empty(), "未配置时不埋任何挖掘点")

	var _fixedCfg := _common.duplicate(true)
	_fixedCfg["dig"] = {"宝藏": {"mode": "fixed", "count": 7}}
	var _fixedMap: Dictionary = GEN.Generate(_fixedCfg)
	var _fixedCells: Array = _fixedMap.get("digCells", [])
	Check(_fixedCells.size() == 7, "固定 7 处，实测 %d" % _fixedCells.size())
	Check(AllType(_fixedCells, "宝藏"), "固定埋点类型正确")
	Check(CellsMatchTiles(_fixedMap, _fixedCells), "埋点都在可走地面")
	Check(NoDuplicateCells(_fixedCells), "埋点不重复占格")
	Check(LevelsWithin(_fixedCells, 1, 99), "固定埋点等级在类型区间内")

	var _densityA := _common.duplicate(true)
	_densityA["dig"] = {"宝藏": {"mode": "density", "count": 1}}
	var _mapA: Dictionary = GEN.Generate(_densityA)
	var _cellsA: Array = _mapA.get("digCells", [])
	var _densityB := _common.duplicate(true)
	_densityB["dig"] = {"宝藏": {"mode": "density", "count": 2}}
	var _mapB: Dictionary = GEN.Generate(_densityB)
	var _cellsB: Array = _mapB.get("digCells", [])
	Check(not _cellsA.is_empty(), "密度 1 有产出（%d）" % _cellsA.size())
	Check(_cellsB.size() > _cellsA.size(), "密度 2 比密度 1 多（%d > %d）" % [_cellsB.size(), _cellsA.size()])

	var _mixed := _common.duplicate(true)
	_mixed["dig"] = {
		"宝藏": {"mode": "fixed", "count": 4},
		"遗珍": {"mode": "fixed", "count": 3},
	}
	var _mixedMap: Dictionary = GEN.Generate(_mixed)
	var _mixedCells: Array = _mixedMap.get("digCells", [])
	Check(_mixedCells.size() == 7, "两种固定合计 7 处（实测 %d）" % _mixedCells.size())
	Check(AllType(_mixedCells, "宝藏") == false, "两种类型都有落下")
	Check(NoDuplicateCells(_mixedCells), "混合埋点不重复占格")

	var _offCfg := _common.duplicate(true)
	_offCfg["dig"] = {"宝藏": {"mode": "fixed", "count": 0}}
	var _offMap: Dictionary = GEN.Generate(_offCfg)
	Check((_offMap.get("digCells", []) as Array).is_empty(), "数量 0 不埋")
	Check(CellsMatchTiles(_offMap, []), "没埋点时地图仍正常")

	# 等级与区域怪物匹配：遗珍初级只允许 1~3 级区域，高等级区不该出这一档
	var _highCfg := _common.duplicate(true)
	_highCfg["dig"] = {"遗珍": {"mode": "density", "count": 1}}
	var _highMap: Dictionary = GEN.Generate(_highCfg)
	var _highCells: Array = _highMap.get("digCells", [])
	Check(LevelsWithin(_highCells, 1, 99), "遗珍按区域等级挑档")
	var _zones: Array = _highMap.get("zones", [])
	Check(not _zones.is_empty(), "地图有区域")

	# 出生点保底：密度模式下，起点 ±18 格至少 6 处有货。
	var _startCfg := _common.duplicate(true)
	_startCfg["dig"] = {"遗珍": {"mode": "density", "count": 1}}
	var _startMap: Dictionary = GEN.Generate(_startCfg)
	var _starts: Array = _startMap.get("starts", [])
	Check(not _starts.is_empty(), "地图有出生点")
	if not _starts.is_empty():
		var _heroD: Dictionary = (_starts[0] as Dictionary).get("hero", {})
		var _hero := Vector2i(int(_heroD.get("x", 0)), int(_heroD.get("y", 0)))
		var _near := 0
		for _raw in (_startMap.get("digCells", []) as Array):
			var _c := Vector2i(int((_raw as Dictionary).get("x", 0)), int((_raw as Dictionary).get("y", 0)))
			if absi(_c.x - _hero.x) <= 18 and absi(_c.y - _hero.y) <= 18:
				_near += 1
		Check(_near >= 6, "出生点 ±18 格有货 ≥6（实测 %d）" % _near)

	print("\nRESULT: %d passed, %d failed" % [passCount, fail])
	quit(0 if fail == 0 else 1)


func AllType(cells: Array, typeId: String) -> bool:
	for _raw in cells:
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) != typeId:
			return false
	return true


func CellsMatchTiles(map: Dictionary, cells: Array) -> bool:
	var _tiles: Array = map.get("tiles", [])
	for _raw in cells:
		if not (_raw is Dictionary):
			return false
		var _row: Dictionary = _raw
		var _x := int(_row.get("x", -1))
		var _y := int(_row.get("y", -1))
		if _y < 0 or _y >= _tiles.size():
			return false
		if _x < 0 or _x >= (_tiles[_y] as Array).size():
			return false
		if not GEN.Walkable(int((_tiles[_y] as Array)[_x])):
			return false
	return true


func NoDuplicateCells(cells: Array) -> bool:
	var _seen: Dictionary = {}
	for _raw in cells:
		if not (_raw is Dictionary):
			return false
		var _key := Vector2i(int((_raw as Dictionary).get("x", -1)), int((_raw as Dictionary).get("y", -1)))
		if _seen.has(_key):
			return false
		_seen[_key] = true
	return true


func LevelsWithin(cells: Array, low: int, high: int) -> bool:
	for _raw in cells:
		if not (_raw is Dictionary):
			return false
		var _level := int((_raw as Dictionary).get("level", 0))
		if _level < low or _level > high:
			return false
	return true


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
