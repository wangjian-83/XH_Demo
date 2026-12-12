extends SceneTree

## 一次性附魔结构迁移：通过 GDEditor 保存链改成“每个部位各有属性/触发效果”。
## 当前数值仅为临时测试数据，后续在数据编辑器调整。

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const STORE := preload("res://Addons/DataEditor/DataStore.gd")
const VALIDATOR := preload("res://Addons/DataEditor/DataValidator.gd")
const SLOTS := preload("res://Assets/Scripts/Meta/MetaModelDefine.gd")

const EXISTING := {
	"enchantFlameAttribute": {"slot": "weapon", "type": "attribute", "mods": {"atk": 4}, "trigger": {}},
	"enchantFlame": {"slot": "weapon", "type": "effect", "mods": {}, "trigger": {"type": "onAttackTrueDamage", "value": 12}},
	"enchantFrostAttribute": {"slot": "weaponOff", "type": "attribute", "mods": {"crit": 0.02}, "trigger": {}},
	"enchantFrost": {"slot": "weaponOff", "type": "effect", "mods": {}, "trigger": {"type": "onAttackStatus", "status": "slow", "chance": 0.25, "duration": 2}},
	"enchantVampireAttribute": {"slot": "helmet", "type": "attribute", "mods": {"maxHp": 20}, "trigger": {}},
	"enchantVampire": {"slot": "helmet", "type": "effect", "mods": {}, "trigger": {"type": "onDamageLifesteal", "value": 0.08}},
	"enchantThunderAttribute": {"slot": "shoulderL", "type": "attribute", "mods": {"atk": 3}, "trigger": {}},
	"enchantThunder": {"slot": "shoulderL", "type": "effect", "mods": {}, "trigger": {"type": "onThirdAttackTrueDamage", "value": 25}},
	"enchantTestAgility": {"slot": "gloveL", "type": "attribute", "mods": {"atk": 3}, "trigger": {}},
	"enchantTestLifesteal": {"slot": "armor", "type": "effect", "mods": {}, "trigger": {"type": "onDamageLifesteal", "value": 0.1}},
	"enchantTestFrost": {"slot": "boots", "type": "effect", "mods": {}, "trigger": {"type": "onAttackStatus", "status": "slow", "chance": 0.3, "duration": 2}},
	"enchantTestThunder": {"slot": "belt", "type": "attribute", "mods": {"speed": 3}, "trigger": {}},
}

const NEW_ROWS := [
	{"slot": "shoulderR", "type": "attribute", "mods": {"def": 3}, "trigger": {}},
	{"slot": "shoulderR", "type": "effect", "mods": {}, "trigger": {"type": "onAttackTrueDamage", "value": 10}},
	{"slot": "armor", "type": "attribute", "mods": {"maxHp": 30}, "trigger": {}},
	{"slot": "gloveL", "type": "effect", "mods": {}, "trigger": {"type": "onAttackStatus", "status": "slow", "chance": 0.2, "duration": 2}},
	{"slot": "gloveR", "type": "attribute", "mods": {"atk": 2}, "trigger": {}},
	{"slot": "gloveR", "type": "effect", "mods": {}, "trigger": {"type": "onThirdAttackTrueDamage", "value": 20}},
	{"slot": "belt", "type": "effect", "mods": {}, "trigger": {"type": "onAttackTrueDamage", "value": 10}},
	{"slot": "legs", "type": "attribute", "mods": {"maxHp": 20}, "trigger": {}},
	{"slot": "legs", "type": "effect", "mods": {}, "trigger": {"type": "onAttackStatus", "status": "slow", "chance": 0.2, "duration": 2}},
	{"slot": "boots", "type": "attribute", "mods": {"speed": 3}, "trigger": {}},
]

