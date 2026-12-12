extends Node

## 一次性探针：远处台风结束 -> /m 传送到中心 -> 检查垃圾格、已探索范围和实际挂上的画面。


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
	var _runtime = view.loader.worldEvents
	var _hero: Vector2i = view.HeroView.HeroCell
	_runtime.call("Fire", "typhoon", 3)
	await get_tree().process_frame
	var _disasters: Array = view.env.Disasters()
	if _disasters.is_empty():
		print("PROBE runtime_fire no disaster")
		get_tree().quit(1)
		return
	var _d: Dictionary = _disasters.back()
	var _target: Vector2i = _d["center"]
	print("PROBE target=%s hero=%s items=%d" % [
		str(_target), str(_hero), (_d["items"] as Array).size()])
	_d["untilHour"] = float(view.call("GameHours")) + 0.1
	await get_tree().create_timer(2.2).timeout
	var _debris: Dictionary = view.loader.debris
	print("PROBE ended disasters=%d debris_cells=%d" % [
		(view.env.Disasters() as Array).size(), _debris.size()])
	view.InputView.TeleportHero(_target)
	await get_tree().create_timer(0.4).timeout
	var _explored: Dictionary = view.FogLayer.explored
	var _cells: Dictionary = view.loader.ObjectStream.CellTokens()
	var _visibleCells := 0
	var _tokenCount := 0
	for _rawCell in _debris.keys():
		var _c: Vector2i = _rawCell
		if _explored.has(_c):
			_visibleCells += 1
		_tokenCount += (_cells.get(_c, []) as Array).size()
	print("PROBE after_teleport explored_debris=%d/%d tokens=%d" % [
		_visibleCells, _debris.size(), _tokenCount])
	# headless 下没有视口纹理（get_texture 本身就是 null）：存图只在有窗口时做，
	# 功能断言不依赖它。
	if DisplayServer.get_name() != "headless":
		var _image := get_viewport().get_texture().get_image()
		if _image != null:
			_image.save_png("res://tests/typhoonAftermath.png")
			print("PROBE saved res://tests/typhoonAftermath.png")
	print("PROBE done")
	get_tree().quit(0)
