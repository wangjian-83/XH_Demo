extends Node

## 直走模式（他的存档 moveMode=direct）复核：摇杆顶怪是否开战。

var view: Node = null
var loader = null
var input = null

func _ready() -> void:
	call_deferred("Run")

func Wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func Run() -> void:
	if not await Kernel.Boot():
		print("D9 boot FAIL")
		get_tree().quit(2)
		return
	# 他的存档设置：直走模式
	var _data: Dictionary = Kernel.Saves.Data
	if _data.get("settings") is Dictionary:
		(_data["settings"] as Dictionary)["moveMode"] = "direct"
	else:
		_data["settings"] = {"moveMode": "direct"}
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
	print("D9 moveMode=", input.EffectiveMoveMode(), " directAllowed=", input.DirectInputAllowed())

	var _monsterCell := Vector2i(-1, -1)
	var _off := Vector2i.ZERO
	var _objs: Dictionary = loader.get("ObjectsByCell")
	for _c in _objs.keys():
		var _o: Dictionary = _objs[_c]
		if str(_o.get("type", "")) != "monster":
			continue
		for _cand: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if loader.InteractionCellWalkable(_c + _cand):
				_monsterCell = _c
				_off = _cand
				break
		if _monsterCell.x >= 0:
			break
	if _monsterCell.x < 0:
		print("D9 no monster")
		get_tree().quit(0)
		return
	var _stand := _monsterCell + _off
	input.TeleportHero(_stand)
	await Wait(0.6)
	print("D9 hero=", loader.HeroCell, " monster=", _monsterCell, " offset=", _off,
		" battleActive=", _battle.get("BattleActive"))
	# 摇杆朝怪方向推：怪在 stand 的 -offset 方向
	var _dir := -_off
	var _screen := Vector2(float(_dir.x - _dir.y), float(_dir.x + _dir.y) * 0.5).normalized()
	input.OnStickDirection(_screen)
	for _i in range(120):
		await get_tree().process_frame
		if bool(_battle.get("BattleActive")):
			break
	print("D9 after stick battleActive=", _battle.get("BattleActive"),
		" battlePending=", _battle.get("battlePending"),
		" hero=", loader.HeroCell,
		" bump=", _sim.BumpMonster(input.PollDirectVector()).get("id", ""),
		" pendingEncounter=", _sim.PendingEncounter())
	input.OnStickDirection(Vector2.ZERO)
	print("D9 done")
	get_tree().quit(0)
