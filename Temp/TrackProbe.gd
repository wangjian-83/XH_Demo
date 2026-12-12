extends Node

## 怪物追踪复核：主角走进仇恨圈，怪是否进入 alert/chase 并靠近。

var view: Node = null
var loader = null
var input = null

func _ready() -> void:
	call_deferred("Run")

func Wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func Run() -> void:
	if not await Kernel.Boot():
		print("T2 boot FAIL")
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

	var _monsterCell := Vector2i(-1, -1)
	var _objs: Dictionary = loader.get("ObjectsByCell")
	for _c in _objs.keys():
		var _o: Dictionary = _objs[_c]
		if str(_o.get("type", "")) != "monster":
			continue
		# 找一块 4~5 格外的可走空地
		for _off: Vector2i in [Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4),
				Vector2i(3, 3), Vector2i(-3, -3), Vector2i(3, -3), Vector2i(-3, 3)]:
			var _cand: Vector2i = _c + _off
			if loader.InteractionCellWalkable(_cand):
				_monsterCell = _c
				break
		if _monsterCell.x >= 0:
			break
	if _monsterCell.x < 0:
		print("T2 no monster")
		get_tree().quit(0)
		return
	var _stand := Vector2i(-1, -1)
	for _off: Vector2i in [Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4),
			Vector2i(3, 3), Vector2i(-3, -3), Vector2i(3, -3), Vector2i(-3, 3)]:
		var _cand: Vector2i = _monsterCell + _off
		if loader.InteractionCellWalkable(_cand):
			_stand = _cand
			break
	input.TeleportHero(_stand)
	await Wait(0.5)
	var _brains: Dictionary = _sim.MonsterBrains()
	print("T2 brains=", _brains.size(), " hero=", loader.HeroCell, " monsterCell=", _monsterCell)
	var _targetId := ""
	for _id in _brains.keys():
		var _b = _brains[_id]
		if _b.cell == _monsterCell:
			_targetId = str(_id)
			break
	if _targetId.is_empty():
		print("T2 brain for monster not found; ids=", _brains.keys())
		get_tree().quit(0)
		return
	var _brain = _brains[_targetId]
	print("T2 brain ai=", _brain.ai, " state=", _brain.state, " kind=", _brain.kind,
		" cell=", _brain.cell, " ctxActorDist=", _brain.Ctx().get("actorDist"),
		" targetCell=", _brain.TargetCell(), " viewNear=", _brain.ViewTierNear())
	for _step in range(40):
		await Wait(0.5)
		var _ctx: Dictionary = _brain.Ctx()
		print("T2 t=", _step, " state=", _brain.state, " kind=", _brain.kind,
			" cell=", _brain.cell, " hero=", loader.HeroCell,
			" actorDist=", _ctx.get("actorDist"), " chaseDist=", _ctx.get("chaseDist"),
			" viewNear=", _brain.ViewTierNear())
	var _tc: Vector2i = _brain.TargetCell()
	var _pick: Vector2i = _brain.PickApproachCell(_tc)
	print("T2 diag moving=", _brain.IsMoving(), " stepTo=", _brain.stepTo, " repath=", _brain.repath,
		" pathSize=", _brain.path.size(), " pathI=", _brain.pathI)
	print("T2 diag target=", _tc, " pick=", _pick, " validPath=", _brain.ValidPath(_pick).size())
	var _free: Array = []
	for _off: Vector2i in [Vector2i(1,0),Vector2i(-1,0),Vector2i(0,1),Vector2i(0,-1),
			Vector2i(1,1),Vector2i(1,-1),Vector2i(-1,1),Vector2i(-1,-1)]:
		_free.append("%s=%s" % [str(_tc + _off), str(_brain.world.CellFree.call(_tc + _off))])
	print("T2 diag heroNeighborsFree=", _free)
	print("T2 diag monsterCellFree=", _brain.world.CellFree.call(_brain.cell),
		" monsterCellSolid=", loader.grid.is_point_solid(_brain.cell))
	print("T2 battleActive=", view.get("battle").get("BattleActive"), " pending=", _sim.PendingEncounter())
	print("T2 done")
	get_tree().quit(0)
