extends Node

## 玩家强度探针：英雄表 strength_multiplier 由 Editor 配置，并实际参与玩家战斗单位属性。

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	await Kernel.Boot()
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var _data = Kernel.GetService("data")
	var _meta = Kernel.GetService("meta")
	var _table: Dictionary = SCHEMA.GetTable("heroes")
	var _found := false
	for _group in _table.get("groups", []):
		for _field in (_group as Dictionary).get("fields", []):
			if str((_field as Dictionary).get("key", "")) == "strengthMultiplier":
				_found = true
	Check(_found, "英雄编辑器提供强度系数")
	var _hero: Dictionary = _data._hero("剑客")
	var _multiplier := float(_hero.get("strengthMultiplier", 1.0))
	Check(_multiplier > 1.0, "临时测试数据已提高玩家强度（%.2f）" % _multiplier)
	var _unit: Dictionary = _meta.BuildHeroUnit("剑客")
	var _baseAtk := float((_hero.get("stats", {}) as Dictionary).get("atk", 0.0))
	var _levelScale := MetaLogic.HeroLevelScale(_meta.HeroLevel("剑客"))
	Check(is_equal_approx(float(_unit.get("atk", 0.0)), _baseAtk * _multiplier * _levelScale),
		"玩家攻击按强度系数计算")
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
