extends Node

## 药品日常使用探针：英雄有当前血量，双击药品对当前角色回血并扣除药品。
## 运行：godot --headless --path . res://tests/PotionDailyUseProbe.tscn

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	await Kernel.Boot()
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var _data = Kernel.GetService("data")
	var _meta = Kernel.GetService("meta")
	var _maxHp := float(_meta.HeroSummary("剑客").get("maxHp", 0.0))
	Check(float(_meta.HeroHp("剑客")) == _maxHp, "新英雄当前血量等于上限")
	_meta.DamageHero("剑客", 50.0)
	Check(float(_meta.HeroHp("剑客")) == _maxHp - 50.0, "英雄可以掉血")
	_data.AddItem("初级治疗药水", 1)
	var _before := float(_meta.HeroHp("剑客"))
	var _result: Dictionary = _meta.UseConsumableOnHero("剑客", "初级治疗药水", 1)
	Check(bool(_result.get("ok", false)), "药品可以日常使用")
	Check(float(_meta.HeroHp("剑客")) > _before, "使用后当前血量恢复")
	Check(int(_data.CountItem("初级治疗药水")) == 0, "使用后扣除药品")
	_meta.DamageHero("剑客", 10000.0)
	Check(float(_meta.HeroHp("剑客")) == 0.0, "血量不会低于0")
	Finish()


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	if not firstFail.is_empty():
		print("FIRST FAIL: " + firstFail)
	get_tree().quit(0 if fail == 0 else 1)
