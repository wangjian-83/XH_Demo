extends Node

## 任务奖励爆率探针：100% 正常发；0% 不发；详情文案带爆率；默认缺失按 100%。

var passCount := 0
var fail := 0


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
	var _store = _quests.Store()
	var _goldBefore := int(_data.GetCurrency("gold"))

	_store.Quests().append(Quest("chanceZero", [{"type": "gold", "value": 100, "chance": 0.0}]))
	Check(bool(_quests.AcceptQuest("chanceZero").get("ok", false)), "0% 奖励任务接取")
	var _zeroLines: Array = await _quests.ClaimRewards("chanceZero")
	Check(_zeroLines.is_empty(), "0% 爆率不发奖励")
	Check(int(_data.GetCurrency("gold")) == _goldBefore, "0% 爆率金币不变")

	_store.Quests().append(Quest("chanceFull", [{"type": "gold", "value": 50, "chance": 1.0}]))
	Check(bool(_quests.AcceptQuest("chanceFull").get("ok", false)), "100% 奖励任务接取")
	var _fullLines: Array = await _quests.ClaimRewards("chanceFull")
	Check(_fullLines == ["金币 ×50"], "100% 爆率正常发放")
	Check(int(_data.GetCurrency("gold")) == _goldBefore + 50, "100% 爆率金币到账")

	_store.Quests().append(Quest("chanceDefault", [{"type": "gold", "value": 30}]))
	Check(bool(_quests.AcceptQuest("chanceDefault").get("ok", false)), "未配爆率任务接取")
	await _quests.ClaimRewards("chanceDefault")
	Check(int(_data.GetCurrency("gold")) == _goldBefore + 80, "未配 chance 按 100% 发放")

	var _itemBefore := int(_data.CountItem("木材"))
	_store.Quests().append(Quest("chanceItem", [{"type": "item", "id": "木材", "value": 3, "chance": 1.0}]))
	Check(bool(_quests.AcceptQuest("chanceItem").get("ok", false)), "物品奖励任务接取")
	await _quests.ClaimRewards("chanceItem")
	Check(int(_data.CountItem("木材")) == _itemBefore + 3, "物品奖励按爆率发放")

	var _preview := Quest("chancePreview", [
		{"type": "gold", "value": 100, "chance": 0.5},
		{"type": "item", "id": "兽肉", "value": 2, "chance": 0.25},
	])
	_store.Quests().append(_preview)
	var _view: Dictionary = _quests.QuestView("chancePreview")
	Check(str(_view.get("numericText", "")).contains("爆率 50%"), "数值奖励文案带爆率")
	var _cells: Array = _view.get("rewardCells", [])
	Check(_cells.size() == 1 and str((_cells[0] as Dictionary).get("description", "")).contains("爆率 25%"),
		"物品奖励说明带爆率")
	Finish()


func Quest(questId: String, rewards: Array) -> Dictionary:
	return {
		"id": questId,
		"name": questId,
		"description": "",
		"objectives": [],
		"conditions": [],
		"rewards": rewards,
	}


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