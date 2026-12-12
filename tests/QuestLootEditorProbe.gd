extends Node

## 任务爆率面板探针：任务数据表有逐任务倍率，接取后只挂该任务的收集目标。

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	await Kernel.Boot()
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var _table: Dictionary = SCHEMA.GetTable("quests")
	var _keys: Array = []
	for _group in _table.get("groups", []):
		for _field in (_group as Dictionary).get("fields", []):
			_keys.append(str((_field as Dictionary).get("key", "")))
	Check(_keys.has("lootChanceMultiplier"), "任务 Editor 提供逐任务爆率倍率")
	var _data = Kernel.GetService("data")
	var _quests = Kernel.GetService("quest")
	_quests.AttachHud(null, null)
	var _quest1: Dictionary = _quests.Store().quest("1")
	Check(float(_quest1.get("lootMultiplier", 1.0)) > 1.0, "临时任务数据已配置倍率")
	var _accepted: Dictionary = _quests.AcceptQuest("1")
	Check(bool(_accepted.get("ok", false)), "任务 1 接取成功")
	Check(is_equal_approx(_data.LootBonusFor("83"), float(_quest1.get("lootMultiplier", 1.0))),
		"任务 1 只给目标 83 挂倍率")
	Check(is_equal_approx(_data.LootBonusFor("82"), 1.0), "非任务物品 82 不变")
	_quests.AbandonQuest("1")
	Check(_data.LootBonusMap().is_empty(), "放弃任务后倍率撤销")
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