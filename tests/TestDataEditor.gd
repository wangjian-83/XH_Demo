extends SceneTree

## 数据编辑器数据层自测：
##   - schema 覆盖 content/data 的全部顶层字段
##   - 真实数据校验 0 错误
##   - JSON 序列化往返不丢结构
##   - 临时目录保存 / .bak 备份 / 回读
##   - 负例：重复 ID，坏引用，坏掉落项都能被校验抓到
## 运行：godot --headless --path <项目> --script res://tests/TestDataEditor.gd

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const STORE := preload("res://Addons/DataEditor/DataStore.gd")
const VALIDATOR := preload("res://Addons/DataEditor/DataValidator.gd")
const TYPE_STORE := preload("res://Addons/DataEditor/FieldTypeStore.gd")

const TEMP_DIR := "user://dataEditorTest"
const TEMP_TYPES := "user://dataEditorTypesTest.json"

var passCount := 0
var failCount := 0


func _initialize() -> void:
	print("=== 数据编辑器 数据层自测 ===")
	var _store := STORE.new()
	var _loadResult: Dictionary = _store.LoadAll()
	var _tableCount := SCHEMA.AllTables().size()
	Check(bool(_loadResult.get("ok", false)), "全部 %d 张表读取成功（失败：%s）" % [_tableCount, str(_loadResult.get("errors", {}))])
	Check(_tableCount > 0, "schema 至少登记一张表")
	Check(_store.tables.size() == _tableCount, "内存表数量与 schema 一致（%d/%d）" % [_store.tables.size(), _tableCount])

	TestSchemaCoverage(_store)
	TestRealDataValidation(_store)
	TestCraftDoorRefs(_store)
	TestEnemyTeamRefs(_store)
	TestRoundtrip(_store)
	TestMakeRows()
	TestUniqueId()
	TestNegativeValidation(_store)
	TestTypeStore()
	TestTypedValidation(_store)
	TestSaveAndBackup(_store)

	print("")
	var _total := passCount + failCount
	if failCount == 0:
		print("RESULT: ALL PASS (%d/%d)" % [passCount, _total])
		quit(0)
	else:
		print("RESULT: FAIL (%d failed / %d checks)" % [failCount, _total])
		quit(1)


func TestSchemaCoverage(store: STORE) -> void:
	print("-- schema 覆盖")
	var _problems: Array = []
	for _table in SCHEMA.AllTables():
		var _tableId := str(_table.get("id", ""))
		var _data: Variant = store.tables.get(_tableId, null)
		if str(_table.get("kind", "")) == SCHEMA.KIND_DICT:
			continue
		if _data == null:
			continue
		var _known := SCHEMA.FieldMap(_table)
		var _rows: Array = [_data] if str(_table.get("kind", "")) == SCHEMA.KIND_SINGLE else _data
		for _row in _rows:
			if not (_row is Dictionary):
				continue
			for _key in (_row as Dictionary).keys():
				if not _known.has(str(_key)):
					_problems.append("%s.%s" % [_tableId, str(_key)])
	Check(_problems.is_empty(), "所有顶层字段都能在 schema 中找到（缺：%s）" % " / ".join(_problems))


func TestRealDataValidation(store: STORE) -> void:
	print("-- 真实数据校验")
	var _findings: Array = VALIDATOR.Validate(store.tables, store.baseDir)
	var _errors := VALIDATOR.CountLevel(_findings, VALIDATOR.LEVEL_ERROR)
	var _warnings := VALIDATOR.CountLevel(_findings, VALIDATOR.LEVEL_WARNING)
	for _finding in _findings:
		print("  [%s] %s / %s / %s：%s" % [
			str(_finding.get("level", "")),
			str(_finding.get("table", "")),
			str(_finding.get("row", "")),
			str(_finding.get("field", "")),
			str(_finding.get("message", "")),
		])
	print("  校验汇总：%d 错误，%d 警告" % [_errors, _warnings])
	Check(_errors == 0, "真实数据 0 错误")


