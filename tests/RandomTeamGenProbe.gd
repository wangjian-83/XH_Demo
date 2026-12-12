extends Node

## 随机怪队伍探针（2026-11-29 口径）：公式怪按敌人表队伍生成，
## 世界里每队只落队长一个物件，队员配置随物件带走，战斗时再展开。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _base := {
		"width": 64, "height": 64, "players": 1,
		"water": 0.2, "rock": 0.08, "forest": 0.16, "sea": 0.0,
		"zoneLandCells": 1000, "seed": 12345, "contentMode": "random",
		"monsterBase": 10, "monsterDensity": 1.0,
		"fixedMonsters": [], "monsterRoster": [], "groups": [],
	}
	var _map := Generate(_base)
	var _monsters := Monsters(_map)
	Check(_monsters.size() > 0, "随机档生成了怪物（%d）" % _monsters.size())

	var _teams := Teams(_monsters)
	Check(not _teams.is_empty(), "随机怪带队伍（%d 队）" % _teams.size())

	var _oneObjectOk := true
	var _leaderOk := true
	var _teamCfgOk := true
	for _rawMembers in _teams.values():
		var _members: Array = _rawMembers
		# 一队只落一个世界物件（队长）；队员只在战斗里展开。
		if _members.size() != 1:
			_oneObjectOk = false
		var _member: Dictionary = _members[0]
		if not bool(_member.get("teamLeader", false)):
			_leaderOk = false
		var _teamCfg: Dictionary = _member.get("team", {})
		if _teamCfg.is_empty() or not (_teamCfg.get("members", []) is Array):
			_teamCfgOk = false
	Check(_oneObjectOk, "每队只落一个世界物件")
	Check(_leaderOk, "落点物件标记为队长")
	Check(_teamCfgOk, "物件携带队员配置")

	var _noId := 0
	for _raw in _monsters:
		if str((_raw as Dictionary).get("enemyId", "")).is_empty():
			_noId += 1
	Check(_noId == 0, "所有怪都有 enemy_id（无身份怪 %d）" % _noId)
	Finish()


func Generate(options: Dictionary) -> Dictionary:
	var _job: Variant = GEN.CreateJob(options)
	while not bool(_job.Done):
		_job.Step()
	return _job.Map if _job.Map is Dictionary else {}


func Monsters(map: Dictionary) -> Array:
	var _result: Array = []
	for _raw in map.get("objects", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "monster":
			_result.append(_raw)
	return _result


func Teams(monsters: Array) -> Dictionary:
	var _result: Dictionary = {}
	for _raw in monsters:
		var _monster: Dictionary = _raw
		var _teamId := str(_monster.get("teamId", ""))
		if _teamId.is_empty():
			continue
		if not _result.has(_teamId):
			_result[_teamId] = []
		(_result[_teamId] as Array).append(_monster)
	return _result


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
