extends Node

## 飓风落点复核：换三个位置触发，看灾害中心是否跟着主角格走。

var view: Node = null
var loader = null
var env = null
var input = null

func _ready() -> void:
	call_deferred("Run")

func Wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func Run() -> void:
	if not await Kernel.Boot():
		print("P3 boot FAIL")
		get_tree().quit(2)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < _deadline:
		if bool(view.get("loaded")): break
		await get_tree().process_frame
	await Wait(1.5)
	loader = view.get("loader")
	env = view.get("env")
	input = view.get("InputView")
	var _dl = loader.get("DisasterLayer")
	print("P3 env.HeroCell=", env.HeroCell(), " view.HeroView.HeroCell=", view.get("HeroView").HeroCell,
		" loader.HeroCell=", loader.HeroCell, " sim=", loader.sim.HeroCellValue())
	var _base: Vector2i = loader.HeroCell
	for _off: Vector2i in [Vector2i(0, 0), Vector2i(6, 0), Vector2i(0, 6), Vector2i(-6, -6)]:
		var _cand := _base + _off
		if not loader.InteractionCellWalkable(_cand):
			continue
		input.TeleportHero(_cand)
		await Wait(0.4)
		env.DebugTriggerTyphoon()
		for _i in range(20):
			await get_tree().process_frame
		var _dis: Array = _dl.get("disasters")
		var _center := Vector2i(-9, -9)
		if not _dis.is_empty():
			_center = (_dis[0] as Dictionary).get("center", Vector2i(-9, -9))
		print("P3 hero=", loader.HeroCell, " envHeroCell=", env.HeroCell(),
			" disasterCenter=", _center, " items=", ((_dis[0] as Dictionary).get("items", []) as Array).size() if not _dis.is_empty() else -1,
			" visualCenter=", _dl.get("typhoonVisualCenter"))
		# 清掉这场灾，换下一个位置
		var _hours := 99999.0
		_dl.get("disasters").clear()
		await Wait(0.2)
	print("P3 done")
	get_tree().quit(0)
