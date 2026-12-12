extends SceneTree

## 副业测试数据探针：逐条执行配方，确认图纸、材料、产物引用都能通过真实制作规则。

const STORE := preload("res://Addons/DataEditor/DataStore.gd")
const VALIDATOR := preload("res://Addons/DataEditor/DataValidator.gd")
const LANDING_BAG := preload("res://Assets/Scripts/Craft/LandingBag.gd")


class FakeData:
	extends RefCounted
	var counts := {}
	var learned: Array = []
	var added: Array = []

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
		return {"name": id, "tag": id}


func _initialize() -> void:
	var _store = STORE.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		printerr("数据表加载失败：", _loaded.get("errors", {}))
		quit(1)
		return
	var _ok := true
	var _checked := 0
	var _findings: Array = VALIDATOR.Validate(_store.tables, _store.baseDir)
	var _errors := VALIDATOR.CountLevel(_findings, VALIDATOR.LEVEL_ERROR)
	var _warnings := VALIDATOR.CountLevel(_findings, VALIDATOR.LEVEL_WARNING)
	print("DATA_VALIDATION errors=", _errors, " warnings=", _warnings)
	for _finding in _findings:
		if str(_finding.get("level", "")) == VALIDATOR.LEVEL_WARNING:
			print("DATA_WARNING ", str(_finding.get("table", "")), " / ", str(_finding.get("message", "")))
	_ok = _ok and _errors == 0
	for _tableId in ["alchemyRecipes", "forgeRecipes", "tailorRecipes", "talismanRecipes", "synthRecipes"]:
		for _raw in _store.GetData(_tableId):
			if not (_raw is Dictionary):
				_ok = false
				continue
			var _recipe: Dictionary = _raw
			var _data := FakeData.new()
			_data.learned = [str(_recipe.get("blueprint", ""))]
			for _key in _recipe.get("materials", {}).keys():
				_data.counts[str(_key)] = int((_recipe.get("materials", {}) as Dictionary)[_key])
			var _result: Dictionary = LANDING_BAG.new().run(_data, _recipe, [])
			if not bool(_result.get("ok", false)):
				printerr("配方执行失败：%s / %s" % [_tableId, _recipe.get("tag", "")])
				_ok = false
				continue
			for _key in _data.counts.keys():
				if int(_data.counts[_key]) != 0:
					printerr("材料未扣完：%s / %s" % [_tableId, _key])
					_ok = false
			for _key in (_recipe.get("output", {}) as Dictionary).keys():
				var _found := false
				for _added in _data._added:
					if str(_added.get("id", "")) == str(_key):
						_found = true
						break
				if not _found:
					printerr("产物未入包：%s / %s" % [_tableId, _key])
					_ok = false
			_checked += 1
	print("SIDE_PROFESSION_RECIPE_PROBE ", "pASS" if _ok else "fAIL", " checked=", _checked)
	quit(0 if _ok else 1)
