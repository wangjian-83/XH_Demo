extends SceneTree

## 用随机地图编辑器面板的组/保存链，把两个心法 NPC 落进当前世界模板。

const PANEL_SCENE := "res://Addons/RandomMapEditor/MapEditorPanel.tscn"
const WORLD_PATH := "res://Assets/Resources/MapData/world.json"


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	var _packed := load(PANEL_SCENE) as PackedScene
	if _packed == null:
		printerr("地图编辑器面板加载失败")
		quit(1)
		return
	var _panel = _packed.instantiate()
	root.add_child(_panel)
	for _i in range(6):
		await process_frame
	if _panel.call("GroupDef", "grp_heart_npcs").is_empty():
		_panel.call("LoadCurrent")
		await process_frame
	var _groups: Array = _panel.get("groups")
	var _found := false
	for _raw in _groups:
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == "grp_heart_npcs":
			_found = true
			break
	var _added := false
	if not _found:
		_groups.append({
			"id": "grp_heart_npcs",
			"name": "心法传授：传功长老/武学师父",
			"fixed": true,
			"x": 500.0,
			"y": 500.0,
			"elements": [
				{"kind": "npc", "npc": "npcHeartGrant", "x": 0.0, "y": 0.0},
				{"kind": "npc", "npc": "npcHeartTeach", "x": 3.0, "y": 0.0},
			],
		})
		_added = true
		_panel.call("MarkGroupsDirty")
	_panel.call("Save")
	await process_frame
	var _statusLabel = _panel.get("statusLabel")
	var _status := str(_statusLabel.text) if _statusLabel != null else ""
	print("MAPEDITOR_STATUS ", _status)
	var _verify := Verify()
	print("HEART_NPC_PLACE ", "PASS" if _verify else "FAIL", " added=", _added)
	_panel.queue_free()
	quit(0 if _verify else 1)


func Verify() -> bool:
	var _text := FileAccess.get_file_as_string(WORLD_PATH)
	var _parsed: Variant = JSON.parse_string(_text)
	if not (_parsed is Dictionary):
		return false
	var _doc: Dictionary = _parsed
	var _groups: Array = _doc.get("groups", [])
	for _raw in _groups:
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == "grp_heart_npcs":
			var _elements: Array = (_raw as Dictionary).get("elements", [])
			var _names: Array = []
			for _el in _elements:
				if _el is Dictionary and str((_el as Dictionary).get("kind", "")) == "npc":
					_names.append(str((_el as Dictionary).get("npc", "")))
			print("WORLD_GROUP elements=", _names)
			return _names.has("npcHeartGrant") and _names.has("npcHeartTeach")
	return false
