extends SceneTree

## 一次性装备品质初始化：通过 GDEditor 保存链把现有装备默认设为白色，不改变属性数值。

const STORE := preload("res://Addons/DataEditor/DataStore.gd")

var page = null
var updated := 0


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	page = load("res://Addons/DataEditor/DataEditorPage.gd").new()
	root.add_child(page)
	await process_frame
	for _raw in page.get("_store").GetData("items"):
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		if str(_row.get("category", "")) != "equipment":
			continue
		if int(_row.get("quality", 0)) <= 0:
			_row["quality"] = "1"
			updated += 1
	if updated > 0:
		page.call("MarkDirty", "items")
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
	print("EQUIPMENT_QUALITY_INIT ", "pASS" if _verify else "fAIL", " updated=", updated)
	page.queue_free()
	quit(0 if _verify else 1)


func Verify() -> bool:
	var _store := STORE.new()
	if not bool(_store.LoadAll().get("ok", false)):
		return false
	for _raw in _store.GetData("items"):
		if _raw is Dictionary and str((_raw as Dictionary).get("category", "")) == "equipment":
			if int((_raw as Dictionary).get("quality", 0)) != 1:
				return false
	return true
