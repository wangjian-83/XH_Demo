extends Node




const TARGET := "recipeTestAgility"
const BP := "bpEnchantTestAgility"
const ENCHANT_ID := "enchantTestAgility"

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _ok: bool = await Kernel.Boot()
	Check(_ok, "kernelBoot")
	if not _ok:
		Finish()
		return
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	var _data = Kernel.GetService("data")
	var _meta = Kernel.GetService("meta")
	_data.AddItem("equipGloveL1", 1)
	var _uid := FindUid(_data, "equipGloveL1")
	var _worn: Dictionary = await _meta.EquipFromStack("剑客", _uid)
	Check(bool(_worn.get("ok", false)), "测试装备已穿上")
	_data.LearnRecipe(BP)
	var _ui = Kernel.GetService("ui")
	var _craft = _ui.OpenPopup(&"craft", {"door": "enchant"})
	Check(_craft != null, "打开制作面板附魔页")
	if _craft == null:
		Finish()
		return
	await get_tree().process_frame
	var _recipe: Dictionary = _data.EnchantRecipe(TARGET)
	_craft.call("SelectRecipe", _recipe)
	await get_tree().process_frame
	var _button: Button = _craft.get("craftButton")
	Check(_button != null and _button.text == "附 魔", "按钮文案是附魔")
	Check(_button != null and not _button.disabled, "附魔按钮可用")
	var _gloveUid := str(_meta.Equipped("剑客").get("gloveL", ""))
	Check(str(_meta.EquipmentInstance(_gloveUid).get("enchantId", "")) == "", "附魔前装备无附魔")
	_button.pressed.emit()
	await get_tree().process_frame
	Check(bool(_craft.get("pickingTarget") if _craft.get("pickingTarget") != null else false),
		"点附魔进入选装备状态")
	Check(int(_craft.get("mouse_default_cursor_shape") if _craft.get("mouse_default_cursor_shape") != null else -1) \
		== Control.CURSOR_POINTING_HAND, "选装备时光标变手形")
	Check(str(_meta.EquipmentInstance(_gloveUid).get("enchantId", "")) == "", "未选装备前不写入")
	var _charView = null
	for _entry in (_ui.get("stack") as Array):
		if _entry is Dictionary and str((_entry as Dictionary).get("id", "")) == "character":
			_charView = (_entry as Dictionary).get("view")
			break
	Check(_charView != null, "制作面板已带出角色面板")
	if _charView == null:
		Finish()
		return
	await get_tree().process_frame
	_charView.call("OnDollSlotPressed", "gloveL")
	await get_tree().process_frame
	Check(bool(_craft.get("crafting") if _craft.get("crafting") != null else false), "点装备后开始读条")
	var _progress: ProgressBar = _craft.get("progress")
	Check(_progress != null and _progress.visible, "附魔读条可见")
	Check(_progress != null and _progress.size.y >= 16.0, "附魔读条高度足够（实测 %.1f）" % (_progress.size.y if _progress != null else 0.0))
	Check(int(_craft.get("mouse_default_cursor_shape") if _craft.get("mouse_default_cursor_shape") != null else -1) \
		== Control.CURSOR_ARROW, "读条开始后光标恢复")
	await get_tree().create_timer(maxf(0.2, float(_recipe.get("durationSeconds", 2.0)) + 0.4)).timeout
	Check(str(_meta.EquipmentInstance(_gloveUid).get("enchantId", "")) == ENCHANT_ID,
		"读条结束写入装备（实测 %s）" % str(_meta.EquipmentInstance(_gloveUid).get("enchantId", "")))
	Check(not bool(_craft.get("pickingTarget") if _craft.get("pickingTarget") != null else false),
		"写入后退出选装备状态")
	_ui.CloseView(&"craft")
	Finish()


func FindUid(data, defId: String) -> String:
	for _raw in data.AllStacks():
		if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == defId:
			return str((_raw as Dictionary).get("uid", ""))
	return ""


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	if not firstFail.is_empty():
		print("FIRST FAIL: " + firstFail)
	get_tree().quit(0 if fail == 0 else 1)