func TestCraftDoorRefs(store: STORE) -> void:
	print("-- 制作门类引用")
	var _validFindings: Array = VALIDATOR.Validate(store.tables, store.baseDir)
	var _falseErrors := 0
	for _finding in _validFindings:
		if str(_finding.get("level", "")) == VALIDATOR.LEVEL_ERROR \
				and str(_finding.get("field", "")) == "door" \
				and str(_finding.get("message", "")).contains("craftDoors"):
			_falseErrors += 1
	Check(_falseErrors == 0, "合法制作门类 ID 不报引用错误（实际 %d）" % _falseErrors)

	var _broken: Dictionary = store.tables.duplicate(true)
	(_broken["enchantRecipes"][0] as Dictionary)["door"] = "missingDoor"
	var _brokenFindings: Array = VALIDATOR.Validate(_broken, store.baseDir)
	var _invalidFound := false
	for _finding in _brokenFindings:
		if str(_finding.get("field", "")) == "door" \
				and str(_finding.get("message", "")) == "引用不存在：craft_doors / missing_door":
			_invalidFound = true
	Check(_invalidFound, "不存在的制作门类 ID 仍报引用错误")


func TestEnemyTeamRefs(store: STORE) -> void:
	print("-- 敌人队伍引用")
	var _broken: Dictionary = store.tables.duplicate(true)
	var _team: Dictionary = _broken["enemies"][0]
	_team["leader"] = "missingLeader"
	_team["members"] = ["missingMember"]
	_team["memberMode"] = "random"
	_team["memberMin"] = 3
	_team["memberMax"] = 2
	_team["waves"] = {}
	var _findings: Array = VALIDATOR.Validate(_broken, store.baseDir)
	var _messages: Array = []
	for _finding in _findings:
		if str(_finding.get("table", "")) == "enemies":
			_messages.append(str(_finding.get("message", "")))
	var _joined := " | ".join(_messages)
	Check(_joined.contains("队长引用不存在"), "敌人队长按角色索引校验")
	Check(_joined.contains("队员引用不存在"), "敌人队员按角色索引校验")
	Check(_joined.contains("队员数量范围"), "敌人随机队员范围校验")
	Check(_joined.contains("波次必须是数组"), "敌人波次类型校验")


func TestRoundtrip(store: STORE) -> void:
	print("-- JSON 往返")
	var _failed: Array = []
	for _table in SCHEMA.AllTables():
		var _tableId := str(_table.get("id", ""))
		var _data: Variant = store.tables.get(_tableId, null)
		if _data == null:
			continue
		var _text := JSON.stringify(_data, "\t", false)
		var _parsed := JSON.new()
		if _parsed.parse(_text) != OK:
			_failed.append(_tableId + ":parse")
			continue
		SCHEMA.NormalizeIntData({_tableId: _parsed._data})
		var _again := JSON.stringify(_parsed._data, "\t", false)
		if _again != _text:
			_failed.append(_tableId + ":diff")
	Check(_failed.is_empty(), "%d 张表序列化往返一致（失败：%s）" % [SCHEMA.AllTables().size(), " / ".join(_failed)])


func TestMakeRows() -> void:
	print("-- 新建行默认值")
	var _failed: Array = []
	for _table in SCHEMA.AllTables():
		if str(_table.get("kind", "")) != SCHEMA.KIND_LIST:
			continue
		var _row := SCHEMA.MakeRow(_table)
		if not _row.has(str(_table.get("idKey", "id"))):
			_failed.append(str(_table.get("id", "")) + ":no_id")
			continue
		for _field in SCHEMA.AllFields(_table):
			if not _row.has(str(_field.get("key", ""))):
				_failed.append("%s.%s" % [str(_table.get("id", "")), str(_field.get("key", ""))])
	Check(_failed.is_empty(), "所有列表表的新建行键完整（缺：%s）" % " / ".join(_failed))


func TestUniqueId() -> void:
	print("-- 唯一 ID")
	var _existing := ["itemNew", "itemNew2", "itemNew4"]
	Check(SCHEMA.UniqueId("itemNew", _existing) == "itemNew3", "unique_id 填第一个空位")
	Check(SCHEMA.UniqueId("itemOther", _existing) == "itemOther", "unique_id 无冲突时保持原名")


