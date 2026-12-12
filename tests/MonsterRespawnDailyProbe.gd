extends Node

## 日切补刷探针（施工清单第 5 步）：respawn_due(day) 全链路。
## 补刷桩完全复刻 spawn_object → spawner.spawn 口径（边界拒收/占格拒收/显式 id 落库/data 键抄写），
## 拆件桩复刻 despawn_object（= 仓库 remove_at）。验证：
## 到期口径（今天-死亡天>=频率）、整批同刷、同 id 回场不重复槽、出生格被占找最近空格、
## 半径内全满顺延、频率 0 永不补、名字/等级/频率原样带回、死亡拆件按当前格。
## 全程内存，不写任何存档文件。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/MonsterRespawnDailyProbe.tscn

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const WORLD_STORE := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")
const LEDGER := preload("res://Assets/Scripts/Adventure/WorldMonsterLedger.gd")

const MAP_W := 64
const MAP_H := 64

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _opts := {
		"width": MAP_W, "height": MAP_H, "players": 1,
		"water": 0.2, "rock": 0.08, "forest": 0.16, "sea": 0.5,
		"zoneLandCells": GEN.ZONE_LAND_CELLS_DEFAULT,
		"seed": 20261114,
		"contentMode": "fixed",
		"monsterRespawnDays": 7,
		"fixedMonsters": [
			{"enemyId": "白泽", "levelMin": 3, "levelMax": 3,
				"countMin": 2, "countMax": 2, "respawnDays": 2},
			{"enemyId": "妖蛮", "levelMin": 3, "levelMax": 3,
				"countMin": 1, "countMax": 1},
		],
	}
	var _map: Dictionary = GEN.Generate(_opts)
	var _monsters: Array = []
	for _raw in _map.get("objects", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "monster":
			_monsters.append(_raw)
	if _monsters.size() != 3:
		Check(false, "生成 3 只怪（实测 %d）" % _monsters.size())
		Finish()
		return
	var _wolfA: Dictionary = _monsters[0]
	var _wolfB: Dictionary = _monsters[1]
	var _bandit: Dictionary = _monsters[2]

	var _dayHolder := {"day": 3}
	var _store = WORLD_STORE.new()
	_store.LoadFrom(_map.get("objects", []))
	var _ledger = LEDGER.new()
	# 拆件桩 = despawn_object 口径（仓库 remove_at）；补刷桩 = spawn_object + spawner.spawn 口径。
	_ledger.Setup(_store, func() -> int: return int(_dayHolder["day"]),
		func(cell: Vector2i) -> bool:
			return not _store.RemoveAt(cell).is_empty(),
		func(cell: Vector2i, data: Dictionary) -> bool:
			if cell.x < 0 or cell.y < 0 or cell.x >= MAP_W or cell.y >= MAP_H:
				return false
			if _store.Has(cell):
				return false
			var _wanted := str(data.get("id", ""))
			var _obj := {
				"id": _wanted if not _wanted.is_empty() else _store.MakeId("monster"),
				"type": "monster",
				"x": cell.x, "y": cell.y,
			}
			for _key in data.keys():
				var _k := str(_key)
				if _k == "x" or _k == "y" or _k == "id" or _k == "type":
					continue
				_obj[_k] = data[_k]
			return _store.Add(_obj))

	var _idA := str(_wolfA["id"])
	var _idB := str(_wolfB["id"])
	var _idBandit := str(_bandit["id"])
	var _cellA := Vector2i(int(_wolfA["x"]), int(_wolfA["y"]))
	var _cellB := Vector2i(int(_wolfB["x"]), int(_wolfB["y"]))
	var _cellBandit := Vector2i(int(_bandit["x"]), int(_bandit["y"]))

	# T1 基本节奏：第 3 天杀两只狼（频率 2），第 4 天差 1 天不补，第 5 天整批补回原格原样。
	_dayHolder["day"] = 3
	Check(_ledger.HandleDeath({"id": _idA}), "杀白泽 A（第 3 天）")
	Check(_ledger.HandleDeath({"id": _idB}), "杀白泽 B（第 3 天）")
	Check(_ledger.RespawnDue(4) == 0, "第 4 天：差 1 天不到期，不补")
	Check(_ledger.AliveCount() == 1 and _ledger.DeadCount() == 2, "仍 2 条死槽")
	Check(_ledger.RespawnDue(5) == 2, "第 5 天：到期的整批补回 2 只")
	var _backA: Dictionary = _store.At(_cellA)
	var _backB: Dictionary = _store.At(_cellB)
	Check(str(_backA.get("id", "")) == _idA and str(_backB.get("id", "")) == _idB,
		"同 id 回场（槽位复用，不产生重复槽）")
	Check(str(_backA.get("enemyId", "")) == "白泽"
		and int(_backA.get("level", 0)) == int(_wolfA["level"])
		and str(_backA.get("name", "")) == str(_wolfA["name"])
		and int(_backA.get("respawnDays", -1)) == 2,
		"敌人/等级/名字/频率原样带回")
	Check(_ledger.Total() == 3 and _ledger.AliveCount() == 3,
		"补回后总量仍 3、全部存活")

	# T2 单只：第 5 天杀 A，第 6 天差 1 天不补，第 7 天补回出生格。
	_dayHolder["day"] = 5
	Check(_ledger.HandleDeath({"id": _idA}), "杀 A（第 5 天）")
	Check(_ledger.RespawnDue(6) == 0, "第 6 天不补")
	Check(_ledger.RespawnDue(7) == 1, "第 7 天补回 A")
	Check(not _store.At(_cellA).is_empty(), "A 回到出生格")

	# T3 默认频率：第 8 天杀山魈（跟模板默认 7），第 15 天（差 7）到期补回。
	_dayHolder["day"] = 8
	Check(_ledger.HandleDeath({"id": _idBandit}), "杀山魈（第 8 天）")
	Check(_ledger.RespawnDue(10) == 0, "山魈第 10 天差 5 天不补")
	Check(_ledger.RespawnDue(15) == 1, "山魈第 15 天差 7 天到期补回")
	Check(not _store.At(_cellBandit).is_empty(), "山魈回出生格")

	# T5 顺延（A、山魈都活着，唯一死槽是 B）：第 17 天杀 B，半径 8 内全部塞满，
	# 第 19 天不补；空出一格后第 20 天补到那一格。
	_dayHolder["day"] = 17
	Check(_ledger.HandleDeath({"id": _idB}), "杀 B（第 17 天）")
	# 出生格本身（距离 0）不在环里，补刷首选它——先把宝箱压上去。
	Check(_store.Add({"type": "chest", "x": _cellB.x, "y": _cellB.y}), "宝箱压住 B 的出生格")
	# 腾挪目标：B 的第一个「界内且空闲」的邻格。
	var _freed := Vector2i(-9, -9)
	for _n: Vector2i in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
			Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
		var _nb := _cellB + _n
		if _nb.x >= 0 and _nb.y >= 0 and _nb.x < MAP_W and _nb.y < MAP_H and not _store.Has(_nb):
			_freed = _nb
			break
	Check(_freed.x >= 0, "找到界内空闲邻格作腾挪目标")
	var _filled := 0
	for _r in range(1, 9):
		for _dy in range(-_r, _r + 1):
			for _dx in range(-_r, _r + 1):
				if maxi(absi(_dx), absi(_dy)) != _r:
					continue
				var _c := _cellB + Vector2i(_dx, _dy)
				if _c.x < 0 or _c.y < 0 or _c.x >= MAP_W or _c.y >= MAP_H:
					continue
				if _store.Has(_c):
					continue
				if _store.Add({"type": "chest", "x": _c.x, "y": _c.y}):
					_filled += 1
	Check(_filled > 100, "半径 8 内塞满宝箱（%d 格，含腾挪格）" % _filled)
	Check(_ledger.RespawnDue(19) == 0, "全满 → 顺延，第 19 天不补")
	Check(not bool((_ledger.Slot(_idB) as Dictionary).get("alive", true)), "B 保持死槽")
	_store.RemoveAt(_freed)
	Check(_ledger.RespawnDue(20) == 1, "空出一格后第 20 天补回")
	var _sb: Dictionary = _ledger.Slot(_idB)
	Check(Vector2i(_sb["atCell"]) == _freed, "补到刚空出的那一格")
	Check(Vector2i(_sb["cell"]) == _cellB, "槽位出生格字段永不变")

	# T4 出生格被占（A）：第 21 天杀 A，宝箱占住出生格，第 23 天找最近空格落；
	# 在新落点再死一次时，拆件按当前格来。
	_dayHolder["day"] = 21
	Check(_ledger.HandleDeath({"id": _idA}), "杀 A（第 21 天）")
	Check(_store.Add({"type": "chest", "x": _cellA.x, "y": _cellA.y}), "宝箱占住 A 的出生格")
	Check(_ledger.RespawnDue(23) == 1, "第 23 天到期，找最近空格补回")
	var _back2: Dictionary = _store.At(_cellA)
	Check(str(_back2.get("type", "")) == "chest", "出生格仍是宝箱（没被覆盖）")
	var _sA: Dictionary = _ledger.Slot(_idA)
	var _placed: Vector2i = _sA.get("atCell", Vector2i(-9, -9))
	var _dist := maxi(absi(_placed.x - _cellA.x), absi(_placed.y - _cellA.y))
	Check(_dist >= 1 and _dist <= 8 and _placed != _cellA
		and not _store.At(_placed).is_empty()
		and str((_store.At(_placed) as Dictionary).get("id", "")) == _idA,
		"落在半径 8 内的最近空格（实际落点 %s）" % _placed)
	Check(Vector2i(_sA["cell"]) == _cellA, "槽位出生格字段永不变")
	_dayHolder["day"] = 23
	Check(_ledger.HandleDeath({"id": _idA}), "A 在新落点再死一次")
	Check(_store.At(_placed).is_empty(), "死亡拆件拆的是当前格物件")
	# 第 25 天把 A 补回来收尾，别让它的到期日撞进 T6 的计数断言。
	Check(_ledger.RespawnDue(25) == 1, "第 25 天补回 A（场景收尾）")

	# T6 频率 0 = 不补；频率 1 隔天回、名字原样带回。
	var _free := FreeCells(_map, 2)
	var _stayDead := {"type": "monster", "x": _free[0].x, "y": _free[0].y,
		"enemyId": "无面剑主", "level": 9, "respawnDays": 0, "name": "不补怪"}
	var _quick := {"type": "monster", "x": _free[1].x, "y": _free[1].y,
		"enemyId": "妖姬", "level": 5, "respawnDays": 1, "name": "特训官"}
	_store.Add(_stayDead)
	_store.Add(_quick)
	Check(_ledger.Total() == 5, "两只新怪进账（总量 5）")
	_dayHolder["day"] = 40
	Check(_ledger.HandleDeath({"id": str(_stayDead["id"])}), "杀不补怪（第 40 天）")
	Check(_ledger.HandleDeath({"id": str(_quick["id"])}), "杀特训官（第 40 天）")
	Check(_ledger.RespawnDue(40) == 0, "同天不补（差 0 天 < 1）")
	Check(_ledger.RespawnDue(41) == 1, "第 41 天：频率 1 的补回，频率 0 的不动")
	Check(_store.At(_free[0]).is_empty(), "频率 0 = 永不补")
	Check(str((_store.At(_free[1]) as Dictionary).get("name", "")) == "特训官",
		"补回的怪名字原样带回（特训官）")

	Finish()


## 图上没被物件占的格。
func FreeCells(map: Dictionary, need: int) -> Array:
	var _used := {}
	for _raw in map.get("objects", []):
		if _raw is Dictionary:
			_used[Vector2i(int((_raw as Dictionary).get("x", -1)), int((_raw as Dictionary).get("y", -1)))] = true
	var _out: Array = []
	for _y in range(MAP_H):
		for _x in range(MAP_W):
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
