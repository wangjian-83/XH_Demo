extends Node

## 九宫格探针（施工清单第 6 步）：32 格块归属 + 3×3 活跃窗口径。
## 期望集合全部由探针按「格坐标 >> 5 + 切比雪夫距离 ≤ 1」独立复算比对，不走被测代码。
## 覆盖：登记归属、挪格重挂、死亡出索引、补回复活回索引、跨块排除、clear 清索引。
## 用 128 宽图（64 宽只有两块，测不出"隔一块被排除"）。全程内存，不写任何存档文件。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/MonsterBlockWindowProbe.tscn

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const WORLD_STORE := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")
const LEDGER := preload("res://Assets/Scripts/Adventure/WorldMonsterLedger.gd")

const MAP_W := 128
const MAP_H := 128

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

	var _dayHolder := {"day": 3}
	var _store = WORLD_STORE.new()
	_store.LoadFrom(_map.get("objects", []))
	var _ledger = LEDGER.new()
	_ledger.Setup(_store, func() -> int: return int(_dayHolder["day"]),
		func(_cell: Vector2i) -> bool:
			return not _store.RemoveAt(_cell).is_empty(),
		func(_cell: Vector2i, data: Dictionary) -> bool:
			if _cell.x < 0 or _cell.y < 0 or _cell.x >= MAP_W or _cell.y >= MAP_H:
				return false
			if _store.Has(_cell):
				return false
			var _wanted := str(data.get("id", ""))
			var _obj := {
				"id": _wanted if not _wanted.is_empty() else _store.MakeId("monster"),
				"type": "monster",
				"x": _cell.x, "y": _cell.y,
			}
			for _key in data.keys():
				var _k := str(_key)
				if _k == "x" or _k == "y" or _k == "id" or _k == "type":
					continue
				_obj[_k] = data[_k]
			return _store.Add(_obj))

	# 边界标本：块 (0,0) 与块 (1,1) 的交界两侧各一只，再放一只隔一块的（块 (2,0)）。
	var _edgeA := {"type": "monster", "x": 31, "y": 31, "enemyId": "无面剑主",
		"level": 5, "respawnDays": 1, "name": "界东"}
	var _edgeB := {"type": "monster", "x": 32, "y": 32, "enemyId": "妖姬",
		"level": 5, "respawnDays": 1, "name": "界西"}
	var _farTwo := {"type": "monster", "x": 70, "y": 10, "enemyId": "无面剑主",
		"level": 5, "respawnDays": 1, "name": "隔块怪"}
	_store.Add(_edgeA)
	_store.Add(_edgeB)
	_store.Add(_farTwo)

	# 1) 块归属：每只怪的块 = 格坐标 >> 5（独立复算）。
	var _allOk := true
	for _raw in _store.All():
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "monster":
			continue
		var _cell := Vector2i(int(_obj["x"]), int(_obj["y"]))
		var _want := Vector2i(_cell.x >> 5, _cell.y >> 5)
		if _ledger.BlockOf(str(_obj["id"])) != _want:
			_allOk = false
	Check(_allOk, "六只怪块归属全部正确（32 格一块）")

	# 2) 窗口口径：多个中心点（各怪所在格、块界两侧、图角）与独立复算的期望集合逐一比对。
	var _centers: Array = [Vector2i(5, 5), Vector2i(31, 31), Vector2i(32, 32), Vector2i(70, 10),
		Vector2i(0, 0), Vector2i(127, 127), Vector2i(63, 63), Vector2i(64, 64)]
	for _rawCell in _centers:
		var _center: Vector2i = _rawCell
		var _got: Array = _ledger.ActiveWindowIds(_center)
		_got.sort()
		var _want: Array = ExpectWindow(_store, _center)
		Check(_got == _want, "窗口口径 中心=%s（实测 %d 只 / 期望 %d 只）"
			% [_center, _got.size(), _want.size()])

	# 3) 挪格重挂：把山魈挪到远块，旧块不再有它，窗口跟着变。
	var _bandit: Dictionary = _monsters[2]
	var _banditCell := Vector2i(int(_bandit["x"]), int(_bandit["y"]))
	var _farCell := FarFreeCell(_store, _banditCell)
	Check(_farCell.x >= 0 and (_farCell.x >> 5) != (_banditCell.x >> 5),
		"找到跨块的空格（%s → %s）" % [_banditCell, _farCell])
	var _movedOk: bool = _store.MoveNpc(_store.At(_banditCell), _banditCell, _farCell)
	Check(_movedOk, "挪格走仓库 move 信号")
	Check(_ledger.BlockOf(str(_bandit["id"])) == Vector2i(_farCell.x >> 5, _farCell.y >> 5),
		"挪格后块归属重挂")
	var _gotFar: Array = _ledger.ActiveWindowIds(_farCell)
	_gotFar.sort()
	Check(_gotFar.has(str(_bandit["id"])), "新块窗口里有它")
	var _gotOld: Array = _ledger.ActiveWindowIds(_banditCell)
	_gotOld.sort()
	Check(not _gotOld.has(str(_bandit["id"])), "旧块窗口里没它了")

	# 4) 死亡出索引：记死 + 拆件后，块索引与窗口都不再有它。
	Check(_ledger.HandleDeath({"id": str(_edgeA["id"])}), "杀界东怪")
	Check(_ledger.BlockOf(str(_edgeA["id"])) == Vector2i(-99, -99), "死槽不在索引（-99 哨兵）")
	var _gotAfterDeath: Array = _ledger.ActiveWindowIds(Vector2i(31, 31))
	_gotAfterDeath.sort()
	var _wantAfterDeath: Array = ExpectWindow(_store, Vector2i(31, 31))
	Check(_gotAfterDeath == _wantAfterDeath, "死亡后窗口与期望一致（仓库已没有它）")

	# 5) 补回复活回索引：同 id 回原格，归属与窗口恢复。
	Check(_store.Add({"id": str(_edgeA["id"]), "type": "monster", "x": 31, "y": 31,
		"enemyId": "无面剑主", "level": 5, "respawnDays": 1, "name": "界东"}),
		"同 id 回场")
	Check(_ledger.BlockOf(str(_edgeA["id"])) == Vector2i(0, 0), "复活回索引（块 0,0）")
	var _gotRevive: Array = _ledger.ActiveWindowIds(Vector2i(31, 31))
	_gotRevive.sort()
	Check(_gotRevive == ExpectWindow(_store, Vector2i(31, 31)), "复活后窗口与期望一致")

	# 6) clear 清索引。
	_ledger.Clear()
	Check(_ledger.ActiveWindowIds(Vector2i(64, 64)).is_empty(), "clear 后窗口恒空")

	Finish()


## 独立复算：中心格所在块 ± 1 的 3×3 窗内、仓库里现存的存活怪 id。
func ExpectWindow(store, centerCell: Vector2i) -> Array:
	var _center := Vector2i(centerCell.x >> 5, centerCell.y >> 5)
	var _out: Array = []
	for _raw in store.All():
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "monster":
			continue
		var _block := Vector2i(int(_obj["x"]) >> 5, int(_obj["y"]) >> 5)
		if maxi(absi(_block.x - _center.x), absi(_block.y - _center.y)) <= 1:
			_out.append(str(_obj["id"]))
	_out.sort()
	return _out


## 找一个与 from 不同块、没被占的格（挪格测试用）。
func FarFreeCell(store, from: Vector2i) -> Vector2i:
	var _fromBlock := Vector2i(from.x >> 5, from.y >> 5)
	for _y in range(0, MAP_H, 7):
		for _x in range(0, MAP_W, 7):
			var _c := Vector2i(_x, _y)
			if _c != from and Vector2i(_x >> 5, _y >> 5) != _fromBlock and not store.Has(_c):
				return _c
	return Vector2i(-1, -1)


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
