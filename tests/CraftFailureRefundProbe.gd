extends Node

## 制作健壮性探针：
## 1) 落点失败按配方配置比例退料；
## 2) 背包放不下产物时不允许制作（不扣料，不开始）；
## 3) 成功率字段生效：0% 必失败，100% 必成功。
## 运行：godot --headless --path . res://tests/CraftFailureRefundProbe.tscn

const RULES := preload("res://Assets/Scripts/Craft/CraftRules.gd")
const EXECUTOR := preload("res://Assets/Scripts/Craft/RecipeExecutor.gd")
const LANDING_BAG := preload("res://Assets/Scripts/Craft/LandingBag.gd")

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	await Kernel.Boot()
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var _data = Kernel.GetService("data")
	_data.AddItem("铁矿石", 10)
	_data.LearnRecipe("bpSword")

	# 落点必定失败的配方（落点父类默认无产出），配置失败退还 50%
	var _recipe := {
		"tag": "probeFail", "door": "forge",
		"output": {"青锋剑": 1}, "materials": {"铁矿石": 4},
		"blueprint": "bpSword", "durationSeconds": 0.1,
		"workbench": "none", "landing": "none",
	}
	var _before := int(_data.CountItem("铁矿石"))
	var _result: Dictionary = await EXECUTOR.new().Run(_data, _recipe, [])
	Check(not bool(_result.get("ok", false)), "无落点配方会失败")
	Check(int(_data.CountItem("铁矿石")) == _before, "未配置退还比例时材料全退（不吞）")

	_recipe["refundRatio"] = 0.5
	_before = int(_data.CountItem("铁矿石"))
	_result = await EXECUTOR.new().Run(_data, _recipe, [])
	Check(not bool(_result.get("ok", false)), "仍失败")
	Check(int(_data.CountItem("铁矿石")) == _before - 2,
		"按 50%% 退还：应退回 2（实测退回 %d）" % (int(_data.CountItem("铁矿石")) - _before + 4))

	# 背包满：产物放不下时不允许制作
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	_data = Kernel.GetService("data")
	_data.AddItem("铁矿石", 4)
	_data.LearnRecipe("bpSword")
	for _i in range(45 * 8):
		_data.AddItem("石料", 1, _i)
	var _checkFull: Dictionary = RULES.Check(_data, {
		"tag": "probeBag", "door": "forge",
		"output": {"治疗药水": 1}, "materials": {"铁矿石": 4},
		"blueprint": "bpSword", "durationSeconds": 0.1,
		"workbench": "none",
	}, [])
	Check(not bool(_checkFull.get("ok", false)) and str(_checkFull.get("error", "")) == "bagFull",
		"背包满时校验拦下（实测 %s）" % str(_checkFull.get("error", "")))
	Check(int(_data.CountItem("铁矿石")) == 4, "拦下时不扣材料")

	# 成功率 0 必失败，100 必成功
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	_data = Kernel.GetService("data")
	_data.AddItem("铁矿石", 20)
	_data.LearnRecipe("bpSword")
	var _noneRecipe := {
		"tag": "probeRate0", "door": "forge",
		"output": {"青锋剑": 1}, "materials": {"铁矿石": 2},
		"blueprint": "bpSword", "durationSeconds": 0.1,
		"workbench": "none", "successChance": 0.0, "refundRatio": 1.0,
	}
	var _r0: Dictionary = await LANDING_BAG.new().Run(_data, _noneRecipe, [])
	Check(not bool(_r0.get("ok", false)), "成功率 0 必失败")
	var _sureRecipe := _noneRecipe.duplicate(true)
	_sureRecipe["tag"] = "probeRate100"
	_sureRecipe["successChance"] = 1.0
	var _r1: Dictionary = await LANDING_BAG.new().Run(_data, _sureRecipe, [])
	Check(bool(_r1.get("ok", false)), "成功率 100 必成功")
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
