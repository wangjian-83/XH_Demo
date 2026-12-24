extends Node

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
## 独立 AI 测试模板夹具（world.json 副本 + 旧精英测试组），不动正式世界模板。
const FIXTURE_MAP := "res://tests/fixtures/world_ai_probe.json"
const TOPICS := preload("res://Assets/Scripts/Core/events/Topics.gd")

var view: Node = null
var frames := 0
var started := false
var passCount := 0
var fail := 0
var firstFail := ""
var request: Dictionary = {}
var startedEvents := 0
var finishedEvents := 0


func _ready() -> void:
	Kernel.Saves.SlotId = "heroTargetProbe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	if AdventureMgr.Instance != null:
		AdventureMgr.Instance.SetPendingMapPath(FIXTURE_MAP)
	var _packed := load(WORLD_SCENE) as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if view.get("loaded") != true:
		if frames > 20000:
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	Kernel.Events.Subscribe(TOPICS.BATTLE_REQUESTED, CaptureRequest, 0, false, self)
	Kernel.Events.Subscribe(TOPICS.BATTLE_STARTED, OnStarted, 0, false, self)
	Kernel.Events.Subscribe(TOPICS.BATTLE_FINISHED, OnFinished, 0, false, self)
	var _store = view.get("loader").get("ObjectStore")
	var _ledger = view.get("loader").get("teamLedger")
	var _monsterBridge = view.get("monster")
	var _elite: Dictionary = {}
	var _wild: Dictionary = {}
	for _raw in _store.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "monster":
			continue
		if _elite.is_empty() and str(_obj.get("teamKind", "")) == "elite":
			_elite = _obj
		elif _wild.is_empty() and str(_obj.get("teamKind", "")) != "elite":
			_wild = _obj
	Check(not _elite.is_empty() and not _wild.is_empty(), "地图同时有精英与野怪")
	if _elite.is_empty() or _wild.is_empty():
		Finish()
		return
	var _actorTeam := str(_ledger.TeamOf(str(_elite.get("id", ""))))
	var _targetTeam := str(_monsterBridge.call("MonsterTargetTeam", _elite))
	Check(not _targetTeam.is_empty() and _targetTeam != _actorTeam,
		"精英选择自身以外的敌对队伍（%s）" % _targetTeam)
	var _targetCell: Vector2i = _monsterBridge.call("MonsterTargetCell", _elite)
	Check(_targetCell == _ledger.LeaderCell(_targetTeam), "精英目标格是目标队伍队长格")
	var _heroCell: Vector2i = view.get("HeroView").get("HeroCell")
	Check(_monsterBridge.call("MonsterTargetCell", _wild) == _heroCell,
		"野怪仍默认追玩家")
	Check(str(_monsterBridge.call("MonsterTargetTeam", _wild)).is_empty(),
		"野怪不产生无头目标队伍")
	view.get("battle").call("RequestMonsterBattle", _elite, "monsterAuto", true, _targetTeam)
	await get_tree().process_frame
	Check(not request.is_empty(), "精英交战发出战斗请求")
	if not request.is_empty():
		var _attacker: Dictionary = request.get("attackerTeam", {})
		var _defender: Dictionary = request.get("defenderTeam", {})
		Check(bool(request.get("headless", false)), "精英交战请求为无头战斗")
		Check(str(_attacker.get("id", "")) == _actorTeam, "攻方为精英队伍")
		Check(str(_defender.get("id", "")) == _targetTeam, "守方为最近敌对队伍")
		Check(str(request.get("ownerTeam", "")) == _actorTeam, "归属归触发方精英队伍")
		Check((_attacker.get("units", []) as Array).size() == _ledger.MemberCount(_actorTeam),
			"攻方携带完整队伍")
		Check((_defender.get("units", []) as Array).size() == _ledger.MemberCount(_targetTeam),
			"守方携带完整队伍")
	Check(startedEvents == 0 and finishedEvents == 0, "精英交战不发玩家战斗事件")
	Check(not UIMgr.Instance.IsModalOpen(), "精英交战不打开战斗界面")

	# 交战模式（Editor 主动/被动）：被动只挑敌队；主动在玩家与敌队之间取近。
	var _eliteCell := Vector2i(int(_elite.get("x", -1)), int(_elite.get("y", -1)))
	var _realHero: Vector2i = view.get("HeroView").get("HeroCell")
	var _adjacent := _eliteCell + Vector2i(1, 0)
	view.get("HeroView").set("HeroCell", _adjacent)
	var _passiveTeam := str(_monsterBridge.call("MonsterTargetTeam", _elite))
	var _passiveIsPlayer := bool(_monsterBridge.call("MonsterTargetIsPlayer", _elite))
	var _activeCopy: Dictionary = _elite.duplicate(true)
	_activeCopy["engageMode"] = "active"
	var _activeTeam := str(_monsterBridge.call("MonsterTargetTeam", _activeCopy))
	var _activeCell: Vector2i = _monsterBridge.call("MonsterTargetCell", _activeCopy)
	var _activeIsPlayer := bool(_monsterBridge.call("MonsterTargetIsPlayer", _activeCopy))
	view.get("HeroView").set("HeroCell", _realHero)
	Check(not _passiveIsPlayer and not _passiveTeam.is_empty(),
		"被动精英贴着玩家也只挑敌队（%s）" % _passiveTeam)
	var _nearestTeam := str(_ledger.NearestHostileTeam(_eliteCell, _actorTeam))
	var _heroNearer := Vector2(_adjacent - _eliteCell).length_squared() \
		< Vector2(_ledger.LeaderCell(_nearestTeam) - _eliteCell).length_squared()
	Check(_activeIsPlayer == _heroNearer,
		"主动精英按距离取近（玩家更近=%s，实际选玩家=%s）" % [str(_heroNearer), str(_activeIsPlayer)])
	if _heroNearer:
		Check(_activeTeam.is_empty() and _activeCell == _adjacent,
			"主动精英近身玩家：目标格=玩家格，不发无头请求")
	else:
		Check(_activeTeam == _nearestTeam and _activeCell == _ledger.LeaderCell(_nearestTeam),
			"主动精英敌队更近：仍打敌队")
	Finish()


func CaptureRequest(payload: Variant) -> void:
	if payload is Dictionary:
		request = payload


func OnStarted(_payload: Variant) -> void:
	startedEvents += 1


func OnFinished(_payload: Variant) -> void:
	finishedEvents += 1


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("PROBE %s FAIL" % label)


func Finish() -> void:
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
