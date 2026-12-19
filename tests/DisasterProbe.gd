extends Node

## 一次性探针：圈外起台风 -> 中途走进去看到空中物件 -> 结束后垃圾落地，离开再回来能复现。


var view: Node = null
var frames := 0
var started := false


func _ready() -> void:
	# Kernel.boot 已移出 WorldView（10.2 搬家）：探针自己先起底座再装世界。
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > 12000:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().process_frame
	var _sim = view.get("loader").get("sim")
	var _map: Dictionary = _sim.WorldMap()
	var _hero: Vector2i = view.get("HeroView").get("HeroCell")
	var _w := int(_sim.get("MapW"))
	var _h := int(_sim.get("MapH"))
	var _specs: Dictionary = view.get("loader").get("ObjectStream").Specs()
	var _objs: Dictionary = view.get("loader").get("ObjectsByCell")
	var _rng := RandomNumberGenerator.new()
	_rng.seed = 7
	var _target := Vector2i(-1, -1)
	for _i in range(8000):
		var _c := Vector2i(_rng.randi_range(0, _w - 1), _rng.randi_range(0, _h - 1))
		if Vector2(_c - _hero).length() < 30.0:
			continue
		if WorldLogic.TerrainAt(_map, _c) != AdventureModelDefine.FOREST:
			continue
		var _clean := true
		for _dy in range(-3, 4):
			for _dx in range(-3, 4):
				if _objs.has(_c + Vector2i(_dx, _dy)):
					_clean = false
		if not _clean:
			continue
		_target = _c
		break
	if _target.x < 0:
		print("PROBE no clean forest cell")
		get_tree().quit(1)
		return
	var _cells: Array = []
	for _dy in range(-3, 4):
		for _dx in range(-3, 4):
			_cells.append(_target + Vector2i(_dx, _dy))
	var _specsBefore := 0
	for _c in _cells:
		_specsBefore += (_specs.get(_c, []) as Array).size()
	print("PROBE target=%s hero=%s specs_before=%d" % [
		str(_target), str(_hero), _specsBefore])
	view.get("env").call("TriggerDisasterAt", &"typhoon", _target, 3, 0.15)
	await get_tree().create_timer(0.7).timeout
	# 中途走进来：英雄挪到台风中心，揭开 7×7。
	view.get("HeroView").set("HeroCell", _target)
	view.get("objects").call("RevealAround", _target, false)
	await get_tree().process_frame
	view.get("InputView").call("CenterOn", _target)
	await get_tree().create_timer(0.5).timeout
	var _disasters: Array = view.get("env").call("Disasters")
	var _air := 0
	var _rendered := 0
	var _sample := ""
	var _centerHint := ""
	for _rawDisaster in _disasters:
		var _disaster: Dictionary = _rawDisaster
		_centerHint = str((_disaster["orbitCenter"] as Vector2).round())
		for _rawItem in _disaster["items"]:
			var _item: Dictionary = _rawItem
			_air += 1
			var _token = _item.get("token")
			if _token is Control and is_instance_valid(_token):
				_rendered += 1
				if _sample.is_empty():
					_sample = str((_token as Control).position.round())
	print("PROBE mid air=%d rendered=%d orbitCenter=%s sample=%s" % [
		_air, _rendered, _centerHint, _sample])
	var _firstItem: Dictionary = {}
	for _rawDisaster in _disasters:
		for _rawItem in (_rawDisaster as Dictionary)["items"]:
			if not _firstItem.is_empty():
				break
			var _candidate = (_rawItem as Dictionary).get("token")
			if _candidate is Control and is_instance_valid(_candidate):
				_firstItem = _rawItem
	await get_tree().create_timer(0.35).timeout
	var _moved := 0
	if not _firstItem.is_empty():
		var _later = _firstItem.get("token")
		if _later is Control and is_instance_valid(_later) \
				and str((_later as Control).position.round()) != _sample:
			_moved = 1
	print("PROBE moved=%d" % _moved)
	# 等台风结束（0.15 游戏小时 ≈ 3.4 秒）。
	await get_tree().create_timer(3.6).timeout
	var _left: Array = view.get("env").call("Disasters")
	var _debris: Dictionary = view.get("loader").get("debris")
	var _grid = view.get("loader").get("grid")
	var _solid := 0
	for _rawCell in _debris.keys():
		if _grid.is_point_solid(Vector2i(_rawCell)):
			_solid += 1
	print("PROBE end disasters=%d debris_cells=%d solid=%d" % [
		_left.size(), _debris.size(), _solid])
	# 离开再回来：垃圾应该重新挂上。
	view.get("HeroView").set("HeroCell", _target + Vector2i(40, 0))
	await get_tree().process_frame
	await get_tree().process_frame
	view.get("HeroView").set("HeroCell", _target)
	await get_tree().process_frame
	var _explored: Dictionary = view.get("FogLayer").get("explored")
	for _rawCell in _debris.keys():
		_explored[_rawCell] = true
	view.get("InputView").call("CenterOn", _target)
	await get_tree().create_timer(0.4).timeout
	var _cellTokens: Dictionary = view.get("loader").get("ObjectStream").CellTokens()
	var _debrisTokens := 0
	for _rawCell in _debris.keys():
		_debrisTokens += (_cellTokens.get(_rawCell, []) as Array).size()
	print("PROBE back debris_tokens=%d" % _debrisTokens)
	# 排班入口：运行时 _fire 也要带默认时长（2 游戏小时）。
	var _runtime = view.get("loader").get("worldEvents")
	_runtime.call("Fire", "typhoon", 3)
	await get_tree().process_frame
	var _timed: Array = view.get("env").call("Disasters")
	var _remaining := -1.0
	if not _timed.is_empty():
		_remaining = float((_timed.back() as Dictionary)["untilHour"]) \
			- float(view.call("GameHours"))
	print("PROBE scheduled=%d remaining_hours=%.2f" % [_timed.size(), _remaining])
	print("PROBE done")
	get_tree().quit(0)
