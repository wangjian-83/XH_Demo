extends Node

## 复现：站在挖掘光晕上挖不了 / 树林里台风卷不起东西 / 雷击。

var view: Node = null
var loader = null
var env = null

func _ready() -> void:
	call_deferred("Run")

func Wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func HintText() -> String:
	var _hud = view.get("HudView")
	if _hud == null:
		return ""
	for _key in ["hintLabel", "HintLabel", "hint", "Hint"]:
		var _v = _hud.get(_key)
		if _v is Label:
			return _v.text
		if _v is String:
			return _v
	return ""

func Run() -> void:
	if not await Kernel.Boot():
		print("R4 boot FAIL")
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
		print("R4 world FAIL")
		get_tree().quit(3)
		return
	await Wait(1.0)
	loader = view.get("loader")
	env = view.get("env")
	var _input = view.get("InputView")
	var _ledger = loader.sim.DigLedger()

	# ---------- 挖掘 ----------
	var _goods: Array = []
	for _c in _ledger.cells.keys():
		if _ledger.HasGoods(_c) and loader.InteractionCellWalkable(_c):
			_goods.append(_c)
		if _goods.size() >= 4:
			break
	print("R4 goods cells found=", _goods.size())
	if _goods.size() >= 2:
		var _g: Vector2i = _goods[0]
		var _before := int((_ledger.cells[_g] as Dictionary).get("hitsDone", 0))
		_input.TeleportHero(_g)
		await Wait(0.3)
		print("R4 A hero=", loader.HeroCell, " target=", _g, " hasGoods=", _ledger.HasGoods(_g))
		loader.DigGround()
		print("R4 A after call hint=[", HintText(), "]")
		await Wait(2.2)
		var _after := int((_ledger.cells[_g] as Dictionary).get("hitsDone", 0))
		print("R4 A standing-on hitsDone ", _before, " -> ", _after, " hint=[", HintText(), "]")

		var _g2: Vector2i = _goods[1]
		var _stand := Vector2i(-1, -1)
		for _off: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var _cand := _g2 + _off
			if loader.InteractionCellWalkable(_cand) and not loader.ObjectStore.Has(_cand):
				_stand = _cand
				break
		if _stand.x >= 0:
			var _before2 := int((_ledger.cells[_g2] as Dictionary).get("hitsDone", 0))
			_input.TeleportHero(_stand)
			await Wait(0.3)
			print("R4 B hero=", loader.HeroCell, " target=", _g2, " stand=", _stand)
			loader.DigGround()
			print("R4 B after call hint=[", HintText(), "]")
			await Wait(2.2)
			var _after2 := int((_ledger.cells[_g2] as Dictionary).get("hitsDone", 0))
			print("R4 B adjacent hitsDone ", _before2, " -> ", _after2, " hint=[", HintText(), "]")
		else:
			print("R4 B no stand cell")

	# ---------- 台风（树林） ----------
	var _stream = loader.get("ObjectStream")
	var _specs: Dictionary = _stream.Specs()
	var _treeCell := Vector2i(-1, -1)
	for _c in _specs.keys():
		for _s in (_specs[_c] as Array):
			if str((_s as Dictionary).get("type", "")) == "tree":
				_treeCell = _c
				break
		if _treeCell.x >= 0:
			break
	print("R4 tree cell=", _treeCell, " specs cells=", _specs.size())
	var _standT := Vector2i(-1, -1)
	if _treeCell.x >= 0:
		for _off: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
				Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			var _cand := _treeCell + _off
			if loader.InteractionCellWalkable(_cand):
				_standT = _cand
				break
	print("R4 typhoon stand=", _standT)
	if _standT.x >= 0:
		_input.TeleportHero(_standT)
		await Wait(0.5)
		var _dl = loader.get("DisasterLayer")
		env.DebugTriggerTyphoon()
		for _i in range(60):
			await get_tree().process_frame
		var _dis: Array = _dl.get("disasters")
		var _items := 0
		if not _dis.is_empty():
			_items = ((_dis[0] as Dictionary).get("items", []) as Array).size()
		print("R4 typhoon disasters=", _dis.size(), " items=", _items, " hint=[", HintText(), "]")

	# ---------- 雷击 ----------
	var _dl2 = loader.get("DisasterLayer")
	var _before3: int = (_dl2.get("disasters") as Array).size()
	env.DebugStrikeNow()
	for _i in range(30):
		await get_tree().process_frame
	var _dis2: Array = _dl2.get("disasters")
	var _kinds: Array = []
	for _d in _dis2:
		_kinds.append(str((_d as Dictionary).get("kind", "")))
	print("R4 thunder before=", _before3, " after=", _dis2.size(), " kinds=", _kinds,
		" flash=", loader.get("WeatherFlash").visible, " hint=[", HintText(), "]")
	print("R4 done")
	get_tree().quit(0)
