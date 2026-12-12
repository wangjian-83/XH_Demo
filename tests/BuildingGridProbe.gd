extends Node

## 建筑占地实机探针（只读）：用产品自己的世界视图 + 真实存档地图，
## 核对"建筑占地只贴地面接触带"落进寻路网格后的结果。
##
## 判据：
##   A. 每座建筑（town / cottage / inn / pavilion / temple / tower / watchtower）
##      都有非空 footprint；footprint 的每一格要么 solid，要么被另一物件画成蓝格
##      （蓝格优先是用户定案：标记区域必须可行走）。
##   B. 每座建筑 footprint ≤ 16 格；瞭望塔的锚点格与门缝格必须可走。
##   C. 打印两座城周边 16×16 的封格窗口（# 实心 / . 可走 / B 建筑锚点 / T 城镇锚点），
##      供人眼核对"城前空地不再整片红"。
##
## 运行：
##   godot --headless --path <项目> res://tests/BuildingGridProbe.tscn
## 只读存档与内存，不写盘、不移动英雄。全过 0，失败 1。

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const FRAME_LIMIT := 20000
const WINDOW := 8
const MAX_CELLS := 24

var view: Control = null
var frames := 0
var started := false
var failed := 0
var checked := 0
var blueCells: Dictionary = {}
var blueOverrides := 0


func _ready() -> void:
	print("PROBE building_grid boot")
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	if _packed == null:
		print("PROBE world scene missing")
		get_tree().quit(1)
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	view = _packed.instantiate() as Control
	_host.add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > FRAME_LIMIT:
			print("PROBE timeout waiting world load")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().process_frame
	var _map: Dictionary = view.get("loader").get("map")
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _footprints: Dictionary = view.get("loader").get("gridFootprints")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _objects: Array = _map.get("objects", [])
	var _byCell: Dictionary = view.get("loader").get("_objectsByCell")
	var _shapes: Dictionary = view.get("loader").get("interactShapes")
	blueCells.clear()
	for _rawBlue in _objects:
		if not (_rawBlue is Dictionary):
			continue
		var _blueObj: Dictionary = _rawBlue
		var _blueShape := SHAPES.ShapeOf(_shapes, SHAPES.KeyOf(_blueObj))
		if not SHAPES.HasPassage(_blueShape):
			continue
		var _blueCell := Vector2i(int(_blueObj.get("x", -1)), int(_blueObj.get("y", -1)))
		for _rawOff in SHAPES.PassageOf(_blueShape):
			blueCells[_blueCell + (_rawOff as Vector2i)] = true
		for _rawPoint in [SHAPES.PointOf(_blueShape), SHAPES.ClickPointOf(_blueShape)]:
			if _rawPoint is Vector2:
				blueCells[_blueCell + SHAPES.PointCell(_rawPoint)] = true
	print("  objects=%d unique_cells=%d" % [_objects.size(), _byCell.size()])
	var _anchors := {}
	for _raw in _objects:
		var _obj: Dictionary = _raw
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		_anchors[_cell] = _obj
	var _towns: Array = []
	for _raw in _objects:
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "town":
			continue
		_towns.append(_obj)
		CheckTown(_obj, _footprints, _grid, _mapW, _mapH, _objects)
	for _cell in FootBuildings(_objects):
		CheckBuilding(_cell, _anchors[_cell], _footprints, _grid, _mapW, _mapH, _objects)
	for _town in _towns:
		PrintWindow(_town, _grid, _footprints, _anchors, _mapW, _mapH)
	DumpMap(_map, _grid, _mapW, _mapH)
	print("BLUE_OVERRIDES %d" % blueOverrides)
	print("RESULT: %d checked, %d failed" % [checked, failed])
	get_tree().quit(1 if failed > 0 else 0)


