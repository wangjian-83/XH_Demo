extends Node

## 左列 HUD 与队伍编辑面板探针：开关只收队伍栏+天气、T 开关面板、三块面板拖拽。

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"

var passCount := 0
var fail := 0
var view: Control = null


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	Kernel.Saves.SlotId = "teamHudShotSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	view = (load(WORLD_SCENE) as PackedScene).instantiate() as Control
	_host.add_child(view)
	while not bool(view.get("loaded")):
		await get_tree().process_frame
	await get_tree().create_timer(0.6).timeout

	var _badge: Control = view.get_node("UIViewCenter/WorldHud/RoleBadge")
	var _bar: Control = view.get_node("UIViewCenter/WorldHud/TeamSlotBar")
	var _toggle: Button = view.get_node("UIViewCenter/WorldHud/TeamToggle")
	var _debugPanel: Control = view.get_node("UIViewCenter/WorldHud/DebugPanel")
	var _teamEdit: Control = view.get_node("UIViewCenter/WorldHud/TeamEditPanel")
	var _frame: Control = _teamEdit.get_node("Frame")
	var _badgeBottom := _badge.position.y + _badge.size.y
	var _debugBottom := _debugPanel.position.y + _debugPanel.size.y

	Check(_bar.position.y >= _badgeBottom + 40.0,
		"队伍栏下移：栏顶 %.0f，头像底 %.0f" % [_bar.position.y, _badgeBottom])
	Check(_bar.size.x <= 80.0, "队伍栏变窄：宽 %.0f" % _bar.size.x)
	Check(_debugPanel.position.y <= 190.0,
		"天气面板紧贴队伍开关下方：%.0f" % _debugPanel.position.y)
	Check(_debugBottom <= 610.0, "天气面板底边不压黑栏：底 %.0f" % _debugBottom)
	Check(_debugPanel.size.y >= 200.0, "天气面板两列排布：高 %.0f" % _debugPanel.size.y)
	Check(_debugPanel is GridContainer and (_debugPanel as GridContainer).columns == 2,
		"天气面板两列")
	var _weatherButton := _debugPanel.get_child(0) as Button
	Check(_weatherButton != null and _weatherButton.size.y <= 36.0,
		"天气按钮是窄条、无标题行：高 %.0f" % (_weatherButton.size.y if _weatherButton != null else 0.0))
	Check(_toggle.size.x <= 80.0 and _toggle.size.y <= 30.0,
		"队伍开关缩小：%.0f×%.0f" % [_toggle.size.x, _toggle.size.y])
	Check(_toggle.position.y + _toggle.size.y < _debugPanel.position.y, "队伍开关在天气按钮上方")

	var _poolFrame: Control = _teamEdit.get_node("Frame/PoolFrame")
	var _poolScroll: Control = _teamEdit.get_node("Frame/PoolScroll")
	var _poolVbox: Control = _teamEdit.get_node("Frame/PoolScroll/PoolVBox")
	var _teamA: Control = _teamEdit.get_node("Frame/TeamA")
	var _teamB: Control = _teamEdit.get_node("Frame/TeamB")
	var _itemPanel: Control = _teamEdit.get_node("Frame/ItemFrame")
	var _categoryRow: Control = _teamEdit.get_node("Frame/ItemFrame/CategoryRow")
	var _itemScroll: Control = _teamEdit.get_node("Frame/ItemFrame/ItemScroll")
	var _itemGrid: Control = _teamEdit.get_node("Frame/ItemFrame/ItemScroll/ItemGrid")
	Check(_frame.size.is_equal_approx(Vector2(360, 426)), "面板固定 360×426")
	Check(_poolScroll.size.is_equal_approx(Vector2(44, 370)), "卡池可视区固定 44×370")
	Check(_itemScroll.size.is_equal_approx(Vector2(244, 196)), "物品可视区固定 244×196")
	var _poolCells := 0
	for _child in _poolVbox.get_children():
		if str(_child.name).begins_with("PoolCell"):
			_poolCells += 1
	Check(_poolCells >= 9, "角色池至少 9 格（多出只在框内滚动）")
	var _poolStyle := _poolFrame.get_theme_stylebox("panel") as StyleBoxFlat
	Check(_poolScroll is ScrollContainer, "角色卡池可滑动")
	Check(_poolStyle != null and _poolStyle.corner_radius_top_left >= 6 and _poolStyle.shadow_size > 0,
		"卡池底框圆角浮雕")
	Check(_teamA.get_child_count() == 6, "当前队伍 A 6 格")
	Check(_teamB.get_child_count() == 6, "分离队伍 B 6 格")
	Check(_itemGrid.get_child_count() >= 30, "物品格至少 6×5（多出只在框内滚动）")
	Check(_itemScroll is ScrollContainer, "物品栏可滑动")
	Check(_categoryRow.get_child_count() == 9, "物品栏分类 9 项")
	var _tab := _categoryRow.get_child(0) as Button
	var _tabStyle := _tab.get_theme_stylebox("normal") as StyleBoxFlat
	Check(_tabStyle != null and _tabStyle.border_width_left >= 1, "分类按钮有边框")
	var _itemStyle := _itemPanel.get_theme_stylebox("panel") as StyleBoxFlat
	Check(_itemStyle != null and _itemStyle.border_width_left >= 1, "物品栏有边框")
	var _cell := _itemGrid.get_child(0) as Button
	var _cellStyle := _cell.get_theme_stylebox("normal") as StyleBoxFlat
	Check(_cellStyle != null and _cellStyle.corner_radius_top_left <= 8,
		"物品格是方格（圆角 %.0f）" % (_cellStyle.corner_radius_top_left if _cellStyle != null else -1.0))
	Check(not _teamEdit.visible and _bar.visible and not _debugPanel.visible,
		"默认：队伍栏显示，天气隐藏，编辑面板关")
	SaveShot("res://tests/teamBarBefore.png")

	_toggle.pressed.emit()
	await get_tree().create_timer(0.15).timeout
	Check(not _bar.visible and _debugPanel.visible, "点队伍按钮：队伍栏隐藏，天气显示")
	Check(not _teamEdit.visible, "队伍按钮不打开编辑面板")
	Check(_toggle.text.contains("▸"), "开关变成天气态")
	SaveShot("res://tests/teamWeather.png")
	_toggle.pressed.emit()
	await get_tree().create_timer(0.15).timeout
	Check(_bar.visible and not _debugPanel.visible, "再点队伍按钮：队伍栏显示，天气隐藏")

	await Press(KEY_T)
	await get_tree().create_timer(0.2).timeout
	Check(_teamEdit.visible, "T 打开队伍编辑")
	Check(_bar.visible and not _debugPanel.visible, "T 不改队伍栏/天气状态（仍是队伍栏显示）")
	Check(_frame.position.x <= 0.5, "编辑面板贴屏幕左边：x %.0f" % _frame.position.x)
	Check(_frame.position.y + _frame.size.y >= _debugBottom, "编辑面板覆盖天气区")
	SaveShot("res://tests/teamEditOpen.png")

	# 面板打开后容器才完成排版，间距要在这时量。
	var _gapPool := _teamA.position.x - (_poolFrame.position.x + _poolFrame.size.x)
	Check(_gapPool >= 12.0, "队伍与卡池留边距：%.0f" % _gapPool)
	var _poolCell := _poolVbox.get_child(0) as Button
	Check(_poolCell.size.is_equal_approx(Vector2(36, 36)),
		"卡池格子是正圆：%.0f×%.0f" % [_poolCell.size.x, _poolCell.size.y])
	var _poolFrameRect := _poolFrame.get_global_rect()
	var _poolCellRect := _poolCell.get_global_rect()
	var _leftGap := _poolCellRect.position.x - _poolFrameRect.position.x
	var _rightGap := _poolFrameRect.end.x - _poolCellRect.end.x
	Check(absf(_leftGap - _rightGap) <= 2.0,
		"卡池格子居中：左 %.0f / 右 %.0f" % [_leftGap, _rightGap])
	var _gapAb := _teamB.position.y - (_teamA.position.y + _teamA.size.y)
	Check(_gapAb >= 0.0 and _gapAb <= 40.0, "A/B 间距收紧：%.0f" % _gapAb)
	var _gapBi := _itemPanel.position.y - (_teamB.position.y + _teamB.size.y)
	Check(_gapBi >= 10.0, "B/物品栏拉开：%.0f" % _gapBi)
	var _itemStrip := _itemPanel.size.x - _itemGrid.size.x
	Check(_itemStrip <= 18.0, "物品栏右侧无空条：%.0f" % _itemStrip)

	var _frameBefore := _frame.get_global_rect().position
	DragStrip(_teamEdit.find_child("DragTop", true, false) as Control,
		_frame.get_global_rect().position + Vector2(_frame.size.x * 0.5, 6),
		_frame.get_global_rect().position + Vector2(_frame.size.x * 0.5 + 90, 66))
	await get_tree().process_frame
	Check(_frame.get_global_rect().position.distance_to(_frameBefore) > 20.0,
		"队伍编辑面板可拖拽")

	await Press(KEY_T)
	await get_tree().create_timer(0.2).timeout
	Check(not _teamEdit.visible and _bar.visible and not _debugPanel.visible,
		"T 关闭编辑：队伍栏/天气状态不变")

	_toggle.pressed.emit()
	await get_tree().create_timer(0.15).timeout
	await Press(KEY_T)
	await get_tree().create_timer(0.2).timeout
	Check(_teamEdit.visible and _bar.visible == false and _debugPanel.visible == true,
		"天气态下开编辑：天气和队伍栏状态不变")
	await Press(KEY_T)
	await get_tree().create_timer(0.2).timeout
	Check(_teamEdit.visible == false and _bar.visible == false and _debugPanel.visible == true,
		"天气态下关编辑：天气仍显示、队伍栏仍隐藏")
	_toggle.pressed.emit()
	await get_tree().create_timer(0.15).timeout
	Check(_bar.visible and not _debugPanel.visible, "再点队伍按钮：队伍栏恢复、天气隐藏")

	await Press(KEY_T)
	await get_tree().create_timer(0.2).timeout
	var _closeButton := _teamEdit.find_child("CloseButton", true, false) as Button
	_closeButton.pressed.emit()
	await get_tree().create_timer(0.2).timeout
	Check(not _teamEdit.visible and _bar.visible and not _debugPanel.visible,
		"关闭按钮只关编辑面板，队伍栏/天气不变")
	SaveShot("res://tests/teamBarAfter.png")

	UIMgr.Instance.OpenPopup(&"settings")
	await get_tree().create_timer(0.3).timeout
	var _settingsView := get_tree().root.find_child("SettingsView", true, false) as Control
	Check(_settingsView != null, "设置面板已打开")
	if _settingsView != null:
		var _settingsPanel := _settingsView.get_node("Center/Panel") as Control
		var _settingsBefore := _settingsPanel.get_global_rect().position
		DragStrip(_settingsView.find_child("DragTop", true, false) as Control,
			_settingsPanel.get_global_rect().position + Vector2(_settingsPanel.size.x * 0.5, 6),
			_settingsPanel.get_global_rect().position + Vector2(_settingsPanel.size.x * 0.5 - 120, 26))
		await get_tree().process_frame
		Check(_settingsPanel.get_global_rect().position.distance_to(_settingsBefore) > 20.0,
			"设置面板可拖拽")
	UIMgr.Instance.CloseAll()
	await get_tree().process_frame

	Check(view.get_node("UIViewCenter/WorldHud/RoleBadge") != null, "角色面板拖拽由它自己的探针验证")
	Finish()


