extends Node

## 挖掘拒绝原因复核：逐个有货格看 DigGround 被哪一条闸拦下。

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
			if _t != "" and (_t.contains("挖") or _t.contains("物件")):
				_out.append(_t)
		for _c in _n.get_children():
			_stack.append(_c)
	return " / ".join(_out)

func Run() -> void:
	if not await Kernel.Boot():
		print("D5 boot FAIL")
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

	var _cells: Array = []
	for _c in _ledger.cells.keys():
		if _ledger.HasGoods(_c):
			_cells.append(_c)
		if _cells.size() >= 12:
			break
	print("D5 goods sample=", _cells.size())
	var _rej := {"x<0": 0, "object": 0, "solid": 0, "far": 0, "noProvider": 0, "ok": 0}
	for _c in _cells:
		var _cell: Vector2i = _c
		# 站到这格上；站不上就站到最近的能站格
		var _stand := _cell
		if not loader.InteractionCellWalkable(_cell) or loader.ObjectStore.Has(_cell):
			_stand = Vector2i(-1, -1)
			for _off: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var _cand := _cell + _off
				if loader.InteractionCellWalkable(_cand) and not loader.ObjectStore.Has(_cand):
					_stand = _cand
					break
		if _stand.x < 0:
			print("D5 cell=", _cell, " 无处可站")
			continue
		input.TeleportHero(_stand)
		await Wait(0.25)
		var _target: Vector2i = loader.DigTargetCell()
		var _hasObj: bool = loader.ObjectStore.Has(_target)
		var _walk: bool = loader.InteractionCellWalkable(_target)
		var _far := maxi(absi(_target.x - loader.HeroCell.x), absi(_target.y - loader.HeroCell.y)) > 1
		loader.DigGround()
		await Wait(0.2)
		var _hint := Hints()
		var _why := "ok"
		if _target.x < 0:
			_why = "x<0"
		elif _hasObj:
			_why = "object"
		elif not _walk:
			_why = "solid"
		elif _far:
			_why = "far"
		elif _hint.contains("这里不能挖"):
			_why = "noProvider"
		_rej[_why] = int(_rej.get(_why, 0)) + 1
		print("D5 cell=", _cell, " stand=", _stand, " hero=", loader.HeroCell,
			" target=", _target, " goods@feet=", _ledger.HasGoods(loader.HeroCell),
			" obj=", _hasObj, " walkable=", _walk, " far=", _far,
			" why=", _why, " hint=[", _hint, "]")
	print("D5 summary=", _rej)
	print("D5 done")
	get_tree().quit(0)
