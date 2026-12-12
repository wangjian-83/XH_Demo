extends SceneTree

const PAGE_SCRIPT = preload("res://Addons/DataEditor/DataEditorPage.gd")

var passCount := 0
var fail := 0


func _initialize() -> void:
	var _page = PAGE_SCRIPT.new()
	_page.set("form", VBoxContainer.new())
	_page.set("fieldControls", {})
	var _field := {"key": "quality", "label": "品级", "type": "enum", "default": 1,
		"options": [[1, "白"], [2, "绿"], [3, "蓝"], [4, "紫"], [5, "橙"], [6, "红"], [7, "金"]]}
	var _row := {"quality": 1.0}
	_page.call("BuildEnumField", _row, _field)
	var _picker: OptionButton = _page.get("fieldControls").get("quality")
	Check(_picker != null, "品级下拉已创建")
	if _picker != null:
		Check(_picker.get_item_text(_picker.selected) == "白", "1.0 显示为白，不是 1.0（%s）" % _picker.get_item_text(_picker.selected))
		_picker.select(6)
		_picker.emit_signal("item_selected", 6)
		Check(int(_row.get("quality", 0)) == 7 and typeof(_row.get("quality")) == TYPE_INT,
			"选中金写回整数 7（%s）" % str(_row.get("quality")))
	var _rowFloat := {"quality": 7.0}
	_page.call("BuildEnumField", _rowFloat, _field)
	var _picker2: OptionButton = _page.get("fieldControls").get("quality")
	if _picker2 != null:
		Check(_picker2.get_item_text(_picker2.selected) == "金", "7.0 显示为金（%s）" % _picker2.get_item_text(_picker2.selected))
	Check(str(_page.call("EnumKey", 1.0)) == "1", "1.0 与 1 同键")
	var _stringField := {"key": "mode", "label": "模式", "type": "enum", "default": "fixed",
		"options": [["fixed", "固定"], ["random", "随机"]]}
	var _stringRow := {"mode": "random"}
	_page.call("BuildEnumField", _stringRow, _stringField)
	var _stringPicker: OptionButton = _page.get("fieldControls").get("mode")
	Check(_stringPicker != null and _stringPicker.get_item_text(_stringPicker.selected) == "随机",
		"字符串枚举仍正常显示当前项")
	if _stringPicker != null:
		_stringPicker.select(0)
		_stringPicker.emit_signal("item_selected", 0)
		Check(str(_stringRow.get("mode", "")) == "fixed", "字符串枚举写回 fixed")
	print("ENUM_DISPLAY_PROBE checks=%d failed=%d" % [passCount, fail])
	_page.free()
	quit(0 if fail == 0 else 1)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PASS " + label)
	else:
		fail += 1
		print("FAIL " + label)