extends Node

## 心法面板探针：列表/节点树可滚动，点左侧切换右侧树，关闭键可点，无布局容器。
## 运行：Godot_v4.5.2-stable_win64_console.exe --path . res://tests/HeartPanelProbe.tscn

var fail := 0
var view: UIView = null


func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		get_tree().quit(1)
		return
	# 清空心法进度，保证每次跑都从 100% / 0 层开始；默认给剑客掌握全部心法以覆盖原有修炼用例
	if Kernel.Saves.Data.get("meta") is Dictionary:
		var _meta := Kernel.Saves.Data["meta"] as Dictionary
		_meta["heartProgress"] = {}
		if not (_meta.get("heroHeartMethods") is Dictionary):
			_meta["heroHeartMethods"] = {}
		(_meta["heroHeartMethods"] as Dictionary)["剑客"] = [
			"焚心心法", "玄水心法", "金刚心法", "流云心法", "碧木心法",
			"裂石心法", "雷鸣心法", "阴阳心法", "星陨心法",
		]
		Kernel.Saves.MarkDirty()
	view = UIMgr.Instance.OpenPopup(&"heartMethod")
	if view == null:
		print("[FAIL] 心法面板打开失败")
		get_tree().quit(1)
		return
	for _i in range(4):
		await get_tree().process_frame
	await Run()
	print("RESULT: ", "PASS" if fail == 0 else "FAIL(%d)" % fail)
	get_tree().quit(0 if fail == 0 else 1)


