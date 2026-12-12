extends Node

## 角色面板探针：场景能否加载、四块结构齐不齐、换包与换人有没有把显示刷对。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/CharacterProbe.tscn --quit-after 900

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	PrepareSave()
	var _ok: bool = await Kernel.Boot()
	Check(_ok, "Kernel.boot 返回 true")
	var _data = DataMgr.Instance
	Check(_data != null, "data 服务存在")
	var _seeded: Dictionary = _data.AddItem("73", 1)
	Check(bool(_seeded.get("ok", false)), "新装备行可入包")
	Kernel.Events.Dispatch(Topics.CHARACTER_OPEN_REQUESTED)
	Check(UIMgr.Instance.IsViewOpen(&"character"), "发一条消息能开角色面板")
	Kernel.Events.Dispatch(Topics.CHARACTER_OPEN_REQUESTED)
	Check(not UIMgr.Instance.IsViewOpen(&"character"), "再发一条就关掉，不叠第二层")
	Kernel.Events.Dispatch(Topics.CHARACTER_OPEN_REQUESTED)
	Kernel.Events.Dispatch(Topics.CHARACTER_OPEN_REQUESTED)
	Check(not UIMgr.Instance.CloseView(&"character"), "没开着时关不掉")
	var _view: Variant = UIMgr.Instance.OpenPopup(&"character")
	Check(_view != null, "角色面板能弹出")
	if _view == null:
		Finish()
		return
	await get_tree().process_frame
	await get_tree().process_frame
	await CheckCategoryAndHint(_view as Control)
	CheckStructure(_view as Control)
	CheckPlacement(_view as Control)
	await CheckBagSwitch(_view as Control)
	await CheckHeroSwitch(_view as Control)
	await CheckDrag(_view as Control)
	await CheckClose(_view as Control)
	Finish()


## 宽度、贴右、整块在屏内。
func CheckPlacement(view: Control) -> void:
	var _frame := view.find_child("Board", true, false) as Control
	if _frame == null:
		Check(false, "面板外框存在")
		return
	var _viewportSize := view.size
	Check(_viewportSize == Vector2(1280, 720), "宿主视口 1280x720（实测 %sx%s）" % [_viewportSize.x, _viewportSize.y])
	Check(_frame.size.x <= 520.0, "面板宽 %.0f，不超过 520" % _frame.size.x)
	Check(_frame.size.y <= _viewportSize.y, "面板高 %.0f，没超出屏高 %.0f" % [_frame.size.y, _viewportSize.y])
	Check(_frame.position.y >= 0.0, "顶部没被切掉 y=%.0f" % _frame.position.y)
	Check(_frame.position.y + _frame.size.y <= _viewportSize.y, "底部没被切掉 y=%.0f..%.0f" % [_frame.position.y, _frame.position.y + _frame.size.y])
	var _gap := _viewportSize.x - (_frame.position.x + _frame.size.x)
	Check(absf(_gap - 8.0) < 1.0, "右边缘贴住屏幕右边（缝隙 %.1f）" % _gap)
	for _stripName in ["DragTop", "DragBottom", "DragLeft", "DragRight"]:
		var _strip := view.find_child(_stripName, true, false) as Control
		Check(_strip != null and _strip.gui_input.get_connections().size() == 1, "%s 已接拖拽" % _stripName)


func PrepareSave() -> void:
	var _path := "user://saves/charProbeSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "charProbeSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()