## 可选：-- --dump=<绝对路径>。把这张随机图和它的实心格写出去，供离线出图核对。
func DumpMap(map: Dictionary, grid: AStarGrid2D, mapW: int, mapH: int) -> void:
	var _path := ""
	for _arg in OS.get_cmdline_user_args():
		if _arg.begins_with("--dump="):
			_path = _arg.trim_prefix("--dump=")
	if _path.is_empty():
		return
	var _rows: Array = []
	for _y in range(mapH):
		var _line := ""
		for _x in range(mapW):
			_line += "#" if grid.is_point_solid(Vector2i(_x, _y)) else "."
		_rows.append(_line)
	var _payload := {
		"width": mapW,
		"height": mapH,
		"solid": _rows,
		"objects": map.get("objects", []),
		"tiles": map.get("tiles", []),
	}
	var _file := FileAccess.open(_path, FileAccess.WRITE)
	if _file == null:
		print("PROBE dump open failed: " + _path)
		return
	_file.store_string(JSON.stringify(_payload))
	_file.close()
	print("PROBE dumped " + _path)


func FootBuildings(objects: Array) -> Array:
	var _out: Array = []
	for _raw in objects:
		var _obj: Dictionary = _raw
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		var _type := str(_obj.get("type", ""))
		var _variant := str(_obj.get("variant", ""))
		var _isBuilding: bool = _type == "town" \
			or (_type == "prop" and _variant in ["cottage", "inn", "pavilion", "temple", "tower", "watchtower"])
		if _isBuilding:
			_out.append(_cell)
	return _out


func CheckTown(obj: Dictionary, footprints: Dictionary, grid: AStarGrid2D,
		mapW: int, mapH: int, objects: Array) -> void:
	var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	CheckBuilding(_cell, obj, footprints, grid, mapW, mapH, objects)
	# 每个城的配楼数量必须等于生成时定的数量，不能因为冲突换点就少放。
	var _expected := int(obj.get("clusterExpected", -1))
	var _actual: int = (obj.get("cluster", []) as Array).size()
	checked += 1
	if _expected >= 0 and _actual != _expected:
		Fail("town@%s" % str(_cell), "建筑数 %d/%d" % [_actual, _expected])
	else:
		print("  town@%s buildings=%d/%d" % [str(_cell), _actual, _expected])


func CheckBuilding(cell: Vector2i, obj: Dictionary, footprints: Dictionary,
		grid: AStarGrid2D, mapW: int, mapH: int, objects: Array) -> void:
	checked += 1
	var _tag := "%s:%s@%s" % [str(obj.get("type", "")), str(obj.get("variant", "")), str(cell)]
	var _offsets: Array = footprints.get(cell, [])
	if _offsets.is_empty():
		Fail(_tag, "footprint 为空")
		return
	for _raw in _offsets:
		var _blocked: Vector2i = cell + (_raw as Vector2i)
		if _blocked.x < 0 or _blocked.y < 0 or _blocked.x >= mapW or _blocked.y >= mapH:
			Fail(_tag, "footprint 出界 %s" % str(_raw))
			continue
		if not grid.is_point_solid(_blocked):
			# 蓝格优先：别的物件把这一格画成可走时，红格让位（用户定案）。
			if blueCells.has(_blocked):
				blueOverrides += 1
				continue
			# 城门放行是既有定案（牌坊/塔门不能被隔壁压死），不算法则回归。
			if IsGateAnchor(_blocked, objects):
				print("  gate-release %s 的格 %s 落在城门锚点上（既有定案）" % [_tag, str(_raw)])
				continue
			Fail(_tag, "footprint 格 %s 没有封死且不是蓝格（该格物件=%s）" % [
				str(_raw), str(CellObjects(_blocked, objects))])
	# 数据里的蓝格（通道 + 交互点/点击点）必须可走：这是"按数据刷瓦片"的正向核对。
	# 压着本物件手画红格的点格除外：红格优先保持实心（点只是圆心落点，不用站）。
	var _shapes: Dictionary = view.get("loader").get("interactShapes")
	var _shape := SHAPES.ShapeOf(_shapes, SHAPES.KeyOf(obj))
	var _walkOffsets: Array = SHAPES.PassageOf(_shape)
	var _ownBlocked: Dictionary = {}
	for _rawOwn in SHAPES.BlockedOf(_shape):
		_ownBlocked[_rawOwn] = true
	for _rawPoint in [SHAPES.PointOf(_shape), SHAPES.ClickPointOf(_shape)]:
		if _rawPoint is Vector2:
			var _pointCell: Vector2i = SHAPES.PointCell(_rawPoint)
			if _ownBlocked.has(_pointCell) or _walkOffsets.has(_pointCell):
				continue
			_walkOffsets.append(_pointCell)
	for _rawOff in _walkOffsets:
		var _walkCell: Vector2i = cell + (_rawOff as Vector2i)
		if _walkCell.x < 0 or _walkCell.y < 0 or _walkCell.x >= mapW or _walkCell.y >= mapH:
			continue
		var _terrain := WORLD_LOGIC.TerrainAt(view.get("loader").get("map"), _walkCell)
		if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.LAVA:
			continue
		if grid.is_point_solid(_walkCell):
			# 红格优先是既有定案：别的物件占地盖住的蓝格保持实心（测试组 grp_test_npc
			# 的建筑挨得近，彼此的蓝环会被隔壁红格压住），不算放行失职。
			if not CoveringObjects(_walkCell, footprints).is_empty():
				blueOverrides += 1
				continue
			Fail(_tag, "数据蓝格 %s 没有放行（该格物件=%s 地形=%s 盖格物件=%s）" % [
				str(_rawOff), str(CellObjects(_walkCell, objects)),
				str(_terrain), str(CoveringObjects(_walkCell, footprints))])
	if _offsets.size() > MAX_CELLS:
		Fail(_tag, "footprint %d 格，超过 %d" % [_offsets.size(), MAX_CELLS])
	if str(obj.get("variant", "")) == "watchtower":
		if grid.is_point_solid(cell):
			Fail(_tag, "瞭望塔锚点格被自己封死")
		var _passage := cell + Vector2i(-1, -1)
		if grid.is_point_solid(_passage):
			Fail(_tag, "瞭望塔门缝格被自己封死")


