extends Node

## 矿洞数量与间距自测：同 seed 下只改「每区矿数 / 矿洞间距」，看总座数与两两锚点距离。
## 断言口径（用户报的是"矿连成一片像山脉"）：
##   1) 每区矿数就是每区座数，不乘区缩放（填 1 的大图不该冒出 4 座/区）；
##   2) 默认档任意两座矿的切比雪夫距离 >= 4；
##   3) 间距调大 → 座数不增加，且仍满足更严的间距；
##   4) 每区 0 → 一个矿都没有；每区调大 → 座数变多；
##   5) 矿仍嵌在山脊里（本次改动不该破坏原来的落位约束）。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/MineDensityProbe.tscn

const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")

const SEEDS := [20261101, 20261105, 20261116, 424242]

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	for _seedValue in SEEDS:
		Trial(int(_seedValue))
	Finish()


func Trial(seedValue: int) -> void:
	var _base := {
		"width": 128, "height": 128, "players": 1,
		"water": 0.2, "rock": 0.08, "forest": 0.16, "sea": 0.5,
		"zoneLandCells": GEN.ZONE_LAND_CELLS_DEFAULT,
		"seed": seedValue,
	}
	# 旧口径（1+区缩放，无间距）已改成常量默认，这里只比"默认 / 放开间距 / 放开数量 / 关掉矿"几档。
	var _defaultMap: Dictionary = GEN.Generate(_base)
	var _looseMap: Dictionary = GEN.Generate(With(_base, "mineSpacing", 0))
	var _wideMap: Dictionary = GEN.Generate(With(_base, "mineSpacing", 8))
	var _noneMap: Dictionary = GEN.Generate(With(_base, "minePerZone", 0))
	var _manyMap: Dictionary = GEN.Generate(With(_base, "minePerZone", 3))

	var _mines := Mines(_defaultMap)
	var _looseMines := Mines(_looseMap)
	var _wideMines := Mines(_wideMap)
	var _noneMines := Mines(_noneMap)
	var _manyMines := Mines(_manyMap)

	print("  seed %d：默认 %d 座 / 间距0 %d 座 / 间距8 %d 座 / 每区0 %d 座 / 每区3 %d 座，最小间距 %d" % [
		seedValue, _mines.size(), _looseMines.size(), _wideMines.size(),
		_noneMines.size(), _manyMines.size(), MinGap(_mines)])

	Check(not _mines.is_empty(), "seed %d 默认档有矿（%d）" % [seedValue, _mines.size()])
	Check(_noneMines.is_empty(), "seed %d 每区 0 → 没有矿（%d）" % [seedValue, _noneMines.size()])
	Check(MinGap(_mines) >= GEN.MINE_SPACING_DEFAULT or _mines.size() < 2,
		"seed %d 默认档两座矿距离 ≥ %d（实测 %d）" % [seedValue, GEN.MINE_SPACING_DEFAULT, MinGap(_mines)])
	Check(MinGap(_wideMines) >= 8 or _wideMines.size() < 2,
		"seed %d 间距 8 时距离 ≥ 8（实测 %d）" % [seedValue, MinGap(_wideMines)])
	Check(_wideMines.size() <= _mines.size(),
		"seed %d 间距调大不会变多（%d → %d）" % [seedValue, _mines.size(), _wideMines.size()])
	Check(_manyMines.size() >= _mines.size(),
		"seed %d 每区调大会变多或持平（%d → %d）" % [seedValue, _mines.size(), _manyMines.size()])
	# 每区座数不乘区缩放：总座数不能超过 区数 × 每区座数。
	var _zones := (_defaultMap.get("zones", []) as Array).size()
	Check(_mines.size() <= _zones * GEN.MINE_PER_ZONE_DEFAULT,
		"seed %d 默认档座数 ≤ 区数×每区（%d ≤ %d×%d）" % [
			seedValue, _mines.size(), _zones, GEN.MINE_PER_ZONE_DEFAULT])
	Check(_manyMines.size() <= _zones * 3,
		"seed %d 每区 3 时限 ≤ 区数×3（%d ≤ %d）" % [seedValue, _manyMines.size(), _zones * 3])
	var _defaultOpts: Dictionary = _defaultMap.get("options", {})
	Check(int(_defaultOpts.get("minePerZone", -1)) == GEN.MINE_PER_ZONE_DEFAULT,
		"seed %d 出图的 options 带 mine_per_zone" % seedValue)
	Check(int(_defaultOpts.get("mineSpacing", -1)) == GEN.MINE_SPACING_DEFAULT,
		"seed %d 出图的 options 带 mine_spacing" % seedValue)
	# 间距 0 = 不限制：只能不比默认档少（默认档的间距只会筛掉候选，不会新增）。
	Check(_looseMines.size() >= _mines.size(),
		"seed %d 间距 0 不限制（%d ≥ %d）" % [seedValue, _looseMines.size(), _mines.size()])
	for _map in [_defaultMap, _wideMap, _manyMap]:
		Check(AllOnRidge(_map), "seed %d 矿都嵌在山脊上" % seedValue)


func With(base: Dictionary, key: String, value: int) -> Dictionary:
	var _out := base.duplicate()
	_out[key] = value
	return _out


func Mines(map: Dictionary) -> Array:
	var _result: Array = []
	for _raw in map.get("objects", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "mine":
			_result.append(_raw)
	return _result


## 两两切比雪夫距离的最小值；不足两座返回 -1。
func MinGap(mines: Array) -> int:
	var _best := -1
	for _i in range(mines.size()):
		for _j in range(_i + 1, mines.size()):
			var _a: Dictionary = mines[_i]
			var _b: Dictionary = mines[_j]
			var _gap := maxi(absi(int(_a["x"]) - int(_b["x"])), absi(int(_a["y"]) - int(_b["y"])))
			if _best < 0 or _gap < _best:
				_best = _gap
	return _best


## 矿必须在 ROCK 地形上，且周围 1 格内有山锚点（原来"矿只长在山体上"的约束）。
func AllOnRidge(map: Dictionary) -> bool:
	var _tiles: Array = map.get("tiles", [])
	var _mountains: Dictionary = {}
	for _raw in map.get("objects", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "mountain":
			_mountains[Vector2i(int((_raw as Dictionary)["x"]), int((_raw as Dictionary)["y"]))] = true
	for _raw in map.get("objects", []):
		if not (_raw is Dictionary):
			continue
		if str((_raw as Dictionary).get("type", "")) != "mine":
			continue
		var _cell := Vector2i(int((_raw as Dictionary)["x"]), int((_raw as Dictionary)["y"]))
		if _cell.y < 0 or _cell.y >= _tiles.size():
			return false
		if int((_tiles[_cell.y] as Array)[_cell.x]) != ADVENTURE_MODEL_DEFINE.ROCK:
			return false
		var _links := 0
		for _dy in range(-1, 2):
			for _dx in range(-1, 2):
				if _dx == 0 and _dy == 0:
					continue
				if _mountains.has(_cell + Vector2i(_dx, _dy)):
					_links += 1
		if _links == 0:
			return false
	return true


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("PROBE mine_density done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
