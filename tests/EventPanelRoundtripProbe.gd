extends SceneTree

## 事件编辑器 panel 节点往返探针：PanelId / PanelArgs 必须在归一化后保留。

const STORE := preload("res://Addons/EventEditor/EventGraphStore.gd")


func _initialize() -> void:
	var _store = STORE.new()
	var _graph: Dictionary = _store.NewDialogue("panelRoundtrip")
	var _triggers: Dictionary = _graph.get("EditorTriggers", {})
	var _panel := _store.NewTrigger("OpenPanel", "panel", "打开面板", [420, 120])
	_panel["PanelId"] = "learnList"
	_panel["PanelArgs"] = {"teach": "herbMasterTeach"}
	_triggers["OpenPanel"] = _panel
	(_graph.get("Nodes", {}).get("n1", {}) as Dictionary)["Options"] = [
		{"Text": "打开", "NextNodeId": null, "TriggerEventId": "OpenPanel"},
	]
	var _loaded: Dictionary = _store.TextToGraph(_store.GraphToText(_graph))
	var _loadedPanel: Dictionary = _loaded.get("EditorTriggers", {}).get("OpenPanel", {})
	var _ok := str(_loadedPanel.get("PanelId", "")) == "learnList" \
		and str((_loadedPanel.get("PanelArgs", {}) as Dictionary).get("teach", "")) == "herbMasterTeach" \
		and _store.Validate(_loaded).is_empty()
	var _real: Dictionary = _store.LoadFile("res://Assets/Config/data/dialogues/npcHerbMaster.json")
	var _realPanel: Dictionary = _real.get("EditorTriggers", {}).get("openTeach", {})
	_ok = _ok and str(_realPanel.get("PanelId", "")) == "learnList" \
		and str((_realPanel.get("PanelArgs", {}) as Dictionary).get("teach", "")) == "herbMasterTeach"
	print("EVENT_PANEL_ROUNDTRIP_PROBE ", "PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)
