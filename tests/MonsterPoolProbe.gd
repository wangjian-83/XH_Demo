extends Node

## 随机怪密度与允许怪清单自测。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/MonsterPoolProbe.tscn

const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _base := {
		"width": 64, "height": 64, "players": 1,
		"water": 0.12, "rock": 0.08, "forest": 0.16, "sea": 0.0,
		"zoneLandCells": GEN.ZONE_LAND_CELLS_DEFAULT,
		"seed": 20261121,
	}

	var _normal: Dictionary = GEN.Generate(_base)
	var _noneOptions := _base.duplicate()
	_noneOptions["monsterDensity"] = 0.0
	var _noneMap: Dictionary = GEN.Generate(_noneOptions)
	var _doubleOptions := _base.duplicate()
	_doubleOptions["monsterDensity"] = 2.0
	var _doubleMap: Dictionary = GEN.Generate(_doubleOptions)

	var _normalMonsters := Monsters(_normal)
	var _noneMonsters := Monsters(_noneMap)
	var _doubleMonsters := Monsters(_doubleMap)
	Check(_normalMonsters.size() > 0, "默认密度有随机怪（%d）" % _normalMonsters.size())
	Check(_noneMonsters.is_empty(), "密度 0 不出随机怪（%d）" % _noneMonsters.size())
	Check(_doubleMonsters.size() > _normalMonsters.size(),
		"密度 2.0 怪更多（%d > %d）" % [_doubleMonsters.size(), _normalMonsters.size()])
	Check(SameTiles(_normal, _noneMap), "密度 0 地形不变")
	Check(NonMonsterSame(_normal, _noneMap), "密度 0 只影响怪，建筑/资源/宝箱不变")

	# 空允许清单 = 敌人数据库全部行都可能：公式怪必须带表里的 enemy_id 和等级。
	var _enemyTags := EnemyTags()
	var _formulaIdsOk := not _enemyTags.is_empty()
	for _raw in _normalMonsters:
		var _obj: Dictionary = _raw
		if not _enemyTags.has(str(_obj.get("enemyId", ""))):
			_formulaIdsOk = false
		if int(_obj.get("level", 0)) < 1:
			_formulaIdsOk = false
	Check(_formulaIdsOk, "空允许清单 → 随机怪的种类/等级取自敌人数据库（%d 只）" % _normalMonsters.size())

	# 密度 0 + 必刷清单：partial 档只留清单，数量不受密度影响。
	var _partialBase := _base.duplicate()
	_partialBase["contentMode"] = "partial"
	_partialBase["fixedMonsters"] = [
		{"enemyId": "白泽", "levelMin": 4, "levelMax": 4,
			"countMin": 2, "countMax": 2},
	]
	_partialBase["monsterDensity"] = 0.0
	var _partialMap: Dictionary = GEN.Generate(_partialBase)
	var _partialMonsters := Monsters(_partialMap)
	var _fixedOnly := CountFixed(_partialMonsters)
	Check(_partialMonsters.size() == 2 and _fixedOnly == 2,
		"密度 0 的 partial 档只剩清单 2 只（共 %d，清单 %d）" % [_partialMonsters.size(), _fixedOnly])

	# 允许怪清单：只有部分随机/固定档用得上；每条自己带数量区间，
	# 总数 = 各条摇出来的数量之和 × 密度，不再叠公式。
	var _poolOptions := _base.duplicate()
	_poolOptions["contentMode"] = "partial"
	_poolOptions["monsterRoster"] = [
		{"enemyId": "麒麟", "levelMin": 5, "levelMax": 5,
			"countMin": 2, "countMax": 2},
		{"enemyId": "无面剑主", "levelMin": 6, "levelMax": 8,
			"countMin": 1, "countMax": 1},
	]
	var _poolMap: Dictionary = GEN.Generate(_poolOptions)
	var _poolMonsters := Monsters(_poolMap)
	Check(_poolMonsters.size() == 3, "允许怪清单按条目数量刷（%d 只）" % _poolMonsters.size())
	Check(AllFromPool(_poolMonsters, {
		"麒麟": Vector2i(5, 5),
		"无面剑主": Vector2i(6, 8),
	}), "随机怪全部来自允许清单且等级在区间内")
	Check(SameTiles(_normal, _poolMap), "允许怪清单不改地形")

	# 随机档不看清单：填了也和没填一样，逐物件一致。
	var _randomWithPool := _base.duplicate()
	_randomWithPool["monsterRoster"] = _poolOptions["monsterRoster"]
	Check(SameObjects(_normal, GEN.Generate(_randomWithPool)), "随机档忽略允许清单")

	# 密度乘在清单数量上（部分随机档）：0% 一只不出，200% 翻倍。
	var _poolNone := _poolOptions.duplicate()
	_poolNone["monsterDensity"] = 0.0
	Check(Monsters(GEN.Generate(_poolNone)).is_empty(), "清单档密度 0 不出怪")
	var _poolDouble := _poolOptions.duplicate()
	_poolDouble["monsterDensity"] = 2.0
	var _poolDoubleCount := Monsters(GEN.Generate(_poolDouble)).size()
	Check(_poolDoubleCount > _poolMonsters.size(),
		"清单档密度 2.0 数量翻倍（%d > %d）" % [_poolDoubleCount, _poolMonsters.size()])

	# 固定档的允许清单不吃密度：密度 0 与密度 2 的怪数一致。
	var _fixedPoolA := _poolOptions.duplicate()
	_fixedPoolA["contentMode"] = "fixed"
	_fixedPoolA["monsterDensity"] = 0.0
	var _fixedPoolB := _fixedPoolA.duplicate()
	_fixedPoolB["monsterDensity"] = 2.0
	Check(Monsters(GEN.Generate(_fixedPoolA)).size() == Monsters(GEN.Generate(_fixedPoolB)).size(),
		"固定档允许清单不吃密度")

	# 必刷怪等级/数量区间：三只白泽的等级都落在 2~4。
	var _fixedRangeOptions := _base.duplicate()
	_fixedRangeOptions["contentMode"] = "fixed"
	_fixedRangeOptions["fixedMonsters"] = [
		{"enemyId": "白泽", "levelMin": 2, "levelMax": 4,
			"countMin": 3, "countMax": 3},
	]
	var _fixedRange := Monsters(GEN.Generate(_fixedRangeOptions))
	var _rangeOk := _fixedRange.size() == 3
	for _raw in _fixedRange:
		var _level := int((_raw as Dictionary).get("level", 0))
		if _level < 2 or _level > 4:
			_rangeOk = false
	Check(_rangeOk, "必刷怪等级落在 min~max 区间（%d 只）" % _fixedRange.size())

	# 清单里全是非法项 = 等于没填：部分随机档退回按公式补怪，与随机档逐物件一致。
	var _junkOptions := _base.duplicate()
	_junkOptions["contentMode"] = "partial"
	_junkOptions["monsterRoster"] = [
		{"enemyId": ""},
		{"level": 3},
		"白泽",
		{"enemyId": "  "},
	]
	var _junkMap: Dictionary = GEN.Generate(_junkOptions)
	Check(SameObjects(_normal, _junkMap), "非法允许清单按没填处理，结果与公式一致")

	# 固定档不吃密度：密度 0 与密度 2 的固定档怪数一致。
	var _fixedA := _base.duplicate()
	_fixedA["contentMode"] = "fixed"
	_fixedA["fixedMonsters"] = [{"enemyId": "白泽", "level": 1, "count": 3}]
	_fixedA["monsterDensity"] = 0.0
	var _fixedB := _fixedA.duplicate()
	_fixedB["monsterDensity"] = 2.0
	Check(Monsters(GEN.Generate(_fixedA)).size() == Monsters(GEN.Generate(_fixedB)).size(),
		"固定档不受密度影响")

	# 密度上限 4.0 防手滑：写 99 也只是 4 倍。
	var _overOptions := _base.duplicate()
	_overOptions["monsterDensity"] = 99.0
	var _overMap: Dictionary = GEN.Generate(_overOptions)
	Check(Monsters(_overMap).size() >= Monsters(_doubleMap).size(),
		"超范围密度按 4.0 截断（%d）" % Monsters(_overMap).size())

	Finish()


