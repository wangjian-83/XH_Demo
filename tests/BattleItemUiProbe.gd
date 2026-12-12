extends Node

## 战斗物品界面探针：侧栏可列出背包战斗物品，点击攻击物后点亮合法目标格。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/BattleItemUiProbe.tscn

const GRID_SCRIPT := preload("res://Assets/Scripts/Battle/core/GridBattle.gd")
const TACTICS_SCENE := preload("res://Assets/Resources/UI/Battle/TacticsView.tscn")

const ITEMS := {
	"potion": {"tag": "potion", "name": "治疗药", "battleUse": {"target": "ally", "heal": 20}},
	"throwSword": {"tag": "throwSword", "name": "投掷剑", "category": "equipment",
		"stats": {"atk": 10}, "battleUse": {"action": "throwWeapon", "target": "enemy", "range": 3}},
}

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _battle := MakeBattle()
	Check(_battle.has_method("ItemDef"), "战斗核心提供物品定义查询")
	Check(_battle.has_method("ItemTargetCells"), "战斗核心提供物品合法目标格")
	if _battle.has_method("ItemTargetCells"):
		var _cells: Dictionary = _battle.ItemTargetCells(_battle.ByUid["b1"], "throwSword")
		Check(_cells.has(Vector2i(6, 4)) and not _cells.has(Vector2i(9, 4)),
			"投掷只点亮射程内释放格")

	var _view = TACTICS_SCENE.instantiate()
	add_child(_view)
	await get_tree().process_frame
	_view.set("runtime", _battle)
	_view.set("busy", false)
	_view.set("finished", false)
	_view.set("panelUnitUid", "b1")
	Check(_view.has_method("BattleItemEntries"), "战斗界面提供独立面板物品数据")
	Check(_view.call("BattleItemEntries").size() == 2, "独立面板数据包含药品和投掷物")
	Check(_view.has_method("StartItemTargeting"), "战斗侧栏提供物品选目标")
	if _view.has_method("StartItemTargeting"):
		_view.StartItemTargeting("throwSword")
		Check(str(_view.get("phase")) == "itemTarget", "点击投掷进入物品选目标")
		Check(_view.board.TargetCells.has(Vector2i(6, 4)), "物品选目标点亮敌方格")
		var _footprints: Array = _view.board.TargetFootprints
		Check(not _footprints.is_empty() and _footprints[0] is Dictionary,
			"物品目标占地使用字典结构")
		Check(_view.board.IsTargetUid("r1"), "物品目标可按 uid 识别")
	_view.queue_free()
	Finish()


func MakeBattle() -> GridBattle:
	var _blue := {
		"uid": "b1", "name": "蓝一", "side": "blue", "maxHp": 100.0, "hp": 100.0,
		"mp": 0.0, "maxMp": 0.0, "atk": 20.0, "speed": 10.0, "move": 1, "skills": [],
	}
	var _ally := {
		"uid": "b2", "name": "蓝二", "side": "blue", "maxHp": 100.0, "hp": 50.0,
		"mp": 0.0, "maxMp": 0.0, "atk": 10.0, "speed": 9.0, "move": 1, "skills": [],
	}
	var _foe := {
		"uid": "r1", "name": "红一", "side": "red", "maxHp": 100.0, "hp": 100.0,
		"mp": 0.0, "maxMp": 0.0, "atk": 10.0, "speed": 8.0, "move": 1, "skills": [],
	}
	var _battle: GridBattle = GRID_SCRIPT.new()
	_battle.Setup([_blue, _ally], [_foe], {"skills": {}, "statuses": {}, "combatRules": {},
		"items": ITEMS, "battleItems": {"potion": 1, "throwSword": 1}}, 1)
	_battle.Occupied.clear()
	_battle.ByUid["b1"]["pos"] = Vector2i(5, 4)
	_battle.Occupy(_battle.ByUid["b1"])
	_battle.ByUid["b2"]["pos"] = Vector2i(5, 3)
	_battle.Occupy(_battle.ByUid["b2"])
	_battle.ByUid["r1"]["pos"] = Vector2i(6, 4)
	_battle.Occupy(_battle.ByUid["r1"])
	_battle.CurrentUid = "b1"
	return _battle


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
