extends Node

## 只读探针：物件 footprint 不得把路格连带封死。
## 加载真实世界场景，等产品自己读完后：
##   1) 遍历全图，凡地形 ROAD..BRIDGE（土路/砖石路/石阶/石板地/石桥）：footprint 溢出的
##      路格断言 _grid.is_point_solid(cell) == false；真有实体压着的格（物件锚点、瞭望塔
##      塔基两格）断言仍为 true。失败时打印第一个违规格与压在它上面的 footprint 来源。
##   2) 用产品自己的 _compute_move_range 取英雄附近可达范围，检查范围层漏判的可走路格
##      （A* 能在 MOVE_RANGE 步内走到的路格却没进范围）。
##   3) 若 MapData/world.json 存在，按 tests/_mine_grid_probe 的口径换图、用产品自己的
##      _build_grid_staged 重建网格再验一遍（复现存档图）。
## 不写死 seed / 坐标：尺寸、seed、英雄起点全部读当前世界或存档地图。
## 用法：Godot --headless --path . res://tests/RoadProbe.tscn

@warning_ignore("shadowed_global_identifier")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const SAVED_MAP := "res://Assets/Resources/MapData/world.json"
const FRAME_LIMIT := 20000
const REPORT_LIMIT := 8

var view: Control = null
var frames := 0
var started := false
var passCount := 0
var fail := 0


func _ready() -> void:
	print("PROBE road boot")
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	if _packed == null:
		print("PROBE world scene missing: %s" % WORLD_SCENE)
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
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _hero: Vector2i = view.get("heroView").get("_heroCell")
	var _footprints: Dictionary = view.get("loader").get("gridFootprints")
	var _byCell: Dictionary = view.get("loader").get("_objectsByCell")
	print("PROBE live map id=%s size=%dx%d seed=%d hero=%s objects=%d" % [
		str(_map.get("id", "")), _mapW, _mapH, int(_map.get("seed", 0)), str(_hero),
		(_map.get("objects", []) as Array).size()])
	if _grid == null:
		Check(false, "live 网格存在")
		Finish()
		return
	ScanMap("live", _map, _mapW, _mapH, _grid, _footprints, _byCell)
	var _liveRange: Dictionary = view.get("inputView").call("ComputeMoveRange", _hero)
	ScanRange("live", _hero, _liveRange)
	await ScanSaved()
	Finish()


## 全图路径格：footprint 溢出的路格必须可走；路格上真有实体（物件锚点、城门塔基两格）
## 仍按产品规则封死，单列计数并反向断言。第一个违规格连同 footprint 来源一起打出来。
func ScanMap(label: String, map: Dictionary, mapW: int, mapH: int, grid: AStarGrid2D,
		footprints: Dictionary, byCell: Dictionary) -> void:
	var _covered := Coverage(footprints)
	var _explicit := ExplicitBlocks(map, footprints, mapW, mapH)
	var _tiles: Array = map.get("tiles", [])
	var _roadTotal := 0
	var _explicitTotal := 0
	var _explicitOpenCells: Array = []
	var _explicitOpen := 0
	var _bad: Array = []
	for _y in range(mapH):
		var _row: Array = _tiles[_y] if _y < _tiles.size() else []
		var _rowW := mini(mapW, _row.size())
		for _x in range(_rowW):
			var _terrain := int(_row[_x])
			if _terrain < ADVENTURE_MODEL_DEFINE.ROAD or _terrain > ADVENTURE_MODEL_DEFINE.BRIDGE:
				continue
			_roadTotal += 1
			var _cell := Vector2i(_x, _y)
			if _explicit.has(_cell):
				_explicitTotal += 1
				if not grid.is_point_solid(_cell):
					_explicitOpen += 1
					_explicitOpenCells.append(_cell)
				continue
			if grid.is_point_solid(_cell):
				_bad.append(_cell)
	if _bad.is_empty() and _explicitOpen == 0:
		Check(true, "%s 路格只放行 footprint 连带（%d 格；实体格 %d 格仍封）" % [
			label, _roadTotal, _explicitTotal])
		return
	Check(false, "%s 路格只放行 footprint 连带（%d 格；违规格 %d，实体格被放行 %d）" % [
		label, _roadTotal, _bad.size(), _explicitOpen])
	for _index in range(mini(_bad.size(), REPORT_LIMIT)):
		var _cell: Vector2i = _bad[_index]
		print("PROBE %s BAD road cell=%s terrain=%s obj=%s covered_by=%s" % [
			label, str(_cell), GEN.TerrainName(WORLD_LOGIC.TerrainAt(map, _cell)),
			ObjLabel(byCell.get(_cell, {})), CoversText(_covered, _cell, byCell)])
	for _index in range(mini(_explicitOpenCells.size(), 4)):
		var _openCell: Vector2i = _explicitOpenCells[_index]
		print("PROBE %s OPEN 实体格被放行 %s obj=%s covered_by=%s" % [
			label, str(_openCell), ObjLabel(byCell.get(_openCell, {})),
			CoversText(_covered, _openCell, byCell)])
		# 附近的所有物件都打出来：判断是不是被城门兜底放行的那几格。
		for _rawNear in map.get("objects", []):
			var _near: Dictionary = _rawNear
			var _nearCell := Vector2i(int(_near.get("x", -1)), int(_near.get("y", -1)))
			if maxi(absi(_nearCell.x - _openCell.x), absi(_nearCell.y - _openCell.y)) > 1:
				continue
			var _nearOffsets: Array = footprints.get(_nearCell, [])
			var _covers := false
			for _rawOff in _nearOffsets:
				var _off: Vector2i = _rawOff
				if _nearCell + _off == _openCell:
					_covers = true
					break
			print("    近邻 %s/%s @%s block=%s footprint=%d 含该格=%s" % [
				str(_near.get("type", "")), str(_near.get("variant", "")), str(_nearCell),
				str(BlocksObject(_near)), _nearOffsets.size(), str(_covers)])