func TestNegativeValidation(store: STORE) -> void:
	print("-- 负例校验")
	var _broken: Dictionary = store.tables.duplicate(true)
	var _items: Array = _broken["items"]
	_items.append((_items[0] as Dictionary).duplicate(true))
	(_items[0] as Dictionary)["grant"] = {"type": "skill", "skillId": "missingSkill"}
	_broken["loot"]["battleCommon"] = [{"id": "missingItem", "weight": 1}]
	var _findings: Array = VALIDATOR.Validate(_broken, store.baseDir)
	var _errors := VALIDATOR.CountLevel(_findings, VALIDATOR.LEVEL_ERROR)
	var _messages: Array = []
	for _finding in _findings:
		if str(_finding.get("level", "")) == VALIDATOR.LEVEL_ERROR:
			_messages.append(str(_finding.get("message", "")))
	var _joined := " | ".join(_messages)
	Check(_errors >= 3, "负例至少产生 3 个错误（实际 %d）" % _errors)
	Check(_joined.contains("重复 ID"), "抓到重复 ID")
	Check(_joined.contains("引用不存在：skills"), "抓到技能引用缺失")
	Check(_joined.contains("物品引用不存在"), "抓到掉落物品引用缺失")


func TestTypeStore() -> void:
	print("-- 字段类型定义存储")
	RemoveFile(TEMP_TYPES)
	RemoveFile(TEMP_TYPES + ".bak")
	var _types := TYPE_STORE.new(TEMP_TYPES)
	var _loadResult: Dictionary = _types.LoadTypes()
	Check(bool(_loadResult.get("ok", false)), "类型文件缺失时按空定义加载")
	_types.SetEntry("items", "stats", "atk", "int")
	_types.SetEntry("items", "stats", "tag", "enum", ["flame", "ice"])
	var _firstSave: Dictionary = _types.SaveTypes()
	Check(bool(_firstSave.get("ok", false)), "类型定义保存成功（%s）" % str(_firstSave.get("error", "")))
	Check(FileAccess.file_exists(TEMP_TYPES), "类型文件已生成")
	_types.SetEntry("items", "stats", "crit", "float")
	var _secondSave: Dictionary = _types.SaveTypes()
	Check(bool(_secondSave.get("ok", false)), "类型定义二次保存成功")
	Check(FileAccess.file_exists(TEMP_TYPES + ".bak"), "类型文件生成 .bak")
	var _reloaded := TYPE_STORE.new(TEMP_TYPES)
	_reloaded.LoadTypes()
	Check(_reloaded.TypeFor("items", "stats", "atk") == "int", "重读后 atk 类型为 int")
	Check(_reloaded.TypeFor("items", "stats", "crit") == "float", "重读后 crit 类型为 float")
	Check(_reloaded.OptionsFor("items", "stats", "tag") == ["flame", "ice"], "重读后 enum 选项保留")
	RemoveFile(TEMP_TYPES)
	RemoveFile(TEMP_TYPES + ".bak")


func TestTypedValidation(store: STORE) -> void:
	print("-- 类型感知校验")
	var _typed: Dictionary = store.tables.duplicate(true)
	var _items: Array = _typed["items"]
	for _row in _items:
		if _row is Dictionary and (_row as Dictionary).has("stats"):
			(_row as Dictionary)["stats"]["atk"] = "6"
	var _stringTypes := {"items": {"stats": {"atk": {"type": "string"}}}}
	var _stringFindings: Array = VALIDATOR.Validate(_typed, store.baseDir, _stringTypes)
	var _stringErrors := VALIDATOR.CountLevel(_stringFindings, VALIDATOR.LEVEL_ERROR)
	var _stringMessages := Messages(_stringFindings)
	var _statsErrors := 0
	for _finding in _stringFindings:
		if str(_finding.get("level", "")) == VALIDATOR.LEVEL_ERROR \
				and str(_finding.get("table", "")) == "items" \
				and str(_finding.get("field", "")) == "stats":
			_statsErrors += 1
	Check(_statsErrors == 0, "按 string 定义时字符串值不报错（实际 %d，全表其他错误 %d）" % [_statsErrors, _stringErrors])
	Check(_stringMessages.contains("运行时按数字读取"), "数值字段定义成 string 时给出运行时警告")

	var _enumTypes := {"items": {"stats": {"atk": {"type": "enum", "options": ["a", "b"]}}}}
	(_items[0] as Dictionary)["stats"]["atk"] = "c"
	var _enumFindings: Array = VALIDATOR.Validate(_typed, store.baseDir, _enumTypes)
	Check(Messages(_enumFindings).contains("不在 enum 选项内"), "enum 值不在选项内报错")

	var _intTypes := {"items": {"stats": {"atk": {"type": "int"}}}}
	(_items[0] as Dictionary)["stats"]["atk"] = 1.5
	var _intFindings: Array = VALIDATOR.Validate(_typed, store.baseDir, _intTypes)
	Check(Messages(_intFindings).contains("不是整数"), "int 定义拒绝小数")

	(_items[0] as Dictionary)["stats"]["atk"] = 1.5
	var _floatTypes := {"items": {"stats": {"atk": {"type": "float"}}}}
	var _floatFindings: Array = VALIDATOR.Validate(_typed, store.baseDir, _floatTypes)
	Check(not Messages(_floatFindings).contains("不是整数"), "float 定义接受小数")


