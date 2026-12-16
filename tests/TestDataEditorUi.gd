extends SceneTree

## 数据编辑器页面冒烟：
##   - 逐表切换，逐行选中，表单能构建
##   - 新建 / 改名 / 删除 / 跨表切换不丢脏标记
##   - 校验按钮能跑通，真实数据 0 错误
## 只读真实 content/data，不写盘；新增记录只在内存里，结尾删除。
## 运行：godot --headless --path <项目> --script res://tests/TestDataEditorUi.gd

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const STORE := preload("res://Addons/DataEditor/DataStore.gd")
const PAGE_SCRIPT := preload("res://Addons/DataEditor/DataEditorPage.gd")

const TEMP_DIR := "user://dataEditorUiSaveTest"
const TEMP_TYPES := "user://dataEditorUiFieldTypes.json"

var passCount := 0
var failCount := 0
var page: Control = null


func _initialize() -> void:
	print("=== 数据编辑器 页面冒烟 ===")
	RemoveFile(TEMP_TYPES)
	RemoveFile(TEMP_TYPES + ".bak")
	page = PAGE_SCRIPT.new() as Control
	if page == null:
		Check(false, "页面脚本可实例化")
		Finish()
		return
	page.set("fieldTypesPath", TEMP_TYPES)
	get_root().add_child(page)
	await process_frame
	# 表清单数量随 schema 增长，不写死历史值。
	Check(page.DebugTableIds().size() == SCHEMA.AllTables().size(), "表清单与 schema 一致")

	TestAllRowsBuild()
	TestAiPicker()
	TestAddRenameDelete()
	TestDirtySurvivesTableSwitch()
	TestScalarAndNumMap()
	TestJsonField()
	TestLootEditor()
	TestRefPopup()
	TestRefLevelConfig()
	TestValidate()
	TestSaveThroughPage()

	Finish()


func TestAllRowsBuild() -> void:
	print("-- 逐表逐行构建表单")
	var _tables := 0
	var _rows := 0
	var _failures: Array = []
	for _tableId in page.DebugTableIds():
		var _table := SCHEMA.GetTable(str(_tableId))
		if _table.is_empty():
			continue
		if not page.DebugSelectTable(str(_tableId)):
			_failures.append("%s:switch" % str(_tableId))
			continue
		_tables += 1
		var _rowIds: Array = page.DebugRowIds()
		if _rowIds.is_empty():
			continue
		for _rowId in _rowIds:
			if not page.DebugSelectRow(str(_rowId)):
				_failures.append("%s/%s:select" % [str(_tableId), str(_rowId)])
				continue
			if str(page.DebugCurrentRowId()) != str(_rowId):
				_failures.append("%s/%s:current" % [str(_tableId), str(_rowId)])
			if page.DebugFormChildCount() <= 0:
				_failures.append("%s/%s:empty_form" % [str(_tableId), str(_rowId)])
			_rows += 1
	print("  表 %d 张，记录 %d 条" % [_tables, _rows])
	Check(_tables == SCHEMA.AllTables().size(), "%d 张表都能切换" % SCHEMA.AllTables().size())
	Check(_rows >= 100, "逐行选中覆盖 >= 100 条（实际 %d）" % _rows)
	Check(_failures.is_empty(), "所有行表单构建无失败（%s）" % " / ".join(_failures))


func TestAiPicker() -> void:
	print("-- AI 模板选择器")
	page.DebugSelectTable("heroes")
	Check(page.DebugSelectRow(RowKey(page, "heroes", "剑客")), "选中剑客")
	var _controls: Dictionary = page.get("fieldControls")
	var _picker: Button = _controls.get("ai")
	Check(_picker != null, "角色有 AI 模板选择器")
	if _picker != null:
		var _original := str(_picker.get("current"))
		Check(_picker.call("SelectByQuery", "enemyMelee"), "AI 选择器能查到 enemyMelee")
		Check(str(_picker.get("current")).begins_with("enemyMelee"), "AI 选择器写入 enemyMelee")
		_picker.call("SelectByQuery", _original)


