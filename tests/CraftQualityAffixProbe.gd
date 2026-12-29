extends Node

## 合成品质/词条定型探针：
##  1) 词条条数按品质：白 0，绿/蓝 2，紫/橙 3，红 4，金 5；
##  2) 实例创建时从词条池一次抽定（配方池可覆盖物品定义池），穿脱不再重抽；
##  3) 合成门成功率 = 品质点数 vs 阈值：命中 100%，不足线性升，超额快速衰减；
##  4) 制作产出的装备直接进实例库（不落背包堆叠），穿戴只绑定不重roll。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/CraftQualityAffixProbe.tscn

const META_LOGIC := preload("res://Assets/Scripts/Meta/MetaLogic.gd")
const RULES := preload("res://Assets/Scripts/Craft/CraftRules.gd")
const LANDING_BAG := preload("res://Assets/Scripts/Craft/LandingBag.gd")

const POOL := ["锋锐", "会心", "轻身", "坚韧", "护体", "缥缈", "荆棘"]

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return
	var _data = Kernel.GetService("data")
	var _meta = Kernel.GetService("meta")
	if _data == null or _meta == null:
		Check(false, "data/meta 服务存在")
		Finish()
		return
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	ProbeAffixCount()
	ProbeAffixRollAndWear(_meta)
	ProbeSuccessCurve(_data)
	await ProbeComponents(_data)
	await ProbeLandingEquipment(_data, _meta)
	await ProbePanelComponents(_data)
	Finish()


func ProbeAffixCount() -> void:
	var _expect := {1: 0, 2: 2, 3: 2, 4: 3, 5: 3, 6: 4, 7: 5}
	for _quality in _expect.keys():
		var _got := META_LOGIC.AffixCountForQuality(int(_quality))
		Check(_got == int(_expect[_quality]), "词条条数 品质%d=%d（实测 %d）" % [_quality, _expect[_quality], _got])


func ProbeAffixRollAndWear(meta) -> void:
	# 品质 3：抽 2 条，互不重复且都来自池子
	var _rng := RandomNumberGenerator.new()
	_rng.seed = 20261201
	var _def3 := StubDef(3)
	var _inst3: Dictionary = META_LOGIC.MakeEquipment(_def3, StubGrant(), "probeQ3", _rng)
	var _affixes3: Array = _inst3.get("affixes", [])
	Check(_affixes3.size() == 2, "品质3实例抽 2 条词条（实测 %d）" % _affixes3.size())
	Check(Distinct(_affixes3) and AllInPool(_affixes3), "品质3词条互不重复且来自池子")

	# 品质 7：抽 5 条
	var _def7 := StubDef(7)
	var _inst7: Dictionary = META_LOGIC.MakeEquipment(_def7, StubGrant(), "probeQ7", _rng)
	var _affixes7: Array = _inst7.get("affixes", [])
	Check(_affixes7.size() == 5, "品质7实例抽 5 条词条（实测 %d）" % _affixes7.size())
	Check(Distinct(_affixes7) and AllInPool(_affixes7), "品质7词条互不重复且来自池子")

	# 白装：0 条
	var _def1 := StubDef(1)
	var _inst1: Dictionary = META_LOGIC.MakeEquipment(_def1, StubGrant(), "probeQ1", _rng)
	Check((_inst1.get("affixes", []) as Array).is_empty(), "白装不带词条")

	# 配方池覆盖：物品定义没池子，用配方池也能抽
	var _defNoPool := StubDef(5)
	var _instOverride: Dictionary = META_LOGIC.MakeEquipment(_defNoPool, {"slot": "weapon", "affixPool": []},
		"probeOverride", _rng, ["锋锐", "会心", "轻身"])
	Check((_instOverride.get("affixes", []) as Array).size() == 3, "品质5 + 配方池：抽 3 条")
	Check(Distinct(_instOverride.get("affixes", [])), "配方池词条互不重复")

	# 穿脱不重抽：实例塞进装备库后 equip_equipment，词条原样
	var _root: Dictionary = meta.Meta()
	_root["equipment"]["probeWearEq"] = _inst7
	var _wear: Dictionary = meta.EquipEquipment("剑客", "probeWearEq")
	Check(bool(_wear.get("ok", false)), "高品质实例可以穿上")
	var _worn: Dictionary = meta.EquipmentInstance("probeWearEq")
	Check((_worn.get("affixes", []) as Array) == _affixes7, "穿上后词条原样，不重抽")
	meta.Unequip("剑客", "weapon")
	var _again: Dictionary = meta.EquipmentInstance("probeWearEq")
	Check((_again.get("affixes", []) as Array) == _affixes7, "卸下后词条仍原样")


