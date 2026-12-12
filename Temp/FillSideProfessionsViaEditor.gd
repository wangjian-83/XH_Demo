extends SceneTree

## 一次性副业测试数据填充：只走 GDEditor 页面的新建、校验、保存链。

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const STORE := preload("res://Addons/DataEditor/DataStore.gd")

const CATEGORY_NAMES := {
	"character": "角色",
	"equipment": "装备",
	"skill": "技能",
	"artifact": "法器",
	"talent": "天赋",
	"heart": "心法",
	"material": "材料",
	"consumable": "消耗品",
	"blueprint": "图纸",
}

var page = null
var added := 0
var updated := 0
var dirtyTables: Array = []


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

	FillItems()
	FillAlchemy()
	FillForge()
	FillTailor()
	FillTalisman()
	FillSynth()
	FillEnchants()
	FillShop()
	FillTeach()

	page.call("RefreshRowList", false, false)
	page.call("RebuildForm")
	page.call("OnValidatePressed")
	var _errors := int(page.call("DebugErrorCount"))
	if _errors > 0:
		printerr("副业测试数据校验失败：%d 错误，已阻止保存" % _errors)
		print("GDEDITOR_STATUS ", str(page.get("statusLabel").text))
		quit(1)
		return

	page.call("OnSavePressed")
	var _status := str(page.get("statusLabel").text)
	print("GDEDITOR_STATUS ", _status)
	if _status.contains("失败") or _status.contains("错误"):
		quit(1)
		return

	var _verify := VerifySavedData()
	print("SIDE_PROFESSION_DATA_FILL ", "pASS" if _verify else "fAIL", " added=", added, " updated=", updated)
	page.queue_free()
	quit(0 if _verify else 1)