func TestAddRenameDelete() -> void:
	print("-- 新建 / 改名 / 删除")
	page.DebugSelectTable("items")
	var _before: int = page.DebugRowIds().size()
	page.call("OnAddPressed")
	var _afterAdd: int = page.DebugRowIds().size()
	Check(_afterAdd == _before + 1, "新建后多一条")
	var _store: Variant = page.get("store")
	var _items: Array = _store.GetData("items")
	var _row := FindRow(_items, str(page.DebugCurrentRowId()))
	Check(SCHEMA.IdText(_row.get("id", "")).is_valid_int(), "新行主键 ID 为 int（%s）" % str(_row.get("id", "")))
	Check(page.DebugDirtyTables().has("items"), "新建后 items 标脏")
	Check(page.DebugFormChildCount() > 0, "新建行表单已构建")

	var _controls: Dictionary = page.get("fieldControls")
	var _idEdit: LineEdit = _controls.get("id")
	Check(_idEdit != null and not _idEdit.editable, "int 主键控件只读")
	var _error := Label.new()
	page.add_child(_error)
	var _originalId := str(_row.get("id", ""))
	page.call("ApplyNewId", SCHEMA.GetTable("items"), _row, "id", "999", _error)
	Check(str(_row.get("id", "")) == _originalId, "int 主键不可更改")
	var _nameEdit: LineEdit = _controls.get("name")
	Check(_nameEdit != null, "显示名称控件存在")
	if _nameEdit != null:
		_nameEdit.text = "编辑器测试物品"
		_nameEdit.emit_signal("text_changed", _nameEdit.text)
		Check(str(_row.get("name", "")) == "编辑器测试物品", "显示名称写入数据")
	page.call("DeleteCurrentRow")
	Check(page.DebugRowIds().size() == _before, "删除后记录数恢复")


func TestDirtySurvivesTableSwitch() -> void:
	print("-- 跨表保留未保存修改")
	page.DebugSelectTable("items")
	page.call("OnAddPressed")
	var _addedId := str(page.DebugCurrentRowId())
	page.DebugSelectTable("skills")
	page.DebugSelectTable("items")
	Check(page.DebugDirtyTables().has("items"), "切走再切回，items 仍是脏的")
	Check(page.DebugRowIds().has(_addedId), "切走后新记录还在")
	page.DebugSelectRow(_addedId)
	page.call("DeleteCurrentRow")


