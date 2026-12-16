extends Node

## 一次性探针（只读）：矿洞封路核对。
## 世界场景正常加载后，把 view 的地图换成 MapData/world.json（seed 614417 那张老图），
## 用产品自己的物件件重建登记，用产品自己的 _build_grid_staged 重建寻路网格，再遍历所有 mine：
##   · mine 立绘盖住的格（山体画面）是否 solid —— 不 solid 就是能从矿洞里穿过去；
##   · “矿洞正前方两排”五格（map_gen_job.CollectRidgeMineSpots 同款偏移）的
##     tile / object / footprint / grid solid —— 找“门口空地判红”的来源。
## 只改探针自己的进程状态：不存盘，不改地图文件，不改格子。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

const SAVED_MAP := "res://Assets/Resources/MapData/world.json"
const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
## 生成规则里“矿洞正前方两排”的偏移（map_gen_job.CollectRidgeMineSpots 里那五个）。
const FRONT_OFFSETS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(2, 0), Vector2i(0, 2), Vector2i(1, 1)]
const FRAME_LIMIT := 20000

var view: Control = null
var frames := 0
var started := false


func _ready() -> void:
	print("PROBE mine_grid boot")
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
	var _saved: Dictionary = GEN.LoadMap(SAVED_MAP)
	if _saved.is_empty():
		print("PROBE saved map missing: %s" % SAVED_MAP)
		get_tree().quit(1)
		return
	var _mapW := int(_saved.get("width", 0))
	var _mapH := int(_saved.get("height", 0))
	var _allObjects: Array = _saved.get("objects", [])
	print("PROBE saved id=%s size=%dx%d seed=%d objects=%d" % [
		str(_saved.get("id", "")), _mapW, _mapH, int(_saved.get("seed", 0)), _allObjects.size()])
	# 换图：view 的 map/_map_w/_map_h 指向存档图；共享登记原地清空后按产品顺序重收，
	# 网格交给产品自己的分帧协程 _build_grid_staged（探针只等它跑完）。
	view.get("loader").set("map", _saved)
	view.get("loader").set("_mapW", _mapW)
	view.get("loader").set("_mapH", _mapH)
	var _stream = view.get("loader").get("objectStream")
	var _disaster = view.get("loader").get("disasterLayer")
	var _byCell: Dictionary = view.get("loader").get("_objectsByCell")
	var _footprints: Dictionary = view.get("loader").get("gridFootprints")
	if _stream == null or _disaster == null:
		print("PROBE object stream / disaster layer missing")
		get_tree().quit(1)
		return
	_stream.call("ConfigureMap", _saved, _mapW, _mapH, view.get("MapRoot"), view.get("MapClip"),
		_byCell, _footprints, view.get("loader").get("_debris"), _disaster.call("Scorched"))
	_byCell.clear()
	_footprints.clear()
	(_stream.call("Specs") as Dictionary).clear()
	for _raw in _allObjects:
		if _raw is Dictionary:
			_stream.call("CollectMapObject", _raw)
	# _build_grid_staged 是分帧协程：_grid 开头就换新，bind_walkability 在最后才绑。
	# 用它当完成哨兵，等灾件拿到同一个新网格再开扫。
	view.get("loader").call("BuildGridStaged")
	var _deadline := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < _deadline:
		var _probeGrid: AStarGrid2D = view.get("loader").get("_grid")
		if _probeGrid != null and _disaster.get("_grid") == _probeGrid:
			break
		await get_tree().process_frame
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	if _grid == null or _disaster.get("_grid") != _grid:
		print("PROBE grid build timeout")
		get_tree().quit(1)
		return
	print("PROBE registry objects=%d footprints=%d" % [_byCell.size(), _footprints.size()])
	Scan(_saved, _mapW, _mapH, _stream, _grid, _byCell, _footprints)
	get_tree().quit(0)