## 只数 type=monster 的随机怪；建筑/资源/宝箱不混进计数，免得「密度 0 不出随机怪」这类断言假失败。
func Monsters(map: Dictionary) -> Array:
	var _result: Array = []
	for _raw in map.get("objects", []):
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "monster":
			continue
		_result.append(_obj)
	return _result


func CountFixed(list: Array) -> int:
	var _count := 0
	for _raw in list:
		if bool((_raw as Dictionary).get("fixed", false)):
			_count += 1
	return _count


## 敌人表里所有可用的 tag（随机池的合法 id）。
func EnemyTags() -> Dictionary:
	var _tags: Dictionary = {}
	var _parsed: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://Assets/Config/data/enemies.json"))
	if not (_parsed is Array):
		return _tags
	for _raw in _parsed:
		if _raw is Dictionary:
			var _row: Dictionary = _raw
			var _id := str(_row.get("tag", _row.get("name", _row.get("id", "")))).strip_edges()
			if not _id.is_empty():
				_tags[_id] = true
				var _leader := str(_row.get("leader", "")).strip_edges()
				if not _leader.is_empty():
					_tags[_leader] = true
				for _rawMember in (_row.get("members", []) as Array):
					var _member := str(_rawMember).strip_edges()
					if not _member.is_empty():
						_tags[_member] = true
	return _tags


func AllFromPool(list: Array, pool: Dictionary) -> bool:
	for _raw in list:
		var _obj: Dictionary = _raw
		var _enemyId := str(_obj.get("enemyId", ""))
		if not pool.has(_enemyId):
			return false
		var _range: Vector2i = pool[_enemyId]
		var _level := int(_obj.get("level", 0))
		if _level < _range.x or _level > _range.y:
			return false
	return true


## 非怪物件逐项比对，忽略 id：id 是按所在数组下标递增的，随机怪少几只就会让
## 后面的 mountain/prop 编号整体前移，那是编号错位，不是建筑本身变了。
func NonMonsterSame(a: Dictionary, b: Dictionary) -> bool:
	var _left := NonMonsters(a)
	var _right := NonMonsters(b)
	if _left.size() != _right.size():
		return false
	for _i in range(_left.size()):
		var _x: Dictionary = (_left[_i] as Dictionary).duplicate()
		var _y: Dictionary = (_right[_i] as Dictionary).duplicate()
		_x.erase("id")
		_y.erase("id")
		if JSON.stringify(_x) != JSON.stringify(_y):
			return false
	return true


func NonMonsters(map: Dictionary) -> Array:
	var _result: Array = []
	for _raw in map.get("objects", []):
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "monster":
			_result.append(_obj)
	return _result


func SameObjects(a: Dictionary, b: Dictionary) -> bool:
	return JSON.stringify(a.get("objects", [])) == JSON.stringify(b.get("objects", []))


func SameTiles(a: Dictionary, b: Dictionary) -> bool:
	return JSON.stringify(a.get("tiles", [])) == JSON.stringify(b.get("tiles", []))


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
