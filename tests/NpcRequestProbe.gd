extends Node





const STORE := preload("res://Assets/Scripts/Quest/QuestStore.gd")

var fails: Array = []


func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		get_tree().quit(1)
		return
	IsolateSave()
	CheckDataShapes()
	CheckQuestStore()
	CheckBagApis()
	CheckProgressPersist()
	RestoreSave()
	var _passed := fails.is_empty()
	for _line in fails:
		print("[NPC_REQUEST][FAIL] " + _line)
	print("[NPC_REQUEST] %s (%d checks)" % ["PASS" if _passed else "FAIL", checkCount])
	get_tree().quit(0 if _passed else 1)


var checkCount := 0


func Expect(cond: bool, label: String) -> void:
	checkCount += 1
	if not cond:
		fails.append(label)
		print("[NPC_REQUEST][fail] " + label)



func IsolateSave() -> void:
	var _file := FileAccess.open("user://saves/npcRequestProbe.json", FileAccess.WRITE)
	if _file != null:
		_file.store_string(JSON.stringify({}))
		_file.close()
	probeSlot = str(Kernel.Saves.SlotId)
	Kernel.Saves.SlotId = "npcRequestProbe"
	Kernel.Saves.LoadGame()


var probeSlot := "slot0"


func RestoreSave() -> void:
	Kernel.Saves.SlotId = probeSlot
	Kernel.Saves.LoadGame()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://saves/npcRequestProbe.json"))





func CheckDataShapes() -> void:
	var _quests: Array = ReadJson("res://Assets/Config/data/quests.json")
	var _quest4: Dictionary = {}
	for _entry in _quests:
		if str((_entry as Dictionary).get("id", "")) == "4":
			_quest4 = _entry
	Expect(not _quest4.is_empty(), "quests.json 缺任务 4")
	Expect(str(_quest4.get("name", "")) == "行脚商人的委托", "任务 4 名字不对")
	var _objectives: Array = _quest4.get("objectives", [])
	Expect(_objectives.size() == 2
		and str((_objectives[0] as Dictionary).get("type", "")) == "collect"
		and str((_objectives[1] as Dictionary).get("type", "")) == "collect",
		"任务 4 目标应为两条 collect")

	var _npc1: Dictionary = ReadJson("res://Assets/Config/data/dialogues/npc1.json")
	var _nodes: Dictionary = _npc1.get("Nodes", {})
	for _nodeId in ["n1", "n_thanks", "n_bye", "n_poor", "n_done"]:
		Expect(_nodes.has(_nodeId), "npc1.json 缺节点 " + _nodeId)
	var _triggers: Dictionary = _npc1.get("EditorTriggers", {})
	var _request: Dictionary = _triggers.get("t_request", {})
	Expect(str(_request.get("Type", "")) == "request", "t_request 应为 request 类型")
	Expect(str(_request.get("QuestId", "")) == "4", "t_request 应绑任务 4")
	var _reqItems: Array = _request.get("ReqItems", [])
	Expect(_reqItems.size() == 2
		and str((_reqItems[0] as Dictionary).get("Id", "")) == "兽肉"
		and str((_reqItems[1] as Dictionary).get("Id", "")) == "木材",
		"t_request ReqItems 应为 mat_meat×3 + mat_wood×4")
	
	for _option in (_nodes.get("n1", {}) as Dictionary).get("Options", []):
		var _rawNext: Variant = (_option as Dictionary).get("NextNodeId")
		var _rawTrig: Variant = (_option as Dictionary).get("TriggerEventId")
		var _nextId := "" if _rawNext == null else str(_rawNext)
		var _trigId := "" if _rawTrig == null else str(_rawTrig)
		Expect(_nextId.is_empty() or _nodes.has(_nextId), "n1 选项悬空 NextNodeId: " + _nextId)
		Expect(_trigId.is_empty() or _triggers.has(_trigId), "n1 选项悬空 TriggerEventId: " + _trigId)

	var _npcs: Array = ReadJson("res://Assets/Config/data/npcs.json")
	var _dialogueOf := {}
	for _row in _npcs:
		_dialogueOf[str((_row as Dictionary).get("id", ""))] = str((_row as Dictionary).get("dialogue", ""))
	Expect(_dialogueOf.get("npcXingjiao", "") == "npc1", "行脚商人应绑 npc1")
	Expect(_dialogueOf.get("npcHuxiaocui", "") == "npc2", "小翠应绑 npc2（不再挂测试图）")
	Expect(_dialogueOf.get("npcDaoren", "") == "npcTestTriggers", "道人挂测试触发图")


