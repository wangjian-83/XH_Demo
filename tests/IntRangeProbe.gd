extends SceneTree

const PAGE_SCRIPT = preload("res://Addons/DataEditor/DataEditorPage.gd")

var passCount := 0
var fail := 0


func _initialize() -> void:
	var _page = PAGE_SCRIPT.new()
	var _form := VBoxContainer.new()
	_page.set("form", _form)
	_page.set("fieldControls", {})
	var _field := {
		"key": "levelRange", "label": "区域等级", "type": "intRange",
		"keys": ["levelMin", "levelMax"], "minValue": 1, "maxValue": 99,
	}
	var _row := {"levelMin": 1.0, "levelMax": 99.0}
	_page.call("BuildIntRangeField", _row, _field)
	var _block: VBoxContainer = _form.get_child(0)
	var _line := _block.get_child(1) as HBoxContainer
	Check(_line != null, "等级范围是横排")
	if _line == null:
		Finish(_page)
		return
	var _spins: Array = []
	for _child in _line.get_children():
		if _child is SpinBox:
			_spins.append(_child)
	Check(_spins.size() == 2, "横排里有两个数字框")
	if _spins.size() == 2:
		Check(int((_spins[0] as SpinBox).value) == 1 and int((_spins[0] as SpinBox).max_value) == 99,
			"下限范围 1~99，当前 1")
		Check(int((_spins[1] as SpinBox).value) == 99, "上限当前 99")
		var _between := _line.get_child(1) as Label
		Check(_between != null and _between.text == "-", "两个数字框中间是 -")
		(_spins[1] as SpinBox).value = 88
		(_spins[1] as SpinBox).emit_signal("value_changed", 88.0)
		Check(int(_row.get("levelMax", 0)) == 88, "改上限写回 level_max=88")
		(_spins[0] as SpinBox).value = 95
		(_spins[0] as SpinBox).emit_signal("value_changed", 95.0)
		Check(int(_row.get("levelMin", 0)) == 95 and int(_row.get("levelMax", 0)) == 95,
			"下限超过上限时上限跟到 95")
	Finish(_page)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PASS " + label)
	else:
		fail += 1
		print("FAIL " + label)


func Finish(page) -> void:
	print("INT_RANGE_PROBE checks=%d failed=%d" % [passCount, fail])
	page.free()
	quit(0 if fail == 0 else 1)