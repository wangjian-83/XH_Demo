extends Node








const RULES := preload("res://Assets/Scripts/Craft/CraftRules.gd")
const LANDING_BAG := preload("res://Assets/Scripts/Craft/LandingBag.gd")

var passCount := 0
var fail := 0
var firstFail := ""
var order: Array = []


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return
	var _data = Kernel.GetService("data")
	var _ui = Kernel.GetService("ui")
	
	Kernel.Events.Subscribe(Topics.CRAFT_JUDGED, func(_p: Variant) -> void: order.append("judged"), 100, false, self)
	Kernel.Events.Subscribe(Topics.CRAFT_FINISHED, func(_p: Variant) -> void: order.append("finished"), 100, false, self)
	if _data == null or _ui == null:
		Check(false, "data/ui 服务存在")
		Finish()
		return
	ProbeSlotTypeRule()
	ProbeSlotGuards(_data)
	await ProbeGeneratedCategory(_data)
	await ProbeDataChecks(_data)
	await ProbePanelFlow(_data, _ui)
	ProbeUnfinishedRecover()
	ProbeTestSeed()
	ResetSave()
	Finish()



func ProbeUnfinishedRecover() -> void:
	ResetSave()
	var _data = Kernel.GetService("data")
	Kernel.Saves.Data["craftCube"] = [
		{"kind": "stack", "defId": "铁矿石", "name": "铁矿石", "quality": 1},
		{"kind": "stack", "defId": "雷符", "name": "雷符", "quality": 1},
	]
	var _service = Kernel.GetService("craft")
	var _restored: int = _service.RecoverUnfinished()
	Check(_restored == 2, "未完成退回：恢复 2 件（实测 %d）" % _restored)
	Check(int(_data.CountItem("铁矿石")) == 1 and int(_data.CountItem("雷符")) == 1,
		"未完成退回：物品回到背包")
	Check((Kernel.Saves.Data.get("craftCube", []) as Array).is_empty(), "未完成退回：暂存清空")



func ProbeTestSeed() -> void:
	ResetSave()
	var _data = Kernel.GetService("data")
	_data.SeedCraftTestIfNeeded()
	Check(int(_data.CountItem("雷符")) >= 10, "发料：雷符 ≥10（实测 %d）" % int(_data.CountItem("雷符")))
	Check(int(_data.CountItem("风符")) >= 10, "发料：风符 ≥10（实测 %d）" % int(_data.CountItem("风符")))
	Check(int(_data.CountItem("铁矿石")) >= 10, "发料：铁矿石 ≥10（实测 %d，旧种子已发过会被跳过）" % int(_data.CountItem("铁矿石")))
	Check(int(_data.CountItem("学徒皮甲")) >= 8, "发料：学徒皮甲 ≥8（实测 %d）" % int(_data.CountItem("学徒皮甲")))
	Check(int(_data.CountItem("合成·雷纹皮甲·图纸")) == 0, "发料：不再发合成图纸（图纸不需要学习）")



