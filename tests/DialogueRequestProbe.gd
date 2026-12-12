extends Node

## NPC 对话探针：双 null 结束选项正常关闭；request 交付扣材料发奖励。
## 运行：godot --headless --path . res://tests/DialogueRequestProbe.tscn

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	await Kernel.Boot()
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	var _host = load("res://Assets/Scripts/Adventure/NpcDialogueHost.gd").new()
	add_child(_host)
	var _doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://Assets/Config/data/dialogues/npc1.json"))
	var _node: Dictionary = _doc.Nodes.nBye
	var _options: Array = _host.DialogueOptions(_node)
	Check(_options.size() > 0 and str(_options[0].TriggerEventId) == "" and str(_options[0].NextNodeId) == "",
		"双 null 结束选项被规范成空触发")
	var _data = Kernel.GetService("data")
	var _quests = Kernel.GetService("quest")
	_quests.AttachHud(null, null)
	_quests.AcceptQuest("4", 2.0)
	_data.AddItem("兽肉", 3)
	_data.AddItem("木材", 4)
	var _goldBefore := int(_data.GetCurrency("gold"))
	_host.RunRequest(_doc, _doc.EditorTriggers.tRequest)
	Check(int(_data.CountItem("兽肉")) == 0 and int(_data.CountItem("木材")) == 0,
		"交付扣掉所需材料")
	Check(int(_data.GetCurrency("gold")) == _goldBefore + 60, "交付后金币 +60")
	Check(_quests.QuestComplete("4"), "任务进度已完成")
	Finish()


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	if not firstFail.is_empty():
		print("FIRST FAIL: " + firstFail)
	get_tree().quit(0 if fail == 0 else 1)