func FillItems() -> void:
	var _materials := [
		Item("matReusableParts", "通用零件", "material", "cog", "暗黑 3 风格测试材料，用于基础锻造。"),
		Item("matArcaneDust", "奥术之尘", "material", "crystal-ball", "暗黑 3 风格测试材料，用于锻造与附魔。"),
		Item("matVeiledCrystal", "隐秘水晶", "material", "gem-pendant", "暗黑 3 风格稀有测试材料。"),
		Item("matIron", "铁矿石", "material", "cog", "锻造基础材料。"),
		Item("matLeather", "皮革", "material", "feather", "裁缝基础材料。"),
		Item("matLinen", "亚麻布", "material", "lotus-flower", "魔兽世界裁缝基础材料。"),
		Item("matLinenBolt", "亚麻布卷", "material", "scroll-unfurled", "由亚麻布整理而成的裁缝材料。"),
		Item("matCoarseThread", "粗线", "material", "scroll-unfurled", "低阶裁缝材料。"),
		Item("matSilk", "丝绸", "material", "lotus-flower", "中阶裁缝材料。"),
		Item("matFineThread", "细线", "material", "scroll-unfurled", "中阶裁缝材料。"),
		Item("matDreamDust", "梦境之尘", "material", "crystal-ball", "高阶裁缝测试材料。"),
		Item("matStarRuby", "星光红宝石", "material", "gem-pendant", "高阶裁缝测试宝石。"),
		Item("matRuneThread", "符文线", "material", "scroll-unfurled", "高阶裁缝测试材料。"),
		Item("matPeacebloom", "宁神花", "material", "lotus-flower", "魔兽世界炼金基础草药。"),
		Item("matSilverleaf", "银叶草", "material", "lotus-flower", "魔兽世界炼金基础草药。"),
		Item("matBriarthorn", "野刺草", "material", "lotus-flower", "魔兽世界炼金草药。"),
		Item("matMageroyal", "魔皇草", "material", "lotus-flower", "魔兽世界炼金草药。"),
		Item("matStranglekelp", "荆棘藻", "material", "lotus-flower", "魔兽世界炼金草药。"),
		Item("matEmptyVial", "空瓶", "material", "healing", "炼金药水容器。"),
		Item("matRoyalRuby", "皇家红宝石", "material", "gem-pendant", "合成测试产物，参考暗黑 3 珠宝设计。"),
	]
	var _products := [
		Equipment("testForgeApprenticeAxe", "学徒宽斧", "weapon", "crossed-swords", {"atk": 14}, "参考暗黑 3 Apprentice Broad Axe。"),
		Equipment("testForgeApprenticeBoots", "学徒战靴", "boots", "boots", {"def": 4, "speed": 2}, "参考暗黑 3 Apprentice Boots。"),
		Equipment("testForgeLeatherDoublet", "学徒皮甲", "armor", "chest-armor", {"def": 6, "maxHp": 20}, "参考暗黑 3 Apprentice Leather Doublet。"),
		Equipment("testForgeSplintCuirass", "熟练工板甲胸", "armor", "chest-armor", {"def": 10, "maxHp": 35}, "参考暗黑 3 Journeyman Splint Cuirass。"),
		Equipment("testForgeSacredTarge", "学徒圣盾", "weaponOff", "castle", {"def": 8, "maxHp": 20}, "参考暗黑 3 Apprentice Sacred Targe。"),
		Equipment("testTailorLinenBelt", "亚麻腰带", "belt", "ring", {"maxHp": 10}, "参考魔兽世界 Linen Belt。"),
		Equipment("testTailorAzureHood", "碧蓝丝绸兜帽", "helmet", "castle", {"def": 3, "maxMp": 15}, "参考魔兽世界 Azure Silk Hood。"),
		Equipment("testTailorSilkHeadband", "丝绸头带", "helmet", "feather", {"speed": 3}, "参考魔兽世界 Silk Headband。"),
		Equipment("testTailorCrimsonVest", "深红丝绸背心", "armor", "chest-armor", {"def": 5, "maxHp": 25, "speed": 2}, "参考魔兽世界 Crimson Silk Vest。"),
		Equipment("testTailorWoolShoulderL", "双线毛料护肩·左", "shoulderL", "muscle-up", {"def": 3}, "参考魔兽世界 Double-stitched Woolen Shoulders。"),
		Equipment("testTailorWoolShoulderR", "双线毛料护肩·右", "shoulderR", "muscle-up", {"def": 3}, "参考魔兽世界 Double-stitched Woolen Shoulders。"),
		Consumable("potionMinorHealing", "初级治疗药水", "healing", {"target": "ally", "heal": 40}, "参考魔兽世界 Minor Healing Potion。"),
		Consumable("potionLesserHealing", "次级治疗药水", "healing", {"target": "ally", "heal": 80}, "参考魔兽世界 Lesser Healing Potion。"),
		Consumable("potionHealing", "治疗药水", "healing", {"target": "ally", "heal": 120}, "参考魔兽世界 Healing Potion。"),
		Consumable("potionLesserMana", "次级法力药水", "crystal-ball", {"target": "ally", "mp": 25}, "参考魔兽世界 Lesser Mana Potion。"),
		Consumable("potionGreaterMana", "强效法力药水", "crystal-ball", {"target": "ally", "mp": 50}, "参考魔兽世界 Greater Mana Potion。"),
		Consumable("talismanHealing", "战斗治疗符", "healing", {"target": "ally", "heal": 50}, "战斗符测试数据。"),
		Consumable("talismanMana", "战斗法力符", "crystal-ball", {"target": "ally", "mp": 30}, "战斗符测试数据。"),
		Consumable("talismanFrost", "霜寒符", "crystal-ball", {"target": "enemy", "status": "slow", "duration": 2}, "使目标迟缓 2 回合。"),
		Consumable("talismanStun", "眩晕符", "lightning-arc", {"target": "enemy", "status": "stun", "duration": 1}, "使目标眩晕 1 回合。"),
		Consumable("talismanReveal", "透视符", "crystal-eye", {}, "测试制作与入包；透视状态尚未接入。"),
		Consumable("talismanSwift", "神行符", "feather", {}, "测试制作与入包；日常加速状态尚未接入。"),
		Consumable("synthGreaterHealing", "强效治疗药水", "healing", {"target": "ally", "heal": 150}, "合成测试产物。"),
		Consumable("synthGreaterMana", "强效法力药水", "crystal-ball", {"target": "ally", "mp": 60}, "合成测试产物。"),
	]
	for _row in _materials:
		Upsert("items", str(_row.get("tag", "")), _row)
	for _row in _products:
		Upsert("items", str(_row.get("tag", "")), _row)


