extends Node

## 符文探针：真实物品表的雷符（单体）/风符（圆形 AOE）/毒雾符（AOE+中毒）
## 进池，面板数据，按形状结算，扣池与战后扣背包。

const GRID_SCRIPT := preload("res://Assets/Scripts/Battle/core/GridBattle.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	Kernel.Saves.SlotId = "battleRuneProbe"
	Kernel.Saves.Backend = null
	Kernel.Saves.offline = true
	Kernel.Saves.hydrated = true
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	Check(await Kernel.Boot(), "Kernel.boot")
	var _data = Kernel.GetService("data")
	for _id in ["雷符", "风符", "毒雾符"]:
		Check(not _data.Item(_id).is_empty(), "真实物品表有符文：" + _id)
		Check(_data.AddItem(_id, 3).get("ok", false), "符文进真实背包：" + _id)
	var _battle := MakeBattle(_data)
	_battle.CurrentUid = "b1"
	var _pool: Dictionary = _battle.BattleItemsOf("blue")
	Check(int(_pool.get("雷符", 0)) == 3 and int(_pool.get("风符", 0)) == 3
		and int(_pool.get("毒雾符", 0)) == 3, "三种符文进蓝方道具池")
	# 雷符：单体点 —— 只打基点一个。
	var _r1: Dictionary = _battle.ByUid["r1"]
	var _r2: Dictionary = _battle.ByUid["r2"]
	var _r3: Dictionary = _battle.ByUid["r3"]
	var _hp := {"r1": float(_r1.get("hp", 0.0)), "r2": float(_r2.get("hp", 0.0)), "r3": float(_r3.get("hp", 0.0))}
	var _events: Array = _battle.UseItem("雷符", "r1", Vector2i(6, 4))
	Check(not _events.is_empty(), "雷符投掷结算成功")
	Check(float(_r1.get("hp", 0.0)) < _hp["r1"] and is_equal_approx(float(_r2.get("hp", 0.0)), _hp["r2"])
		and is_equal_approx(float(_r3.get("hp", 0.0)), _hp["r3"]), "雷符单体：只命中基点敌人")
	Check(int(_battle.BattleItemsOf("blue").get("雷符", 0)) == 2, "雷符池数 3→2")
	# 风符：圆形半径 2 —— (6,4) 为基点，2 格外的 r2 也命中，3 格外的 r3 不中。
	_battle.actedSet.clear()
	_battle.CurrentUid = "b1"
	_hp = {"r1": float(_r1.get("hp", 0.0)), "r2": float(_r2.get("hp", 0.0)), "r3": float(_r3.get("hp", 0.0))}
	_events = _battle.UseItem("风符", "r1", Vector2i(6, 4))
	Check(not _events.is_empty(), "风符 AOE 结算成功")
	Check(float(_r1.get("hp", 0.0)) < _hp["r1"], "风符命中基点敌人")
	Check(float(_r2.get("hp", 0.0)) < _hp["r2"], "风符半径 2 覆盖 2 格外的敌人")
	Check(is_equal_approx(float(_r3.get("hp", 0.0)), _hp["r3"]), "风符半径 2 不波及 3 格外的敌人")
	# 毒雾符：附加中毒。
	_battle.actedSet.clear()
	_battle.CurrentUid = "b1"
	_events = _battle.UseItem("毒雾符", "r2", Vector2i(6, 4))
	Check(not _events.is_empty(), "毒雾符结算成功")
	var _poisoned := 0
	for _uid in ["r1", "r2", "r3"]:
		var _statuses: Dictionary = _battle.ByUid[_uid].get("statuses", {})
		if _statuses.has("中毒"):
			_poisoned += 1
	Check(_poisoned >= 1, "毒雾符给范围内敌人附加中毒（%d 个）" % _poisoned)
	# 战后扣账：battle_service 按 items_used 从背包扣。
	var _used: Dictionary = _battle.ItemsUsed()
	Check(int(_used.get("雷符", 0)) == 1 and int(_used.get("风符", 0)) == 1
		and int(_used.get("毒雾符", 0)) == 1, "本场使用记录三种符文各 ×1")
	for _id in ["雷符", "风符", "毒雾符"]:
		var _beforeCount: int = _data.CountItem(_id)
		_data.TakeItem(_id, int(_used.get(_id, 0)))
		Check(_data.CountItem(_id) == _beforeCount - int(_used.get(_id, 0)),
			"战后从真实背包扣符文：" + _id)
	Finish()


## 蓝一(4,4)，敌三只：(6,4) 基点 / (8,4) 距基点 2 格 / (9,4) 距基点 3 格。
func MakeBattle(data) -> GridBattle:
	var _items: Dictionary = {}
	var _defs: Dictionary = {}
	for _row in data.Table("items"):
		if not (_row is Dictionary):
			continue
		if not str((_row as Dictionary).get("battleItemType", "")).is_empty() \
				or not ((_row as Dictionary).get("battleUse", {}) as Dictionary).is_empty():
			var _key := str((_row as Dictionary).get("name", ""))
			if not _key.is_empty():
				_defs[_key] = _row
	_defs["雷符"] = data.Item("雷符")
	_defs["风符"] = data.Item("风符")
	_defs["毒雾符"] = data.Item("毒雾符")
	var _statuses: Dictionary = {}
	for _row in data.Table("statuses"):
		if _row is Dictionary:
			_statuses[str((_row as Dictionary).get("tag", (_row as Dictionary).get("name", "")))] = _row
	var _blue := Unit("b1", "蓝一", "blue", Vector2i(4, 4))
	var _r1 := Unit("r1", "敌一", "red", Vector2i(6, 4))
	var _r2 := Unit("r2", "敌二", "red", Vector2i(8, 4))
	var _r3 := Unit("r3", "敌三", "red", Vector2i(9, 4))
	var _battle: GridBattle = GRID_SCRIPT.new()
	_battle.Setup([_blue], [_r1, _r2, _r3], {
		"skills": {}, "statuses": _statuses, "combatRules": {},
		"items": _defs,
		"battleItems": {"雷符": 3, "风符": 3, "毒雾符": 3},
	}, 1)
	_battle.Occupied.clear()
	for _entry in [[_blue, Vector2i(4, 4)], [_r1, Vector2i(6, 4)], [_r2, Vector2i(8, 4)], [_r3, Vector2i(9, 4)]]:
		var _unit: Dictionary = _battle.ByUid[str((_entry[0] as Dictionary)["uid"])]
		_unit["pos"] = _entry[1]
		_battle.Occupy(_unit)
	return _battle


func Unit(uid: String, name: String, side: String, pos: Vector2i) -> Dictionary:
	return {"uid": uid, "name": name, "side": side,
		"maxHp": 400.0, "hp": 400.0, "mp": 0.0, "maxMp": 0.0,
		"atk": 40.0, "def": 0.0, "speed": 10.0, "move": 0,
		"crit": 0.0, "critDamage": 1.5, "dodge": 0.0,
		"skills": [], "statuses": {}, "pos": pos}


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
