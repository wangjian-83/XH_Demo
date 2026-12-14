extends SceneTree

## 心法 NPC 配置：人物表走数据编辑器保存链，对话走事件编辑器保存链。
## NPC1 传功长老：对话选项直接赋予队长心法（流云心法）。
## NPC2 武学师父：对话选项学习心法（碧木心法），只有对话的队长可以学。

const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")
const GRAPH_STORE := preload("res://Addons/EventEditor/EventGraphStore.gd")

const NPC_ROWS := [
	{
		"id": "npcHeartGrant", "name": "传功长老·玄尘",
		"desc": "身负绝学的传功长老，愿意直接把心法传予有缘人。",
		"personality": "kind", "portrait": "art/units/dizang.webp",
		"artFace": "left", "dialogue": "npcHeartGrant", "directTrigger": "", "ai": "城镇日常Bt",
	},
	{
		"id": "npcHeartTeach", "name": "武学师父·青岚",
		"desc": "开馆授徒的武学师父，心法只亲自传给本队队长。",
		"personality": "default", "portrait": "art/units/tangseng.webp",
		"artFace": "left", "dialogue": "npcHeartTeach", "directTrigger": "", "ai": "城镇日常Bt",
	},
]

const DIALOGUE_DIR := "res://Assets/Config/data/dialogues/"

var page = null
var addedNpcs := 0


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	var _pageScript = load("res://Addons/DataEditor/DataEditorPage.gd")
	if _pageScript == null:
		printerr("数据编辑器页面脚本加载失败")
		quit(1)
		return
	page = _pageScript.new()
	root.add_child(page)
	await process_frame

	FillNpcs()
	page.call("RefreshRowList", false, false)
	page.call("RebuildForm")
	page.call("OnValidatePressed")
	var _errors := int(page.call("DebugErrorCount"))
	if _errors > 0:
		printerr("数据校验失败：%d 错误，已阻止保存" % _errors)
		print("GDEDITOR_STATUS ", str(page.get("statusLabel").text))
		quit(1)
		return
	page.call("OnSavePressed")
	var _status := str(page.get("statusLabel").text)
	print("GDEDITOR_STATUS ", _status)
	if _status.contains("失败") or _status.contains("阻止"):
		quit(1)
		return

	var _dialoguesOk := WriteDialogues()
	var _verify := VerifySavedData() and _dialoguesOk
	print("HEART_NPC_FILL ", "PASS" if _verify else "FAIL", " npcs_added=", addedNpcs)
	page.queue_free()
	quit(0 if _verify else 1)


func FillNpcs() -> void:
	var _store = page.get("store")
	var _table := SCHEMA.GetTable("npcs")
	var _rows: Array = _store.GetData("npcs")
	for _spec in NPC_ROWS:
		var _id := str(_spec.get("id", ""))
		var _found := false
		for _raw in _rows:
			if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == _id:
				_found = true
				break
		if _found:
			continue
		var _row := SCHEMA.MakeRow(_table)
		for _key in (_spec as Dictionary).keys():
			_row[_key] = _spec[_key]
		_rows.append(_row)
		addedNpcs += 1
	if addedNpcs > 0:
		page.call("MarkDirty", "npcs")


func WriteDialogues() -> bool:
	var _store = GRAPH_STORE.new()
	if not SaveDialogue(_store, "npcHeartGrant", "传功长老·玄尘",
			"老夫观你根骨不错，这一门「流云心法」便直接传予你们队长，拿去便是。",
			[["多谢前辈传功。", "grantHeart"], ["改日再来。", ""]],
			"grantHeart", "直接赋予心法：流云心法", "流云心法"):
		return false
	if not SaveDialogue(_store, "npcHeartTeach", "武学师父·青岚",
			"想学心法？我这儿的规矩只教对话的队长本人——旁人代学可不行。",
			[["学习「碧木心法」。", "teachHeart"], ["只是路过，告辞。", ""]],
			"teachHeart", "传授心法：碧木心法", "碧木心法"):
		return false
	return true


func SaveDialogue(store, tag: String, speaker: String, text: String, options: Array,
		triggerId: String, triggerName: String, heartId: String) -> bool:
	var _path := DIALOGUE_DIR + tag + ".json"
	var _graph: Dictionary = store.NewDialogue(tag)
	var _node: Dictionary = (_graph.get("Nodes", {}) as Dictionary).get("n1", {})
	_node["SpeakerName"] = speaker
	_node["Text"] = text
	var _optionRows: Array = []
	for _pair in options:
		var _trigger := str(_pair[1]) if not str(_pair[1]).is_empty() else null
		_optionRows.append({"Text": str(_pair[0]), "NextNodeId": null, "TriggerEventId": _trigger})
	_node["Options"] = _optionRows
	var _triggerNode: Dictionary = store.NewTrigger(triggerId, "reward", triggerName, [420, 120])
	_triggerNode["Rewards"] = [{"Type": "manual", "Id": heartId}]
	(_graph["EditorTriggers"] as Dictionary)[triggerId] = _triggerNode
	var _issues: Array = store.Validate(_graph)
	if not _issues.is_empty():
		printerr("对话校验失败 %s：%s" % [tag, " / ".join(_issues)])
		return false
	if not bool(store.SaveFile(_path, _graph)):
		printerr("对话保存失败：", _path)
		return false
	var _loaded: Dictionary = store.LoadFile(_path)
	var _loadedIssues: Array = store.Validate(_loaded)
	if not _loadedIssues.is_empty():
		printerr("对话回读校验失败 %s：%s" % [tag, " / ".join(_loadedIssues)])
		return false
	return true


func VerifySavedData() -> bool:
	var _store = GRAPH_STORE.new()
	for _tag in ["npcHeartGrant", "npcHeartTeach"]:
		var _loaded: Dictionary = _store.LoadFile(DIALOGUE_DIR + _tag + ".json")
		if _loaded.is_empty() or not _store.Validate(_loaded).is_empty():
			printerr("对话回读失败：", _tag)
			return false
	var _file := FileAccess.open("res://Assets/Config/data/npcs.json", FileAccess.READ)
	if _file == null:
		printerr("npcs.json 读取失败")
		return false
	var _rows: Variant = JSON.parse_string(_file.get_as_text())
	_file.close()
	if not (_rows is Array):
		printerr("npcs.json 不是数组")
		return false
	for _spec in NPC_ROWS:
		var _found := false
		for _raw in (_rows as Array):
			if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == str(_spec.get("id", "")):
				_found = str((_raw as Dictionary).get("dialogue", "")) == str(_spec.get("dialogue", ""))
				break
		if not _found:
			printerr("缺少 NPC 或对话未绑定：", str(_spec.get("id", "")))
			return false
	print("NPCS_SAVED total=", (_rows as Array).size())
	return true
