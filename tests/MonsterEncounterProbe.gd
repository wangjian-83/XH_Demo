extends Node

## 玩家角色遭遇模块探针（2026-12-12 定案；2026-12-12 晚 接触即开战）：
##  1) 模块只挂在玩家角色 token 上；怪的视野消息唤醒它，没有监视者就休眠；
##  2) 模块每 0.1 秒按格子判定：玩家与监视者贴上（同格或共享一条边）即开战，斜角/隔一格不算；
##  3) 集成：先站 2 格外（不触发），再走到贴身格，模块发 BATTLE_REQUESTED（trigger=monsterEngage）；
##  4) AI 只追到贴身停步、不发起玩家战斗（MonsterBrainProbe 覆盖）。
## 无头跑；120 秒看门狗。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/MonsterEncounterProbe.tscn

@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const PLAYER_ENCOUNTER := preload("res://Assets/Scripts/Adventure/PlayerEncounterModule.gd")
const TOPICS := preload("res://Assets/Scripts/Core/events/Topics.gd")

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const BATTLE_SERVICE := preload("res://Assets/Scripts/Battle/BattleService.gd")
const LOAD_DEADLINE_MS := 60000
const WATCHDOG_SECONDS := 120.0

# 单元检查用的假怪脑：模块只认 Cell() .
class ProbeBrain:
	var at := Vector2i(11, 10)
	func Cell() -> Vector2i:
		return at

var passCount := 0
var fail := 0
var finished := false
var requests: Array = []
var unitPlayerCell := Vector2i(10, 10)
var unitRequests: Array = []


func _ready() -> void:
	ArmWatchdog()
	Run.call_deferred()


func ArmWatchdog() -> void:
	var _timer := Timer.new()
	_timer.wait_time = WATCHDOG_SECONDS
	_timer.one_shot = true
	add_child(_timer)
	_timer.timeout.connect(func() -> void:
		if not finished:
			print("PROBE watchdog timeout")
			Finish())
	_timer.start()