## 产品“实体格”口径（WorldView._blocks_cell + 锚点/塔基规则）：路格放行后仍应封的格。
## 与产品同判据；偏移不复制，塔基直接取 footprint 表里的值。
func ExplicitBlocks(map: Dictionary, footprints: Dictionary, mapW: int, mapH: int) -> Dictionary:
	var _cells: Dictionary = {}
	# 城门兜底：牌坊那格、瞭望塔锚点与门缝格，产品规则里永不被占地封死（11-04 定案）。
	var _gateOpen: Dictionary = {}
	for _rawGate in map.get("objects", []):
		if not (_rawGate is Dictionary):
			continue
		var _gateObj: Dictionary = _rawGate
		if str(_gateObj.get("type", "")) != "prop":
			continue
		var _gateVariant := str(_gateObj.get("variant", ""))
		var _gateCell := Vector2i(int(_gateObj.get("x", -1)), int(_gateObj.get("y", -1)))
		if ADVENTURE_MODEL_DEFINE.GATE_PASSABLE_PROPS.has(_gateVariant):
			_gateOpen[_gateCell] = true
		elif _gateVariant == "watchtower":
			_gateOpen[_gateCell] = true
			_gateOpen[_gateCell + ADVENTURE_MODEL_DEFINE.WATCHTOWER_PASSAGE] = true
	for _raw in map.get("objects", []):
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if not BlocksObject(_obj):
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if not WORLD_LOGIC.InBounds(_anchor, mapW, mapH):
			continue
		var _offsets: Array = footprints.get(_anchor, [])
		var _tower := (str(_obj.get("type", "")) == "prop"
			and str(_obj.get("variant", "")) == "watchtower")
		# 矿洞本体整块 footprint 都是实体障碍（产品 _build_grid_staged 同判据）：
		# 哪怕其中一格地形是路，也不放行。
		var _mine := str(_obj.get("type", "")) == "mine"
		# 房子/城镇主楼同理：立绘下半盖到的是屋里地面，压着路也还是屋里（11-04 定案）。
		var _building := str(_obj.get("type", "")) == "town" \
			or (str(_obj.get("type", "")) == "prop"
				and ADVENTURE_MODEL_DEFINE.BUILDING_PROPS.has(str(_obj.get("variant", ""))))
		if _offsets.is_empty():
			if not _gateOpen.has(_anchor):
				_cells[_anchor] = _anchor
			continue
		for _rawOff in _offsets:
			var _off: Vector2i = _rawOff
			if not _tower and not _mine and not _building and _off != Vector2i.ZERO:
				continue
			var _cell := _anchor + _off
			if WORLD_LOGIC.InBounds(_cell, mapW, mapH) and not _gateOpen.has(_cell):
				_cells[_cell] = _anchor
	return _cells


