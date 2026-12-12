extends Node

## 用他的存档形状（队伍/当前角色/直走模式）复现：挖掘、顶怪、追人、飓风落点。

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
			if _t != "" and (_t.contains("挖") or _t.contains("战") or _t.contains("物件")):
				_out.append(_t)
		for _c in _n.get_children():
			_stack.append(_c)
	return " / ".join(_out)

func Run() -> void:
	if not await Kernel.Boot():
		print("S6 boot FAIL")
		get_tree().quit(2)
		return
	var _data: Dictionary = Kernel.Saves.Data
	var _meta: Dictionary = _data.get("meta", {})
	_meta["team"] = ["剑客", "蚌精", "狐灵"]
	_meta["splitTeam"] = []
	_meta["currentCharacter"] = "蚌精_1"
	_meta["characters"] = [
		{"hero": "", "id": "剑客_1", "order": 1},
		{"hero": "蚌精", "id": "蚌精_1", "order": 1},
	]
	_meta["heroes"] = {
		"剑客": {"exp": 0, "hp": 375, "level": 1, "mp": 75},
		"狐灵": {"exp": 0, "hp": 275, "level": 1, "mp": 112.5},
		"蚌精": {"exp": 0, "hp": 300, "level": 1, "mp": 75},
	}
	_data["meta"] = _meta
	var _st: Dictionary = _data.get("settings", {})
	_st["moveMode"] = "direct"
	_st["autoBattle"] = true
	_st["battleSpeed"] = 1
	_st["skillConfirm"] = true
	_data["settings"] = _st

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
	var _sim = loader.sim
	var _battle = view.get("battle")
	print("S6 moveMode=", input.EffectiveMoveMode(),
		" roster=", view.get("team").WorldRoster(),
		" controlled=", view.get("team").ControlledId,
		" heroCell=", loader.HeroCell, " simHero=", _sim.HeroCellValue())

	# 挖掘
	var _ledger = _sim.DigLedger()
	var _cell := Vector2i(-1, -1)
	for _c in _ledger.cells.keys():
		if _ledger.HasGoods(_c) and loader.InteractionCellWalkable(_c) and not loader.ObjectStore.Has(_c):
			_cell = _c
			break
	if _cell.x >= 0:
		input.TeleportHero(_cell)
		await Wait(0.4)
		var _target: Vector2i = loader.DigTargetCell()
		loader.DigGround()
		await Wait(0.3)
		print("S6 dig cell=", _cell, " hero=", loader.HeroCell, " target=", _target,
			" terrain=", loader.interaction.TerrainAt(_target),
			" walkable=", loader.InteractionCellWalkable(_target),
			" hints=[", Hints(), "]")

	# 顶怪
	var _objs: Dictionary = loader.get("ObjectsByCell")
	var _mcell := Vector2i(-1, -1)
	var _off := Vector2i.ZERO
	for _c in _objs.keys():
		var _o: Dictionary = _objs[_c]
		if str(_o.get("type", "")) != "monster":
			continue
		for _cand: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if loader.InteractionCellWalkable(_c + _cand):
				_mcell = _c
				_off = _cand
				break
		if _mcell.x >= 0:
			break
	if _mcell.x >= 0:
		input.TeleportHero(_mcell + _off)
		await Wait(0.5)
		print("S6 bump hero=", loader.HeroCell, " monster=", _mcell,
			" battleActive=", _battle.get("BattleActive"),
			" simBump=", _sim.BumpMonster(Vector2(float(-_off.x + _off.y), float(-_off.x - _off.y) * 0.5)).get("id", ""))
		var _brains: Dictionary = _sim.MonsterBrains()
		for _id in _brains.keys():
			var _b = _brains[_id]
			if _b.cell == _mcell:
				print("S6 brain state=", _b.state, " kind=", _b.kind, " targetCell=", _b.TargetCell(),
					" isPlayerTarget=", _b.IsPlayerTarget(), " ctxActorDist=", _b.Ctx().get("actorDist"))
	print("S6 done")
	get_tree().quit(0)
