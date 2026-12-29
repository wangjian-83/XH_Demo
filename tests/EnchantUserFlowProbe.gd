extends Node




const BLUEPRINTS := {
	"左手套·属性附魔图纸": "左手套·属性附魔",
	"胸甲·触发效果图纸": "胸甲·触发效果",
	"靴子·触发效果图纸": "靴子·触发效果",
	"腰带·属性附魔图纸": "腰带·属性附魔",
}
const SHOP := "行脚商人的货担"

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
	_data.SeedCraftTestIfNeeded()
	for _bp in BLUEPRINTS.keys():
		Check(int(_data.CountItem(str(_bp))) == 1, "测试种子背包有图纸：" + str(_bp))
	_data.AddCurrency("gold", 100)
	_data.AddItem("皮手套·左", 1)
	var _worn: Dictionary = await _meta.EquipFromStack("剑客", FindUid(_data, "皮手套·左"))
	Check(bool(_worn.get("ok", false)), "测试装备已穿上")

	var _shopDef: Dictionary = _data.NpcShop(SHOP)
	var _goods: Array = _shopDef.get("goods", [])
	for _bp in BLUEPRINTS.keys():
		Check(GoodsHas(_goods, str(_bp)), "NPC 商店有图纸：" + str(_bp))
	var _shopView = load("res://Assets/Resources/UI/Npc/NpcShopView.tscn").instantiate()
	add_child(_shopView)
	_shopView.Open({"shop": SHOP}, null)
	await get_tree().process_frame
	for _bp in BLUEPRINTS.keys():
		var _beforeBuy := int(_data.CountItem(str(_bp)))
		var _entry := GoodsEntry(_goods, str(_bp))
		if not _entry.is_empty():
			_shopView.call("Buy", _entry, _data.Item(str(_bp)))
		Check(int(_data.CountItem(str(_bp))) == _beforeBuy + 1, "购买后背包多一张：" + str(_bp))
	_shopView.queue_free()

	var _ui = Kernel.GetService("ui")
	var _charView = _ui.OpenPopup(&"character")
	Check(_charView != null, "角色背包能打开")
	if _charView == null:
		Finish()
		return
	await get_tree().process_frame
	for _bp in BLUEPRINTS.keys():
		var _index := BagIndex(_charView, str(_bp))
		Check(_index >= 0, "背包能看到图纸：" + str(_bp))
		if _index < 0:
			continue
		var _beforeLearn := int(_data.CountItem(str(_bp)))
		_charView.call("OnBagCellPressed", _index)
		_charView.call("OnBagCellPressed", _index)
		await get_tree().process_frame
		Check(_data.IsRecipeLearned(str(_bp)), "双击学会：" + str(_bp))
		Check(int(_data.CountItem(str(_bp))) == _beforeLearn - 1, "学习消耗一张：" + str(_bp))
	_ui.CloseView(&"character")

	var _craft = _ui.OpenPopup(&"craft", {"door": "enchant"})
	Check(_craft != null, "制作面板附魔页能打开")
	if _craft == null:
		Finish()
		return
	await get_tree().process_frame
	for _recipeTag in BLUEPRINTS.values():
		var _recipe: Dictionary = _data.EnchantRecipe(str(_recipeTag))
		Check((_recipe.get("cost", {}) as Dictionary).is_empty(), "测试附魔零材料：" + str(_recipeTag))
	var _targetRecipe: Dictionary = _data.EnchantRecipe("左手套·属性附魔")
	_craft.call("SelectRecipe", _targetRecipe)
	await get_tree().process_frame
	var _button: Button = _craft.get("craftButton")
	Check(_button != null and _button.text == "附 魔", "附魔页按钮文案正确")
	Check(_button != null and not _button.disabled, "零材料时附魔按钮可用")
	var _goldBefore: int = _data.GetCurrency("gold")
	var _gloveUid := str(_meta.Equipped("剑客").get("gloveL", ""))
	var _beforeId := str(_meta.EquipmentInstance(_gloveUid).get("enchantId", ""))
	Check(_beforeId == "", "附魔前无附魔")
	if _button != null:
		_button.pressed.emit()
	await get_tree().process_frame
	var _enchantCharView = null
	for _entry in (_ui.get("stack") as Array):
		if _entry is Dictionary and str((_entry as Dictionary).get("id", "")) == "character":
			_enchantCharView = (_entry as Dictionary).get("view")
			break
	Check(_enchantCharView != null, "附魔时带出角色面板")
	if _enchantCharView != null:
		_enchantCharView.call("OnDollSlotPressed", "gloveL")
	await get_tree().create_timer(maxf(0.2, float(_targetRecipe.get("durationSeconds", 2.0)) + 0.4)).timeout
	var _afterId := str(_meta.EquipmentInstance(_gloveUid).get("enchantId", ""))
	Check(_afterId == "左手套·属性附魔", "选装备读条后写入（实测 %s）" % _afterId)
	Check(int(_data.GetCurrency("gold")) == _goldBefore, "零材料附魔不扣金币")
	_ui.CloseView(&"craft")
	Finish()


func GoodsHas(goods: Array, itemId: String) -> bool:
	return not GoodsEntry(goods, itemId).is_empty()


func GoodsEntry(goods: Array, itemId: String) -> Dictionary:
	for _raw in goods:
		if _raw is Dictionary and str((_raw as Dictionary).get("item", "")) == itemId:
			return _raw
	return {}


func BagIndex(view, itemId: String) -> int:
	var _stacks: Array = view.get("bagViewStacks")
	for _i in range(_stacks.size()):
		if _stacks[_i] is Dictionary and str((_stacks[_i] as Dictionary).get("defId", "")) == itemId:
			return _i
	return -1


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
