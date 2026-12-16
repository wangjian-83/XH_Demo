extends Node

## 一次性探针（只读）：查"角色能站进山体立绘里"的格子，以及这些格是被谁放行的。
## 判据与产品代码同源：
##   · 山/石 footprint 来自 object_stream_layer._mass_footprint（立绘 alpha 采样）；
##   · 寻路网格来自 WorldView.BuildGridStaged；
##   · 蓝格来自 interact_shapes（通道 + 交互点/点击点）。
## 扫描全图：footprint 属于 mountain/rock，但 _grid 里不是 solid 的格 = 洞。
## 每个洞标注放行来源：blue（某物件的蓝格）/ road（路地形兜底放行）/ other。
## 同时从出生点做八方向 BFS，标注洞是否真的走得到。

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const FRAME_LIMIT := 20000
const NEIGHBORS := [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]

var view: Control = null
var frames := 0
var started := false

func _ready() -> void:
	print("PROBE mountain_hole boot")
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
	var _shapes: Dictionary = view.get("loader").get("interactShapes")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _objects: Array = _map.get("objects", [])
	print("PROBE map=%dx%d objects=%d shapes=%d" % [_mapW, _mapH, _objects.size(), _shapes.size()])

	# 蓝格：谁画的可走区（通道 + 交互点/点击点），照 _release_interact_passages 的口径。
	var _blue: Dictionary = {}
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _shape := SHAPES.ShapeOf(_shapes, SHAPES.KeyOf(_obj))
		if not SHAPES.HasPassage(_shape):
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		var _label := Label(_obj)
		var _walk: Array = SHAPES.PassageOf(_shape)
		for _rawPoint in [SHAPES.PointOf(_shape), SHAPES.ClickPointOf(_shape)]:
			if _rawPoint is Vector2:
				var _pointCell := SHAPES.PointCell(_rawPoint)
				if not _walk.has(_pointCell):
					_walk.append(_pointCell)
		for _rawOff in _walk:
			var _at: Vector2i = _anchor + (_rawOff as Vector2i)
			var _list: Array = _blue.get(_at, [])
			_list.append(_label)
			_blue[_at] = _list

	# 山/石 footprint：一格可能被多座山压着。
	var _mass: Dictionary = {}
	var _massOwners: Dictionary = {}
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _type := str(_obj.get("type", ""))
		if _type != "mountain" and _type != "rock":
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		var _label := Label(_obj)
		var _offsets: Array = _footprints.get(_anchor, [Vector2i.ZERO])
		for _rawOff in _offsets:
			var _at: Vector2i = _anchor + (_rawOff as Vector2i)
			if _at.x < 0 or _at.y < 0 or _at.x >= _mapW or _at.y >= _mapH:
				continue
			_mass[_at] = true
			var _list: Array = _massOwners.get(_at, [])
			_list.append(_label)
			_massOwners[_at] = _list

	# 洞：山体 footprint 里 _grid 不是 solid 的格。
	var _holes: Dictionary = {}
	var _blueOverMass := 0
	for _at in _mass.keys():
		if _blue.has(_at):
			_blueOverMass += 1
		if not _grid.is_point_solid(_at):
			_holes[_at] = true

	# 从英雄实际落点 BFS：洞到底走不走得到。出生格被建筑压住时视图会挪到最近空地，
	# 直接拿 map.starts 会在实心格起步，BFS 全空。
	var _startCell: Vector2i = view.get("heroView").get("_heroCell")
	if _startCell.x < 0 or _grid.is_point_solid(_startCell):
		var _starts: Array = _map.get("starts", [])
		if not _starts.is_empty() and _starts[0] is Dictionary:
			var _hero: Dictionary = (_starts[0] as Dictionary).get("hero", {})
			_startCell = Vector2i(int(_hero.get("x", -1)), int(_hero.get("y", -1)))
	var _reachable := Reachable(_startCell, _grid, _mapW, _mapH)

	# 统计 + 逐洞细节。
	var _reachHoles := 0
	var _causeBlue := 0
	var _causeRoad := 0
	var _causeOther := 0
	var _byAnchor: Dictionary = {}
	for _rawAt in _holes.keys():
		var _at: Vector2i = _rawAt
		var _terrain := WORLD_LOGIC.TerrainAt(_map, _at)
		var _road := _terrain >= ADVENTURE_MODEL_DEFINE.ROAD and _terrain <= ADVENTURE_MODEL_DEFINE.BRIDGE
		var _isBlue := _blue.has(_at)
		if _isBlue:
			_causeBlue += 1
		elif _road:
			_causeRoad += 1
		else:
			_causeOther += 1
		var _isReach := _reachable.has(_at)
		if _isReach:
			_reachHoles += 1
		var _ownerList: Array = _massOwners.get(_at, [])
		var _anchorKey := str(_ownerList)
		var _bucket: Dictionary = _byAnchor.get(_anchorKey, {"count": 0, "reach": 0, "cells": []})
		_bucket["count"] = int(_bucket["count"]) + 1
		if _isReach:
			_bucket["reach"] = int(_bucket["reach"]) + 1
		if (_bucket["cells"] as Array).size() < 6:
			(_bucket["cells"] as Array).append(_at)
		_byAnchor[_anchorKey] = _bucket

	print("PROBE mass_cells=%d blue_over_mass=%d holes=%d reachable_holes=%d (blue=%d road=%d other=%d)" % [
		_mass.size(), _blueOverMass, _holes.size(), _reachHoles, _causeBlue, _causeRoad, _causeOther])
	print("PROBE start=%s" % str(_startCell))

	# 生成期 ROCK 表 vs 运行时 art footprint：两边不一致时，靠"蓝格不压 ROCK"堵不住洞。
	var _seenVariant: Dictionary = {}
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "mountain":
			continue
		var _variant := str(_obj.get("variant", "big"))
		if _seenVariant.has(_variant):
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		var _runtimeOffsets: Array = _footprints.get(_anchor, [])
		var _table: Array = GEN.MOUNTAIN_FOOTPRINT_BIG if _variant == "big" else GEN.MOUNTAIN_FOOTPRINT_SMALL
		var _missing: Array = []
		for _rawOff in _table:
			if not _runtimeOffsets.has(_rawOff):
				_missing.append(_rawOff)
		_seenVariant[_variant] = true
		print("  FOOTPRINT_TABLE variant=%s table=%d runtime=%d table_not_runtime=%s runtime=%s" % [
			_variant, _table.size(), _runtimeOffsets.size(), str(_missing), str(_runtimeOffsets)])

	# 能走到的洞优先逐格列出：这就是玩家实际能走进去的位置。
	var _shown := 0
	for _rawAt in _holes.keys():
		var _at: Vector2i = _rawAt
		if not _reachable.has(_at):
			continue
		if _shown >= 12:
			break
		_shown += 1
		var _terrain := WORLD_LOGIC.TerrainAt(_map, _at)
		var _owners: Array = _massOwners.get(_at, [])
		print("  REACH_HOLE %s terrain=%d mountains=%s blue=%s" % [
			str(_at), _terrain, str(_owners), str(_blue.get(_at, []))])
		PrintWindow(_at, _grid, _mass, _holes, _blue, _mapW, _mapH)

	# 每个山体锚点一组，只打有洞的。
	var _keys: Array = _byAnchor.keys()
	_keys.sort()
	for _rawKey in _keys:
		var _bucket: Dictionary = _byAnchor[_rawKey]
		var _first: Vector2i = (_bucket["cells"] as Array)[0]
		var _terrain := WORLD_LOGIC.TerrainAt(_map, _first)
		var _blueNames: Array = _blue.get(_first, [])
		print("  MASS %s holes=%d reach=%d first=%s terrain=%d blue=%s" % [
			str(_rawKey), int(_bucket["count"]), int(_bucket["reach"]),
			str(_first), _terrain, str(_blueNames)])
		PrintWindow(_first, _grid, _mass, _holes, _blue, _mapW, _mapH)
	get_tree().quit(0)


