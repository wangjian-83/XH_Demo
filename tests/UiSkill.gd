extends Node





var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/uiSkillSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "uiSkillSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	Check(await Kernel.Boot(), "Kernel.boot")
	var _party: Array = [{
		"uid": "hero:trial",
		"heroId": "",
		"name": "试炼剑客",
		"side": "blue",
		"level": 1,
		"atk": 40.0,
		"maxHp": 400.0,
		"hp": 400.0,
		"def": 0.0,
		"speed": 30.0,
		"crit": 0.0,
		"critDamage": 1.5,
		"dodge": 0.0,
		"move": 9,
		"skills": [{"id": 2, "level": 1}, {"id": 1, "level": 1}],
		"skillMods": [],
		"triggers": [],
		"statuses": {},
		"cooldowns": {},
	}]
	var _battle: BattleService = Kernel.GetService("battle")
	_battle.StartBattle({
		"title": "技能试炼",
		"enemies": ["白泽"],
		"level": 1,
		"loot": "battleCommon",
		"lootCount": 1,
		"seed": 7,
		"party": _party,
	})
	await get_tree().create_timer(0.5).timeout
	var _view := get_tree().root.find_child("TacticsView", true, false)
	var _board := _view.find_child("Board", true, false) if _view != null else null
	Check(_view != null and _board != null, "战旗界面打开")
	if _view == null or _board == null:
		Finish()
		return
	var _runtime: Variant = _battle.GetRuntime()
	var _unit: Dictionary = _runtime.CurrentUnit()
	Check(str(_unit.get("uid", "")) == "hero:trial", "试炼剑客先手")
	var _wolf: Dictionary = {}
	for _candidate in _runtime.Units:
		if str(_candidate.get("side", "")) == "red":
			_wolf = _candidate
			break
	Check(not _wolf.is_empty(), "找到敌方单位")
	var _wolfToken: Control = (_board.get("_tokens") as Dictionary).get(str(_wolf.get("uid", "")))
	var _heroToken: Control = (_board.get("_tokens") as Dictionary).get("hero:trial")
	Check(_heroToken != null and str(_heroToken.get("OutlineMode")) == "gold", "当前行动角色金色描边")
	_board.set("HoverCell", _wolf.get("pos", Vector2i(-1, -1)))
	_board.call("RefreshTargetOutline")
	Check(_wolfToken != null and str(_wolfToken.get("OutlineMode")) == "white", "鼠标进入敌人显示白描边")
	Check(str(_heroToken.get("OutlineMode")) == "gold", "悬停敌人时当前角色仍是金边")
	_board.set("HoverCell", Vector2i(-1, -1))
	_board.call("RefreshTargetOutline")
	Check(str(_wolfToken.get("OutlineMode")) == "", "移开取消白描边")
	
	var _startPos: Vector2i = _unit.get("pos", Vector2i(-1, -1))
	var _preButton := SkillButton(_view, "烈焰斩")
	Check(_preButton != null, "开局技能按钮「烈焰斩」存在")
	if _preButton == null:
		Finish()
		return
	_preButton.pressed.emit()
	await get_tree().create_timer(0.2).timeout
	var _startRange: Dictionary = _board.get("TargetCells")
	Check(_startRange.has(_startPos + Vector2i(1, 0)) and _startRange.has(_startPos + Vector2i(0, -1)),
		"没有敌人时也显示技能射程")
	Check(not _startRange.has(_startPos + Vector2i(1, 1)), "射程按菱形，不含斜角")
	Check(_startRange.has(_startPos), "自身格也点亮，可以原地释放")
	(_view.find_child("CancelButton", true, false) as Button).pressed.emit()
	await get_tree().create_timer(0.2).timeout
	MouseClick(_board, Vector2i(9, 4))
	await get_tree().create_timer(1.6).timeout
	Check(_runtime.UnitByUid("hero:trial").get("pos") == Vector2i(9, 4), "走到敌人旁边")
	var _flameButton := SkillButton(_view, "烈焰斩")
	Check(_flameButton != null, "技能按钮「烈焰斩」存在")
	if _flameButton == null:
		Finish()
		return
	Check(not _flameButton.disabled, "技能按钮可用")
	var _wolfBefore := float(_wolf.get("hp", 0.0))
	var _confirmToggle := _view.find_child("SkillConfirmToggle", true, false) as CheckButton
	Check(_confirmToggle != null and _confirmToggle.button_pressed, "技能释放确认开关默认打开")
	_flameButton.pressed.emit()
	await get_tree().create_timer(0.2).timeout
	var _targets: Dictionary = _board.get("TargetCells")
	Check(_targets.has(Vector2i(10, 4)), "目标格已点亮")
	var _wolfCells: Array = _runtime.UnitCells(_wolf)
	_board.set("HoverCell", _wolf.get("pos", Vector2i(-1, -1)))
	_board.call("RefreshTargetOutline")
	var _redCells: Dictionary = _board.get("TargetRedCells")
	var _allRed := true
	for _rawCell in _wolfCells:
		if not _redCells.has(_rawCell):
			_allRed = false
	Check(_allRed and _redCells.size() == _wolfCells.size(),
		"悬停目标时它的每一格都红高亮（%d 格）" % _wolfCells.size())
	_board.set("HoverCell", Vector2i(-1, -1))
	_board.call("RefreshTargetOutline")
	Check((_board.get("TargetRedCells") as Dictionary).is_empty(), "移开目标后红格取消")
	
	var _sameButton := SkillButton(_view, "烈焰斩")
	Check(_sameButton != null, "选点阶段还能找到同一个技能")
	if _sameButton != null:
		_sameButton.pressed.emit()
	await get_tree().create_timer(0.2).timeout
	var _selfDialog := get_tree().root.find_child("ConfirmView", true, false)
	Check(_selfDialog != null and _selfDialog.visible, "再点同一个技能弹原地确认框")
	Check((_board.get("SelectedCells") as Dictionary).has(Vector2i(9, 4)), "原地释放基点是自身格")
	if _selfDialog != null:
		(_selfDialog.find_child("CancelButton", true, false) as Button).pressed.emit()
	await get_tree().create_timer(0.2).timeout
	
	_view.call("InputCastInPlace")
	await get_tree().create_timer(0.2).timeout
	var _keyDialog := get_tree().root.find_child("ConfirmView", true, false)
	Check(_keyDialog != null and _keyDialog.visible, "空格弹原地确认框")
	Check((_board.get("SelectedCells") as Dictionary).has(Vector2i(9, 4)), "空格原地基点也是自身格")
	if _keyDialog != null:
		(_keyDialog.find_child("CancelButton", true, false) as Button).pressed.emit()
	await get_tree().create_timer(0.2).timeout
	Check((_board.get("TargetCells") as Dictionary).has(Vector2i(10, 4)), "原地取消后仍在选点")
	
	var _press := InputEventMouseButton.new()
	_press.button_index = MOUSE_BUTTON_LEFT
	_press.pressed = true
	_press.position = _board.call("CellCenter", Vector2i(9, 3))
	_board.call("_gui_input", _press)
	var _releaseOut := InputEventMouseButton.new()
	_releaseOut.button_index = MOUSE_BUTTON_LEFT
	_releaseOut.pressed = false
	_releaseOut.position = _board.call("CellCenter", Vector2i(0, 0))
	_board.call("_gui_input", _releaseOut)
	await get_tree().create_timer(0.2).timeout
	Check(get_tree().root.find_child("ConfirmView", true, false) == null, "按下后拖出射程抬起算取消")
	Check((_board.get("TargetCells") as Dictionary).has(Vector2i(10, 4)), "取消后仍停在选点")
	Check((_board.get("HoverCell") as Vector2i) == Vector2i(-1, -1), "松开后取消悬停高亮")
	MouseClick(_board, Vector2i(9, 3))
	await get_tree().create_timer(0.2).timeout
	var _emptyDialog := get_tree().root.find_child("ConfirmView", true, false)
	Check(_emptyDialog != null and _emptyDialog.visible, "点射程内的空格也能确认")
	Check((_board.get("SelectedCells") as Dictionary).has(Vector2i(9, 3)), "空格也被标成当前攻击点")
	if _emptyDialog != null:
		(_emptyDialog.find_child("CancelButton", true, false) as Button).pressed.emit()
	await get_tree().create_timer(0.2).timeout
	Check(is_equal_approx(float(_wolf.get("hp", 0.0)), _wolfBefore), "取消空格确认后不释放")
	Check((_board.get("TargetCells") as Dictionary).has(Vector2i(10, 4)), "取消后仍在选点")
	MouseClick(_board, Vector2i(10, 4))
	await get_tree().create_timer(0.2).timeout
	Check((_board.get("SelectedCells") as Dictionary).has(Vector2i(10, 4)), "点中的攻击点已标紫")
	Check(str(_wolfToken.get("OutlineMode")) == "red", "选中的技能目标显示红描边")
	Check((_board.get("TargetRedCells") as Dictionary).size() == _wolfCells.size(), "选中目标时它的每一格也红高亮")
	Check(str(_heroToken.get("OutlineMode")) == "gold", "选中目标时当前角色仍是金边")
	var _dialog := get_tree().root.find_child("ConfirmView", true, false)
	Check(_dialog != null and _dialog.visible, "弹出确定攻击点对话框")
	if _dialog == null:
		Finish()
		return
	(_dialog.find_child("CancelButton", true, false) as Button).pressed.emit()
	await get_tree().create_timer(0.2).timeout
	Check(is_equal_approx(float(_wolf.get("hp", 0.0)), _wolfBefore), "取消后不释放，敌人血量不变")
	Check((_board.get("SelectedCells") as Dictionary).is_empty(), "取消后紫标消失")
	Check(str(_wolfToken.get("OutlineMode")) == "", "取消后红描边取消")
	Check((_board.get("TargetCells") as Dictionary).has(Vector2i(10, 4)), "取消后仍在选点，目标格还亮着")
	MouseClick(_board, Vector2i(10, 4))
	await get_tree().create_timer(0.2).timeout
	var _dialog2 := get_tree().root.find_child("ConfirmView", true, false)
	Check(_dialog2 != null and _dialog2.visible, "重新选点再次弹出对话框")
	if _dialog2 == null:
		Finish()
		return
	_wolf["hp"] = 10.0
	(_dialog2.find_child("OkButton", true, false) as Button).pressed.emit()
	await get_tree().create_timer(1.6).timeout
	var _wolfAfter := float(_wolf.get("hp", 0.0))
	Check(_wolfAfter < _wolfBefore, "技能命中后敌人掉血（%.0f -> %.0f）" % [_wolfBefore, _wolfAfter])
	Check(_wolfAfter <= 0.0, "敌人被击杀")
	Check(not (_board.get("_tokens") as Dictionary).has(str(_wolf.get("uid", ""))), "死亡棋子已从棋盘移除")
	var _logText := str((_view.find_child("Log", true, false) as RichTextLabel).text)
	Check(_logText.contains("烈焰斩"), "战报记录技能名")
	if _confirmToggle != null:
		_confirmToggle.button_pressed = false
		Check(Kernel.Saves.GetValue("settings/skillConfirm", true) == false, "开关状态写进存档设置")
	Finish()


func MouseClick(board: Node, cell: Vector2i) -> void:
	var _pos: Vector2 = board.call("CellCenter", cell)
	for _pressed in [true, false]:
		var _event := InputEventMouseButton.new()
		_event.button_index = MOUSE_BUTTON_LEFT
		_event._pressed = _pressed
		_event.position = _pos
		board.call("_gui_input", _event)


func SkillButton(view: Node, keyword: String) -> Button:
	var _skillsBox := view.find_child("SkillsBox", true, false)
	for _child in _skillsBox.get_children():
		if not (_child is Button):
			continue
		for _label in (_child as Node).find_children("*", "Label", true, false):
			if str((_label as Label).text).contains(keyword):
				return _child as Button
	return null


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func Finish() -> void:
	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
