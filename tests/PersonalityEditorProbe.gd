extends Node

## 性格库规则编辑器（3.3）：
##   1) 单例表登记与两页签：性格维度 / NPC 分数；
##   2) 改维度名、加维度（int id 递增）；
##   3) NPC 分数卡片按维度逐行数值框，改分写回 int 维度 id / int 值；
##   4) 保存写盘回读一致（真实表只读副本，不碰源文件）。

const PAGE_SCRIPT := preload("res://Addons/DataEditor/DataEditorPage.gd")
const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const SRC_DIR := "res://Assets/Config/data"
const TMP_DIR := "user://probePersonalityEditor"
const TMP_TYPES := "user://probePersonalityEditorTypes.json"

var passCount := 0
var fail := 0
var firstFail := ""
var page: Control = null


func _ready() -> void:
	RemoveDir(TMP_DIR)
	DirAccess.make_dir_recursive_absolute(TMP_DIR)
	for _file in DirAccess.get_files_at(SRC_DIR):
		if _file.ends_with(".json") and not _file.ends_with(".bak"):
			DirAccess.copy_absolute(SRC_DIR.path_join(_file), TMP_DIR.path_join(_file))
	RemoveFile(TMP_TYPES)
	page = PAGE_SCRIPT.new() as Control
	page.set("fieldTypesPath", TMP_TYPES)
	add_child(page)
	await get_tree().process_frame
	page.get("store").baseDir = TMP_DIR
	page.call("LoadStore", "personality")
	await get_tree().process_frame
	Run.call_deferred()


func Run() -> void:
	var _ids: Array = SCHEMA.TableIds()
	Check(_ids.has("personality"), "DataSchema 登记 personality 表")
	var _table: Dictionary = SCHEMA.GetTable("personality")
	Check(str(_table.get("kind", "")) == SCHEMA.KIND_SINGLE, "personality 是单例表")
	Check(str(_table.get("editor", "")) == "personality", "personality 走专用表单")
	Check(page.call("DebugSelectTable", "personality"), "选中 personality 表")
	await get_tree().process_frame
	Check(not page.get("store").loadErrors.has("personality"), "personality 读取无错")
	var _rules: Dictionary = page.get("store").GetData("personality")
	Check(_rules.get("axes", null) is Array and (_rules["axes"] as Array).size() == 3,
		"性格维度是数组（%d）" % ((_rules.get("axes", []) as Array).size()))
	Check(_rules.get("scores", null) is Array and (_rules["scores"] as Array).size() == 13,
		"NPC 分数是数组（%d）" % ((_rules.get("scores", []) as Array).size()))
	Check(FindButton(page.get("formFooter"), "性格维度（3）") != null, "底栏有性格维度页签")
	Check(FindButton(page.get("formFooter"), "NPC 分数（13）") != null, "底栏有 NPC 分数页签")
	# 维度页：改名 + 添加维度
	var _axisNameEdit := FindLineEditText(page.get("form"), "文雅")
	Check(_axisNameEdit != null, "维度卡片名称输入框")
	if _axisNameEdit != null:
		_axisNameEdit.text = "雅致"
		_axisNameEdit.text_changed.emit("雅致")
		await get_tree().process_frame
		Check(str((_rules["axes"] as Array)[0].get("name", "")) == "雅致",
			"改维度名写回数据（%s）" % str((_rules["axes"] as Array)[0].get("name", "")))
	var _addAxis := FindButton(page.get("formFooter"), "添加维度")
	Check(_addAxis != null, "维度页有添加维度按钮")
	if _addAxis != null:
		_addAxis.pressed.emit()
		await get_tree().process_frame
		var _dlg: AcceptDialog = page.get("textDialog")
		var _edit: LineEdit = page.get("textDialogEdit")
		Check(_dlg != null and _edit != null, "添加维度弹出输入框")
		if _dlg != null and _edit != null:
			_edit.text = "好奇"
			_dlg.confirmed.emit()
			await get_tree().process_frame
			await get_tree().process_frame
		Check((_rules["axes"] as Array).size() == 4
			and int((_rules["axes"] as Array)[3].get("id", 0)) == 4
			and str((_rules["axes"] as Array)[3].get("name", "")) == "好奇",
			"添加维度给 int id 并追加（%s）" % str((_rules["axes"] as Array)[3]))
	# NPC 分数页：逐行数值框 + 改分写回
	(FindButton(page.get("formFooter"), "NPC 分数（13）") as Button).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	Check(page.get("ruleTab") == "personalityScores", "点页签切到 NPC 分数页")
	var _spins := FindAllSpinBoxes(page.get("form"))
	Check(_spins.size() == 13 * 4, "13 个 NPC × 4 维度逐行数值框（%d）" % _spins.size())
	if not _spins.is_empty():
		var _firstSpin: SpinBox = _spins[0]
		Check(is_equal_approx(_firstSpin.value, 55.0), "NPC 1 文雅初值 55（%s）" % str(_firstSpin.value))
		_firstSpin.value = 70.0
		_firstSpin.value_changed.emit(70.0)
		await get_tree().process_frame
		var _row0: Dictionary = (_rules["scores"] as Array)[0]
		var _map: Dictionary = page.call("PersonalityScoreMap", _row0)
		Check(int(_map.get(1, 0)) == 70, "改分写回维度 1（%s）" % str(_map))
		Check(int(_map.get(2, 0)) == 85 and int(_map.get(3, 0)) == 55,
			"其余维度分保持不变（%s）" % str(_map))
	# 保存写盘回读
	page.call("OnSavePressed")
	await get_tree().process_frame
	await get_tree().process_frame
	var _saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(TMP_DIR.path_join("personality.json")))
	Check(_saved is Dictionary, "保存后 personality.json 可解析")
	if _saved is Dictionary:
		var _savedRules: Dictionary = _saved
		Check(_savedRules.get("axes", null) is Array and (_savedRules["axes"] as Array).size() == 4,
			"保存保留新增维度（%d）" % ((_savedRules.get("axes", []) as Array).size()))
		var _savedScores: Array = _savedRules.get("scores", [])
		if _savedScores.size() > 0:
			var _savedMap: Dictionary = page.call("PersonalityScoreMap", _savedScores[0])
			Check(int(_savedMap.get(1, 0)) == 70, "保存保留 NPC 分数修改（%s）" % str(_savedMap))
	Finish()


