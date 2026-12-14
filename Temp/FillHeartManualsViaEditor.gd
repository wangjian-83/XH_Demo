extends SceneTree

## 心法秘籍与缺失心法条目填充：只走数据编辑器页面的新建、校验、保存链。

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const STORE := preload("res://Addons/DataEditor/DataStore.gd")

const NEW_HEARTS := [
	{
		"name": "流云心法", "icon": "feather", "desc": "流云心法：身法迅捷，强化暴击与攻击。",
		"maxNodes": 2, "skillTag": "",
		"nodePool": [
			{"effect": "crit", "value": 0.05},
			{"effect": "atkPct", "value": 0.08},
			{"effect": "skillDamage", "tag": "attack", "value": 0.10},
		],
	},
	{
		"name": "碧木心法", "icon": "lotus-flower", "desc": "碧木心法：生机与木灵，强化生命与防御。",
		"maxNodes": 2, "skillTag": "",
		"nodePool": [
			{"effect": "maxHpPct", "value": 0.08},
			{"effect": "defPct", "value": 0.06},
			{"effect": "skillDamage", "tag": "heal", "value": 0.15},
		],
	},
	{
		"name": "裂石心法", "icon": "muscle-up", "desc": "裂石心法：厚土坚壁，强化防御与反伤。",
		"maxNodes": 2, "skillTag": "",
		"nodePool": [
			{"effect": "defPct", "value": 0.10},
			{"effect": "maxHpPct", "value": 0.08},
			{"effect": "thorns", "value": 0.06},
		],
	},
	{
		"name": "雷鸣心法", "icon": "lightning-arc", "desc": "雷鸣心法：雷霆之威，强化雷系技能与暴击。",
		"maxNodes": 2, "skillTag": "thunder",
		"nodePool": [
			{"effect": "skillDamage", "tag": "thunder", "value": 0.15},
			{"effect": "crit", "value": 0.05},
			{"effect": "atkPct", "value": 0.06},
		],
	},
	{
		"name": "阴阳心法", "icon": "yin-yang", "desc": "阴阳心法：阴阳调和，强化暗系技能与暴击。",
		"maxNodes": 2, "skillTag": "dark",
		"nodePool": [
			{"effect": "skillDamage", "tag": "dark", "value": 0.15},
			{"effect": "crit", "value": 0.04},
			{"effect": "maxHpPct", "value": 0.06},
		],
	},
	{
		"name": "星陨心法", "icon": "crystal-ball", "desc": "星陨心法：星辰之力，强化技能伤害与攻击。",
		"maxNodes": 2, "skillTag": "",
		"nodePool": [
			{"effect": "skillDamage", "tag": "", "value": 0.12},
			{"effect": "atkPct", "value": 0.06},
			{"effect": "maxHpPct", "value": 0.06},
		],
	},
]

const HEART_BOOKS := [
	{"name": "心法秘籍·焚心", "heartId": "焚心心法"},
	{"name": "心法秘籍·玄水", "heartId": "玄水心法"},
	{"name": "心法秘籍·金刚", "heartId": "金刚心法"},
	{"name": "心法秘籍·流云", "heartId": "流云心法"},
	{"name": "心法秘籍·碧木", "heartId": "碧木心法"},
	{"name": "心法秘籍·裂石", "heartId": "裂石心法"},
	{"name": "心法秘籍·雷鸣", "heartId": "雷鸣心法"},
	{"name": "心法秘籍·阴阳", "heartId": "阴阳心法"},
	{"name": "心法秘籍·星陨", "heartId": "星陨心法"},
]

var page = null
var addedHearts := 0
var addedItems := 0


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	var _pageScript = load("res://Addons/DataEditor/DataEditorPage.gd")
	if _pageScript == null:
		printerr("数据编辑器页面脚本加载失败")
		quit(1)
		return
	page = _pageScript.new()
	root.add_child(page)
	await process_frame

	FillHeartMethods()
	FillHeartManuals()

	page.call("RefreshRowList", false, false)
	page.call("RebuildForm")
	page.call("OnValidatePressed")
	var _errors := int(page.call("DebugErrorCount"))
	if _errors > 0:
		printerr("数据校验失败：%d 错误，已阻止保存" % _errors)
		print("GDEDITOR_STATUS ", str(page.get("statusLabel").text))
		quit(1)
		return
	page.call("OnSavePressed")
	var _status := str(page.get("statusLabel").text)
	print("GDEDITOR_STATUS ", _status)
	if _status.contains("失败") or _status.contains("阻止"):
		quit(1)
		return
	var _verify := VerifySavedData()
	print("HEART_MANUAL_FILL ", "PASS" if _verify else "FAIL", " hearts_added=", addedHearts, " items_added=", addedItems)
	page.queue_free()
	quit(0 if _verify else 1)


