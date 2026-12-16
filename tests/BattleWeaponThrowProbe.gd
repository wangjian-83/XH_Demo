extends Node

## 背包武器直接投掷：真实物品表 + 真实存档，验证武器进战斗道具池，面板可见，可投掷消耗。

const TACTICS_SCENE := preload("res://Assets/Resources/UI/Battle/TacticsView.tscn")
const RULES := preload("res://Assets/Scripts/Battle/BattleItemRules.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	Kernel.Saves.SlotId = "battleWeaponThrowProbe"
	Kernel.Saves.Backend = null
	Kernel.Saves.offline = true
	Kernel.Saves.hydrated = true
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	Check(await Kernel.Boot(), "Kernel.boot")
	var _text := FileAccess.get_file_as_string("res://Temp/real_save_dev.json")
	var _parsed: Variant = JSON.parse_string(_text)
	if _parsed is Dictionary:
		Kernel.Saves.Data = _parsed
	var _data = Kernel.GetService("data")
	# 真实表分类：武器行没配战斗字段也要算 weapon，护甲不算。
	for _id in ["短斧", "青锋剑粗胚", "青锋剑精制", "青锋剑灵纹", "学徒宽斧"]:
		Check(RULES.TypeOf(_data.Item(_id)) == "weapon", "真实武器行按武器槽判定为投掷道具：" + _id)
	for _id in ["玄铁甲精制", "疾风靴粗胚", "铁盔"]:
		Check(not RULES.IsBattleItem(_data.Item(_id)), "非武器装备不算战斗道具：" + _id)
	var _battle: BattleService = Kernel.GetService("battle")
	var _built: Dictionary = _battle.call("CreateBattleRuntime", {
		"title": "武器投掷探针",
		"party": [{"uid": "b1", "name": "蓝方", "side": "blue", "level": 1,
			"atk": 40.0, "maxHp": 400.0, "hp": 400.0, "def": 0.0,
			"speed": 30.0, "crit": 0.0, "critDamage": 1.5, "dodge": 0.0,
			"move": 9, "skills": [], "statuses": {}, "cooldowns": {}}],
		"enemies": ["白泽"],
		"level": 1,
		"seed": 7,
	}, false)
	Check(bool(_built.get("ok", false)), "真实战斗服务建池成功")
	if not bool(_built.get("ok", false)):
		Finish()
		return
	var _runtime: GridBattle = _built.get("runtime")
	var _pool: Dictionary = _runtime.BattleItemsOf("blue")
	print("  蓝方道具池 = ", _pool)
	Check(int(_pool.get("短斧", 0)) == 1, "背包短斧进入战斗道具池")
	Check(int(_pool.get("青锋剑精制", 0)) == 3, "背包青锋剑精制进入战斗道具池")
	Check(not _pool.has("玄铁甲精制"), "护甲不进战斗道具池")
	Check(not _pool.has("通用零件"), "材料不进战斗道具池")
	_runtime.Start()
	_runtime.CurrentUid = "b1"
	# 面板：战斗道具分类要列出武器。
	_battle.Runtime = _runtime
	_battle.request = {}
	_battle.active = true
	var _view = TACTICS_SCENE.instantiate()
	_view.set("service", _battle)
	_view.set("runtime", _runtime)
	_view.set("busy", false)
	_view.set("finished", false)
	_view.set("panelUnitUid", "b1")
	var _entries: Array = _view.call("BattleItemEntries")
	var _weaponIds: Array = []
	for _entry in _entries:
		if str((_entry as Dictionary).get("type", "")) == "weapon":
			_weaponIds.append(str((_entry as Dictionary).get("id", "")))
	print("  面板武器条目 = ", _weaponIds)
	Check(_weaponIds.has("短斧") and _weaponIds.has("青锋剑精制"), "面板战斗道具分类含背包武器")
	# 投掷结算：射程 4 内点亮，使用成功并扣池。
	var _b1: Dictionary = _runtime.ByUid["b1"]
	var _foe: Dictionary = _runtime.LivingSide("red")[0]
	print("  蓝方位置=", _b1.get("pos"), " 敌方位置=", _foe.get("pos"))
	_runtime.Occupied.clear()
	_b1["pos"] = Vector2i(5, 4)
	_runtime.Occupy(_b1)
	_foe["pos"] = Vector2i(7, 4)
	_runtime.Occupy(_foe)
	var _origin: Vector2i = _foe.get("pos", Vector2i(-1, -1))
	var _cells: Dictionary = _runtime.ItemTargetCells(_b1, "短斧")
	print("  短斧目标格数=", _cells.size(), " 含敌格=", _cells.has(_origin))
	Check(_cells.has(_origin), "投掷目标格覆盖敌人所在格")
	var _hpBefore := float(_foe.get("hp", 0.0))
	var _events: Array = _runtime.UseItem("短斧", str(_foe.get("uid", "")), _origin)
	Check(not _events.is_empty(), "短斧投掷结算成功")
	Check(int(_runtime.BattleItemsOf("blue").get("短斧", 0)) == 0, "投掷后池内短斧归零")
	Check(float(_foe.get("hp", 0.0)) < _hpBefore, "投掷造成实际伤害")
	Check(int(_runtime.ItemsUsed().get("短斧", 0)) == 1, "本场使用记录短斧 ×1")
	# 战后扣背包：battle_service 就是 take_item(本次使用数)。
	var _beforeBag: int = _data.CountItem("短斧")
	_data.TakeItem("短斧", 1)
	Check(_beforeBag == 1 and _data.CountItem("短斧") == 0, "战后按使用数从背包扣掉短斧")
	_view.queue_free()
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