func ProbeGeneratedCategory(data) -> void:
	ResetSave()
	data = Kernel.GetService("data")
	var _meta = Kernel.GetService("meta")
	var _potion: Dictionary = _meta.BuildGeneratedEquipment(
		{"category": "consumable", "name": "特殊药水", "quality": 3, "icon": "healing",
			"tag": "specialPotion"})
	Check(bool(_potion.get("ok", false)), "类型：非装备可生成（%s）" % str(_potion.get("error", "")))
	if bool(_potion.get("ok", false)):
		var _inst: Dictionary = _potion.get("instance", {})
		Check(str(_inst.get("category", "")) == "consumable", "类型：实例带类型=消耗品")
		Check(str(_inst.get("slot", "")).is_empty(), "类型：非装备没有槽位")
		Check(int(_inst.get("quality", 0)) == 3, "类型：品级按配方=蓝")
		Check(str(_inst.get("name", "")) == "特殊药水", "类型：非装备用名称基（无前缀后缀）")
		var _added: Dictionary = data.AddInstanceItem(_inst)
		Check(bool(_added.get("ok", false)), "类型：非装备可入包")
		Check(int(data.CountItem("specialPotion")) == 1, "机制：按特殊标识数得到（%d）" % int(data.CountItem("specialPotion")))
		var _stackUid := str((_added.get("stack", {}) as Dictionary).get("uid", ""))
		var _worn: Dictionary = await _meta.EquipFromStack("剑客", _stackUid)
		Check(not bool(_worn.get("ok", false)) and str(_worn.get("error", "")) == "slotMissing",
			"类型：非装备不能穿戴（%s）" % str(_worn.get("error", "")))
		Check(data.TakeItem("specialPotion", 1), "机制：按特殊标识扣得掉")
		Check(int(data.CountItem("specialPotion")) == 0, "机制：扣完后数量归零")
	var _recipe := {
		"name": "探针·类型配方", "door": "synth", "outputMode": "generated",
		"genName": "凭证", "genCategory": "consumable", "genQuality": 1, "genIcon": "scroll-unfurled",
		"genTag": "passExit",
		"components": [{"match": {"category": "material"}, "threshold": 1}],
		"durationSeconds": 0.1,
	}
	data.AddItem("铁矿石", 1)
	var _picks := [{"kind": "stack", "uid": FindUid(data, "铁矿石"), "defId": "铁矿石", "quality": 1}]
	var _check: Dictionary = RULES.Check(data, _recipe, [], _picks)
	Check(bool(_check.get("ok", false)), "类型：非装备配方不要求槽位（%s）" % str(_check.get("error", "")))
	var _noTagRecipe: Dictionary = (_recipe as Dictionary).duplicate(true)
	_noTagRecipe.erase("genTag")
	_noTagRecipe["name"] = "探针·无标识"
	var _noTagCheck: Dictionary = RULES.Check(data, _noTagRecipe, [], _picks)
	Check(not bool(_noTagCheck.get("ok", false)) and str(_noTagCheck.get("error", "")) == "tagMissing",
		"类型：非装备缺特殊标识被拦（%s）" % str(_noTagCheck.get("error", "")))



func ProbeSlotGuards(data) -> void:
	var _badRecipe := {
		"name": "探针·非法槽位", "door": "synth", "outputMode": "generated",
		"genName": "废件", "genSlot": "boot", "genQuality": 1,
		"components": [{"match": {"category": "material"}, "threshold": 1}],
		"durationSeconds": 0.1,
	}
	ResetSave()
	data = Kernel.GetService("data")
	data.AddItem("铁矿石", 1)
	var _picks := [{"kind": "stack", "uid": FindUid(data, "铁矿石"), "defId": "铁矿石", "quality": 1}]
	var _check: Dictionary = RULES.Check(data, _badRecipe, [], _picks)
	Check(not bool(_check.get("ok", false)) and str(_check.get("error", "")) == "slotInvalid",
		"兜底：非法槽位被 check 拦下（%s）" % str(_check.get("error", "")))
	var _meta = Kernel.GetService("meta")
	var _built: Dictionary = _meta.BuildGeneratedEquipment(
		{"slot": "boot", "quality": 1, "name": "废件"})
	Check(not bool(_built.get("ok", false)) and str(_built.get("error", "")) == "slotInvalid",
		"兜底：生成器拒绝非法槽位")



func ProbeSlotTypeRule() -> void:
	var _ring := {"category": "equipment", "equipType": "", "grant": {"slot": "ring"}}
	Check(RULES.ItemMatches(_ring, {"category": "equipment", "equipType": "accessory"}),
		"硬规则：戒指槽位判为饰品")
	var _off := {"category": "equipment", "equipType": "", "grant": {"slot": "weaponOff"}}
	Check(RULES.ItemMatches(_off, {"category": "equipment", "equipType": "weapon"}),
		"硬规则：副手判为武器系")
	var _boots := {"category": "equipment", "equipType": "", "grant": {"slot": "boots"}}
	Check(RULES.ItemMatches(_boots, {"category": "equipment", "equipType": "armor"}),
		"硬规则：靴子判为护甲")
	var _meta = Kernel.GetService("meta")
	var _built: Dictionary = _meta.BuildGeneratedEquipment(
		{"slot": "ring", "quality": 3, "name": "戒指", "affixPool": ["轻身"]})
	Check(bool(_built.get("ok", false)), "硬规则：饰品可自动生成")
	if bool(_built.get("ok", false)):
		var _instance: Dictionary = _built.get("instance", {})
		Check(str(_instance.get("slot", "")) == "ring", "硬规则：生成槽位=戒指")
		var _stats: Dictionary = _instance.get("stats", {})
		Check(int(_stats.get("atk", 0)) == 5 and int(_stats.get("speed", 0)) == 3,
			"硬规则：饰品蓝档基础属性（%s）" % str(_stats))


