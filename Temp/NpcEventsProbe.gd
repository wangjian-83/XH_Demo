extends SceneTree

## 三个 NPC 的对话/事件探针：三份事件图校验通过、panel 触发齐全、
## NPC 行与 direct_trigger/dialogue 对得上、世界测试组已放置。


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	var _ok := true
	var _storeScript = load("res://Addons/EventEditor/EventGraphStore.gd")
	if _storeScript == null:
		printerr("事件编辑器脚本加载失败")
		quit(1)
		return
	var _store = _storeScript.new()
	var _docs := {
		"npcMedicineMerchant": "openShop",
		"npcHerbMaster": "openTeach",
		"npcScholar": "",
	}
	for _docId in _docs.keys():
		var _path := "res://Assets/Config/data/dialogues/%s.json" % _docId
		if not FileAccess.file_exists(_path):
			printerr("对话文件缺失: ", _path)
			_ok = false
			continue
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if not (_parsed is Dictionary):
			printerr("对话不是对象: ", _path)
			_ok = false
			continue
		var _doc: Dictionary = _parsed
		var _errors: Array = _store.validate(_doc)
		if not _errors.is_empty():
			printerr("事件图校验失败 %s: %s" % [_docId, str(_errors)])
			_ok = false
		var _triggers: Dictionary = _doc.get("editorTriggers", {})
		var _panels := 0
		for _key in _triggers.keys():
			var _trigger: Dictionary = _triggers[_key]
			if str(_trigger.get("type", "")) != "panel":
				continue
			_panels += 1
			var _panelId := str(_trigger.get("panelId", ""))
			if not _panelId in ["npcShop", "learnList"]:
				printerr("未知面板编号: %s / %s" % [_docId, _panelId])
				_ok = false
			var _args: Variant = _trigger.get("panelArgs", {})
			if not (_args is Dictionary):
				printerr("面板参数不是对象: %s / %s" % [_docId, _key])
				_ok = false
		if _panels == 0:
			printerr("没有 panel 触发: ", _docId)
			_ok = false

	var _npcs: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://Assets/Config/data/npcs.json"))
	if not (_npcs is Array):
		printerr("npcs.json 读取失败")
		quit(1)
		return
	var _byId := {}
	for _raw in (_npcs as Array):
		if _raw is Dictionary:
			_byId[str((_raw as Dictionary).get("id", ""))] = _raw
	for _docId in _docs.keys():
		if not _byId.has(_docId):
			printerr("NPC 行缺失: ", _docId)
			_ok = false
			continue
		var _row: Dictionary = _byId[_docId]
		var _dialogue := str(_row.get("dialogue", ""))
		if _dialogue != _docId:
			printerr("NPC dialogue 指向不对: %s -> %s" % [_docId, _dialogue])
			_ok = false
		var _direct := str(_row.get("directTrigger", ""))
		if not _docs[_docId].is_empty():
			if _direct != _docs[_docId]:
				printerr("direct_trigger 不对: %s -> %s" % [_docId, _direct])
				_ok = false
			var _docRaw: Variant = JSON.parse_string(FileAccess.get_file_as_string(
				"res://Assets/Config/data/dialogues/%s.json" % _dialogue))
			if _docRaw is Dictionary:
				var _triggers: Dictionary = (_docRaw as Dictionary).get("editorTriggers", {})
				if not _triggers.has(_direct):
					printerr("direct_trigger 在事件图里不存在: %s / %s" % [_docId, _direct])
					_ok = false

	var _world: Variant = JSON.parse_string(
		FileAccess.get_file_as_string("res://Assets/Resources/MapData/world.json"))
	if not (_world is Dictionary):
		printerr("world.json 读取失败")
		quit(1)
		return
	var _placed: Array = []
	for _rawGroup in ((_world as Dictionary).get("groups", []) as Array):
		if _rawGroup is Dictionary and str((_rawGroup as Dictionary).get("id", "")) == "grp_ai_test3":
			for _rawElement in ((_rawGroup as Dictionary).get("elements", []) as Array):
				if _rawElement is Dictionary:
					var _npcId := str((_rawElement as Dictionary).get("npc", ""))
					if not _npcId.is_empty():
						_placed.append(_npcId)
	for _docId in _docs.keys():
		if not _placed.has(_docId):
			printerr("世界测试组没有放置: ", _docId)
			_ok = false

	print("NPC_EVENTS_PROBE ", "pASS" if _ok else "fAIL")
	quit(0 if _ok else 1)