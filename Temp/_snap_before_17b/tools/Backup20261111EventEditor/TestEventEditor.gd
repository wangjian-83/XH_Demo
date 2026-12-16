extends Node

## 事件编辑器存储层 headless 测试：只加载 event_graph_store.gd，
## 不加载 EditorPlugin / EditorFileDialog / GraphEdit。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/TestEventEditor.tscn

const STORE_SCRIPT := preload("res://Addons/EventEditor/EventGraphStore.gd")
const TEST_PATH := "user://testEventNpc.json"
const ACTION_PATH := "user://testEventActions.json"
const REWARD_PATH := "user://testEventRewards.json"
const CONSTRAINT_PATH := "user://testEventConstraints.json"

var passCount := 0
var fail := 0
var store: RefCounted = null


func _ready() -> void:
	call_deferred("_run")


func Run() -> void:
	store = STORE_SCRIPT.new()
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)
	TestNewDialogue()
	TestRoundtrip()
	TestActionTypes()
	TestRewards()
	TestConstraints()
	TestValidationErrors()
	Finish()


func TestNewDialogue() -> void:
	var _graph: Dictionary = store.NewDialogue("npcTest")
	Check(str(_graph.get("Tag", "")) == "npcTest", "NewDialogue 写入 Tag")
	Check(str(_graph.get("StartNodeId", "")) == "n1", "NewDialogue 起始节点 n1")
	Check((_graph.get("Nodes", {}) as Dictionary).has("n1"), "NewDialogue 生成对话节点 n1")
	var _triggers: Dictionary = _graph.get("EditorTriggers", {})
	Check(_triggers.has("root") and str(_triggers["root"].get("Type", "")) == "root", "NewDialogue 默认带初始节点")
	Check(str(_triggers["root"].get("NextNodeId", "")) == "n1", "初始节点默认连到 n1")
	var _issues: Array = store.validate(_graph)
	Check(_issues.is_empty(), "NewDialogue 校验通过（%s）" % " / ".join(_issues))
	Check(str(store.NextId(_graph, "n")) == "n2", "NextId 对话递增")