func TestScalarAndNumMap() -> void:
	print("-- 数字字段 / 属性表")
	page.DebugSelectTable("items")
	var _itemKey := RowKeyByName("items", "剑客残片")
	page.DebugSelectRow(_itemKey)
	var _store: Variant = page.get("store")
	var _row := FindRow(_store.GetData("items"), _itemKey)
	var _controls: Dictionary = page.get("fieldControls")
	var _nameEdit: LineEdit = _controls.get("name")
	Check(_nameEdit != null, "name 是文本框")
	if _nameEdit != null:
		var _oldName := str(_row.get("name", ""))
		_nameEdit.text = _oldName + "测"
		_nameEdit.emit_signal("text_changed", _nameEdit.text)
		Check(str(_row.get("name", "")) == _oldName + "测", "显示名称写入数据")
		_nameEdit.text = _oldName
		_nameEdit.emit_signal("text_changed", _nameEdit.text)
		Check(str(_row.get("name", "")) == _oldName, "显示名称改回原值")

	var _statsBox: VBoxContainer = _controls.get("stats")
	Check(_statsBox != null, "stats 是属性表")
	if _statsBox != null and _statsBox.get_child_count() > 0:
		var _rows := FindRows(_statsBox)
		Check(not _rows.is_empty(), "属性表有行")
		if _rows.is_empty():
			return
		var _rowBox: VBoxContainer = _rows[0]
		var _line := _rowBox.get_child(0) as HBoxContainer
		var _valueEdit := _line.get_child(1) as LineEdit
		var _typeOption := _line.get_child(2) as OptionButton
		var _stats: Dictionary = _row.get("stats", {})
		var _firstKey := str(_stats.keys()[0])
		var _oldValue: Variant = _stats[_firstKey]
		var _baseInt := int(round(float(_oldValue)))
		var _newValue: Variant = _baseInt + 5
		_valueEdit.text = str(_newValue)
		_valueEdit.emit_signal("text_changed", _valueEdit.text)
		Check(_stats[_firstKey] == _newValue, "属性表数值写入（%s）" % _firstKey)
		_valueEdit.text = str(_baseInt)
		_valueEdit.emit_signal("text_changed", _valueEdit.text)
		Check(_stats[_firstKey] == _oldValue, "属性表改回原值")
		Check(_typeOption != null and _typeOption.item_count == 4, "属性行有四个类型选项")
		if _typeOption != null and _typeOption.item_count == 4:
			Check(_typeOption.get_item_text(0) == "string", "类型选项 1 是 string")
			Check(_typeOption.get_item_text(1) == "int", "类型选项 2 是 int")
			Check(_typeOption.get_item_text(2) == "float", "类型选项 3 是 float")
			Check(_typeOption.get_item_text(3) == "enum", "类型选项 4 是 enum")
			_typeOption.select(0)
			_typeOption.item_selected.emit(0)
			Check(_stats[_firstKey] is String, "切到 string 后值转为文本")
			Check(is_equal_approx(float(str(_stats[_firstKey])), float(_oldValue)), "切到 string 不丢内容")
			_controls = page.get("fieldControls")
			_statsBox = _controls.get("stats")
			_rows = FindRows(_statsBox)
			_rowBox = _rows[0]
			_line = _rowBox.get_child(0) as HBoxContainer
			_typeOption = _line.get_child(2) as OptionButton
			_typeOption.select(1)
			_typeOption.item_selected.emit(1)
			Check(_stats[_firstKey] is int, "切回 int 后值转为整数")
			Check(_stats[_firstKey] == _oldValue, "切回 int 后值恢复")

			_typeOption = _line.get_child(2) as OptionButton
			_typeOption.select(3)
			_typeOption.item_selected.emit(3)
			Check(_stats[_firstKey] is String, "切到 enum 后备好文本值")
			_controls = page.get("fieldControls")
			_statsBox = _controls.get("stats")
			_rows = FindRows(_statsBox)
			_rowBox = _rows[0]
			Check(_rowBox.get_child_count() >= 3, "enum 行有选项编辑行")
			if _rowBox.get_child_count() >= 3:
				var _enumRow := _rowBox.get_child(2) as VBoxContainer
				var _optionLine := _enumRow.get_child(0) as HBoxContainer
				var _optionsEdit := _optionLine.get_child(1) as LineEdit
				var _applyOptions := _optionLine.get_child(2) as Button
				_optionsEdit.text = "a, b"
				_applyOptions.pressed.emit()
				var _typeStore: Variant = page.get("typeStore")
				Check(_typeStore.OptionsFor("items", "stats", _firstKey) == ["a", "b"], "enum 选项写进类型定义")
				Check(str(_stats[_firstKey]) == "a", "不在选项里的值落到第一项")
				_controls = page.get("fieldControls")
				_statsBox = _controls.get("stats")
				_rows = FindRows(_statsBox)
				_rowBox = _rows[0]
				_line = _rowBox.get_child(0) as HBoxContainer
				_typeOption = _line.get_child(2) as OptionButton
				_typeOption.select(1)
				_typeOption.item_selected.emit(1)
				Check(_stats[_firstKey] is int, "enum 切回 int 后值转整数")
				_controls = page.get("fieldControls")
				_statsBox = _controls.get("stats")
				_rows = FindRows(_statsBox)
				_rowBox = _rows[0]
				_line = _rowBox.get_child(0) as HBoxContainer
				var _finalValueEdit := _line.get_child(1) as LineEdit
				_finalValueEdit.text = str(_baseInt)
				_finalValueEdit.emit_signal("text_changed", _finalValueEdit.text)
				Check(_stats[_firstKey] == _oldValue, "最后恢复原值")