func Run() -> void:
	var _board := view.get_node("Board") as Panel
	var _close := view.find_child("CloseButton", true, false) as Button
	var _left: Control = view.get("leftScroll")
	var _right: Control = view.get("rightScroll")
	var _canvas: Control = view.get("canvas")
	var _vp := get_viewport().get_visible_rect().size
	print("PROBE viewport=", _vp, " board=", _board.get_global_rect())
	print("PROBE close=", _close.get_global_rect(), " left=", _left.get_global_rect(), " right=", _right.get_global_rect())
	print("PROBE left_max=", _left.call("MaxOffset"), " right_max=", _right.call("MaxOffset"))

	var _boardRect := _board.get_global_rect()
	Check(_boardRect.position.x >= -0.5 and _boardRect.position.y >= -0.5
		and _boardRect.end.x <= _vp.x + 0.5 and _boardRect.end.y <= _vp.y + 0.5, "面板完整在视口内")
	var _closeRect := _close.get_global_rect()
	Check(_boardRect.encloses(_closeRect), "关闭键在面板内")
	Check(_closeRect.end.x <= _boardRect.end.x - 20.0, "关闭键离右边框至少 20px（%.1f）" % (_boardRect.end.x - _closeRect.end.x))
	Check(not HasContainer(_board), "面板内没有 Box/Grid 布局容器")

	# 节点树滚轮
	var _start := float(_right.get("offsetY"))
	await WheelAt(_right.get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN, 5)
	var _afterWheel := float(_right.get("offsetY"))
	print("PROBE right wheel: ", _start, " -> ", _afterWheel)
	Check(_afterWheel > _start, "节点树滚轮可滚（%.0f -> %.0f）" % [_start, _afterWheel])

	# 节点树按住拖动
	_right.set("offsetY", 0.0)
	_right.call("ClampOffset")
	await get_tree().process_frame
	await MouseDragAt(_right.get_global_rect().get_center(), Vector2(0, -120))
	var _afterDrag := float(_right.get("offsetY"))
	print("PROBE right drag -> ", _afterDrag)
	Check(_afterDrag > 0.0, "节点树按住拖动可滚（%.0f）" % _afterDrag)

	# 触屏拖动（移动端走触摸模拟出的鼠标事件，这里推触摸验证不误伤）
	_right.set("offsetY", 0.0)
	_right.call("ClampOffset")
	await get_tree().process_frame
	await TouchDragAt(_right.get_global_rect().get_center(), Vector2(0, -140))
	print("PROBE right touch drag -> ", float(_right.get("offsetY")), "（只记录，不判定）")

	# 左侧列表：行数不足一屏时人为拉高内容，验证从行上按住拖动也能滚
	var _leftMax := float(_left.call("MaxOffset"))
	Check(_leftMax == 0.0 and _left.get("content").size.y <= _left.size.y + 0.5, "心法列表内容不足一屏，无需滚动")
	_left.call("SetContentHeight", 2000.0)
	await get_tree().process_frame
	var _rowList: Array = view.get("rows")
	var _rowMid: Button = _rowList[2]
	var _titleBeforeDrag := (view.find_child("TreeTitle", true, false) as Label).text
	await MouseDragAt(_rowMid.get_global_rect().get_center(), Vector2(0, -140))
	var _rowDragOffset := float(_left.get("offsetY"))
	var _titleAfterDrag := (view.find_child("TreeTitle", true, false) as Label).text
	print("PROBE left drag on row -> offset=", _rowDragOffset, " title ", _titleBeforeDrag, " -> ", _titleAfterDrag)
	Check(_rowDragOffset > 0.0, "从心法行上按住拖动可滚动（%.0f）" % _rowDragOffset)
	Check(_titleAfterDrag == _titleBeforeDrag, "拖动不误触发切换")
	_left.call("SetContentHeight", 9 * 56.0)

	# 节点水平居中
	_canvas.queue_redraw()
	var _rootCol := _canvas.call("ColX", 2)
	print("PROBE canvas_w=", _canvas.size.x, " root_x=", _rootCol, " col0=", _canvas.call("ColX", 0), " col4=", _canvas.call("ColX", 4))
	Check(absf(float(_rootCol) - _canvas.size.x * 0.5) < 1.0, "根节点水平居中")
	Check(float(_canvas.call("ColX", 0)) >= 0.0 and float(_canvas.call("ColX", 4)) <= _canvas.size.x, "五列都在画布内")

	# 点左侧第二项切换
	var _title := view.find_child("TreeTitle", true, false) as Label
	var _before := _title.text
	var _rows: Array = view.get("rows")
	var _row1: Button = _rows[1]
	await ClickAt(_row1.get_global_rect().get_center())
	var _after := _title.text
	print("PROBE switch: ", _before, " -> ", _after, " selected=", view.get("selected"))
	Check(_after != _before, "点左侧心法切换右侧节点树")
	Check(int(view.get("selected")) == 1, "选中下标更新为 1")
	Check(_canvas.get("nodes").size() > 0, "切换后节点数据非空")

	var _canvasShot: Control = view.get("canvas")
	_canvasShot.SetLevels({"0": 1, "1": 1, "4": 1, "5": 1})
	_canvasShot.SetSelected(10)
	await Shot()
	_canvasShot.SetLevels({})
	_canvasShot.SetSelected(-1)
	await DescChecks()
	await CultivateChecks(_canvas)
	await LinkRuleChecks()
	await DecayChecks()
	await ClickLoopChecks()
	await CloseChecks()


