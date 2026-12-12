extends Node

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MODEL := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const WORLD_BATTLE_BRIDGE := preload("res://Assets/Scripts/Adventure/WorldBattleBridge.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return
	var _rows: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://Assets/Config/data/enemies.json"))
	var _teamRow: Dictionary = {}
	if _rows is Array:
		for _raw in _rows:
			if _raw is Dictionary and str((_raw as Dictionary).get("name", "")) == "白泽群":
				_teamRow = _raw
				break
	Check(not _teamRow.is_empty(), "测试队伍存在")
	if _teamRow.is_empty():
		Finish()
		return
	var _selection := str(_teamRow.get("tag", "")).strip_edges()
	if _selection.is_empty():
		_selection = str(_teamRow.get("name", "")).strip_edges()
	var _tiles: Array = []
	for _y in range(16):
		var _row: Array = []
		for _x in range(16):
			_row.append(MODEL.GRASS)
		_tiles.append(_row)
	var _objects: Array = []
	var _rng := RandomNumberGenerator.new()
	_rng.seed = 20261129
	var _def := {
		"id": "grp_team_probe", "fixed": true, "x": 5, "y": 5,
		"elements": [{"kind": "monster", "enemy": _selection, "level": 4}],
	}
	var _ok: bool = GEN.PlaceGroupInstance(_tiles, 16, 16, _objects, {}, {}, {}, {},
		_rng, _def, [], Vector2i(5, 5))
	Check(_ok, "队伍 tag 组能落图")
	Check(_objects.size() == 1, "一队只落一个世界物件（实际 %d）" % _objects.size())
	if _objects.is_empty():
		Finish()
		return
	var _obj: Dictionary = _objects[0]
	Check(str(_obj.get("enemyId", "")) == str(_teamRow.get("leader", "")), "物件身份解析为队长")
	Check(bool(_obj.get("teamLeader", false)), "物件标记为队长")
	Check(not str(_obj.get("teamId", "")).is_empty(), "物件带独立 team_id")
	var _team: Dictionary = _obj.get("team", {})
	Check(str(_team.get("id", "")) == _selection, "物件携带所选队伍 id")
	Check(_team.get("members", []) == _teamRow.get("members", []), "物件携带完整队员配置")
	Check(str(_team.get("mode", "")) == str(_teamRow.get("memberMode", "fixed")), "物件携带队员抽取模式")
	var _bridge := WORLD_BATTLE_BRIDGE.new()
	var _leaderUnit := {"uid": "world:group_team_probe", "enemyId": str(_teamRow.get("leader", "")), "level": 4}
	var _expanded: Array = _bridge.ExpandTeamUnits("groupTeamProbe", _obj, [_leaderUnit])
	Check(_expanded.size() == 1 + (_teamRow.get("members", []) as Array).size(),
		"战斗展开队长与全部队员（实际 %d）" % _expanded.size())
	var _dynamicObj: Dictionary = _obj.duplicate(true)
	_dynamicObj["level"] = 17
	var _dynamicUnits: Array = _bridge.ExpandTeamUnits("groupTeamProbe", _dynamicObj,
		[{"uid": "world:group_team_probe", "enemyId": str(_teamRow.get("leader", "")), "level": 17}])
	var _sameLevel := not _dynamicUnits.is_empty()
	for _unit in _dynamicUnits:
		if int((_unit as Dictionary).get("level", 0)) != 17:
			_sameLevel = false
	Check(_sameLevel, "队员沿用队长动态等级")
	_bridge.free()
	TestDynamicGroupGeneration(_selection)
	Finish()


func TestDynamicGroupGeneration(selection: String) -> void:
	var _options := {
		"width": 64, "height": 64, "players": 1, "seed": 20261129,
		"water": 0.0, "rock": 0.0, "forest": 0.0, "sea": 0.0,
		"contentMode": "random", "monsterBase": 0,
		"dynamicLevelBase": 20,
		"groups": [{
			"id": "grp_dynamic_team_probe", "fixed": true, "x": 10, "y": 10,
			"elements": [{"kind": "monster", "enemy": selection, "level": 4}],
		}],
	}
	var _map: Dictionary = GEN.Generate(_options)
	var _found: Dictionary = {}
	for _raw in _map.get("objects", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("group", "")) == "grp_dynamic_team_probe":
			_found = _raw
			break
	Check(not _found.is_empty(), "动态等级组能生成")
	if not _found.is_empty():
		var _level := int(_found.get("level", 0))
		Check(_level >= 18 and _level <= 22, "组队长按玩家最高等级 ±2（实际 %d）" % _level)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("[GROUP_ENEMY_TEAM] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
