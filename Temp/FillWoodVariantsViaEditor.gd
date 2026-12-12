extends SceneTree

## 临时测试数据：通过 GDEditor 保存链补齐伐木立绘种类。

const STORE := preload("res://Addons/DataEditor/DataStore.gd")
const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")

const ROWS := [
	{"id": "woodGreen", "sprite": "art/world/props/tree_green.webp", "height": 215.0},
	{"id": "woodYellow", "sprite": "art/world/props/tree_yellow.webp", "height": 210.0},
	{"id": "woodPineLarge", "sprite": "art/world/props/tree_pine_large.webp", "height": 260.0},
	{"id": "woodPineSmall", "sprite": "art/world/props/tree_pine_small.webp", "height": 180.0},
	{"id": "woodPink", "sprite": "art/world/props/tree_pink.webp", "height": 220.0},
	{"id": "woodWillow", "sprite": "art/world/props/tree_willow.webp", "height": 230.0},
]

var page = null


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	page = load("res://Addons/DataEditor/DataEditorPage.gd").new()
	root.add_child(page)
	await process_frame
	for _spec in ROWS:
		Upsert(str(_spec.id), _spec)
	page.call("MarkDirty", "woodNodes")
	page.call("RefreshRowList", false, false)
	page.call("RebuildForm")
	page.call("OnValidatePressed")
	if int(page.call("DebugErrorCount")) > 0:
		quit(1)
		return
	page.call("OnSavePressed")
	var _status := str(page.get("statusLabel").text)
	print("GDEDITOR_STATUS ", _status)
	if _status.contains("失败") or _status.contains("错误"):
		quit(1)
		return
	var _verify := Verify()
	print("WOOD_VARIANTS_DATA ", "pASS" if _verify else "fAIL")
	page.queue_free()
	quit(0 if _verify else 1)


func Upsert(rowId: String, spec: Dictionary) -> void:
	var _rows: Array = page.get("_store").GetData("woodNodes")
	for _raw in _rows:
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == rowId:
			return
	var _row: Dictionary = SCHEMA.MakeRow(SCHEMA.GetTable("woodNodes"))
	_row["id"] = rowId
	_row["tag"] = rowId
	_row["name"] = rowId.get_slice("_", 1).capitalize()
	_row["sprite"] = str(spec.sprite)
	_row["artWidth"] = 0.0
	_row["artHeight"] = float(spec.height)
	_row["desc"] = "临时伐木测试资源"
	_row["mode"] = "random"
	_row["outputs"] = [
		{"item": "matWood", "chance": 1.0, "quantityMode": "random", "min": 2, "max": 4},
		{"item": "matReusableParts", "chance": 0.2, "quantityMode": "fixed", "min": 1, "max": 1},
	]
	_rows.append(_row)


func Verify() -> bool:
	var _store := STORE.new()
	if not bool(_store.LoadAll().get("ok", false)):
		return false
	var _paths := {}
	for _raw in _store.GetData("woodNodes"):
		if _raw is Dictionary:
			_paths[str((_raw as Dictionary).get("sprite", ""))] = true
	return _paths.size() >= 4