func ReadJson(path: String) -> Variant:
	var _text := FileAccess.get_file_as_string(path)
	return JSON.parse_string(_text)





func CheckQuestStore() -> void:
	var _store = STORE.new()
	Expect(_store.LoadAll(), "quest_store.load_all 失败")
	Expect(str(_store.Quest("4").get("name", "")) == "行脚商人的委托", "store 读不到任务 4")
	Expect(not _store.IsComplete("4"), "任务 4 初始不应完成")
	
	var _requires: Array = _store.CollectRequirements("4")
	Expect(_requires.size() == 2, "collect_requirements 应有两条")
	var _ids: Array = []
	for _entry in _requires:
		_ids.append(str((_entry as Dictionary).get("id", "")))
	Expect(_ids.has("兽肉") and _ids.has("木材"),
		"交付需求应翻成 兽肉/木材，实际 " + str(_ids))
	
	var _creditedWood := int(_store.AdvanceCollect("4", "木材", 4))
	Expect(_creditedWood == 4, "木材应记 4，实际 %d" % _creditedWood)
	Expect(not _store.IsComplete("4"), "只给木材不应完成")
	var _creditedMeat := int(_store.AdvanceCollect("4", "兽肉", 3))
	Expect(_creditedMeat == 3, "兽肉应记 3，实际 %d" % _creditedMeat)
	Expect(_store.IsComplete("4"), "给齐后任务 4 应完成")
	
	var _creditedAgain := int(_store.AdvanceCollect("4", "兽肉", 5))
	Expect(_creditedAgain == 0, "目标已满再给应记 0，实际 %d" % _creditedAgain)
	
	var _store2 = STORE.new()
	_store2.LoadAll()
	var _byNumeric := int(_store2.AdvanceCollect("4", "83", 2))
	Expect(_byNumeric == 2, "数字 id 交付应记 2，实际 %d" % _byNumeric)





func CheckBagApis() -> void:
	Expect(DataMgr.IsLive(), "DataMgr 未装载")
	if not DataMgr.IsLive():
		return
	
	DataMgr.Instance.AddItem("兽肉", 5)
	DataMgr.Instance.AddItem("木材", 2)
	Expect(DataMgr.Instance.CountItem("兽肉") == 5, "count_item(兽肉) 应为 5")
	Expect(DataMgr.Instance.CountItem("83") == 5, "count_item 按数字 id 应为 5")
	
	var _okShort := bool(DataMgr.Instance.TakeItem("木材", 4))
	Expect(not _okShort, "木材只有 2，take 4 应失败")
	Expect(DataMgr.Instance.CountItem("木材") == 2, "失败后木材数量不变")
	
	var _okTake := bool(DataMgr.Instance.TakeItem("兽肉", 3))
	Expect(_okTake, "兽肉够 3 应扣成功")
	Expect(DataMgr.Instance.CountItem("兽肉") == 2, "扣后兽肉剩 2")
	
	var _before := int(DataMgr.Instance.GetCurrency("gold"))
	DataMgr.Instance.AddCurrency("gold", 60)
	Expect(bool(DataMgr.Instance.SpendCurrency("gold", 60)), "金币 60 应扣成功")
	Expect(int(DataMgr.Instance.GetCurrency("gold")) == _before, "扣后金币回到原值")
	Expect(not bool(DataMgr.Instance.SpendCurrency("gold", 999999)), "余额不足应扣失败")





func CheckProgressPersist() -> void:
	Expect(DataMgr.IsLive(), "存档检查需要 DataMgr")
	if not DataMgr.IsLive():
		return
	var _store = STORE.new()
	_store.LoadAll()
	_store.AdvanceCollect("4", "兽肉", 3)
	_store.AdvanceCollect("4", "木材", 4)
	var _saves = DataMgr.Instance.Saves
	_saves.SetValue("quests/progress", _store.ProgressSnapshot())
	
	var _restored = STORE.new()
	_restored.LoadAll()
	var _snapshot: Variant = _saves.GetValue("quests/progress", {})
	Expect(_snapshot is Dictionary, "存档里应有 quests/progress")
	_restored.RestoreProgress(_snapshot if _snapshot is Dictionary else {})
	Expect(_restored.IsComplete("4"), "回填后任务 4 应保持完成")
	Expect(QuestMgr.IsLive(), "QuestMgr 未装载（气泡 quest_available 走空块）")
	if QuestMgr.IsLive():
		Expect(QuestMgr.QuestAvailable("4") == false, "完成后 quest_available 应为 false（“!”消失）")
