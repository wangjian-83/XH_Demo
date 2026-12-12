extends SceneTree

## 一次性：四张测试附魔图纸进 NPC 商店；四条测试附魔临时清空材料消耗。
## 只走数据编辑器页面校验与保存链，不直接写 JSON。

const STORE := preload("res://Addons/DataEditor/DataStore.gd")
const BLUEPRINTS := [
	"bpEnchantTestAgility",
	"bpEnchantTestLifesteal",
	"bpEnchantTestFrost",
	"bpEnchantTestThunder",
]
const RECIPES := [
	"recipeTestAgility",
	"recipeTestLifesteal",
	"recipeTestFrost",
	"recipeTestThunder",
]

var page = null


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	var _pageScript = load("res://Addons/DataEditor/DataEditorPage.gd")
	if _pageScript == null:
		printerr("GDEditor 页面脚本加载失败")
		quit(1)
		return
	page = _pageScript.new()
	root.add_child(page)
	await process_frame
	AddShopGoods()
	ClearRecipeCosts()
	page.call("RefreshRowList", false, false)
	page.call("RebuildForm")
	page.call("OnValidatePressed")
	var _errors := int(page.call("DebugErrorCount"))
	print("VALIDATE_ERRORS ", _errors)
	if _errors > 0:
		quit(1)
		return
	page.call("OnSavePressed")
	var _status := str(page.get("statusLabel").text)
	print("SAVE_STATUS ", _status)
	if _status.contains("失败") or _status.contains("错误"):
		quit(1)
		return
	var _ok := Verify()
	print("ENCHANT_USER_FLOW_DATA ", "pASS" if _ok else "fAIL")
	quit(0 if _ok else 1)


func AddShopGoods() -> void:
	var _shop := Find("npcShops", "bpMerchantShop")
	if _shop.is_empty():
		printerr("缺少行脚商人商店")
		return
	var _goods: Array = _shop.get("goods", [])
	var _known: Dictionary = {}
	for _raw in _goods:
		if _raw is Dictionary:
			_known[str((_raw as Dictionary).get("item", ""))] = true
	for _bp in BLUEPRINTS:
		if not _known.has(str(_bp)):
			_goods.append({"item": str(_bp), "qty": 1, "price": 1})
	_shop["goods"] = _goods
	page.call("MarkDirty", "npcShops")


func ClearRecipeCosts() -> void:
	for _tag in RECIPES:
		var _row := Find("enchantRecipes", str(_tag))
		if _row.is_empty():
			printerr("缺少附魔配方 ", _tag)
			continue
		_row["cost"] = {}
		page.call("MarkDirty", "enchantRecipes")


func Find(tableId: String, tag: String) -> Dictionary:
	for _raw in (page.get("_store").GetData(tableId) as Array):
		if _raw is Dictionary and str((_raw as Dictionary).get("tag", "")) == tag:
			return _raw
	return {}


func Verify() -> bool:
	var _store = STORE.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		return false
	var _shop := FindSaved(_store, "npcShops", "bpMerchantShop")
	var _goods: Array = _shop.get("goods", [])
	for _bp in BLUEPRINTS:
		var _found := false
		for _raw in _goods:
			if _raw is Dictionary and str((_raw as Dictionary).get("item", "")) == str(_bp):
				_found = true
				break
		if not _found:
			printerr("保存后商店缺图纸：", _bp)
			return false
	for _tag in RECIPES:
		var _row := FindSaved(_store, "enchantRecipes", str(_tag))
		if not (_row.get("cost", {}) as Dictionary).is_empty():
			printerr("保存后附魔仍有消耗：", _tag)
			return false
	return true


func FindSaved(store, tableId: String, tag: String) -> Dictionary:
	for _raw in (store.GetData(tableId) as Array):
		if _raw is Dictionary and str((_raw as Dictionary).get("tag", "")) == tag:
			return _raw
	return {}
