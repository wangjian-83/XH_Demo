extends Node

## 物品类别筛选探针：顶部下拉，类别过滤，搜索叠加，新建/复制继承类别。

const PAGE_SCRIPT := preload("res://Addons/DataEditor/DataEditorPage.gd")
const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _page: Control = PAGE_SCRIPT.new()
	add_child(_page)
	await get_tree().process_frame
	var _ok: bool = _page.call("DebugSelectTable", "items")
	await get_tree().process_frame
	var _categoryOption: OptionButton = _page.get("categoryOption")
	Check(_ok and _categoryOption != null, "物品表顶部存在类别下拉")
	if _categoryOption == null:
		Finish()
		return
	Check(_categoryOption.visible, "类别下拉在物品表显示")
	var _searchEdit: LineEdit = _page.get("searchEdit")
	Check(_categoryOption.get_parent() == _searchEdit.get_parent()
		and _categoryOption.get_index() == _searchEdit.get_index() + 1,
		"类别下拉紧邻搜索框右侧")
	Check(_categoryOption.item_count >= 10, "类别下拉包含全部和物品类别")
	var _total: int = _page.call("DebugRowIds").size()
	Check(_total > 0, "全部类别显示所有物品")
	SelectCategory(_page, _categoryOption, "consumable")
	var _filtered: Array = _page.call("DebugRowIds")
	Check(not _filtered.is_empty() and _filtered.size() < _total, "类别筛选减少列表数量")
	var _allConsumable := true
	var _rows: Array = _page.get("store").GetData("items")
	var _table: Dictionary = SCHEMA.GetTable("items")
	for _id in _filtered:
		var _found := false
		for _raw in _rows:
			if _raw is Dictionary and SCHEMA.RowId(_table, _raw) == str(_id):
				_found = true
				if str((_raw as Dictionary).get("category", "")) != "consumable":
					_allConsumable = false
				break
		if not _found:
			_allConsumable = false
	Check(_allConsumable, "筛选结果全部是消耗品")
	_page.get("searchEdit").text = "药"
	_page.call("OnSearchChanged", "药")
	var _searched: Array = _page.call("DebugRowIds")
	Check(_searched.size() <= _filtered.size(), "类别与搜索条件叠加")
	_page.get("searchEdit").text = ""
	_page.call("OnSearchChanged", "")
	_page.call("CreateRow", -1)
	var _created: Dictionary = _page.call("CurrentRow")
	Check(str(_created.get("category", "")) == "consumable", "新建物品继承当前类别")
	_page.call("OnDuplicatePressed")
	var _copied: Dictionary = _page.call("CurrentRow")
	Check(str(_copied.get("category", "")) == "consumable", "复制物品继承当前类别")
	_page.call("DebugSelectTable", "heroes")
	await get_tree().process_frame
	_categoryOption = _page.get("categoryOption")
	Check(_categoryOption != null and not _categoryOption.visible, "非物品表隐藏类别下拉")
	Finish()


func SelectCategory(page: Control, option: OptionButton, category: String) -> void:
	for _index in range(option.item_count):
		if str(option.get_item_metadata(_index)) == category:
			option.select(_index)
			page.call("OnCategoryOptionSelected", _index)
			return


func Check(ok: bool, label: String) -> void:
	if ok:
		print("  PASS " + label)
	else:
		print("  FAIL " + label)
		fails += 1


var fails := 0


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [11 - fails, fails])
	get_tree().quit(0 if fails == 0 else 1)
