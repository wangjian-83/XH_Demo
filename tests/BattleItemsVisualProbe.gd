extends Node

## 视觉探针：真实存档开战斗 → 点「使用物品」→ 截图看面板内容。

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	Kernel.Saves.SlotId = "battleItemsVisualProbe"
	Kernel.Saves.Backend = null
	Kernel.Saves.offline = true
	Kernel.Saves.hydrated = true
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.Dirty = false
	Check(await Kernel.Boot(), "Kernel.boot")
	var _text := FileAccess.get_file_as_string("res://Temp/real_save_dev.json")
	var _parsed: Variant = JSON.parse_string(_text)
	Check(_parsed is Dictionary, "真实存档可解析")
	if _parsed is Dictionary:
		Kernel.Saves.Data = _parsed
	var _data = Kernel.GetService("data")
	for _id in ["雷符", "风符", "毒雾符"]:
		_data.AddItem(_id, 2)
	var _battle: BattleService = Kernel.GetService("battle")
	var _built: Dictionary = _battle.call("CreateBattleRuntime", {
		"title": "视觉探针战斗",
		"party": [{"uid": "b1", "name": "蓝方", "side": "blue", "level": 1,
			"atk": 40.0, "maxHp": 400.0, "hp": 400.0, "def": 0.0,
			"speed": 30.0, "crit": 0.0, "critDamage": 1.5, "dodge": 0.0,
			"move": 9, "skills": [], "statuses": {}, "cooldowns": {}}],
		"enemies": ["白泽"],
		"level": 1,
		"seed": 7,
	}, false)
	Check(bool(_built.get("ok", false)), "真实战斗服务建池成功")
	if not bool(_built.get("ok", false)):
		Finish()
		return
	var _runtime = _built.get("runtime")
	_battle.Runtime = _runtime
	_battle.request = {"title": "视觉探针战斗"}
	_battle.active = true
	var _view = UIMgr.Instance.OpenScreen(&"battle", {"service": _battle})
	Check(_view != null, "战斗界面打开")
	if _view == null:
		Finish()
		return
	for _i in range(30):
		await get_tree().process_frame
	Check(not _view.get("busy"), "轮到我方行动")
	_view.call("OnItemButtonPressed")
	for _i in range(10):
		await get_tree().process_frame
	Check(UIMgr.Instance.IsViewOpen(&"battleItems"), "物品面板已打开")
	var _panel = get_tree().root.find_child("BattleItemPanel", true, false)
	if _panel != null:
		print("  面板 item_count = ", _panel.call("ItemCount"))
		for _child in _panel.get("list").get_children():
			if _child is Button:
				var _labels: Array = _child.find_children("*", "Label", true, false)
				var _texts: Array = []
				for _l in _labels:
					_texts.append((_l as Label)._text)
				print("  行: ", _texts)
				print("    行尺寸=", _child.size, " 可见=", _child.is_visible_in_tree())
			elif _child is Label:
				print("  文案: ", (_child as Label)._text)
		# 面板整体可视图
		print("  面板 size=", _panel.size, " 可见=", _panel.is_visible_in_tree())
		print("  Board 子节点=", _panel.get("board").get_child_count())
	await get_tree().process_frame
	await get_tree().process_frame
	var _image: Image = get_viewport().get_texture().get_image()
	_image.save_png("user://battleItemsVisualProbe.png")
	print("  screenshot -> user://battle_items_visual_probe.png ", _image.get_size())
	if _panel != null:
		_panel.call("SelectCategory", "battle")
		await get_tree().process_frame
		await get_tree().process_frame
		print("  战斗道具页 item_count = ", _panel.call("ItemCount"))
		for _child in _panel.get("list").get_children():
			if _child is Button:
				var _labels2: Array = _child.find_children("*", "Label", true, false)
				var _texts2: Array = []
				for _l in _labels2:
					_texts2.append((_l as Label)._text)
				print("  行: ", _texts2)
		var _scroll := _panel.get("list").get_parent() as ScrollContainer
		if _scroll != null:
			_scroll.scroll_vertical = 100000
			await get_tree().process_frame
			await get_tree().process_frame
		_image = get_viewport().get_texture().get_image()
		_image.save_png("user://battleItemsVisualProbeBattleTab.png")
		print("  screenshot -> user://battle_items_visual_probe_battle_tab.png ", _image.get_size())
	Finish()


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
