extends SceneTree

## 一次性采集资源数据：通过 GDEditor 保存链创建采药/伐木独立表。

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const STORE := preload("res://Addons/DataEditor/DataStore.gd")
const VALIDATOR := preload("res://Addons/DataEditor/DataValidator.gd")

var page = null


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	page = load("res://Addons/DataEditor/DataEditorPage.gd").new()
	root.add_child(page)
	await process_frame
	Upsert("herbNodes", "herbPeacebloom", {
		"id": "herbPeacebloom", "tag": "herbPeacebloom", "name": "宁神花丛",
		"sprite": "art/world/props/bush_clump.webp", "artWidth": 120.0, "artHeight": 90.0,
		"desc": "可见的小型药草，可采到宁神花，偶尔附带银叶。", "mode": "random",
		"outputs": [
			{"item": "matPeacebloom", "chance": 1.0, "quantityMode": "random", "min": 1, "max": 3},
			{"item": "matSilverleaf", "chance": 0.25, "quantityMode": "fixed", "min": 1, "max": 1},
		],
	})
	Upsert("herbNodes", "herbDreamdust", {
		"id": "herbDreamdust", "tag": "herbDreamdust", "name": "梦境草丛",
		"sprite": "art/world/props/shrubs.webp", "artWidth": 130.0, "artHeight": 100.0,
		"desc": "梦境粉尘来源，产量较低。", "mode": "random",
		"outputs": [
			{"item": "matDreamDust", "chance": 1.0, "quantityMode": "random", "min": 1, "max": 2},
			{"item": "matMageroyal", "chance": 0.2, "quantityMode": "random", "min": 1, "max": 2},
		],
	})
	Upsert("woodNodes", "woodPine", {
		"id": "woodPine", "tag": "woodPine", "name": "松树",
		"sprite": "art/world/props/tree_pine.webp", "artWidth": 220.0, "artHeight": 240.0,
		"desc": "松木来源，偶尔掉落通用零件。", "mode": "random",
		"outputs": [
			{"item": "matWood", "chance": 1.0, "quantityMode": "random", "min": 2, "max": 4},
			{"item": "matReusableParts", "chance": 0.2, "quantityMode": "fixed", "min": 1, "max": 1},
		],
	})
	Upsert("woodNodes", "woodAutumn", {
		"id": "woodAutumn", "tag": "woodAutumn", "name": "秋树",
		"sprite": "art/world/props/tree_autumn.webp", "artWidth": 220.0, "artHeight": 240.0,
		"desc": "固定出木材，数量可随机。", "mode": "fixed",
		"outputs": [
			{"item": "matWood", "chance": 1.0, "quantityMode": "random", "min": 2, "max": 5},
		],
	})
	page.call("RefreshRowList", false, false)
	page.call("RebuildForm")
	page.call("OnValidatePressed")
	if int(page.call("DebugErrorCount")) > 0:
		var _findings: Array = VALIDATOR.Validate(page.get("_store").tables, page.get("_store").baseDir, {})
		for _finding in _findings:
			if str(_finding.get("level", "")) == VALIDATOR.LEVEL_ERROR:
				print("VALIDATE_ERROR ", _finding)
		quit(1)
		return
	page.call("OnSavePressed")
	var _status := str(page.get("statusLabel").text)
	print("GDEDITOR_STATUS ", _status)
	if _status.contains("失败") or _status.contains("错误"):
		quit(1)
		return
	var _verify := Verify()
	print("GATHER_DATA_FILL ", "pASS" if _verify else "fAIL")
	page.queue_free()
	quit(0 if _verify else 1)


func Upsert(tableId: String, rowId: String, values: Dictionary) -> void:
	var _tables: Dictionary = page.get("_store")._tables
	if not _tables.has(tableId) or _tables[tableId] == null:
		_tables[tableId] = []
	var _rows: Array = _tables[tableId]
	var _row: Dictionary = {}
	for _raw in _rows:
		if _raw is Dictionary and (str((_raw as Dictionary).get("id", "")) == rowId or str((_raw as Dictionary).get("tag", "")) == rowId):
			_row = _raw
			break
	if _row.is_empty():
		_row = SCHEMA.MakeRow(SCHEMA.GetTable(tableId))
		_rows.append(_row)
	for _key in values.keys():
		_row[_key] = values[_key]
	page.call("MarkDirty", tableId)


func Verify() -> bool:
	var _store := STORE.new()
	if not bool(_store.LoadAll().get("ok", false)):
		return false
	return _store.GetData("herbNodes").size() == 2 and _store.GetData("woodNodes").size() == 2
