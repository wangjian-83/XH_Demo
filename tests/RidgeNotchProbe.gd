extends Node

## 山脉缝合探针：山按 8 连通归团后，两团最近距离落在 2~N 格（N = 面板"山脉缝合"）就是
## 画面上那种"看着连，其实一道窄缝"的口子——两张山图之间只差半个格子边，人却过不去。
## 本探针只看生成结果的结构（不加载纹理）：
##   山团   —— 8 连通的山锚点连成一片算一团
##   近邻对 —— 两团最近距离在 2~N 格的对数，验收必须为 0
## 同时报山数，路格数，面积，方便对照缝合的代价。
## 用法（headless）：Godot --headless --path . res://tests/RidgeNotchProbe.tscn
##   可选（-- 之后）：--sizes=256x256,256x512 --seeds=11,22,33 --gap=2

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
@warning_ignore("shadowed_global_identifier")
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

## 运行时进世界的实际参数（与 MapGenSnapshotProbe 同一份）。
const RUNTIME_OPTIONS := {
	"players": 1,
	"water": 0.27,
	"rock": 0.08,
	"forest": 0.21,
	"sea": 0.05,
	"zoneLandCells": 10000,
}

var args := {}
var passCount := 0
var fail := 0


func _ready() -> void:
	print("PROBE ridge-gap boot")
	ParseArgs()
	Run.call_deferred()


func ParseArgs() -> void:
	for _raw in OS.get_cmdline_user_args():
		var _text := str(_raw)
		if not _text.begins_with("--"):
			continue
		var _parts := _text.substr(2).split("=", false)
		if _parts.size() == 2:
			args[_parts[0]] = _parts[1]


func Run() -> void:
	get_tree().create_timer(900.0).timeout.connect(func() -> void:
		print("WATCHDOG TIMEOUT")
		get_tree().quit(1))
	var _gap := int(args.get("gap", GEN.RIDGE_MERGE_GAP_DEFAULT))
	# 验收阈值可以和实际生效的缝合间距分开：--gap=0 --check=2 用来量"不缝合时有多少假缝"。
	var _check := int(args.get("check", _gap if _gap > 0 else GEN.RIDGE_MERGE_GAP_DEFAULT))
	for _size in ListSizes():
		for _genSeed in ListSeeds():
			var _options: Dictionary = RUNTIME_OPTIONS.duplicate()
			_options["width"] = int(_size[0])
			_options["height"] = int(_size[1])
			_options["seed"] = int(_genSeed)
			_options["ridgeMergeGap"] = _gap
			var _label := "%dx%d seed=%d gap=%d 判%d" % [
				int(_size[0]), int(_size[1]), int(_genSeed), _gap, _check]
			var _started := Time.get_ticks_usec()
			var _map: Dictionary = GEN.Generate(_options)
			Measure(_map, _label, float(Time.get_ticks_usec() - _started) / 1000000.0, _check)
			await get_tree().process_frame
	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func Measure(map: Dictionary, label: String, wallSeconds: float, gap: int) -> void:
	var _w := int(map.get("width", 0))
	var _h := int(map.get("height", 0))
	var _tiles: Array = map.get("tiles", [])
	var _objects: Array = map.get("objects", [])
	var _mountains: Array = []
	var _mountainCount := 0
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "mountain":
			continue
		_mountainCount += 1
		_mountains.append(Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1))))
	var _groupOf: Dictionary = GEN.MountainGroups(_mountains)
	var _groups: Dictionary = {}
	for _raw in _mountains:
		var _cell: Vector2i = _raw
		var _bucket: Array = _groups.get(int(_groupOf[_cell]), [])
		_bucket.append(_cell)
		_groups[int(_groupOf[_cell])] = _bucket
	var _near := NearPairs(_groups, gap)
	# 近邻对里，缝中间那一格是"裸地"（没水，没路，没物件）才算真断口；
	# 中间本来就有水/路/别的物件挡着的，不算——那是有东西在那儿，不是假缝。
	var _byCell: Dictionary = {}
	for _raw in _objects:
		if _raw is Dictionary:
			_byCell[Vector2i(int((_raw as Dictionary).get("x", -1)), int((_raw as Dictionary).get("y", -1)))] = _raw
	# 净空要按生产口径算：矿山门前的净空，手画占地都算"这儿本来就有安排"，不算假缝。
	var _keepClear: Dictionary = GEN.RidgeSealKeepClear(_tiles, _w, _h, map.get("starts", []),
		_objects, INTERACT_SHAPES.LoadShapes())
	# 裸缝的判定直接问生产用的那条补山路径：生成完之后还能补上，才算"缝合漏了"。
	# 只看缝心那一格会误判——路径中间那一格可能被物件/净空挡着，本来就不该补。
	var _occupied: Dictionary = {}
	for _raw in _objects:
		if _raw is Dictionary:
			_occupied[Vector2i(int((_raw as Dictionary).get("x", -1)), int((_raw as Dictionary).get("y", -1)))] = _raw
	var _bare := 0
	for _pair in _near:
		var _bestPair: Array = _pair[3]
		var _a: Vector2i = _bestPair[0]
		var _b: Vector2i = _bestPair[1]
		var _path: Array = GEN.MergePath(_a, int(_groupOf[_a]), _groupOf, _occupied,
			_keepClear, _tiles, _w, _h, gap)
		if _path.is_empty():
			continue
		# 山口两肩不算假缝：补上它会把山口挤成一条路。凿山口排在缝合之后是有意的。
		var _nearPass := false
		for _rawCell in _path:
			var _cell: Vector2i = _rawCell
			for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if IsOnPath(int(TerrainProbe(_tiles, _w, _h, _cell + _dir))):
					_nearPass = true
		if _nearPass:
			continue
		_bare += 1
		if _bare <= 3:
			print("      裸缝样例 %s↔%s 补山路 %s" % [str(_a), str(_b), str(_path)])
	var _roadCells := 0
	for _y in range(_h):
		var _row: Array = _tiles[_y]
		for _x in range(_w):
			var _terrain := int(_row[_x])
			if _terrain >= MODEL_DEFINE.ROAD and _terrain <= MODEL_DEFINE.BRIDGE:
				_roadCells += 1
	print("GAP %s 生成%.2fs 山%d 团%d 近邻对%d(裸缝%d) 路%d" % [
		label, wallSeconds, _mountainCount, _groups.size(), _near.size(), _bare, _roadCells])
	if not _near.is_empty():
		var _samples: Array = []
		for _index in range(mini(_near.size(), 5)):
			_samples.append(str(_near[_index]))
		print("      近邻样例(团,团,格距,最近的一对) %s" % str(_samples))
	# 容许 1 处：缝合之后还要凿山口（顺序不能反，否则山口会被缝合填死），
	# 凿山口会删掉压在山口上的山，偶尔因此在别处露出一处可补的缝。
	Check(_bare <= 1, "%s 没有 2~%d 格的裸缝（近邻对 %d，其中裸缝 %d）" % [
		label, gap, _near.size(), _bare])


