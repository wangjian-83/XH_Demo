extends Node

## 商城购买探针：有羽毛时点商品 → 扣羽毛，进背包；羽毛不足 / 未配置只提示不动账。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/ShopBuyProbe.tscn

var passCount := 0
var fail := 0
var toasts: Array = []
var toastHandle := -1


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check("bootOk", _bootOk)
	if not _bootOk:
		Finish()
		return
	Kernel.Saves.FeatherAuthorityOverride = "local"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	DataMgr.Instance.AddCurrency("feather", 100)
	Check("feather100", DataMgr.Instance.GetCurrency("feather") == 100)
	toastHandle = Kernel.Events.Subscribe(Topics.UI_TOAST, OnToast, 0, false, self)
	var _shopNode: Variant = UIMgr.Instance.OpenPopup(&"shop")
	await get_tree().process_frame
	await get_tree().process_frame
	Check("shopOpen", UIMgr.Instance.IsViewOpen(&"shop"))
	var _shop: Node = _shopNode as Node
	var _card1: Button = FindCard(_shop, "ShopGoods1")
	Check("card1Exists", _card1 != null)
	if _card1 == null:
		Finish()
		return
	var _name1 := _card1.get_node_or_null("%Name") as Label
	var _price1 := _card1.get_node_or_null("%Price") as Label
	Check("card1Name", _name1 != null and _name1.text == "玄铁甲粗胚")
	Check("card1Price", _price1 != null and _price1.text == "3")
	var _before := Qty("玄铁甲粗胚")
	_card1.pressed.emit()
	await get_tree().process_frame
	Check("buyDeduct", DataMgr.Instance.GetCurrency("feather") == 97)
	Check("buyItem", Qty("玄铁甲粗胚") == _before + 1)
	_card1.pressed.emit()
	await get_tree().process_frame
	Check("buyTwice", DataMgr.Instance.GetCurrency("feather") == 94 and Qty("玄铁甲粗胚") == _before + 2)
	# 羽毛不足
	DataMgr.Instance.AddCurrency("feather", -(DataMgr.Instance.GetCurrency("feather") - 1))
	toasts.clear()
	var _qtyBefore := Qty("玄铁甲粗胚")
	_card1.pressed.emit()
	await get_tree().process_frame
	Check("poorNoDeduct", DataMgr.Instance.GetCurrency("feather") == 1)
	Check("poorNoItem", Qty("玄铁甲粗胚") == _qtyBefore)
	Check("poorToast", HasToast("羽毛不足"))
	# 未配置商品
	var _card9: Button = FindCard(_shop, "ShopGoods9")
	if _card9 != null:
		DataMgr.Instance.AddCurrency("feather", 99)
		toasts.clear()
		_card9.pressed.emit()
		await get_tree().process_frame
		Check("unconfiguredNoDeduct", DataMgr.Instance.GetCurrency("feather") == 100)
		Check("unconfiguredToast", HasToast("未配置"))
	Finish()


func FindCard(shop: Node, cardName: String) -> Button:
	if shop == null:
		return null
	return shop.find_child(cardName, true, false) as Button


func Qty(defId: String) -> int:
	var _total := 0
	for _raw in Kernel.Saves.Data.get("board", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == defId:
			_total += int((_raw as Dictionary).get("qty", 0))
	for _raw in Kernel.Saves.Data.get("inventory", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == defId:
			_total += int((_raw as Dictionary).get("qty", 0))
	return _total


func OnToast(payload: Variant) -> void:
	if payload is Dictionary:
		toasts.append(str((payload as Dictionary).get("text", "")))


func HasToast(needle: String) -> bool:
	for _text in toasts:
		if str(_text).contains(needle):
			return true
	return false


func Finish() -> void:
	if toastHandle >= 0:
		Kernel.Events.Unsubscribe(Topics.UI_TOAST, toastHandle)
		toastHandle = -1
	print("[SHOP_BUY] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func Check(label: String, ok: bool) -> void:
	print("CHECK ", label, "=", ok)
	if ok:
		passCount += 1
	else:
		fail += 1