func FillAlchemy() -> void:
	var _specs := [
		["alchemyMinorHealing", "初级治疗药水", "potionMinorHealing", {"matPeacebloom": 1, "matSilverleaf": 1, "matEmptyVial": 1}],
		["alchemyLesserHealing", "次级治疗药水", "potionLesserHealing", {"potionMinorHealing": 1, "matBriarthorn": 1}],
		["alchemyHealing", "治疗药水", "potionHealing", {"matBriarthorn": 2, "matMageroyal": 1}],
		["alchemyLesserMana", "次级法力药水", "potionLesserMana", {"matMageroyal": 1, "matStranglekelp": 1, "matEmptyVial": 1}],
		["alchemyGreaterMana", "强效法力药水", "potionGreaterMana", {"matMageroyal": 2, "matStranglekelp": 2}],
	]
	for _spec in _specs:
		AddRecipeWithBlueprint(str(_spec[0]), str(_spec[1]), "alchemy", str(_spec[2]), _spec[3])


func FillForge() -> void:
	var _specs := [
		["forgeApprenticeAxe", "学徒宽斧", "testForgeApprenticeAxe", {"matReusableParts": 3, "matIron": 2}],
		["forgeApprenticeBoots", "学徒战靴", "testForgeApprenticeBoots", {"matReusableParts": 2, "matLeather": 2}],
		["forgeLeatherDoublet", "学徒皮甲", "testForgeLeatherDoublet", {"matReusableParts": 3, "matLeather": 3}],
		["forgeSplintCuirass", "熟练工板甲胸", "testForgeSplintCuirass", {"matReusableParts": 10, "matArcaneDust": 10, "matVeiledCrystal": 5}],
		["forgeSacredTarge", "学徒圣盾", "testForgeSacredTarge", {"matReusableParts": 4, "matIron": 3}],
	]
	for _spec in _specs:
		AddRecipeWithBlueprint(str(_spec[0]), str(_spec[1]), "forge", str(_spec[2]), _spec[3])


func FillTailor() -> void:
	var _specs := [
		["tailorLinenBelt", "亚麻腰带", "testTailorLinenBelt", {"matLinenBolt": 1, "matCoarseThread": 1}],
		["tailorAzureHood", "碧蓝丝绸兜帽", "testTailorAzureHood", {"matSilk": 2, "matFineThread": 1}],
		["tailorSilkHeadband", "丝绸头带", "testTailorSilkHeadband", {"matSilk": 3, "matFineThread": 2}],
		["tailorCrimsonVest", "深红丝绸背心", "testTailorCrimsonVest", {"matSilk": 4, "matFineThread": 2}],
		["tailorWoolShoulders", "双线毛料护肩", "testTailorWoolShoulderL", {"matLinenBolt": 3, "matFineThread": 2}],
	]
	for _spec in _specs:
		var _output := {str(_spec[2]): 1}
		if str(_spec[0]) == "tailorWoolShoulders":
			_output["testTailorWoolShoulderR"] = 1
		AddRecipeWithBlueprint(str(_spec[0]), str(_spec[1]), "tailor", str(_spec[2]), _spec[3], _output)


func FillTalisman() -> void:
	var _specs := [
		["talismanHealing", "战斗治疗符", "talismanHealing", {"matReusableParts": 1, "matPeacebloom": 1}],
		["talismanMana", "战斗法力符", "talismanMana", {"matReusableParts": 1, "matArcaneDust": 1}],
		["talismanFrost", "霜寒符", "talismanFrost", {"matReusableParts": 1, "matVeiledCrystal": 1}],
		["talismanStun", "眩晕符", "talismanStun", {"matReusableParts": 1, "matArcaneDust": 2}],
		["talismanReveal", "透视符", "talismanReveal", {"matReusableParts": 1, "matVeiledCrystal": 1}],
		["talismanSwift", "神行符", "talismanSwift", {"matReusableParts": 1, "matArcaneDust": 1}],
	]
	for _spec in _specs:
		AddRecipeWithBlueprint(str(_spec[0]), str(_spec[1]), "talisman", str(_spec[2]), _spec[3])


