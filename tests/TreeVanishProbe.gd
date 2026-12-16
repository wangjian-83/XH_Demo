extends Node

## 临时：走近树时核对懒树格 -> spec -> token -> 可见 alpha。

const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const OBJECT_STREAM_LAYER := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")

var view: Control = null
var stream = null
var map: Dictionary = {}
var started := false

func _ready() -> void:
	call_deferred("Boot")

func Boot() -> void:
	Kernel.Saves.SlotId = "probeTreeVanish"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	await Kernel.Boot()
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	view = _packed.instantiate() as Control
	_host.add_child(view)

func _process(_delta: float) -> void:
	if view == null or started or not bool(view.get("loaded")):
		return
	started = true
	Run.call_deferred()

func Run() -> void:
	await get_tree().process_frame
	map = view.get("loader").get("map")
	stream = view.get("loader").get("objectStream")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	print("TREE_LAZY %s" % str(stream.get("lazyTrees")))
	# 找一片有树，旁边有可走格的森林。
	var _target := Vector2i(-1, -1)
	var _stand := Vector2i(-1, -1)
	var _start: Vector2i = view.get("heroView").get("_heroCell")
	var _bestDist := 1 << 30
	for _y in range(8, _mapH - 8):
		for _x in range(8, _mapW - 8):
			var _cell := Vector2i(_x, _y)
			if int((map["tiles"][_y] as Array)[_x]) != MODEL_DEFINE.FOREST:
				continue
			if OBJECT_STREAM_LAYER.ForestTreeHash(map, _cell) < 0:
				continue
			var _dist := maxi(absi(_cell.x - _start.x), absi(_cell.y - _start.y))
			if _dist >= _bestDist or _dist < 3:
				continue
			for _dy in range(-1, 2):
				for _dx in range(-1, 2):
					var _cand := _cell + Vector2i(_dx, _dy)
					if _grid.is_in_boundsv(_cand) and not _grid.is_point_solid(_cand):
						_target = _cell
						_stand = _cand
						_bestDist = _dist
						break
				if _target == _cell:
					break
	if _target.x < 0:
		print("TREE_NO_FOREST")
		get_tree().quit(1)
		return
	print("TREE_START_SAMPLE %s" % str(Sample(_start, 14)))
	print("TREE_TARGET %s stand=%s" % [str(_target), str(_stand)])
	view.get("inputView").call("TeleportHero", _stand)
	await get_tree().process_frame
	await get_tree().process_frame
	var _before := Sample(_stand, 14)
	print("TREE_SAMPLE_BEFORE %s" % str(_before))
	# 来回挪几次，模拟走近/离开时的流式差集。
	for _step in range(1, 6):
		var _moveTo := _stand + Vector2i(_step * 2, 0)
		if _grid.is_in_boundsv(_moveTo) and not _grid.is_point_solid(_moveTo):
			view.get("inputView").call("TeleportHero", _moveTo)
			await get_tree().process_frame
			await get_tree().process_frame
		var _sample := Sample(view.get("heroView").get("_heroCell"), 18)
		print("TREE_SAMPLE_%d %s" % [_step, str(_sample)])
	print("TREE_VANISH_PROBE_DONE")
	get_tree().quit(0)

func Sample(center: Vector2i, radius: int) -> Dictionary:
	var _tokens: Dictionary = stream.CellTokens()
	var _specs: Dictionary = stream._specs()
	var _streamCells: Dictionary = stream.StreamCells()
	var _fog = view.get("_fogLayer")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _treeCells := 0
	var _missingToken := 0
	var _missingSpec := 0
	var _invisible := 0
	var _occluded := 0
	var _mapTrees := 0
	var _mapTreeMissing := 0
	for _dy in range(-radius, radius + 1):
		for _dx in range(-radius, radius + 1):
			var _cell := center + Vector2i(_dx, _dy)
			if not WORLD_LOGIC.InBounds(_cell, _mapW, _mapH):
				continue
			if OBJECT_STREAM_LAYER.ForestTreeHash(map, _cell) < 0:
				continue
			if not bool(_fog.IsExplored(_cell)) or not _streamCells.has(_cell):
				continue
			_treeCells += 1
			if not _specs.has(_cell):
				_missingSpec += 1
			var _list: Array = _tokens.get(_cell, [])
			if _list.is_empty():
				_missingToken += 1
				continue
			for _rawToken in _list:
				var _token := _rawToken as Control
				if _token == null or not is_instance_valid(_token):
					continue
				if _token.modulate.a <= 0.01:
					_invisible += 1
				elif _token.modulate.a < 0.99:
					_occluded += 1
	# 地图物件树（随机景物）同样核对；这些不是懒树，但走走近会经过同一套流式。
	for _raw in map.get("objects", []):
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "prop" or not str(_obj.get("variant", "")).begins_with("tree_"):
			continue
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _cell.x < 0 or not bool(_fog.IsExplored(_cell)) or not _streamCells.has(_cell):
			continue
		_mapTrees += 1
		if not _tokens.has(_cell):
			_mapTreeMissing += 1
	return {"trees": _treeCells, "noSpec": _missingSpec, "noToken": _missingToken,
		"alpha0": _invisible, "alphaMid": _occluded,
		"mapTrees": _mapTrees, "mapTreeNoToken": _mapTreeMissing}
