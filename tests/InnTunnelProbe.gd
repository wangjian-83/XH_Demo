extends Node

## 只读探针：验证"交互点/点击点/门格把建筑内部凿成可走隧道"。
## 对每座带手画数据的建筑，打印：
##   · blocked / passage / point / click_point / door 落格
##   · 这些格在寻路网格里的实心状态
##   · 从建筑后方一侧能否一步步走进内部（隧道核验）
## 运行：
##   godot --headless --path <项目> res://tests/InnTunnelProbe.tscn
## 只读，不写盘，不移动英雄。

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const FRAME_LIMIT := 20000

var view: Control = null
var frames := 0
var started := false


func _ready() -> void:
	print("PROBE inn_tunnel boot")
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
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _shapes: Dictionary = view.get("loader").get("interactShapes")
	var _objects: Array = view.get("loader").get("map").get("objects", [])
	var _checked := 0
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _type := str(_obj.get("type", ""))
		var _variant := str(_obj.get("variant", ""))
		var _isBuilding := _type == "town" \
			or (_type == "prop" and _variant in ["cottage", "inn", "pavilion", "temple", "tower", "watchtower"])
		if not _isBuilding:
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		var _shape := SHAPES.ShapeOf(_shapes, SHAPES.KeyOf(_obj))
		if _shape.is_empty():
			continue
		_checked += 1
		print("=== %s:%s @ %s ===" % [_type, _variant, str(_anchor)])
		var _blocked: Array = SHAPES.BlockedOf(_shape)
		var _passage: Array = SHAPES.PassageOf(_shape)
		var _point: Variant = SHAPES.PointOf(_shape)
		var _clickPoint: Variant = SHAPES.ClickPointOf(_shape)
		var _door: Variant = SHAPES.DoorOf(_shape)
		var _holes := {}
		for _nameAndPt in [["point", _point], ["clickPoint", _clickPoint], ["door", _door]]:
			if _nameAndPt[1] is Vector2:
				var _pc := _anchor + SHAPES.PointCell(_nameAndPt[1])
				_holes[_pc] = String(_nameAndPt[0])
		print("  blocked=%d passage=%d" % [_blocked.size(), _passage.size()])
		for _rawOff in _blocked:
			var _c: Vector2i = _anchor + (_rawOff as Vector2i)
			print("  blocked %s -> solid=%s" % [str(_rawOff), str(_grid.is_point_solid(_c))])
		for _rawOff in _passage:
			var _c: Vector2i = _anchor + (_rawOff as Vector2i)
			if _grid.is_point_solid(_c):
				print("  passage %s -> solid=!?" % str(_rawOff))
		for _nameAndPt in [["point", _point], ["clickPoint", _clickPoint], ["door", _door]]:
			if not (_nameAndPt[1] is Vector2):
				continue
			var _rawCell: Vector2i = SHAPES.PointCell(_nameAndPt[1])
			var _c: Vector2i = _anchor + _rawCell
			print("  %s %s -> solid=%s  (在 blocked 里被剔除=%s)" % [
				String(_nameAndPt[0]), str(_rawCell), str(_grid.is_point_solid(_c)),
				str(not _blocked.has(_rawCell))])
		# 隧道核验：点格在建筑内部时，它上方/下方是否连通（后方格 -> 点格 -> 门前格）。
		if _point is Vector2:
			var _pcell: Vector2i = _anchor + SHAPES.PointCell(_point)
			var _north := _pcell + Vector2i(0, -1)
			var _south := _pcell + Vector2i(0, 1)
			var _inFootprint := false
			for _rawOff in _blocked:
				if _anchor + (_rawOff as Vector2i) == _pcell:
					_inFootprint = true
					break
			# in_footprint 恒为 false（normalize 已剔除），所以补判：点格四周有 blocked 邻格 = 在内部。
			var _solidNeighbors := 0
			for _off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if _grid.is_point_solid(_pcell + _off):
					_solidNeighbors += 1
			if _solidNeighbors >= 2:
				print("  TUNNEL? 点格 %s 被封锁格包围 %d/4，自身 solid=%s；北格 solid=%s 南格 solid=%s" % [
					str(SHAPES.PointCell(_point)), _solidNeighbors,
					str(_grid.is_point_solid(_pcell)),
					str(_grid.is_point_solid(_north)), str(_grid.is_point_solid(_south))])
				if not _grid.is_point_solid(_pcell) and not _grid.is_point_solid(_north) \
						and not _grid.is_point_solid(_south):
					print("  >>> 隧道成立：从建筑北面 (0,-1) 一路南下可穿过屋内 (0,0) 到南面 (0,1)")
	print("PROBE done, buildings checked=%d" % _checked)
	get_tree().quit(0)