func CheckStructure(view: Control) -> void:
	var _doll := view.find_child("DollGrid", true, false) as Control
	Check(_doll != null, "纸娃娃格子区存在")
	if _doll != null:
		var _slots := 0
		for _child in _doll.get_children():
			if str(_child.name).begins_with("Slot_"):
				_slots += 1
		Check(_slots == 14, "纸娃娃 14 个穿戴格（实测 %d）" % _slots)
	var _grid := view.find_child("BagGrid", true, false) as Control
	Check(_grid != null, "背包格子区存在")
	if _grid != null:
		var _cells := 0
		for _child in _grid.get_children():
			if _child is Button and _child.visible:
				_cells += 1
		Check(_cells == DataModelDefine.BAG_SIZE, "当前包摆了 %d 格（应为 %d）" % [_cells, DataModelDefine.BAG_SIZE])
	var _tabs := view.find_child("BagTabs", true, false) as Control
	var _tabCount := 0
	if _tabs != null:
		for _child in _tabs.get_children():
			if str(_child.name).begins_with("Tab"):
				_tabCount += 1
	Check(_tabs != null and _tabCount == DataModelDefine.BAG_COUNT, "8 个背包标签（实测 %d）" % _tabCount)
	var _sortButton := view.find_child("BagSort", true, false) as Button
	Check(_sortButton != null and _sortButton.text == "整理背包", "8 号标签后面有整理背包按钮")
	var _attr := view.find_child("AttrList", true, false) as Control
	Check(_attr != null, "属性栏存在")
	if _attr != null:
		var _rows := 0
		for _child in _attr.get_children():
			if _child is Label and _child.visible:
				_rows += 1
		Check(_rows == 10, "属性 10 行（实测 %d）" % _rows)
		Check(not HasText(_attr, "属性栏"), "属性栏三个字没有上屏")
	var _heroes := view.find_child("HeroList", true, false) as Control
	Check(_heroes != null, "头像栏存在")
	if _heroes != null:
		var _rows := 0
		for _child in _heroes.get_children():
			if _child is Button and _child.visible:
				_rows += 1
		Check(_rows == MetaMgr.Instance.OwnedHeroIds().size(), "头像 %d 个，与已拥有角色一致" % _rows)
	var _gold := view.find_child("GoldLabel", true, false) as Label
	Check(_gold != null and _gold.text == str(DataMgr.Instance.GetCurrency("gold")), "金币显示 %s（存档 %d）" % [_gold.text if _gold != null else "-", DataMgr.Instance.GetCurrency("gold")])


func CheckCategoryAndHint(view: Control) -> void:
	var _categories := view.find_child("CategoryList", true, false) as Control
	Check(_categories != null, "背包分类栏存在")
	if _categories != null:
		var _banned := 0
		var _hasManual := false
		for _child in _categories.get_children():
			if _child is Button and _child.visible:
				if str(_child.text) == "秘籍":
					_hasManual = true
				if str(_child.text) == "技能" or str(_child.text) == "天赋" or str(_child.text) == "心法":
					_banned += 1
		Check(_banned == 0, "分类栏已去掉技能、天赋和旧称心法")
		Check(_hasManual, "分类栏显示秘籍")
	var _scroll := view.find_child("HintScroll", true, false) as ScrollContainer
	var _hint := view.find_child("Hint", true, false) as Label
	Check(_scroll != null and _hint != null and _hint.get_parent() == _scroll,
		"详情描述使用原生 ScrollContainer")
	if _scroll == null or _hint == null:
		return
	var _frame := view.find_child("Board", true, false) as Control
	var _heightBefore := _frame.size.y if _frame != null else 0.0
	var _scrollMinimumBefore := _scroll.get_combined_minimum_size().y
	var _longDesc := ""
	for _i in range(40):
		_longDesc += "第 %d 行很长很长的物品说明，超过显示范围后应该滚动，而不是把整个背包面板撑大。\n" % _i
	view.call("ShowItemDetail", {"name": "长描述测试", "category": "material", "desc": _longDesc}, 1)
	await get_tree().process_frame
	var _heightAfter := _frame.size.y if _frame != null else 0.0
	Check(is_equal_approx(_heightAfter, _heightBefore),
		"长描述不撑高面板（%.0f → %.0f）" % [_heightBefore, _heightAfter])
	Check(is_equal_approx(_scroll.get_combined_minimum_size().y, _scrollMinimumBefore),
		"长描述不抬高滚动区最小高度（%.0f → %.0f）" % [_scrollMinimumBefore, _scroll.get_combined_minimum_size().y])
	var _bar := _scroll.get_v_scroll_bar()
	Check(_bar.max_value > _bar.page,
		"超出显示范围时出现纵向滚动条（max=%.1f page=%.1f scroll=%s label=%s min=%s）" % [
			_bar.max_value, _bar.page, str(_scroll.size), str(_hint.size), str(_hint.get_combined_minimum_size())])
	Check(_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER,
		"滚动条不显示，但内容仍可滚动")