func TestRoundtrip() -> void:
	var _graph: Dictionary = store.NewDialogue("eventTest")
	var _nodes: Dictionary = _graph["Nodes"]
	var _start: Dictionary = _nodes["n1"]
	_start["SpeakerName"] = "测试NPC"
	_start["Text"] = "你好，旅行者！"
	var _options: Array = _start["Options"]
	_options.append({"Text": "能给我一些物资吗？", "NextNodeId": null, "TriggerEventId": "t1"})
	_options.append({"Text": "继续对话。", "NextNodeId": "n2", "TriggerEventId": null})
	_options.append({"Text": "再见。", "NextNodeId": null, "TriggerEventId": null})
	_nodes["n2"] = store.NewDialogueNode("n2", [160, 360], "测试NPC", "祝你好运。")
	var _triggers: Dictionary = _graph["EditorTriggers"]
	_triggers["t1"] = store.NewTrigger("t1", "reward", "金币奖励", [460, 140])
	_triggers["t1"]["Rewards"] = [{"Type": "gold", "Value": 50}]

	var _issues: Array = store.validate(_graph)
	Check(_issues.is_empty(), "构造的事件图校验通过（%s）" % " / ".join(_issues))
	Check(bool(store.SaveFile(TEST_PATH, _graph)), "SaveFile 保存成功")
	Check(FileAccess.file_exists(TEST_PATH), "保存文件存在")

	var _text := FileAccess.get_file_as_string(TEST_PATH)
	Check(_text.contains("\n  \"Tag\""), "JSON 使用 2 空格缩进")
	Check(not _text.contains("\r"), "JSON 使用 LF 换行")
	Check(_text.find("\"Tag\"") < _text.find("\"StartNodeId\""), "保留顶层字段顺序")
	Check(_text.find("\"Id\"") < _text.find("\"SpeakerName\""), "保留节点字段顺序")
	Check(str(store.GraphToText(_graph)).contains("\"EditorTriggers\""), "GraphToText 可导出")

	var _loaded: Dictionary = store.LoadFile(TEST_PATH)
	Check(not _loaded.is_empty(), "LoadFile 读回成功")
	Check(str(_loaded.get("Tag", "")) == "eventTest", "读回 Tag 一致")
	Check(str(_loaded.get("StartNodeId", "")) == "n1", "读回 StartNodeId 一致")
	var _loadedNodes: Dictionary = _loaded.get("Nodes", {})
	Check(_loadedNodes.size() == 2, "读回 2 个对话节点")
	var _loadedStart: Dictionary = _loadedNodes.get("n1", {})
	Check(str(_loadedStart.get("SpeakerName", "")) == "测试NPC", "读回说话人")
	Check(str(_loadedStart.get("Text", "")) == "你好，旅行者！", "读回对话文本")
	var _loadedOptions: Array = _loadedStart.get("Options", [])
	Check(_loadedOptions.size() == 3, "读回 3 个选项")
	if _loadedOptions.size() == 3:
		Check(str(_loadedOptions[0].get("TriggerEventId", "")) == "t1" and _loadedOptions[0].get("NextNodeId", "") == null,
			"选项 1 写回 TriggerEventId")
		Check(str(_loadedOptions[1].get("NextNodeId", "")) == "n2", "选项 2 写回 NextNodeId")
		Check(_loadedOptions[2].get("NextNodeId", "") == null and _loadedOptions[2].get("TriggerEventId", "") == null,
			"选项 3 为结束")
	Check(_loadedNodes.get("n2", {}).get("EditorPos", []) == [160, 360], "读回 EditorPos")
	var _loadedTriggers: Dictionary = _loaded.get("EditorTriggers", {})
	Check(_loadedTriggers.has("t1"), "读回触发节点 t1")
	Check(_loadedTriggers.has("root") and str(_loadedTriggers["root"].get("Type", "")) == "root", "读回初始节点")
	var _trigger: Dictionary = _loadedTriggers.get("t1", {})
	Check(str(_trigger.get("Type", "")) == "reward", "触发类型 reward")
	Check(str(_trigger.get("Name", "")) == "金币奖励", "触发名称读回")
	var _rewardRows: Array = _trigger.get("Rewards", [])
	Check(_rewardRows.size() == 1 and str(_rewardRows[0].get("Type", "")) == "gold" and int(_rewardRows[0].get("Value", 0)) == 50,
		"触发奖励读回 金币 50")
	Check(not _trigger.has("Gold") and not _trigger.has("Items"), "奖励不再写旧 Gold/Items 字段")
	Check(store.validate(_loaded).is_empty(), "读回数据校验通过")

	var _reparsed: Dictionary = store.TextToGraph(_text)
	Check(str(_reparsed.get("StartNodeId", "")) == "n1", "TextToGraph 可解析")