func Run() -> void:
	TestModuleUnit()
	Kernel.Saves.SlotId = "monsterEncounterProbe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	Check(_packed != null, "worldScene")
	if _packed == null:
		Finish()
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view: Node = _packed.instantiate()
	_host.add_child(_view)
	var _deadline := Time.get_ticks_msec() + LOAD_DEADLINE_MS
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	var _loaded := bool(_view.get("loaded"))
	Check(_loaded, "worldLoaded")
	if not _loaded:
		Finish()
		return
	# 模块挂载点：玩家角色 token 上，且不挂在别的角色上 .
	var _heroView = _view.get("HeroView")
	var _heroToken = _heroView.get("HeroToken")
	Check(_heroToken != null and _heroToken.get_node_or_null("PlayerEncounterModule") != null,
		"玩家角色 token 上挂了遭遇模块")
	Kernel.Events.Subscribe(TOPICS.BATTLE_REQUESTED, CaptureRequest, 0, false, self)

	var _loader = _view.get("loader")
	var _sim = _loader.get("sim")
	var _grid: AStarGrid2D = _loader.get("grid")
	var _map: Dictionary = _loader.get("Map")
	var _mapW := int(_loader.get("MapW"))
	var _mapH := int(_loader.get("MapH"))
	var _monsters: Array = []
	for _raw in _map.get("objects", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "monster":
			_monsters.append(_raw)
	Check(not _monsters.is_empty(), "地图上有怪（%d 只）" % _monsters.size())
	if _monsters.is_empty() or _grid == null or _sim == null:
		Finish()
		return
	var _firstCell := Vector2i(int((_monsters[0] as Dictionary)["x"]),
		int((_monsters[0] as Dictionary)["y"]))
	Check(_grid.is_point_solid(_firstCell), "怪格装载即封路")

	# 等活跃窗建脑（monsterAiTimer 首拍就同步），挑一只有自由邻格的怪 .
	var _brainDeadline := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < _brainDeadline:
		if not _sim.MonsterBrains().is_empty():
			break
		await get_tree().process_frame
	Check(not _sim.MonsterBrains().is_empty(), "活跃窗里有怪脑")
	if _sim.MonsterBrains().is_empty():
		Finish()
		return
	var _targetId := ""
	var _targetBrain = null
	var _nearCell := Vector2i(-1, -1)
	var _farCell := Vector2i(-1, -1)
	for _rawId in _sim.MonsterBrains().keys():
		var _brain = _sim.MonsterBrains()[_rawId]
		if _brain == null:
			continue
		var _cell: Vector2i = _brain.Cell()
		for _offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var _near := _cell + _offset
			if not WORLD_LOGIC.InBounds(_near, _mapW, _mapH):
				continue
			if _grid.is_point_solid(_near):
				continue
			var _far := _cell + _offset * 2
			if not StandableCell(_far, _sim, _grid, _mapW, _mapH):
				continue
			_targetId = str(_rawId)
			_targetBrain = _brain
			_nearCell = _near
			_farCell = _far
			break
		if not _targetId.is_empty():
			break
	Check(not _targetId.is_empty(), "找到可贴身的怪、贴身格与 2 格外空格")
	if _targetId.is_empty():
		Finish()
		return
	# 停住这只怪（保留视野拍），先站到 2 格外：没贴上不能开战 .
	_targetBrain.StopWalk()
	_targetBrain.set("stepTo", Vector2i(-1, -1))
	_targetBrain.set("stepT", 0.0)
	_targetBrain.set("state", "")
	_targetBrain.set("ai", "")
	_targetBrain.call("SnapToken")
	_view.get("InputView").call("TeleportHero", _farCell)
	await get_tree().process_frame
	# 传送后让怪重发一遍视野消息，避免它沿用传送前的“正在看”状态 .
	_view.get("monster").call("ResetSightWatchers")
	var _waitDeadline := Time.get_ticks_msec() + 1200
	while Time.get_ticks_msec() < _waitDeadline:
		await get_tree().process_frame
	Check(requests.is_empty(), "站在 2 格外不触发（没贴上不开战）")
	# 再点怪格走过去：走到贴身格（共享一条边）即由玩家模块发起，不等踩进怪格 .
	var _monsterCell: Vector2i = _targetBrain.Cell()
	var _controller = _heroView.get("HeroController")
	Check(_controller != null and bool(_controller.CanEnterCell(_monsterCell)),
		"主角可走判定放行怪格（怪格在网格里是封的）")
	_view.call("MoveHeroTo", _monsterCell)
	await get_tree().process_frame
	_view.get("monster").call("ResetSightWatchers")
	var _reqDeadline := Time.get_ticks_msec() + 6000
	var _touchAt := 0
	var _headlessAtTouch := false
	var _headlessSeen := false
	while requests.is_empty() and Time.get_ticks_msec() < _reqDeadline:
		var _hc: Vector2i = _inputCell(_view)
		if _touchAt == 0 and _hc.x >= 0 \
				and absi(_hc.x - _monsterCell.x) + absi(_hc.y - _monsterCell.y) <= 1:
			_touchAt = Time.get_ticks_msec()
			_headlessAtTouch = BATTLE_SERVICE.HasHeadlessBattle()
		if BATTLE_SERVICE.HasHeadlessBattle():
			_headlessSeen = true
		await get_tree().process_frame
	if _touchAt > 0:
		print("PROBE 贴近→请求 = %dms 贴近时无头战斗=%s 等待期见过无头=%s" % [
			Time.get_ticks_msec() - _touchAt, str(_headlessAtTouch), str(_headlessSeen)])
	else:
		print("PROBE 从未记录到贴近（heroCell 没进贴身圈）")
	Check(not requests.is_empty(), "玩家模块在贴身格发起 BATTLE_REQUESTED")
	if requests.is_empty():
		Finish()
		return
	var _req: Dictionary = requests[0]
	Check(str(_req.get("trigger", "")) == "monsterEngage", "trigger = monsterEngage（玩家模块）")
	Check(str(_req.get("source", "")) == "worldMonster", "source = worldMonster")
	Check(not bool(_req.get("headless", true)), "玩家参与战斗标记为非无头")
	var _reqMonsterId := str(_req.get("worldMonsterId", ""))
	Check(not _reqMonsterId.is_empty(), "载荷 worldMonsterId = 世界怪 id")
	var _attacker: Dictionary = _req.get("attackerTeam", {})
	var _defender: Dictionary = _req.get("defenderTeam", {})
	Check(str(_defender.get("id", "")) == "player" and str(_defender.get("kind", "")) == "player",
		"怪发现玩家：守方显式为玩家")
	var _teamLedger = _loader.get("teamLedger")
	var _teamId := str(_teamLedger.TeamOf(_reqMonsterId)) if _teamLedger != null else ""
	Check(_teamId.is_empty() or str(_attacker.get("id", "")) == _teamId,
		"怪发现玩家：攻方 = 该怪队伍")
	# 请求那一刻玩家与怪必须贴上（同格或共享一条边） .
	var _heroCell: Vector2i = _heroView.get("HeroCell")
	var _reqBrain = _sim.MonsterBrains().get(_reqMonsterId)
	var _reqCell := Vector2i(-1, -1)
	if _reqBrain != null:
		_reqCell = _reqBrain.Cell()
	else:
		for _raw in _monsters:
			if str((_raw as Dictionary).get("id", "")) == _reqMonsterId:
				_reqCell = Vector2i(int((_raw as Dictionary)["x"]),
					int((_raw as Dictionary)["y"]))
				break
	var _touchDist := absi(_reqCell.x - _heroCell.x) + absi(_reqCell.y - _heroCell.y)
	Check(_touchDist <= 1, "请求时玩家与怪贴上（%s vs %s）"
		% [str(_reqCell), str(_heroCell)])
	Finish()


# 可站立格：界内、网格不封、本格与四邻没有怪（避免站着就被别的怪贴脸开战） .
func StandableCell(cell: Vector2i, simRef, gridRef, mapW: int, mapH: int) -> bool:
	if not WORLD_LOGIC.InBounds(cell, mapW, mapH):
		return false
	if gridRef.is_point_solid(cell):
		return false
	if not simRef.MonsterObjAt(cell).is_empty():
		return false
	for _offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if not simRef.MonsterObjAt(cell + _offset).is_empty():
			return false
	return true


# 模块单元：唤醒 / 贴边请求 / 同格请求 / 斜角与隔格不请求 / 无监视者休眠 .
func TestModuleUnit() -> void:
	var _module = PLAYER_ENCOUNTER.new()
	add_child(_module)
	var _brain := ProbeBrain.new()
	_module.Setup("probePlayer", {
		"playerCell": func(): return unitPlayerCell,
		"targetsPlayer": func(_obj: Dictionary) -> bool: return true,
		"gated": func() -> bool: return false,
		"requestBattle": func(obj: Dictionary) -> void: unitRequests.append(obj),
	})
	Check(not _module.is_processing(), "模块初始休眠")
	_module.call("OnSightEnter", {"id": "probeMonster", "object": {"id": "probeMonster"},
		"brain": _brain, "targetId": "probePlayer"})
	Check(_module.is_processing(), "收到怪视野消息后唤醒")
	_brain.at = Vector2i(12, 10)
	_module.call("TickScan")
	Check(unitRequests.is_empty(), "隔一格（%s vs %s）不请求" % [str(_brain.at), str(unitPlayerCell)])
	_brain.at = Vector2i(11, 11)
	_module.call("TickScan")
	Check(unitRequests.is_empty(), "斜角不请求")
	_brain.at = Vector2i(11, 10)
	_module.call("TickScan")
	Check(unitRequests.size() == 1, "贴边（共享一条边）发战斗请求")
	_brain.at = unitPlayerCell
	_module.call("TickScan")
	Check(unitRequests.size() == 2, "同格发战斗请求")
	_brain.at = Vector2i(30, 30)
	_module.call("TickScan")
	Check(unitRequests.size() == 2, "离开接触圈不再请求")
	_module.call("OnSightExit", {"id": "probeMonster"})
	Check(not _module.is_processing(), "没有监视者后休眠")
	_module.queue_free()


func CaptureRequest(payload: Variant) -> void:
	if payload is Dictionary:
		requests.append(payload)


# 视图侧的玩家格（InputView.HeroCell） .
func _inputCell(view: Node) -> Vector2i:
	var _input: Variant = view.get("InputView")
	if _input == null:
		return Vector2i(-1, -1)
	var _value: Variant = _input.get("HeroCell")
	return _value if _value is Vector2i else Vector2i(-1, -1)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	if finished:
		return
	finished = true
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
