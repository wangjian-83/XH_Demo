extends Node

const TACTICS_SCENE := preload("res://Assets/Resources/UI/Battle/TacticsView.tscn")

const MEDICINES := ["小血瓶", "四君子汤", "治疗药水"]

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	Kernel.Saves.SlotId = "battleItemPanelIntegrationProbe"
	Kernel.Saves.Backend = null
	Kernel.Saves.offline = true
	Kernel.Saves.hydrated = true
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	Check(await Kernel.Boot(), "Kernel.boot")
	var _data = Kernel.GetService("data")
	for _id in MEDICINES:
		var _def: Dictionary = _data.Item(_id)
		Check(not _def.is_empty() and str(_def.get("tag", "")).strip_edges().is_empty(),
			"真实物品表可按名称读取无 tag 药品：" + _id)
		Check(_data.AddItem(_id, 1).get("ok", false), "药品进入真实背包：" + _id)
		Check(_data.CountItem(_id) == 1, "真实背包统计药品数量：" + _id)
	var _battle: BattleService = Kernel.GetService("battle")
	var _built: Dictionary = _battle.call("CreateBattleRuntime", {
		"party": [Unit("b1", "蓝方")],
		"enemies": ["白泽"],
		"level": 1,
		"seed": 7,
	}, false)
	Check(bool(_built.get("ok", false)), "真实战斗服务成功建池")
	if not bool(_built.get("ok", false)):
		Finish()
		return
	var _runtime: GridBattle = _built.get("runtime")
	Check(_runtime.BattleItemsOf("blue").size() == 3, "真实战斗池包含三种药品")
	_runtime.Start()
	_runtime.CurrentUid = "b1"
	_battle.Runtime = _runtime
	_battle.request = {}
	_battle.active = true
	var _view = TACTICS_SCENE.instantiate()
	_view.set("service", _battle)
	_view.set("runtime", _runtime)
	_view.set("busy", false)
	_view.set("finished", false)
	_view.set("panelUnitUid", "b1")
	var _entries: Array = _view.call("BattleItemEntries")
	Check(_entries.size() == 3, "战斗侧栏生成三条真实药品数据")
	_view.call("OnItemButtonPressed")
	await get_tree().process_frame
	Check(UIMgr.Instance.IsViewOpen(&"battleItems"), "点击使用物品打开独立面板")
	var _panel = get_tree().root.find_child("BattleItemPanel", true, false)
	Check(_panel != null, "独立面板实例存在")
	if _panel != null:
		Check(_panel.call("ItemCount") == 3, "药品分类实际显示三种真实药品")
		var _names: Array = []
		for _row in _panel.get("list").get_children():
			if _row is Button:
				var _labels: Array = _row.find_children("*", "Label", true, false)
				if not _labels.is_empty():
					_names.append(str((_labels[0] as Label).text))
		Check(_names == ["小血瓶 ×1", "四君子汤 ×1", "治疗药水 ×1"],
			"面板显示真实药品名称与数量")
		_panel.call("SelectCategory", "battle")
		Check(_panel.call("ItemCount") == 1, "无战斗道具时显示空状态")
		UIMgr.Instance.CloseView(&"battleItems")
	await get_tree().process_frame
	for _id in ["青锋剑", "火攻灵符"]:
		Check(_data.AddItem(_id, 1).get("ok", false), "战斗道具进入真实背包：" + _id)
	var _armed: Dictionary = _battle.call("CreateBattleRuntime", {
		"party": [Unit("b1", "蓝方")],
		"enemies": ["白泽"],
		"level": 1,
		"seed": 7,
	}, false)
	Check(bool(_armed.get("ok", false)), "带战斗道具时真实战斗服务成功建池")
	if bool(_armed.get("ok", false)):
		_runtime = _armed.get("runtime")
		_runtime.Start()
		_runtime.CurrentUid = "b1"
		_view.set("runtime", _runtime)
		_view.call("OnItemButtonPressed")
		await get_tree().process_frame
		_panel = get_tree().root.find_child("BattleItemPanel", true, false)
		if _panel != null:
			_panel.call("SelectCategory", "battle")
			Check(_panel.call("ItemCount") == 2, "真实背包有武器和符文时战斗道具分类显示两条")
			var _battleNames: Array = []
			for _row in _panel.get("list").get_children():
				if _row is Button:
					var _labels: Array = _row.find_children("*", "Label", true, false)
					if not _labels.is_empty():
						_battleNames.append(str((_labels[0] as Label).text))
			Check(_battleNames == ["青锋剑 ×1", "火攻灵符 ×1"],
				"战斗道具分类显示真实武器和符文名称")
			UIMgr.Instance.CloseView(&"battleItems")
	await get_tree().process_frame
	await get_tree().process_frame
	var _emptyPool: Dictionary = _battle.call("CreateBattleRuntime", {
		"party": [Unit("b1", "蓝方")],
		"enemies": ["白泽"],
		"level": 1,
		"seed": 7,
	}, false)
	if bool(_emptyPool.get("ok", false)):
		_runtime = _emptyPool.get("runtime")
		_runtime.Start()
		_runtime.CurrentUid = "b1"
		var _sides: Dictionary = _runtime.get("sideItems")
		_sides["blue"] = {}
		_runtime.set("sideItems", _sides)
		_battle.Runtime = _runtime
		_view.set("runtime", _runtime)
		_view.call("OnItemButtonPressed")
		await get_tree().process_frame
		_panel = get_tree().root.find_child("BattleItemPanel", true, false)
		Check(_panel != null and _panel.call("ItemCount") == 3,
			"空战斗池打开面板时从当前背包恢复三种药品")
		Check(_runtime.BattleItemsOf("blue").size() == 5
			and _runtime.BattleItemsOf("blue").has("小血瓶")
			and _runtime.BattleItemsOf("blue").has("四君子汤")
			and _runtime.BattleItemsOf("blue").has("治疗药水"),
			"恢复后战斗核道具池包含三种药品与两件战斗道具")
		var _healed: Array = _runtime.UseItem("小血瓶", "b1")
		Check(not _healed.is_empty() and int(_runtime.BattleItemsOf("blue").get("小血瓶", 0)) == 0,
			"恢复后的药品可真实使用并消耗")
		if _panel != null:
			UIMgr.Instance.CloseView(&"battleItems")
		await get_tree().process_frame
		await get_tree().process_frame
		_panel = null
	var _usedPool: Dictionary = _battle.call("CreateBattleRuntime", {
		"party": [Unit("b1", "蓝方")],
		"enemies": ["白泽"],
		"level": 1,
		"seed": 7,
	}, false)
	if bool(_usedPool.get("ok", false)):
		_runtime = _usedPool.get("runtime")
		_runtime.Start()
		_runtime.CurrentUid = "b1"
		var _sides: Dictionary = _runtime.get("sideItems")
		_sides["blue"] = {}
		_runtime.set("sideItems", _sides)
		_runtime.set("itemsUsed", {"小血瓶": 1})
		_battle.Runtime = _runtime
		_view.set("runtime", _runtime)
		_view.call("OnItemButtonPressed")
		await get_tree().process_frame
		_panel = get_tree().root.find_child("BattleItemPanel", true, false)
		Check(_panel != null and _panel.call("ItemCount") == 1,
			"本场已使用道具后空池不会重新补充")
		if _panel != null:
			UIMgr.Instance.CloseView(&"battleItems")
	_view.queue_free()
	Finish()


func Unit(uid: String, label: String) -> Dictionary:
	return {"uid": uid, "name": label, "side": "blue", "level": 1,
		"atk": 40.0, "maxHp": 400.0, "hp": 400.0, "def": 0.0,
		"speed": 30.0, "crit": 0.0, "critDamage": 1.5, "dodge": 0.0,
		"move": 9, "skills": [], "statuses": {}, "cooldowns": {}}


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