func TestActionTypes() -> void:
	var _graph: Dictionary = store.NewDialogue("actionTest")
	_graph["Nodes"]["n1"]["Options"] = [
		{"Text": "传送", "NextNodeId": null, "TriggerEventId": "t1"},
		{"Text": "结束", "NextNodeId": null, "TriggerEventId": null},
	]
	_graph["Nodes"]["n2"] = store.NewDialogueNode("n2", [160, 520], "测试NPC", "传送之后。")
	_graph["EditorTriggers"]["t1"] = store.NewTrigger("t1", "teleport", "去广场", [420, 120])
	_graph["EditorTriggers"]["t1"]["X"] = 7
	_graph["EditorTriggers"]["t1"]["Y"] = 9
	_graph["EditorTriggers"]["t1"]["NextTriggerId"] = "t2"
	_graph["EditorTriggers"]["t2"] = store.NewTrigger("t2", "imprison", "定身", [420, 320])
	_graph["EditorTriggers"]["t2"]["Mode"] = "turn"
	_graph["EditorTriggers"]["t2"]["Turns"] = 3
	_graph["EditorTriggers"]["t2"]["NextNodeId"] = "n2"
	var _issues: Array = store.validate(_graph)
	Check(_issues.is_empty(), "传送/禁锢衔接图校验通过（%s）" % " / ".join(_issues))
	Check(bool(store.SaveFile(ACTION_PATH, _graph)), "传送/禁锢图保存成功")

	var _loaded: Dictionary = store.LoadFile(ACTION_PATH)
	var _loadedTriggers: Dictionary = _loaded.get("EditorTriggers", {})
	var _t1: Dictionary = _loadedTriggers.get("t1", {})
	Check(str(_t1.get("Type", "")) == "teleport", "teleport 类型读回")
	Check(int(_t1.get("X", 0)) == 7 and int(_t1.get("Y", 0)) == 9, "teleport 坐标读回 (7,9)")
	Check(str(_t1.get("NextTriggerId", "")) == "t2" and _t1.get("NextNodeId", "") == null, "teleport 衔接动作读回")
	Check(not _t1.has("Gold") and not _t1.has("Enemies"), "teleport 不带奖励/战斗字段")
	var _t2: Dictionary = _loadedTriggers.get("t2", {})
	Check(str(_t2.get("Type", "")) == "imprison", "imprison 类型读回")
	Check(str(_t2.get("Mode", "")) == "turn" and int(_t2.get("Turns", 0)) == 3, "imprison 回合模式读回")
	Check(int(_t2.get("Time", 0)) == 10, "imprison 时间字段保留默认")
	Check(str(_t2.get("NextNodeId", "")) == "n2" and _t2.get("NextTriggerId", "") == null, "imprison 衔接对话读回")
	Check(store.validate(_loaded).is_empty(), "传送/禁锢读回校验通过")

	var _badX: Dictionary = _graph.duplicate(true)
	_badX["EditorTriggers"]["t1"]["X"] = 0
	Check(HasIssue(store.validate(_badX), "X 必须 >= 1"), "teleport X<1 能报错")
	var _badMode: Dictionary = _graph.duplicate(true)
	_badMode["EditorTriggers"]["t2"]["Mode"] = "loop"
	Check(HasIssue(store.validate(_badMode), "模式非法"), "imprison 模式非法能报错")
	var _badTime: Dictionary = _graph.duplicate(true)
	_badTime["EditorTriggers"]["t2"]["Mode"] = "time"
	_badTime["EditorTriggers"]["t2"]["Time"] = 0
	Check(HasIssue(store.validate(_badTime), "时间必须 >= 1"), "imprison 时间<1 能报错")
	var _badTurns: Dictionary = _graph.duplicate(true)
	_badTurns["EditorTriggers"]["t2"]["Mode"] = "turn"
	_badTurns["EditorTriggers"]["t2"]["Turns"] = 0
	Check(HasIssue(store.validate(_badTurns), "回合数必须 >= 1"), "imprison 回合<1 能报错")
	var _badNext: Dictionary = _graph.duplicate(true)
	_badNext["EditorTriggers"]["t1"]["NextTriggerId"] = "ghost"
	Check(HasIssue(store.validate(_badNext), "NextTriggerId 指向不存在"), "动作衔接指向不存在能报错")
	var _badBoth: Dictionary = _graph.duplicate(true)
	_badBoth["EditorTriggers"]["t1"]["NextNodeId"] = "n2"
	Check(HasIssue(store.validate(_badBoth), "同时指定"), "动作同时指向对话和动作能报错")


