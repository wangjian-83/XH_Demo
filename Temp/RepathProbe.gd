extends Node

## 追人途中目标换格：怪是否在下一步就改向。

var view: Node = null
var loader = null
var input = null
var brain = null

func _ready() -> void:
	call_deferred("Run")

func Wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func Run() -> void:
	if not await Kernel.Boot():
		print("R7 boot FAIL")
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
	input = view.get("InputView")
	var _sim = loader.sim

	# 找一只怪，把主角放到它 5 格远
	var _mcell := Vector2i(-1, -1)
	for _c in (loader.get("ObjectsByCell") as Dictionary).keys():
		var _o: Dictionary = (loader.get("ObjectsByCell") as Dictionary)[_c]
		if str(_o.get("type", "")) != "monster":
			continue
		_mcell = _c
		break
	if _mcell.x < 0:
		print("R7 no monster")
		get_tree().quit(0)
		return
	var _a := _mcell + Vector2i(5, 0)
	if not loader.InteractionCellWalkable(_a):
		_a = _mcell + Vector2i(0, 5)
	input.TeleportHero(_a)
	for _i in range(12):
		await Wait(0.25)
		var _brains: Dictionary = _sim.MonsterBrains()
		if _brains.is_empty():
			continue
		for _id in _brains.keys():
			var _b = _brains[_id]
			if _b.cell == _mcell or Vector2(_b.cell - _mcell).length() < 3.0:
				brain = _b
				break
		if brain != null:
			break
	if brain == null:
		print("R7 no brain; brains=", _sim.MonsterBrains().size(), " monsterCell=", _mcell)
		get_tree().quit(0)
		return
	_mcell = brain.cell
	print("R7 start hero=", loader.HeroCell, " monster=", brain.cell, " state=", brain.state,
		" path=", brain.path.size(), " moving=", brain.IsMoving())
	await Wait(0.4)
	# 主角瞬移到反方向（怪还在走旧路）
	var _b2 := _mcell + Vector2i(-5, 0)
	if not loader.InteractionCellWalkable(_b2):
		_b2 = _mcell + Vector2i(0, -5)
	input.TeleportHero(_b2)
	var _d0: float = Vector2(brain.cell - loader.HeroCell).length()
	print("R7 retarget hero=", loader.HeroCell, " monster=", brain.cell, " dist=", _d0,
		" pathLeft=", brain.path.size() - brain.pathI)
	for _i in range(10):
		await Wait(0.25)
		var _d: float = Vector2(brain.cell - loader.HeroCell).length()
		print("R7 t=", _i, " monster=", brain.cell, " dist=", _d,
			" state=", brain.state, " path=", brain.path.size(), " pathI=", brain.pathI,
			" chaseTarget=", brain.chaseTarget, " heroCell=", loader.HeroCell)
	print("R7 done")
	get_tree().quit(0)
