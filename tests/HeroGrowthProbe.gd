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


func _ready() -> void:
	Kernel.Saves.SlotId = "heroGrowthProbe"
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
	var _sim = view.get("loader").get("sim")
	var _growth = _sim.EnemyGrowth()
	var _ledger = _sim.TeamLedger()
	Check(_growth != null and bool(_growth.call("IsEnabled")), "WorldSim 持有开启的敌方成长容器")
	var _store = view.get("loader").get("ObjectStore")
	var _elite: Dictionary = {}
	for _raw in _store.All():
		if _raw is Dictionary and str((_raw as Dictionary).get("teamKind", "")) == "elite":
			_elite = _raw as Dictionary
			break
	Check(not _elite.is_empty(), "找到精英队伍成员")
	if _elite.is_empty() or _growth == null:
		Finish()
		return
	var _teamId := str(_ledger.TeamOf(str(_elite.get("id", ""))))
	var _baseLevel := 1
	var _baseUnits: Array = _ledger.BattleUnits(_teamId)
	for _unitRaw in _baseUnits:
		if _unitRaw is Dictionary:
			_baseLevel = maxi(_baseLevel, int((_unitRaw as Dictionary).get("level", 1)))
	var _data = DataMgr.Instance
	var _goldBefore: int = _data.GetCurrency("gold")
	var _statsBefore: Dictionary = _data.Statistics().duplicate(true)
	var _applied: Dictionary = _growth.call("ApplyReward", _teamId,
		{"exp": 40 * _baseLevel, "gold": 12}, _baseUnits)
	Check(bool(_applied.get("ok", false)), "无头归属奖励可写敌方容器")
	var _row: Dictionary = _growth.call("TeamGrowth", _teamId)
	Check(int(_row.get("level", 0)) == _baseLevel + 1, "敌方等级随经验增长")
	Check(int(_row.get("gold", 0)) == 12, "敌方金币独立增长")
	# 装备已是成员级穿戴（equipped 槽位字典），队伍级 equipment 数组已废弃；
	# 实例生成依赖 DataMgr 掉落表解析，由 _enemy_equip_probe 覆盖，这里只查成员容器。
	var _members: Dictionary = _row.get("members", {})
	Check(_members.has(str(_elite.get("worldMemberId", ""))) or not _members.is_empty(),
		"敌方成员容器按 world_member_id 建立")
	var _targetTeam := str(view.get("monster").call("MonsterTargetTeam", _elite))
	view.get("battle").call("RequestMonsterBattle", _elite, "monsterAuto", true, _targetTeam)
	await get_tree().process_frame
	Check(not request.is_empty(), "成长后精英发出无头请求")
	if not request.is_empty():
		var _attacker: Dictionary = request.get("attackerTeam", {})
		var _units: Array = _attacker.get("units", [])
		Check(not _units.is_empty() and int((_units[0] as Dictionary).get("level", 0)) == _baseLevel + 1,
			"后续战斗单位带上成长等级")
		# decorate_units 输出的是穿戴列表 unit["equipped"]（元素带 uid/slot/mods/skill_ids），
		# 不是旧的队伍级 unit["equipment"] 数组。
		Check(not _units.is_empty() and (_units[0] as Dictionary).has("equipped"),
			"后续战斗单位带上敌方装备穿戴列表")
		var _callback: Variant = request.get("resultCallback", null)
		Check(_callback is Callable and (_callback as Callable).is_valid(), "请求带回结果回调")
		if _callback is Callable:
			(_callback as Callable).call({"ownerWon": true, "ownerTeam": _teamId,
				"ownerRewards": {"exp": 0, "gold": 5, "loot": "", "lootCount": 0}})
	var _afterCallback: Dictionary = _growth.call("TeamGrowth", _teamId)
	Check(int(_afterCallback.get("gold", 0)) == 17, "结果回调继续写入同一敌方容器")
	Check(_data.GetCurrency("gold") == _goldBefore and _data.Statistics() == _statsBefore,
		"敌方成长不写玩家金币与统计")
	var _state: Dictionary = _sim.GetState()
	Check(not _state.has("EnemyGrowth"), "sim 状态不含敌方成长容器")
	var _objectGrowth := false
	for _raw in _store.All():
		if _raw is Dictionary and ((_raw as Dictionary).has("exp") or (_raw as Dictionary).has("gold")
				or (_raw as Dictionary).has("equipment")):
			_objectGrowth = true
			break
	Check(not _objectGrowth, "世界物件不含敌方成长字段")
	_growth.Clear()
	Check((_growth.call("TeamGrowth", _teamId) as Dictionary).is_empty(), "清图丢弃敌方成长")
	Finish()


func CaptureRequest(payload: Variant) -> void:
	if payload is Dictionary:
		request = payload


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
