extends Node

## 任务面板探针：目标/条件/奖励是结构化表单，不再用 JSON 文本框。

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const PAGE_SCRIPT := preload("res://Addons/DataEditor/DataEditorPage.gd")
const QUEST_EDITOR_SCRIPT := preload("res://Addons/DataEditor/QuestEntriesEditor.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _table: Dictionary = SCHEMA.GetTable("quests")
	var _fieldTypes: Dictionary = {}
	for _group in _table.get("groups", []):
		for _field in (_group as Dictionary).get("fields", []):
			_fieldTypes[str((_field as Dictionary).get("key", ""))] = str((_field as Dictionary).get("type", ""))
	Check(_fieldTypes.get("objectives", "") == "questObjectives", "任务目标不再使用 JSON 文本框")
	Check(_fieldTypes.get("conditions", "") == "questConditions", "接取条件不再使用 JSON 文本框")
	Check(_fieldTypes.get("rewards", "") == "questRewards", "任务奖励不再使用 JSON 文本框")

	var _candidates := {
		"enemies": [{"key": "白泽", "label": "白泽", "id": "1", "tag": "白泽", "aliases": ["1", "白泽"]}],
		"items": [
			{"key": "matWood", "label": "木材", "id": "81", "tag": "matWood", "aliases": ["81", "matWood"]},
			{"key": "matMeat", "label": "兽肉", "id": "83", "tag": "matMeat", "aliases": ["83", "matMeat"]},
		],
		"heroes": [{"key": "剑客", "label": "剑客", "id": "1", "tag": "剑客", "aliases": ["1", "剑客"]}],
		"skills": [{"key": "1", "label": "普通攻击", "id": "1", "tag": "1", "aliases": ["1"]}],
		"heartMethods": [{"key": "heartFlame", "label": "焚心心法", "id": "1", "tag": "heartFlame", "aliases": ["1", "heartFlame"]}],
		"talents": [{"key": "talentPower", "label": "天生神力", "id": "1", "tag": "talentPower", "aliases": ["1", "talentPower"]}],
	}

	var _objectives = MakeEditor({"objectives": [
		{"type": "kill", "target": "1", "count": 3},
		{"type": "collect", "target": "83", "count": 5},
	]}, "objectives", _candidates)
	Check(_objectives.EntryCount() == 2, "任务目标读取现有两条")
	var _objectiveRows: Array = _objectives.Entries()
	Check(str(_objectiveRows[0].get("target", "")) == "1", "旧击杀目标原值保留")
	Check(str(_objectiveRows[1].get("target", "")) == "83", "旧收集目标原值保留")
	var _enemyPicker = _objectives.find_child("Target0", true, false)
	Check(_enemyPicker != null and _enemyPicker.has_method("SelectByQuery"), "目标行是可搜索下拉")
	var _itemPicker = _objectives.find_child("Target1", true, false)
	Check(_itemPicker != null and _itemPicker.has_method("SelectByQuery"), "第二个目标也是可搜索下拉")
	if _itemPicker != null:
		Check(str(_itemPicker.text).contains("兽肉") and str(_itemPicker.text).contains("83"),
			"下拉显示当前物品名称和 id")
		Check(str(_itemPicker.tooltip_text).contains("matMeat"), "下拉提示实际存储的 tag")
		Check(bool(_itemPicker.SelectByQuery("83")), "按 id 搜索能定位")
		Check(str(_objectives.Entries()[1].get("target", "")) == "matMeat", "按 id 选中后按 tag 保存")
		Check(bool(_itemPicker.SelectByQuery("matWood")), "按 tag 搜索能定位")
		Check(str(_objectives.Entries()[1].get("target", "")) == "matWood", "按 tag 选中写回")
		Check(bool(_itemPicker.SelectByQuery("兽肉")), "按名称搜索能定位")
		Check(str(_objectives.Entries()[1].get("target", "")) == "matMeat", "按名称选中写回")
		Check(not bool(_itemPicker.SelectByQuery("不存在的物品")), "搜不到时不改当前选择")
		Check(str(_objectives.Entries()[1].get("target", "")) == "matMeat", "搜不到后仍保留原选择")
		var _results := _itemPicker.find_child("Results", true, false) as ItemList
		var _search := _itemPicker.find_child("Search", true, false) as LineEdit
		Check(_results != null and _search != null, "下拉弹窗有搜索框和完整列表")
		if _results != null and _search != null:
			_itemPicker.call("ShowAll")
			Check(_results.item_count == 2, "跳转模式下列表仍然显示全部候选")
			var _initialSelected := _results.get_selected_items()
			Check(not _initialSelected.is_empty() and _results.get_item_text(int(_initialSelected[0])).contains("兽肉"),
				"打开列表时定位到当前物品")
			_itemPicker.call("JumpToQuery", "81")
			var _selected := _results.get_selected_items()
			Check(not _selected.is_empty() and _results.get_item_text(int(_selected[0])).contains("木材"),
				"输入 81 跳到木材这一行")
			Check(_results.item_count == 2, "输入索引后列表没有被筛选")
			var _down := InputEventKey.new()
			_down.pressed = true
			_down.keycode = KEY_DOWN
			_search.emit_signal("gui_input", _down)
			_selected = _results.get_selected_items()
			Check(not _selected.is_empty() and _results.get_item_text(int(_selected[0])).contains("兽肉"),
				"↓ 键在完整列表里调到下一行")
			_itemPicker.call("ConfirmSelected")
			Check(str(_objectives.Entries()[1].get("target", "")) == "matMeat", "回车确认后按 tag 保存")
			_itemPicker.call("JumpToQuery", "999")
			_selected = _results.get_selected_items()
			Check(not _selected.is_empty() and _results.get_item_text(int(_selected[0])).contains("兽肉"),
				"id 不存在时跳到最近的 83")
			var _status := _itemPicker.find_child("Status", true, false) as Label
			Check(_status != null and _status.text.contains("最近"), "状态栏提示已跳到最近行")
	_objectives.SetEntryType(0, "collect")
	_objectiveRows = _objectives.Entries()
	Check(str(_objectiveRows[0].get("target", "")) == "matWood", "切换收集类型后目标落到物品表第一项")
	Check(int(_objectiveRows[0].get("count", 0)) == 3, "切换类型不丢数量")
	_objectives.AddEntry()
	Check(_objectives.EntryCount() == 3, "可以添加任务目标")
	_objectives.SetEntryValue(2, "count", 9)
	Check(int(_objectives.Entries()[2].get("count", 0)) == 9, "数量可以修改")
	_objectives.RemoveEntry(2)
	Check(_objectives.EntryCount() == 2, "可以删除任务目标")
	Check(CountTextEdits(_objectives) == 0, "任务目标没有 JSON 文本区")
	_objectives.queue_free()

	var _conditions = MakeEditor({"conditions": [{"type": "character", "target": "剑客"}]},
		"conditions", _candidates)
	Check(_conditions.EntryCount() == 1, "接取条件读取现有行")
	_conditions.SetEntryType(0, "level")
	Check(not _conditions.Entries()[0].has("target"), "等级条件不保留目标字段")
	Check(int(_conditions.Entries()[0].get("value", 0)) == 1, "等级条件自动带数值")
	_conditions.SetEntryType(0, "reputation")
	var _reputation: Dictionary = _conditions.Entries()[0]
	Check(_reputation.has("target") and str(_reputation.get("target", "")) == "", "声望条件保留可填目标")
	_conditions.AddEntry()
	Check(_conditions.EntryCount() == 2, "可以添加接取条件")
	Check(CountTextEdits(_conditions) == 0, "接取条件没有 JSON 文本区")
	_conditions.queue_free()

	var _rewards = MakeEditor({"rewards": [
		{"type": "gold", "value": 100},
		{"type": "item", "id": "81", "value": 5},
	]}, "rewards", _candidates)
	Check(_rewards.EntryCount() == 2, "任务奖励读取现有两条")
	Check(not _rewards.Entries()[1].has("target"), "物品奖励沿用 id 字段")
	var _chanceSpin := _rewards.find_child("Chance0", true, false) as SpinBox
	Check(_chanceSpin != null and is_equal_approx(_chanceSpin.value, 100.0), "奖励行有爆率参数，缺省 100%")
	if _chanceSpin != null:
		_chanceSpin.value = 50.0
		_chanceSpin.emit_signal("value_changed", 50.0)
		Check(is_equal_approx(float(_rewards.Entries()[0].get("chance", 0.0)), 0.5), "爆率写回为 0.5")
	_rewards.SetEntryType(0, "item")
	var _converted: Dictionary = _rewards.Entries()[0]
	Check(bool(_converted.has("id")) and str(_converted.get("id", "")) == "matWood", "奖励切到物品后带物品 id")
	Check(int(_converted.get("value", 0)) == 100, "奖励切类型不丢数量")
	Check(is_equal_approx(float(_converted.get("chance", 0.0)), 0.5), "奖励切类型不丢爆率")
	_rewards.AddEntry()
	Check(_rewards.EntryCount() == 3, "可以添加任务奖励")
	Check(is_equal_approx(float(_rewards.Entries()[2].get("chance", 0.0)), 1.0), "新奖励默认 100% 爆率")
	Check(_rewards.find_child("Fold0", true, false) == null, "奖励行不再做单条折叠")
	Check(CountTextEdits(_rewards) == 0, "任务奖励没有 JSON 文本区")
	_rewards.queue_free()

	var _page = PAGE_SCRIPT.new()
	add_child(_page)
	await get_tree().process_frame
	Check(_page.has_method("BuildQuestEntriesField"), "数据编辑器有任务结构化字段构建器")
	var _tableOk: bool = _page.DebugSelectTable("quests")
	var _rowIds: Array = _page.DebugRowIds()
	var _rowOk: bool = _page.DebugSelectRow(str(_rowIds[0])) if not _rowIds.is_empty() else false
	Check(_tableOk and _rowOk, "任务表可选中第一条")
	var _controls: Dictionary = _page.get("fieldControls")
	var _formObjectives = _controls.get("objectives")
	var _formConditions = _controls.get("conditions")
	var _formRewards = _controls.get("rewards")
	Check(_formObjectives != null and _formObjectives.EntryCount() == 2, "面板目标区直接显示两条目标")
	Check(_formConditions != null and _formConditions.EntryCount() == 1, "面板条件区直接显示一条条件")
	Check(_formRewards != null and _formRewards.EntryCount() == 6, "面板奖励区直接显示六条奖励")
	if _formObjectives != null:
		var _formPicker = _formObjectives.find_child("Target0", true, false)
		Check(_formPicker != null and _formPicker.has_method("SelectByQuery"), "面板目标行是可搜索下拉")
		if _formPicker != null:
			Check(str(_formPicker.text).contains("白泽") and str(_formPicker.text).contains("1"),
				"面板下拉显示敌人名称和 id")
			Check(str(_formPicker.tooltip_text).contains("白泽"), "面板下拉提示存储值")
	var _formChance: SpinBox = null
	if _formRewards != null:
		_formChance = _formRewards.find_child("Chance0", true, false) as SpinBox
	Check(_formChance != null and is_equal_approx(_formChance.value, 100.0), "面板奖励行显示 100% 爆率")
	var _foldRewards := _page.find_child("FoldRewards", true, false) as Button
	var _rewardsBody := _page.find_child("RewardsBody", true, false) as VBoxContainer
	var _rewardsCount := _page.find_child("RewardsCount", true, false) as Label
	Check(_foldRewards != null and _rewardsBody != null and _rewardsCount != null, "任务奖励整块有折叠开关")
	if _foldRewards != null and _rewardsBody != null and _rewardsCount != null:
		Check(_rewardsBody.visible and _rewardsCount.text.contains("6 条"), "奖励块默认展开并显示条数")
		var _dirtyBefore := JSON.stringify(_page.DebugDirtyTables())
		_foldRewards.pressed.emit()
		Check(not _rewardsBody.visible and _foldRewards.text == "+", "点 − 收起整个奖励块")
		Check(_rewardsCount.text.contains("已折叠"), "收起后标题显示已折叠条数")
		Check(JSON.stringify(_page.DebugDirtyTables()) == _dirtyBefore, "折叠不改任务数据")
		_foldRewards.pressed.emit()
		Check(_rewardsBody.visible and _foldRewards.text == "−", "再点 + 摊开整个奖励块")
		if _formRewards != null:
			_formRewards.AddEntry()
			Check(_rewardsCount.text.contains("7 条"), "添加奖励后标题条数同步")
			_formRewards.RemoveEntry(6)
			Check(_rewardsCount.text.contains("6 条"), "删除奖励后标题条数同步")
	Check(_page.find_child("Fold0", true, false) == null, "奖励行没有单条折叠")
	Check(CountTextEdits(_formObjectives) == 0, "面板目标区没有 JSON 文本区")
	_page.queue_free()

	Finish()


func MakeEditor(row: Dictionary, mode: String, candidates: Dictionary):
	var _editor = QUEST_EDITOR_SCRIPT.new()
	add_child(_editor)
	_editor.Setup(row, mode, candidates)
	return _editor


func CountTextEdits(root: Node) -> int:
	var _count := 0
	for _child in root.get_children():
		if _child is TextEdit:
			_count += 1
		_count += CountTextEdits(_child)
	return _count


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