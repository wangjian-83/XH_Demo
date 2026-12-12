extends SceneTree

## 临时测试数据：通过随机地图 Editor 保存链把精英测试队配成 2~4 只随机出战。

const PANEL_SCENE := preload("res://Addons/RandomMapEditor/MapEditorPanel.tscn")

var panel = null


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	panel = PANEL_SCENE.instantiate()
	root.add_child(panel)
	await process_frame
	var _groups: Array = panel.get("_groups")
	var _group: Dictionary = {}
	for _raw in _groups:
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == "grp_enemy_hero_01":
			_group = _raw
			break
	if _group.is_empty():
		printerr("缺少精英测试组")
		quit(1)
		return
	var _elements: Array = _group.get("elements", []) as Array
	for _spec in [
		{"enemy": "bossBlade", "level": 6},
		{"enemy": "enemyArcher", "level": 5},
	]:
		var _exists := false
		for _raw in _elements:
			if _raw is Dictionary and str((_raw as Dictionary).get("enemy", "")) == str(_spec.enemy):
				_exists = true
				break
		if not _exists:
			_elements.append({
				"kind": "monster", "enemy": str(_spec.enemy), "level": int(_spec.level),
				"teamId": "enemyHero01", "teamKind": "elite", "worldAi": "enemyHeroBt",
			})
	_group["elements"] = _elements
	_group["battleCountMin"] = 2
	_group["battleCountMax"] = 4
	panel.call("MarkGroupsDirty")
	panel.call("Save")
	var _status := str(panel.get("statusLabel").text)
	print("MAP_EDITOR_STATUS ", _status)
	if _status.contains("失败") or _status.contains("错误"):
		quit(1)
		return
	var _verify := Verify()
	print("MONSTER_PARTY_DATA ", "pASS" if _verify else "fAIL")
	panel.queue_free()
	quit(0 if _verify else 1)


func Verify() -> bool:
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://Assets/Resources/MapData/world.json"))
	if not (_parsed is Dictionary):
		return false
	for _raw in (_parsed as Dictionary).get("groups", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == "grp_enemy_hero_01":
			var _group: Dictionary = _raw
			var _monsters := 0
			for _element in _group.get("elements", []):
				if _element is Dictionary and str((_element as Dictionary).get("kind", "")) == "monster":
					_monsters += 1
			return _monsters == 4 and int(_group.get("battleCountMin", 0)) == 2 and int(_group.get("battleCountMax", 0)) == 4
	return false