func ProbeSuccessCurve(data) -> void:
	var _recipe := {"materials": {"铁矿石": 4}}  # 品质 1×4 = 4 点
	Check(int(RULES.QualityPoints(data, _recipe)) == 4, "品质点数按 品质×数量 累加")
	var _cases := [
		[4, 1.0, "点数=阈值 100%"],
		[5, 0.05 + 0.95 * 0.8, "点数 4/阈值 5 线性 81%"],
		[3, 0.65, "超 1 点衰减到 65%"],
		[2, 0.30, "超 2 点衰减到 30%"],
		[1, 0.0, "超 3 点衰减到 0"],
	]
	for _item in _cases:
		var _row: Array = _item
		var _probe := _recipe.duplicate(true)
		_probe["qualityThreshold"] = int(_row[0])
		var _chance := RULES.SynthSuccessChance(data, _probe)
		Check(is_equal_approx(_chance, float(_row[1])),
			"%s（实测 %.2f）" % [str(_row[2]), _chance])
	# 未配阈值：退回 fixed success_chance
	var _legacy := {"materials": {"铁矿石": 4}, "successChance": 0.42}
	Check(is_equal_approx(RULES.SynthSuccessChance(data, _legacy), 0.42), "未配阈值退回固定成功率")


func ProbeComponents(data) -> void:
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	data = Kernel.GetService("data")
	var _meta = Kernel.GetService("meta")
	data.AddItem("铁矿石", 2)
	data.AddItem("治疗药水", 1)
	data.AddItem("青锋剑", 1)
	data.AddItem("青锋剑粗胚", 1)
	data.AddItem("铁盔", 1)
	data.LearnRecipe("bpSword")
	var _recipe := {
		"tag": "probeComponents", "door": "synth",
		"output": {"治疗药水": 1},
		"components": [
			{"match": {"mergeKey": "matIron"}, "threshold": 1},
			{"match": {"category": "equipment", "slot": "weapon", "final": true}, "threshold": 1},
		],
		"blueprint": "bpSword", "durationSeconds": 0.1, "workbench": "none", "landing": "bag",
	}
	var _ironUid := FindUid(data, "铁矿石")
	var _swordUid := FindUid(data, "青锋剑")
	var _helmetUid := FindUid(data, "铁盔")
	var _potionUid := FindUid(data, "治疗药水")
	var _picks := [
		{"kind": "stack", "uid": _ironUid, "defId": "铁矿石", "quality": 1},
		{"kind": "stack", "uid": _swordUid, "defId": "青锋剑", "quality": 1},
	]
	var _analysis: Dictionary = RULES.AnalyzeCube(data, _recipe, _picks)
	Check(bool(_analysis.get("ok", false)), "合成：两格类型齐，全部命中")
	Check(is_equal_approx(float(_analysis.get("chance", 0.0)), 1.0),
		"合成：两格各 100%%，相加封顶 100%%（实测 %.2f）" % float(_analysis.get("chance", 0.0)))
	Check(str(RULES.AnalyzeCube(data, _recipe, [_picks[0]]).get("error", "")) == "slotEmpty",
		"合成：缺一个类型不能做")
	var _wrong := _picks.duplicate(true)
	_wrong[1] = {"kind": "stack", "uid": _helmetUid, "defId": "铁盔", "quality": 1}
	Check(str(RULES.AnalyzeCube(data, _recipe, _wrong).get("error", "")) == "itemTypeUnexpected",
		"合成：不属于图纸类型的物品被拦下")
	var _extra := _picks.duplicate(true)
	_extra[1] = {"kind": "stack", "uid": _potionUid, "defId": "治疗药水", "quality": 1}
	Check(str(RULES.AnalyzeCube(data, _recipe, _extra).get("error", "")) == "itemTypeUnexpected",
		"合成：药水不在图纸类型里也被拦下")
	var _multi := [
		{"kind": "stack", "uid": _ironUid, "defId": "铁矿石", "quality": 1},
		{"kind": "stack", "uid": _ironUid, "defId": "铁矿石", "quality": 1},
		{"kind": "stack", "uid": _swordUid, "defId": "青锋剑", "quality": 1},
	]
	var _multiAnalysis: Dictionary = RULES.AnalyzeCube(data, _recipe, _multi)
	Check(bool(_multiAnalysis.get("ok", false)) and is_equal_approx(float(_multiAnalysis.get("chance", 0.0)), 1.0),
		"合成：同一类型放多件照样算，总和封顶 100%%（实测 %.2f）" % float(_multiAnalysis.get("chance", 0.0)))
	Check(int((_multiAnalysis.get("points", []) as Array)[0]) == 2, "合成：同类型多件按品质累加")
	var _result: Dictionary = await LANDING_BAG.new().Run(data, _recipe, [], {"synthPicks": _picks})
	Check(bool(_result.get("ok", false)), "合成：总成功率 100% 必成")
	Check(int(data.CountItem("铁矿石")) == 1 and int(data.CountItem("青锋剑")) == 0, "合成：只扣放进去的两件")
	Check(int(data.CountItem("青锋剑粗胚")) == 1 and int(data.CountItem("铁盔")) == 1, "合成：没放进盒子的物品不动")
	Check(int(data.CountItem("治疗药水")) == 2, "合成：产出照常进背包")

	# 未穿戴的装备实例也能当材料
	var _rng := RandomNumberGenerator.new()
	_rng.seed = 7
	var _realDef: Dictionary = (data.Item("青锋剑") as Dictionary).duplicate(true)
	_realDef["quality"] = 3
	var _stub := META_LOGIC.MakeEquipment(_realDef, StubGrant(), "probeSlotInst", _rng)
	(_meta.Meta().get("equipment", {}) as Dictionary)["probeSlotInst"] = _stub
	var _instanceRecipe := _recipe.duplicate(true)
	_instanceRecipe["tag"] = "probeComponentsInstance"
	var _instancePicks := [
		{"kind": "stack", "uid": FindUid(data, "铁矿石"), "defId": "铁矿石", "quality": 1},
		{"kind": "instance", "uid": "probeSlotInst", "defId": _stub.get("defId", "probeBlade"), "quality": 3},
	]
	var _instanceResult: Dictionary = await LANDING_BAG.new().Run(data, _instanceRecipe, [], {"synthPicks": _instancePicks})
	Check(bool(_instanceResult.get("ok", false)), "合成：装备实例可以当材料")
	Check(_meta.EquipmentInstance("probeSlotInst").is_empty(), "合成：装备实例材料被吞掉")