func FillSynth() -> void:
	var _specs := [
		["synthGreaterHealing", "强效治疗药水", {"potionHealing": 2, "matArcaneDust": 1}, {"synthGreaterHealing": 1}],
		["synthGreaterMana", "强效法力药水", {"potionGreaterMana": 2, "matArcaneDust": 1}, {"synthGreaterMana": 1}],
		["synthRoyalRuby", "皇家红宝石", {"matVeiledCrystal": 3, "matArcaneDust": 2}, {"matRoyalRuby": 1}],
		["synthHeartFlame", "合成心法·烈焰", {"matRoyalRuby": 1, "matArcaneDust": 5}, {"heartFlame1": 1}],
		["synthArtifactOrb", "合成法器·聚灵珠", {"matRoyalRuby": 1, "matVeiledCrystal": 2}, {"artifactOrb1": 1}],
	]
	for _spec in _specs:
		AddRecipeWithBlueprint(str(_spec[0]), str(_spec[1]), "synth", str((_spec[3] as Dictionary).keys()[0]), _spec[2], _spec[3])


func FillEnchants() -> void:
	var _enchants := [
		{"tag": "enchantTestAgility", "name": "附魔武器·敏捷", "icon": "feather", "desc": "测试附魔：攻击后追加 8 点真实伤害。", "trigger": {"type": "onAttackTrueDamage", "value": 8}},
		{"tag": "enchantTestLifesteal", "name": "附魔武器·吸血", "icon": "heart-key", "desc": "测试附魔：造成伤害后回复 10%。", "trigger": {"type": "onDamageLifesteal", "value": 0.10}},
		{"tag": "enchantTestFrost", "name": "附魔武器·冰霜", "icon": "crystal-ball", "desc": "测试附魔：30% 概率迟缓 2 回合。", "trigger": {"type": "onAttackStatus", "status": "slow", "chance": 0.30, "duration": 2}},
		{"tag": "enchantTestThunder", "name": "附魔武器·雷霆", "icon": "lightning-arc", "desc": "测试附魔：每第三次攻击追加 30 点真实伤害。", "trigger": {"type": "onThirdAttackTrueDamage", "value": 30}},
	]
	for _row in _enchants:
		Upsert("enchantments", str(_row.get("tag", "")), _row)
	var _recipes := [
		["recipeTestAgility", "附魔武器·敏捷", "enchantTestAgility", {"enchantDust": 4}, "bpEnchantTestAgility"],
		["recipeTestLifesteal", "附魔武器·吸血", "enchantTestLifesteal", {"enchantDust": 6}, "bpEnchantTestLifesteal"],
		["recipeTestFrost", "附魔武器·冰霜", "enchantTestFrost", {"enchantDust": 5}, "bpEnchantTestFrost"],
		["recipeTestThunder", "附魔武器·雷霆", "enchantTestThunder", {"enchantDust": 8}, "bpEnchantTestThunder"],
	]
	for _spec in _recipes:
		var _blueprintTag := str(_spec[4])
		Upsert("items", _blueprintTag, Item(_blueprintTag, str(_spec[1]) + "·图纸", "blueprint",
			"scroll-unfurled", "双击学习：%s。" % str(_spec[1])))
		Upsert("enchantRecipes", str(_spec[0]), {
			"tag": str(_spec[0]), "name": str(_spec[1]), "door": "enchant",
			"output": str(_spec[2]), "cost": _spec[3], "blueprint": _blueprintTag,
			"durationSeconds": 2.0, "workbench": "none",
		})


