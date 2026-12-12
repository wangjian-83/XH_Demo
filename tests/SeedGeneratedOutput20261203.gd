extends SceneTree

## 2026-12-03 自动生成装备整备（走数据编辑器保存链）：
##  - affixes：补「智慧」词条（技能增伤=法伤倾向；锋锐/会心/轻身/坚韧/护体/缥缈/荆棘已有）；
##  - synth_recipes：三条装备配方改成 output_mode=generated（名称基/装备类型/槽位/品级/词条池），
##    金创药保持固定物品产物。
## 运行：godot --headless --path . --script res://tests/SeedGeneratedOutput20261203.gd

const DATA_STORE_SCRIPT := preload("res://Addons/DataEditor/DataStore.gd")
const DATA_VALIDATOR_SCRIPT := preload("res://Addons/DataEditor/DataValidator.gd")

## 配方名 -> 自动生成参数。
const GENERATED := {
	"合成·雷纹皮甲": {
		"genName": "皮甲", "genEquipType": "armor", "genSlot": "armor",
		"genQuality": 2, "genIcon": "chest-armor",
		"genAffixPool": ["坚韧", "护体"], "genCount": 1,
	},
	"合成·风纹战靴": {
		"genName": "战靴", "genEquipType": "armor", "genSlot": "boots",
		"genQuality": 1, "genIcon": "boots",
		"genAffixPool": ["轻身", "坚韧"], "genCount": 1,
	},
	"合成·灵纹长剑": {
		"genName": "长剑", "genEquipType": "weapon", "genSlot": "weapon",
		"genQuality": 2, "genIcon": "crossed-swords",
		"genAffixPool": ["锋锐", "会心"], "genCount": 1,
	},
}


func _initialize() -> void:
	var _store = DATA_STORE_SCRIPT.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		print("LOAD FAIL ", _loaded)
		quit(1)
		return
	var _affixes: Array = _store.GetData("affixes")
	var _recipes: Array = _store.GetData("synthRecipes")
	if _affixes == null or _recipes == null:
		print("LOAD FAIL affixes/synth_recipes")
		quit(1)
		return

	# 1) 补「智慧」词条（法伤倾向）；已有就跳过。
	var _hasWisdom := false
	var _maxAffixId := 0
	for _raw in _affixes:
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		_maxAffixId = maxi(_maxAffixId, int(_row.get("id", 0)))
		if str(_row.get("name", "")) == "智慧":
			_hasWisdom = true
	if not _hasWisdom:
		_maxAffixId += 1
		_affixes.append({
			"id": _maxAffixId,
			"name": "智慧",
			"desc": "技能伤害 +5%",
			"mods": {"skillDamage": 0.05},
		})
		print("ADDED affix 智慧")

	# 2) 三条装备配方改成自动生成。
	var _converted := 0
	for _rawRecipe in _recipes:
		if not (_rawRecipe is Dictionary):
			continue
		var _recipe: Dictionary = _rawRecipe
		var _name := str(_recipe.get("name", ""))
		if not GENERATED.has(_name):
			continue
		_recipe["outputMode"] = "generated"
		for _key in GENERATED[_name]:
			_recipe[_key] = GENERATED[_name][_key]
		_recipe.erase("output")
		_converted += 1
		print("CONVERTED ", _name)
	print("CONVERTED count: ", _converted)

	var _findings: Array = DATA_VALIDATOR_SCRIPT.Validate(_store.tables)
	for _finding in _findings:
		if str((_finding as Dictionary).get("level", "")) == "error":
			print("VALIDATE ERROR ", _finding)
			quit(1)
			return
	print("SAVE affixes ", _store.SaveTable("affixes"))
	print("SAVE synth_recipes ", _store.SaveTable("synthRecipes"))
	quit(0)
