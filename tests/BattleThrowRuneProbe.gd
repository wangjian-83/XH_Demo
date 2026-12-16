extends Node

## 战斗投掷与灵符探针：消耗背包武器/符文，造成攻击，受射程限制，消耗一次行动。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/BattleThrowRuneProbe.tscn

const GRID_SCRIPT := preload("res://Assets/Scripts/Battle/core/GridBattle.gd")

const SKILLS := {
	"tHit": {
		"id": "tHit", "name": "撞击", "category": "basic", "targetSide": "enemy",
		"shape": "point", "gridRange": 1, "power": 1.0, "flat": 0.0, "cooldown": 0,
		"tags": ["attack"], "effects": [{"type": "damage", "ratio": 1.0, "flat": 0}],
	},
}

const ITEMS := {
	"throwSword": {
		"tag": "throwSword", "name": "投掷剑", "category": "equipment",
		"stats": {"atk": 25},
		"battleUse": {"action": "throwWeapon", "target": "enemy", "range": 4, "damageRatio": 1.0},
	},
	"runeFire": {
		"tag": "runeFire", "name": "火符文", "category": "consumable",
		"battleUse": {"action": "rune", "target": "enemy", "range": 4,
			"damageRatio": 1.5, "damageFlat": 5},
	},
}

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _battle := MakeBattle()
	_battle.CurrentUid = "b1"
	var _events: Array = _battle.UseItem("throwSword", "r1")
	Check(DamageAmount(_events) == 45, "投掷伤害 = 角色攻击 20 + 武器攻击 25")
	Check(absf(float(_battle.ByUid["r1"].hp) - 355.0) < 0.01, "投掷命中扣目标生命")
	Check(int(_battle.BattleItemsOf("blue").get("throwSword", 0)) == 0, "投掷消耗一件背包武器")
	Check(int(_battle.ItemsUsed().get("throwSword", 0)) == 1, "投掷进入战后扣账")
	Check(_battle.HasActed(_battle.ByUid["b1"]), "投掷消耗一次行动")

	var _runeBattle := MakeBattle()
	_runeBattle.CurrentUid = "b1"
	var _runeEvents: Array = _runeBattle.UseItem("runeFire", "r1")
	Check(DamageAmount(_runeEvents) == 35, "灵符伤害 = 角色攻击 20 × 1.5 + 5")
	Check(absf(float(_runeBattle.ByUid["r1"].hp) - 365.0) < 0.01, "灵符命中扣目标生命")
	Check(int(_runeBattle.BattleItemsOf("blue").get("runeFire", 0)) == 0, "灵符消耗一件")
	Check(_runeBattle.HasActed(_runeBattle.ByUid["b1"]), "灵符消耗一次行动")

	var _far := MakeBattle()
	_far.ByUid["r1"]["pos"] = Vector2i(10, 4)
	_far.CurrentUid = "b1"
	var _farEvents: Array = _far.UseItem("throwSword", "r1")
	Check(_farEvents.is_empty(), "目标超出投掷射程时失败")
	Check(int(_far.BattleItemsOf("blue").get("throwSword", 0)) == 1, "超距失败不消耗武器")
	Check(not _far.HasActed(_far.ByUid["b1"]), "超距失败不消耗行动")
	Finish()


func MakeBattle() -> GridBattle:
	var _blue := {
		"uid": "b1", "name": "蓝一", "side": "blue", "maxHp": 300.0, "hp": 300.0,
		"mp": 0.0, "maxMp": 100.0, "atk": 20.0, "speed": 30.0, "move": 0,
		"skills": [{"id": "tHit", "level": 1}],
	}
	var _foe := {
		"uid": "r1", "name": "红一", "side": "red", "maxHp": 400.0, "hp": 400.0,
		"mp": 0.0, "maxMp": 0.0, "atk": 10.0, "speed": 10.0, "move": 0,
		"skills": [{"id": "tHit", "level": 1}],
	}
	var _battle: GridBattle = GRID_SCRIPT.new()
	_battle.Setup([_blue], [_foe], {
		"skills": SKILLS, "statuses": {}, "combatRules": {}, "items": ITEMS,
		"battleItems": {"throwSword": 1, "runeFire": 1},
	}, 1)
	_battle.Occupied.clear()
	_battle.ByUid["b1"]["pos"] = Vector2i(5, 4)
	_battle.Occupy(_battle.ByUid["b1"])
	_battle.ByUid["r1"]["pos"] = Vector2i(6, 4)
	_battle.Occupy(_battle.ByUid["r1"])
	return _battle


func DamageAmount(events: Array) -> int:
	for _raw in events:
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "damage":
			return absi(int((_raw as Dictionary).get("amount", 0)))
	return 0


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