func FindButton(node: Node, text: String) -> Button:
	if node == null:
		return null
	if node is Button and str((node as Button).text).strip_edges() == text:
		return node as Button
	for _child in node.get_children():
		var _found := FindButton(_child, text)
		if _found != null:
			return _found
	return null


func FindLineEditText(node: Node, text: String) -> LineEdit:
	if node == null:
		return null
	if node is LineEdit and str((node as LineEdit).text) == text:
		return node as LineEdit
	for _child in node.get_children():
		var _found := FindLineEditText(_child, text)
		if _found != null:
			return _found
	return null


func FindAllSpinBoxes(node: Node) -> Array:
	var _out: Array = []
	if node == null:
		return _out
	if node is SpinBox:
		_out.append(node)
	for _child in node.get_children():
		_out.append_array(FindAllSpinBoxes(_child))
	return _out


func RemoveDir(path: String) -> void:
	var _abs := ProjectSettings.globalize_path(path)
	var _dir := DirAccess.open(_abs)
	if _dir == null:
		return
	for _file in _dir.get_files():
		DirAccess.remove_absolute(_abs.path_join(_file))
	DirAccess.remove_absolute(_abs)


func RemoveFile(path: String) -> void:
	var _abs := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(_abs):
		DirAccess.remove_absolute(_abs)


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("  FAIL  %s%s" % [label, "" if detail.is_empty() else "  [" + detail + "]"])


func Finish() -> void:
	print("")
	if not firstFail.is_empty():
		print("first_fail: " + firstFail)
	var _total := passCount + fail
	if fail == 0:
		print("RESULT: ALL PASS (%d/%d)" % [passCount, _total])
		get_tree().quit(0)
	else:
		print("RESULT: FAIL (%d failed / %d checks)" % [fail, _total])
		get_tree().quit(1)