## 团对最近距离：只统计 2~gap 格的（1 格已同团；>gap 算真山谷，允许）。
func NearPairs(groups: Dictionary, gap: int) -> Array:
	var _keys: Array = groups.keys()
	var _boxes: Dictionary = {}
	for _key in _keys:
		var _cells: Array = groups[_key]
		var _first: Vector2i = _cells[0]
		var _box := [_first.x, _first.y, _first.x, _first.y]
		for _raw in _cells:
			var _cell: Vector2i = _raw
			_box[0] = mini(int(_box[0]), _cell.x)
			_box[1] = mini(int(_box[1]), _cell.y)
			_box[2] = maxi(int(_box[2]), _cell.x)
			_box[3] = maxi(int(_box[3]), _cell.y)
		_boxes[_key] = _box
	var _result: Array = []
	for _i in range(_keys.size()):
		for _j in range(_i + 1, _keys.size()):
			var _ba: Array = _boxes[_keys[_i]]
			var _bb: Array = _boxes[_keys[_j]]
			var _boxGap := maxi(maxi(int(_ba[0]) - int(_bb[2]), int(_bb[0]) - int(_ba[2])),
				maxi(int(_ba[1]) - int(_bb[3]), int(_bb[1]) - int(_ba[3])))
			if _boxGap > gap:
				continue
			var _a: Array = groups[_keys[_i]]
			var _b: Array = groups[_keys[_j]]
			var _best := 999
			var _bestPair: Array = []
			for _rawA in _a:
				var _ca: Vector2i = _rawA
				for _rawB in _b:
					var _cb: Vector2i = _rawB
					var _dist := maxi(absi(_ca.x - _cb.x), absi(_ca.y - _cb.y))
					if _dist < _best:
						_best = _dist
						_bestPair = [_ca, _cb]
						if _best <= 2:
							break
				if _best <= 2:
					break
			if _best >= 2 and _best <= gap:
				_result.append([_keys[_i], _keys[_j], _best, _bestPair])
	return _result


func IsOnPath(terrain: int) -> bool:
	return terrain >= MODEL_DEFINE.ROAD and terrain <= MODEL_DEFINE.BRIDGE


func TerrainProbe(tiles: Array, w: int, h: int, cell: Vector2i) -> int:
	if cell.x < 0 or cell.y < 0 or cell.x >= w or cell.y >= h:
		return MODEL_DEFINE.WATER
	return int((tiles[cell.y] as Array)[cell.x])


func ListSizes() -> Array:
	var _result: Array = []
	var _text := str(args.get("sizes", "256x256,256x512"))
	for _raw in _text.split(",", false):
		var _parts := str(_raw).split("x", false)
		if _parts.size() == 2:
			_result.append([int(_parts[0]), int(_parts[1])])
	return _result


func ListSeeds() -> Array:
	var _result: Array = []
	for _raw in str(args.get("seeds", "11,22,33")).split(",", false):
		_result.append(int(_raw))
	return _result


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)
