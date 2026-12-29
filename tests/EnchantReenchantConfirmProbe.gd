extends Node




const TARGET := "recipeTestAgility"
const BP := "bpEnchantTestAgility"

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
	var _gloveUid := str(_meta.Equipped("剑客").get("gloveL", ""))
	_meta.ApplyEnchant(_gloveUid, "enchantGloveLEffect")
	Check(str(_meta.EquipmentInstance(_gloveUid).get("enchantId", "")) == "enchantGloveLEffect", "装备已有旧附魔")
	_data.LearnRecipe(BP)
	var _ui = Kernel.GetService("ui")
	var _craft = _ui.OpenPopup(&"craft", {"door": "enchant"})
	Check(_craft != null, "打开制作面板附魔页")
	if _craft == null:
		Finish()
		return
	await get_tree().process_frame
	_craft.call("SelectRecipe", _data.EnchantRecipe(TARGET))
	await get_tree().process_frame
	var _button: Button = _craft.get("craftButton")
	_button.pressed.emit()
	await get_tree().process_frame
	var _charView = null
	for _entry in (_ui.get("stack") as Array):
		if _entry is Dictionary and str((_entry as Dictionary).get("id", "")) == "character":
			_charView = (_entry as Dictionary).get("view")
			break
	Check(_charView != null, "带出角色面板")
	if _charView == null:
		Finish()
		return
	_charView.call("OnDollSlotPressed", "gloveL")
	await get_tree().process_frame
	Check(_ui.IsViewOpen(&"confirm"), "点已有附魔的装备先弹确认框")
	Check(not bool(_craft.get("crafting") if _craft.get("crafting") != null else false), "确认前不开始读条")
	Check(str(_meta.EquipmentInstance(_gloveUid).get("enchantId", "")) == "enchantGloveLEffect", "确认前旧附魔仍在")
	var _confirmView = null
	for _entry in (_ui.get("stack") as Array):
		if _entry is Dictionary and str((_entry as Dictionary).get("id", "")) == "confirm":
			_confirmView = (_entry as Dictionary).get("view")
			break
	if _confirmView != null:
		_confirmView.call("OnOkPressed")
	await get_tree().process_frame
	Check(bool(_craft.get("crafting") if _craft.get("crafting") != null else false), "确认后开始读条")
	await get_tree().create_timer(2.5).timeout
	Check(str(_meta.EquipmentInstance(_gloveUid).get("enchantId", "")) == "enchantTestAgility",
		"读条后新附魔覆盖（实测 %s）" % str(_meta.EquipmentInstance(_gloveUid).get("enchantId", "")))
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
