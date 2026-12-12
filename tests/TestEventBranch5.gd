extends Node

## 事件编辑器五分支导出实测：对话 + 多选（1 对话 / 2 奖励 / 3 传送 / 4 战斗 / 5 任务）。
## 只加载 EventGraphStore.gd —— 编辑器面板「保存」按钮走的就是这层的 save_file/validate。
## 产物导出到编辑器自己的目录 res://Assets/Config/data/dialogues/npcBranchTest.json。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/TestEventBranch5.tscn

const STORE_SCRIPT := preload("res://Addons/EventEditor/EventGraphStore.gd")
const EXPORT_PATH := "res://Assets/Config/data/dialogues/npcBranchTest.json"

var passCount := 0
var fail := 0
var store: RefCounted = null


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	store = STORE_SCRIPT.new()
	var _graph := BuildGraph()

	print("---- 五分支全图校验输出 ----")
	var _issues: Array = store.Validate(_graph)
	for _issue in _issues:
		print("  ISSUE ", _issue)
	Check(_issues.is_empty(), "五分支校验零问题（实际 %d 条：%s）" % [_issues.size(), " / ".join(_issues)])

	Check(bool(store.SaveFile(EXPORT_PATH, _graph)), "save_file 导出成功（编辑器保存同一条路）")
	Check(FileAccess.file_exists(EXPORT_PATH), "导出文件存在 dialogues/npcBranchTest.json")
	var _text := FileAccess.get_file_as_string(EXPORT_PATH)
	Check(_text.contains("\n  \"Tag\""), "导出 JSON 为 2 空格缩进")
	Check(not _text.contains("\r"), "导出 JSON 为 LF 换行")

	var _loaded: Dictionary = store.LoadFile(EXPORT_PATH)
	Check(not _loaded.is_empty(), "load_file 读回成功（编辑器打开同一条路）")
	Check(str(_loaded.get("Tag", "")) == "npcBranchTest", "读回 Tag 一致")
	Check(str(_loaded.get("StartNodeId", "")) == "n1", "读回 StartNodeId 一致")
	var _nodes: Dictionary = _loaded.get("Nodes", {})
	Check(_nodes.size() == 2, "读回 2 个对话节点（n1 主对话 + n2 分支对话）")
	var _options: Array = (_nodes.get("n1", {}) as Dictionary).get("Options", [])
	Check(_options.size() == 5, "读回 5 个多选项（实际 %d）" % _options.size())
	if _options.size() == 5:
		Check(str(_options[0].get("NextNodeId", "")) == "n2" and _options[0].get("TriggerEventId", "") == null,
			"选项1 走对话分支 n2")
		Check(str(_options[1].get("TriggerEventId", "")) == "t1", "选项2 挂奖励触发 t1")
		Check(str(_options[2].get("TriggerEventId", "")) == "t2", "选项3 挂传送触发 t2")
		Check(str(_options[3].get("TriggerEventId", "")) == "t3", "选项4 挂战斗触发 t3")
		Check(str(_options[4].get("TriggerEventId", "")) == "t4", "选项5 挂任务触发 t4")
	var _triggers: Dictionary = _loaded.get("EditorTriggers", {})
	var _t1: Dictionary = _triggers.get("t1", {})
	var _rewards: Array = _t1.get("Rewards", [])
	Check(str(_t1.get("Type", "")) == "reward" and _rewards.size() == 2
		and str(_rewards[0].get("Type", "")) == "gold" and int(_rewards[0].get("Value", 0)) == 100
		and str(_rewards[1].get("Type", "")) == "spirit" and int(_rewards[1].get("Value", 0)) == 10,
		"奖励分支读回：金币100 + 灵气10")
	var _t2: Dictionary = _triggers.get("t2", {})
	Check(str(_t2.get("Type", "")) == "teleport" and int(_t2.get("X", 0)) == 10 and int(_t2.get("Y", 0)) == 12,
		"传送分支读回：(10,12)")
	var _t3: Dictionary = _triggers.get("t3", {})
	var _enemies: Array = _t3.get("Enemies", [])
	Check(str(_t3.get("Type", "")) == "battle" and _enemies.size() == 1 and str(_enemies[0]) == "1"
		and int(_t3.get("Level", 0)) == 2,
		"战斗分支读回：敌人 1（白泽）等级 2")
	var _t4: Dictionary = _triggers.get("t4", {})
	Check(str(_t4.get("Type", "")) == "quest" and str(_t4.get("QuestId", "")) == "1",
		"任务分支读回：类型 quest，任务编号 1")
	var _loadedIssues: Array = store.Validate(_loaded)
	Check(_loadedIssues.is_empty(), "读回后再校验零问题（%s）" % " / ".join(_loadedIssues))

	var _noQuestId: Dictionary = _graph.duplicate(true)
	(_noQuestId["EditorTriggers"]["t4"] as Dictionary)["QuestId"] = ""
	var _questIssues: Array = store.Validate(_noQuestId)
	Check(_questIssues.size() == 1 and str(_questIssues[0]).contains("任务触发 t4 缺少任务编号"),
		"任务编号留空时校验报「缺少任务编号」（实际：%s）" % " / ".join(_questIssues))

	var _four: Dictionary = _graph.duplicate(true)
	(_four["Nodes"]["n1"]["Options"] as Array).remove_at(4)
	(_four["EditorTriggers"] as Dictionary).erase("t4")
	var _fourIssues: Array = store.Validate(_four)
	Check(_fourIssues.is_empty(), "去掉任务分支后四分支校验零问题（%s）" % " / ".join(_fourIssues))

	print("")
	print("EXPORT: ", ProjectSettings.globalize_path(EXPORT_PATH))
	Finish()


