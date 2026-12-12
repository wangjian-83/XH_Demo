extends Node

## 战斗触发复核：站到怪旁边点怪，是否开战。

var view: Node = null
var loader = null
var input = null

func _ready() -> void:
	call_deferred("Run")

func Wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func RealClickAt(pos: Vector2) -> void:
	var _move := InputEventMouseMotion.new()
	_move.position = pos
	_move.global_position = pos
	Input.parse_input_event(_move)
	await get_tree().process_frame
	var _down := InputEventMouseButton.new()
	_down.button_index = MOUSE_BUTTON_LEFT
	_down.pressed = true
	_down.position = pos
	_down.global_position = pos
	Input.parse_input_event(_down)
	await get_tree().process_frame
	var _up := InputEventMouseButton.new()
	_up.button_index = MOUSE_BUTTON_LEFT
	_up.pressed = false
	_up.position = pos
	_up.global_position = pos
	Input.parse_input_event(_up)
	await get_tree().process_frame

func Hints() -> String:
	var _out: Array = []
	var _stack: Array = [view]
	while not _stack.is_empty():
		var _n = _stack.pop_back()
		if _n == null or not is_instance_valid(_n):
			continue
		if _n is Label:
			var _t := (_n as Label).text
			if _t != "" and (_t.contains("怪") or _t.contains("战") or _t.contains("交互") or _t.contains("传送")):
				_out.append(_t)
		for _c in _n.get_children():
			_stack.append(_c)
	return " / ".join(_out)

func Run() -> void:
	if not await Kernel.Boot():
		print("B8 boot FAIL")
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
	var _battle = view.get("battle")
	var _sim = loader.sim

	var _monsterCell := Vector2i(-1, -1)
	var _monster: Dictionary = {}
	var _objs: Dictionary = loader.get("ObjectsByCell")
	for _c in _objs.keys():
		var _o: Dictionary = _objs[_c]
		if str(_o.get("type", "")) != "monster":
			continue
		for _off: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var _cand: Vector2i = _c + _off
			if loader.InteractionCellWalkable(_cand):
				_monsterCell = _c
				_monster = _o
				break
		if _monsterCell.x >= 0:
			break
	print("B8 monster=", _monsterCell, " id=", _monster.get("id", ""), " enemyId=", _monster.get("enemyId", ""),
		" pending=", _sim.PendingEncounter())
	if _monsterCell.x < 0:
		print("B8 no monster")
		get_tree().quit(0)
		return
	var _stand := Vector2i(-1, -1)
	for _off: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var _cand: Vector2i = _monsterCell + _off
		if loader.InteractionCellWalkable(_cand):
			_stand = _cand
			break
	input.TeleportHero(_stand)
	await Wait(0.6)
	print("B8 hero=", loader.HeroCell, " stand=", _stand, " monsterAt=", _battle.MonsterAt(_monsterCell).get("id", ""),
		" battleActive=", _battle.get("BattleActive"), " hints=[", Hints(), "]")

	# 真鼠标点怪所在格
	var _center: Vector2 = loader.InteractCellCenter(Vector2(_monsterCell))
	var _screen: Vector2 = view.get("MapRoot").position + _center * input.get("CameraZoom")
	print("B8 click at screen=", _screen)
	await RealClickAt(_screen)
	for _i in range(90):
		await get_tree().process_frame
	await Wait(0.5)
	print("B8 after click battleActive=", _battle.get("BattleActive"),
		" battlePending=", _battle.get("battlePending"),
		" pendingEncounter=", _sim.PendingEncounter(),
		" hero=", loader.HeroCell, " hints=[", Hints(), "]")
	print("B8 done")
	get_tree().quit(0)