func TestRewards() -> void:
	var _graph: Dictionary = store.NewDialogue("rewardTest")
	_graph["Nodes"]["n1"]["Options"] = [{"Text": "领奖", "NextNodeId": null, "TriggerEventId": "t1"}]
	_graph["EditorTriggers"]["t1"] = store.NewTrigger("t1", "reward", "大礼包", [420, 120])
	_graph["EditorTriggers"]["t1"]["Rewards"] = [
		{"Type": "gold", "Value": 50},
		{"Type": "item", "Id": "heroSword1", "Value": 2},
		{"Type": "character", "Id": "heroSword"},
		{"Type": "talent", "Id": "talentPower"},
		{"Type": "manual", "Id": "heartFlame"},
		{"Type": "talentPoint", "Value": 3},
		{"Type": "skill", "Id": "1"},
		{"Type": "manualPoint", "Value": 2},
		{"Type": "spirit", "Value": 10},
	]
	var _issues: Array = store.validate(_graph)
	Check(_issues.is_empty(), "奖励条目图校验通过（%s）" % " / ".join(_issues))
	Check(bool(store.SaveFile(REWARD_PATH, _graph)), "奖励图保存成功")
	var _loaded: Dictionary = store.LoadFile(REWARD_PATH)
	var _rewards: Array = _loaded["EditorTriggers"]["t1"].get("Rewards", [])
	Check(_rewards.size() == 9, "奖励条目读回 9 条（%d）" % _rewards.size())
	if _rewards.size() == 9:
		Check(str(_rewards[0].get("Type", "")) == "gold" and int(_rewards[0].get("Value", 0)) == 50, "金币条目读回")
		Check(str(_rewards[1].get("Type", "")) == "item" and str(_rewards[1].get("Id", "")) == "heroSword1" and int(_rewards[1].get("Value", 0)) == 2, "物品条目读回")
		Check(str(_rewards[5].get("Type", "")) == "talentPoint" and int(_rewards[5].get("Value", 0)) == 3, "天赋点条目读回")
		Check(str(_rewards[6].get("Type", "")) == "skill" and str(_rewards[6].get("Id", "")) == "1", "技能条目读回")
	Check(store.validate(_loaded).is_empty(), "奖励读回校验通过")

	var _oldGraph: Dictionary = _graph.duplicate(true)
	_oldGraph["EditorTriggers"]["t1"] = {
		"Id": "t1", "Type": "reward", "Name": "旧奖励", "Gold": 50,
		"Items": [{"id": "potion", "qty": 2}], "EditorPos": [420, 120],
	}
	var _migrated: Dictionary = store.TextToGraph(store.GraphToText(_oldGraph))
	var _migratedRows: Array = _migrated["EditorTriggers"]["t1"].get("Rewards", [])
	Check(_migratedRows.size() == 2 and str(_migratedRows[0].get("Type", "")) == "gold"
		and str(_migratedRows[1].get("Type", "")) == "item" and int(_migratedRows[1].get("Value", 0)) == 2,
		"旧 Gold/Items 迁移成奖励条目")

	var _badType: Dictionary = _graph.duplicate(true)
	_badType["EditorTriggers"]["t1"]["Rewards"] = [{"Type": "pet", "Value": 1}]
	Check(HasIssue(store.validate(_badType), "类型非法"), "奖励条目类型非法能报错")
	var _badId: Dictionary = _graph.duplicate(true)
	_badId["EditorTriggers"]["t1"]["Rewards"] = [{"Type": "character"}]
	Check(HasIssue(store.validate(_badId), "缺少目标 id"), "奖励条目缺目标 id 能报错")
	var _badValue: Dictionary = _graph.duplicate(true)
	_badValue["EditorTriggers"]["t1"]["Rewards"] = [{"Type": "gold", "Value": 0}]
	Check(HasIssue(store.validate(_badValue), "数值必须 >= 1"), "奖励条目数值<1 能报错")
	var _badItem: Dictionary = _graph.duplicate(true)
	_badItem["EditorTriggers"]["t1"]["Rewards"] = [{"Type": "item", "Id": "potion", "Value": 0}]
	Check(HasIssue(store.validate(_badItem), "数量必须 >= 1"), "奖励物品数量<1 能报错")


