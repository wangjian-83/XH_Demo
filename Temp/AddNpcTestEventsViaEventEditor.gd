extends SceneTree

## 通过事件编辑器插件保存链，给沈药师增加测试材料领取与直接学技能事件。

const STORE := preload("res://Addons/EventEditor/EventGraphStore.gd")
const PATH := "res://Assets/Config/data/dialogues/npcHerbMaster.json"

const MATERIALS := [
	"matReusableParts", "matArcaneDust", "matVeiledCrystal", "matIron", "matLeather",
	"matLinen", "matLinenBolt", "matCoarseThread", "matSilk", "matFineThread",
	"matDreamDust", "matStarRuby", "matRuneThread", "matPeacebloom", "matSilverleaf",
	"matBriarthorn", "matMageroyal", "matStranglekelp", "matEmptyVial", "matRoyalRuby",
]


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

	var _hasMaterials := false
	var _hasSkill := false
	for _raw in _options:
		if _raw is Dictionary:
			var _triggerId := str((_raw as Dictionary).get("triggerEventId", ""))
			_hasMaterials = _hasMaterials or _triggerId == "grantTestMaterials"
			_hasSkill = _hasSkill or _triggerId == "learnTestSkill"

	if not _hasMaterials:
		_options.append({"text": "领取测试材料", "nextNodeId": null, "triggerEventId": "grantTestMaterials"})
	if not _hasSkill:
		_options.append({"text": "学习测试技能", "nextNodeId": null, "triggerEventId": "learnTestSkill"})
	_start["options"] = _options

	if not _triggers.has("grantTestMaterials"):
		var _reward := _store.NewTrigger("grantTestMaterials", "reward", "领取副业测试材料", [420, 320])
		var _rows: Array = []
		for _tag in MATERIALS:
			_rows.append({"type": "item", "id": _tag, "value": 20})
		_reward["rewards"] = _rows
		_triggers["grantTestMaterials"] = _reward
	if not _triggers.has("learnTestSkill"):
		var _reward := _store.NewTrigger("learnTestSkill", "reward", "学习技能：撕咬", [420, 560])
		_reward["rewards"] = [{"type": "skill", "id": "6"}]
		_triggers["learnTestSkill"] = _reward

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
	var _loadedOptions: Array = (_loaded.get("nodes", {}).get("n1", {}) as Dictionary).get("options", [])
	var _loadedTriggers: Dictionary = _loaded.get("editorTriggers", {})
	var _ok := _loadedIssues.is_empty() and _loadedOptions.size() >= 3 \
		and _loadedTriggers.has("grantTestMaterials") and _loadedTriggers.has("learnTestSkill")
	print("NPC_TEST_EVENTS_EDITOR_SAVE ", "pASS" if _ok else "fAIL",
		" options=", _loadedOptions.size(), " triggers=", _loadedTriggers.size())
	quit(0 if _ok else 1)