func ProbeDataChecks(data) -> void:
	var _cases := {
		"合成·雷纹皮甲": {"学徒皮甲": 2, "铁矿石": 2, "雷符": 1},
		"合成·风纹战靴": {"学徒皮甲": 2, "皮革": 2, "风符": 1},
		"合成·灵纹长剑": {"学徒宽斧": 2, "铁矿石": 2, "风符": 1},
		"合成·金创药": {"宁神花": 3, "空瓶": 1},
	}
	for _recipeName in _cases:
		var _recipe := FindSynthRecipe(data, str(_recipeName))
		Check(not _recipe.is_empty(), "数据：找到配方 %s" % _recipeName)
		if _recipe.is_empty():
			continue
		Check(not RULES.ComponentEntries(_recipe).is_empty(), "数据：%s 有类型格" % _recipeName)
		ResetSave()
		data = Kernel.GetService("data")
		Check(not data.IsRecipeLearned(str(_recipe.get("blueprint", ""))) if not str(_recipe.get("blueprint", "")).is_empty() else true,
			"校验：%s 不需要学图纸" % _recipeName)
		for _itemName in _cases[_recipeName]:
			data.AddItem(str(_itemName), int(_cases[_recipeName][_itemName]))
		var _picks := PicksFrom(data, _cases[_recipeName])
		var _check: Dictionary = RULES.Check(data, _recipe, [], _picks)
		Check(bool(_check.get("ok", false)),
			"校验：%s 通过（%s）" % [_recipeName, str(_check.get("error", ""))])
		if not bool(_check.get("ok", false)):
			continue
		var _executor = LANDING_BAG.new()
		var _result: Dictionary = await _executor.Run(data, _recipe, [], {"synthPicks": _picks})
		Check(bool(_result.get("ok", false)),
			"结算：%s 成功（%s）" % [_recipeName, str(_result.get("error", ""))])
		if str(_recipe.get("outputMode", "")) == "generated":
			Check(not FindGeneratedStack(data).is_empty(), "结算：%s 自动生成装备入包" % _recipeName)