func Reachable(start: Vector2i, grid: AStarGrid2D, mapW: int, mapH: int) -> Dictionary:
	var _seen: Dictionary = {}
	if start.x < 0 or start.y < 0 or start.x >= mapW or start.y >= mapH:
		return _seen
	if grid.is_point_solid(start):
		return _seen
	var _queue: Array = [start]
	_seen[start] = true
	var _head := 0
	while _head < _queue.size():
		var _cell: Vector2i = _queue[_head]
		_head += 1
		for _raw in NEIGHBORS:
			var _next: Vector2i = _cell + (_raw as Vector2i)
			if _seen.has(_next):
				continue
			if not WORLD_LOGIC.CanStep(_cell, _next, grid, [], mapW, mapH):
				continue
			_seen[_next] = true
			_queue.append(_next)
	return _seen


func PrintWindow(center: Vector2i, grid: AStarGrid2D, mass: Dictionary, holes: Dictionary,
		blue: Dictionary, mapW: int, mapH: int) -> void:
	var _radius := 6
	for _dy in range(-_radius, _radius + 1):
		var _line := "    "
		for _dx in range(-_radius, _radius + 1):
			var _at := center + Vector2i(_dx, _dy)
			if _at.x < 0 or _at.y < 0 or _at.x >= mapW or _at.y >= mapH:
				_line += " "
				continue
			var _ch := "#" if grid.is_point_solid(_at) else "."
			if holes.has(_at):
				_ch = "H" if not blue.has(_at) else "B"
			elif mass.has(_at):
				_ch = "M"
			_line += _ch
		print(_line)


func Label(obj: Dictionary) -> String:
	var _type := str(obj.get("type", ""))
	var _variant := str(obj.get("variant", ""))
	var _id := str(obj.get("id", ""))
	return "%s:%s@%s#%s" % [_type, _variant, str(Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))), _id]
