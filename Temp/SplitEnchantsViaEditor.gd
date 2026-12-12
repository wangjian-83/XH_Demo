extends SceneTree

## 一次性附魔数据拆分：通过 GDEditor 保存链把混合附魔拆成纯属性/纯效果，并补图纸、配方、传授和商店来源。

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const STORE := preload("res://Addons/DataEditor/DataStore.gd")
const VALIDATOR := preload("res://Addons/DataEditor/DataValidator.gd")

const MIXED := [
	{"effect": "enchantFlame", "attribute": "enchantFlameAttribute", "recipe": "recipeFlame",
		"attributeRecipe": "recipeFlameAttribute", "blueprint": "bpEnchantFlameAttribute", "name": "烈焰"},
	{"effect": "enchantFrost", "attribute": "enchantFrostAttribute", "recipe": "recipeFrost",
		"attributeRecipe": "recipeFrostAttribute", "blueprint": "bpEnchantFrostAttribute", "name": "霜寒"},
	{"effect": "enchantVampire", "attribute": "enchantVampireAttribute", "recipe": "recipeVampire",
		"attributeRecipe": "recipeVampireAttribute", "blueprint": "bpEnchantVampireAttribute", "name": "汲血"},
	{"effect": "enchantThunder", "attribute": "enchantThunderAttribute", "recipe": "recipeThunder",
		"attributeRecipe": "recipeThunderAttribute", "blueprint": "bpEnchantThunderAttribute", "name": "雷罚"},
]

var page = null


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	page = load("res://Addons/DataEditor/DataEditorPage.gd").new()
	root.add_child(page)
	await process_frame
	for _row in MIXED:
		var _effect: Dictionary = Find("enchantments", str(_row._effect))
		if _effect.is_empty():
			printerr("缺少原附魔：", _row._effect)
			quit(1)
			return
		var _mods: Dictionary = (_effect.get("mods", {}) as Dictionary).duplicate(true)
		var _icon := str(_effect.get("icon", ""))
		var _desc := str(_effect.get("desc", ""))
		_effect["type"] = "effect"
		_effect["mods"] = {}
		_effect["slots"] = ["weapon"]
		Upsert("enchantments", str(_row.attribute), {
			"tag": str(_row.attribute), "name": "%s附魔·属性" % str(_row.name), "type": "attribute",
			"slots": ["weapon"], "icon": _icon, "desc": "%s（纯属性附魔）" % _desc,
			"mods": _mods, "trigger": {},
		})
		Upsert("items", str(_row.blueprint), {
			"tag": str(_row.blueprint), "name": "%s附魔属性图纸" % str(_row.name), "category": "blueprint",
			"quality": "1", "icon": "scroll-unfurled", "desc": "学习后可使用%s属性附魔。" % str(_row.name),
		})
		Upsert("enchantRecipes", str(_row.attributeRecipe), {
			"tag": str(_row.attributeRecipe), "name": "%s属性附魔" % str(_row.name), "door": "enchant",
			"output": str(_row.attribute), "blueprint": str(_row.blueprint),
			"durationSeconds": 2.0, "successChance": 1.0, "refundRatio": 1.0,
			"workbench": "none", "cost": {"enchantDust": 3},
		})
		AddOffer(str(_row.attributeRecipe))
		AddGood(str(_row.blueprint))
	for _tag in ["enchantTestAgility", "enchantTestLifesteal", "enchantTestFrost", "enchantTestThunder"]:
		var _row: Dictionary = Find("enchantments", _tag)
		if not _row.is_empty():
			_row["type"] = "effect"
			_row["mods"] = {}
			_row["slots"] = ["weapon"]
	page.call("RefreshRowList", false, false)
	page.call("RebuildForm")
	page.call("OnValidatePressed")
	if int(page.call("DebugErrorCount")) > 0:
		var _findings: Array = VALIDATOR.Validate(page.get("_store").tables, page.get("_store").baseDir, {})
		for _finding in _findings:
			if str(_finding.get("level", "")) == VALIDATOR.LEVEL_ERROR:
				print("VALIDATE_ERROR ", _finding)
		quit(1)
		return
	page.call("OnSavePressed")
	var _status := str(page.get("statusLabel").text)
	print("GDEDITOR_STATUS ", _status)
	if _status.contains("失败") or _status.contains("错误"):
		quit(1)
		return
	var _verify := Verify()
	print("ENCHANT_SPLIT_DATA ", "pASS" if _verify else "fAIL")
	page.queue_free()
	quit(0 if _verify else 1)


func Find(tableId: String, tag: String) -> Dictionary:
	for _raw in page.get("_store").GetData(tableId):
		if _raw is Dictionary and str((_raw as Dictionary).get("tag", "")) == tag:
			return _raw
	return {}


func Upsert(tableId: String, tag: String, values: Dictionary) -> void:
	var _rows: Array = page.get("_store").GetData(tableId)
	var _row: Dictionary = Find(tableId, tag)
	if _row.is_empty():
		_row = SCHEMA.MakeRow(SCHEMA.GetTable(tableId))
		_row["tag"] = tag
		_rows.append(_row)
	for _key in values.keys():
		_row[_key] = values[_key]
	page.call("MarkDirty", tableId)


func AddOffer(recipeTag: String) -> void:
	var _teach: Dictionary = Find("npcTeach", "herbMasterTeach")
	if _teach.is_empty():
		return
	var _offers: Array = _teach.get("offers", []) as Array
	for _old in _offers:
		if _old is Dictionary and str((_old as Dictionary).get("recipe", "")) == recipeTag:
			return
	_offers.append({"recipe": recipeTag, "price": 1.0})
	_teach["offers"] = _offers
	page.call("MarkDirty", "npcTeach")


func AddGood(itemTag: String) -> void:
	var _shop: Dictionary = Find("npcShops", "bpMerchantShop")
	if _shop.is_empty():
		return
	var _goods: Array = _shop.get("goods", []) as Array
	for _old in _goods:
		if _old is Dictionary and str((_old as Dictionary).get("item", "")) == itemTag:
			return
	_goods.append({"item": itemTag, "qty": 1.0, "price": 1.0})
	_shop["goods"] = _goods
	page.call("MarkDirty", "npcShops")


func Verify() -> bool:
	var _store := STORE.new()
	if not bool(_store.LoadAll().get("ok", false)):
		return false
	for _spec in MIXED:
		var _effect: Dictionary = Row(_store, "enchantments", str(_spec._effect))
		var _attribute: Dictionary = Row(_store, "enchantments", str(_spec._attribute))
		if str(_effect.get("type", "")) != "effect" or not (_effect.get("mods", {}) as Dictionary).is_empty():
			return false
		if str(_attribute.get("type", "")) != "attribute" or not (_attribute.get("trigger", {}) as Dictionary).is_empty():
			return false
		if Row(_store, "enchantRecipes", str(_spec.attributeRecipe)).is_empty():
			return false
		if Row(_store, "items", str(_spec.blueprint)).is_empty():
			return false
	return true


func Row(store, tableId: String, tag: String) -> Dictionary:
	for _raw in store.GetData(tableId):
		if _raw is Dictionary and str((_raw as Dictionary).get("tag", "")) == tag:
			return _raw
	return {}
