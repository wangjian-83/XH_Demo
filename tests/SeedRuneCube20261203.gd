extends SceneTree











const DATA_STORE_SCRIPT := preload("res://Addons/DataEditor/DataStore.gd")
const DATA_VALIDATOR_SCRIPT := preload("res://Addons/DataEditor/DataValidator.gd")

const WEAPON_SLOTS := ["weapon", "weaponOff"]
const ARMOR_SLOTS := ["helmet", "shoulderL", "shoulderR", "armor", "gloveL", "gloveR", "belt", "legs", "boots"]

const MATERIAL_TYPES := {
	"铁矿石": "ore",
	"人参": "herb", "白术": "herb", "茯苓": "herb", "甘草": "herb",
	"当归": "herb", "川芎": "herb", "白芍": "herb", "熟地黄": "herb",
	"山茱萸": "herb", "山药": "herb", "泽泻": "herb", "牡丹皮": "herb",
	"桂枝": "herb", "生姜": "herb", "大枣": "herb", "柴胡": "herb",
	"黄芩": "herb", "半夏": "herb",
	"宁神花": "herb", "银叶草": "herb", "野刺草": "herb", "魔皇草": "herb", "荆棘藻": "herb",
	"亚麻布": "cloth", "亚麻布卷": "cloth", "丝绸": "cloth", "布匹": "cloth",
	"皮革": "leather",
	"木材": "wood",
	"星光红宝石": "gem", "皇家红宝石": "gem", "隐秘水晶": "gem",
	"粗线": "thread", "细线": "thread", "符文线": "thread",
	"奥术之尘": "powder", "梦境之尘": "powder",
	"通用零件": "parts",
	"空瓶": "container",
	"石料": "stone",
	"兽肉": "other",
}

const RUNE_TYPES := {
	"雷符": "thunder",
	"风符": "wind",
	"毒雾符": "poison",
	"火攻灵符": "fire",
	"霜寒符": "frost",
	"眩晕符": "stun",
}


