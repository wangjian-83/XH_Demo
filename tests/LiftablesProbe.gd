extends Node

## 一次性探针：随机天灾落点里，7×7 区域内到底有多少可被台风卷起的东西。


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
	await get_tree().create_timer(0.4).timeout
	var _specs: Dictionary = view.get("loader").get("objectStream")._specs()
	var _objs: Dictionary = view.get("loader").get("_objectsByCell")
	var _rng := RandomNumberGenerator.new()
	_rng.seed = 99
	var _empty := 0
	var _total := 0
	var _samples: Array = []
	for _i in range(40):
		var _cell: Vector2i = view.get("_env").call("PickDisasterCell", _rng, "typhoon")
		if _cell.x < 0:
			continue
		# 懒树模式下选点按树哈希命中，spec 未必已建；真实起灾会在 _disaster_typhoon 里先 ensure，
		# 这里照同一口径补齐，否则统计到的是“spec 没建”而不是“没有可卷物”。
		view.get("loader").get("objectStream").EnsureTreesInRect(_cell, 3)
		_total += 1
		var _liftables := 0
		for _dy in range(-3, 4):
			for _dx in range(-3, 4):
				var _c := _cell + Vector2i(_dx, _dy)
				if HasLiftable(_specs, _objs, _c):
					_liftables += 1
		if _liftables == 0:
			_empty += 1
		if _samples.size() < 8:
			_samples.append("%s:%d" % [str(_cell), _liftables])
	print("PROBE picks=%d empty=%d samples=%s" % [_total, _empty, ", ".join(_samples)])
	var _runtime = view.get("loader").get("_worldEvents")
	_runtime.call("Fire", "typhoon", 3)
	await get_tree().process_frame
	var _disasters: Array = view.get("_env").call("Disasters")
	var _items := 0
	if not _disasters.is_empty():
		_items = ((_disasters.back() as Dictionary)["items"] as Array).size()
	print("PROBE runtime_fire disasters=%d items=%d" % [_disasters.size(), _items])
	print("PROBE done")
	get_tree().quit(0)


func HasLiftable(specs: Dictionary, objs: Dictionary, cell: Vector2i) -> bool:
	var _list: Array = specs.get(cell, [])
	for _raw in _list:
		if str((_raw as Dictionary).get("type", "")) == "tree":
			return true
	var _obj: Dictionary = objs.get(cell, {})
	if _obj.is_empty():
		return false
	var _type := str(_obj.get("type", ""))
	if _type == "rock":
		return str(_obj.get("variant", "one")) == "one"
	if _type != "prop":
		return false
	var _variant := str(_obj.get("variant", ""))
	return _variant.begins_with("tree_") or _variant in ["bushClump", "bushCluster", "shrubs"]
