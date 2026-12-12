extends SceneTree

## 2026-12-03 清理：合成图纸不需要学习（面板全列、只看材料），
## 上一轮为四条合成盒配方新建的图纸物品作废，从物品表删除。
## 运行：godot --headless --path . --script res://tests/CleanupSynthBlueprints20261203.gd

const DATA_STORE_SCRIPT := preload("res://Addons/DataEditor/DataStore.gd")
const DATA_VALIDATOR_SCRIPT := preload("res://Addons/DataEditor/DataValidator.gd")

const BLUEPRINT_NAMES := [
	"合成·雷纹皮甲·图纸", "合成·风纹战靴·图纸",
	"合成·灵纹长剑·图纸", "合成·金创药·图纸",
]
const RECIPE_NAMES := [
	"合成·雷纹皮甲", "合成·风纹战靴", "合成·灵纹长剑", "合成·金创药",
]


func _initialize() -> void:
	var _store = DATA_STORE_SCRIPT.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		print("LOAD FAIL ", _loaded)
		quit(1)
		return
	var _items: Array = _store.GetData("items")
	var _recipes: Array = _store.GetData("synthRecipes")
	if _items == null or _recipes == null:
		print("LOAD FAIL items/synth_recipes")
		quit(1)
		return
	var _removed := 0
	for _i in range(_items.size() - 1, -1, -1):
		var _raw: Variant = _items[_i]
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		if str(_row.get("category", "")) == "blueprint" \
				and BLUEPRINT_NAMES.has(str(_row.get("name", ""))):
			_items.remove_at(_i)
			_removed += 1
	var _cleared := 0
	for _rawRecipe in _recipes:
		if not (_rawRecipe is Dictionary):
			continue
		var _recipe: Dictionary = _rawRecipe
		if RECIPE_NAMES.has(str(_recipe.get("name", ""))) and not str(_recipe.get("blueprint", "")).is_empty():
			_recipe["blueprint"] = ""
			_cleared += 1
	print("REMOVED ", _removed, " CLEARED blueprint ", _cleared)
	var _findings: Array = DATA_VALIDATOR_SCRIPT.Validate(_store.tables)
	for _finding in _findings:
		if str((_finding as Dictionary).get("level", "")) == "error":
			print("VALIDATE ERROR ", _finding)
			quit(1)
			return
	print("SAVE items ", _store.SaveTable("items"))
	print("SAVE synth_recipes ", _store.SaveTable("synthRecipes"))
	quit(0)
