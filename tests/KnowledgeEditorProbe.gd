extends Node

## 知识库规则编辑器（3.2 类别化）：
##   1) 单例表单三页签：知识类别 / 知识条目 / NPC 掌握；
##   2) 类别可改名、加类别（int id 递增）；
##   3) 条目卡片带类别下拉（选项来自类别表，值 int id）；
##   4) NPC 掌握弹框按类别逐行选条目（筛选、写回 int 索引、同步摘要）；
##   5) 保存写盘回读一致（真实表只读副本，不碰源文件）。

const PAGE_SCRIPT := preload("res://Addons/DataEditor/DataEditorPage.gd")
const SRC_DIR := "res://Assets/Config/data"
const TMP_DIR := "user://probeKnowledgeEditor"
const TMP_TYPES := "user://probeKnowledgeEditorTypes.json"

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
	page.call("LoadStore", "knowledge")
	await get_tree().process_frame
	Run.call_deferred()


func Run() -> void:
	Check(page.call("DebugSelectTable", "knowledge"), "选中 knowledge 表")
	await get_tree().process_frame
	Check(not page.get("store").loadErrors.has("knowledge"), "knowledge 读取无错")
	var _rules: Dictionary = page.get("store").GetData("knowledge")
	Check(_rules.get("types", null) is Array and (_rules["types"] as Array).size() == 3,
		"类别是数组（%s）" % str((_rules.get("types", []) as Array).size()))
	Check(_rules.get("knowledge", null) is Array and (_rules["knowledge"] as Array).size() == 6,
		"条目是数组（%s）" % str((_rules.get("knowledge", []) as Array).size()))
	Check(_rules.get("knowers", null) is Array and (_rules["knowers"] as Array).size() == 8,
		"NPC 索引是数组（%s）" % str((_rules.get("knowers", []) as Array).size()))
	# 三页签
	Check(FindButton(page.get("formFooter"), "知识类别（3）") != null, "底栏有知识类别页签")
	Check(FindButton(page.get("formFooter"), "知识条目（6）") != null, "底栏有知识条目页签")
	Check(FindButton(page.get("formFooter"), "NPC 掌握（8）") != null, "底栏有 NPC 掌握页签")
	# 知识类别页：改名 + 添加类别（int id 递增）
	(FindButton(page.get("formFooter"), "知识类别（3）") as Button).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	Check(page.get("ruleTab") == "knowledgeTypes", "点页签切到知识类别页")
	var _typeNameEdit := FindLineEditText(page.get("form"), "本地传闻")
	Check(_typeNameEdit != null, "类别卡片有名称输入框")
	if _typeNameEdit != null:
		_typeNameEdit.text = "小镇传闻"
		_typeNameEdit.text_changed.emit("小镇传闻")
		await get_tree().process_frame
		Check(str((_rules["types"] as Array)[0].get("name", "")) == "小镇传闻",
			"改类别名写回数据（%s）" % str((_rules["types"] as Array)[0].get("name", "")))
		_typeNameEdit.text = "本地传闻"
		_typeNameEdit.text_changed.emit("本地传闻")
		await get_tree().process_frame
	var _addType := FindButton(page.get("formFooter"), "添加类别")
	Check(_addType != null, "类别页有添加类别按钮")
	if _addType != null:
		_addType.pressed.emit()
		await get_tree().process_frame
		var _dlg: AcceptDialog = page.get("textDialog")
		var _edit: LineEdit = page.get("textDialogEdit")
		Check(_dlg != null and _edit != null, "添加类别弹出输入框")
		if _dlg != null and _edit != null:
			_edit.text = "情诗"
			_dlg.confirmed.emit()
			await get_tree().process_frame
			await get_tree().process_frame
		Check((_rules["types"] as Array).size() == 4
			and int((_rules["types"] as Array)[3].get("id", 0)) == 4
			and str((_rules["types"] as Array)[3].get("name", "")) == "情诗",
			"添加类别给 int id 并追加（%s）" % str((_rules["types"] as Array)[3]))
	# 知识条目页：类别下拉选项值与 int id 一致
	(FindButton(page.get("formFooter"), "知识条目（6）") as Button).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	Check(page.get("ruleTab") == "knowledgeItems", "点页签切到知识条目页")
	var _picks := FindAllOptionButtons(page.get("form"))
	Check(_picks.size() == 6, "每个条目卡片有一个类别下拉（%d）" % _picks.size())
	if not _picks.is_empty():
		var _firstPick: OptionButton = _picks[0]
		Check(_firstPick.item_count == 5, "类别下拉含未选 + 4 类（%d）" % _firstPick.item_count)
		Check(int(_firstPick.get_item_metadata(1)) == 1 and str(_firstPick.get_item_text(1)) == "本地传闻",
			"类别下拉值是 int id、文字是名称（%s=%s）" % [
				str(_firstPick.get_item_metadata(1)), str(_firstPick.get_item_text(1))])
		Check(_firstPick.selected >= 0 and int(_firstPick.get_item_metadata(_firstPick.selected)) == 1,
			"首个条目的当前类别为本地传闻")
	# 条目权重编辑：性格/情绪维度逐行数值框，改一个写回该条目的 weights
	var _spins := FindAllSpinBoxes(page.get("form"))
	Check(_spins.size() >= 42, "条目权重按维度逐行生成数值框（%d）" % _spins.size())
	if not _spins.is_empty():
		var _firstSpin: SpinBox = _spins[0]
		_firstSpin.value = 1.0
		_firstSpin.value_changed.emit(1.0)
		await get_tree().process_frame
		var _itemWeights: Variant = ((_rules["knowledge"] as Array)[0] as Dictionary).get("weights", {})
		Check(_itemWeights is Dictionary and is_equal_approx(float((_itemWeights as Dictionary).get("personality.1", 0.0)), 1.0),
			"改条目权重写回 weights（%s）" % str(_itemWeights))
	# NPC 掌握页：按类别选条目、筛选、写回 int 索引
	(FindButton(page.get("formFooter"), "NPC 掌握（8）") as Button).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	Check(page.get("ruleTab") == "knowers", "点页签切到 NPC 掌握页")
	var _summaryBtn := FindButtonPrefix(page.get("form"), "已会")
	Check(_summaryBtn != null, "NPC 卡片有已会摘要按钮")
	if _summaryBtn != null:
		_summaryBtn.pressed.emit()
		await get_tree().process_frame
		await get_tree().process_frame
		var _popup: PopupPanel = page.get("knowerItemsPopup")
		Check(_popup != null, "点摘要按钮打开类别索引弹框")
		var _rows: VBoxContainer = page.get("knowerItemsList")
		Check(_rows != null and _rows.get_child_count() == 4,
			"弹框按类别逐行（%d 行）" % (_rows.get_child_count() if _rows != null else 0))
		# 筛选「人物」只剩 1 行
		var _filter: LineEdit = page.get("knowerItemsFilter")
		if _filter != null:
			_filter.text = "人物"
			_filter.text_changed.emit("人物")
			await get_tree().process_frame
			await get_tree().process_frame
			Check(_rows.get_child_count() == 1, "筛选按类别/条目名过滤（%d 行）" % _rows.get_child_count())
			_filter.text = ""
			_filter.text_changed.emit("")
			await get_tree().process_frame
			await get_tree().process_frame
		Check(_rows.get_child_count() == 4, "清空筛选恢复全部类别")
		if _rows.get_child_count() >= 1:
			var _firstBlock: Node = _rows.get_child(0)
			var _checks := FindCheckBoxes(_firstBlock)
			Check(_checks.size() == 2, "本地传闻类别列出两条候选勾选框（%d）" % _checks.size())
			Check(_checks.size() == 2 and (_checks[0] as CheckBox).button_pressed
				and (_checks[1] as CheckBox).button_pressed,
				"第 1 个 NPC 的本地传闻已勾选 [1, 5]")
			# 取消「客栈在哪」的勾 -> 候选只剩庙里的传闻
			for _rawCheck in _checks:
				var _check := _rawCheck as CheckBox
				if _check != null and _check.text == "客栈在哪":
					_check.button_pressed = false
					_check.toggled.emit(false)
					break
			await get_tree().process_frame
			var _row1: Dictionary = (_rules["knowers"] as Array)[0]
			var _map: Dictionary = page.call("KnowledgeKnowerMap", _row1)
			Check(_map.get(1, []) == [5], "取消勾选写回候选数组（%s）" % str(_map))
			Check(str((_summaryBtn as Button).text).contains("庙里的传闻"),
				"摘要按钮跟着更新（%s）" % (_summaryBtn as Button).text)
		(_popup as PopupPanel).hide()
	# 保存写盘回读：临时目录副本
	page.call("OnSavePressed")
	await get_tree().process_frame
	await get_tree().process_frame
	var _saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(TMP_DIR.path_join("knowledge.json")))
	Check(_saved is Dictionary, "保存后 knowledge.json 可解析")
	if _saved is Dictionary:
		var _savedRules: Dictionary = _saved
		Check(_savedRules.get("types", null) is Array and (_savedRules["types"] as Array).size() == 4,
			"保存保留新增类别（%d）" % ((_savedRules.get("types", []) as Array).size()))
		var _savedKnowers: Array = _savedRules.get("knowers", [])
		Check(_savedKnowers.size() == 8, "保存保留 NPC 索引行")
		if _savedKnowers.size() > 0:
			var _savedMap: Dictionary = page.call("KnowledgeKnowerMap", _savedKnowers[0])
			Check(_savedMap.get(1, []) == [5], "保存保留 NPC 候选选择（%s）" % str(_savedMap))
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