func TestJsonField() -> void:
	print("-- JSON 字段")
	page.DebugSelectTable("skills")
	page.DebugSelectRow("1")
	var _store: Variant = page.get("store")
	var _skill := FindRow(_store.GetData("skills"), "1")
	var _entries: Array = page.get("jsonFields")
	Check(_entries.size() >= 2, "技能有两个 JSON 字段")
	if _entries.is_empty():
		return
	var _entry: Dictionary = _entries[0]
	var _edit := _entry.get("edit") as TextEdit
	var _originalText := _edit.text
	var _originalEffects: Array = (_skill.get("effects", []) as Array).duplicate(true)
	var _parsed: Variant = JSON.parse_string(_originalText)
	if not (_parsed is Array):
		Check(false, "原 JSON 可解析")
		return
	var _modified: Array = (_parsed as Array).duplicate(true)
	_modified.append({"type": "heal", "ratio": 0.1})
	_edit.text = JSON.stringify(_modified, "  ", false)
	Check(bool(page.call("FlushJsonFields")), "JSON 合法时应用")
	Check((_skill.get("effects", []) as Array).size() == _modified.size(), "JSON 写入数据")
	_edit.text = "{ 坏掉的 json"
	Check(not bool(page.call("FlushJsonFields")), "JSON 非法时阻止离开")
	_edit.text = JSON.stringify(_modified, "  ", false)
	page.call("FlushJsonFields")
	_edit.text = JSON.stringify(_originalEffects, "  ", false)
	page.call("FlushJsonFields")
	Check((_skill.get("effects", []) as Array).size() == _originalEffects.size(), "JSON 改回原值")


func TestLootEditor() -> void:
	print("-- 掉落池编辑器")
	page.DebugSelectTable("loot")
	page.DebugSelectRow("starter")
	var _store: Variant = page.get("store")
	var _loot: Dictionary = _store.GetData("loot")
	var _before: int = (_loot.get("starter", []) as Array).size()
	var _form: VBoxContainer = page.get("form")
	var _add := FindButton(_form, "添加条目")
	Check(_add != null, "掉落池有添加按钮")
	if _add == null:
		return
	_add.pressed.emit()
	_loot = _store.GetData("loot")
	var _after: int = (_loot.get("starter", []) as Array).size()
	Check(_after == _before + 1, "添加条目后数组 +1")
	_form = page.get("form")
	var _removes := FindButtons(_form, "删除")
	Check(not _removes.is_empty(), "掉落条目有删除按钮")
	if not _removes.is_empty():
		_removes[_removes.size() - 1].pressed.emit()
		_loot = _store.GetData("loot")
		Check((_loot.get("starter", []) as Array).size() == _before, "删除条目后数组恢复")


func TestRefPopup() -> void:
	print("-- 引用多选")
	var _heroKey := RowKey(page, "heroes", "剑客")
	page.DebugSelectTable("heroes")
	page.DebugSelectRow(_heroKey)
	var _store: Variant = page.get("store")
	var _hero := FindRow(_store.GetData("heroes"), _heroKey)
	var _original: Array = (_hero.get("skills", []) as Array).duplicate(true)
	var _controls: Dictionary = page.get("fieldControls")
	var _pick: Button = _controls.get("skills")
	Check(_pick != null, "技能列表有选择按钮")
	if _pick == null:
		return
	_pick.pressed.emit()
	var _checks: Array = page.get("refPopupChecks")
	Check(not _checks.is_empty(), "弹窗里有多选项")
	if _checks.is_empty():
		return
	var _first: Dictionary = _checks[0]
	var _check: CheckBox = _first.get("check")
	_check.button_pressed = not _check.button_pressed
	page.call("ConfirmRefPopup")
	var _changed: Array = _hero.get("skills", [])
	Check(_changed != _original, "多选结果写回技能列表")
	_hero["skills"] = _original