## 构造：村长主对话带 5 个选项，分别走 对话 / 奖励 / 传送 / 战斗 / 任务。
func BuildGraph() -> Dictionary:
	var _graph: Dictionary = store.NewDialogue("npcBranchTest")
	var _nodes: Dictionary = _graph["Nodes"]
	var _start: Dictionary = _nodes["n1"]
	_start["SpeakerName"] = "村长"
	_start["Text"] = "欢迎来到循环村。想做点什么？"
	_start["EditorPos"] = [120, 240]
	_start["Options"] = [
		{"Text": "1 再聊聊", "NextNodeId": "n2", "TriggerEventId": null},
		{"Text": "2 领取物资", "NextNodeId": null, "TriggerEventId": "t1"},
		{"Text": "3 去广场", "NextNodeId": null, "TriggerEventId": "t2"},
		{"Text": "4 教训白泽", "NextNodeId": null, "TriggerEventId": "t3"},
		{"Text": "5 接取任务", "NextNodeId": null, "TriggerEventId": "t4"},
	]
	_nodes["n2"] = store.NewDialogueNode("n2", [120, 560], "村长", "村子最近不太平。保重，旅行者。")
	_nodes["n2"]["Options"] = [{"Text": "告辞", "NextNodeId": null, "TriggerEventId": null}]
	var _triggers: Dictionary = _graph["EditorTriggers"]
	_triggers["root"]["EditorPos"] = [120, 40]
	_triggers["t1"] = store.NewTrigger("t1", "reward", "物资奖励", [480, 80])
	_triggers["t1"]["Rewards"] = [{"Type": "gold", "Value": 100}, {"Type": "spirit", "Value": 10}]
	_triggers["t2"] = store.NewTrigger("t2", "teleport", "去广场", [480, 240])
	_triggers["t2"]["X"] = 10
	_triggers["t2"]["Y"] = 12
	_triggers["t3"] = store.NewTrigger("t3", "battle", "教训白泽", [480, 400])
	_triggers["t3"]["Enemies"] = ["1"]
	_triggers["t3"]["Level"] = 2
	_triggers["t4"] = store.NewTrigger("t4", "quest", "村长的任务", [480, 560])
	_triggers["t4"]["QuestId"] = "1"
	return _graph


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func Finish() -> void:
	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)