func FillShop() -> void:
	var _goods: Array = []
	for _tag in MaterialTags():
		_goods.append({"item": _tag, "qty": 20, "price": 0})
	for _tag in BlueprintTags():
		_goods.append({"item": _tag, "qty": 1, "price": 1})
	Upsert("npcShops", "bpMerchantShop", {"goods": _goods})


func FillTeach() -> void:
	var _offers: Array = []
	for _tag in RecipeTags():
		_offers.append({"recipe": _tag, "price": 1})
	Upsert("npcTeach", "herbMasterTeach", {"offers": _offers})


func AddRecipeWithBlueprint(key: String, name: String, door: String, outputTag: String,
		materials: Dictionary, output: Dictionary = {}) -> void:
	var _blueprintTag := "bp_" + key
	Upsert("items", _blueprintTag, Item(_blueprintTag, name + "·图纸", "blueprint", "scroll-unfurled",
		"双击学习：%s。测试配方，暂不要求工作台。" % name))
	var _actualOutput := output
	if _actualOutput.is_empty():
		_actualOutput = {outputTag: 1}
	var _tableId := door + "recipes"
	Upsert(_tableId, key, {
		"tag": key,
		"name": name,
		"door": door,
		"desc": "测试配方，参考暗黑 3 / 魔兽世界配方结构；数值仅用于验收。",
		"output": _actualOutput,
		"materials": materials,
		"blueprint": _blueprintTag,
		"durationSeconds": 2.0,
		"workbench": "none",
	})


func Item(tag: String, name: String, category: String, icon: String, desc: String) -> Dictionary:
	return {
		"tag": tag,
		"name": name,
		"category": category,
		"categoryName": str(CATEGORY_NAMES.get(category, category)),
		"desc": desc,
		"icon": icon,
		"sprite": "",
		"tier": 1,
		"maxTier": 1,
		"final": true,
		"mergeKey": tag,
		"mergeName": name,
		"next": "",
		"grant": {},
		"stats": {},
	}


func Equipment(tag: String, name: String, slot: String, icon: String, stats: Dictionary, desc: String) -> Dictionary:
	var _row := Item(tag, name, "equipment", icon, desc)
	_row["grant"] = {"type": "equipment", "slot": slot, "skillIds": [], "affix_pool": []}
	_row["stats"] = stats
	return _row


func Consumable(tag: String, name: String, icon: String, battleUse: Dictionary, desc: String) -> Dictionary:
	var _row := Item(tag, name, "consumable", icon, desc)
	_row["battleUse"] = battleUse
	return _row


func Upsert(tableId: String, tag: String, values: Dictionary) -> void:
	var _rows: Array = page.get("_store").GetData(tableId)
	var _found: Dictionary = {}
	for _raw in _rows:
		if _raw is Dictionary and str((_raw as Dictionary).get("tag", "")) == tag:
			_found = _raw
			break
	if _found.is_empty():
		var _table := SCHEMA.GetTable(tableId)
		_found = SCHEMA.MakeRow(_table)
		_found["tag"] = tag
		_rows.append(_found)
		added += 1
	else:
		updated += 1
	for _key in values.keys():
		_found[_key] = values[_key]
	if not dirtyTables.has(tableId):
		dirtyTables.append(tableId)
	page.call("MarkDirty", tableId)


func MaterialTags() -> Array:
	return [
		"matReusableParts", "matArcaneDust", "matVeiledCrystal", "matIron", "matLeather",
		"matLinen", "matLinenBolt", "matCoarseThread", "matSilk", "matFineThread",
		"matDreamDust", "matStarRuby", "matRuneThread", "matPeacebloom", "matSilverleaf",
		"matBriarthorn", "matMageroyal", "matStranglekelp", "matEmptyVial", "matRoyalRuby",
	]