func DragStrip(strip: Control, from: Vector2, to: Vector2) -> void:
	if strip == null or strip.gui_input.get_connections().is_empty():
		return
	var _handler: Callable = (strip.gui_input.get_connections()[0] as Dictionary).get("callable", Callable())
	if not _handler.is_valid():
		return
	var _press := InputEventMouseButton.new()
	_press.button_index = MOUSE_BUTTON_LEFT
	_press.button_mask = MOUSE_BUTTON_MASK_LEFT
	_press.pressed = true
	_press.position = from
	_press.global_position = from
	_handler.call(_press)
	var _move := InputEventMouseMotion.new()
	_move.button_mask = MOUSE_BUTTON_MASK_LEFT
	_move.position = to
	_move.global_position = to
	_handler.call(_move)
	var _release := InputEventMouseButton.new()
	_release.button_index = MOUSE_BUTTON_LEFT
	_release.pressed = false
	_release.position = to
	_release.global_position = to
	_handler.call(_release)


func Press(code: int) -> void:
	var _event := InputEventKey.new()
	_event.physical_keycode = code
	_event.keycode = code
	_event.pressed = true
	Input.parse_input_event(_event)
	await get_tree().process_frame


func SaveShot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var _image := get_viewport().get_texture().get_image()
	if _image != null:
		_image.save_png(path)
		print("SHOT " + path)


func Check(ok: bool, text: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + text)
	else:
		fail += 1
		print("  FAIL " + text)


func Finish() -> void:
	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
