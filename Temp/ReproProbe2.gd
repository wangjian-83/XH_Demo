extends Node

## 复现 2：带透视 buff 站光晕上挖 / 走进光晕再挖 / 懒树森林台风 / 雷击。

var view: Node = null
var loader = null
var env = null
var input = null

func _ready() -> void:
	call_deferred("Run")

func Wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func Hints() -> String:
	var _out: Array = []
	var _stack: Array = [view]
	while not _stack.is_empty():
		var _n = _stack.pop_back()
		if _n == null or not is_instance_valid(_n):
			continue
		if _n is Label:
			var _t := (_n as Label).text
			if _t != "" and (_t.contains("挖") or _t.contains("台风") or _t.contains("雷") or _t.contains("传送")):
				_out.append(_t)
		for _c in _n.get_children():
			_stack.append(_c)
	return " / ".join(_out)

func Run() -> void:
	if not await Kernel.Boot():
		print("R5 boot FAIL")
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
	if not bool(view.get("loaded")):
		print("R5 world FAIL")
		get_tree().quit(3)
		return
	await Wait(1.0)
	loader = view.get("loader")
	env = view.get("env")
	input = view.get("InputView")
	var _ledger = loader.sim.DigLedger()
	var _logic = load("res://Assets/Scripts/Adventure/WorldLogic.gd")

	# 透视 buff
	var _buff := {}
	if MetaMgr.Instance != null:
		_buff = MetaMgr.Instance.AddBuff({"id": "reveal"}, 9999.0)
	print("R5 buff=", _buff.get("ok", false), " has=", MetaMgr.Instance.HasBuff("reveal") if MetaMgr.Instance != null else false)

	var _goods: Array = []
	for _c in _ledger.cells.keys():
		if _ledger.HasGoods(_c) and loader.InteractionCellWalkable(_c) and not loader.ObjectStore.Has(_c):
			_goods.append(_c)
		if _goods.size() >= 6:
			break
	print("R5 goods=", _goods.size())

	# A1 传送站上去 + buff
	if _goods.size() >= 1:
		var _g: Vector2i = _goods[0]
		var _before := int((_ledger.cells[_g] as Dictionary).get("hitsDone", 0))
		input.TeleportHero(_g)
		await Wait(0.4)
		loader.DigGround()
		await Wait(0.2)
		print("R5 A1 teleport hero=", loader.HeroCell, " target=", _g, " hints=[", Hints(), "]")
		await Wait(2.2)
		print("R5 A1 hitsDone ", _before, " -> ", int((_ledger.cells[_g] as Dictionary).get("hitsDone", 0)))

	# A2 走进去 + buff
	if _goods.size() >= 2:
		var _g2: Vector2i = _goods[1]
		var _before2 := int((_ledger.cells[_g2] as Dictionary).get("hitsDone", 0))
		input.MoveHeroTo(_g2)
		var _wait := Time.get_ticks_msec() + 20000
		while Time.get_ticks_msec() < _wait:
			await get_tree().process_frame
			if loader.HeroCell == _g2 and not bool(input.get("moving")):
				break
		await Wait(0.3)
		print("R5 A2 walked hero=", loader.HeroCell, " target=", _g2, " moving=", input.get("moving"))
		loader.DigGround()
		await Wait(0.2)
		print("R5 A2 hints=[", Hints(), "]")
		await Wait(2.2)
		print("R5 A2 hitsDone ", _before2, " -> ", int((_ledger.cells[_g2] as Dictionary).get("hitsDone", 0)))

	# B 懒树森林台风
	var _stream = loader.get("ObjectStream")
	var _specs: Dictionary = _stream.Specs()
	var _map: Dictionary = loader.Map
	var _lazyCell := Vector2i(-1, -1)
	for _y in range(0, int(loader.MapH), 7):
		for _x in range(0, int(loader.MapW), 7):
			var _c := Vector2i(_x, _y)
			if _logic.ForestTreeHash(_map, _c) >= 0 and not _stream.SpecsHaveTree(_c) \
					and loader.InteractionCellWalkable(_c):
				_lazyCell = _c
				break
		if _lazyCell.x >= 0:
			break
	print("R5 lazy forest cell=", _lazyCell, " lazyTrees=", _stream.get("lazyTrees"))
	if _lazyCell.x >= 0:
		input.TeleportHero(_lazyCell)
		await Wait(0.5)
		var _dl = loader.get("DisasterLayer")
		env.DebugTriggerTyphoon()
		for _i in range(60):
			await get_tree().process_frame
		var _dis: Array = _dl.get("disasters")
		var _items := 0
		if not _dis.is_empty():
			_items = ((_dis[0] as Dictionary).get("items", []) as Array).size()
		print("R5 typhoon disasters=", _dis.size(), " items=", _items, " hints=[", Hints(), "]")

	# C 雷击
	var _dl2 = loader.get("DisasterLayer")
	var _before3: int = (_dl2.get("disasters") as Array).size()
	env.DebugStrikeNow()
	for _i in range(30):
		await get_tree().process_frame
	var _dis2: Array = _dl2.get("disasters")
	var _kinds: Array = []
	for _d in _dis2:
		_kinds.append(str((_d as Dictionary).get("kind", "")))
	var _flash = view.get("WeatherFlash")
	print("R5 thunder before=", _before3, " after=", _dis2.size(), " kinds=", _kinds,
		" flash=", (_flash.visible if _flash != null else "NA"), " hints=[", Hints(), "]")
	print("R5 done")
	get_tree().quit(0)