func FillHeartMethods() -> void:
	var _store = page.get("store")
	var _table := SCHEMA.GetTable("heartMethods")
	var _rows: Array = _store.GetData("heartMethods")
	for _spec in NEW_HEARTS:
		var _name := str(_spec.get("name", ""))
		if FindRowByName(_rows, _name) != null:
			continue
		var _row := SCHEMA.MakeRow(_table)
		_row["name"] = _name
		_row["icon"] = str(_spec.get("icon", ""))
		_row["desc"] = str(_spec.get("desc", ""))
		_row["maxNodes"] = int(_spec.get("maxNodes", 2))
		_row["skillTag"] = str(_spec.get("skillTag", ""))
		_row["nodePool"] = (_spec.get("nodePool", []) as Array).duplicate(true)
		_rows.append(_row)
		addedHearts += 1
	if addedHearts > 0:
		SCHEMA.RenumberIds(_table, _rows)
		page.call("MarkDirty", "heartMethods")


func FillHeartManuals() -> void:
	var _store = page.get("store")
	var _table := SCHEMA.GetTable("items")
	var _rows: Array = _store.GetData("items")
	for _spec in HEART_BOOKS:
		var _name := str(_spec.get("name", ""))
		if FindRowByName(_rows, _name) != null:
			continue
		var _heartId := str(_spec.get("heartId", ""))
		var _row := SCHEMA.MakeRow(_table)
		_row["name"] = _name
		_row["category"] = "heart"
		_row["categoryName"] = "心法"
		_row["desc"] = "记载%s的秘籍。背包双击后由当前角色掌握「%s」；角色已掌握 10 个心法时无法学习。" % [_heartId, _heartId]
		_row["icon"] = "scroll-unfurled"
		_row["quality"] = 3
		_row["price"] = 0
		_row["tier"] = 1
		_row["maxTier"] = 1
		_row["final"] = true
		_row["mergeKey"] = _name
		_row["mergeName"] = _name
		_row["next"] = ""
		_row["grant"] = {"type": "heartMethod", "heartId": _heartId}
		_row["stats"] = {}
		_row["sprite"] = ""
		_rows.append(_row)
		addedItems += 1
	if addedItems > 0:
		SCHEMA.RenumberIds(_table, _rows)
		page.call("MarkDirty", "items")


func FindRowByName(rows: Array, nameText: String) -> Variant:
	for _raw in rows:
		if _raw is Dictionary and str((_raw as Dictionary).get("name", "")) == nameText:
			return _raw
	return null


func VerifySavedData() -> bool:
	var _store = STORE.new()
	var _loaded: Dictionary = _store.LoadAll()
	if not bool(_loaded.get("ok", false)):
		printerr("保存后重载失败：", _loaded.get("errors", {}))
		return false
	var _hearts: Array = _store.GetData("heartMethods")
	var _heartNames := {}
	for _raw in _hearts:
		if _raw is Dictionary:
			_heartNames[str((_raw as Dictionary).get("name", ""))] = _raw
	for _name in ["焚心心法", "玄水心法", "金刚心法", "流云心法", "碧木心法", "裂石心法", "雷鸣心法", "阴阳心法", "星陨心法"]:
		if not _heartNames.has(_name):
			printerr("缺少心法：", _name)
			return false
	var _items: Array = _store.GetData("items")
	var _itemByName := {}
	for _raw in _items:
		if _raw is Dictionary:
			_itemByName[str((_raw as Dictionary).get("name", ""))] = _raw
	for _spec in HEART_BOOKS:
		var _name := str(_spec.get("name", ""))
		if not _itemByName.has(_name):
			printerr("缺少秘籍物品：", _name)
			return false
		var _row: Dictionary = _itemByName[_name]
		var _grant: Dictionary = _row.get("grant", {}) if _row.get("grant", {}) is Dictionary else {}
		if str(_grant.get("type", "")) != "heartMethod" or str(_grant.get("heartId", "")) != str(_spec.get("heartId", "")):
			printerr("秘籍发放配置不对：", _name, " grant=", _grant)
			return false
		if str(_row.get("category", "")) != "heart":
			printerr("秘籍类别不对：", _name)
			return false
	for _tableId in ["items", "heartMethods"]:
		var _path: String = "res://Assets/Config/data/" + _tableId + ".json.bak"
		if not FileAccess.file_exists(_path):
			printerr("缺少数据编辑器备份：", _path)
			return false
	print("GDEDITOR_TABLE_COUNTS items=", _items.size(), " heartMethods=", _hearts.size())
	return true