func ProbePanelFlow(data, ui) -> void:
	
	ResetSave()
	data = Kernel.GetService("data")
	data.AddItem("宁神花", 1)
	var _craft = ui.OpenPopup(&"craft", {"door": "synth"})
	Check(_craft != null, "面板：合成页打开")
	if _craft == null:
		return
	await get_tree().process_frame
	_craft.call("CubeDrop", Vector2.ZERO,
		{"kind": "stack", "uid": FindUid(data, "宁神花"), "defId": "宁神花"})
	_craft.call("StartCraft")
	await get_tree().process_frame
	Check(not bool(_craft.get("crafting")), "负例：类型不符点合成无反应")
	Check(int(data.CountItem("宁神花")) == 0, "负例：投入物留在合成盒（背包为 0）")
	_craft.call("ClearCubeAll")
	await get_tree().process_frame
	Check(int(data.CountItem("宁神花")) == 1, "负例：清空后物品退回背包")
	_craft.Close()
	await get_tree().process_frame

	
	ResetSave()
	data = Kernel.GetService("data")
	data.AddItem("学徒皮甲", 2)
	data.AddItem("铁矿石", 2)
	data.AddItem("雷符", 1)
	_craft = ui.OpenPopup(&"craft", {"door": "synth"})
	Check(_craft != null, "正例：合成页打开")
	if _craft == null:
		return
	await get_tree().process_frame
	var _bpBox: VBoxContainer = _craft.get("blueprintBox")
	Check(_bpBox != null and _bpBox.get_child_count() >= 4, "图纸：合成图纸全列（实测 %d）" % (_bpBox.get_child_count() if _bpBox != null else -1))
	var _counts := {"学徒皮甲": 2, "铁矿石": 2, "雷符": 1}
	for _itemName in _counts:
		for _i in range(int(_counts[_itemName])):
			var _uid := FindUid(data, str(_itemName))
			_craft.call("CubeDrop", Vector2.ZERO,
				{"kind": "stack", "uid": _uid, "defId": str(_itemName)})
	await get_tree().process_frame
	var _picks: Array = _craft.get("synthPicks")
	Check(_picks.size() == 5, "正例：5 件投入合成盒（实测 %d）" % _picks.size())
	var _flagsAfterDrop: Variant = Kernel.Saves.Data.get("flags", {})
	var _stashAfterDrop: Variant = (_flagsAfterDrop as Dictionary).get("craftCube", []) if _flagsAfterDrop is Dictionary else []
	Check(_stashAfterDrop is Array and (_stashAfterDrop as Array).size() == 5,
		"未完成保护：投放后 flags/craftCube 暂存 5 件（实测 %d）" % ((_stashAfterDrop as Array).size() if _stashAfterDrop is Array else -1))
	var _matched: Variant = _craft.call("MatchSynthRecipe")
	Check(_matched is Dictionary and str((_matched as Dictionary).get("name", "")) == "合成·雷纹皮甲",
		"正例：合成盒反查到配方（实测 %s）" % str((_matched as Dictionary).get("name", "") if _matched is Dictionary else ""))
	order.clear()
	_craft.call("StartCraft")
	Check(bool(_craft.get("crafting")), "正例：开始读条")
	await get_tree().create_timer(2.4).timeout
	Check(order.size() >= 2 and order[order.size() - 2] == "judged" and order[order.size() - 1] == "finished",
		"消息：先判定(craft.judged)再结算(craft.finished)（实测 %s）" % str(order))
	var _plainLeft := 0
	for _raw in (data.Board() as Array):
		if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == "学徒皮甲" \
				and not ((_raw as Dictionary).get("equip") is Dictionary):
			_plainLeft += 1
	Check(_plainLeft == 0, "正例：投入的护甲已扣（普通堆叠剩 %d）" % _plainLeft)
	Check(int(data.CountItem("铁矿石")) == 0, "正例：矿石已扣（剩 %d）" % int(data.CountItem("铁矿石")))
	Check(int(data.CountItem("雷符")) == 0, "正例：符文已扣（剩 %d）" % int(data.CountItem("雷符")))
	var _produced := FindGeneratedStack(data)
	Check(not _produced.is_empty(), "正例：自动生成装备入包")
	Check(CountGeneratedStacks(data) == 1, "正例：一张配方只出 1 件产物（实测 %d）" % CountGeneratedStacks(data))
	if not _produced.is_empty():
		var _equip: Dictionary = _produced.get("equip", {}) if _produced.get("equip") is Dictionary else {}
		Check(str(_equip.get("slot", "")) == "armor", "正例：生成装备槽位=armor（%s）" % str(_equip.get("slot", "")))
		Check(bool(_equip.get("generated", false)), "正例：自动生成标记")
		Check(str(_equip.get("name", "")).contains("·"), "正例：名称是词缀拼接（%s）" % str(_equip.get("name", "")))
		Check(int(_equip.get("quality", 0)) == 2, "正例：品级按配方=绿（%d）" % int(_equip.get("quality", 0)))
		Check((_equip.get("affixes", []) as Array).size() == 2, "正例：绿装 2 条词条")
		var _genStats: Dictionary = _equip.get("stats", {})
		Check(int(_genStats.get("def", 0)) == 14 and int(_genStats.get("maxHp", 0)) == 85,
			"正例：护甲绿档基础属性（%s）" % str(_genStats))
		var _meta = Kernel.GetService("meta")
		var _worn: Dictionary = await _meta.EquipFromStack("剑客", str(_produced.get("uid", "")))
		Check(bool(_worn.get("ok", false)), "正例：生成装备可穿戴（%s）" % str(_worn.get("error", "")))
	_craft.Close()
	await get_tree().process_frame

	
	ResetSave()
	data = Kernel.GetService("data")
	data.AddItem("学徒皮甲", 2)
	data.AddItem("铁矿石", 2)
	data.AddItem("雷符", 1)
	_craft = ui.OpenPopup(&"craft", {"door": "synth"})
	Check(_craft != null, "关面板：合成页打开")
	if _craft == null:
		return
	await get_tree().process_frame
	for _itemName in _counts:
		for _i in range(int(_counts[_itemName])):
			_craft.call("CubeDrop", Vector2.ZERO,
				{"kind": "stack", "uid": FindUid(data, str(_itemName)), "defId": str(_itemName)})
	_craft.call("StartCraft")
	Check(bool(_craft.get("crafting")), "关面板：开始读条")
	_craft.Close()
	await get_tree().create_timer(0.2).timeout
	Check(int(data.CountItem("铁矿石")) == 0, "关面板：读条中关闭不立刻退回")
	var _flagsInCraft: Variant = Kernel.Saves.Data.get("flags", {})
	var _stashInCraft: Variant = (_flagsInCraft as Dictionary).get("craftCube", []) if _flagsInCraft is Dictionary else []
	Check(_stashInCraft is Array and not (_stashInCraft as Array).is_empty(),
		"关面板：读条中暂存保留（被杀=未完成可退回）")
	await get_tree().create_timer(2.2).timeout
	var _service = Kernel.GetService("craft")
	Check(_service != null and not bool(_service.IsActive()), "关面板：读条读完（服务空闲）")
	var _flagsAfterDone: Variant = Kernel.Saves.Data.get("flags", {})
	var _stashAfterDone: Variant = (_flagsAfterDone as Dictionary).get("craftCube", []) if _flagsAfterDone is Dictionary else []
	Check(_stashAfterDone is Array and (_stashAfterDone as Array).is_empty(),
		"关面板：结算后暂存清空（不再退回）")
	Check(int(data.CountItem("铁矿石")) == 0, "关面板：材料照扣")
	Check(not FindGeneratedStack(data).is_empty(), "关面板：产出照发（自动生成装备）")

	
	ResetSave()
	data = Kernel.GetService("data")
	data.AddItem("铁矿石", 2)
	var _synthRows: Variant = data.Table("synthRecipes")
	Check(_synthRows is Array, "失败：合成表可注入")
	if _synthRows is Array:
		(_synthRows as Array).append({
			"id": 9001, "name": "探针·必败合成", "door": "synth",
			"output": {"治疗药水": 1},
			"components": [{"match": {"category": "material", "materialType": "ore"}, "threshold": 1}],
			"qualityBustPenalty": 1.0, "failPenalty": 0.3,
			"durationSeconds": 0.2, "workbench": "none", "landing": "bag",
		})
		_craft = ui.OpenPopup(&"craft", {"door": "synth"})
		await get_tree().process_frame
		for _i in range(2):
			_craft.call("CubeDrop", Vector2.ZERO,
				{"kind": "stack", "uid": FindUid(data, "铁矿石"), "defId": "铁矿石"})
		_craft.call("StartCraft")
		await get_tree().create_timer(0.6).timeout
		var _desc: Label = _craft.get("descLabel")
		Check(_desc != null and _desc.text.contains("合成失败") and _desc.text.contains("损失"),
			"失败：信息落描述框（%s）" % (_desc.text if _desc != null else "无"))
		var _hint: Label = _craft.get("hint")
		Check(_hint == null or _hint.text.strip_edges().is_empty(), "失败：提示条不再吞消息")
		_craft.Close()
		await get_tree().process_frame