# 按住节点出描述框，抬起隐藏，按内容自适应 .
func DescChecks() -> void:
	var _rows: Array = view.get("rows")
	await ClickAt((_rows[0] as Button).get_global_rect().get_center())
	var canvas: Control = view.get("canvas")
	var _desc := view.find_child("NodeDesc", true, false) as Panel
	var _text := view.find_child("NodeDescText", true, false) as Label
	Check(_desc != null and _text != null, "描述框节点存在")
	Check(not _desc.visible, "初始描述框隐藏")
	# 按住节点 2（第 1 层）
	var _pos := NodeScreenPos(canvas, 2)
	await MotionAt(_pos)
	MouseDownAt(_pos)
	await get_tree().process_frame
	print("PROBE desc pressed: visible=", _desc.visible, " size=", _desc.size, " text=", _text.text.replace("
", " | "))
	Check(_desc.visible, "按下节点出现描述框")
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://heartDesc.png")
	print("[SHOT] ", ProjectSettings.globalize_path("user://heartDesc.png"))
	var _sizeShort := _desc.size
	var _rectShort := _desc.get_global_rect()
	Check(_text.text.find("暴击") >= 0, "描述框内容为按下的节点")
	# 描述框在右侧节点树左边，纵向对准按下的节点
	var _rightRect := (view.find_child("RightViewport", true, false) as Control).get_global_rect()
	var _node2 := NodeScreenPos(canvas, 2)
	print("PROBE desc short: rect=", _rectShort, " right=", _rightRect, " node2=", _node2)
	Check(absf(_rectShort.end.x - (_node2.x - 40.0)) <= 1.0, "描述框贴在按下节点左侧 12px（框右 %.1f vs 节点左 %.1f）" % [_rectShort.end.x, _node2.x - 28.0])
	Check(absf(_rectShort.get_center().y - _node2.y) <= 12.0, "描述框纵向跟随按下的节点（框中 %.1f vs 节点 %.1f）" % [_rectShort.get_center().y, _node2.y])
	Check(_rightRect.encloses(_rectShort), "描述框在节点树视口内")
	# 按住更靠下，文本更长的未解锁节点 9：框应下移且变宽
	var _pos9 := NodeScreenPos(canvas, 9)
	InputReleaseAt(_pos)
	await get_tree().process_frame
	MouseDownAt(_pos9)
	await get_tree().process_frame
	var _rectLong := _desc.get_global_rect()
	print("PROBE desc long: visible=", _desc.visible, " rect=", _rectLong, " text=", _text.text.replace("
", " | "))
	Check(_desc.visible, "按下未解锁节点也出描述框")
	Check(_rectLong.size.x > _sizeShort.x, "描述框宽度随内容增长（短 %.1f -> 长 %.1f）" % [_sizeShort.x, _rectLong.size.x])
	Check(_rectLong.position.y > _rectShort.position.y + 20.0, "描述框纵向随节点下移（%.1f -> %.1f）" % [_rectShort.position.y, _rectLong.position.y])
	var _node9 := NodeScreenPos(canvas, 9)
	Check(absf(_rectLong.position.x - (_node9.x + 40.0)) <= 1.0, "最左列节点左侧放不下时翻到节点右侧（框左 %.1f vs 节点右 %.1f）" % [_rectLong.position.x, _node9.x + 28.0])
	Check(_rightRect.encloses(_rectLong), "翻面后描述框仍在视口内")
	InputReleaseAt(_pos9)
	await get_tree().process_frame
	Check(not _desc.visible, "抬起后描述框隐藏")

	# 底部节点 + 很长的描述：框必须完整落在右视口内（抬高而不是被裁掉）
	var _posBottom := NodeScreenPos(canvas, 16)
	MouseDownAt(_posBottom)
	await get_tree().process_frame
	var _rectBottom := _desc.get_global_rect()
	print("PROBE desc bottom node: rect=", _rectBottom, " view=", _rightRect)
	Check(_rectBottom.end.y <= _rightRect.end.y - 7.5, "底部节点描述框未超出视口下边（%.1f <= %.1f）" % [_rectBottom.end.y, _rightRect.end.y])
	Check(_rectBottom.position.y >= _rightRect.position.y + 7.5, "底部节点描述框被抬回视口内（%.1f >= %.1f）" % [_rectBottom.position.y, _rightRect.position.y])
	InputReleaseAt(_posBottom)
	await get_tree().process_frame

	# 超长文本：自动换行并缩字号，整框仍在视口内
	var _oldText := _text.text
	_text.text = "这是一段非常非常长的节点描述文本，用来验证描述框在内容很长的时候会自动换行，必要时缩小字号，并且整块描述框始终完整地落在节点树视口范围内，不会超出屏幕下边或者右边而被裁掉。为了测试换行，再补上一大段文字，让这一行远远超过节点树视口的可用宽度，看看描述框是不是会折行并保持完整可见，而不是被裁掉右半边。"
	view.call("LayoutDescPanel", 16)
	await get_tree().process_frame
	var _rectLongText := _desc.get_global_rect()
	print("PROBE desc long text: rect=", _rectLongText, " font=", _text.get_theme_font_size("font_size"))
	Check(_rectLongText.end.y <= _rightRect.end.y - 7.5 and _rectLongText.end.x <= _rightRect.end.x - 7.5, "超长描述框完整在视口内")
	Check(_rectLongText.size.x <= _rightRect.size.x - 15.0, "超长描述框宽度不超视口")
	Check(_rectLongText.size.y > 50.0, "超长描述框自动换行（高 %.1f）" % _rectLongText.size.y)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://heartDescLong.png")
	print("[SHOT] ", ProjectSettings.globalize_path("user://heartDescLong.png"))
	_text.text = _oldText
	view.call("OnNodeReleased")


# 修炼/满层/重置用例 .
func CultivateChecks(canvas: Control) -> void:
	# 切回玄水心法（下拉重载段按 1 号心法核对）
	var _rowsSel: Array = view.get("rows")
	for _try in range(3):
		await ClickAt((_rowsSel[1] as Button).get_global_rect().get_center())
		if int(view.get("selected")) == 1:
			break
	Check(int(view.get("selected")) == 1, "修炼用例已切到玄水心法")
	var _cultivate := view.find_child("CultivateButton", true, false) as Button
	var _reset := view.find_child("ResetButton", true, false) as Button
	var _rateLabel := view.find_child("RateLabel", true, false) as Label
	print("PROBE buttons: cultivate=", _cultivate.text, " disabled=", _cultivate.disabled,
		" reset=", _reset.text)

	# 未选节点时修炼不可用
	Check(_cultivate.disabled, "未选节点时修炼置灰")

	# 根节点默认开启且不可修炼；选第 1 层节点（玄水 1 号「寒霜」），成功率 100% 必成功
	Check(bool(canvas.call("IsBase", 0)) and bool(canvas.call("IsFull", 0)), "根节点默认开启且已满层")
	Check(not bool(canvas.call("IsTrainable", 0)), "根节点不可修炼")
	Check(bool(canvas.call("IsTrainable", 1)), "根节点下面的第 1 层节点可直接修炼")
	var _rootIndex := 1
	var _rootPos := NodeScreenPos(canvas, _rootIndex)
	print("PROBE canvas_rect=", canvas.get_global_rect(), " filter=", canvas.mouse_filter,
		" root_screen=", _rootPos, " hit_local=", canvas.call("HitTest", canvas.get_global_transform().affine_inverse() * _rootPos))
	await MotionAt(_rootPos)
	print("PROBE hovered_at_root=", get_viewport().gui_get_hovered_control())
	canvas.NodePicked.connect(func(_i: int) -> void: print("PROBE NodePicked ", _i))
	await ClickAt(_rootPos)
	print("PROBE picked=", canvas.get("selected"), " trainable=", canvas.call("IsTrainable", _rootIndex))
	Check(int(canvas.get("selected")) == _rootIndex, "点节点能选中")
	Check(not _cultivate.disabled, "选中可修炼节点后修炼可用")

	await ClickAt(_cultivate.get_global_rect().get_center())
	print("PROBE cultivating=", view.get("cultivating"))
	Check(bool(view.get("cultivating")), "点修炼进入读条")
	var _bar: Control = view.get("gatherLoading")
	Check(_bar != null and _bar.visible and bool(_bar.call("IsRunning")), "底部出现挖掘同款读条且运行中")
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://heartBar.png")
	print("[SHOT] ", ProjectSettings.globalize_path("user://heartBar.png"))
	if _bar != null:
		var _barRect := (_bar.find_child("Bar", true, false) as Control).get_global_rect()
		var _rvRect := (view.find_child("RightViewport", true, false) as Control).get_global_rect()
		print("PROBE bar rect=", _barRect, " rightViewport=", _rvRect)
		Check(absf(_barRect.get_center().x - _rvRect.get_center().x) < 2.0, "读条在节点面板水平居中")
		Check(_rvRect.encloses(_barRect), "读条完整落在节点面板内")
		Check(_barRect.position.y > _rvRect.position.y + _rvRect.size.y * 0.5, "读条在节点面板下半部")
	await get_tree().create_timer(1.8).timeout
	var _level := int(canvas.call("LevelOf", _rootIndex))
	var _rate := float(view.get("progress").get("rate", 0.0))
	print("PROBE after cultivate: level=", _level, " rate=", _rate, " label=", _rateLabel.text)
	Check(_level == 1, "修炼成功后节点 +1 层（实测 %d）" % _level)
	Check(_rate <= 97.0 and _rate >= 95.0, "成功率降 3~5（实测 %.1f）" % _rate)

	# 下层节点在上一层已开时可选；直接练满根节点（max=3）
	while int(canvas.call("LevelOf", _rootIndex)) < int(canvas.call("MaxLevelOf", _rootIndex)):
		await ClickAt(_cultivate.get_global_rect().get_center())
		await get_tree().create_timer(1.8).timeout
	var _maxLevel := int(canvas.call("MaxLevelOf", _rootIndex))
	print("PROBE root level=", canvas.call("LevelOf", _rootIndex), " max=", _maxLevel,
		" full=", canvas.call("IsFull", _rootIndex), " trainable=", canvas.call("IsTrainable", _rootIndex))
	Check(bool(canvas.call("IsFull", _rootIndex)), "节点练到上限")
	Check(not bool(canvas.call("IsTrainable", _rootIndex)), "满层节点不可再修炼")
	Check(_cultivate.disabled, "满层后修炼按钮置灰")

	# 落盘：关面板重开，层数与成功率还在
	var _savedRate := float(view.get("progress").get("rate", 0.0))
	view.Close()
	await get_tree().process_frame
	view = UIMgr.Instance.OpenPopup(&"heartMethod")
	for _i in range(4):
		await get_tree().process_frame
	canvas = view.get("canvas")
	_cultivate = view.find_child("CultivateButton", true, false) as Button
	_reset = view.find_child("ResetButton", true, false) as Button
	# 切到刚练过的那套
	var _rowList2: Array = view.get("rows")
	await ClickAt((_rowList2[1] as Button).get_global_rect().get_center())
	print("PROBE meta_live=", MetaMgr.IsLive(), " raw=", MetaMgr.Instance.HeartProgress("剑客", "玄水心法"))
	var _reloadRate := float(view.get("progress").get("rate", 0.0))
	print("PROBE reload: rate ", _savedRate, "->", _reloadRate, " node1Level=", canvas.call("LevelOf", 1))
	Check(absf(_reloadRate - _savedRate) < 0.01, "成功率已落盘")
	Check(int(canvas.call("LevelOf", 1)) >= 1, "节点层数已落盘")

	# 重置：两次点击
	await ClickAt(_reset.get_global_rect().get_center())
	print("PROBE reset first click -> text=", _reset.text)
	Check(_reset.text == "确认重置", "第一次点重置进入确认")
	await ClickAt(_reset.get_global_rect().get_center())
	var _afterReset: Dictionary = view.get("progress")
	print("PROBE after reset: rate=", _afterReset.get("rate"),
		" nodes=", _afterReset.get("nodes"), " activated=", view.call("ActivatedCount"))
	Check(float(_afterReset.get("rate", 0.0)) == 100.0, "重置后成功率回 100")
	Check(int(view.call("ActivatedCount")) == 1, "重置后只剩默认开启的根节点")


# 关闭键可点 .
# 真实点击链路统计：同一节点反复点修炼，记录成败与成功率 .
func ClickLoopChecks() -> void:
	var _rows: Array = view.get("rows")
	await ClickAt((_rows[0] as Button).get_global_rect().get_center())
	var canvas: Control = view.get("canvas")
	var _cultivate := view.find_child("CultivateButton", true, false) as Button
	view.call("OnResetPressed")
	view.call("OnResetPressed")
	await get_tree().process_frame
	canvas.SetSelected(1)
	var _wins := 0
	var _tries := 0
	var _log: Array = []
	for _i in range(40):
		if bool(canvas.call("IsFull", 1)):
			canvas.SetLevels({})
			view.set("progress", view.get("progress"))
		var _before: int = int(canvas.call("LevelOf", 1))
		var _rateBefore: float = float(view.get("progress").get("rate", 0.0))
		view.call("OnCultivatePressed")
		view.call("FinishCultivate")
		var _after: int = int(canvas.call("LevelOf", 1))
		_tries += 1
		if _after > _before:
			_wins += 1
		if _i < 12:
			_log.append("%.0f%%%s" % [_rateBefore, "胜" if _after > _before else "败"])
	print("PROBE click loop: ", _log, " wins=", _wins, "/", _tries)
	Check(_wins < _tries, "点击链路存在失败（%d/%d 成功）" % [_wins, _tries])
	view.call("OnResetPressed")
	view.call("OnResetPressed")
	await get_tree().process_frame


# 成功率衰减实测：连续修炼 12 次，打印每次的成功率与判定 .
func DecayChecks() -> void:
	var _rows: Array = view.get("rows")
	await ClickAt((_rows[0] as Button).get_global_rect().get_center())
	var canvas: Control = view.get("canvas")
	# 重置这套心法，从 100% 开始
	view.call("OnResetPressed")
	view.call("OnResetPressed")
	await get_tree().process_frame
	canvas.SetSelected(1)
	var _seq: Array = []
	for _i in range(12):
		canvas.SetLevels({})
		view.set("progress", view.get("progress"))
		view.call("FinishCultivate")
		_seq.append("%.1f" % float(view.get("progress").get("rate", 0.0)))
	print("PROBE decay rate seq: ", _seq)
	var _rate: float = float(view.get("progress").get("rate", 0.0))
	Check(_rate < 100.0, "连续成功后成功率确实下降（当前 %.1f）" % _rate)
	Check(_rate >= 1.0, "成功率不低于下限 1（当前 %.1f）" % _rate)
	view.call("OnResetPressed")
	view.call("OnResetPressed")
	await get_tree().process_frame


# 连线判定：只有有线连到已开启父节点的才能开 .
func LinkRuleChecks() -> void:
	var canvas: Control = view.get("canvas")
	# 焚心：0 根基, 4 烈焰精通, 5 灼烧, 9 火焰印记, 10 炽焰, 11 会心一击
	var _rows: Array = view.get("rows")
	await ClickAt((_rows[0] as Button).get_global_rect().get_center())
	canvas.SetLevels({"5": 1})
	print("PROBE link rule: 灼烧开 -> 火焰印记=", canvas.call("IsUnlocked", 9),
		" 炽焰=", canvas.call("IsUnlocked", 10), " 会心一击=", canvas.call("IsUnlocked", 11))
	Check(not bool(canvas.call("IsUnlocked", 9)), "灼烧开时火焰印记不可开（两者无连线）")
	Check(bool(canvas.call("IsUnlocked", 10)), "灼烧开时炽焰可开（有线相连）")
	Check(not bool(canvas.call("IsUnlocked", 11)), "上一层无连线开启时会心一击不可开")
	canvas.SetLevels({"4": 1})
	print("PROBE link rule: 烈焰精通开 -> 火焰印记=", canvas.call("IsUnlocked", 9),
		" 炽焰=", canvas.call("IsUnlocked", 10))
	Check(bool(canvas.call("IsUnlocked", 9)), "烈焰精通开时火焰印记可开（有线相连）")
	canvas.SetLevels({})
	canvas.SetSelected(-1)


# 截一张当前面板 .
func Shot() -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://heartProbe.png")
	print("[SHOT] ", ProjectSettings.globalize_path("user://heartProbe.png"))


func CloseChecks() -> void:
	var _close := view.find_child("CloseButton", true, false) as Button
	await ClickAt(_close.get_global_rect().get_center())
	await get_tree().process_frame
	print("PROBE close -> open=", UIMgr.Instance.IsViewOpen(&"heartMethod"))
	Check(not UIMgr.Instance.IsViewOpen(&"heartMethod"), "点关闭键能关掉面板")


# 节点在屏幕上的中心点 .
func NodeScreenPos(canvas: Control, index: int) -> Vector2:
	return canvas.get_global_transform() * (canvas.call("NodeCenter", index) as Vector2)


# 面板下是否还挂着布局容器（BoxContainer/GridContainer 等） .
func HasContainer(node: Node) -> bool:
	for _child in node.get_children():
		if _child is BoxContainer or _child is GridContainer or _child is VBoxContainer or _child is HBoxContainer:
			print("PROBE container found: ", _child.name, " (", _child.get_class(), ")")
			return true
		if HasContainer(_child):
			return true
	return false


func WheelAt(pos: Vector2, button: int, times: int) -> void:
	await MotionAt(pos)
	for _i in range(times):
		var _down := InputEventMouseButton.new()
		_down.button_index = button
		_down.pressed = true
		_down.position = pos
		_down.global_position = pos
		get_viewport().push_input(_down)
		await get_tree().process_frame
		var _up := InputEventMouseButton.new()
		_up.button_index = button
		_up.pressed = false
		_up.position = pos
		_up.global_position = pos
		get_viewport().push_input(_up)
		await get_tree().process_frame


func MotionAt(pos: Vector2) -> void:
	var _motion := InputEventMouseMotion.new()
	_motion.position = pos
	_motion.global_position = pos
	get_viewport().push_input(_motion)
	await get_tree().process_frame


func MouseDragAt(pos: Vector2, delta: Vector2) -> void:
	await MotionAt(pos)
	var _down := InputEventMouseButton.new()
	_down.button_index = MOUSE_BUTTON_LEFT
	_down.pressed = true
	_down.position = pos
	_down.global_position = pos
	get_viewport().push_input(_down)
	await get_tree().process_frame
	for _i in range(8):
		var _motion := InputEventMouseMotion.new()
		_motion.position = pos + delta * (float(_i + 1) / 8.0)
		_motion.global_position = _motion.position
		_motion.relative = delta / 8.0
		_motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_viewport().push_input(_motion)
		await get_tree().process_frame
	var _up := InputEventMouseButton.new()
	_up.button_index = MOUSE_BUTTON_LEFT
	_up.pressed = false
	_up.position = pos + delta
	_up.global_position = pos + delta
	get_viewport().push_input(_up)
	await get_tree().process_frame


func TouchDragAt(pos: Vector2, delta: Vector2) -> void:
	var _touch := InputEventScreenTouch.new()
	_touch.index = 0
	_touch.position = pos
	_touch.pressed = true
	get_viewport().push_input(_touch)
	await get_tree().process_frame
	for _i in range(8):
		var _drag := InputEventScreenDrag.new()
		_drag.index = 0
		_drag.position = pos + delta * (float(_i + 1) / 8.0)
		_drag.relative = delta / 8.0
		get_viewport().push_input(_drag)
		await get_tree().process_frame
	var _release := InputEventScreenTouch.new()
	_release.index = 0
	_release.position = pos + delta
	_release.pressed = false
	get_viewport().push_input(_release)
	await get_tree().process_frame


func MouseDownAt(pos: Vector2) -> void:
	await MotionAt(pos)
	var _down := InputEventMouseButton.new()
	_down.button_index = MOUSE_BUTTON_LEFT
	_down.pressed = true
	_down.position = pos
	_down.global_position = pos
	get_viewport().push_input(_down)


func InputReleaseAt(pos: Vector2) -> void:
	var _up := InputEventMouseButton.new()
	_up.button_index = MOUSE_BUTTON_LEFT
	_up.pressed = false
	_up.position = pos
	_up.global_position = pos
	get_viewport().push_input(_up)


func ClickAt(pos: Vector2) -> void:
	await MotionAt(pos)
	var _down := InputEventMouseButton.new()
	_down.button_index = MOUSE_BUTTON_LEFT
	_down.pressed = true
	_down.position = pos
	_down.global_position = pos
	get_viewport().push_input(_down)
	await get_tree().process_frame
	var _up := InputEventMouseButton.new()
	_up.button_index = MOUSE_BUTTON_LEFT
	_up.pressed = false
	_up.position = pos
	_up.global_position = pos
	get_viewport().push_input(_up)
	await get_tree().process_frame


func Check(ok: bool, label: String) -> void:
	if ok:
		print("[PASS] ", label)
	else:
		print("[FAIL] ", label)
		fail += 1
