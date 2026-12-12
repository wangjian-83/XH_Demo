extends SceneTree

## 战斗物品数据规则：新结构化字段优先，旧 battle_use 自动推断。

const RULES := preload("res://Assets/Scripts/Battle/BattleItemRules.gd")

var fails := 0


func _initialize() -> void:
	Run()


func Run() -> void:
	var _legacyPotion := {"battleUse": {"target": "ally", "heal": 60}}
	Check(RULES.TypeOf(_legacyPotion) == "medicine", "旧药品推断为 medicine")
	Check(RULES.HealOf(_legacyPotion) == 60, "旧药品治疗值兼容")
	var _legacySword := {"battleUse": {"action": "throwWeapon", "target": "enemy", "range": 4, "damageRatio": 1.0}}
	Check(RULES.TypeOf(_legacySword) == "weapon", "旧投掷武器推断为 weapon")
	Check(RULES.RangeOf(_legacySword) == 4, "旧投掷距离兼容")
	var _legacyRune := {"battleUse": {"action": "rune", "target": "enemy", "range": 3, "damageRatio": 1.5, "damageFlat": 5}}
	Check(RULES.TypeOf(_legacyRune) == "rune", "旧符文推断为 rune")
	Check(RULES.DamageFlatOf(_legacyRune) == 5, "旧符文固定伤害兼容")
	var _legacyStatusRune := {"battleUse": {"target": "enemy", "status": "迟缓", "duration": 2}}
	Check(RULES.TypeOf(_legacyStatusRune) == "rune", "旧状态符文推断为 rune")
	Check(RULES.StatusRoundsOf(_legacyStatusRune) == 2, "旧 duration 兼容为状态回合")
	var _structured := {
		"battleItemType": "rune",
		"battleTarget": "enemy",
		"battleRange": 6,
		"battleShape": "diamond",
		"battleRadius": 2,
		"battleDamageRatio": 2.0,
		"battleDamageFlat": 9,
	}
	Check(RULES.TypeOf(_structured) == "rune", "结构化类型优先")
	Check(RULES.RangeOf(_structured) == 6, "结构化释放距离优先")
	Check(RULES.ShapeOf(_structured) == "diamond", "结构化形状优先")
	Check(RULES.RadiusOf(_structured) == 2, "结构化半径优先")
	Check(RULES.DamageRatioOf(_structured) == 2.0, "结构化伤害倍率优先")
	Check(RULES.DamageFlatOf(_structured) == 9, "结构化固定伤害优先")
	print("ITEM_RULES fails=%d" % fails)
	quit(0 if fails == 0 else 1)


func Check(ok: bool, label: String) -> void:
	if ok:
		print("  PASS " + label)
	else:
		print("  FAIL " + label)
		Fail()


func Fail() -> void:
	fails += 1
