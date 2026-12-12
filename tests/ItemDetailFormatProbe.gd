extends Node

## 背包详情格式探针：逐类打印 hint 文本，断言「品质/类型/价格/属性/描述」五行齐全。

var fail := 0


func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		get_tree().quit(1)
		return
	var _previous := str(Kernel.Saves.SlotId)
	Kernel.Saves.SlotId = "itemDetailProbe"
	Kernel.Saves.LoadGame()
	var _data = Kernel.GetService("data")
	_data.AddItem("木材", 3)
	_data.AddItem("小血瓶", 2)
	_data.AddItem("霜寒符", 1)
	_data.AddItem("四君子汤·图纸", 1)
	var _view: UIView = UIMgr.Instance.OpenPopup(&"character")
	if _view == null:
		print("[FAIL] 角色面板打开失败")
		Finish(_previous)
		return
	await get_tree().process_frame
	await get_tree().process_frame
	for _entry in [["木材", 3], ["小血瓶", 2], ["霜寒符", 1], ["四君子汤·图纸", 1]]:
		ExpectItem(_view, str(_entry[0]), int(_entry[1]))
	var _swordText := ExpectItem(_view, "青锋剑", 1)
	if not _swordText.contains("属性：攻击 +8"):
		print("[FAIL] 属性首条未跟在「属性：」后")
		fail += 1
	if not _swordText.contains("\n暴击 +3%"):
		print("[FAIL] 第二条属性没有独立成行")
		fail += 1
	if _swordText.contains("，暴击") or _swordText.contains("+8，"):
		print("[FAIL] 属性仍挤在同一行")
		fail += 1
	var _priced: Dictionary = DataMgr.Instance.Item("青锋剑").duplicate()
	_priced["price"] = 120
	_view.call("ShowItemDetail", _priced, 1)
	var _pricedText := str(_view.get("hintLabel").text)
	Dump("带价格·青锋剑", _pricedText, true)
	if not _pricedText.contains("价格：120 金币"):
		print("[FAIL] 价格行未显示 120 金币")
		fail += 1
	var _made: Dictionary = MetaMgr.Instance.BuildEquipmentItem("青锋剑")
	if bool(_made.get("ok", false)):
		_view.call("ShowInstanceDetail", _made.get("instance", {}))
		var _instanceText := str(_view.get("hintLabel").text)
		Dump("装备实例·青锋剑", _instanceText)
		if _instanceText.contains("；技能"):
			print("[FAIL] 技能仍与属性挤在同一行")
			fail += 1
		if not _instanceText.contains("\n技能「"):
			print("[FAIL] 技能没有独立成行")
			fail += 1
	else:
		print("[FAIL] 生成装备实例：", _made.get("message", ""))
		fail += 1
	Finish(_previous)


func ExpectItem(view: UIView, itemName: String, qty: int) -> String:
	var _def: Dictionary = DataMgr.Instance.Item(itemName)
	if _def.is_empty():
		print("[FAIL] 找不到物品：", itemName)
		fail += 1
		return ""
	view.call("ShowItemDetail", _def, qty)
	var _text := str(view.get("hintLabel")._text)
	Dump(itemName, _text)
	return _text


func Dump(label: String, text: String, expectPrice := false) -> void:
	print("== ", label, " ==")
	print(text)
	for _prefix in ["品质：", "类型：", "属性：", "描述："]:
		if not text.contains("\n" + _prefix):
			print("[FAIL] 缺少行：", _prefix)
			fail += 1
	if expectPrice:
		if not text.contains("\n价格："):
			print("[FAIL] 已定价却缺少价格行")
			fail += 1
	elif text.contains("\n价格："):
		print("[FAIL] 未定价却出现价格行")
		fail += 1


func Finish(previous: String) -> void:
	Kernel.Saves.SlotId = previous
	print("RESULT: ", "PASS" if fail == 0 else "FAIL(%d)" % fail)
	get_tree().quit(0 if fail == 0 else 1)
