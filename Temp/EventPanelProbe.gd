extends SceneTree

## 事件编辑器「打开功能面板」探针：类型注册、默认字段、缺编号报错、补全后校验通过。


func _initialize() -> void:
	var _ok := true
	var _storeScript = load("res://Addons/EventEditor/EventGraphStore.gd")
	var _panelScript = load("res://Addons/EventEditor/EventEditorPanel.gd")
	if _storeScript == null or not (_storeScript as GDScript).can_instantiate():
		printerr("event_graph_store.gd 编译失败")
		_ok = false
	if _panelScript == null or not (_panelScript as GDScript).can_instantiate():
		printerr("event_editor_panel.gd 编译失败")
		_ok = false
	if not _ok:
		quit(1)
		return
	var _store = _storeScript.new()
	if not _storeScript.TRIGGER_TYPES.has("panel"):
		printerr("TRIGGER_TYPES 缺 panel")
		_ok = false
	if _storeScript.TriggerTypeName("panel") != "打开功能面板":
		printerr("类型名不对: ", _storeScript.TriggerTypeName("panel"))
		_ok = false
	var _graph: Dictionary = _store.NewDialogue("probePanel")
	var _trigger: Dictionary = _store.NewTrigger("openShop", "panel", "打开商店", [420, 120])
	if not _trigger.has("panelId") or not _trigger.has("panelArgs"):
		printerr("panel 触发缺默认字段: ", _trigger)
		_ok = false
	_graph["editorTriggers"]["openShop"] = _trigger
	var _nodes: Dictionary = _graph["nodes"]
	(_nodes["n1"] as Dictionary)["options"] = [
		{"text": "看看货", "nextNodeId": null, "triggerEventId": "openShop"}]
	var _errors: Array = _store.validate(_graph)
	var _missingFound := false
	for _error in _errors:
		if str(_error).contains("缺少面板编号"):
			_missingFound = true
	if not _missingFound:
		printerr("缺面板编号没有报错: ", _errors)
		_ok = false
	_trigger["panelId"] = "npcShop"
	_trigger["panelArgs"] = {"shop": "bpMerchantShop"}
	_graph["editorTriggers"]["openShop"] = _trigger
	_errors = _store.validate(_graph)
	if not _errors.is_empty():
		printerr("补全后仍报错: ", _errors)
		_ok = false
	print("EVENT_PANEL_PROBE ", "pASS" if _ok else "fAIL")
	quit(0 if _ok else 1)