extends Node

## 一次性探针：站在台风旁边看起风 -> 空中物件截图 -> 结束后垃圾截图。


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
	var _map: Dictionary = view.get("loader").get("map")
	var _w := int(view.get("loader").get("_mapW"))
	var _h := int(view.get("loader").get("_mapH"))
	var _specs: Dictionary = view.get("loader").get("objectStream")._specs()
	var _objs: Dictionary = view.get("loader").get("_objectsByCell")
	var _target := Vector2i(-1, -1)
	for _y in range(0, _h):
		for _x in range(0, _w):
			var _cell := Vector2i(_x, _y)
			if WorldLogic.TerrainAt(_map, _cell) != AdventureModelDefine.FOREST:
				continue
			var _count := 0
			var _clean := true
			for _dy in range(-3, 4):
				for _dx in range(-3, 4):
					if _objs.has(_cell + Vector2i(_dx, _dy)):
						_clean = false
					_count += ((_specs.get(_cell + Vector2i(_dx, _dy), [])) as Array).size()
			if _clean and _count >= 10:
				_target = _cell
				break
		if _target.x >= 0:
			break
	if _target.x < 0:
		print("PROBE no forest cell")
		get_tree().quit(1)
		return
	view.get("heroView").set("_heroCell", _target)
	view.get("_objects").call("RevealAround", _target, false)
	await get_tree().process_frame
	view.get("inputView").call("CenterOn", _target)
	await get_tree().create_timer(0.4).timeout
	view.get("_env").call("TriggerDisasterAt", &"typhoon", _target, 3, 0.5)
	await get_tree().create_timer(1.2).timeout
	Save("res://tests/typhoonAir.png")
	await get_tree().create_timer(2.5).timeout
	Save("res://tests/typhoonAir2.png")
	var _air := 0
	var _rendered := 0
	for _rawDisaster in view.get("_env").call("Disasters"):
		for _rawItem in (_rawDisaster as Dictionary)["items"]:
			_air += 1
			var _token = (_rawItem as Dictionary).get("token")
			if _token is Control and is_instance_valid(_token):
				_rendered += 1
	print("PROBE air=%d rendered=%d" % [_air, _rendered])
	var _alts: Array = []
	var _airShadows := 0
	for _rawDisaster in view.get("_env").call("Disasters"):
		for _rawItem in (_rawDisaster as Dictionary)["items"]:
			var _item: Dictionary = _rawItem
			_alts.append(float(_item["alt"]))
			var _tok = _item.get("token")
			if _tok is Control and is_instance_valid(_tok):
				var _shadow := (_tok as Control).get_node_or_null("Shadow") as TextureRect
				if _shadow != null and _shadow.visible:
					_airShadows += 1
	_alts.sort()
	if not _alts.is_empty():
		print("PROBE alt_min=%d alt_med=%d alt_max=%d air_shadows=%d" % [
			int(_alts[0]), int(_alts[_alts.size() / 2]), int(_alts[_alts.size() - 1]),
			_airShadows])
	await get_tree().create_timer(9.0).timeout
	Save("res://tests/typhoonDebris.png")
	var _debris: Dictionary = view.get("loader").get("_debris")
	var _cellTokens: Dictionary = view.get("loader").get("objectStream").call("CellTokens")
	var _debrisTokens := 0
	var _debrisShadows := 0
	var _debrisWind := 0
	for _rawCell in _debris.keys():
		for _rawTok in _cellTokens.get(_rawCell, []):
			var _tok := _rawTok as Control
			if _tok == null:
				continue
			_debrisTokens += 1
			var _shadow := _tok.get_node_or_null("Shadow") as TextureRect
			if _shadow != null and _shadow.visible:
				_debrisShadows += 1
			var _sprite := _tok.get_node_or_null("Sprite") as TextureRect
			if _sprite != null and _sprite.material != null:
				_debrisWind += 1
	print("PROBE debris_cells=%d debris_tokens=%d debris_shadows=%d debris_wind=%d disasters=%d" % [
		_debris.size(), _debrisTokens, _debrisShadows, _debrisWind,
		(view.get("_env").call("Disasters") as Array).size()])
	print("PROBE done")
	get_tree().quit(0)


func Save(path: String) -> void:
	var _image := get_viewport().get_texture().get_image()
	_image.save_png(path)
	print("PROBE saved %s" % path)