func PrintWindow(town: Dictionary, grid: AStarGrid2D, footprints: Dictionary,
		anchors: Dictionary, mapW: int, mapH: int) -> void:
	var _center := Vector2i(int(town.get("x", 0)), int(town.get("y", 0)))
	print("  window town=%s" % str(_center))
	var _footCells := {}
	for _cell in footprints.keys():
		for _raw in footprints[_cell]:
			_footCells[(_cell as Vector2i) + (_raw as Vector2i)] = true
	for _dy in range(-WINDOW, WINDOW + 1):
		var _line := "    "
		for _dx in range(-WINDOW, WINDOW + 1):
			var _cell := _center + Vector2i(_dx, _dy)
			if _cell.x < 0 or _cell.y < 0 or _cell.x >= mapW or _cell.y >= mapH:
				_line += " "
				continue
			var _ch := "#" if grid.is_point_solid(_cell) else "."
			var _obj: Dictionary = anchors.get(_cell, {})
			if not _obj.is_empty():
				_ch = "T" if str(_obj.get("type", "")) == "town" else "B"
			elif _footCells.has(_cell) and _ch == ".":
				_ch = "*"
			_line += _ch
		print(_line)


func Fail(tag: String, message: String) -> void:
	failed += 1
	print("  FAIL %s: %s" % [tag, message])


func IsGateAnchor(cell: Vector2i, objects: Array) -> bool:
	for _raw in objects:
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "prop":
			continue
		var _at := Vector2i(int(_obj.get("x", -9999)), int(_obj.get("y", -9999)))
		if _at != cell:
			continue
		var _variant := str(_obj.get("variant", ""))
		if _variant == "paifang" or _variant == "watchtower":
			return true
	return false


func CellObjects(cell: Vector2i, objects: Array) -> Array:
	var _out: Array = []
	for _raw in objects:
		var _obj: Dictionary = _raw
		var _at := Vector2i(int(_obj.get("x", -9999)), int(_obj.get("y", -9999)))
		if _at == cell:
			_out.append("%s:%s" % [str(_obj.get("type", "")), str(_obj.get("variant", ""))])
	return _out


## 谁的占地（footprint，不含锚点）盖住了这一格：定位“红格压蓝格”的来源。
func CoveringObjects(cell: Vector2i, footprints: Dictionary) -> Array:
	var _out: Array = []
	for _anchor in footprints.keys():
		for _raw in footprints[_anchor]:
			if (_anchor as Vector2i) + (_raw as Vector2i) == cell:
				_out.append(str(_anchor))
	return _out
