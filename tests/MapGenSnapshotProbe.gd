extends Node

## 地图生成快照探针（C 团施工自验用）：同 seed 生成结果落盘摘要哈希，改代码前后对比。
## 第七节口径「同 seed 产出同一张 map」的机械判据。
## 用法（headless）：
##   写基线："$GODOT" --headless --path <项目> res://tests/MapGenSnapshotProbe.tscn
##     默认矩阵：512² × seed 11/22/33 + 256² × seed 11，写入 tests/mapGenSnapshotBaseline.json
##   改后对比："$GODOT" --headless --path <项目> res://tests/MapGenSnapshotProbe.tscn -- --mode=check
##     读基线 JSON 里每个 case 的 options 原样重生成，逐项对比；全过 quit(0)，有漂移 quit(1)
##   可选参数（-- 之后）：--mode=check --out=<res://路径> --baseline=<res://路径>
##     --sizes=512x512,256x256 --seeds=11,22,33（仅写模式生效，与 seeds 做笛卡尔积）
## 摘要口径：
##   tiles   —— 全量深哈希 + 10 类地形计数（map.counts）
##   objects —— 全量深哈希 + 总数 + 逐类计数
##   zones   —— 全量深哈希 + 数量
##   starts  —— 全量深哈希（含英雄落点）
##   roads   —— ROAD..BRIDGE 按行扫描的格子序列哈希 + 格数
##   towns   —— 每座城的 id/x/y/zone/owner/gate/cluster（建筑 footprint）哈希
## 哈希一律存十进制字符串：Godot hash() 是 64 位整数，直存 JSON 会被 53 位精度截断。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
@warning_ignore("shadowed_global_identifier")
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

const DEFAULT_BASELINE := "res://tests/mapGenSnapshotBaseline.json"

## 运行时进世界实际参数：模板 Assets/Resources/MapData/world.json 的 options（与 A2 计时探针一致）。
const RUNTIME_OPTIONS := {
	"players": 1,
	"water": 0.27,
	"rock": 0.08,
	"forest": 0.21,
	"sea": 0.05,
	"zoneLandCells": 10000,
}

## 对比字段：除 wall_ms 外全部必须一致。
const COMPARE_KEYS := [
	"w", "h", "seed", "tilesHash", "tileCounts",
	"objectsTotal", "objectsHash", "objectTypes",
	"zonesCount", "zonesHash", "startsHash",
	"roadsCount", "roadsHash", "townsHash",
]

var args := {}
var passCount := 0
var fail := 0


func _ready() -> void:
	ParseArgs()
	Run.call_deferred()


func Run() -> void:
	get_tree().create_timer(900.0).timeout.connect(func() -> void:
		print("WATCHDOG TIMEOUT")
		get_tree().quit(1))
	if str(args.get("mode", "write")) == "check":
		RunCheck()
	else:
		RunWrite()


# ------------------------------------------------------------------ 写基线

func RunWrite() -> void:
	var _cases := CasesFromArgs()
	var _results: Array = []
	for _case in _cases:
		var _w := int(_case["w"])
		var _h := int(_case["h"])
		var _genSeed := int(_case["seed"])
		print("SNAPSHOT WRITE %dx%d seed=%d ..." % [_w, _h, _genSeed])
		var _snap := SnapshotCase(_w, _h, _genSeed)
		_results.append(_snap)
		print("  wall=%.0fms objects=%d zones=%d roads=%d" % [
			float(_snap["wallMs"]), int(_snap["objectsTotal"]),
			int(_snap["zonesCount"]), int(_snap["roadsCount"])])
		await get_tree().process_frame
	var _outPath := str(args.get("out", DEFAULT_BASELINE))
	var _file := FileAccess.open(_outPath, FileAccess.WRITE)
	if _file == null:
		push_error("快照写入失败: " + _outPath)
		get_tree().quit(1)
		return
	_file.store_string(JSON.stringify({"version": 1, "cases": _results}, "\t"))
	_file.close()
	print("SNAPSHOT BASELINE WRITTEN: %s (%d cases)" % [_outPath, _results.size()])
	get_tree().quit(0)


func CasesFromArgs() -> Array:
	if not args.has("sizes") and not args.has("seeds"):
		# 默认矩阵：>=3 个 seed × 512 + 1 个 256（256 用来证明小图路径没被动过）。
		var _cases: Array = []
		for _genSeed in [11, 22, 33]:
			_cases.append({"w": 512, "h": 512, "seed": _genSeed})
		_cases.append({"w": 256, "h": 256, "seed": 11})
		return _cases
	var _sizes: Array = []
	for _raw in str(args.get("sizes", "512x512")).split(",", false):
		var _parts := str(_raw).split("x", false)
		if _parts.size() == 2:
			_sizes.append({"w": int(_parts[0]), "h": int(_parts[1])})
	var _seeds: Array = []
	for _raw in str(args.get("seeds", "11")).split(",", false):
		_seeds.append(int(_raw))
	var _cases: Array = []
	for _size in _sizes:
		for _genSeed in _seeds:
			_cases.append({"w": int(_size["w"]), "h": int(_size["h"]), "seed": _genSeed})
	return _cases


# ------------------------------------------------------------------ 改后对比

