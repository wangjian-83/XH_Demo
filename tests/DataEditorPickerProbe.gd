extends SceneTree

## 数据编辑器下拉/图片字段探针：
##  1) icon/image 只显示图片按钮（不再有路径输入框）。
##  2) 单条引用改成可筛选下拉（QuestTargetPicker），按 id/tag/名称搜索并可选。
##  3) 下拉带「转到」，跳到目标表对应行。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/DataEditorPickerProbe.gd

const PAGE_SCRIPT := preload("res://Addons/DataEditor/DataEditorPage.gd")
const PICKER_SCRIPT := preload("res://Addons/DataEditor/QuestTargetPicker.gd")
const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const SRC_DIR := "res://Assets/Config/data"
const TMP_DIR := "user://probeEditorPicker"

var passCount := 0
var fail := 0
var firstFail := ""


func _initialize() -> void:
	Run()


func Run() -> void:
	DirAccess.make_dir_recursive_absolute(TMP_DIR)
	for _file in DirAccess.get_files_at(SRC_DIR):
		if _file.ends_with(".json") and not _file.ends_with(".bak"):
			DirAccess.copy_absolute(SRC_DIR.path_join(_file), TMP_DIR.path_join(_file))
	var _page: Control = PAGE_SCRIPT.new()
	_page.set("fieldTypesPath", TMP_DIR.path_join("fieldTypes.json"))
	get_root().add_child(_page)
	await process_frame
	_page.get("store").baseDir = TMP_DIR
	_page.call("LoadStore", "buildings")
	await process_frame
	Check(bool(_page.call("DebugSelectTable", "buildings")), "选中 buildings 表")
	await process_frame
	var _controls: Dictionary = _page.get("fieldControls")
	var _sprite = _controls.get("sprite", null)
	var _icon = _controls.get("icon", null)
	Check(_sprite is Button, "立绘字段是图片按钮（不是路径文本）")
	Check(_icon is Button, "图标字段是图片按钮（不是路径文本）")
	Check(_sprite is Button and not (_sprite is LineEdit), "立绘字段没有 LineEdit")
	CompletedStepImage(_sprite)

	Check(bool(_page.call("DebugSelectTable", "enchantRecipes")), "选中 enchant_recipes 表")
	await process_frame
	_controls = _page.get("fieldControls")
	var _outputPicker = _controls.get("output", null)
	var _bpPicker = _controls.get("blueprint", null)
	Check(_outputPicker is PICKER_SCRIPT, "单条引用渲染成可筛选下拉")
	Check(_bpPicker is PICKER_SCRIPT, "图纸引用渲染成可筛选下拉")
	if _bpPicker is PICKER_SCRIPT:
		var _picker := _bpPicker as Control
		var _jumpBtn = _picker.get("jumpButton")
		Check(_jumpBtn is Button and (_jumpBtn as Button).visible, "下拉带「转到」按钮")
		var _candidates: Array = _picker.get("candidates")
		var _targetKey := ""
		for _raw in _candidates:
			if _raw is Dictionary and not str((_raw as Dictionary).get("key", "")).is_empty():
				_targetKey = str((_raw as Dictionary).get("key", ""))
				break
		Check(not _targetKey.is_empty(), "下拉有可选目标")
		if not _targetKey.is_empty():
			var _pickedOk := bool(_picker.call("SelectByQuery", _targetKey))
			Check(_pickedOk, "按身份键筛选能定位（%s）" % _targetKey)
			await process_frame
			var _row: Variant = _page.call("CurrentRow")
			Check(_row is Dictionary and str((_row as Dictionary).get("blueprint", "")) == _targetKey,
				"筛选选中后写回引用值")
			_picker.emit_signal("JumpRequested", _targetKey)
			await process_frame
			Check(str(_page.get("currentTableId")) == "items", "「转到」跳到目标表")

	# 养成配置行（ref_level_map，items 表里的技能/心法/天赋/装备配置）：可筛选 + 转到。
	var _itemsTable: Dictionary = SCHEMA.GetTable("items")
	var _skillsField: Dictionary = {}
	for _field in SCHEMA.AllFields(_itemsTable):
		if str(_field.get("key", "")) == "skills":
			_skillsField = _field
	var _fakeRow := {"skills": {"skillTest": 1}}
	_page.call("BuildField", _itemsTable, _fakeRow, _skillsField)
	await process_frame
	var _configPickers: Array = []
	CollectPickers(_page.get("form"), _configPickers)
	var _configPicker = _configPickers[_configPickers.size() - 1] if not _configPickers.is_empty() else null
	Check(_configPicker != null, "养成配置行的下拉是可筛选下拉")
	Check(_configPicker != null and JumpVisible(_configPicker), "养成配置下拉带「转到」")

	# 采集产出（内容列表）：物品下拉可筛选 + 转到。
	var _digTable: Dictionary = SCHEMA.GetTable("dig")
	var _outputsField: Dictionary = {}
	for _field in SCHEMA.AllFields(_digTable):
		if str(_field.get("key", "")) == "outputs":
			_outputsField = _field
	var _fakeOutput := {"outputs": [{"item": "missingItem", "chance": 1.0,
		"quantityMode": "fixed", "min": 1, "max": 1, "quality": 1}]}
	_page.call("BuildField", _digTable, _fakeOutput, _outputsField)
	await process_frame
	var _gatherPickers: Array = []
	CollectPickers(_page.get("form"), _gatherPickers)
	var _gatherPicker = _gatherPickers[_gatherPickers.size() - 1] if not _gatherPickers.is_empty() else null
	Check(_gatherPicker != null, "采集产出内容列表是可筛选下拉")
	Check(_gatherPicker != null and JumpVisible(_gatherPicker), "采集产出下拉带「转到」")

	# 掉落池条目：物品下拉可筛选 + 转到。
	Check(bool(_page.call("DebugSelectTable", "loot")), "选中 loot 表")
	await process_frame
	var _lootPickers: Array = []
	CollectPickers(_page.get("form"), _lootPickers)
	var _lootPicker = _lootPickers[_lootPickers.size() - 1] if not _lootPickers.is_empty() else null
	Check(_lootPicker != null, "掉落池条目是可筛选下拉")
	Check(_lootPicker != null and JumpVisible(_lootPicker), "掉落池下拉带「转到」")

	# 队伍队长（hero_pick）：可筛选 + 转到。
	Check(bool(_page.call("DebugSelectTable", "enemies")), "选中 enemies 表")
	await process_frame
	var _leaderPicker = (_page.get("fieldControls") as Dictionary).get("leader", null)
	Check(_leaderPicker is PICKER_SCRIPT, "队长下拉是可筛选下拉")
	Check(_leaderPicker != null and JumpVisible(_leaderPicker), "队长下拉带「转到」")
	# AI 模板下拉（角色表）：同款可筛选下拉。
	Check(bool(_page.call("DebugSelectTable", "heroes")), "选中 heroes 表")
	await process_frame
	var _aiPicker = (_page.get("fieldControls") as Dictionary).get("ai", null)
	Check(_aiPicker is PICKER_SCRIPT, "AI 模板下拉也可筛选")
	Finish()


func CollectPickers(node: Node, out: Array) -> void:
	for _child in node.get_children():
		if _child.get_script() == PICKER_SCRIPT:
			out.append(_child)
		CollectPickers(_child, out)


func JumpVisible(picker: Variant) -> bool:
	if not (picker is Control):
		return false
	var _btn = (picker as Control).get("jumpButton")
	return _btn is Button and (_btn as Button).visible


func CompletedStepImage(sprite: Variant) -> void:
	if not (sprite is Button):
		return
	var _button := sprite as Button
	Check(_button.icon != null or _button.text == "选图", "立绘按钮有图片（或空值提示）")
	Check(_button.tooltip_text.begins_with("点击"), "图片按钮提示点击换图")


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL  " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	if not firstFail.is_empty():
		print("FIRST FAIL: " + firstFail)
	quit(0 if fail == 0 else 1)