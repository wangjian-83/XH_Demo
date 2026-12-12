extends Node

## 怪物队伍随机人数探针：组配置出战下限/上限，生成时在候选怪物成员中随机抽取。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MODEL := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _world: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://Assets/Resources/MapData/world.json"))
	var _testGroup: Dictionary = {}
	if _world is Dictionary:
		for _raw in (_world as Dictionary).get("groups", []):
			if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == "grp_enemy_hero_01":
				_testGroup = _raw
				break
	var _candidateCount := 0
	for _raw in _testGroup.get("elements", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) == "monster":
			_candidateCount += 1
	Check(_candidateCount == 4 and int(_testGroup.get("battleCountMin", 0)) == 2
		and int(_testGroup.get("battleCountMax", 0)) == 4, "地图Editor已保存4候选、2~4出战")
	var _counts := {}
	for _seed in range(1, 21):
		var _rng := RandomNumberGenerator.new()
		_rng.seed = _seed
		var _tiles: Array = []
		for _y in range(32):
			var _row: Array = []
			for _x in range(32):
				_row.append(MODEL.GRASS)
			_tiles.append(_row)
		var _objects: Array = []
		var _elements: Array = []
		for _i in range(4):
			_elements.append({"kind": "monster", "enemy": "白泽", "level": 3,
				"teamId": "randomParty", "teamKind": "enemy"})
		var _def := {"id": "grp_random_party", "fixed": true, "x": 5, "y": 5,
			"battleCountMin": 2, "battleCountMax": 4, "elements": _elements}
		var _ok: bool = GEN.PlaceGroupInstance(_tiles, 32, 32, _objects, {}, {}, {}, {},
			_rng, _def, [], Vector2i(5, 5))
		Check(_ok, "随机队伍组可落图（种子 %d）" % _seed)
		var _count := 0
		for _obj in _objects:
			if _obj is Dictionary and str((_obj as Dictionary).get("teamId", "")) == "randomParty":
				_count += 1
		Check(_count >= 2 and _count <= 4, "种子 %d 出战人数 %d 在 2~4" % [_seed, _count])
		_counts[_count] = int(_counts.get(_count, 0)) + 1
	Check(_counts.size() > 1, "多 seed 下实际人数不固定")
	Finish()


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