func RunCheck() -> void:
	var _baselinePath := str(args.get("baseline", DEFAULT_BASELINE))
	if not FileAccess.file_exists(_baselinePath):
		push_error("基线不存在: " + _baselinePath + "（先不带参数跑一次写基线）")
		get_tree().quit(1)
		return
	var _text := FileAccess.get_file_as_string(_baselinePath)
	var _parser := JSON.new()
	if _parser.parse(_text) != OK or not (_parser.data is Dictionary):
		push_error("基线解析失败: " + _baselinePath)
		get_tree().quit(1)
		return
	var _cases: Array = (_parser.data as Dictionary).get("cases", [])
	for _rawCase in _cases:
		var _base: Dictionary = _rawCase
		var _w := int(_base["w"])
		var _h := int(_base["h"])
		var _genSeed := int(_base["seed"])
		var _label := "%dx%d seed=%d" % [_w, _h, _genSeed]
		print("SNAPSHOT CHECK %s ..." % _label)
		var _snap := SnapshotCase(_w, _h, _genSeed)
		Compare(_base, _snap, _label)
		await get_tree().process_frame
	print("")
	print("SNAPSHOT RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func Compare(base: Dictionary, snap: Dictionary, label: String) -> void:
	for _key in COMPARE_KEYS:
		if not Equal(base.get(_key), snap.get(_key)):
			fail += 1
			print("  FAIL %s · %s 基线=%s 改后=%s" % [label, _key, str(base.get(_key)), str(snap.get(_key))])
			return
	passCount += 1
	print("  PASS %s（wall 基线 %.0fms → 改后 %.0fms）" % [
		label, float(base.get("wallMs", 0.0)), float(snap["wallMs"])])


func Equal(a: Variant, b: Variant) -> bool:
	if a is Array and b is Array:
		if (a as Array).size() != (b as Array).size():
			return false
		for _i in range((a as Array).size()):
			if not Equal((a as Array)[_i], (b as Array)[_i]):
				return false
		return true
	if a is Dictionary and b is Dictionary:
		var _da: Dictionary = a
		var _db: Dictionary = b
		if _da.size() != _db.size():
			return false
		for _key in _da.keys():
			if not _db.has(_key) or not Equal(_da[_key], _db[_key]):
				return false
		return true
	if (a is float or a is int) and (b is float or b is int):
		return int(a) == int(b)
	return str(a) == str(b)


# ------------------------------------------------------------------ 快照

func SnapshotCase(w: int, h: int, genSeed: int) -> Dictionary:
	var _options := RUNTIME_OPTIONS.duplicate()
	_options["width"] = w
	_options["height"] = h
	_options["seed"] = genSeed
	var _t0 := Time.get_ticks_usec()
	var _map: Dictionary = GEN.Generate(_options)
	var _wallMs := float(Time.get_ticks_usec() - _t0) / 1000.0
	var _roads := RoadCells(_map)
	return {
		"w": w,
		"h": h,
		"seed": genSeed,
		"options": _options,
		"wallMs": _wallMs,
		"tilesHash": Hstr(_map.get("tiles", [])),
		"tileCounts": _map.get("counts", []),
		"objectsTotal": (_map.get("objects", []) as Array).size(),
		"objectsHash": Hstr(_map.get("objects", [])),
		"objectTypes": TypeCounts(_map.get("objects", [])),
		"zonesCount": (_map.get("zones", []) as Array).size(),
		"zonesHash": Hstr(_map.get("zones", [])),
		"startsHash": Hstr(_map.get("starts", [])),
		"roadsCount": _roads.size(),
		"roadsHash": Hstr(_roads),
		"townsHash": Hstr(TownRows(_map)),
	}


## ROAD..CITY_ROAD..MOUNTAIN_STAIRS..石桥：与 Gen.Summary 同一 range 口径，按行扫描取格子序列。
func RoadCells(map: Dictionary) -> Array:
	var _tiles: Array = map.get("tiles", [])
	var _cells: Array = []
	for _y in range(_tiles.size()):
		var _row: Array = _tiles[_y]
		for _x in range(_row.size()):
			var _terrain := int(_row[_x])
			if _terrain >= MODEL_DEFINE.ROAD and _terrain <= MODEL_DEFINE.BRIDGE:
				_cells.append(Vector2i(_x, _y))
	return _cells


func TypeCounts(objects: Array) -> Dictionary:
	var _byType := {}
	for _raw in objects:
		if _raw is Dictionary:
			var _type := str((_raw as Dictionary).get("type", ""))
			_byType[_type] = int(_byType.get(_type, 0)) + 1
	return _byType


## 城镇 footprint：gate + cluster（配楼/门/灯/龛的落点都在 objects 里，城门与配楼单独摘出）。
func TownRows(map: Dictionary) -> Array:
	var _rows: Array = []
	for _raw in map.get("objects", []):
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "town":
			continue
		_rows.append({
			"id": _obj.get("id", ""),
			"x": int(_obj.get("x", -1)),
			"y": int(_obj.get("y", -1)),
			"zone": int(_obj.get("zone", -1)),
			"owner": str(_obj.get("owner", "")),
			"gate": _obj.get("gate", Vector2i(-1, -1)),
			"cluster": _obj.get("cluster", []),
		})
	return _rows


func Hstr(value: Variant) -> String:
	return str(hash(value))


func ParseArgs() -> void:
	for _raw in OS.get_cmdline_user_args():
		var _arg := str(_raw)
		if _arg.begins_with("--"):
			var _body := _arg.substr(2)
			var _eq := _body.find("=")
			if _eq >= 0:
				args[_body.substr(0, _eq)] = _body.substr(_eq + 1)
			else:
				args[_body] = true
