extends Node

## 采药/伐木编辑器探针：两张独立表，产出列表编辑器，数量模式与上下限。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/GatherEditorSchemaProbe.tscn

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	for _tableId in ["herbNodes", "woodNodes"]:
		var _table: Dictionary = SCHEMA.GetTable(_tableId)
		var _keys: Array = []
		for _group in _table.get("groups", []):
			for _field in (_group as Dictionary).get("fields", []):
				_keys.append(str((_field as Dictionary).get("key", "")))
		Check(not _table.is_empty() and _keys.has("id") and _keys.has("sprite") and _keys.has("mode") and _keys.has("outputs"),
			"%s 独立资源表字段齐全" % _tableId)
	var _pageScript := load("res://Addons/DataEditor/DataEditorPage.gd")
	var _page = _pageScript.new() if _pageScript != null else null
	if _page != null:
		add_child(_page)
		await get_tree().process_frame
	Check(_page != null and _page.has_method("BuildGatherOutputsField"),
		"数据编辑器提供产出列表构建器")
	if _page != null:
		_page.queue_free()
	var _editorScript := load("res://Addons/DataEditor/GatherOutputsEditor.gd")
	Check(_editorScript != null, "采集产出列表编辑器脚本存在")
	if _editorScript != null:
		var _editor = _editorScript.new()
		add_child(_editor)
		_editor.Setup({"outputs": [{"item": "matA", "chance": 1.0, "quantityMode": "fixed", "min": 1, "max": 1}]},
			["matA", "matB"], ["材料A", "材料B"])
		Check(int(_editor.call("OutputCount")) == 1, "编辑器读取已有产出行")
		_editor.call("AddOutput")
		Check(int(_editor.call("OutputCount")) == 2, "编辑器可添加产出行")
		_editor.call("SetOutputValue", 0, "min", 4)
		Check(int((_editor.call("Outputs") as Array)[0].get("min", 0)) == 4, "编辑器可写数量下限")
		_editor.queue_free()
	Finish()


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
