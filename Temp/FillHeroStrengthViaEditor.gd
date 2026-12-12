extends SceneTree

## 临时测试数据：通过 GDEditor 保存链提高三名玩家英雄的基础强度系数。

const STORE := preload("res://Addons/DataEditor/DataStore.gd")

var page = null


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	page = load("res://Addons/DataEditor/DataEditorPage.gd").new()
	root.add_child(page)
	await process_frame
	for _raw in page.get("_store").GetData("heroes"):
		if not (_raw is Dictionary):
			continue
		var _hero: Dictionary = _raw
		_hero["strengthMultiplier"] = 1.25
	page.call("MarkDirty", "heroes")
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
	var _store := STORE.new()
	var _ok := bool(_store.LoadAll().get("ok", false))
	for _raw in _store.GetData("heroes"):
		if _raw is Dictionary and float((_raw as Dictionary).get("strengthMultiplier", 1.0)) != 1.25:
			_ok = false
	print("HERO_STRENGTH_DATA ", "pASS" if _ok else "fAIL")
	page.queue_free()
	quit(0 if _ok else 1)