func FindButtonPrefix(node: Node, prefix: String) -> Button:
	if node == null:
		return null
	if node is Button and str((node as Button).text).strip_edges().begins_with(prefix):
		return node as Button
	for _child in node.get_children():
		var _found := FindButtonPrefix(_child, prefix)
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


func FindAllOptionButtons(node: Node) -> Array:
	var _out: Array = []
	if node == null:
		return _out
	if node is OptionButton:
		_out.append(node)
	for _child in node.get_children():
		_out.append_array(FindAllOptionButtons(_child))
	return _out


func FindAllSpinBoxes(node: Node) -> Array:
	var _out: Array = []
	if node == null:
		return _out
	if node is SpinBox:
		_out.append(node)
	for _child in node.get_children():
		_out.append_array(FindAllSpinBoxes(_child))
	return _out


func FindCheckBoxes(node: Node) -> Array:
	var _out: Array = []
	if node == null:
		return _out
	if node is CheckBox:
		_out.append(node)
	for _child in node.get_children():
		_out.append_array(FindCheckBoxes(_child))
	return _out


func FindFirstOption(node: Node) -> OptionButton:
	if node == null:
		return null
	if node is OptionButton:
		return node as OptionButton
	for _child in node.get_children():
		var _found := FindFirstOption(_child)
		if _found != null:
			return _found
	return null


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
