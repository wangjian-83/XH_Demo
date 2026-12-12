extends Node

## B 面板物品交互探针：分离对话框、数量按钮、确定写回、拖拽同类合并、Shift 触发。

var passCount := 0
var fail := 0
var view: UIView = null


func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		get_tree().quit(1)
		return
	var _previous := str(Kernel.Saves.SlotId)
	Kernel.Saves.SlotId = "itemUiProbe"
	Kernel.Saves.LoadGame()
	var _data = Kernel.GetService("data")
	_data.AddItem("小血瓶", 5)
	_data.AddItem("剑客残片", 3)
	view = UIMgr.Instance.OpenPopup(&"character")
	if view == null:
		Check(false, "角色面板打开")
		Finish(_previous)
		return
	await get_tree().process_frame
	await get_tree().process_frame
	var _conIndex := FindStackIndex("小血瓶")
	Check(_conIndex >= 0, "背包里有药水")
	if _conIndex < 0:
		Finish(_previous)
		return
	var _conStack: Dictionary = (view.get("bagViewStacks") as Array)[_conIndex]
	var _uid := str(_conStack.get("uid", ""))
	var _total := int(_conStack.get("qty", 0))

	var _dialog: UIView = UIMgr.Instance.OpenPopup(&"splitItem", {
		"uid": _uid,
		"maxQty": _total - 1,
		"bag": 0,
		"onDone": Callable(view, "OnSplitDone"),
	}, false)
	await get_tree().process_frame
	Check(_dialog != null and UIMgr.Instance.IsViewOpen(&"splitItem"), "分离对话框打开")
	if _dialog != null:
		var _plus := _dialog.find_child("PlusButton", true, false) as Button
		var _qtyLabel := _dialog.find_child("QtyValue", true, false) as Label
		var _confirm := _dialog.find_child("ConfirmButton", true, false) as Button
		Check(_plus != null and _qtyLabel != null and _confirm != null, "对话框控件齐全")
		if _plus != null:
			_plus.emit_signal("pressed")
			await get_tree().process_frame
			Check(_qtyLabel != null and _qtyLabel.text == "2", "加号把数量改成 2")
		if _confirm != null:
			_confirm.emit_signal("pressed")
			await get_tree().process_frame
			await get_tree().process_frame
	var _potions := StacksOf(_data, "小血瓶")
	Check(_potions.size() == 2 and TotalQty(_potions) == 5, "确定后分离成两堆、总数不变")
	Check(not UIMgr.Instance.IsViewOpen(&"splitItem"), "确定后对话框关闭")

	# 再把分离出来的那堆拖回原堆：直接调用面板的落点处理，等价于真实拖拽的 drop。
	_potions = StacksOf(_data, "小血瓶")
	if _potions.size() == 2:
		var _a: Dictionary = _potions[0]
		var _b: Dictionary = _potions[1]
		var _fromIndex := FindStackIndex("小血瓶", str(_b.get("uid", "")))
		var _toIndex := FindStackIndex("小血瓶", str(_a.get("uid", "")))
		if _fromIndex >= 0 and _toIndex >= 0:
			view.set("bagDragSuppressUntil", 0)
			view.call("BagDrop", Vector2.ZERO, {
				"uid": str(_b.get("uid", "")),
				"defId": "小血瓶",
				"fromSlot": int(_b.get("slot", -1)),
			}, _toIndex)
			await get_tree().process_frame
	var _merged := StacksOf(_data, "小血瓶")
	Check(_merged.size() == 1 and int(_merged[0].get("qty", 0)) == 5, "拖到同类上合并回 1 堆 5")

	# 不同物品互换：拖到另一件物品上对调格子，选中框跟到落点。
	_data.AddItem("木材", 1)
	view.call("RefreshBag")
	await get_tree().process_frame
	var _potionIndex := FindStackIndex("小血瓶")
	var _woodIndex := FindStackIndex("木材")
	Check(_potionIndex >= 0 and _woodIndex >= 0, "有两件不同物品可互换")
	if _potionIndex >= 0 and _woodIndex >= 0:
		var _viewStacks: Array = view.get("bagViewStacks")
		var _potionStack: Dictionary = _viewStacks[_potionIndex]
		var _woodStack: Dictionary = _viewStacks[_woodIndex]
		var _potionSlot := int(_potionStack.get("slot", -1))
		var _woodSlot := int(_woodStack.get("slot", -1))
		view.set("bagDragSuppressUntil", 0)
		view.call("BagDrop", Vector2.ZERO, {
			"uid": str(_potionStack.get("uid", "")),
			"defId": "小血瓶",
			"fromSlot": _potionSlot,
		}, _woodIndex)
		await get_tree().process_frame
		Check(str(_data.StackAt(_potionSlot).get("defId", "")) == "木材", "原药水格换成木材")
		Check(str(_data.StackAt(_woodSlot).get("defId", "")) == "小血瓶", "原木材格换成药水")
		Check(int(view.get("bagSelectedSlot")) == _woodSlot, "落点格子成为选中格")
		var _targetCell := (view.get("bagCells") as Array)[_woodIndex] as Button
		var _sourceCell := (view.get("bagCells") as Array)[_potionIndex] as Button
		Check((_targetCell.get_node_or_null("Select") as Control).visible, "选中框跟到落点")
		Check(not (_sourceCell.get_node_or_null("Select") as Control).visible, "原位置不再高亮")

	# 整理背包：按分类与阶位排好并压实到最前面的格子。
	(_data.Board() as Array).clear()
	_data.AddItem("小血瓶", 1)
	_data.AddItem("木材", 1)
	_data.AddItem("铁盔", 1)
	_data.AddItem("剑客残片", 1)
	view.call("RefreshBag")
	await get_tree().process_frame
	var _sortButton := view.find_child("BagSort", true, false) as Button
	Check(_sortButton != null and _sortButton.get_index() == DataModelDefine.BAG_COUNT, "整理背包按钮在 8 后面")
	if _sortButton != null:
		_sortButton.emit_signal("pressed")
		await get_tree().process_frame
	var _sortedSlots: Array = _data.BagSlots(0)
	var _sortedIds: Array = []
	for _i in range(4):
		_sortedIds.append(str((_sortedSlots[_i] as Dictionary).get("defId", "")))
	Check(_sortedIds == ["剑客残片", "铁盔", "木材", "小血瓶"], "整理后前四格顺序正确（%s）" % str(_sortedIds))
	Check((_sortedSlots[4] as Dictionary).is_empty(), "整理后物品压实、没有空洞")
	Check(int(view.get("bagSelectedSlot")) == -1, "整理后清空选中")
	var _emptyCell := (view.get("bagCells") as Array)[5] as Button
	Check(_emptyCell.get_theme_stylebox("pressed") == _emptyCell.get_theme_stylebox("normal"), "空格子没有残留的按下金色描边")

	# Shift+左键：直接走面板的按下处理，验证 Shift 门槛会开分离框。
	_data.AddItem("小血瓶", 1)
	view.call("RefreshBag")
	await get_tree().process_frame
	view.set("bagDragSuppressUntil", 0)
	var _indexAfter := FindStackIndex("小血瓶")
	if _indexAfter >= 0:
		var _shift := InputEventKey.new()
		_shift.keycode = KEY_SHIFT
		_shift.physical_keycode = KEY_SHIFT
		_shift.pressed = true
		Input.parse_input_event(_shift)
		await get_tree().process_frame
		view.call("OnBagCellPressed", _indexAfter)
		await get_tree().process_frame
		Check(UIMgr.Instance.IsViewOpen(&"splitItem"), "Shift 点击打开分离框")
		_shift.pressed = false
		Input.parse_input_event(_shift)
		UIMgr.Instance.CloseTop()

	# 分离后手持跟鼠标、点格放置。
	var _holdUid := ""
	for _raw in _data.Board():
		if str((_raw as Dictionary).get("defId", "")) == "小血瓶" and int((_raw as Dictionary).get("qty", 0)) > 1:
			_holdUid = str((_raw as Dictionary).get("uid", ""))
			break
	if not _holdUid.is_empty():
		var _res: Dictionary = _data.SplitStack(_holdUid, 1, 0)
		view.call("OnSplitHold", _res)
		await get_tree().process_frame
		var _heldSlot := int(_res.get("slot", -1))
		Check(int(view.get("heldSlot")) == _heldSlot, "分离后进入手持模式")
		Check(view.get("heldPreview") != null, "手持预览生成")
		Check(((view.get("bagViewStacks") as Array)[_heldSlot] as Dictionary).is_empty(), "手持格在视图里显示为空")
		view.call("PlaceHeld", 8)
		await get_tree().process_frame
		Check(int(view.get("heldSlot")) == -1, "放置后退出持模式")
		Check(str(_data.StackAt(8).get("defId", "")) == "小血瓶", "分离份放进点击的格子")
	Finish(_previous)


func FindStackIndex(defId: String, uid := "") -> int:
	var _stacks: Array = view.get("bagViewStacks")
	for _i in range(_stacks.size()):
		var _stack: Variant = _stacks[_i]
		if not (_stack is Dictionary) or (_stack as Dictionary).is_empty():
			continue
		if str((_stack as Dictionary).get("defId", "")) != defId:
			continue
		if not uid.is_empty() and str((_stack as Dictionary).get("uid", "")) != uid:
			continue
		return _i
	return -1


func StacksOf(data, defId: String) -> Array:
	var _result: Array = []
	for _stack in data.Board():
		if str(_stack.get("defId", "")) == defId:
			_result.append(_stack)
	return _result


func TotalQty(stacks: Array) -> int:
	var _total := 0
	for _stack in stacks:
		_total += int(_stack.get("qty", 0))
	return _total


func Finish(previous: String) -> void:
	UIMgr.Instance.CloseAll()
	Kernel.Saves.SlotId = previous
	Kernel.Saves.LoadGame()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://saves/itemUiProbe.json"))
	print("[ITEM_UI_PROBE] checks=%d failed=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("[CHECK] OK  ", label)
	else:
		fail += 1
		print("[CHECK] FAIL ", label)
