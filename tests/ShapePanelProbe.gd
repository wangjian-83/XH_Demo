extends Node

## 数据编辑器交互画布探针：选建筑/资源行 -> 画布载入该行立绘 -> 刷格写回 row["interact"]。
## 运行：godot --headless --path <项目> res://tests/ShapePanelProbe.tscn

const PAGE_SCRIPT := preload("res://Addons/DataEditor/DataEditorPage.gd")
const CANVAS_SCRIPT := preload("res://Addons/DataEditor/InteractShapeCanvas.gd")
const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const VALIDATOR := preload("res://Addons/DataEditor/DataValidator.gd")

var passed := 0
var failed := 0
var done := false


func _process(_delta: float) -> void:
	if done:
		return
	done = true
	Run()


func Run() -> void:
	var _box := Control.new()
	_box.size = Vector2(900, 1400)
	add_child(_box)
	var _page = PAGE_SCRIPT.new()
	_box.add_child(_page)
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await get_tree().process_frame
	await get_tree().process_frame

	_page.SelectTable("resources")
	await get_tree().process_frame
	Check(str(_page.currentTableId) == "resources", "能切到资源表")
	Check(str(_page.currentRowId) == "mine", "资源表默认选中矿洞（tag）")
	var _mineRow: Dictionary = _page.CurrentRow()
	Check(str(_mineRow.get("tag", "")) == "mine", "矿洞行 tag=mine")
	Check(int(_mineRow.get("id", 0)) == 1, "矿洞行 ID=1（行号）")
	Check(_page.rowList.get_item_text(0).begins_with("1") and _page.rowList.get_item_text(0).contains("矿洞"), "列表显示行号 1 + 矿洞")
	var _mineCanvas = FindCanvas(_page)
	Check(_mineCanvas != null, "矿洞行出现交互画布")
	if _mineCanvas != null:
		Check(_mineCanvas.get("texture") != null, "矿洞画布载入立绘")
		Check(str(_mineCanvas.get("kind")) == "mine", "矿洞画布尺寸档=mine")

	_page.SelectTable("buildings")
	await get_tree().process_frame
	Check(str(_page.currentRowId) == "inn", "建筑表默认选中客栈（tag）")
	var _innRow: Dictionary = _page.CurrentRow()
	Check(str(_innRow.get("tag", "")) == "inn", "客栈行 tag=inn")
	Check(int(_innRow.get("id", 0)) == 1, "客栈行 ID=1（行号）")
	var _tagEdit = _page.fieldControls.get("tag")
	Check(_tagEdit is LineEdit and (_tagEdit as LineEdit).text == "inn", "表单有可编辑 Tag 字段")
	var _hasSaveCurrent := false
	for _button in _page.find_children("*", "Button", true, false):
		if _button is Button and (_button as Button).text == "保存当前":
			_hasSaveCurrent = true
			break
	Check(_hasSaveCurrent, "有「保存当前」按钮")
	var _innCanvas = FindCanvas(_page)
	Check(_innCanvas != null, "建筑行出现交互画布")
	if _innCanvas == null:
		Finish()
		return
	Check(_innCanvas.get("texture") != null, "客栈画布载入立绘")
	Check(str(_innCanvas.get("kind")) == "prop", "客栈画布尺寸档=prop")
	Check(_innCanvas.size.x > 200.0 and _innCanvas.size.y >= 300.0,
		"画布拿到实际尺寸 %s" % str(_innCanvas.size))
	Check(str(_innCanvas.Trigger()) == "mouse", "默认触发方式 mouse")
	Check(is_equal_approx(_innCanvas.InteractRange(), 3.0)
		and is_equal_approx(_innCanvas.ClickRange(), 2.0), "默认双半径 3/2")

	_innCanvas.SetMode(1)
	_innCanvas.Paint(Vector2i(0, 0))
	_innCanvas.SetMode(0)
	_innCanvas.Paint(Vector2i(0, 1))
	var _row: Dictionary = _page.CurrentRow()
	var _interact: Variant = _row.get("interact", {})
	Check(_interact is Dictionary, "刷完写回 row[\"interact\"]")
	if _interact is Dictionary:
		Check(SHAPES.BlockedOf(_interact).has(Vector2i(0, 0)), "障碍格写回行")
		Check(SHAPES.PointOf(_interact) == Vector2i(0, 1), "交互点写回行")
	Check(str(_row.get("trigger", "")) == "mouse", "触发方式在行顶层")
	Check(is_equal_approx(float(_row.get("interactRange", 0.0)), 3.0)
		and is_equal_approx(float(_row.get("clickRange", 0.0)), 2.0), "双半径在行顶层")
	Check(bool(_page.dirty.get("buildings", false)), "建筑表被标脏")

	var _findings: Array = VALIDATOR.Validate(_page.store.tables, _page.store.baseDir, {})
	var _errorCount := VALIDATOR.CountLevel(_findings, VALIDATOR.LEVEL_ERROR)
	var _warningCount := VALIDATOR.CountLevel(_findings, VALIDATOR.LEVEL_WARNING)
	print("  INFO validate errors=%d warnings=%d" % [_errorCount, _warningCount])
	var _shown := 0
	for _finding in _findings:
		if str(_finding.get("level", "")) == VALIDATOR.LEVEL_ERROR and _shown < 15:
			print("   ERR %s/%s/%s %s" % [_finding.get("table", ""), _finding.get("row", ""), _finding.get("field", ""), _finding.get("message", "")])
			_shown += 1
	Check(_errorCount == 0, "数据校验 0 错误")

	_page.queue_free()
	Finish()


func FindCanvas(node: Node):
	if node.get_script() == CANVAS_SCRIPT:
		return node
	for _child in node.get_children():
		var _found = FindCanvas(_child)
		if _found != null:
			return _found
	return null


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)


func Check(ok: bool, message: String) -> void:
	if ok:
		passed += 1
		print("  ok %s" % message)
	else:
		failed += 1
		print("  FAIL %s" % message)