func TestConstraints() -> void:
	var _graph: Dictionary = store.NewDialogue("constraintTest")
	_graph["EditorTriggers"]["root"]["Constraints"] = [
		{"Type": "level", "Value": 5},
		{"Type": "character", "Id": "heroSword"},
		{"Type": "item", "Id": "heroSword1"},
		{"Type": "skill", "Id": "1"},
		{"Type": "talent", "Id": "talentPower"},
		{"Type": "manual", "Id": "heartFlame"},
	]
	var _issues: Array = store.validate(_graph)
	Check(_issues.is_empty(), "初始节点约束图校验通过（%s）" % " / ".join(_issues))
	Check(bool(store.SaveFile(CONSTRAINT_PATH, _graph)), "初始节点约束图保存成功")
	var _loaded: Dictionary = store.LoadFile(CONSTRAINT_PATH)
	var _constraints: Array = _loaded["EditorTriggers"]["root"].get("Constraints", [])
	Check(_constraints.size() == 6, "初始节点约束读回 6 条（%d）" % _constraints.size())
	if _constraints.size() == 6:
		Check(str(_constraints[0].get("Type", "")) == "level" and int(_constraints[0].get("Value", 0)) == 5, "等级约束读回")
		Check(str(_constraints[1].get("Type", "")) == "character" and str(_constraints[1].get("Id", "")) == "heroSword", "角色约束读回")
		Check(str(_constraints[2].get("Type", "")) == "item" and str(_constraints[2].get("Id", "")) == "heroSword1", "物品约束读回")
		Check(str(_constraints[5].get("Type", "")) == "manual" and str(_constraints[5].get("Id", "")) == "heartFlame", "心法约束读回")
	Check(store.validate(_loaded).is_empty(), "初始节点约束读回校验通过")
	var _empty: Dictionary = _graph.duplicate(true)
	_empty["EditorTriggers"]["root"]["Constraints"] = []
	Check(store.validate(_empty).is_empty(), "初始节点无约束也能通过")
	var _badType: Dictionary = _graph.duplicate(true)
	_badType["EditorTriggers"]["root"]["Constraints"] = [{"Type": "gold", "Value": 1}]
	Check(HasIssue(store.validate(_badType), "类型非法"), "约束类型非法能报错")
	var _badLevel: Dictionary = _graph.duplicate(true)
	_badLevel["EditorTriggers"]["root"]["Constraints"] = [{"Type": "level", "Value": 0}]
	Check(HasIssue(store.validate(_badLevel), "数值必须 >= 1"), "约束等级<1 能报错")
	var _badId: Dictionary = _graph.duplicate(true)
	_badId["EditorTriggers"]["root"]["Constraints"] = [{"Type": "skill"}]
	Check(HasIssue(store.validate(_badId), "缺少目标 id"), "约束缺目标 id 能报错")
	var _noRoot: Dictionary = _graph.duplicate(true)
	_noRoot["EditorTriggers"].erase("root")
	Check(HasIssue(store.validate(_noRoot), "缺少初始节点"), "缺初始节点能报错")
	var _twoRoots: Dictionary = _graph.duplicate(true)
	_twoRoots["EditorTriggers"]["root2"] = store.NewTrigger("root2", "root", "初始2", [0, 0])
	Check(HasIssue(store.validate(_twoRoots), "初始节点只能有一个"), "多个初始节点能报错")
	var _linkRoot: Dictionary = _graph.duplicate(true)
	_linkRoot["EditorTriggers"]["t1"] = store.NewTrigger("t1", "reward", "奖励", [420, 120])
	_linkRoot["EditorTriggers"]["t1"]["NextTriggerId"] = "root"
	_linkRoot["Nodes"]["n1"]["Options"] = [{"Text": "去", "NextNodeId": null, "TriggerEventId": "t1"}]
	Check(HasIssue(store.validate(_linkRoot), "不能指向初始节点"), "动作指向初始节点能报错")
	var _unlinked: Dictionary = _graph.duplicate(true)
	_unlinked["EditorTriggers"]["root"]["NextNodeId"] = null
	Check(HasIssue(store.validate(_unlinked), "初始节点未衔接任何节点"), "初始节点未衔接能报错")

	var _legacy: Dictionary = _graph.duplicate(true)
	_legacy["EditorTriggers"]["t1"] = store.NewTrigger("t1", "constraint", "旧约束", [420, 120])
	var _normalized: Dictionary = store.TextToGraph(store.GraphToText(_legacy))
	var _rootTotal := 0
	var _legacyTotal := 0
	for _rawKey in _normalized["EditorTriggers"].keys():
		var _entry: Dictionary = _normalized["EditorTriggers"][_rawKey]
		var _kind := str(_entry.get("Type", ""))
		if _kind == "root":
			_rootTotal += 1
		elif _kind == "constraint":
			_legacyTotal += 1
	Check(_rootTotal == 1 and _legacyTotal == 1, "旧约束节点不会变成第二个初始节点")


