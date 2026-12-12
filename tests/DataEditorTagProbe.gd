extends SceneTree

## Tag 规则探针：新建/复制不自动生成 tag；保存不补 tag；身份键按 tag→name→id。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/DataEditorTagProbe.gd

const PAGE_SCRIPT := preload("res://Addons/DataEditor/DataEditorPage.gd")
const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const SRC_DIR := "res://Assets/Config/data"
const TMP_DIR := "user://probeEditorTag"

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
	var _items := SCHEMA.GetTable("items")
	Check(SCHEMA.RowId(_items, {"id": 3, "tag": "", "name": "测试名"}) == "测试名",
		"tag 为空时身份取 name")
	Check(SCHEMA.RowId(_items, {"id": 3, "tag": "abc", "name": "测试名"}) == "abc",
		"有 tag 时身份仍是 tag")
	var _rows := [{"id": 1, "tag": "", "name": "名字一"}, {"id": 2, "tag": "t2", "name": "名字二"}]
	SCHEMA.PrepareForSave(_items, _rows)
	Check(not (_rows[0] as Dictionary).has("tag"), "空 tag 保存时不写键")
	Check(str((_rows[1] as Dictionary).get("tag", "")) == "t2", "已有 tag 不被改")

	var _page: Control = PAGE_SCRIPT.new()
	_page.set("fieldTypesPath", TMP_DIR.path_join("fieldTypes.json"))
	get_root().add_child(_page)
	await process_frame
	_page.get("store").baseDir = TMP_DIR
	_page.call("LoadStore", "items")
	await process_frame
	Check(bool(_page.call("DebugSelectTable", "items")), "选中 items 表")
	_page.call("CreateRow", -1)
	await process_frame
	var _row: Variant = _page.call("CurrentRow")
	Check(_row is Dictionary, "新建行能取到")
	if _row is Dictionary:
		var _created: Dictionary = _row
		Check(str(_created.get("tag", "x")) == "", "新建行 tag 为空（不自动起名）")
		var _identity := str(_page.get("currentRowId"))
		Check(_identity == str(_created.get("name", "")), "新建行身份 = 名称（%s）" % _identity)
		Check(bool(_page.call("IsNew", "items", _identity)), "新建标记跟随身份键")
		_page.call("SetFieldValue", _created, "name", "改过的名字")
		Check(str(_page.get("currentRowId")) == "改过的名字", "改名后身份键同步（tag 为空）")
		Check(bool(_page.call("IsNew", "items", "改过的名字")), "改名后新建标记跟着迁移")
		_page.call("SetFieldValue", _created, "tag", "tempTag")
		Check(str(_page.get("currentRowId")) == "tempTag", "填 tag 后身份=tag")
		_page.call("SetFieldValue", _created, "tag", "")
		Check(str(_page.get("currentRowId")) == "改过的名字", "清空 tag 后身份回到名称")
	# 复制：tag 不自动生成，复制体按名称识别。
	Check(bool(_page.call("DebugSelectRow", "改过的名字")), "选中新建行")
	_page.call("OnDuplicatePressed")
	await process_frame
	var _copy: Variant = _page.call("CurrentRow")
	Check(_copy is Dictionary and str((_copy as Dictionary).get("tag", "")) == "",
		"复制体 tag 为空（不自动起名）")
	# 原行有 tag 时复制：复制体也不能照抄 tag，否则两行身份键撞车。
	if _copy is Dictionary:
		var _tagged: Dictionary = _copy
		_page.call("SetFieldValue", _tagged, "tag", "origTag")
		Check(str(_page.get("currentRowId")) == "origTag", "复制体填 tag 后身份=tag")
		_page.call("OnDuplicatePressed")
		await process_frame
		var _copy2: Variant = _page.call("CurrentRow")
		Check(_copy2 is Dictionary and not (_copy2 as Dictionary).has("tag"),
			"原行有 tag 时复制体仍不带 tag")
	Finish()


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