func Scan(saved: Dictionary, mapW: int, mapH: int, stream, grid: AStarGrid2D,
		byCell: Dictionary, footprints: Dictionary) -> void:
	# 反查：哪些物件的封路偏移盖住了这一格（区分“别家山体立绘的合法红”和“凭空红”）。
	var _covered: Dictionary = {}
	for _rawCell in footprints.keys():
		var _anchor: Vector2i = _rawCell
		for _rawOff in footprints[_anchor]:
			var _off: Vector2i = _rawOff
			var _cell := _anchor + _off
			if not _covered.has(_cell):
				_covered[_cell] = []
			(_covered[_cell] as Array).append(_anchor)
	var _mines: Array = []
	for _raw in saved.get("objects", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "mine":
			_mines.append(_raw)
	print("PROBE mines=%d" % _mines.size())
	for _rawOff in FRONT_OFFSETS:
		var _off: Vector2i = _rawOff
		print("PROBE front offset %s -> 屏幕(%d,%d)" % [
			str(_off), (_off.x - _off.y) * 88, (_off.x + _off.y) * 44])
	# 计数：mine 锚点（门洞前的空地），mine 立绘盖住却可走的格，门口两类红。
	var _anchorSolid := 0
	var _bodyTotal := 0
	var _bodyOpen := 0
	var _frontBare := 0
	var _frontArt := 0
	var _frontArtUnseen := 0
	var _frontObj := 0
	for _index in range(_mines.size()):
		var _obj: Dictionary = _mines[_index]
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		var _spec: Dictionary = stream.call("ObjectSpec", _obj)
		var _mass: Array = stream.call("MassFootprint", _spec)
		var _footprint: Array = footprints.get(_cell, [])
		var _anchor := grid.is_point_solid(_cell)
		if _anchor:
			_anchorSolid += 1
		# mine 自己立绘盖住的格（山体画面）：锚点除外（锚点格是门口空地）。
		var _openCells: Array = []
		var _bodyCount := 0
		for _rawOff in _mass:
			var _off: Vector2i = _rawOff
			if _off == Vector2i.ZERO:
				continue
			var _bodyCell := _cell + _off
			if not WORLD_LOGIC.InBounds(_bodyCell, mapW, mapH):
				continue
			_bodyCount += 1
			_bodyTotal += 1
			if not grid.is_point_solid(_bodyCell):
				_bodyOpen += 1
				_openCells.append(_bodyCell)
		print("PROBE MINE %d cell=%s tile=%s footprint=%s anchor_solid=%s body_open=%d/%d open=%s" % [
			_index, str(_cell), GEN.TerrainName(WORLD_LOGIC.TerrainAt(saved, _cell)),
			str(_footprint), str(_anchor), _openCells.size(), _bodyCount, str(_openCells)])
		var _parts: Array = []
		for _rawOff in FRONT_OFFSETS:
			var _off: Vector2i = _rawOff
			var _front := _cell + _off
			if not WORLD_LOGIC.InBounds(_front, mapW, mapH):
				_parts.append("%s:OUT" % str(_off))
				continue
			var _tile := WORLD_LOGIC.TerrainAt(saved, _front)
			var _here: Dictionary = byCell.get(_front, {})
			var _fpHere: Array = footprints.get(_front, [])
			var _solid := grid.is_point_solid(_front)
			_parts.append("%s %s obj=%s fp=%d solid=%d" % [
				str(_off), GEN.TerrainName(_tile), ObjLabel(_here), _fpHere.size(), 1 if _solid else 0])
			if not _solid:
				continue
			var _covers: Array = _covered.get(_front, [])
			if not _here.is_empty():
				_frontObj += 1
				print("PROBE FRONT_OBJ mine=%d cell=%s obj=%s fp=%s solid=1" % [
					_index, str(_front), ObjLabel(_here), str(_fpHere)])
			elif _covers.is_empty():
				_frontBare += 1
				print("PROBE FRONT_BARE mine=%d cell=%s tile=%s no_obj_no_footprint solid=1" % [
					_index, str(_front), GEN.TerrainName(_tile)])
			else:
				_frontArt += 1
				var _sources: Array = []
				for _rawAnchor in _covers:
					var _anchorCell: Vector2i = _rawAnchor
					# 迷雾件揭雾半径 3：立绘锚点在矿区 3 格外时，站在矿洞门口看不到它的立绘，
					# 红格就像画在空地上（命中“门口空地却红”）。
					var _unseen := maxi(absi(_anchorCell.x - _cell.x), absi(_anchorCell.y - _cell.y)) > 3
					if _unseen:
						_frontArtUnseen += 1
					var _mark := " 雾外" if _unseen else ""
					_sources.append("%s:%s%s" % [str(_anchorCell), ObjLabel(byCell.get(_anchorCell, {})), _mark])
				print("PROBE FRONT_ART mine=%d cell=%s tile=%s covered_by=%s" % [
					_index, str(_front), GEN.TerrainName(_tile), str(_sources)])
		print("PROBE FRONT mine=%d %s" % [_index, " | ".join(PackedStringArray(_parts))])
	print("PROBE SUMMARY anchor_solid=%d/%d body_open_cells=%d/%d front_bare=%d front_art=%d front_art_unseen=%d front_obj=%d" % [
		_anchorSolid, _mines.size(), _bodyOpen, _bodyTotal, _frontBare, _frontArt, _frontArtUnseen, _frontObj])


func ObjLabel(obj: Dictionary) -> String:
	if obj.is_empty():
		return "-"
	var _type := str(obj.get("type", "?"))
	var _variant := str(obj.get("variant", ""))
	if _variant.is_empty():
		return _type
	return "%s:%s" % [_type, _variant]
