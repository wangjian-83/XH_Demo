extends Node

## 直走松手收心复核：松手后角色是否落在格心、挖掘能否命中脚下那格。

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
		print("H4 boot FAIL")
		get_tree().quit(2)
		return
	var _data: Dictionary = Kernel.Saves.Data
	if _data.get("settings") is Dictionary:
		(_data["settings"] as Dictionary)["moveMode"] = "direct"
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
	var _logic = load("res://Assets/Scripts/Adventure/WorldLogic.gd")
	var _ledger = loader.sim.DigLedger()
	print("H4 moveMode=", input.EffectiveMoveMode())

	# 找一个有货格，站到它旁边两格
	var _goods := Vector2i(-1, -1)
	var _stand := Vector2i(-1, -1)
	for _c in _ledger.cells.keys():
		if not _ledger.HasGoods(_c):
			continue
		var _cand: Vector2i = _c + Vector2i(2, 0)
		if loader.InteractionCellWalkable(_cand) and not loader.ObjectStore.Has(_cand) \
				and loader.InteractionCellWalkable(_c + Vector2i(1, 0)):
			_goods = _c
			_stand = _cand
			break
	print("H4 goods=", _goods, " stand=", _stand)
	if _goods.x < 0:
		print("H4 no goods pair")
		get_tree().quit(0)
		return
	input.TeleportHero(_stand)
	await Wait(0.4)
	# 朝货那格推摇杆一小会儿（故意在迈步中途松手）
	var _dir := Vector2(-1.0, 0.0)
	input.OnStickDirection(_dir)
	await Wait(0.55)
	input.OnStickDirection(Vector2.ZERO)
	await Wait(0.5)
	var _token = view.get("HeroView").HeroToken
	var _foot: Vector2 = _token.position + Vector2(view.get("HERO_SIZE").x * 0.5, view.get("HERO_SIZE").y - 6.0) if view.get("HERO_SIZE") != null else _token.position
	var _cellUnder: Vector2i = _logic.CellAt(_foot, loader.MapW, loader.MapH, view.get("TILE"))
	var _want: Vector2 = _logic.HeroPos(loader.HeroCell, loader.MapH, view.get("TILE"), view.get("HERO_SIZE"))
	print("H4 afterRelease heroCell=", loader.HeroCell, " cellUnderToken=", _cellUnder,
		" tokenGapPx=", _token.position.distance_to(_want),
		" goods@heroCell=", _ledger.HasGoods(loader.HeroCell),
		" goods@cellUnderToken=", _ledger.HasGoods(_cellUnder))
	loader.DigGround()
	await Wait(0.3)
	print("H4 dig target=", loader.DigTargetCell(), " hints=[", Hints(), "]")
	print("H4 done")
	get_tree().quit(0)