func FindUid(data, defId: String) -> String:
	for _raw in (data.Board() as Array):
		if _raw is Dictionary and str((_raw as Dictionary).get("defId", "")) == defId:
			return str((_raw as Dictionary).get("uid", ""))
	return ""


func ProbeLandingEquipment(data, meta) -> void:
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	data = Kernel.GetService("data")
	data.AddItem("铁矿石", 8)
	data.LearnRecipe("bpSword")
	var _recipe := {
		"tag": "probeSynthEq", "door": "synth",
		"output": {"青锋剑": 2}, "materials": {"铁矿石": 4},
		"blueprint": "bpSword", "durationSeconds": 0.1,
		"workbench": "none", "landing": "bag",
		"qualityThreshold": 4, "qualityBustPenalty": 0.35,
	}
	var _beforeEquipment := (meta.Meta().get("equipment", {}) as Dictionary).size()
	var _beforeStacks := (data.Board() as Array).size()
	var _result: Dictionary = await LANDING_BAG.new().Run(data, _recipe, [])
	Check(bool(_result.get("ok", false)), "合成装备：制作成功（点数=阈值必成）")
	Check(int(data.CountItem("青锋剑")) == 2, "合成装备进背包（×2）")
	Check((data.Board() as Array).size() == _beforeStacks + 2, "两件装备各占一格，不堆叠")
	var _equipment: Dictionary = meta.Meta().get("equipment", {}) as Dictionary
	Check(_equipment.size() == _beforeEquipment, "制作时只写背包物品，不预先写穿戴库")
	var _stack: Dictionary = {}
	for _raw in (data.Board() as Array):
		if str((_raw as Dictionary).get("defId", "")) == "青锋剑":
			_stack = _raw
			break
	Check(not _stack.is_empty(), "背包里能找到青锋剑格子")
	if _stack.is_empty():
		return
	var _payload: Dictionary = _stack.get("equip", {}) if _stack.get("equip") is Dictionary else {}
	Check(not _payload.is_empty(), "背包格子带装备实例数据")
	Check(int(_payload.get("quality", 0)) == 1 and (_payload.get("affixes", []) as Array).is_empty(),
		"白装实例 0 词条，词条随物品写入")
	var _worn: Dictionary = await meta.EquipFromStack("剑客", str(_stack.get("uid", "")))
	Check(bool(_worn.get("ok", false)), "背包物品能直接穿上")
	Check(int(data.CountItem("青锋剑")) == 1, "穿上后背包少一件")
	var _instance: Dictionary = meta.EquipmentInstance(str(_payload.get("uid", "")))
	Check(not _instance.is_empty()
		and (_instance.get("affixes", []) as Array) == (_payload.get("affixes", []) as Array),
		"穿的是物品里那份实例，不重抽")
	meta.Unequip("剑客", "weapon")
	var _after: Dictionary = meta.EquipmentInstance(str(_payload.get("uid", "")))
	Check((_after.get("affixes", []) as Array) == (_payload.get("affixes", []) as Array),
		"卸下后词条仍原样")
	var _stacksBeforeAdd := (data.Board() as Array).size()
	data.AddItem("青锋剑", 1)
	Check((data.Board() as Array).size() == _stacksBeforeAdd + 1, "普通同名装备不并进独特物品格")


