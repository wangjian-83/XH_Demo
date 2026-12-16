extends Node

## 任务物品爆率探针：逐任务倍率只作用于 collect 目标；概率相乘，其他物品不变，放弃撤销。

var passCount := 0
var fail := 0
var first := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _ok: bool = await Kernel.Boot()
	Check(_ok, "kernelBoot")
	if not _ok:
		Finish()
		return
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	var _data = Kernel.GetService("data")
	var _quests = Kernel.GetService("quest")
	_quests.AttachHud(null, null)
	Check(_data.LootBonusMap().is_empty(), "初始：没有临时爆率")
	var _accepted: Dictionary = _quests.AcceptQuest("4")
	Check(bool(_accepted.get("ok", false)), "接取任务：成功")
	Check(_quests.Store().IsAccepted("4"), "接取任务：状态已记")
	Check(is_equal_approx(_data.LootBonusFor("83"), 2.0), "爆率：任务 4 目标 83 ×2")
	Check(is_equal_approx(_data.LootBonusFor("81"), 2.0), "爆率：任务 4 目标 81 ×2")
	Check(is_equal_approx(_data.LootBonusFor("82"), 1.0), "爆率：非目标 82 不变")
	Check(is_equal_approx(_data.TaskLootChance("83", 0.01), 0.02), "概率：0.01% → 0.02%")
	Check(is_equal_approx(_data.TaskLootChance("82", 0.01), 0.01), "概率：非任务物品不变")
	var _abandoned: Dictionary = _quests.AbandonQuest("4")
	Check(bool(_abandoned.get("ok", false)), "放弃任务：成功")
	Check(_data.LootBonusMap().is_empty(), "放弃任务：爆率撤销")
	_quests.AcceptQuest("4")
	_quests.AcceptQuest("1")
	Check(is_equal_approx(_data.LootBonusFor("83"), 3.0), "多任务：同材料取最大 ×3")
	_quests.AbandonQuest("1")
	Check(is_equal_approx(_data.LootBonusFor("83"), 2.0), "多任务：剩一条回落到 ×2")
	_quests.AbandonQuest("4")
	Check(_data.LootBonusMap().is_empty(), "全部放弃：爆率清空")
	_data.SetLootBonus({"83": 1000.0})
	Check(is_equal_approx(_data.LootBonusFor("83"), 1000.0), "倍率可以配置到 1000")
	Check(is_equal_approx(_data.TaskLootChance("83", 0.5), 1.0), "最终概率封顶 100%")
	var _pool := [{"id": "matMeat", "weight": 1, "qty": 3}, {"id": "matCloth", "weight": 1, "qty": 2}]
	var _poolBefore := JSON.stringify(_pool)
	var _rng := RandomNumberGenerator.new()
	_rng.seed = 7
	var _granted: Array = _data.GrantLootEntries(_pool, 1, _rng)
	var _bonusQty := 0
	for _raw in _granted:
		if str((_raw as Dictionary).get("id", "")) == "matMeat":
			_bonusQty = int((_raw as Dictionary).get("qty", 0))
	Check(_bonusQty == 3, "掉落链实际追加任务物品，数量沿用 N=3")
	Check(JSON.stringify(_pool) == _poolBefore, "正常掉落池配置不被修改")
	_data.SetLootBonus({"83": 0.5})
	Check(is_equal_approx(_data.LootBonusFor("83"), 1.0), "低于 1 倍按正常值兜底")
	Finish()


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if first.is_empty():
			first = label
		print("  FAIL  " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	if not first.is_empty():
		print("FIRST FAIL: " + first)
	get_tree().quit(0 if fail == 0 else 1)