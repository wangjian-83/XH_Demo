extends SceneTree

## 验证：读旧存档时，写死成「守卫」的存量怪会被按 enemy_id 重取名。
## 只测取名字这一步（不建 Node），跑法：
##   godot --headless -s tests/MonsterNameMigrateProbe.gd

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const WORLD := "res://Assets/Resources/MapData/world.json"

var fails: Array[String] = []


func Check(ok: bool, msg: String) -> void:
	if ok:
		print("  OK   ", msg)
	else:
		fails.append(msg)
		print("  FAIL ", msg)


func _initialize() -> void:
	if not FileAccess.file_exists(WORLD):
		print("找不到 ", WORLD)
		quit(1)
		return
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(WORLD))
	Check(_parsed is Dictionary, "world.json 可解析")
	var _map: Dictionary = _parsed
	var _enemies: Array = GEN.LoadEnemies()

	# 复刻 WorldView 读档那段的纠正逻辑（同一函数 Gen.EnemyName）。
	var _monsters: Array = []
	for _raw in _map.get("objects", []):
		var _o: Dictionary = _raw
		if str(_o.get("type", "")) == "monster":
			_monsters.append(_o)
	print("world.json 怪物 ", _monsters.size(), " 只")

	var _beforeGuard := 0
	var _fixWrong: Array[String] = []
	var _nameSet := {}
	for _raw in _monsters:
		var _o: Dictionary = _raw
		var _eid := str(_o.get("enemyId", ""))
		var _old := str(_o.get("name", ""))
		if _old == "守卫":
			_beforeGuard += 1
		var _addr := GEN.EnemyName(_enemies, _eid)
		_nameSet[_addr] = true
		if _addr == "怪物" or _addr.is_empty():
			_fixWrong.append("%s -> %s（表里没这身份？）" % [_eid, _addr])
		_o["name"] = _addr
	print("纠正前叫「守卫」的：", _beforeGuard, " 只")
	print("纠正后出现过的名字：", _nameSet.keys())

	var _afterGuard := 0
	for _raw in _monsters:
		if str((_raw as Dictionary).get("name", "")) == "守卫":
			_afterGuard += 1
	Check(_beforeGuard == _monsters.size(), "存量全是旧名「守卫」（%d/%d）" % [_beforeGuard, _monsters.size()])
	Check(_afterGuard == 0, "纠正后不再有「守卫」")
	Check(_fixWrong.is_empty(), "每只都查到了真名%s" % ("" if _fixWrong.is_empty() else "；例 " + str(_fixWrong.slice(0, 3))))
	Check(_nameSet.size() >= 2, "出现多个不同真名（%d 种），不是一律同名" % _nameSet.size())
	Check(not _nameSet.has("怪物"), "没有落到兜底统称")

	print("")
	if fails.is_empty():
		print("全部通过")
		quit(0)
	else:
		print("失败 %d 项：" % fails.size())
		for _f in fails:
			print("  - ", _f)
		quit(1)
