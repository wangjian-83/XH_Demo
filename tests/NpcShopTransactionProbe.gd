extends Node

## NPC 商店事务探针：有效购买扣钱发货并刷新；无效物品/满包不扣钱；失败不发背包消息。
## 另外覆盖「每种商品货币独立」：schema 无统一货币，商品行价格+货币同一行，按商品自己的货币扣费与显示。

const SHOP_VIEW_SCRIPT := preload("res://Assets/Scripts/UI/views/NpcShopView.gd")
const TOPICS := preload("res://Assets/Scripts/Core/events/Topics.gd")
const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const STRUCT_EDITOR_SCRIPT := preload("res://Addons/DataEditor/StructEditor.gd")

var passCount := 0
var fail := 0
var inventoryEvents := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	await Kernel.Boot()
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var _data = Kernel.GetService("data")
	Kernel.Events.Subscribe(TOPICS.INVENTORY_CHANGED, OnInventoryChanged, 0, false, self)
	var _view = SHOP_VIEW_SCRIPT.new()
	add_child(_view)
	_view.set("data", _data)
	_view.set("shop", {"goods": []})
	_view.call("BuildPanel")

	Check(_data.has_method("CanAcceptItem"), "数据层提供背包容量预检")
	_data.AddCurrency("gold", 100)
	var _goldBefore := int(_data.GetCurrency("gold"))
	var _stoneBefore := int(_data.CountItem("铁矿石"))
	await _view.Buy({"item": "铁矿石", "qty": 2, "price": 10}, _data.Item("铁矿石"))
	Check(int(_data.GetCurrency("gold")) == _goldBefore - 10, "有效购买扣款 10")
	Check(int(_data.CountItem("铁矿石")) == _stoneBefore + 2, "有效购买发货 2 个")
	Check(inventoryEvents == 1, "购买成功发背包刷新消息")

	_goldBefore = int(_data.GetCurrency("gold"))
	await _view.Buy({"item": "notExist", "qty": 1, "price": 5}, {})
	Check(int(_data.GetCurrency("gold")) == _goldBefore, "无效物品不扣款")
	Check(inventoryEvents == 1, "无效购买不发刷新消息")

	# 每种商品各用各的货币：价格 5 羽毛的商品扣羽毛，金币不动。
	_data.AddCurrency("feather", 50)
	var _featherBefore := int(_data.GetCurrency("feather"))
	_goldBefore = int(_data.GetCurrency("gold"))
	await _view.Buy({"item": "铁矿石", "qty": 1, "price": 5, "currency": "feather"}, _data.Item("铁矿石"))
	Check(int(_data.GetCurrency("feather")) == _featherBefore - 5, "按商品自己的货币扣羽毛 5")
	Check(int(_data.GetCurrency("gold")) == _goldBefore, "羽毛价格的商品不动金币")
	Check(inventoryEvents == 2, "羽毛购买发背包刷新消息")

	# 显示：没写货币的商品按金币，写了货币的商品按各自货币；余额行列出店里用到的货币。
	_view.set("shop", {"goods": [
		{"item": "铁矿石", "qty": 2, "price": 10},
		{"item": "铁矿石", "qty": 2, "price": 5, "currency": "feather"},
	]})
	_view.call("Refresh")
	await get_tree().process_frame
	var _texts: Array = []
	for _row in (_view.get("rows") as VBoxContainer).get_children():
		if _row is HBoxContainer:
			for _child in (_row as HBoxContainer).get_children():
				if _child is Label:
					_texts.append((_child as Label).text)
	Check(_texts.has("10 金币"), "未写货币的商品按金币显示价格")
	Check(_texts.has("5 羽毛"), "自带货币的商品按羽毛显示价格")
	var _balanceText := str((_view.get("balance") as Label).text)
	Check(_balanceText.contains("金币：") and _balanceText.contains("羽毛："), "余额行同时显示店里用到的货币")

	# 编辑器结构：商店基础区没有统一货币；商品行「价格 + 货币」同一行，货币默认金币。
	var _npcSchema := SchemaTable("npcShops")
	Check(not _npcSchema.is_empty(), "npc_shops 表结构存在")
	var _baseFields := GroupFields(_npcSchema, "基础")
	var _goodsFields: Array = []
	for _field in GroupFields(_npcSchema, "商品"):
		if str((_field as Dictionary).get("key", "")) == "goods":
			_goodsFields = (_field as Dictionary).get("fields", [])
	Check(FindField(_baseFields, "currency").is_empty(), "商店基础区已无统一货币")
	var _currencyField := FindField(_goodsFields, "currency")
	Check(not _currencyField.is_empty() and bool(_currencyField.get("inline", false)), "商品货币与价格同一行")
	Check(str(_currencyField.get("default", "")) == "gold", "商品货币默认金币")
	var _form = STRUCT_EDITOR_SCRIPT.new()
	add_child(_form)
	_form.Setup([{"item": "铁矿石", "qty": 1, "price": 3}], _goodsFields,
		{"mode": "list", "itemLabel": "商品"})
	await get_tree().process_frame
	var _priceLine := FindPriceLine(_form)
	Check(_priceLine != null, "价格与货币渲染在同一行")
	if _priceLine != null:
		Check(FindChildOf(_priceLine, "SpinBox") != null, "同行有价格输入框")
		var _picker := FindChildOf(_priceLine, "OptionButton") as OptionButton
		Check(_picker != null, "同行有货币下拉")
		if _picker != null:
			Check(_picker.item_count == 3 and _picker.get_item_text(_picker.selected) == "金币",
				"货币下拉默认金币（实测 %s）" % _picker.get_item_text(_picker.selected))
	_form.queue_free()

	FillBag(_data)
	_goldBefore = int(_data.GetCurrency("gold"))
	var _countBefore := int(_data.CountItem("铁矿石"))
	await _view.Buy({"item": "铁矿石", "qty": 1, "price": 7}, _data.Item("铁矿石"))
	Check(int(_data.GetCurrency("gold")) == _goldBefore, "背包满时不扣款")
	Check(int(_data.CountItem("铁矿石")) == _countBefore, "背包满时不静默写入溢出背包")
	Check(str(_view.get("hint").text).contains("背包"), "背包满时给出明确提示")
	Check(inventoryEvents == 2, "满包购买不发刷新消息")
	Finish()