const SYNTH_RECIPES := [
	{
		"name": "合成·雷纹皮甲",
		"desc": "合成盒：护甲×2 + 矿石×2 + 雷符×1。",
		"output": {"学徒皮甲": 1},
		"components": [
			{"match": {"category": "equipment", "equipType": "armor"}, "threshold": 2},
			{"match": {"category": "material", "materialType": "ore"}, "threshold": 2},
			{"match": {"category": "rune", "runeType": "thunder"}, "threshold": 1},
		],
	},
	{
		"name": "合成·风纹战靴",
		"desc": "合成盒：护甲×2 + 皮革×2 + 风符×1。",
		"output": {"学徒战靴": 1},
		"components": [
			{"match": {"category": "equipment", "equipType": "armor"}, "threshold": 2},
			{"match": {"category": "material", "materialType": "leather"}, "threshold": 2},
			{"match": {"category": "rune", "runeType": "wind"}, "threshold": 1},
		],
	},
	{
		"name": "合成·灵纹长剑",
		"desc": "合成盒：武器×2 + 矿石×2 + 风符×1。",
		"output": {"青锋剑": 1},
		"components": [
			{"match": {"category": "equipment", "equipType": "weapon"}, "threshold": 2},
			{"match": {"category": "material", "materialType": "ore"}, "threshold": 2},
			{"match": {"category": "rune", "runeType": "wind"}, "threshold": 1},
		],
	},
	{
		"name": "合成·金创药",
		"desc": "合成盒：草药×3 + 容器×1。",
		"output": {"治疗药水": 2},
		"components": [
			{"match": {"category": "material", "materialType": "herb"}, "threshold": 3},
			{"match": {"category": "material", "materialType": "container"}, "threshold": 1},
		],
	},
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
		print("LOAD FAIL items/synth_recipes missing")
		quit(1)
		return

	var _stats := {"quality": 0, "equipType": 0, "materialType": 0, "rune": 0}
	var _maxItemId := 0
	for _raw in _items:
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		_maxItemId = maxi(_maxItemId, int(_row.get("id", 0)))
		if not _row.has("quality") or int(_row.get("quality", 0)) <= 0:
			_row["quality"] = 1
			_stats["quality"] += 1
		var _category := str(_row.get("category", ""))
		var _name := str(_row.get("name", "")).strip_edges()
		if _category == "equipment":
			var _equipType := EquipTypeOf(_row)
			if not _equipType.is_empty() and str(_row.get("equipType", "")) != _equipType:
				_row["equipType"] = _equipType
				_stats["equipType"] += 1
		elif _category == "material":
			var _materialType := str(MATERIAL_TYPES.get(_name, "other"))
			if str(_row.get("materialType", "")) != _materialType:
				_row["materialType"] = _materialType
				_stats["materialType"] += 1
		elif RUNE_TYPES.has(_name):
			_row["category"] = "rune"
			_row["runeType"] = str(RUNE_TYPES[_name])
			_stats["rune"] += 1

	
	var _knownNames := {}
	for _raw in _items:
		if _raw is Dictionary:
			_knownNames[str((_raw as Dictionary).get("name", ""))] = true
	var _addedBlueprints := 0
	for _recipe in SYNTH_RECIPES:
		var _blueprintName := str(_recipe["name"]) + "·图纸"
		if _knownNames.has(_blueprintName):
			continue
		_maxItemId += 1
		_items.append({
			"id": _maxItemId,
			"category": "blueprint",
			"categoryName": "图纸",
			"name": _blueprintName,
			"desc": "双击学习：%s。" % str(_recipe["name"]),
			"icon": "scroll-unfurled",
			"sprite": "",
			"quality": 1,
			"stats": {}, "skills": {}, "heartMethods": {}, "talents": {}, "equipment": {},
			"grant": {},
			"tier": 1, "maxTier": 1,
			"final": true,
			"mergeKey": "", "mergeName": "", "next": "",
		})
		_knownNames[_blueprintName] = true
		_addedBlueprints += 1

	
	var _recipeNames := {}
	var _maxRecipeId := 0
	for _raw in _recipes:
		if _raw is Dictionary:
			_recipeNames[str((_raw as Dictionary).get("name", ""))] = true
			_maxRecipeId = maxi(_maxRecipeId, int((_raw as Dictionary).get("id", 0)))
	var _addedRecipes := 0
	for _recipe in SYNTH_RECIPES:
		if _recipeNames.has(str(_recipe["name"])):
			continue
		_maxRecipeId += 1
		_recipes.append({
			"id": _maxRecipeId,
			"name": str(_recipe["name"]),
			"door": "synth",
			"desc": str(_recipe["desc"]),
			"output": (_recipe["output"] as Dictionary).duplicate(true),
			"components": (_recipe["components"] as Array).duplicate(true),
			"blueprint": str(_recipe["name"]) + "·图纸",
			"durationSeconds": 2.0,
			"workbench": "none",
			"landing": "bag",
			"failPenalty": 0.3,
		})
		_addedRecipes += 1

	print("ITEM STATS ", _stats)
	print("ADDED blueprints=", _addedBlueprints, " recipes=", _addedRecipes)

	var _findings: Array = DATA_VALIDATOR_SCRIPT.Validate(_store.tables)
	var _errors := 0
	for _finding in _findings:
		if str((_finding as Dictionary).get("level", "")) == "error":
			_errors += 1
			print("VALIDATE ERROR ", _finding)
	if _errors > 0:
		print("ABORT：校验有 error，不落盘")
		quit(1)
		return

	print("SAVE items ", _store.SaveTable("items"))
	print("SAVE synth_recipes ", _store.SaveTable("synthRecipes"))
	quit(0)



func EquipTypeOf(row: Dictionary) -> String:
	var _grant: Dictionary = row.get("grant", {}) if row.get("grant") is Dictionary else {}
	var _slot := str(_grant.get("slot", "")).strip_edges()
	if WEAPON_SLOTS.has(_slot):
		return "weapon"
	if ARMOR_SLOTS.has(_slot):
		return "armor"
	var _mergeKey := str(row.get("mergeKey", ""))
	if _mergeKey.contains("sword") or _mergeKey.contains("axe") or _mergeKey.contains("weapon"):
		return "weapon"
	return "armor"
