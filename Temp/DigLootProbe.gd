extends Node

## 挖掘出货复核：真点挖掘直到挖完，看有没有东西进背包。

var view: Node = null
var loader = null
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
			if _t != "" and (_t.contains("挖") or _t.contains("传送")):
				_out.append(_t)
		for _c in _n.get_children():
			_stack.append(_c)
	return " / ".join(_out)

func BagCount() -> int:
	var _board: Variant = Kernel.Saves.Data.get("board", [])
	if not (_board is Array):
		return -1
	var _total := 0
	for _row in _board:
		if _row is Dictionary:
			_total += int((_row as Dictionary).get("qty", 0))
	return _total

func Run() -> void:
	if not await Kernel.Boot():
		print("G7 boot FAIL")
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
	var _ledger = loader.sim.DigLedger()
	var _data = DataMgr.Instance
	print("G7 loot table battleCommon=", (_data.GetLootTable("battleCommon") as Array).size(),
		" bag=", BagCount())

	var _cell := Vector2i(-1, -1)
	for _c in _ledger.cells.keys():
		if _ledger.HasGoods(_c) and loader.InteractionCellWalkable(_c) and not loader.ObjectStore.Has(_c):
			_cell = _c
			break
	if _cell.x < 0:
		print("G7 no goods cell")
		get_tree().quit(0)
		return
	var _row: Dictionary = _ledger.cells[_cell]
	print("G7 cell=", _cell, " row=", _row)
	input.TeleportHero(_cell)
	await Wait(0.5)
	for _i in range(8):
		var _before := BagCount()
		loader.DigGround()
		if _i == 0:
			await Wait(0.3)
			var _hud = view.get("HudView")
			var _gl = _hud.get("gatherLoading")
			print("G7 diag worldFrozen=", view.get("worldFrozen"),
				" uiCenterMode=", view.get("UiCenter").process_mode,
				" gl=", (_gl != null),
				" glRunning=", (_gl.get("running") if _gl != null else "NA"),
				" glElapsed=", (_gl.get("elapsed") if _gl != null else "NA"),
				" glDuration=", (_gl.get("duration") if _gl != null else "NA"),
				" glVisible=", (_gl.visible if _gl != null else "NA"),
				" glProcessing=", (_gl.is_processing() if _gl != null else "NA"),
				" glMode=", (_gl.process_mode if _gl != null else "NA"),
				" glInTree=", (_gl.is_inside_tree() if _gl != null else "NA"))
		await Wait(1.6)
		print("G7 dig#", _i, " hitsDone=", _row.get("hitsDone", 0),
			" hasGoods=", _ledger.HasGoods(_cell),
			" bag ", _before, " -> ", BagCount(),
			" hints=[", Hints(), "]")
		if not _ledger.HasGoods(_cell):
			break
	print("G7 done")
	get_tree().quit(0)
