extends Node

## 增益条探针：小地图旁 BuffBar 的图标/倒计时格式/到期移除/多 buff 右对齐。

var bar: Control = null
var passCount := 0
var fail := 0
var buffs: Array = []


func _ready() -> void:
	var _packed := load("res://Assets/Resources/UI/World/WorldHud.tscn") as PackedScene
	var _hud := _packed.instantiate() as Control
	add_child(_hud)
	bar = _hud.get_node_or_null("%BuffBar")
	Check(bar != null, "HUD 里有 BuffBar 节点")
	if bar == null:
		Finish()
		return
	Check(bar is ScrollContainer, "BuffBar 是 Godot 内置 ScrollContainer")
	Check(bar.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "横向不滚动")
	Check(bar.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER, "纵向可滚但不显示滚动条")
	Check(bar.anchor_left == 0.5 and bar.anchor_right == 1.0, "左边界取屏幕中点、右边界贴右")
	# 时钟在屏幕正中，表盘 + 数字横向约占 center±34；Buff 区必须从时钟右缘之外起。
	var _viewW := float(get_viewport().get_visible_rect().size.x)
	var _barLeft := _viewW * 0.5 + bar.offset_left
	var _clockRight := _viewW * 0.5 + 34.0
	Check(_barLeft >= _clockRight, "左边界在时钟右缘之外（%.0f ≥ %.0f）" % [_barLeft, _clockRight])
	Check(is_equal_approx(bar.offset_left, 40.0), "从时钟右侧 40px 起")
	Check(is_equal_approx(bar.offset_right, -162.0), "右边界收在小地图左侧（-162）")
	var _barRight := _viewW + bar.offset_right
	var _miniLeft := _viewW - 155.0
	Check(_barRight <= _miniLeft, "右边界不压小地图（%.0f ≤ %.0f）" % [_barRight, _miniLeft])
	Check(is_equal_approx(bar.offset_bottom - bar.offset_top, 142.0), "高度与红框一致（142）")
	Check(is_equal_approx(bar.offset_top, 8.0), "上沿与时钟同一行（top=8）")
	# 红框区域宽 450：一排 5 个 40 图标（40*5+6*4=224）不折行；10 个必须折到第二行
	var _flowCols = bar.get_node_or_null("Flow")
	var _wide: Array = []
	for _i in range(10):
		_wide.append({"id": "b%d" % _i, "name": "B%d" % _i, "icon": "crystal-eye",
			"remain": 30.0, "total": 60.0})
	buffs = _wide
	bar.call("SetBuffProvider", Callable(self, "FakeBuffs"))
	bar.call("Refresh")
	await get_tree().process_frame
	await get_tree().process_frame
	var _rows := 0
	var _lastY := -99999.0
	for _child in _flowCols.get_children():
		var _c := _child as Control
		if _c == null:
			continue
		if absf(_c.position.y - _lastY) > 1.0:
			_rows += 1
			_lastY = _c.position.y
	Check(_rows >= 2, "10 个 buff 在区域内折成 %d 行" % _rows)
	Check(_flowCols.size.x <= bar.size.x + 1.0, "流式容器不超出红框宽度（%.0f ≤ %.0f）" % [_flowCols.size.x, bar.size.x])
	buffs = [{"id": "reveal", "name": "透视", "icon": "crystal-eye", "remain": 30.0, "total": 60.0}]
	bar.call("Refresh")
	var _flow = bar.get_node_or_null("Flow")
	Check(_flow is HFlowContainer, "内部是自动换行的 FlowContainer")
	buffs = [{"id": "reveal", "name": "透视", "icon": "crystal-eye", "remain": 59.2, "total": 60.0}]
	bar.call("SetBuffProvider", Callable(self, "FakeBuffs"))
	bar.call("Refresh")
	Check(_flow.get_child_count() == 1, "1 个 buff → 1 个图标（实际 %d）" % _flow.get_child_count())
	if _flow.get_child_count() == 0:
		Finish()
		return
	var _slot := _flow.get_child(0) as Control
	var _icon := _slot.get_node_or_null("Icon") as TextureRect
	var _time := _slot.get_node_or_null("Time") as Label
	Check(_icon != null and _icon.texture != null, "图标已加载（crystal-eye）")
	Check(_time != null and _time.text == "1:00", "60 秒显示 1:00（实际 %s）" % (_time.text if _time != null else "无"))
	buffs = [{"id": "reveal", "name": "透视", "icon": "crystal-eye", "remain": 42.4, "total": 60.0},
		{"id": "swift", "name": "神行", "icon": "crystal-eye", "remain": 8.1, "total": 20.0}]
	bar.call("Refresh")
	Check(_flow.get_child_count() == 2, "2 个 buff → 2 个图标（实际 %d）" % _flow.get_child_count())
	var _slot0 := _flow.get_child(0) as Control
	var _time0 := _slot0.get_node_or_null("Time") as Label
	Check(_time0 != null and _time0.text == "43s", "不足 60 秒显示 43s（实际 %s）" % (_time0.text if _time0 != null else "无"))
	Check(_flow.get_child_count() == 2, "多个 buff 横向排列")
	buffs = [{"id": "reveal", "name": "透视", "icon": "crystal-eye", "remain": 0.0, "total": 60.0},
		{"id": "swift", "name": "神行", "icon": "crystal-eye", "remain": 8.1, "total": 20.0}]
	bar.call("Refresh")
	Check(str(bar.get("slots").keys()) == "[\"swift\"]", "到期后只剩 swift（实际 %s）" % str(bar.get("slots").keys()))
	await get_tree().process_frame
	Check(_flow.get_child_count() == 1, "一帧后只剩 1 个子节点（实际 %d）" % _flow.get_child_count())
	buffs = []
	bar.call("Refresh")
	Check(_flow.get_child_count() == 0, "全部到期后清空（实际 %d）" % _flow.get_child_count())
	Check(bar.call("FormatRemain", 60.0) == "1:00", "格式 60s → 1:00")
	Check(bar.call("FormatRemain", 0.2) == "1s", "格式 0.2s → 1s（不显示 0）")
	Check(bar.call("FormatRemain", 125.0) == "2:05", "格式 125s → 2:05")
	# 悬停详情：名字/描述/剩余时间，宽 400、至少两行高
	buffs = [{"id": "reveal", "name": "透视", "desc": "短时间内能看见地下埋藏的宝藏与遗珍，光晕颜色代表埋藏种类。",
		"icon": "crystal-eye", "remain": 59.0, "total": 60.0}]
	bar.call("Refresh")
	var _slot1 := _flow.get_child(0) as Control
	bar.call("ShowDetail", "reveal")
	var _detail := bar.get("detail") as PanelContainer
	Check(_detail != null and _detail.visible, "悬停后出现详情框")
	if _detail != null:
		Check(is_equal_approx(_detail.size.x, 300.0) or is_equal_approx(_detail.custom_minimum_size.x, 300.0),
			"详情框宽 300（实际 %.0f）" % _detail.size.x)
		Check(_detail.size.y >= 18.0 * 2.0, "详情框至少两行高（实际 %.0f）" % _detail.size.y)
		var _nameLabel := _detail.get_node_or_null("Box/Name") as Label
		var _timeLabel := _detail.get_node_or_null("Box/Remain") as Label
		var _descLabel := _detail.get_node_or_null("Box/Desc") as Label
		Check(_nameLabel != null and _nameLabel.text == "透视", "详情显示名字")
		Check(_descLabel != null and _descLabel.text.begins_with("短时间内"), "详情显示描述")
		Check(_timeLabel != null and _timeLabel.text.find("59s") >= 0, "详情显示剩余时间（%s）" % (_timeLabel.text if _timeLabel != null else "无"))
		# 实时倒计时：喂更小的 remain 后文本跟着变
		buffs = [{"id": "reveal", "name": "透视", "desc": "短时间内能看见地下埋藏的宝藏与遗珍，光晕颜色代表埋藏种类。",
			"icon": "crystal-eye", "remain": 30.0, "total": 60.0}]
		bar.call("Refresh")
		bar.call("Process", 0.0)
		Check(_timeLabel != null and _timeLabel.text.find("30s") >= 0, "倒计时实时刷新（%s）" % (_timeLabel.text if _timeLabel != null else "无"))
		bar.call("HideDetail")
		Check(not _detail.visible, "移开后详情框隐藏")
	Finish()


func FakeBuffs() -> Array:
	return buffs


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
