extends SceneTree

## 通过数据编辑器 DataStore 保存链补附魔测试内容（不直写 JSON）：
##  - 4 个附魔加属性词条
##  - 4 张附魔图纸物品
##  - 4 条附魔配方补图纸/门类/耗时
## 运行：godot --headless --path . --script res://tests/SeedEnchantContent.gd

const DATA_STORE_SCRIPT := preload("res://Addons/DataEditor/DataStore.gd")


func _initialize() -> void:
	var _store = DATA_STORE_SCRIPT.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		print("LOAD FAIL ", _loaded)
		quit(1)
		return
	var _items: Array = _store.GetData("items")
	var _maxId := 0
	for _raw in _items:
		if _raw is Dictionary:
			_maxId = maxi(_maxId, int((_raw as Dictionary).get("id", 0)))
	var _template: Dictionary = {}
	for _raw in _items:
		if _raw is Dictionary and str((_raw as Dictionary).get("tag", "")) == "bpFangSijunzi":
			_template = (_raw as Dictionary).duplicate(true)
			break
	if _template.is_empty():
		print("NO TEMPLATE")
		quit(1)
		return
	var _blueprints := {
		"bpEnchantFlame": "烈焰附魔·图纸",
		"bpEnchantFrost": "霜寒附魔·图纸",
		"bpEnchantVampire": "汲血附魔·图纸",
		"bpEnchantThunder": "雷罚附魔·图纸",
	}
	for _tag in _blueprints.keys():
		if HasItem(_items, str(_tag)):
			continue
		_maxId += 1
		var _row: Dictionary = _template.duplicate(true)
		_row["id"] = _maxId
		_row["tag"] = str(_tag)
		_row["name"] = str(_blueprints[_tag])
		_row["desc"] = "双击学习：%s。" % str(_blueprints[_tag]).trim_suffix("·图纸")
		_items.append(_row)
	var _itemsSaved: Dictionary = _store.SaveTable("items")
	print("ITEMS ", _itemsSaved)

	var _enchantments: Array = _store.GetData("enchantments")
	var _modsByTag := {
		"enchantFlame": {"atk": 4},
		"enchantFrost": {"crit": 0.02},
		"enchantVampire": {"maxHp": 20},
		"enchantThunder": {"atk": 3},
	}
	for _raw in _enchantments:
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		var _tag := str(_row.get("tag", ""))
		if _modsByTag.has(_tag):
			_row["mods"] = (_modsByTag[_tag] as Dictionary).duplicate(true)
	var _enchSaved: Dictionary = _store.SaveTable("enchantments")
	print("ENCHANTMENTS ", _enchSaved)

	var _recipes: Array = _store.GetData("enchantRecipes")
	var _blueprintByRecipe := {
		"recipeFlame": "bpEnchantFlame",
		"recipeFrost": "bpEnchantFrost",
		"recipeVampire": "bpEnchantVampire",
		"recipeThunder": "bpEnchantThunder",
	}
	for _raw in _recipes:
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		var _tag := str(_row.get("tag", ""))
		if not _blueprintByRecipe.has(_tag):
			continue
		_row["door"] = "enchant"
		_row["blueprint"] = str(_blueprintByRecipe[_tag])
		_row["durationSeconds"] = 2.0
		_row["workbench"] = "none"
	var _recipesSaved: Dictionary = _store.SaveTable("enchantRecipes")
	print("ENCHANT_RECIPES ", _recipesSaved)
	quit(0 if bool(_itemsSaved.get("ok", false)) and bool(_enchSaved.get("ok", false))
		and bool(_recipesSaved.get("ok", false)) else 1)


func HasItem(items: Array, tag: String) -> bool:
	for _raw in items:
		if _raw is Dictionary and str((_raw as Dictionary).get("tag", "")) == tag:
			return true
	return false
