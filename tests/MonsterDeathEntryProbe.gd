extends Node

## 死亡入口探针（施工清单第 4 步）：Topics.MONSTER_DIED 主题在，账本 handle_death 全链路。
## 拆件桩完全复刻 WorldView.despawn_object 口径（= 仓库 remove_at），验证：
## 记死 → 拆件 → 仓库信号回流不二次记；重复消息幂等；未知 id 拒；绕过消息直拆也翻死槽。
## 全程内存，不写任何存档文件。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/MonsterDeathEntryProbe.tscn

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const WORLD_STORE := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")
const LEDGER := preload("res://Assets/Scripts/Adventure/WorldMonsterLedger.gd")
const TOPICS := preload("res://Assets/Scripts/Core/events/Topics.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	Check(str(TOPICS.MONSTER_DIED) == "monster.died", "主题常量 MONSTER_DIED = monster.died")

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
	if _monsters.size() != 3:
		Check(false, "生成 3 只怪（实测 %d）" % _monsters.size())
		Finish()
		return

	var _dayHolder := {"day": 4}
	var _store = WORLD_STORE.new()
	_store.LoadFrom(_map.get("objects", []))
	# 拆件桩：和 WorldView.despawn_object（world_spawner.despawn = 仓库 remove_at）同一口径。
	var _despawned: Array = []
	var _ledger = LEDGER.new()
	_ledger.Setup(_store, func() -> int: return int(_dayHolder["day"]),
		func(cell: Vector2i) -> bool:
			var _removed: Dictionary = _store.RemoveAt(cell)
			if _removed.is_empty():
				return false
			_despawned.append(cell)
			return true)

	var _wolf0: Dictionary = _monsters[0]
	var _wolf0Cell := Vector2i(int(_wolf0["x"]), int(_wolf0["y"]))
	var _wolf1: Dictionary = _monsters[1]
	var _bandit: Dictionary = _monsters[2]

	# 1) 死亡消息全链路：记死（死亡天 4）→ 拆件真发生 → 仓库信号回流不二次记。
	var _ok: bool = _ledger.HandleDeath({"id": str(_wolf0["id"]),
		"enemyId": "白泽", "level": int(_wolf0["level"]), "cell": [_wolf0Cell.x, _wolf0Cell.y]})
	Check(_ok, "handle_death 接手白泽死亡")
	var _s0: Dictionary = _ledger.Slot(str(_wolf0["id"]))
	Check(not bool(_s0.get("alive", true)) and int(_s0.get("deathDay", -1)) == 4,
		"槽位翻死 + 死亡天记 4")
	Check(_despawned == [_wolf0Cell], "拆件按出生格执行（despawn_object 口径）")
	Check(_store.At(_wolf0Cell).is_empty(), "物件已从仓库拆掉")
	Check(_ledger.Total() == 3 and _ledger.AliveCount() == 2 and _ledger.DeadCount() == 1,
		"信号回流不二次记（总量 3，存活 2，死亡 1）")

	# 2) 幂等：同一只再发一条死亡消息，拒掉，不二次拆。
	Check(not _ledger.HandleDeath({"id": str(_wolf0["id"])}), "重复死亡消息被拒")
	Check(_despawned.size() == 1, "重复消息不二次拆件")

	# 3) 非法 payload：空 id / 未知 id 都拒。
	Check(not _ledger.HandleDeath({}), "空 payload 拒")
	Check(not _ledger.HandleDeath({"id": "monsterGhost"}), "未知 id 拒")
	Check(_despawned.size() == 1, "非法消息不触发拆件")

	# 4) 绕过消息直拆（未来某条路直接 remove_at）：同步路径翻死槽；之后再发消息幂等拒。
	var _wolf1Cell := Vector2i(int(_wolf1["x"]), int(_wolf1["y"]))
	_store.RemoveAt(_wolf1Cell)
	var _s1: Dictionary = _ledger.Slot(str(_wolf1["id"]))
	Check(not bool(_s1.get("alive", true)) and int(_s1.get("deathDay", -1)) == 4,
		"直拆 → 信号同步翻死槽（死亡天仍 4）")
	Check(not _ledger.HandleDeath({"id": str(_wolf1["id"])}), "已死槽再发死亡消息拒")

	# 5) 第二只走消息：山魈记死 + 拆件；账本剩两条死槽。
	_dayHolder["day"] = 6
	Check(_ledger.HandleDeath({"id": str(_bandit["id"])}), "handle_death 接手山魈死亡")
	var _sb: Dictionary = _ledger.Slot(str(_bandit["id"]))
	Check(not bool(_sb.get("alive", true)) and int(_sb.get("deathDay", -1)) == 6,
		"山魈死亡天记 6（实时天数）")
	Check(_ledger.Total() == 3 and _ledger.AliveCount() == 0 and _ledger.DeadCount() == 3,
		"三只全灭：总量 3 不变（槽位守恒）")

	# 6) 复活链路仍通：补回同 id → 槽复活，再发死亡消息又能接手。
	var _back := {
		"id": str(_wolf0["id"]), "type": "monster",
		"x": int(_wolf0["x"]), "y": int(_wolf0["y"]),
		"enemyId": str(_wolf0["enemyId"]), "level": int(_wolf0["level"]),
		"respawnDays": int(_wolf0["respawnDays"]),
	}
	_store.Add(_back)
	Check(bool((_ledger.Slot(str(_wolf0["id"])) as Dictionary).get("alive", false)),
		"补回 → 槽复活")
	Check(_ledger.HandleDeath({"id": str(_wolf0["id"])}), "复活后再死，消息又能接手")
	Check(int((_ledger.Slot(str(_wolf0["id"])) as Dictionary).get("deathDay", -1)) == 6,
		"二次死亡天更新为 6")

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