func ProbePanelComponents(data) -> void:
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	data = Kernel.GetService("data")
	data.LearnRecipe("bpSword")
	data.AddItem("铁矿石", 1)
	data.AddItem("青锋剑", 1)
	var _recipe := {
		"tag": "probePanelComponents", "door": "synth", "name": "合成盒面板验收",
		"output": {"治疗药水": 1},
		"components": [
			{"match": {"mergeKey": "matIron"}, "threshold": 1},
			{"match": {"category": "equipment", "slot": "weapon", "final": true}, "threshold": 1},
		],
		"blueprint": "bpSword", "durationSeconds": 0.1, "workbench": "none", "landing": "bag",
	}
	# 合成配方是隐匿的：塞进合成表让系统自己按投放内容去匹配（探针专用注入）。
	var _rows: Variant = data.Table("synthRecipes")
	Check(_rows is Array, "合成：合成表可注入")
	if not (_rows is Array):
		return
	(_rows as Array).append(_recipe)
	var _ui = Kernel.GetService("ui")
	var _craft = _ui.OpenPopup(&"craft", {"door": "synth"})
	Check(_craft != null, "合成：合成页能打开")
	if _craft == null:
		return
	await get_tree().process_frame
	var _listScroll: Control = _craft.get("listScroll")
	Check(_listScroll != null and not _listScroll.visible, "合成：合成页不显示配方列表（配方隐匿）")
	var _nameLabel: Label = _craft.get("detailName")
	Check(_nameLabel != null and _nameLabel.text == "熔炉", "合成：详情标题叫熔炉")
	var _grid: Node = _craft.get("cubeGrid")
	Check(_grid != null and _grid.get_child_count() == 25, "合成：5×5 共 25 格")
	var _bpBtn: Button = _craft.get("blueprintBtn")
	Check(_bpBtn != null and _bpBtn.visible and _bpBtn.text == "图纸", "合成：右上角有图纸按钮")
	_bpBtn.button_pressed = true
	_bpBtn.pressed.emit()
	await get_tree().process_frame
	var _bpScroll: ScrollContainer = _craft.get("blueprintScroll")
	Check(_bpScroll != null and _bpScroll.visible, "图纸：点开后右侧出现图纸框")
	var _bpBox: VBoxContainer = _craft.get("blueprintBox")
	Check(_bpBox != null and _bpBox.get_child_count() >= 1, "图纸：框里列出已学会的图纸")
	if _bpBox != null and _bpBox.get_child_count() >= 1 and _bpBox.get_child(0) is Button:
		(_bpBox.get_child(0) as Button).pressed.emit()
		await get_tree().process_frame
		var _bpDesc: Label = _craft.get("descLabel")
		Check(_bpDesc != null and _bpDesc.text.contains("【图纸】"),
			"图纸：点击图纸显示详细描述（实测 %s）" % (_bpDesc.text if _bpDesc != null else ""))
	_bpBtn.button_pressed = false
	_bpBtn.pressed.emit()
	await get_tree().process_frame
	var _button: Button = _craft.get("craftButton")
	Check(_button != null and not _button.disabled, "合成：没放东西按钮也能点（D2 式）")
	var _board: Panel = _craft.get("board")
	Check(_button != null and _board != null 		and _button.global_position.y + _button.size.y <= _board.global_position.y + _board.size.y + 0.5,
		"合成：按钮在面板范围内（按钮底 %.1f / 面板底 %.1f）" % [
			_button.global_position.y + _button.size.y if _button != null else -1.0,
			_board.global_position.y + _board.size.y if _board != null else -1.0])
	_craft.call("StartCraft")
	await get_tree().process_frame
	Check(not bool(_craft.get("crafting")), "合成：条件不满足时点击什么都不发生")
	Check(int(data.CountItem("铁矿石")) == 1 and int(data.CountItem("青锋剑")) == 1,
		"合成：静默点击不扣料")

	var _ironUid := FindUid(data, "铁矿石")
	var _swordUid := FindUid(data, "青锋剑")
	_craft.call("CubeDrop", Vector2.ZERO, {"kind": "stack", "uid": _ironUid, "defId": "铁矿石"})
	Check(int(data.CountItem("铁矿石")) == 0, "合成：拖入后物品离开背包")
	Check(str((_craft.get("detailName") as Label).text) == "熔炉",
		"合成：拖入后仍停留在熔炉页（实测 %s）" % str((_craft.get("detailName") as Label).text))
	Check((_craft.get("cubeGrid") as Node) != null, "合成：拖入后格子还在")
	await get_tree().process_frame
	var _cells: Array = (_craft.get("cubeGrid") as GridContainer).get_children()
	var _firstSize := (_cells[0] as Control).size if not _cells.is_empty() else Vector2.ZERO
	var _equalSizes := not _cells.is_empty()
	for _cell in _cells:
		if (_cell as Control).size != _firstSize:
			_equalSizes = false
			break
	Check(_equalSizes, "合成：放入物品后格子大小一致（实测 %s）" % str(_firstSize))
	_craft.call("OnCubeCellPressed", 0)
	var _itemDesc: Label = _craft.get("descLabel")
	Check(_itemDesc != null and _itemDesc.text.contains("铁矿石"),
		"合成：点物品显示详细描述（实测 %s）" % (_itemDesc.text if _itemDesc != null else ""))
	var _charView = null
	for _entry in (_ui.get("stack") as Array):
		if _entry is Dictionary and str((_entry as Dictionary).get("id", "")) == "character":
			_charView = (_entry as Dictionary).get("view")
			break
	Check(_charView != null, "合成：右侧角色面板在")
	if _charView != null:
		_charView.call("BagDrop", Vector2.ZERO,
			{"kind": "cubeUnit", "cubeIndex": 0, "craftView": _craft}, 0)
	Check(int(data.CountItem("铁矿石")) == 1, "合成：拖回背包的单件已放回")
	# 清空：放两件后点清空，全部还回
	_ironUid = FindUid(data, "铁矿石")
	_craft.call("CubeDrop", Vector2.ZERO, {"kind": "stack", "uid": _ironUid, "defId": "铁矿石"})
	_craft.call("CubeDrop", Vector2.ZERO, {"kind": "stack", "uid": _swordUid, "defId": "青锋剑"})
	var _clearBtn: Button = _craft.get("clearCubeBtn")
	Check(_clearBtn != null and _clearBtn.text == "清空", "合成：有清空按钮")
	Check(_clearBtn != null and _button != null and _clearBtn.get_parent() == _button.get_parent(),
		"合成：清空与合成按钮并排（同一底栏）")
	_craft.call("ClearCubeAll")
	Check(int(data.CountItem("铁矿石")) == 1 and int(data.CountItem("青锋剑")) == 1,
		"合成：清空把盒子里的物品全部还回")
	_swordUid = FindUid(data, "青锋剑")
	# 离页自动退回
	_ironUid = FindUid(data, "铁矿石")
	_craft.call("CubeDrop", Vector2.ZERO, {"kind": "stack", "uid": _ironUid, "defId": "铁矿石"})
	_craft.call("SelectDoor", "forge")
	Check(int(data.CountItem("铁矿石")) == 1, "合成：离开合成页自动退回投入物")
	Check(not (_craft.get("clearCubeBtn") as Button).visible, "合成：离开合成页清空按钮隐藏")
	_craft.call("SelectDoor", "synth")
	await get_tree().process_frame
	_ironUid = FindUid(data, "铁矿石")
	_swordUid = FindUid(data, "青锋剑")
	_craft.call("CubeDrop", Vector2.ZERO, {"kind": "stack", "uid": _ironUid, "defId": "铁矿石"})
	_craft.call("CubeDrop", Vector2.ZERO, {"kind": "stack", "uid": _swordUid, "defId": "青锋剑"})
	_craft.call("StartCraft")
	await get_tree().create_timer(0.5).timeout
	Check(int(data.CountItem("铁矿石")) == 0 and int(data.CountItem("青锋剑")) == 0,
		"合成：成功后投入物被吃掉")
	Check(int(data.CountItem("治疗药水")) == 1, "合成：成功产出进背包")

	# 失败惩罚：同一张图纸改成爆点全扣 + 惩罚 50%%，两格各放 2 件 -> 总成功率 0，4 件删 2
	_recipe["qualityBustPenalty"] = 1.0
	_recipe["failPenalty"] = 0.5
	data.AddItem("铁矿石", 2)
	data.AddItem("青锋剑", 2)
	for _i in range(2):
		_craft.call("CubeDrop", Vector2.ZERO, {"kind": "stack", "uid": FindUid(data, "铁矿石"), "defId": "铁矿石"})
		_craft.call("CubeDrop", Vector2.ZERO, {"kind": "stack", "uid": FindUid(data, "青锋剑"), "defId": "青锋剑"})
	_craft.call("StartCraft")
	await get_tree().create_timer(0.55).timeout
	await get_tree().process_frame
	await get_tree().process_frame
	var _hint: Label = _craft.get("hint")
	Check(_hint != null and _hint.text.contains("合成失败") and _hint.text.contains("损失 2 件"),
		"合成：失败提示带损失件数（实测 %s）" % (_hint.text if _hint != null else ""))
	Check(int(data.CountItem("铁矿石")) + int(data.CountItem("青锋剑")) == 2,
		"合成：失败只随机删 50%%，其余退回（实测剩 %d 件）" % (
			int(data.CountItem("铁矿石")) + int(data.CountItem("青锋剑"))))
	Check((_craft.get("synthPicks") as Array).is_empty(), "合成：失败后盒子清空，可重新放入")
	_ui.CloseView(&"craft")
	await get_tree().process_frame

	# 断电恢复：面板开着时被切走/杀掉，暂存进存档的投入物下次打开面板退回背包
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	data.AddItem("铁矿石", 1)
	data.TakeItem("铁矿石", 1)
	Kernel.Saves.Data["craftCube"] = [
		{"kind": "stack", "defId": "铁矿石", "name": "铁矿石", "quality": 1},
	]
	var _craft2 = _ui.OpenPopup(&"craft", {"door": "synth"})
	await get_tree().process_frame
	Check(_craft2 != null and int(data.CountItem("铁矿石")) == 1,
		"合成：上次没收回去的投入物，打开面板自动回背包")
	Check((Kernel.Saves.Data.get("craftCube", []) as Array).is_empty(), "合成：恢复后清空存档暂存")
	_ui.CloseView(&"craft")
	await get_tree().process_frame


func StubDef(quality: int) -> Dictionary:
	return {
		"tag": "probeBlade",
		"name": "试验剑",
		"category": "equipment",
		"final": true,
		"quality": quality,
		"stats": {"atk": 10.0},
	}


func StubGrant() -> Dictionary:
	return {"type": "equipment", "slot": "weapon", "affixPool": POOL.duplicate()}


func Distinct(values: Array) -> bool:
	var _seen: Dictionary = {}
	for _value in values:
		var _key := str(_value)
		if _seen.has(_key):
			return false
		_seen[_key] = true
	return true


func AllInPool(values: Array) -> bool:
	for _value in values:
		if not POOL.has(str(_value)):
			return false
	return true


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
