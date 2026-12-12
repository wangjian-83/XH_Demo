extends Node

## 装备品质系数探针：白1.0到金4.0，每档按白装基础增加50%，只缩放装备基础属性。

const META_LOGIC := preload("res://Assets/Scripts/Meta/MetaLogic.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _rng := RandomNumberGenerator.new()
	_rng.seed = 1
	var _factors := [1.0, 1.5, 2.0, 2.5, 3.0, 3.5, 4.0]
	for _quality in range(1, 8):
		var _def := {"tag": "eqQuality_%d" % _quality, "name": "品质装备", "quality": _quality,
			"stats": {"atk": 10.0, "maxHp": 100.0, "crit": 0.1, "label": "keep"}}
		var _instance: Dictionary = META_LOGIC.MakeEquipment(_def, {"slot": "weapon"}, "eq_%d" % _quality, _rng)
		var _factor := float(_factors[_quality - 1])
		Check(int(_instance.get("quality", 0)) == _quality, "品质 %d 存入装备实例" % _quality)
		Check(is_equal_approx(float((_instance.get("stats", {}) as Dictionary).get("atk", 0.0)), 10.0 * _factor),
			"品质 %d 攻击系数 %.1f" % [_quality, _factor])
		Check(is_equal_approx(float((_instance.get("stats", {}) as Dictionary).get("maxHp", 0.0)), 100.0 * _factor),
			"品质 %d 生命系数 %.1f" % [_quality, _factor])
		Check(is_equal_approx(float((_instance.get("stats", {}) as Dictionary).get("crit", 0.0)), 0.1 * _factor),
			"品质 %d 暴击系数 %.1f" % [_quality, _factor])
		Check(str((_instance.get("stats", {}) as Dictionary).get("label", "")) == "keep", "非数值属性不缩放")
		Check(is_equal_approx(float((_def.get("stats", {}) as Dictionary).get("atk", 0.0)), 10.0),
			"品质计算不回写物品定义")
	var _unset: Dictionary = META_LOGIC.MakeEquipment({"tag": "eqUnset", "stats": {"atk": 10.0}},
		{"slot": "weapon"}, "eqUnset", _rng)
	Check(int(_unset.get("quality", 0)) == 1 and float((_unset.get("stats", {}) as Dictionary).get("atk", 0.0)) == 10.0,
		"未配置品质按白色 1.0")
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
