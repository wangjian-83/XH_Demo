extends SceneTree

## 制作链路探针：表清单、规则/执行器（图纸、材料、工作台、产出落点）、
## HUD 新按钮与相关脚本编译。不碰真实存档。


class FakeData:
	extends RefCounted
	var tables := {}
	var counts := {}
	var learned: Array = []
	var added: Array = []

	func Table(name: String) -> Variant:
		return tables.get(name, [])

	func IsRecipeLearned(tag: String) -> bool:
		return learned.has(tag)

	func CountItem(id: String) -> int:
		return int(counts.get(id, 0))

	func TakeItem(id: String, qty: int) -> bool:
		if int(counts.get(id, 0)) < qty:
			return false
		counts[id] = int(counts.get(id, 0)) - qty
		return true

	func AddItem(id: String, qty: int) -> Dictionary:
		added.append({"id": id, "qty": qty})
		return {"ok": true}

	func Item(id: String) -> Dictionary:
		return {"name": "物品_" + id, "tag": id}


func _initialize() -> void:
	var _ok := true
	var _rules = load("res://Assets/Scripts/Craft/CraftRules.gd")
	var _executor = load("res://Assets/Scripts/Craft/RecipeExecutor.gd")
	var _landingBag = load("res://Assets/Scripts/Craft/LandingBag.gd")
	var _modelDefine = load("res://Assets/Scripts/Data/DataModelDefine.gd")
	if _rules == null or _executor == null or _landingBag == null or _modelDefine == null:
		printerr("制作脚本加载失败")
		quit(1)
		return

	for _tableId in ["alchemyRecipes", "forgeRecipes", "tailorRecipes", "talismanRecipes", "synthRecipes"]:
		if not _modelDefine.REQUIRED_TABLES.has(_tableId):
			printerr("REQUIRED_TABLES 缺: ", _tableId)
			_ok = false
	if not _modelDefine.CATEGORIES.has("blueprint"):
		printerr("CATEGORIES 缺 blueprint")
		_ok = false

	var _recipe := {
		"tag": "rPotion", "door": "alchemy", "name": "小还丹",
		"output": {"potion1": 1},
		"materials": {"herb": 2},
		"blueprint": "bpPotion",
		"durationSeconds": 1.0,
		"workbench": "none",
	}
	var _forgeRecipe := _recipe.duplicate(true)
	_forgeRecipe["tag"] = "rSword"
	_forgeRecipe["door"] = "forge"
	_forgeRecipe["blueprint"] = "bpSword"
	var _data := FakeData.new()
	_data.tables = {"alchemyRecipes": [_recipe], "forgeRecipes": [_forgeRecipe]}

	var _alchemyRows: Array = _rules.Recipes(_data, "alchemy")
	var _forgeRows: Array = _rules.Recipes(_data, "forge")
	if _alchemyRows.size() != 1 or _forgeRows.size() != 1:
		printerr("门类配方过滤不对: alchemy=%d forge=%d" % [_alchemyRows.size(), _forgeRows.size()])
		_ok = false

	var _checkLocked: Dictionary = _rules.Check(_data, _recipe)
	if str(_checkLocked.get("error", "")) != "blueprintLocked":
		printerr("未学会图纸没有拦下: ", _checkLocked)
		_ok = false

	_data.learned = ["bpPotion"]
	var _checkShort: Dictionary = _rules.Check(_data, _recipe)
	if str(_checkShort.get("error", "")) != "materialShort":
		printerr("材料不足没有拦下: ", _checkShort)
		_ok = false
	var _missing: Array = _checkShort.get("missing", [])
	if _missing.size() != 1 or int(_missing[0].get("have", -1)) != 0:
		printerr("材料不足明细不对: ", _missing)
		_ok = false

	_data.counts = {"herb": 2}
	var _checkOk: Dictionary = _rules.Check(_data, _recipe)
	if not bool(_checkOk.get("ok", false)):
		printerr("材料齐了还拦: ", _checkOk)
		_ok = false

	_executor = _executor.new()
	var _noLanding: Dictionary = _executor.run(_data, _recipe)
	_data.counts = {"herb": 2}
	if str(_noLanding.get("error", "")) != "landingMissing":
		printerr("父类默认落点没有拦住: ", _noLanding)
		_ok = false
	if int(_data.counts.get("herb", 0)) != 2:
		printerr("没有落点时不该扣材料: ", _data.counts)
		_ok = false

	var _bag = _landingBag.new()
	var _result: Dictionary = _bag.run(_data, _recipe)
	if not bool(_result.get("ok", false)):
		printerr("进包落点执行失败: ", _result)
		_ok = false
	if int(_data.counts.get("herb", 0)) != 0:
		printerr("材料没扣: ", _data.counts)
		_ok = false
	if _data.added.size() != 1 or str(_data.added[0].get("id", "")) != "potion1":
		printerr("产物没进包: ", _data.added)
		_ok = false

	var _workbenchRecipe := _recipe.duplicate(true)
	_workbenchRecipe["workbench"] = "furnace"
	var _checkBench: Dictionary = _rules.Check(_data, _workbenchRecipe)
	if str(_checkBench.get("error", "")) != "workbenchMissing":
		printerr("工作台没有拦下: ", _checkBench)
		_ok = false

	var _noOutput := _recipe.duplicate(true)
	_noOutput.erase("output")
	_data.counts = {"herb": 2}
	var _checkOutput: Dictionary = _rules.Check(_data, _noOutput)
	if str(_checkOutput.get("error", "")) != "outputEmpty":
		printerr("空产物没有拦下: ", _checkOutput)
		_ok = false

	for _path in [
		"res://Assets/Scripts/UI/views/CraftView.gd",
		"res://Assets/Scripts/UI/views/CharacterView.gd",
		"res://Assets/Scripts/UI/WorldHud.gd",
		"res://Assets/Scripts/Adventure/WorldView.gd",
		"res://Assets/Scripts/Core/save/SaveStore.gd",
	]:
		var _script = load(_path)
		if _script == null or not (_script as GDScript).can_instantiate():
			printerr("脚本编译失败: ", _path)
			_ok = false

	var _hudScene: PackedScene = load("res://Assets/Resources/UI/World/WorldHud.tscn")
	if _hudScene == null:
		printerr("world_hud.tscn 加载失败")
		_ok = false
	else:
		var _hud = _hudScene.instantiate()
		var _craftButton = _hud.get_node_or_null("craftButton")
		if _craftButton == null:
			printerr("HUD 缺 CraftButton")
			_ok = false
		else:
			var _rect: Rect2 = Rect2(_craftButton.position, _craftButton.size)
			print("CraftButton 位置/尺寸: ", _rect)
		_hud.free()

	var _craftScene: PackedScene = load("res://Assets/Resources/UI/Craft/CraftView.tscn")
	if _craftScene == null:
		printerr("craft_view.tscn 加载失败")
		_ok = false
	else:
		var _craftRoot = _craftScene.instantiate()
		var _craftScript = _craftRoot.get_script() if _craftRoot != null else null
		if _craftScript == null or not (_craftScript as GDScript).can_instantiate():
			printerr("craft_view.tscn 根脚本不可用")
			_ok = false
		if _craftRoot != null:
			_craftRoot.free()

	print("CRAFT_RUNTIME_PROBE ", "pASS" if _ok else "fAIL")
	quit(0 if _ok else 1)