func TestValidationErrors() -> void:
	var _brokenStart: Dictionary = Fresh()
	_brokenStart["StartNodeId"] = "ghost"
	Check(HasIssue(store.validate(_brokenStart), "StartNodeId"), "StartNodeId 指向不存在能报错")

	var _brokenTrigger: Dictionary = Fresh()
	(_brokenTrigger["Nodes"]["n1"]["Options"][0] as Dictionary)["TriggerEventId"] = "ghost"
	Check(HasIssue(store.validate(_brokenTrigger), "TriggerEventId"), "TriggerEventId 指向不存在能报错")

	var _brokenNext: Dictionary = Fresh()
	(_brokenNext["Nodes"]["n1"]["Options"][1] as Dictionary)["NextNodeId"] = "ghost"
	Check(HasIssue(store.validate(_brokenNext), "NextNodeId"), "NextNodeId 指向不存在能报错")

	var _battleEmpty: Dictionary = Fresh()
	var _battle: Dictionary = store.NewTrigger("t2", "battle", "空战斗", [460, 520])
	_battle["Enemies"] = []
	_battleEmpty["EditorTriggers"]["t2"] = _battle
	(_battleEmpty["Nodes"]["n1"]["Options"][0] as Dictionary)["TriggerEventId"] = "t2"
	Check(HasIssue(store.validate(_battleEmpty), "没有敌人"), "battle 无敌人能报错")

	var _badType: Dictionary = Fresh()
	_badType["EditorTriggers"]["t1"]["Type"] = "summon"
	Check(HasIssue(store.validate(_badType), "类型非法"), "触发类型非法能报错")

	var _emptyReward: Dictionary = Fresh()
	var _reward: Dictionary = store.NewTrigger("t3", "reward", "空奖励", [460, 520])
	_reward["Rewards"] = []
	_emptyReward["EditorTriggers"]["t3"] = _reward
	(_emptyReward["Nodes"]["n1"]["Options"][0] as Dictionary)["TriggerEventId"] = "t3"
	Check(HasIssue(store.validate(_emptyReward), "至少需要一条奖励"), "reward 无奖励条目能报错")

	var _emptyId: Dictionary = Fresh()
	(_emptyId["Nodes"]["n2"] as Dictionary)["Id"] = ""
	Check(HasIssue(store.validate(_emptyId), "Id 不能为空"), "节点 Id 为空能报错")

	var _emptyText: Dictionary = Fresh()
	(_emptyText["Nodes"]["n1"]["Options"][1] as Dictionary)["Text"] = ""
	Check(HasIssue(store.validate(_emptyText), "缺少文字"), "选项无文字能报错")

	var _orphan: Dictionary = Fresh()
	_orphan["Nodes"]["n3"] = store.NewDialogueNode("n3", [160, 520], "测试NPC", "没人连我。")
	Check(HasIssue(store.validate(_orphan), "不可达"), "孤立节点能报错")

	var _cycle: Dictionary = store.NewDialogue("cycleTest")
	_cycle["Nodes"]["n1"]["Options"] = [{"Text": "去 n2", "NextNodeId": "n2", "TriggerEventId": null}]
	_cycle["Nodes"]["n2"] = store.NewDialogueNode("n2", [160, 360], "测试NPC", "再回 n1。")
	_cycle["Nodes"]["n2"]["Options"] = [{"Text": "回 n1", "NextNodeId": "n1", "TriggerEventId": null}]
	Check(HasIssue(store.validate(_cycle), "结束路径"), "全是环时能报无结束路径")


func Fresh() -> Dictionary:
	return store.LoadFile(TEST_PATH).duplicate(true)


func HasIssue(issues: Array, needle: String) -> bool:
	for _issue in issues:
		if str(_issue).contains(needle):
			return true
	return false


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
