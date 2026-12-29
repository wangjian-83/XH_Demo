extends Node

## 组「独立布置」编辑器链路与落图探针（无头加载真实 .tscn 面板与窗口） :
## 验证开关弹窗 / 4 类素材入库 / 白名单字段干净 / 坐标微调 / 下方列表同步 / 关窗重开 / 地图预览落位 .

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const PLANNER := preload("res://Assets/Scripts/Adventure/GroupLayoutPlanner.gd")

var passCount := 0
var failCount := 0


func _ready() -> void:
	Run.call_deferred()


func Check(cond: bool, label: String) -> void:
	if cond:
		passCount += 1
		print("  PASS " + label)
	else:
		failCount += 1
		print("  FAIL " + label)


func Run() -> void:
	PLANNER.ClearCache()
	var _panelScene := load("res://Addons/RandomMapEditor/MapEditorPanel.tscn") as PackedScene
	Check(_panelScene != null, "MapEditorPanel.tscn 可加载")
	if _panelScene == null:
		Finish()
		return
	var _panel: Control = _panelScene.instantiate()
	# 探针是 Node 父容器 : 先临时摘出 current_scene 再 add_child 防止探针自释放 .
	get_tree().root.add_child(_panel)
	await get_tree().process_frame
	await get_tree().process_frame

	var _groupCheck: CheckBox = _panel.get_node("%GroupLayoutCheck")
	var _groupBtn: Button = _panel.get_node("%GroupLayoutButton")
	Check(_groupCheck != null and _groupBtn != null, "主面板含「独立布置」开关与「布置…」按钮")
	if _groupCheck == null:
		_panel.queue_free()
		Finish()
		return

	# 新建一个组并开启独立布置 .
	_panel.OnGroupNew()
	# 先把新生成的模板组塞一个普通建筑成员（带 variant） , 验证旧成员自动补格坐标 .
	var _newId: String = str(_panel.editingGroupId)
	_panel.GroupElementsArray().append({"kind": "building", "variant": "inn"})
	_panel.LoadGroupIntoEditor(_newId)
	Check(not bool(_groupCheck.button_pressed), "新组默认不勾选「独立布置」")

	# 新契约 1 : 点「独立布置」开关只写标记 , 不弹窗 .
	_groupCheck.button_pressed = true
	_groupCheck.toggled.emit(true)
	await get_tree().process_frame
	await get_tree().process_frame
	var _win: Window = _panel.layoutWindow
	Check(bool(_panel.GroupDef(_newId).get("fixedLayout", false)), "勾选独立布置开关写入 fixedLayout = true")
	Check(_win == null or not _win.visible, "点独立布置开关不会弹出独立窗口")

	# 取消开关 , 测「布置…」按钮只开窗不勾开关 .
	_groupCheck.button_pressed = false
	_groupCheck.toggled.emit(false)
	await get_tree().process_frame
	_groupBtn.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	_win = _panel.layoutWindow
	Check(_win != null and _win.visible, "点击「布置…」按钮弹出独立布置窗口")
	Check(not bool(_panel.GroupDef(_newId).get("fixedLayout", false)) and not _groupCheck.button_pressed,
		"开关未勾时点「布置…」只打开窗口 , 不自动勾选开关")
	# 补上开关开启再走完整落图编辑测试 .
	_groupCheck.button_pressed = true
	_groupCheck.toggled.emit(true)
	Check(bool(_panel.GroupDef(_newId).get("fixedLayout", false)), "再勾上开关后标记恢复为 true")
	if _win == null:
		_panel.queue_free()
		Finish()
		return

	# 原有成员已被自动赋予组内坐标 .
	var _els: Array = _panel.GroupDef(_newId)["elements"]
	Check(_els.size() == 1 and (_els[0] as Dictionary).has("x") and (_els[0] as Dictionary).has("y"),
		"原普通组未定位成员打开窗口时自动补齐局部格坐标")

	# 画布挂节点就绪后执行摆放 : 从 4 个页签各取第 1/2/0 项放入画布 .
	var _canvas: Control = _win.get_node("%Canvas")
	_win.size = Vector2i(1200, 740)
	await get_tree().process_frame
	_canvas.FitView()

	var _tplBuild: Dictionary = (_win.tabTemplates[0] as Array)[0]
	var _tplScene: Dictionary = (_win.tabTemplates[1] as Array)[0]
	var _tplHero: Dictionary = (_win.tabTemplates[2] as Array)[1]
	var _tplNpc: Dictionary = (_win.tabTemplates[3] as Array)[0]

	# 摆放位置拉开保证互不重叠 .
	_canvas.SetPending(_tplBuild)
	_canvas.PlaceTemplateAt(Vector2i(0, 0))
	_canvas.ClearPending()

	_canvas.SetPending(_tplScene)
	_canvas.PlaceTemplateAt(Vector2i(26, 2))
	_canvas.ClearPending()

	_canvas.SetPending(_tplHero)
	_canvas.PlaceTemplateAt(Vector2i(-6, -6))
	_canvas.ClearPending()

	_canvas.SetPending(_tplNpc)
	_canvas.PlaceTemplateAt(Vector2i(-6, 6))
	_canvas.ClearPending()

	_els = _panel.GroupDef(_newId)["elements"]
	Check(_els.size() == 5, "放入 4 类部件后共 5 个成员（原 1 + 新 4）")

	# 检查存盘字段白名单干净（不含下划线开头的显示辅助字段） .
	var _cleanOk := true
	for _elRaw in _els:
		for _k in (_elRaw as Dictionary).keys():
			if str(_k).begins_with("_"):
				_cleanOk = false
	Check(_cleanOk, "elements 成员字典不含 _label/_art 等临时字段")

	# 画布选中第 2 个成员（刚放的建筑 , 下标 1）并改 X/Y 输入框 .
	_canvas.SelectPart(1)
	await get_tree().process_frame
	var _posX: SpinBox = _win.get_node("%PosXSpin")
	_posX.value = 12
	_posX.value_changed.emit(12.0)
	Check(int((_els[1] as Dictionary)["x"]) == 12, "右侧 X 输入框修改写回组内成员局部坐标")

	# 窗口「保存布置」按钮 : 直接把本组数据写盘到临时路径（不经过预览签名校验，不碰真实 world.json） .
	_panel.layoutSavePathOverride = "res://Temp/group_layout_probe_save.json"
	var _saveBtn: Button = _win.get_node("%SaveButton")
	Check(_saveBtn != null, "独立布置窗口含「保存布置」按钮")
	if _saveBtn != null:
		_saveBtn.pressed.emit()
		await get_tree().process_frame
	var _savePath := "res://Temp/group_layout_probe_save.json"
	Check(FileAccess.file_exists(_savePath), "点「保存布置」直接写出地图模板 JSON（无需先生成预览）")
	var _saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(_savePath)) if FileAccess.file_exists(_savePath) else null
	var _savedGroup: Dictionary = {}
	if _saved is Dictionary:
		for _sg in (_saved as Dictionary).get("groups", []):
			if _sg is Dictionary and str((_sg as Dictionary).get("id", "")) == _newId:
				_savedGroup = _sg
	Check(bool(_savedGroup.get("fixedLayout", false)) and (_savedGroup.get("elements", []) as Array).size() == 5,
		"保存的模板 JSON 含 fixedLayout 与 5 个成员")
	var _savedEls: Array = _savedGroup.get("elements", [])
	Check(_savedEls.size() > 1 and int((_savedEls[1] as Dictionary).get("x", -1)) == 12,
		"保存的模板 JSON 中成员局部坐标与窗口最新修改一致（x=12）")
	Check(bool(_panel.GroupDef(_newId).get("fixedLayout", false)) and bool(str(_win.statusLabel.text).begins_with("已保存独立布置组")),
		"保存成功后窗口状态条显示已保存提示")
	if FileAccess.file_exists(_savePath):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_savePath))
	_panel.layoutSavePathOverride = ""

	# 右键删除功能（DeletePart） .
	_canvas.DeletePart(1)
	_els = _panel.GroupDef(_newId)["elements"]
	Check(_els.size() == 4, "删除选中部件后成员减少为 4")

	# 外接边界与主面板提示一致 .
	var _sh := GEN.INTERACT_SHAPES.LoadShapes()
	var _b := PLANNER.LayoutBounds(_panel.GroupDef(_newId), _sh)
	var _rect: Rect2i = _b["rect"]
	Check(_rect.size.x > 0 and _rect.size.y > 0, "主面板内存组的外接边界有效：%s" % str(_rect))

	# 关窗后下方精简行同步刷新（行数 == 成员数） .
	_win.hide()
	_panel.OnLayoutWindowVisibility()
	var _rowCount: int = int(_panel.groupElementList.get_child_count())
	Check(_rowCount == _els.size(), "关闭窗口后下方精简成员行同步（%d 行）" % _rowCount)

	# 下方精简行的 × 按钮删除与主列表同步 .
	var _firstRow: Control = _panel.groupElementList.get_child(0)
	var _delBtn: Button = null
	for _c in _firstRow.get_children():
		if _c is Button and (_c as Button).text == "×":
			_delBtn = _c
	var _beforeDelCount: int = _panel.GroupDef(_newId)["elements"].size()
	if _delBtn != null:
		_delBtn.pressed.emit()
	Check(int(_panel.GroupDef(_newId)["elements"].size()) == _beforeDelCount - 1, "下方精简行 × 删除按钮与组数据同步")

	# 重新打开窗口绑定新状态 .
	_panel.OpenGroupLayoutWindow(_newId)
	await get_tree().process_frame
	Check(_win.visible and _win.groupDef.get("id", "") == _newId, "再次点击「布置…」能重开并绑定当前组")

	# 取消勾选独立布置 : 保留成员与坐标转为普通组「定位」 , 窗口关闭 .
	_groupCheck.button_pressed = false
	_groupCheck.toggled.emit(false)
	_els = _panel.GroupDef(_newId)["elements"]
	var _keepCoords := true
	for _elRaw2 in _els:
		if not (_elRaw2 as Dictionary).has("x") or not (_elRaw2 as Dictionary).has("y"):
			_keepCoords = false
	Check(not _panel.GroupDef(_newId).has("fixedLayout") and _keepCoords and _win.visible,
		"取消独立布置只清 fixedLayout 标记 , 不强制关闭窗口且保留已摆坐标")
	_win.hide()
	_panel.OnLayoutWindowVisibility()

	# 含 heroSingle 成员时保留精简行避免下拉丢信息 ; 纯普通成员行则恢复带「定位」勾选框的原普通行样式 .
	Check(int(_panel.GroupDef(_newId)["elements"].size()) > 0, "取消独立布置后保留剩余成员（%d 个）" % _panel.GroupDef(_newId)["elements"].size())
	# 用一个全新普通组（只有普通建筑）验证取消独立布置后恢复原普通行 .
	_panel.OnGroupNew()
	var _plainId: String = str(_panel.editingGroupId)
	_panel.GroupDef(_plainId)["elements"] = [{"kind": "building", "variant": "inn", "x": 3, "y": 4}]
	_panel.GroupDef(_plainId)["fixedLayout"] = true
	_panel.LoadGroupIntoEditor(_plainId)
	_groupCheck.button_pressed = false
	_groupCheck.toggled.emit(false)
	var _plainOnlyRow: Control = _panel.groupElementList.get_child(0)
	var _hasPlainFix := false
	for _cb2 in _plainOnlyRow.find_children("*", "CheckBox", true, false):
		if (_cb2 as CheckBox).text == "定位":
			_hasPlainFix = true
	Check(_hasPlainFix and not _panel.GroupDef(_plainId).has("fixedLayout"),
		"纯普通成员的组取消独立布置后恢复原普通组行样式（含定位勾选）")
	# 切回刚才编辑的组 , 保持后续清理一致 .
	_panel.LoadGroupIntoEditor(_newId)
	_groupCheck.set_pressed_no_signal(false)

	# 真正生成一张带独立布置组的图 , 验证预览链路与 MapDocument 解析不丢 groups .
	var _defGen := {
		"id": "grp_panel_preview",
		"name": "预览独立组",
		"fixedLayout": true,
		"elements": [
			{"kind": "building", "variant": "cottage", "x": 0, "y": 0},
			{"kind": "building", "worldKey": "rock:one", "x": 8, "y": 2},
			{"kind": "monster", "enemy": "狐灵", "heroSingle": true, "level": 4, "x": 4, "y": 8},
		],
	}
	var _previewMap: Dictionary = GEN.Generate({
		"width": 128, "height": 128, "players": 1, "seed": 20261226,
		"water": 0.2, "rock": 0.08, "forest": 0.2, "sea": 0.0,
		"groups": [_defGen], "monsterBase": 3,
	})
	var _misses: Array = _panel.CheckFixedLayoutPreviewMissing(_previewMap, [_defGen])
	var _gObjs: Array = []
	for _raw in _previewMap["objects"]:
		if _raw is Dictionary and str((_raw as Dictionary).get("group", "")) == "grp_panel_preview":
			_gObjs.append(_raw)
	Check(_misses.is_empty() and _gObjs.size() == 3,
		"主面板预览核对：独立组完整落图（成员物件 %d / 警告 %d）" % [_gObjs.size(), _misses.size()])

	# 关闭探针创建的窗口与面板 .
	_win.queue_free()
	_panel.queue_free()
	await get_tree().process_frame
	Finish()


func Finish() -> void:
	print("[GROUP_LAYOUT_WINDOW] RESULT pass=%d fail=%d" % [passCount, failCount])
	get_tree().quit(0 if failCount == 0 else 1)
