extends Node

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
## 独立 AI 测试模板夹具（world.json 副本 + 旧精英测试组），不动正式世界模板。
const FIXTURE_MAP := "res://tests/fixtures/world_ai_probe.json"
const HERO_TEAM := "enemyHero01"

var view: Node = null
var frames := 0
var started := false
var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Kernel.Saves.SlotId = "heroSpawnProbe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		push_error("Kernel 启动失败")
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
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	var _store = view.get("loader").get("ObjectStore")
	Check(_store != null, "对象仓库已就绪")
	if _store == null:
		Finish()
		return
	var _seenIds := {}
	var _duplicateIds: Array = []
	for _raw in _store.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _type := str(_obj.get("type", ""))
		if _type != "monster" and _type != "npc":
			continue
		var _id := str(_obj.get("id", ""))
		if _seenIds.has(_id):
			_duplicateIds.append(_id)
		else:
			_seenIds[_id] = true
	Check(_duplicateIds.is_empty(), "移动单位 id 无重复（%s）" % str(_duplicateIds))
	var _elites: Array = []
	for _raw in _store.All():
		if _raw is Dictionary and str((_raw as Dictionary).get("teamKind", "")) == "elite":
			_elites.append(_raw as Dictionary)
	# 组配置 battle_count 2~4：每次进图随机抽 2~4 人，数量不写死。
	Check(_elites.size() >= 2 and _elites.size() <= 4, "真实地图刷出敌方英雄（%d）" % _elites.size())
	if _elites.is_empty():
		Finish()
		return
	var _first: Dictionary = _elites[0]
	var _teamId := str(_first.get("teamId", ""))
	Check(_teamId == HERO_TEAM, "精英写入固定队伍 id（%s）" % _teamId)
	var _ledger = view.get("loader").get("teamLedger")
	Check(_ledger != null, "队伍账本已就绪")
	if _ledger == null or _teamId.is_empty():
		Finish()
		return
	var _leaderIds: Array = []
	for _obj in _elites:
		var _id := str(_obj.get("id", ""))
		Check(str(_obj.get("teamKind", "")) == "elite", "%s team_kind=elite" % _id)
		Check(_ledger.TeamOf(_id) == _teamId, "%s 归入同一队" % _id,
			"实际=%s" % _ledger.TeamOf(_id))
		if bool(_obj.get("teamLeader", false)):
			_leaderIds.append(_id)
	Check(_leaderIds.size() == 1, "模板只指定一名队长（%d）" % _leaderIds.size())
	Check(_ledger.MemberCount(_teamId) == _elites.size(), "精英队成员数 = 实际刷出人数",
		"实际=%d elites=%d teams=%s" % [_ledger.MemberCount(_teamId), _elites.size(), str(_ledger.TeamIds())])
	if _leaderIds.size() == 1:
		Check(str(_ledger.Team(_teamId).get("leaderId", "")) == str(_leaderIds[0]),
			"账本队长与模板队长一致（%s）" % str(_leaderIds[0]),
			"实际=%s" % str(_ledger.Team(_teamId).get("leaderId", "")))
	for _obj in _elites:
		var _id := str(_obj.get("id", ""))
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		var _stand := StandNear(_cell)
		Check(_stand.x >= 0, "%s 附近有可站格" % _id)
		if _stand.x < 0:
			continue
		view.get("InputView").call("TeleportHero", _stand)
		await get_tree().create_timer(0.8).timeout
		var _brains = view.get("monster").get("monsterBrains")
		Check(_brains.has(_id), "%s 进入活跃窗后挂上执行器" % _id)
		if _brains.has(_id):
			var _brain = _brains[_id]
			var _enemyId := str(_obj.get("enemyId", ""))
			var _expectedAi := str(DataMgr.Instance.Enemy(_enemyId).get("dailyAi", "")) \
				if DataMgr.IsLive() else ""
			Check(not _expectedAi.is_empty() and str(_brain.get("ai")) == _expectedAi,
				"%s 使用角色表日常 AI（%s）" % [_id, _expectedAi])
			Check(not str(_brain.State()).is_empty(), "%s 已产生 AI 状态（%s）" % [_id, _brain.State()])
	Finish()


func StandNear(cell: Vector2i) -> Vector2i:
	for _radius in range(3, 6):
		for _dy in range(-_radius, _radius + 1):
			for _dx in range(-_radius, _radius + 1):
				if maxi(absi(_dx), absi(_dy)) != _radius:
					continue
				var _spot := cell + Vector2i(_dx, _dy)
				if bool(view.get("monster").call("MonsterCellFree", _spot)):
					return _spot
	return Vector2i(-1, -1)


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("PROBE %s FAIL%s" % [label, "" if detail.is_empty() else ": " + detail])


func Finish() -> void:
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
