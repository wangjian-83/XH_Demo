extends SceneTree

## 临时任务数据：通过 GDEditor 为每个任务独立配置爆率倍率。

const STORE := preload("res://Addons/DataEditor/DataStore.gd")

var page = null


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	page = load("res://Addons/DataEditor/DataEditorPage.gd").new()
	root.add_child(page)
	await process_frame
	var _values := {"1": 3.0, "2": 2.0, "3": 5.0, "4": 2.0}
	for _raw in page.get("_store").GetData("quests"):
		if not (_raw is Dictionary):
			continue
		var _quest: Dictionary = _raw
		var _idValue: Variant = _quest.get("id", "")
		var _id := str(int(_idValue)) if _idValue is float or _idValue is int else str(_idValue)
		_quest["id"] = _id
		if _values.has(_id):
			_quest["lootChanceMultiplier"] = float(_values[_id])
	page.call("MarkDirty", "quests")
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
	print("QUEST_LOOT_MULTIPLIER_DATA ", "pASS" if _verify else "fAIL")
	page.queue_free()
	quit(0 if _verify else 1)


func Verify() -> bool:
	var _store := STORE.new()
	if not bool(_store.LoadAll().get("ok", false)):
		return false
	for _raw in _store.GetData("quests"):
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == "1":
			return is_equal_approx(float((_raw as Dictionary).get("lootChanceMultiplier", 0.0)), 3.0)
	return false