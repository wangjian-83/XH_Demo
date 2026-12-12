extends SceneTree

## 通过事件编辑器保存链，给百草堂增加“开炉炼丹”功能入口（打开制作面板 alchemy）。

const STORE := preload("res://Addons/EventEditor/EventGraphStore.gd")
const PATH := "res://Assets/Config/data/dialogues/npcHerbMaster.json"
const TRIGGER_ID := "openAlchemyCraft"


func _initialize() -> void:
	var _store = STORE.new()
	var _graph: Dictionary = _store.LoadFile(PATH)
	if _graph.is_empty():
		printerr("事件编辑器加载对话失败")
		quit(1)
		return
	var _nodes: Dictionary = _graph.get("nodes", {})
	var _start: Dictionary = _nodes.get("n1", {})
	var _options: Array = _start.get("options", [])
	var _triggers: Dictionary = _graph.get("editorTriggers", {})
	var _hasOption := false
	for _raw in _options:
		if _raw is Dictionary and str((_raw as Dictionary).get("triggerEventId", "")) == TRIGGER_ID:
			_hasOption = true
	if not _hasOption:
		_options.append({"text": "开炉炼丹", "nextNodeId": null, "triggerEventId": TRIGGER_ID})
	_start["options"] = _options
	if not _triggers.has(TRIGGER_ID):
		var _trigger := _store.NewTrigger(TRIGGER_ID, "panel", "开炉炼丹", [420, 700])
		_trigger["panelId"] = "craft"
		_trigger["panelArgs"] = {"door": "alchemy"}
		_triggers[TRIGGER_ID] = _trigger
	_graph["nodes"] = _nodes
	_graph["editorTriggers"] = _triggers
	var _issues: Array = _store.validate(_graph)
	if not _issues.is_empty():
		printerr("事件图校验失败：", " / ".join(_issues))
		quit(1)
		return
	if not bool(_store.SaveFile(PATH, _graph)):
		printerr("事件编辑器保存失败")
		quit(1)
		return
	var _loaded: Dictionary = _store.LoadFile(PATH)
	var _loadedIssues: Array = _store.validate(_loaded)
	var _loadedTriggers: Dictionary = _loaded.get("editorTriggers", {})
	var _trigger: Dictionary = _loadedTriggers.get(TRIGGER_ID, {})
	var _ok := _loadedIssues.is_empty() and not _trigger.is_empty() \
		and str(_trigger.get("panelId", "")) == "craft" \
		and str((_trigger.get("panelArgs", {}) as Dictionary).get("door", "")) == "alchemy"
	print("NPC_CRAFT_ENTRY_EDITOR_SAVE ", "pASS" if _ok else "fAIL")
	quit(0 if _ok else 1)
