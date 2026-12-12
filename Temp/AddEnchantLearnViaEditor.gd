extends SceneTree

## 一次性：给后四条测试附魔补图纸、配方引用、百草堂传授条目。
## 只走数据编辑器页面的校验与保存链，不直接写 JSON。

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const STORE := preload("res://Addons/DataEditor/DataStore.gd")

const BLUEPRINTS := {
	"bpEnchantTestAgility": ["附魔武器·敏捷·图纸", "双击学习：附魔武器·敏捷。"],
	"bpEnchantTestLifesteal": ["附魔武器·吸血·图纸", "双击学习：附魔武器·吸血。"],
	"bpEnchantTestFrost": ["附魔武器·冰霜·图纸", "双击学习：附魔武器·冰霜。"],
	"bpEnchantTestThunder": ["附魔武器·雷霆·图纸", "双击学习：附魔武器·雷霆。"],
}
const RECIPES := {
	"recipeTestAgility": "bpEnchantTestAgility",
	"recipeTestLifesteal": "bpEnchantTestLifesteal",
	"recipeTestFrost": "bpEnchantTestFrost",
	"recipeTestThunder": "bpEnchantTestThunder",
}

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

	AddBlueprints()
	LinkRecipes()
	AddTeachOffers()

	page.call("RefreshRowList", false, false)
	page.call("RebuildForm")
	page.call("OnValidatePressed")
	var _errors := int(page.call("DebugErrorCount"))
	print("VALIDATE_ERRORS ", _errors)
	if _errors > 0:
		printerr("校验失败，已阻止保存")
		quit(1)
		return
	page.call("OnSavePressed")
	var _status := str(page.get("statusLabel").text)
	print("SAVE_STATUS ", _status)
	if _status.contains("失败") or _status.contains("错误"):
		quit(1)
		return
	var _ok := VerifySaved()
	print("ENCHANT_LEARN_DATA ", "pASS" if _ok else "fAIL")
	quit(0 if _ok else 1)


func AddBlueprints() -> void:
	var _items: Array = page.get("_store").GetData("items")
	var _template: Dictionary = {}
	var _maxId := 0
	for _raw in _items:
		if not (_raw is Dictionary):
			continue
		_maxId = maxi(_maxId, int((_raw as Dictionary).get("id", 0)))
		if str((_raw as Dictionary).get("tag", "")) == "bpEnchantFlame":
			_template = _raw
	if _template.is_empty():
		printerr("缺少图纸模板 bp_enchant_flame")
		return
	for _tag in BLUEPRINTS.keys():
		if Find("items", str(_tag)).is_empty():
			_maxId += 1
			var _row: Dictionary = _template.duplicate(true)
			_row["id"] = _maxId
			_row["tag"] = str(_tag)
			_row["name"] = str(BLUEPRINTS[_tag][0])
			_row["desc"] = str(BLUEPRINTS[_tag][1])
			_row["mergeKey"] = str(_tag)
			_row["mergeName"] = str(BLUEPRINTS[_tag][0])
			_row["final"] = true
			_row["next"] = ""
			_row["grant"] = {}
			_row["stats"] = {}
			_items.append(_row)
			Mark("items")


func LinkRecipes() -> void:
	for _tag in RECIPES.keys():
		var _row := Find("enchantRecipes", str(_tag))
		if _row.is_empty():
			printerr("缺少配方 ", _tag)
			continue
		_row["door"] = "enchant"
		_row["blueprint"] = str(RECIPES[_tag])
		_row["durationSeconds"] = 2.0
		_row["workbench"] = "none"
		Mark("enchantRecipes")


func AddTeachOffers() -> void:
	var _row := Find("npcTeach", "herbMasterTeach")
	if _row.is_empty():
		printerr("缺少百草堂传授表")
		return
	var _offers: Array = _row.get("offers", [])
	var _known: Dictionary = {}
	for _raw in _offers:
		if _raw is Dictionary:
			_known[str((_raw as Dictionary).get("recipe", ""))] = true
	for _tag in RECIPES.keys():
		if not _known.has(str(_tag)):
			_offers.append({"recipe": str(_tag), "price": 1})
	_row["offers"] = _offers
	Mark("npcTeach")


func Find(tableId: String, tag: String) -> Dictionary:
	var _rows: Array = page.get("_store").GetData(tableId)
	for _raw in _rows:
		if _raw is Dictionary and str((_raw as Dictionary).get("tag", "")) == tag:
			return _raw
	return {}


func Mark(tableId: String) -> void:
	page.call("MarkDirty", tableId)


func VerifySaved() -> bool:
	var _store = STORE.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		printerr("保存后重载失败：", _loaded.get("errors", {}))
		return false
	for _tag in BLUEPRINTS.keys():
		if not Has(_store, "items", str(_tag)):
			printerr("保存后缺图纸：", _tag)
			return false
	for _tag in RECIPES.keys():
		var _row := FindSaved(_store, "enchantRecipes", str(_tag))
		if str(_row.get("blueprint", "")) != str(RECIPES[_tag]):
			printerr("保存后配方未引用图纸：", _tag)
			return false
	var _teach := FindSaved(_store, "npcTeach", "herbMasterTeach")
	var _offered: Dictionary = {}
	for _raw in (_teach.get("offers", []) as Array):
		if _raw is Dictionary:
			_offered[str((_raw as Dictionary).get("recipe", ""))] = true
	for _tag in RECIPES.keys():
		if not _offered.has(str(_tag)):
			printerr("保存后传授缺条目：", _tag)
			return false
	return true


func Has(store, tableId: String, tag: String) -> bool:
	return not FindSaved(store, tableId, tag).is_empty()


func FindSaved(store, tableId: String, tag: String) -> Dictionary:
	for _raw in (store.GetData(tableId) as Array):
		if _raw is Dictionary and str((_raw as Dictionary).get("tag", "")) == tag:
			return _raw
	return {}
