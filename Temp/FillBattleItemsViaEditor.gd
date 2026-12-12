extends SceneTree

## 一次性数据填充：通过 GDEditor 保存链配置武器投掷与灵符攻击，不直接改写 JSON。

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const STORE := preload("res://Addons/DataEditor/DataStore.gd")
const VALIDATOR := preload("res://Addons/DataEditor/DataValidator.gd")

var page = null


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	var _pageScript := load("res://Addons/DataEditor/DataEditorPage.gd")
	page = _pageScript.new()
	root.add_child(page)
	await process_frame
	Upsert("items", "equipSword4", {
		"battleUse": {"action": "throwWeapon", "target": "enemy", "range": 4, "damageRatio": 1.0},
	})
	Upsert("items", "runeFireAttack", {
		"tag": "runeFireAttack",
		"name": "火攻灵符",
		"category": "consumable",
		"quality": "1",
		"icon": "flame",
		"desc": "战斗中消耗一张，对射程内一个敌人造成符文火焰伤害。",
		"battleUse": {"action": "rune", "target": "enemy", "range": 4,
			"damageRatio": 1.5, "damageFlat": 5},
	})
	AddShopGoods()
	page.call("RefreshRowList", false, false)
	page.call("RebuildForm")
	page.call("OnValidatePressed")
	if int(page.call("DebugErrorCount")) > 0:
		var _findings: Array = VALIDATOR.Validate(page.get("_store").tables, page.get("_store").baseDir, {})
		for _finding in _findings:
			if str(_finding.get("level", "")) == VALIDATOR.LEVEL_ERROR:
				print("VALIDATE_ERROR ", _finding)
		print("GDEDITOR_STATUS ", str(page.get("statusLabel").text))
		printerr("战斗物品数据校验失败")
		quit(1)
		return
	page.call("OnSavePressed")
	var _status := str(page.get("statusLabel").text)
	print("GDEDITOR_STATUS ", _status)
	if _status.contains("失败") or _status.contains("错误"):
		quit(1)
		return
	var _verify := Verify()
	print("BATTLE_ITEM_DATA_FILL ", "pASS" if _verify else "fAIL")
	page.queue_free()
	quit(0 if _verify else 1)


func AddShopGoods() -> void:
	var _rows: Array = page.get("_store").GetData("npcShops")
	for _raw in _rows:
		if not (_raw is Dictionary) or str((_raw as Dictionary).get("tag", "")) != "bpMerchantShop":
			continue
		var _shop: Dictionary = _raw
		var _goods: Array = _shop.get("goods", []) as Array
		for _entry in [
			{"item": "equipSword4", "qty": 1.0, "price": 30.0},
			{"item": "runeFireAttack", "qty": 5.0, "price": 10.0},
		]:
			var _exists := false
			for _old in _goods:
				if _old is Dictionary and str((_old as Dictionary).get("item", "")) == str(_entry.item):
					_exists = true
					break
			if not _exists:
				_goods.append(_entry)
		_shop["goods"] = _goods
		page.call("MarkDirty", "npcShops")
		return


func Upsert(tableId: String, tag: String, values: Dictionary) -> void:
	var _rows: Array = page.get("_store").GetData(tableId)
	var _found: Dictionary = {}
	for _raw in _rows:
		if _raw is Dictionary and str((_raw as Dictionary).get("tag", "")) == tag:
			_found = _raw
			break
	if _found.is_empty():
		_found = SCHEMA.MakeRow(SCHEMA.GetTable(tableId))
		_found["tag"] = tag
		_rows.append(_found)
	for _key in values.keys():
		_found[_key] = values[_key]
	page.call("MarkDirty", tableId)


func Verify() -> bool:
	var _store := STORE.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		return false
	var _rows: Array = _store.GetData("items")
	var _swordOk := false
	var _runeOk := false
	var _shopOk := false
	for _raw in _rows:
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		var _use: Dictionary = _row.get("battleUse", {}) as Dictionary
		if str(_row.get("tag", "")) == "equipSword4":
			_swordOk = str(_use.get("action", "")) == "throwWeapon" and int(_use.get("range", 0)) == 4
		if str(_row.get("tag", "")) == "runeFireAttack":
			_runeOk = str(_use.get("action", "")) == "rune" and float(_use.get("damageRatio", 0.0)) == 1.5
	var _shops: Array = _store.GetData("npcShops")
	for _raw in _shops:
		if not (_raw is Dictionary) or str((_raw as Dictionary).get("tag", "")) != "bpMerchantShop":
			continue
		for _good in (_raw as Dictionary).get("goods", []):
			if _good is Dictionary and str((_good as Dictionary).get("item", "")) == "runeFireAttack":
				_shopOk = true
	return _swordOk and _runeOk and _shopOk