func TestRefLevelConfig() -> void:
	print("-- 技能/装备配置逐行编辑")
	page.DebugSelectTable("items")
	var _itemKey := RowKeyByName("items", "剑客残片")
	page.DebugSelectRow(_itemKey)
	var _store: Variant = page.get("store")
	var _row := FindRow(_store.GetData("items"), _itemKey)
	var _before: Dictionary = (_row.get("skills", {}) as Dictionary).duplicate(true)
	var _rowsBox: VBoxContainer = page.get("fieldControls").get("skills")
	Check(_rowsBox != null, "技能配置行容器存在")
	if _rowsBox == null:
		return
	var _add := FindButton(_rowsBox.get_parent(), "添加")
	Check(_add != null, "技能配置有添加按钮")
	if _add != null:
		_add.pressed.emit()
		var _map: Dictionary = _row.get("skills", {})
		Check(_map.size() == 1, "添加后有一行")
		if not _map.is_empty():
			var _key := str(_map.keys()[0])
			Check(int(_map[_key]) == 1, "默认等级为 1")
			var _spin := FindSpin(_rowsBox)
			Check(_spin != null, "行里有等级 SpinBox")
			if _spin != null:
				_spin.value = 3
				Check(int(_map.get(_key, 0)) == 3, "等级写入")
			var _remove := FindButton(_rowsBox, "X")
			Check(_remove != null, "行尾有 X 删除")
			if _remove != null:
				_remove.pressed.emit()
				Check((_row.get("skills", {}) as Dictionary).is_empty(), "X 删除该行")
			_add.pressed.emit()
			_add.pressed.emit()
			var _clear := FindButton(_rowsBox.get_parent(), "清空")
			Check(_clear != null, "有清空按钮")
			if _clear != null:
				_clear.pressed.emit()
				var _dialog: ConfirmationDialog = page.get("confirmDialog")
				Check(_dialog != null and _dialog.dialog_text.contains("确定清空"), "清空前弹确认框")
				if _dialog != null:
					_dialog.confirmed.emit()
				Check((_row.get("skills", {}) as Dictionary).is_empty(), "确认后清空所有行")
	_row["skills"] = _before
	page.call("RebuildForm")


func FindSpin(node: Node) -> SpinBox:
	for _child in node.get_children():
		if _child is SpinBox:
			return _child as SpinBox
		var _found := FindSpin(_child)
		if _found != null:
			return _found
	return null


func TestValidate() -> void:
	print("-- 页面校验")
	page.DebugSelectTable("items")
	page.call("OnValidatePressed")
	Check(page.DebugErrorCount() == 0, "页面校验真实数据 0 错误")
	print("  校验问题总数（含警告）：%d" % page.DebugFindingCount())


func TestSaveThroughPage() -> void:
	print("-- 页面保存（临时目录）")
	RemoveDir(TEMP_DIR)
	if DirAccess.make_dir_recursive_absolute(TEMP_DIR) != OK:
		Check(false, "创建临时目录")
		return
	for _table in SCHEMA.AllTables():
		var _fileName := str(_table.get("path", "")).get_file()
		var _text := FileAccess.get_file_as_string("res://Assets/Config/data/" + _fileName)
		var _file := FileAccess.open(TEMP_DIR.path_join(_fileName), FileAccess.WRITE)
		if _file == null:
			Check(false, "复制 " + _fileName)
			return
		_file.store_string(_text)
		_file.close()
	var _tempStore := STORE.new(TEMP_DIR)
	var _loadResult: Dictionary = _tempStore.LoadAll()
	Check(bool(_loadResult.get("ok", false)), "临时目录读取成功")
	page.set("store", _tempStore)
	page.call("LoadStore", "items")
	# 改名验证用带 tag 的行：tag 为空时名称就是身份键，改名会让按名称的引用悬空，
	# 校验会（正确地）阻止保存；这不是本用例要测的“稳定 tag 不被名称覆盖”。
	var _itemKey := RowKeyByTag("items", "potionGreaterMana")
	page.DebugSelectRow(_itemKey)
	var _controls: Dictionary = page.get("fieldControls")
	var _nameEdit: LineEdit = _controls.get("name")
	Check(_nameEdit != null, "显示名称控件存在")
	if _nameEdit == null:
		RemoveDir(TEMP_DIR)
		return
	_nameEdit._text = "UI 保存测试"
	_nameEdit.emit_signal("text_changed", _nameEdit._text)
	Check(page.DebugDirtyTables().has("items"), "改显示名称后 items 标脏")
	var _typeStore: Variant = page.get("typeStore")
	_typeStore.SetEntry("items", "stats", "atk", "int")
	Check(_typeStore.dirty, "改类型后类型定义标脏")
	page.call("OnSavePressed")
	Check(page.DebugDirtyTables().is_empty(), "保存后脏标记清空")
	Check(not _typeStore.dirty, "保存后类型定义脏标记清空")
	Check(FileAccess.file_exists(TEMP_TYPES), "页面保存写入了 field_types.json")
	if FileAccess.file_exists(TEMP_TYPES):
		var _typeText := FileAccess.get_file_as_string(TEMP_TYPES)
		Check(_typeText.contains("\"atk\"") and _typeText.contains("\"type\": \"int\""), "类型文件里有 items.stats.atk = int")
	var _savedText := FileAccess.get_file_as_string(TEMP_DIR.path_join("items.json"))
	Check(_savedText.begins_with("[\n  {"), "页面保存沿用 2 空格缩进")
	var _savedJson := JSON.new()
	Check(_savedJson.parse(_savedText) == OK, "页面保存后的 items.json 可解析")
	var _savedName := ""
	var _savedTag := ""
	if _savedJson.parse(_savedText) == OK:
		for _row in (_savedJson.data as Array):
			if _row is Dictionary and str(_row.get("tag", "")) == _itemKey:
				_savedName = str(_row.get("name", ""))
				_savedTag = str(_row.get("tag", ""))
	Check(_savedName == "UI 保存测试", "页面保存写入了新显示名称")
	Check(_savedTag == "potionGreaterMana", "修改名称不覆盖稳定 tag 索引")
	var _bakPath := TEMP_DIR.path_join("items.json.bak")
	Check(FileAccess.file_exists(_bakPath), "页面保存生成了 .bak")
	if FileAccess.file_exists(_bakPath):
		Check(FileAccess.get_file_as_string(_bakPath).contains("剑客残片"), ".bak 是保存前的内容")
	RemoveDir(TEMP_DIR)