## 与 WorldView._blocks_cell 同判据：道具看 block（牌坊门洞不算），山/石/城镇/矿洞都算。
func BlocksObject(obj: Dictionary) -> bool:
	var _objectType := str(obj.get("type", ""))
	if _objectType == "prop":
		if ADVENTURE_MODEL_DEFINE.GATE_PASSABLE_PROPS.has(str(obj.get("variant", ""))):
			return false
		return bool(obj.get("block", false))
	return _objectType == "mountain" or _objectType == "rock" or _objectType == "town" or _objectType == "mine"


## 英雄附近的可达范围：产品范围层没包含、但 A* 能在 MOVE_RANGE 步内走到的路格算漏判
## （= 范围层仍把路当障碍）；走不到的路格（隔水等）不算。
func ScanRange(label: String, start: Vector2i, rangeCells: Dictionary) -> void:
	var _map: Dictionary = view.get("loader").get("map")
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	if _grid == null or not WORLD_LOGIC.InBounds(start, _mapW, _mapH):
		Check(false, "%s 范围起点合法（%s）" % [label, str(start)])
		return
	var _rangeMax := MoveRange()
	var _reachable := 0
	var _missed := 0
	var _first := Vector2i(-1, -1)
	var _samples: Array = []
	var _tiles: Array = _map.get("tiles", [])
	var _x0 := maxi(0, start.x - _rangeMax)
	var _y0 := maxi(0, start.y - _rangeMax)
	for _y in range(_y0, mini(_mapH, start.y + _rangeMax + 1)):
		var _row: Array = _tiles[_y] if _y < _tiles.size() else []
		for _x in range(_x0, mini(_mapW, mini(start.x + _rangeMax + 1, _row.size()))):
			var _terrain := int(_row[_x])
			if _terrain < ADVENTURE_MODEL_DEFINE.ROAD or _terrain > ADVENTURE_MODEL_DEFINE.BRIDGE:
				continue
			var _cell := Vector2i(_x, _y)
			if _cell == start or rangeCells.has(_cell):
				_reachable += 1
				if _samples.size() < REPORT_LIMIT:
					_samples.append(_cell)
				continue
			var _path: Array = view.call("FindPath", start, _cell)
			if _path.size() >= 2 and _path.size() - 1 <= _rangeMax:
				_missed += 1
				if _first.x < 0:
					_first = _cell
	if _reachable == 0:
		print("PROBE %s 英雄 %s 附近 %d 格内没有可走的路格（附近无路，跳过可达断言）" % [
			label, str(start), _rangeMax])
		return
	Check(_missed == 0, "%s 英雄 %s 附近路格可达（已可达 %d 格，漏判 %d，首个 %s，样例 %s）" % [
		label, str(start), _reachable, _missed, str(_first), str(_samples)])


## 范围半径取产品常量，不在探针里复制一份（常量只有 WorldView.MOVE_RANGE 一处）。
func MoveRange() -> int:
	var _result := 10
	var _script: Script = view.get_script()
	if _script != null:
		_result = int((_script.get_script_constant_map() as Dictionary).get("MOVE_RANGE", _result))
	return _result


