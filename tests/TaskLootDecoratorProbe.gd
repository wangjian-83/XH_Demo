extends Node

## 任务概率装饰器探针：只提升目标物品概率，不改原权重/数量；已正常拿到则不重复追加。

const DECORATOR_SCRIPT := preload("res://Assets/Scripts/Data/TaskLootDecorator.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _decorator = DECORATOR_SCRIPT.new()
	_decorator.Setup({"83": 2.0})
	Check(_decorator.MultiplierFor("83") == 2.0, "任务物品读取倍率")
	Check(is_equal_approx(_decorator.MultiplierFor("82"), 1.0), "非任务物品倍率为 1")
	Check(is_equal_approx(_decorator.BoostChance("83", 0.05), 0.10), "直接概率从 5% 提升到 10%")
	Check(is_equal_approx(_decorator.BoostChance("82", 0.05), 0.05), "非任务物品概率不变")
	Check(is_equal_approx(_decorator.BoostChance("83", 0.8), 1.0), "概率封顶 100%")
	var _entries := [
		{"id": "83", "weight": 1, "qty": 3},
		{"id": "82", "weight": 1, "qty": 2},
	]
	var _before := JSON.stringify(_entries)
	var _rng := RandomNumberGenerator.new()
	_rng.seed = 1
	var _noDuplicate: Array = _decorator.BonusEntries(_entries, [{"id": "83", "qty": 3}], _rng)
	Check(_noDuplicate.is_empty(), "正常掉落已拿到任务物品时不重复追加")
	Check(JSON.stringify(_entries) == _before, "装饰器不改原掉落权重和数量")
	_decorator.Setup({"83": 10000.0})
	_rng.seed = 2
	var _bonus: Array = _decorator.BonusEntries(_entries, [], _rng)
	Check(_bonus.size() == 1 and str((_bonus[0] as Dictionary).get("id", "")) == "83",
		"高倍率会追加任务物品")
	Check(int((_bonus[0] as Dictionary).get("qty", 0)) == 3, "追加数量沿用原掉落数量 N")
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