var page = null


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	page = load("res://Addons/DataEditor/DataEditorPage.gd").new()
	root.add_child(page)
	await process_frame
	for _tag in EXISTING:
		var _row: Dictionary = Find("enchantments", _tag)
		if _row.is_empty():
			printerr("缺少旧附魔：", _tag)
			quit(1)
			return
		ApplyEnchant(_row, _tag, EXISTING[_tag])
	for _spec in NEW_ROWS:
		var _tag := "enchant_%s_%s" % [_spec.slot, _spec.type]
		var _row: Dictionary = Find("enchantments", _tag)
		if _row.is_empty():
			_row = NewRow("enchantments", _tag)
		ApplyEnchant(_row, _tag, _spec)
		Upsert("items", "bp_" + _tag, {
			"tag": "bp_" + _tag, "name": "%s图纸" % _row.name, "category": "blueprint",
			"quality": "1", "icon": "scroll-unfurled", "desc": "临时测试图纸：学习%s。" % _row.name,
		})
		Upsert("enchantRecipes", "recipe_" + _tag, {
			"tag": "recipe_" + _tag, "name": _row.name, "door": "enchant", "output": _tag,
			"blueprint": "bp_" + _tag, "durationSeconds": 2.0, "successChance": 1.0,
			"refundRatio": 1.0, "workbench": "none", "cost": {"enchantDust": 3},
		})
		AddGood("bp_" + _tag)
	for _raw in page.get("_store").GetData("enchantRecipes"):
		if not (_raw is Dictionary):
			continue
		var _recipe: Dictionary = _raw
		var _enchant: Dictionary = Find("enchantments", str(_recipe.get("output", "")))
		if _enchant.is_empty():
			continue
		_recipe["name"] = _enchant.name
		var _blueprint: Dictionary = Find("items", str(_recipe.get("blueprint", "")))
		if not _blueprint.is_empty():
			_blueprint["name"] = "%s图纸" % _enchant.name
	page.call("MarkDirty", "enchantments")
	page.call("MarkDirty", "enchantRecipes")
	page.call("MarkDirty", "items")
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
	print("ENCHANT_SLOT_CATALOG ", "pASS" if _verify else "fAIL")
	page.queue_free()
	quit(0 if _verify else 1)


func ApplyEnchant(row: Dictionary, tag: String, spec: Dictionary) -> void:
	var _slot := str(spec._slot)
	var _type := str(spec._type)
	row["tag"] = tag
	row["slot"] = _slot
	row["type"] = _type
	row["name"] = "%s·%s" % [str(SLOTS.SLOT_NAMES[_slot]), "触发效果" if _type == "effect" else "属性附魔"]
	row["desc"] = "临时测试用%s附魔，数值以后在数据编辑器调整。" % ("触发效果" if _type == "effect" else "属性")
	row["mods"] = (spec.get("mods", {}) as Dictionary).duplicate(true)
	row["trigger"] = (spec.get("trigger", {}) as Dictionary).duplicate(true)
	row.erase("slots")


func NewRow(tableId: String, tag: String) -> Dictionary:
	var _rows: Array = page.get("_store").GetData(tableId)
	var _row: Dictionary = SCHEMA.MakeRow(SCHEMA.GetTable(tableId))
	_row["tag"] = tag
	_rows.append(_row)
	return _row


func Upsert(tableId: String, tag: String, values: Dictionary) -> void:
	var _row: Dictionary = Find(tableId, tag)
	if _row.is_empty():
		_row = NewRow(tableId, tag)
	for _key in values.keys():
		_row[_key] = values[_key]
	page.call("MarkDirty", tableId)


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


func Find(tableId: String, tag: String) -> Dictionary:
	for _raw in page.get("_store").GetData(tableId):
		if _raw is Dictionary and str((_raw as Dictionary).get("tag", "")) == tag:
			return _raw
	return {}


func Verify() -> bool:
	var _store := STORE.new()
	if not bool(_store.LoadAll().get("ok", false)):
		return false
	var _counts := {}
	for _raw in _store.GetData("enchantments"):
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		var _slot := str(_row.get("slot", ""))
		var _type := str(_row.get("type", ""))
		if _row.has("slots") or not SLOTS.EQUIP_SLOTS.has(_slot):
			return false
		if not _counts.has(_slot):
			_counts[_slot] = {"attribute": 0, "effect": 0}
		_counts[_slot][_type] = int(_counts[_slot][_type]) + 1
	for _slot in SLOTS.EQUIP_SLOTS:
		if int((_counts.get(_slot, {}) as Dictionary).get("attribute", 0)) < 1 or int((_counts.get(_slot, {}) as Dictionary).get("effect", 0)) < 1:
			return false
	return true