## 复现：把产品视图换成当前 world.json，用产品自己的 _build_grid_staged 重建网格再验一遍。
func ScanSaved() -> void:
	if not FileAccess.file_exists(SAVED_MAP):
		print("PROBE saved map missing: %s（跳过复现）" % SAVED_MAP)
		return
	var _saved: Dictionary = GEN.LoadMap(SAVED_MAP)
	if _saved.is_empty():
		Check(false, "saved 存档可读取（%s）" % SAVED_MAP)
		return
	var _mapW := int(_saved.get("width", 0))
	var _mapH := int(_saved.get("height", 0))
	var _objects: Array = _saved.get("objects", [])
	print("PROBE saved map id=%s size=%dx%d seed=%d objects=%d" % [
		str(_saved.get("id", "")), _mapW, _mapH, int(_saved.get("seed", 0)), _objects.size()])
	var _stream = view.get("loader").get("objectStream")
	var _disaster = view.get("loader").get("disasterLayer")
	var _byCell: Dictionary = view.get("loader").get("_objectsByCell")
	var _footprints: Dictionary = view.get("loader").get("gridFootprints")
	if _stream == null or _disaster == null:
		Check(false, "saved 物件件/灾件可重建网格")
		return
	var _start := Vector2i(-1, -1)
	var _starts: Array = _saved.get("starts", [])
	if not _starts.is_empty() and _starts[0] is Dictionary:
		var _hero: Dictionary = (_starts[0] as Dictionary).get("hero", {})
		_start = Vector2i(int(_hero.get("x", 0)), int(_hero.get("y", 0)))
	view.get("loader").set("map", _saved)
	view.get("loader").set("_mapW", _mapW)
	view.get("loader").set("_mapH", _mapH)
	if WORLD_LOGIC.InBounds(_start, _mapW, _mapH):
		view.get("heroView").set("_heroCell", _start)
	_stream.call("ConfigureMap", _saved, _mapW, _mapH, view.get("MapRoot"), view.get("MapClip"),
		_byCell, _footprints, view.get("loader").get("_debris"), _disaster.call("Scorched"))
	_byCell.clear()
	_footprints.clear()
	(_stream.call("Specs") as Dictionary).clear()
	for _raw in _objects:
		if _raw is Dictionary:
			_stream.call("CollectMapObject", _raw)
	# _build_grid_staged 是分帧协程：灾件拿到同一个新网格才说明跑到最后一行（bind_walkability）。
	view.get("loader").call("BuildGridStaged")
	var _deadline := Time.get_ticks_msec() + 120000
	var _grid: AStarGrid2D = null
	while Time.get_ticks_msec() < _deadline:
		_grid = view.get("loader").get("_grid")
		if _grid != null and _disaster.get("_grid") == _grid:
			break
		await get_tree().process_frame
		_grid = null
	if _grid == null:
		Check(false, "saved _build_grid_staged 完成")
		return
	ScanMap("saved", _saved, _mapW, _mapH, _grid, _footprints, _byCell)
	if WORLD_LOGIC.InBounds(_start, _mapW, _mapH):
		var _savedRange: Dictionary = view.get("inputView").call("ComputeMoveRange", _start)
		ScanRange("saved", _start, _savedRange)
	else:
		print("PROBE saved map 没有 starts.hero，跳过范围断言")


## footprint 覆盖反查：格 → 压在它上面的锚点（锚点格本身也算被自己盖住）。
func Coverage(footprints: Dictionary) -> Dictionary:
	var _covered: Dictionary = {}
	for _rawAnchor in footprints.keys():
		var _anchor: Vector2i = _rawAnchor
		AddCover(_covered, _anchor, _anchor)
		var _offsets: Array = footprints.get(_rawAnchor, [])
		for _rawOff in _offsets:
			var _off: Vector2i = _rawOff
			if _off == Vector2i.ZERO:
				continue
			AddCover(_covered, _anchor + _off, _anchor)
	return _covered


func AddCover(covered: Dictionary, cell: Vector2i, anchor: Vector2i) -> void:
	var _anchors: Array = covered.get(cell, [])
	if _anchors.is_empty():
		covered[cell] = [anchor]
	elif not _anchors.has(anchor):
		_anchors.append(anchor)


func CoversText(covered: Dictionary, cell: Vector2i, byCell: Dictionary) -> String:
	var _anchors: Array = covered.get(cell, [])
	if _anchors.is_empty():
		return "none"
	var _parts := PackedStringArray()
	for _rawAnchor in _anchors:
		var _anchor: Vector2i = _rawAnchor
		_parts.append("%s:%s off=%s" % [
			str(_anchor), ObjLabel(byCell.get(_anchor, {})), str(cell - _anchor)])
	return "; ".join(_parts)


func ObjLabel(obj: Dictionary) -> String:
	if obj.is_empty():
		return "-"
	var _type := str(obj.get("type", "?"))
	var _variant := str(obj.get("variant", ""))
	if _variant.is_empty():
		return _type
	return "%s:%s" % [_type, _variant]


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func Finish() -> void:
	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
