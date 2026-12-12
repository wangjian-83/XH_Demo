extends Node

## 数据贯通探针（施工清单第 2 步）：模板默认刷新频率 + 清单行/组怪行覆盖 → 每只怪物对象 respawn_days。
## 口径：行覆盖 >0 用覆盖；否则模板默认；0/缺省 = 不补（对象上 respawn_days = 0）。
## 只在内存里生成，不写任何存档文件。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/MonsterRespawnPlumbProbe.tscn

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MAP_DOC := preload("res://Assets/Scripts/Adventure/MapDocument.gd")
@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _base := {
		"width": 64, "height": 64, "players": 1,
		"water": 0.2, "rock": 0.08, "forest": 0.16, "sea": 0.5,
		"zoneLandCells": GEN.ZONE_LAND_CELLS_DEFAULT,
		"seed": 20261103,
	}

	# 1) 固定档：行覆盖 3 生效；无覆盖行跟模板默认 7；每只怪都带 respawn_days 键。
	var _fixedOpts := _base.duplicate()
	_fixedOpts["contentMode"] = "fixed"
	_fixedOpts["monsterRespawnDays"] = 7
	_fixedOpts["fixedMonsters"] = [
		{"enemyId": "白泽", "levelMin": 2, "levelMax": 4,
			"countMin": 2, "countMax": 2, "respawnDays": 3},
		{"enemyId": "妖蛮", "levelMin": 3, "levelMax": 3,
			"countMin": 1, "countMax": 1},
	]
	var _fixedGenerated: Dictionary = GEN.Generate(_fixedOpts)
	var _fixedMonsters := Monsters(_fixedGenerated)
	Check(_fixedMonsters.size() == 3, "固定档 3 只都在（实测 %d）" % _fixedMonsters.size())
	var _fixedProblems := MonsterSpotProblems(_fixedGenerated)
	Check(_fixedProblems.is_empty(),
		"固定档怪落点干净（%s）" % str(_fixedProblems).substr(0, 160))
	Check(RespawnOf(_fixedMonsters, "白泽") == [3, 3],
		"必刷行覆盖 respawn_days=3（白泽两只）")
	Check(RespawnOf(_fixedMonsters, "妖蛮") == [7],
		"必刷行无覆盖 → 模板默认 7（山魈）")
	Check(AllHaveKey(_fixedMonsters), "固定档每只怪都带 respawn_days 键")

	# 2) 部分随机档：允许清单行覆盖 5 / 跟默认 4（密度 1，清单非空不出公式怪）。
	var _partialOpts := _base.duplicate()
	_partialOpts["contentMode"] = "partial"
	_partialOpts["monsterRespawnDays"] = 4
	_partialOpts["monsterDensity"] = 1.0
	_partialOpts["monsterRoster"] = [
		{"enemyId": "麒麟", "levelMin": 3, "levelMax": 6,
			"countMin": 2, "countMax": 2, "respawnDays": 5},
		{"enemyId": "无面剑主", "levelMin": 7, "levelMax": 7,
			"countMin": 1, "countMax": 1},
	]
	var _partialMonsters := Monsters(GEN.Generate(_partialOpts))
	Check(_partialMonsters.size() == 3, "部分随机档清单 3 只（实测 %d）" % _partialMonsters.size())
	Check(RespawnOf(_partialMonsters, "麒麟") == [5, 5],
		"允许行覆盖 respawn_days=5（麒麟两只）")
	Check(RespawnOf(_partialMonsters, "无面剑主") == [4],
		"允许行无覆盖 → 模板默认 4（无面剑主）")

	# 3) 随机档：公式怪全部带模板默认 9，敌人 id 来自真实敌人表。
	var _randomOpts := _base.duplicate()
	_randomOpts["contentMode"] = "random"
	_randomOpts["monsterRespawnDays"] = 9
	_randomOpts["monsterDensity"] = 2.0
	var _randomGenerated: Dictionary = GEN.Generate(_randomOpts)
	var _randomMonsters := Monsters(_randomGenerated)
	Check(_randomMonsters.size() > 0, "随机档有怪（%d）" % _randomMonsters.size())
	var _randomProblems := MonsterSpotProblems(_randomGenerated)
	Check(_randomProblems.is_empty(),
		"随机档怪落点干净（%s）" % str(_randomProblems).substr(0, 160))
	Check(AllRespawn(_randomMonsters, 9), "公式怪全部 = 模板默认 9")
	Check(AllHaveEnemy(_randomMonsters), "公式怪 enemy_id 来自敌人表")

	# 3b) 单区基数：0 = 不出公式怪；同种子上调基数 → 怪变多（公式第二项可调）。
	var _zeroOpts := _base.duplicate()
	_zeroOpts["contentMode"] = "random"
	_zeroOpts["monsterDensity"] = 1.0
	_zeroOpts["monsterBase"] = 0
	var _zeroMonsters := Monsters(GEN.Generate(_zeroOpts))
	Check(_zeroMonsters.is_empty(), "单区基数 0 → 不出公式怪（实测 %d）" % _zeroMonsters.size())
	var _fewOpts := _base.duplicate()
	_fewOpts["contentMode"] = "random"
	_fewOpts["monsterDensity"] = 1.0
	_fewOpts["monsterBase"] = 2
	var _few := Monsters(GEN.Generate(_fewOpts)).size()
	var _manyOpts := _base.duplicate()
	_manyOpts["contentMode"] = "random"
	_manyOpts["monsterDensity"] = 1.0
	_manyOpts["monsterBase"] = 6
	var _many := Monsters(GEN.Generate(_manyOpts)).size()
	Check(_few > 0 and _many > _few, "基数 2→6 怪变多（%d → %d）" % [_few, _many])

	# 4) 旧模板：没有 monster_respawn_days 键 → 全部 0 = 不补，不报错。
	var _legacyOpts := _base.duplicate()
	_legacyOpts["contentMode"] = "fixed"
	_legacyOpts["fixedMonsters"] = [
		{"enemyId": "白泽", "levelMin": 2, "levelMax": 2,
			"countMin": 1, "countMax": 1},
	]
	var _legacyMonsters := Monsters(GEN.Generate(_legacyOpts))
	Check(_legacyMonsters.size() == 1 and int((_legacyMonsters[0] as Dictionary).get("respawnDays", -1)) == 0,
		"旧模板无键 → respawn_days=0（不补）")

	# 5) 组怪：元素覆盖 2 生效；无覆盖元素跟模板默认 7。
	var _groupOpts := _base.duplicate()
	_groupOpts["contentMode"] = "random"
	_groupOpts["monsterRespawnDays"] = 7
	_groupOpts["groups"] = [{
		"id": "grp_respawn_probe", "fixed": true, "x": 30, "y": 30,
		"elements": [
			{"kind": "monster", "enemy": "白泽", "level": 3, "respawnDays": 2},
			{"kind": "monster", "enemy": "无面剑主", "level": 4},
		],
	}]
	var _groupMap: Dictionary = GEN.Generate(_groupOpts)
	var _groupMonsters := GroupMonsters(_groupMap)
	Check(_groupMonsters.size() == 2, "组怪落 2 只（实测 %d）" % _groupMonsters.size())
	Check(RespawnOf(_groupMonsters, "白泽") == [2], "组怪元素覆盖 respawn_days=2（白泽）")
	Check(RespawnOf(_groupMonsters, "无面剑主") == [7], "组怪元素无覆盖 → 模板默认 7（妖蛮）")

	# 6) document 层：归一化保留行覆盖；options() 下传模板默认；非法值按 0。
	var _fixedRows: Array = MAP_DOC.NormalizeFixed([
		{"enemyId": "白泽", "levelMin": 1, "levelMax": 2,
			"countMin": 1, "countMax": 1, "respawnDays": 3},
		{"enemyId": "妖蛮", "levelMin": 1, "levelMax": 2,
			"countMin": 1, "countMax": 1},
	])
	Check(_fixedRows.size() == 2
		and int((_fixedRows[0] as Dictionary).get("respawnDays", -1)) == 3
		and int((_fixedRows[1] as Dictionary).get("respawnDays", -1)) == 0,
		"normalize_fixed 保留行覆盖、缺省补 0")
	var _rosterRows: Array = MAP_DOC.NormalizeRoster([
		{"enemyId": "麒麟", "levelMin": 1, "levelMax": 2,
			"countMin": 1, "countMax": 1, "respawnDays": 6},
	])
	Check(_rosterRows.size() == 1
		and int((_rosterRows[0] as Dictionary).get("respawnDays", -1)) == 6,
		"normalize_roster 保留行覆盖")
	Check(int(MAP_DOC.NormalizeRespawnDays(-5)) == 0
		and int(MAP_DOC.NormalizeRespawnDays("3")) == 0
		and int(MAP_DOC.NormalizeRespawnDays(2.7)) == 2,
		"normalize_respawn_days：负数/字符串按 0，浮点取整")
	Check(int(MAP_DOC.NormalizeBattleRounds(-1)) == 0
		and int(MAP_DOC.NormalizeBattleRounds("5")) == 0
		and int(MAP_DOC.NormalizeBattleRounds(3.9)) == 3,
		"normalize_battle_rounds：负数/字符串按 0（不限），浮点取整")
	Check(int(MAP_DOC.NormalizeBase(-3)) == 0
		and int(MAP_DOC.NormalizeBase("2")) == 2
		and int(MAP_DOC.NormalizeBase(4)) == 4
		and int(MAP_DOC.NormalizeBase(2.8)) == 2,
		"normalize_base：负数按 0、非法按 2、浮点取整")
	var _doc: RefCounted = MAP_DOC.new()
	_doc.Map = {"width": 64, "height": 64, "monsterRespawnDays": 6, "monsterBase": 7,
		"monsterBattleRounds": 4}
	# 走 _load_map 的同一行归一（map 键 → 字段），再验 options() 下传。
	_doc.MonsterRespawnDays = MAP_DOC.NormalizeRespawnDays(_doc.Map.get("monsterRespawnDays", 0))
	_doc.MonsterBase = MAP_DOC.NormalizeBase(_doc.Map.get("monsterBase", 2))
	_doc.MonsterBattleRounds = MAP_DOC.NormalizeBattleRounds(_doc.Map.get("monsterBattleRounds", 0))
	var _opts: Dictionary = _doc.Options()
	Check(int(_opts.get("monsterRespawnDays", -1)) == 6, "options() 下传 monster_respawn_days")
	Check(int(_opts.get("monsterBase", -1)) == 7, "options() 下传 monster_base")
	Check(int(_opts.get("monsterBattleRounds", -1)) == 4, "options() 下传 monster_battle_rounds")
	var _oldDoc: RefCounted = MAP_DOC.new()
	_oldDoc.Map = {"width": 64, "height": 64}
	var _oldOpts: Dictionary = _oldDoc.Options()
	Check(int(_oldOpts.get("monsterRespawnDays", -1)) == 0, "旧模板 options() 缺键 = 0（不补）")
	Check(int(_oldOpts.get("monsterBase", -1)) == 2, "旧模板 options() 缺键 = 基数 2")
	Check(int(_oldOpts.get("monsterBattleRounds", -1)) == 0, "旧模板 options() 缺键 = 回合不限")

	Finish()


