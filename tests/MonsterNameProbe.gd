extends SceneTree

## 验证：怪的名字由 enemy_id 决定，不再写死"守卫"。
## 跑法：godot --headless -s tests/MonsterNameProbe.gd

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")

var fails: Array[String] = []


func Check(ok: bool, msg: String) -> void:
	if ok:
		print("  OK   ", msg)
	else:
		fails.append(msg)
		print("  FAIL ", msg)


func _initialize() -> void:
	var _enemies := GEN.LoadEnemies()
	print("敌人表 ", _enemies.size(), " 行")
	var _nameById := {}
	for _raw in _enemies:
		var _row: Dictionary = _raw
		var _id := str(_row.get("tag", _row.get("id", "")))
		_nameById[_id] = str(_row.get("name", ""))
	print("身份->名字 ", _nameById)

	# 1) 生成一张图，逐只看它的 name 是否等于 enemy_id 对应的真名。
	var _map: Dictionary = GEN.Generate({})
	var _objs: Array = _map.get("objects", [])
	var _monsters: Array = []
	for _raw in _objs:
		var _o: Dictionary = _raw
		if str(_o.get("type", "")) == "monster":
			_monsters.append(_o)
	print("怪物 ", _monsters.size(), " 只")

	var _seen := {}
	var _wrong: Array[String] = []
	for _raw in _monsters:
		var _o: Dictionary = _raw
		var _eid := str(_o.get("enemyId", ""))
		var _got := str(_o.get("name", ""))
		_seen[_eid] = int(_seen.get(_eid, 0)) + 1
		if _eid.is_empty():
			continue
		var _want := str(_nameById.get(_eid, ""))
		if not _want.is_empty() and _got != _want:
			_wrong.append("%s 应=%s 实=%s" % [_eid, _want, _got])
	Check(_wrong.is_empty(), "每只怪的 name 都等于 enemy_id 的真名%s" % ("" if _wrong.is_empty() else "；错例 " + str(_wrong.slice(0, 3))))
	Check(not _seen.is_empty(), "刷出的怪带 enemy_id（种类数 %d）" % _seen.size())

	var _guards := 0
	for _raw in _monsters:
		if str((_raw as Dictionary).get("name", "")) == "守卫":
			_guards += 1
	Check(_guards == 0, "图上不再出现旧名「守卫」（实测 %d 只）" % _guards)

	# 2) 悬停/遭遇共用的显示名：怪物按自己的 name 出，死物仍按类型表出。
	var _sample: Dictionary = _monsters[0] if not _monsters.is_empty() else {}
	if not _sample.is_empty():
		var _shown := GEN.ObjectName(_sample)
		Check(_shown == str(_sample.get("name", "")), "object_name(怪)=%s" % _shown)
	Check(GEN.ObjectName({"type": "mountain"}) == "山脉", "object_name(山) 仍走类型表")
	Check(GEN.ObjectName({"type": "chest"}) == "宝箱", "object_name(宝箱) 仍走类型表")

	# 3) 敌人表为空时的兜底：不能是全空，也不能崩。
	var _job := preload("res://Assets/Scripts/Adventure/MapGenJob.gd").new()
	print("兜底名(空 enemy_id) = ", _job.EnemyName(""))
	Check(_job.EnemyName("") == "怪物", "空 enemy_id 落到类型统称「怪物」")
	Check(_job.EnemyName("noSuchEnemy") == "怪物", "未知 enemy_id 落到类型统称「怪物」")
	Check(_job.EnemyName("妖姬") == "妖姬", "boss_warlock -> 妖姬")

	# 4) 固定档：必刷清单这条路名字也要跟身份走。
	var _fixedMap: Dictionary = GEN.Generate({
		"contentMode": "fixed",
		"monsterBase": 3,
		"fixedMonsters": [
			{"enemyId": "妖姬", "levelMin": 2, "levelMax": 3, "countMin": 2, "countMax": 2},
			{"enemyId": "白泽", "levelMin": 1, "levelMax": 2, "countMin": 2, "countMax": 2},
		],
	})
	CheckMonsterNames(_fixedMap, _nameById, "固定档")

	# 5) 允许清单档（部分随机）：清单出怪同样按身份取名。
	var _rosterMap: Dictionary = GEN.Generate({
		"contentMode": "fixed",
		"monsterBase": 3,
		"monsterRoster": [
			{"enemyId": "无面剑主", "levelMin": 3, "levelMax": 4, "countMin": 2, "countMax": 2},
			{"enemyId": "麒麟", "levelMin": 1, "levelMax": 2, "countMin": 2, "countMax": 2},
		],
	})
	CheckMonsterNames(_rosterMap, _nameById, "名单档")

	print("")
	if fails.is_empty():
		print("全部通过")
		quit(0)
	else:
		print("失败 %d 项：" % fails.size())
		for _f in fails:
			print("  - ", _f)
		quit(1)


## 一张图里所有怪：name 必须等于 enemy_id 对应真名，且不出现旧名。
func CheckMonsterNames(mapData: Dictionary, nameById: Dictionary, tag: String) -> void:
	var _monsters: Array = []
	for _raw in mapData.get("objects", []):
		var _o: Dictionary = _raw
		if str(_o.get("type", "")) == "monster":
			_monsters.append(_o)
	var _wrong: Array[String] = []
	var _legacy := 0
	for _raw in _monsters:
		var _o: Dictionary = _raw
		var _eid := str(_o.get("enemyId", ""))
		var _got := str(_o.get("name", ""))
		if _got == "守卫":
			_legacy += 1
		var _want := str(nameById.get(_eid, ""))
		if _eid.is_empty() or _want.is_empty():
			_wrong.append("%s 缺 enemy_id 或表里没名字" % str(_o.get("id", "")))
		elif _got != _want:
			_wrong.append("%s 应=%s 实=%s" % [_eid, _want, _got])
	Check(not _monsters.is_empty(), "%s 刷出了怪（%d 只）" % [tag, _monsters.size()])
	Check(_wrong.is_empty() and _legacy == 0, "%s 名字全部跟身份走%s" % [tag, "" if _wrong.is_empty() else "；" + str(_wrong.slice(0, 3))])