func Messages(findings: Array) -> String:
	var _parts: Array = []
	for _finding in findings:
		_parts.append(str(_finding.get("message", "")))
	return " | ".join(_parts)


func RemoveFile(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func TestSaveAndBackup(store: STORE) -> void:
	print("-- 保存与备份")
	RemoveDir(TEMP_DIR)
	var _makeResult := DirAccess.make_dir_recursive_absolute(TEMP_DIR)
	Check(_makeResult == OK, "创建临时目录")
	for _table in SCHEMA.AllTables():
		var _fileName := str(_table.get("path", "")).get_file()
		var _source := "res://Assets/Config/data/" + _fileName
		var _target := TEMP_DIR.path_join(_fileName)
		var _text := FileAccess.get_file_as_string(_source)
		var _file := FileAccess.open(_target, FileAccess.WRITE)
		if _file == null:
			Check(false, "复制 " + _fileName)
			continue
		_file.store_string(_text)
		_file.close()
	var _tempStore := STORE.new(TEMP_DIR)
	var _loadResult: Dictionary = _tempStore.LoadAll()
	Check(bool(_loadResult.get("ok", false)), "临时目录读取成功")
	var _statuses: Array = _tempStore.GetData("statuses")
	if _statuses.is_empty():
		Check(false, "临时目录 statuses 非空")
		return
	var _first: Dictionary = _statuses[0]
	var _oldName := str(_first.get("name", ""))
	_first["name"] = "编辑器测试状态"
	var _saveResult: Dictionary = _tempStore.SaveTable("statuses")
	Check(bool(_saveResult.get("ok", false)), "保存 statuses（%s）" % str(_saveResult.get("error", "")))
	var _bakPath := TEMP_DIR.path_join("statuses.json.bak")
	Check(FileAccess.file_exists(_bakPath), ".bak 已生成")
	var _bakText := FileAccess.get_file_as_string(_bakPath) if FileAccess.file_exists(_bakPath) else ""
	Check(_bakText.contains(_oldName), ".bak 里是保存前的旧内容")
	var _savedText := FileAccess.get_file_as_string(TEMP_DIR.path_join("statuses.json"))
	var _savedJson := JSON.new()
	Check(_savedJson.parse(_savedText) == OK, "保存后的文件可解析")
	if _savedJson.parse(_savedText) == OK:
		var _savedRows: Array = _savedJson.data
		Check(str((_savedRows[0] as Dictionary).get("name", "")) == "编辑器测试状态", "保存后的内容是新值")
	var _reloaded := STORE.new(TEMP_DIR)
	_reloaded.LoadAll()
	var _reloadedStatuses: Array = _reloaded.GetData("statuses")
	Check(str((_reloadedStatuses[0] as Dictionary).get("name", "")) == "编辑器测试状态", "重新读取后仍是新值")

	var _same := true
	var _failedTables: Array = []
	for _table in SCHEMA.AllTables():
		var _tableId := str(_table.get("id", ""))
		var _before: Variant = _tempStore.GetData(_tableId).duplicate(true)
		var _saveAll: Dictionary = _tempStore.SaveTable(_tableId)
		if not bool(_saveAll.get("ok", false)):
			_failedTables.append(_tableId + ":save")
			_same = false
			continue
		var _fileName := str(_table.get("path", "")).get_file()
		var _text := FileAccess.get_file_as_string(TEMP_DIR.path_join(_fileName))
		var _parser := JSON.new()
		if _parser.parse(_text) != OK:
			_failedTables.append(_tableId + ":parse")
			_same = false
			continue
		SCHEMA.NormalizeIntData({_tableId: _parser.data})
		if JSON.stringify(_parser.data, "", false) != JSON.stringify(_before, "", false):
			_failedTables.append(_tableId + ":diff")
			_same = false
	Check(_same, "%d 张表保存后结构与数值不变（失败：%s）" % [SCHEMA.AllTables().size(), " / ".join(_failedTables)])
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


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		failCount += 1
		print("  FAIL  " + label)
