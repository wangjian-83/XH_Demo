extends Node

## 槽位账本探针（施工清单第 3 步）：真实生成 → 真实仓库 → 账本登记/同步/拆除。
## 口径：进图登记全量怪；拆怪 = 翻死槽记死亡天，总数不变（总量守恒）；
## 补回同 id = 复活清死亡天，不产生重复槽；record_death 只翻状态不拆物件；
## 非怪物增删不进账；clear 断信号清槽。全程内存，不写任何存档文件。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/MonsterLedgerProbe.tscn

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const WORLD_STORE := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")
const LEDGER := preload("res://Assets/Scripts/Adventure/WorldMonsterLedger.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _opts := {
		"width": 64, "height": 64, "players": 1,
		"water": 0.2, "rock": 0.08, "forest": 0.16, "sea": 0.5,
		"zoneLandCells": GEN.ZONE_LAND_CELLS_DEFAULT,
		"seed": 20261114,
		"contentMode": "fixed",
		"monsterRespawnDays": 7,
		"fixedMonsters": [
			{"enemyId": "白泽", "levelMin": 2, "levelMax": 4,
				"countMin": 2, "countMax": 2, "respawnDays": 3},
			{"enemyId": "妖蛮", "levelMin": 3, "levelMax": 3,
				"countMin": 1, "countMax": 1},
		],
	}
	var _map: Dictionary = GEN.Generate(_opts)
	var _monsters: Array = []
	for _raw in _map.get("objects", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "monster":
			_monsters.append(_raw)
	Check(_monsters.size() == 3, "生成 3 只怪（实测 %d）" % _monsters.size())
	if _monsters.size() != 3:
		Finish()
		return
	var _freeCells := FreeCells(_map, 3)

	# 真实装载口径：仓库 load_from(map.objects 同一引用) → 账本 setup（灌仓库 + 天数 Callable）。
	var _dayHolder := {"day": 3}
	var _store = WORLD_STORE.new()
	_store.LoadFrom(_map.get("objects", []))
	var _ledger = LEDGER.new()
	_ledger.Setup(_store, func() -> int: return int(_dayHolder["day"]))
	Check(_ledger.Total() == 3, "账本登记全量 3 条（实测 %d）" % _ledger.Total())
	Check(_ledger.AliveCount() == 3, "初始全部存活")
	var _wolf0: Dictionary = _monsters[0]
	var _slot0: Dictionary = _ledger.Slot(str(_wolf0["id"]))
	Check(not _slot0.is_empty()
		and str(_slot0.get("enemyId", "")) == "白泽"
		and Vector2i(_slot0["cell"]) == Vector2i(int(_wolf0["x"]), int(_wolf0["y"]))
		and int(_slot0.get("respawnDays", -1)) == int(_wolf0.get("respawnDays", -1)),
		"槽位字段与物件一致（敌人/出生格/有效频率）")

	# 拆怪走仓库：活槽翻死槽，记当天，总数不变（总量守恒）。
	var _removed: Dictionary = _store.RemoveAt(Vector2i(int(_wolf0["x"]), int(_wolf0["y"])))
	Check(not _removed.is_empty(), "仓库拆掉一只怪")
	var _s0: Dictionary = _ledger.Slot(str(_wolf0["id"]))
	Check(not bool(_s0.get("alive", true)) and int(_s0.get("deathDay", -1)) == 3,
		"拆怪 → 死槽 + 死亡天 3")
	Check(_ledger.Total() == 3 and _ledger.AliveCount() == 2 and _ledger.DeadCount() == 1,
		"总数 3，存活 2，死亡 1（总量守恒）")

	# record_death：只翻状态不拆物件；天数变了记新天；重复记被拒。
	var _bandit: Dictionary = _monsters[2]
	var _banditId := str(_bandit["id"])
	_dayHolder["day"] = 5
	Check(_ledger.RecordDeath(_banditId), "record_death 记山魈死亡")
	var _sb: Dictionary = _ledger.Slot(_banditId)
	Check(not bool(_sb.get("alive", true)) and int(_sb.get("deathDay", -1)) == 5,
		"死亡天记 5（取实时天数）")
	Check(not _ledger.RecordDeath(_banditId), "重复记死亡被拒（幂等）")
	Check(not _store.At(Vector2i(int(_bandit["x"]), int(_bandit["y"]))).is_empty(),
		"record_death 不拆物件（物件还在仓库）")

	# 补回：同 id 回出生格 → 死槽复活，清死亡天，不产生重复槽。
	var _respawnObj := {
		"id": str(_wolf0["id"]),
		"type": "monster",
		"x": int(_wolf0["x"]), "y": int(_wolf0["y"]),
		"enemyId": str(_wolf0["enemyId"]),
		"level": int(_wolf0["level"]),
		"respawnDays": int(_wolf0["respawnDays"]),
	}
	Check(_store.Add(_respawnObj), "补刷回出生格（仓库收下）")
	var _s0b: Dictionary = _ledger.Slot(str(_wolf0["id"]))
	Check(bool(_s0b.get("alive", false)) and int(_s0b.get("deathDay", -1)) == -1,
		"补回 → 槽复活，死亡天清掉")
	Check(_ledger.Total() == 3, "补回不产生重复槽（总数仍 3）")

	# 没登记过的怪新加：仓库自动补 id，账本补新活槽（未来刷怪入口）。
	var _stranger := {"type": "monster", "x": _freeCells[1].x, "y": _freeCells[1].y,
		"enemyId": "无面剑主", "level": 9, "respawnDays": 1}
	Check(_store.Add(_stranger), "新怪进仓库（仓库自动补 id）")
	Check(_ledger.Total() == 4 and _ledger.AliveCount() == 3,
		"未知怪补新槽（总数 4，存活 3）")
	Check(not _ledger.Slot(str(_stranger["id"])).is_empty(), "新槽按仓库补的 id 登记")

	# 非怪物增删不进账。
	var _chest := {"type": "chest", "x": _freeCells[2].x, "y": _freeCells[2].y}
	_store.Add(_chest)
	_store.RemoveAt(_freeCells[2])
	Check(_ledger.Total() == 4, "宝箱增删不影响账本（仍 4）")

	# clear：断信号清槽；之后仓库增删不再进账（账本已随世界出图）。
	_ledger.Clear()
	Check(_ledger.Total() == 0, "clear 清空槽位")
	var _after := {"type": "monster", "x": _freeCells[0].x, "y": _freeCells[0].y,
		"enemyId": "白泽", "level": 1}
	_store.Add(_after)
	_store.RemoveAt(_freeCells[0])
	Check(_ledger.Total() == 0, "clear 后仓库增删不再进账（信号已断）")

	Finish()


## 挑 N 个图上没被物件占的格（仓库只查占用不查地形，探针够用）。
func FreeCells(map: Dictionary, need: int) -> Array:
	var _used := {}
	for _raw in map.get("objects", []):
		if _raw is Dictionary:
			_used[Vector2i(int((_raw as Dictionary).get("x", -1)), int((_raw as Dictionary).get("y", -1)))] = true
	var _out: Array = []
	var _w := int(map.get("width", 64))
	var _h := int(map.get("height", 64))
	for _y in range(_h):
		for _x in range(_w):
			if not _used.has(Vector2i(_x, _y)):
				_out.append(Vector2i(_x, _y))
				if _out.size() >= need:
					return _out
	return _out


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