func FillBag(data) -> void:
	var _rows: Array = []
	for _slot in range(DataModelDefine.BAG_TOTAL):
		_rows.append({"uid": "fill_%d" % _slot, "defId": "铁矿石", "qty": DataModelDefine.MAX_STACK, "slot": _slot})
	Kernel.Saves.Data["board"] = _rows


func SchemaTable(tableId: String) -> Dictionary:
	for _table in SCHEMA.AllTables():
		if _table is Dictionary and str((_table as Dictionary).get("id", "")) == tableId:
			return _table
	return {}


func GroupFields(Table: Dictionary, title: String) -> Array:
	for _rawGroup in (Table.get("groups", []) as Array):
		if not (_rawGroup is Dictionary):
			continue
		var _group: Dictionary = _rawGroup
		if str(_group.get("title", "")) == title:
			return _group.get("fields", []) if _group.get("fields") is Array else []
	return []


func FindField(fields: Array, key: String) -> Dictionary:
	for _raw in fields:
		if _raw is Dictionary and str((_raw as Dictionary).get("key", "")) == key:
			return _raw
	return {}


func FindPriceLine(node: Node) -> HFlowContainer:
	if node is HFlowContainer:
		for _child in node.get_children():
			if _child is Label and (_child as Label).text == "价格":
				return node
	for _child in node.get_children():
		var _found := FindPriceLine(_child)
		if _found != null:
			return _found
	return null


func FindChildOf(node: Node, cls: String) -> Node:
	for _child in node.get_children():
		if _child.is_class(cls):
			return _child
		var _nested := FindChildOf(_child, cls)
		if _nested != null:
			return _nested
	return null


func OnInventoryChanged(_payload: Variant) -> void:
	inventoryEvents += 1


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
