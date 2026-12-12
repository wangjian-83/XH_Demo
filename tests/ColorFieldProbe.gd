extends SceneTree

## 颜色字段探针：schema 的 glow_color 用 color 类型 → 表单出现色板控件；
## 选色写回 6 位十六进制（不带 #）；旧值（# 前缀 / 3 位缩写）能正确回填。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/ColorFieldProbe.gd

const PAGE_SCRIPT := preload("res://Addons/DataEditor/DataEditorPage.gd")
const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const VALIDATOR := preload("res://Addons/DataEditor/DataValidator.gd")

var passCount := 0
var fail := 0
var firstFail := ""


func _initialize() -> void:
	Run()


func Run() -> void:
	# 颜色字段按类型独立验证（当前挖掘品级的颜色已固定，数据里可能没有 active 颜色字段）。
	Check(bool(VALIDATOR.IsColorHex("ffd27a")), "校验器认 6 位十六进制")
	Check(bool(VALIDATOR.IsColorHex("#abc")), "校验器认带 # 的 3 位缩写")
	Check(not bool(VALIDATOR.IsColorHex("zzzzzz")), "校验器拒绝非法颜色")

	var _page: Control = PAGE_SCRIPT.new()
	_page.set("fieldTypesPath", "user://probeColorFieldTypes.json")
	get_root().add_child(_page)
	await process_frame

	var _row := {"glowColor": "fff"}
	_page.call("BuildField", {}, _row, {"key": "glowColor", "label": "光晕颜色",
		"type": "color", "default": "ffe08a"})
	await process_frame
	var _controls: Dictionary = _page.get("fieldControls")
	var _picker = _controls.get("glowColor", null)
	Check(_picker is ColorPickerButton, "颜色字段渲染成色板控件")
	if _picker is ColorPickerButton:
		Check((_picker as ColorPickerButton).color == Color.html("ffffff"),
			"旧值 3 位缩写按白色回填")
		var _label := (_picker as ColorPickerButton).get_parent().get_child(1) as Label
		Check(_label != null and _label.text == "#ffffff", "色板旁显示 6 位十六进制")
		(_picker as ColorPickerButton).color_changed.emit(Color.html("ff8800"))
		await process_frame
		Check(str(_row.get("glowColor", "")) == "ff8800", "选色写回 6 位十六进制（%s）" % str(_row.get("glowColor", "")))
		Check(_label != null and _label.text == "#ff8800", "选色后文字同步")

	var _row2 := {"glowColor": "#12AB34"}
	_page.call("BuildField", {}, _row2, {"key": "glowColor", "label": "光晕颜色", "type": "color"})
	await process_frame
	var _picker2 = (_page.get("fieldControls") as Dictionary).get("glowColor", null)
	if _picker2 is ColorPickerButton:
		Check((_picker2 as ColorPickerButton).color == Color.html("12ab34"), "带 # 与大写旧值能回填")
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