func Monsters(map: Dictionary) -> Array:
	var _result: Array = []
	for _raw in map.get("objects", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "monster":
			_result.append(_raw)
	return _result


## 怪落点干净审计（2026-11-14 他要求）：不压物件锚点、不在山石立绘足迹上、
## 不在森林树格上、两怪不同格。返回问题清单（空 = 干净）。
func MonsterSpotProblems(map: Dictionary) -> Array:
	var _problems: Array = []
	var _anchors: Dictionary = {}
	var _art: Dictionary = {}
	for _raw in map.get("objects", []):
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _objType := str(_obj.get("type", ""))
		if _objType == "monster":
			continue
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		_anchors[_cell] = true
		if _objType == "mountain" or _objType == "rock":
			var _variant := str(_obj.get("variant", "big" if _objType == "mountain" else "one"))
			for _rawOff in GEN.MassFootprintOf(_objType, _variant):
				_art[_cell + (_rawOff as Vector2i)] = true
	var _monsterCells: Dictionary = {}
	for _raw in map.get("objects", []):
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "monster":
			continue
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _monsterCells.has(_cell):
			_problems.append("两怪同格@%s" % str(_cell))
		_monsterCells[_cell] = true
		if _anchors.has(_cell):
			_problems.append("压物件@%s" % str(_cell))
		if _art.has(_cell):
			_problems.append("压山石立绘@%s" % str(_cell))
		if WORLD_LOGIC.ForestTreeHash(map, _cell) >= 0:
			_problems.append("压树@%s" % str(_cell))
	return _problems


func GroupMonsters(map: Dictionary) -> Array:
	var _result: Array = []
	for _raw in Monsters(map):
		var _obj: Dictionary = _raw
		if not str(_obj.get("group", "")).is_empty():
			_result.append(_obj)
	return _result


## 按敌人 id 收集 respawn_days（排序后比对，免受落位顺序影响）。
func RespawnOf(list: Array, enemyId: String) -> Array:
	var _out: Array = []
	for _raw in list:
		var _obj: Dictionary = _raw
		if str(_obj.get("enemyId", "")) == enemyId:
			_out.append(int(_obj.get("respawnDays", -1)))
	_out.sort()
	return _out


func AllHaveKey(list: Array) -> bool:
	for _raw in list:
		if not (_raw as Dictionary).has("respawnDays"):
			return false
	return true


func AllRespawn(list: Array, expected: int) -> bool:
	for _raw in list:
		if int((_raw as Dictionary).get("respawnDays", -1)) != expected:
			return false
	return true


func AllHaveEnemy(list: Array) -> bool:
	for _raw in list:
		if str((_raw as Dictionary).get("enemyId", "")).is_empty():
			return false
	return true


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