func RemoveDir(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var _dir := DirAccess.open(path)
	if _dir == null:
		return
	for _fileName in _dir.get_files():
		DirAccess.remove_absolute(path.path_join(_fileName))
	DirAccess.remove_absolute(path)


func RemoveFile(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


## 行键按当前数据口径取：有 tag 用 tag，否则用显示名称，最后退回行号 id。
func RowKey(node: Control, tableId: String, displayName: String) -> String:
	return RowKeyByStore(node, tableId, displayName)


func RowKeyByName(tableId: String, displayName: String) -> String:
	return RowKeyByStore(page, tableId, displayName)


func RowKeyByTag(tableId: String, tag: String) -> String:
	var _store: Variant = page.get("store")
	for _row in _store.GetData(tableId):
		if _row is Dictionary and str(_row.get("tag", "")).strip_edges() == tag:
			return SCHEMA.RowId(SCHEMA.GetTable(tableId), _row)
	return ""


func RowKeyByStore(node: Control, tableId: String, displayName: String) -> String:
	var _store: Variant = node.get("store")
	var _data: Array = _store.GetData(tableId)
	for _row in _data:
		if _row is Dictionary and str(_row.get("name", "")).strip_edges() == displayName:
			return SCHEMA.RowId(SCHEMA.GetTable(tableId), _row)
	return ""


func FindRow(rows: Array, rowId: String) -> Dictionary:
	for _row in rows:
		if not (_row is Dictionary):
			continue
		var _tag := str((_row as Dictionary).get("tag", "")).strip_edges()
		var _name := str((_row as Dictionary).get("name", "")).strip_edges()
		var _id := SCHEMA.IdText((_row as Dictionary).get("id", ""))
		if rowId == _tag or (_tag.is_empty() and rowId == _name) or rowId == _id:
			return _row
	return {}


func FindRows(statsBox: VBoxContainer) -> Array:
	var _rows: Array = []
	for _child in statsBox.get_children():
		if _child is VBoxContainer:
			_rows.append(_child)
	return _rows


func FindButton(node: Node, text: String) -> Button:
	var _buttons := FindButtons(node, text)
	return _buttons[0] if not _buttons.is_empty() else null


func FindButtons(node: Node, text: String) -> Array:
	var _result: Array = []
	for _child in node.get_children():
		if _child is Button and (_child as Button).text == text:
			_result.append(_child)
		_result.append_array(FindButtons(_child, text))
	return _result


func Finish() -> void:
	RemoveFile(TEMP_TYPES)
	RemoveFile(TEMP_TYPES + ".bak")
	print("")
	var _total := passCount + failCount
	if failCount == 0:
		print("RESULT: ALL PASS (%d/%d)" % [passCount, _total])
		quit(0)
	else:
		print("RESULT: FAIL (%d failed / %d checks)" % [failCount, _total])
		quit(1)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		failCount += 1
		print("  FAIL  " + label)
