extends SceneTree

## 2026-12-03 清理：删除旧 6 条固定材料合成配方（无类型格，永远做不了）及其图纸。
##  - synth_recipes：删除所有没有 components 的行；
##  - items：删除对应图纸物品（合成法力药水只删 synth 那张，密炼那张保留）；
##  - npc_shops：移除这些图纸的货架条目；
##  - npc_teach：移除对应 insegn 条目（重复的「强效法力药水」只删第二条）。
## 运行：godot --headless --path . --script res://tests/CleanupOldSynth20261203.gd

const DATA_STORE_SCRIPT := preload("res://Addons/DataEditor/DataStore.gd")
const DATA_VALIDATOR_SCRIPT := preload("res://Addons/DataEditor/DataValidator.gd")

## 要删的图纸物品：名称 + （可选）tag 精确匹配。
const DROP_BLUEPRINTS := [
	{"name": "强效治疗药水·图纸", "tag": ""},
	{"name": "强效法力药水·图纸", "tag": "bpSynthGreaterMana"},
	{"name": "皇家红宝石·图纸", "tag": ""},
	{"name": "合成心法·烈焰·图纸", "tag": ""},
	{"name": "合成法器·聚灵珠·图纸", "tag": ""},
	{"name": "丹炉·图纸", "tag": ""},
]

## NPC 教学里要删的配方名（强效法力药水按"第二条重复"处理，不在这里）。
const DROP_TEACH := ["强效治疗药水", "皇家红宝石", "合成心法·烈焰", "合成法器·聚灵珠"]


func _initialize() -> void:
	var _store = DATA_STORE_SCRIPT.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		print("LOAD FAIL ", _loaded)
		quit(1)
		return
	var _recipes: Array = _store.GetData("synthRecipes")
	var _items: Array = _store.GetData("items")
	var _shops: Array = _store.GetData("npcShops")
	var _teaches: Array = _store.GetData("npcTeach")
	if _recipes == null or _items == null or _shops == null or _teaches == null:
		print("LOAD FAIL some table missing")
		quit(1)
		return

	# 1) 配方：删掉没有类型格的行。
	var _removedRecipes: Array = []
	for _i in range(_recipes.size() - 1, -1, -1):
		var _raw: Variant = _recipes[_i]
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		var _comps: Variant = _row.get("components", [])
		var _hasComponents: bool = _comps is Array and not (_comps as Array).is_empty()
		if str(_row.get("door", "")) == "synth" and not _hasComponents:
			_removedRecipes.append(str(_row.get("name", "")))
			_recipes.remove_at(_i)
	print("REMOVED recipes: ", _removedRecipes)

	# 2) 物品：删图纸物品（tag 精确 + 名称兜底）。
	var _removedItems := 0
	for _i in range(_items.size() - 1, -1, -1):
		var _rawItem: Variant = _items[_i]
		if not (_rawItem is Dictionary):
			continue
		var _item: Dictionary = _rawItem
		if str(_item.get("category", "")) != "blueprint":
			continue
		for _rule in DROP_BLUEPRINTS:
			var _nameOk := str(_item.get("name", "")) == str(_rule["name"])
			var _tag := str(_rule.get("tag", ""))
			if _tag.is_empty():
				if _nameOk:
					_items.remove_at(_i)
					_removedItems += 1
					break
			elif _nameOk and str(_item.get("tag", "")) == _tag:
				_items.remove_at(_i)
				_removedItems += 1
				break
	print("REMOVED blueprint items: ", _removedItems)

	# 3) 商店：移除这些图纸货架。
	var _removedGoods := 0
	for _rawShop in _shops:
		if not (_rawShop is Dictionary):
			continue
		var _shop: Dictionary = _rawShop
		var _goods: Array = _shop.get("goods", []) if _shop.get("goods", []) is Array else []
		for _i in range(_goods.size() - 1, -1, -1):
			var _entry: Dictionary = _goods[_i] if _goods[_i] is Dictionary else {}
			var _itemRef := str(_entry.get("item", ""))
			var _drop := false
			for _rule in DROP_BLUEPRINTS:
				if _itemRef == str(_rule["name"]) or (not str(_rule.get("tag", "")).is_empty() and _itemRef == str(_rule["tag"])):
					_drop = true
					break
			if _drop:
				_goods.remove_at(_i)
				_removedGoods += 1
	print("REMOVED shop goods: ", _removedGoods)

	# 4) 教学：删对应配方名；「强效法力药水」只保留第一条（密炼那张）。
	var _removedTeach := 0
	for _rawTeach in _teaches:
		if not (_rawTeach is Dictionary):
			continue
		var _teach: Dictionary = _rawTeach
		var _offers: Array = _teach.get("offers", []) if _teach.get("offers", []) is Array else []
		var _kept: Array = []
		var _seenMana := false
		for _offerRaw in _offers:
			if not (_offerRaw is Dictionary):
				continue
			var _offer: Dictionary = _offerRaw
			var _recipeName := str(_offer.get("recipe", ""))
			if DROP_TEACH.has(_recipeName):
				_removedTeach += 1
				continue
			if _recipeName == "强效法力药水":
				if _seenMana:
					_removedTeach += 1
					continue
				_seenMana = true
			_kept.append(_offer)
		_teach["offers"] = _kept
	print("REMOVED teach offers: ", _removedTeach)

	var _findings: Array = DATA_VALIDATOR_SCRIPT.Validate(_store.tables)
	for _finding in _findings:
		if str((_finding as Dictionary).get("level", "")) == "error":
			print("VALIDATE ERROR ", _finding)
			quit(1)
			return
	print("SAVE synth_recipes ", _store.SaveTable("synthRecipes"))
	print("SAVE items ", _store.SaveTable("items"))
	print("SAVE npc_shops ", _store.SaveTable("npcShops"))
	print("SAVE npc_teach ", _store.SaveTable("npcTeach"))
	quit(0)
