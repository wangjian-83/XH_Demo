extends SceneTree

## 临时：验证数据编辑器"保存当前"按钮链路（画布刷格 -> 标脏 -> 写盘 -> 回读）。

const PAGE_SCRIPT := preload("res://Addons/DataEditor/DataEditorPage.gd")
const SRC_DIR := "res://Assets/Config/data"
const TMP_DIR := "user://probeEditorSave"
const TMP_TYPES := "user://probeEditorSaveTypes.json"

var passCount := 0
var fail := 0
var page: Control = null


func _initialize() -> void:
	RemoveDir(TMP_DIR)
	DirAccess.make_dir_recursive_absolute(TMP_DIR)
	for _file in DirAccess.get_files_at(SRC_DIR):
		if _file.ends_with(".json") and not _file.ends_with(".bak"):
			DirAccess.copy_absolute(SRC_DIR.path_join(_file), TMP_DIR.path_join(_file))
	# 造一条“老格点 + 已存立绘尺寸，没有 UV”的行：加载时必须先套 600x420 再读点，
	# 否则点会按自动尺寸反推 UV，再被 600 的图拽走（用户 11-05 的复报）。
	var _seedRows := ReadRows(TMP_DIR.path_join("buildings.json"))
	for _raw in _seedRows:
		if _raw is Dictionary and str((_raw as Dictionary).get("variant", "")) == "temple":
			var _seedRow: Dictionary = _raw
			_seedRow["interact"] = {"point": [1.5, -0.5], "blocked": [], "passage": []}
			_seedRow.erase("clickPoint")
			_seedRow["artWidth"] = 500.0
			_seedRow["artHeight"] = 350.0
	var _seedFile := FileAccess.open(TMP_DIR.path_join("buildings.json"), FileAccess.WRITE)
	if _seedFile != null:
		_seedFile.store_string(JSON.stringify(_seedRows, "  ", false))
		_seedFile.close()
	RemoveFile(TMP_TYPES)
	page = PAGE_SCRIPT.new() as Control
	page.set("fieldTypesPath", TMP_TYPES)
	get_root().add_child(page)
	await process_frame
	page.get("store").baseDir = TMP_DIR
	page.call("LoadStore", "buildings")
	await process_frame
	Check(page.call("DebugSelectTable", "buildings"), "选中 buildings 表")
	Check(page.call("DebugSelectRow", "供箱"), "选中供箱行 variant=temple")
	await process_frame
	var _canvas = page.get("interactCanvas")
	Check(_canvas != null, "画布已建")
	if _canvas == null:
		Finish()
		return
	var _row: Dictionary = page.call("CurrentRow")
	var _loadedPoint: Variant = _canvas.CurrentPoint()
	Check(_loadedPoint is Vector2
		and (_loadedPoint as Vector2).distance_to(Vector2(1.5, -0.5)) < 0.01,
		"老格点在 500 立绘下不跳（实际 %s）" % str(_loadedPoint))
	var _before: Array = (_row.get("interact", {}) as Dictionary).get("passage", [])
	Check(not _canvas.GetShape().is_empty(), "画布有形状")
	_canvas.SetMode(2)
	_canvas.Paint(Vector2i(0, 2))
	await process_frame
	var _after: Array = (_row.get("interact", {}) as Dictionary).get("passage", [])
	Check(_after.has([0, 2]), "画布蓝格写回行数据")
	Check(_after.size() >= _before.size(), "蓝格没有被丢")
	Check(bool(page.get("dirty").has("buildings")), "画布编辑标记 dirty")
	# 立绘尺寸控件：改 X=600（锁比例），应写进行的 art_width/art_height 并标脏。
	var _spins: Array = []
	CollectSpinBoxes(page.get("form"), _spins)
	var _xSpin: SpinBox = null
	var _ySpin: SpinBox = null
	for _raw in _spins:
		var _spin := _raw as SpinBox
		if str(_spin.suffix).strip_edges() == "X":
			_xSpin = _spin
		elif str(_spin.suffix).strip_edges() == "Y":
			_ySpin = _spin
	Check(_xSpin != null and _ySpin != null, "立绘尺寸 X/Y 控件存在")
	if _xSpin != null:
		_xSpin.value = 600.0
		await process_frame
		var _artW := float(_row.get("artWidth", 0.0))
		var _artH := float(_row.get("artHeight", 0.0))
		Check(is_equal_approx(_artW, 600.0), "立绘 X=600 写回行 art_width（实际 %.1f）" % _artW)
		Check(_artH > 0.0, "锁比例时 art_height 跟随（实际 %.1f）" % _artH)
	var _pointBeforeSave: Variant = _canvas.CurrentPoint()
	var _btn: Button = page.get("saveCurrentButton")
	Check(_btn != null and not _btn.disabled, "保存当前按钮可点")
	page.call("OnSaveCurrentPressed")
	await process_frame
	var _saved := ReadRows(TMP_DIR.path_join("buildings.json"))
	var _savedRow: Dictionary = {}
	for _raw in _saved:
		if _raw is Dictionary and str((_raw as Dictionary).get("variant", "")) == "temple":
			_savedRow = _raw
	var _savedPassage: Array = (_savedRow.get("interact", {}) as Dictionary).get("passage", [])
	Check(HasCell(_savedPassage, 0, 2), "落盘文件里庙宇蓝格包含 [0,2]")
	Check(is_equal_approx(float(_savedRow.get("artWidth", 0.0)), 600.0),
		"落盘文件里 art_width=600（实际 %.1f）" % float(_savedRow.get("artWidth", 0.0)))
	Check(FileAccess.file_exists(TMP_DIR.path_join("buildings.json.bak")), "写盘前备份 .bak")
	var _savedShape: Dictionary = _savedRow.get("interact", {})
	Check(_savedShape.get("pointUv") is Array, "落盘 interact 带 point_uv")
	# 保存会重建表单：重新读一遍行，尺寸和交互点都要跟保存前一致。
	var _canvas2 = page.get("interactCanvas")
	var _reloadedSpins: Array = []
	CollectSpinBoxes(page.get("form"), _reloadedSpins)
	var _reloadX: SpinBox = null
	for _raw in _reloadedSpins:
		var _spin := _raw as SpinBox
		if str(_spin.suffix).strip_edges() == "X":
			_reloadX = _spin
	Check(_reloadX != null and is_equal_approx(_reloadX.value, 600.0),
		"重开行后立绘 X 仍是 600（实际 %s）" % ("null" if _reloadX == null else "%.1f" % _reloadX.value))
	var _pointAfter: Variant = _canvas2.CurrentPoint() if _canvas2 != null else null
	Check(_pointBeforeSave is Vector2 and _pointAfter is Vector2
		and (_pointBeforeSave as Vector2).distance_to(_pointAfter as Vector2) < 0.01,
		"保存重开后交互点位置不变（前 %s / 后 %s）" % [str(_pointBeforeSave), str(_pointAfter)])
	Finish()


func HasCell(cells: Array, x: int, y: int) -> bool:
	for _raw in cells:
		if _raw is Array and (_raw as Array).size() >= 2 				and int((_raw as Array)[0]) == x and int((_raw as Array)[1]) == y:
			return true
	return false


func CollectSpinBoxes(node: Node, out: Array) -> void:
	if node == null:
		return
	if node is SpinBox:
		out.append(node)
	for _child in node.get_children():
		CollectSpinBoxes(_child, out)


func ReadRows(path: String) -> Array:
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return _parsed if _parsed is Array else []


func RemoveFile(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func RemoveDir(path: String) -> void:
	DirAccess.remove_absolute(path)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  ok " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	quit(1 if fail > 0 else 0)
