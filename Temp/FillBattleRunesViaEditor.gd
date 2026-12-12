extends SceneTree

## 一次性数据填充：通过 GDEditor 保存链补战斗符文（雷符/风符/毒雾符）并上架 NPC 商店。
## 名称即识别键（tag 留空）；单体 + AOE 形状 + 状态示例，供战斗道具面板直接使用。

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const STORE := preload("res://Addons/DataEditor/DataStore.gd")
const VALIDATOR := preload("res://Addons/DataEditor/DataValidator.gd")

const RUNES := [
	{
		"name": "雷符",
		"icon": "lightning-arc",
		"desc": "以雷符引落天雷，对射程内一个敌人造成雷击伤害。",
		"battleShape": "point",
		"battleRadius": 0,
		"battleDamageRatio": 1.2,
		"battleDamageFlat": 25,
		"battleStatus": "",
		"battleStatusRounds": 1,
		"battleUse": {"action": "rune", "target": "enemy", "range": 4,
			"damageRatio": 1.2, "damageFlat": 25},
		"price": 8.0,
	},
	{
		"name": "风符",
		"icon": "feather",
		"desc": "召来疾风，对目标周围大范围圆形内的敌人造成风刃伤害。",
		"battleShape": "circle",
		"battleRadius": 2,
		"battleDamageRatio": 0.7,
		"battleDamageFlat": 8,
		"battleStatus": "",
		"battleStatusRounds": 1,
		"battleUse": {"action": "rune", "target": "enemy", "range": 4,
			"shape": "circle", "aoeRadius": 2, "damageRatio": 0.7, "damageFlat": 8},
		"price": 12.0,
	},
	{
		"name": "毒雾符",
		"icon": "skull-mask",
		"desc": "释放毒雾，对大范围圆形内的敌人造成少量伤害并附加中毒，持续 3 回合。",
		"battleShape": "circle",
		"battleRadius": 2,
		"battleDamageRatio": 0.3,
		"battleDamageFlat": 0,
		"battleStatus": "中毒",
		"battleStatusRounds": 3,
		"battleUse": {"action": "rune", "target": "enemy", "range": 4,
			"shape": "circle", "aoeRadius": 2, "damageRatio": 0.3,
			"status": "中毒", "duration": 3},
		"price": 15.0,
	},
]

var page = null


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	var _pageScript := load("res://Addons/DataEditor/DataEditorPage.gd")
	page = _pageScript.new()
	root.add_child(page)
	await process_frame
	for _rune in RUNES:
		UpsertRune(_rune)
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
		printerr("战斗符文数据校验失败")
		quit(1)
		return
	page.call("OnSavePressed")
	var _status := str(page.get("statusLabel").text)
	print("GDEDITOR_STATUS ", _status)
	if _status.contains("失败") or _status.contains("错误"):
		quit(1)
		return
	var _verify := Verify()
	print("BATTLE_RUNE_DATA_FILL ", "pASS" if _verify else "fAIL")
	page.queue_free()
	quit(0 if _verify else 1)


func UpsertRune(cfg: Dictionary) -> void:
	var _rows: Array = page.get("_store").GetData("items")
	var _found: Dictionary = {}
	for _raw in _rows:
		if _raw is Dictionary and str((_raw as Dictionary).get("name", "")) == str(cfg["name"]):
			_found = _raw
			break
	if _found.is_empty():
		_found = SCHEMA.MakeRow(SCHEMA.GetTable("items"))
		_found["name"] = str(cfg["name"])
		_found["tag"] = ""
		_rows.append(_found)
	_found["category"] = "consumable"
	_found["quality"] = "1"
	_found["desc"] = str(cfg["desc"])
	_found["icon"] = str(cfg["icon"])
	_found["battleItemType"] = "rune"
	_found["battleTarget"] = "enemy"
	_found["battleRange"] = 4
	_found["battleShape"] = str(cfg["battleShape"])
	_found["battleRadius"] = int(cfg["battleRadius"])
	_found["battleDamageRatio"] = float(cfg["battleDamageRatio"])
	_found["battleDamageFlat"] = int(cfg["battleDamageFlat"])
	_found["battleHeal"] = 0
	_found["battleMp"] = 0
	_found["battleStatus"] = str(cfg["battleStatus"])
	_found["battleStatusRounds"] = int(cfg["battleStatusRounds"])
	_found["battleStatusStacks"] = 1
	_found["battleUse"] = (cfg["battleUse"] as Dictionary).duplicate(true)
	page.call("MarkDirty", "items")


func AddShopGoods() -> void:
	var _rows: Array = page.get("_store").GetData("npcShops")
	for _raw in _rows:
		if not (_raw is Dictionary) or str((_raw as Dictionary).get("name", "")) != "行脚商人的货担":
			continue
		var _shop: Dictionary = _raw
		var _goods: Array = _shop.get("goods", []) as Array
		var _changed := false
		for _cfg in RUNES:
			var _itemName := str(_cfg["name"])
			var _exists := false
			for _old in _goods:
				if _old is Dictionary and str((_old as Dictionary).get("item", "")) == _itemName:
					_exists = true
					break
			if not _exists:
				_goods.append({"item": _itemName, "qty": 5.0, "price": float(_cfg["price"])})
				_changed = true
		if _changed:
			_shop["goods"] = _goods
			page.call("MarkDirty", "npcShops")
		return


func Verify() -> bool:
	var _store := STORE.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		return false
	var _rows: Array = _store.GetData("items")
	var _byName: Dictionary = {}
	for _raw in _rows:
		if _raw is Dictionary:
			_byName[str((_raw as Dictionary).get("name", ""))] = _raw
	var _runeOk := true
	for _cfg in RUNES:
		var _row: Dictionary = _byName.get(str(_cfg["name"]), {})
		if _row.is_empty():
			_runeOk = false
			continue
		var _use: Dictionary = _row.get("battleUse", {}) as Dictionary
		if str(_row.get("battleItemType", "")) != "rune":
			_runeOk = false
		if str(_row.get("battleShape", "")) != str(_cfg["battleShape"]):
			_runeOk = false
		if int(_row.get("battleRadius", -1)) != int(_cfg["battleRadius"]):
			_runeOk = false
		if str(_use.get("action", "")) != "rune":
			_runeOk = false
	var _shopOk := true
	for _raw in _store.GetData("npcShops"):
		if not (_raw is Dictionary) or str((_raw as Dictionary).get("name", "")) != "行脚商人的货担":
			continue
		var _names: Array = []
		for _good in (_raw as Dictionary).get("goods", []):
			if _good is Dictionary:
				_names.append(str((_good as Dictionary).get("item", "")))
		for _cfg in RUNES:
			if not _names.has(str(_cfg["name"])):
				_shopOk = false
	return _runeOk and _shopOk