func BlueprintTags() -> Array:
	return [
		"bpFangSijunzi", "bpFangSiwu", "bpFangLiuwei", "bpFangGuizhi", "bpFangXiaochaihu",
		"bpAlchemyMinorHealing", "bpAlchemyLesserHealing", "bpAlchemyHealing",
		"bpAlchemyLesserMana", "bpAlchemyGreaterMana",
		"bpForgeApprenticeAxe", "bpForgeApprenticeBoots", "bpForgeLeatherDoublet",
		"bpForgeSplintCuirass", "bpForgeSacredTarge",
		"bpTailorLinenBelt", "bpTailorAzureHood", "bpTailorSilkHeadband",
		"bpTailorCrimsonVest", "bpTailorWoolShoulders",
		"bpTalismanHealing", "bpTalismanMana", "bpTalismanFrost", "bpTalismanStun",
		"bpTalismanReveal", "bpTalismanSwift",
		"bpSynthGreaterHealing", "bpSynthGreaterMana", "bpSynthRoyalRuby",
		"bpSynthHeartFlame", "bpSynthArtifactOrb",
	]


func RecipeTags() -> Array:
	return [
		"alchemyFangSijunzi", "alchemyFangSiwu", "alchemyFangLiuwei", "alchemyFangGuizhi", "alchemyFangXiaochaihu",
		"alchemyMinorHealing", "alchemyLesserHealing", "alchemyHealing",
		"alchemyLesserMana", "alchemyGreaterMana",
		"forgeApprenticeAxe", "forgeApprenticeBoots", "forgeLeatherDoublet",
		"forgeSplintCuirass", "forgeSacredTarge",
		"tailorLinenBelt", "tailorAzureHood", "tailorSilkHeadband",
		"tailorCrimsonVest", "tailorWoolShoulders",
		"talismanHealing", "talismanMana", "talismanFrost", "talismanStun",
		"talismanReveal", "talismanSwift",
		"synthGreaterHealing", "synthGreaterMana", "synthRoyalRuby",
		"synthHeartFlame", "synthArtifactOrb",
		"recipeTestAgility", "recipeTestLifesteal", "recipeTestFrost", "recipeTestThunder",
	]


func VerifySavedData() -> bool:
	var _store = STORE.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		printerr("保存后重载失败：", _loaded.get("errors", {}))
		return false
	var _required := {
		"items": ["matReusableParts", "testForgeApprenticeAxe", "testTailorLinenBelt",
			"talismanFrost", "synthGreaterHealing", "bpForgeApprenticeAxe"],
		"alchemyRecipes": ["alchemyMinorHealing"],
		"forgeRecipes": ["forgeApprenticeAxe", "forgeSplintCuirass"],
		"tailorRecipes": ["tailorLinenBelt", "tailorWoolShoulders"],
		"talismanRecipes": ["talismanHealing", "talismanFrost"],
		"synthRecipes": ["synthGreaterHealing", "synthArtifactOrb"],
		"enchantments": ["enchantTestAgility"],
		"enchantRecipes": ["recipeTestAgility", "recipeTestLifesteal", "recipeTestFrost", "recipeTestThunder"],
		"npcShops": ["bpMerchantShop"],
		"npcTeach": ["herbMasterTeach"],
	}
	for _tableId in _required.keys():
		var _rows: Array = _store.GetData(_tableId)
		for _tag in _required[_tableId]:
			var _found := false
			for _raw in _rows:
				if _raw is Dictionary and str((_raw as Dictionary).get("tag", "")) == str(_tag):
					_found = true
					break
			if not _found:
				printerr("保存后缺少记录：%s / %s" % [_tableId, _tag])
				return false
	for _tableId in dirtyTables:
		var _path: String = "res://Assets/Config/data/" + str(_tableId) + ".json.bak"
		if not FileAccess.file_exists(_path):
			printerr("缺少 GDEditor 备份：", _path)
			return false
	print("GDEDITOR_TABLE_COUNTS items=", _store.GetData("items").size(),
		" alchemy=", _store.GetData("alchemyRecipes").size(),
		" forge=", _store.GetData("forgeRecipes").size(),
		" tailor=", _store.GetData("tailorRecipes").size(),
		" talisman=", _store.GetData("talismanRecipes").size(),
		" synth=", _store.GetData("synthRecipes").size(),
		" enchants=", _store.GetData("enchantRecipes").size())
	return true