func FindSynthRecipe(data, nameText: String) -> Dictionary:
	var _rows: Variant = data.Table("synthRecipes")
	if not (_rows is Array):
		return {}
	for _raw in (_rows as Array):
		if _raw is Dictionary and str((_raw as Dictionary).get("name", "")) == nameText:
			return _raw
	return {}


func PicksFrom(data, counts: Dictionary) -> Array:
	var _picks: Array = []
	for _itemName in counts:
		for _i in range(int(counts[_itemName])):
			var _uid := FindUid(data, str(_itemName))
			if _uid.is_empty():
				continue
			_picks.append({"kind": "stack", "uid": _uid, "defId": str(_itemName), "quality": 1})
	return _picks


func FindUid(data, defId: String) -> String:
	for _raw in (data.Board() as Array):
		if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == defId:
			return str((_raw as Dictionary).get("uid", ""))
	return ""


func CountGeneratedStacks(data) -> int:
	var _total := 0
	for _raw in (data.Board() as Array):
		if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == "" 				and (_raw as Dictionary).get("equip") is Dictionary 				and bool(((_raw as Dictionary).get("equip") as Dictionary).get("generated", false)):
			_total += 1
	return _total


func FindGeneratedStack(data) -> Dictionary:
	for _raw in (data.Board() as Array):
		if not (_raw is Dictionary):
			continue
		var _stack: Dictionary = _raw
		if str(_stack.get("defId", "")) == "" and _stack.get("equip") is Dictionary 				and bool((_stack.get("equip") as Dictionary).get("generated", false)):
			return _stack
	return {}


func FindInstanceStack(data, defId: String) -> Dictionary:
	for _raw in (data.Board() as Array):
		if not (_raw is Dictionary):
			continue
		var _stack: Dictionary = _raw
		if str(_stack.get("defId", "")) == defId and _stack.get("equip") is Dictionary:
			return _stack
	return {}


func ResetSave() -> void:
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL  " + label)


func Finish() -> void:
	print("\n== 结果：%d 通过 / %d 失败 ==" % [passCount, fail])
	if not firstFail.is_empty():
		print("首个失败：" + firstFail)
	get_tree().quit(0 if fail == 0 else 1)