func CheckBagSwitch(view: Control) -> void:
	var _grid := view.find_child("BagGrid", true, false) as Control
	var _tabs := view.find_child("BagTabs", true, false) as Control
	if _grid == null or _tabs == null:
		Check(false, "换包检查缺节点")
		return
	var _filled := FilledCells(_grid)
	Check(_filled > 0, "1 号包里有东西（%d 格）" % _filled)
	(_tabs.get_child(4) as Button).emit_signal("pressed")
	AwaitFrames(2)
	var _second := FilledCells(_grid)
	Check(_second == 0, "切到 5 号包后是空的（实测 %d 格有东西）" % _second)
	Check((_tabs.get_child(4) as Button).button_pressed, "5 号标签按下")
	Check(not (_tabs.get_child(0) as Button).button_pressed, "1 号标签已弹起")
	(_tabs.get_child(0) as Button).emit_signal("pressed")
	AwaitFrames(2)
	Check(FilledCells(_grid) == _filled, "切回 1 号包内容复原")


func CheckHeroSwitch(view: Control) -> void:
	var _heroes := view.find_child("HeroList", true, false) as Control
	var _nameLabel := view.find_child("HeroName", true, false) as Label
	if _heroes == null or _nameLabel == null:
		Check(false, "换人检查缺节点")
		return
	var _buttons: Array = []
	for _child in _heroes.get_children():
		if _child is Button and _child.visible:
			_buttons.append(_child)
	if _buttons.size() < 2:
		Check(false, "头像不足两个，没法验证换人")
		return
	var _before := _nameLabel.text
	(_buttons[1] as Button).emit_signal("pressed")
	AwaitFrames(2)
	Check(_nameLabel.text != _before, "点第二个头像后名字变了（%s → %s）" % [_before, _nameLabel.text])
	Check((_buttons[1] as Button).button_pressed, "第二个头像按下")
	Check(not (_buttons[0] as Button).button_pressed, "第一个头像已弹起")


## 拖顶边把面板往左挪，位置要跟着走。
func CheckDrag(view: Control) -> void:
	var _frame := view.find_child("Board", true, false) as Control
	var _strip := view.find_child("DragTop", true, false) as Control
	if _frame == null or _strip == null:
		Check(false, "拖拽检查缺节点")
		return
	var _before := _frame.position
	var _handler: Callable = (_strip.gui_input.get_connections()[0] as Dictionary).get("callable", Callable())
	if not _handler.is_valid():
		Check(false, "顶边拖拽回调可调用")
		return
	var _press := InputEventMouseButton.new()
	_press.button_index = MOUSE_BUTTON_LEFT
	_press.button_mask = MOUSE_BUTTON_MASK_LEFT
	_press.pressed = true
	_press.position = Vector2(900, 120)
	_press.global_position = _press.position
	_handler.call(_press)
	var _move := InputEventMouseMotion.new()
	_move.button_mask = MOUSE_BUTTON_LEFT
	_move.position = Vector2(700, 120)
	_move.global_position = _move.position
	_handler.call(_move)
	var _release := InputEventMouseButton.new()
	_release.button_index = MOUSE_BUTTON_LEFT
	_release.pressed = false
	_release.position = _move.position
	_release.global_position = _move.position
	_handler.call(_release)
	AwaitFrames(1)
	var _delta := _frame.position - _before
	Check(_delta.distance_to(Vector2(-200, 0)) < 2.0, "拖顶边面板左移 %.0f px（期望 200）" % _delta.x)
	AwaitFrames(1)
	Check(_frame.position.x + _frame.size.x <= view.size.x, "拖完仍在屏内 x=%.0f" % _frame.position.x)


## 关闭按钮在屏内、点得掉。
func CheckClose(view: Control) -> void:
	var _button := view.find_child("CloseButton", true, false) as Button
	if _button == null:
		Check(false, "关闭按钮存在")
		return
	var _rect := _button.get_global_rect()
	Check(_rect.position.y >= 0.0 and _rect.end.y <= view.size.y, "关闭按钮在屏内 y=%.0f..%.0f" % [_rect.position.y, _rect.end.y])
	_button.emit_signal("pressed")
	Check(view.closing, "点关闭后走了关闭流程")
	Check(not UIMgr.Instance.IsModalOpen(), "关闭后弹窗栈已空")


func FilledCells(grid: GridContainer) -> int:
	var _count := 0
	for _child in grid.get_children():
		if _child is Button and _child.visible and _child.icon != null:
			_count += 1
	return _count


func HasText(container: Container, text: String) -> bool:
	for _child in container.get_children():
		if _child is Label and str(_child.text).contains(text):
			return true
	return false


func AwaitFrames(count: int) -> void:
	for _i in range(count):
		await get_tree().create_timer(0.04).timeout


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("\nRESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
