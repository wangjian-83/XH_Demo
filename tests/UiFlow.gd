extends Node

## 界面链验证：发起战斗 -> 战旗界面 -> 每个我方回合点待命 -> 敌方 AI 打完 -> 结算 -> 关闭。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/UiFlow.tscn

var passCount := 0
var fail := 0
var battleResult: Dictionary = {}


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/uiFlowSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "uiFlowSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "Kernel.boot")
	Kernel.Events.Subscribe(Topics.BATTLE_FINISHED, OnBattleFinished, 0, false, self)
	Kernel.Events.Dispatch(Topics.BATTLE_REQUESTED, {
		"title": "荒村试炼",
		"enemies": ["白泽", "白泽", "妖蛮"],
		"level": 1,
		"loot": "battleCommon",
		"lootCount": 1,
		"seed": Time.get_ticks_usec(),
		"source": "probe",
	})
	await get_tree().process_frame
	await get_tree().process_frame
	var _ui: UIService = Kernel.GetService("ui")
	Check(_ui != null and _ui.IsModalOpen(), "战旗界面已压栈")
	var _view := get_tree().root.find_child("TacticsView", true, false)
	Check(_view != null, "战旗界面节点存在")
	if _view == null:
		Finish()
		return
	var _board := _view.find_child("Board", true, false)
	var _battleService: BattleService = Kernel.GetService("battle")
	var _runtime: Variant = _battleService.GetRuntime()
	var _expectedUnits: int = (_runtime.GetState().get("units", []) as Array).size()
	Check(_board != null and _board.get_child_count() >= _expectedUnits + 1,
		"战场棋子已生成（%d 个 / 单位 %d）" % [
			_board.get_child_count() if _board != null else 0, _expectedUnits])
	var _waitButton := _view.find_child("WaitButton", true, false) as Button
	var _overlay := _view.find_child("ResultOverlay", true, false) as Control
	var _resultButton := _view.find_child("ResultButton", true, false) as Button
	Check(_waitButton != null, "待命按钮存在")
	Check(_overlay != null and _resultButton != null, "结算层存在")
	if _waitButton == null or _overlay == null or _resultButton == null:
		Finish()
		return
	var _unit: Dictionary = _runtime.CurrentUnit()
	if not _unit.is_empty():
		var _cells: Array = _runtime.ReachableCells(_unit)
		Check(not _cells.is_empty(), "当前单位有可走格子（%d）" % _cells.size())
		if not _cells.is_empty():
			var _cell: Vector2i = _cells[mini(4, _cells.size() - 1)]
			var _uid := str(_unit.get("uid", ""))
			var _before: Vector2 = _board.call("TokenPosition", _uid)
			_board.emit_signal("CellClicked", _cell)
			await get_tree().create_timer(1.1).timeout
			var _after: Vector2 = _board.call("TokenPosition", _uid)
			var _size: Vector2i = _runtime.UnitSize(_unit)
			var _expected: Vector2 = _board.call("BlockCenter", _cell, _size) - Vector2(44, 82)
			Check(_after.distance_to(_before) > 10.0, "棋子位置随移动变化")
			Check(_after.distance_to(_expected) < 2.0, "棋子落在目标格（偏差 %.1f）" % _after.distance_to(_expected))
	var _aiToggle := _view.find_child("AiToggle", true, false) as CheckButton
	Check(_aiToggle != null, "AI 接管开关存在")
	if _aiToggle != null:
		Check(not _aiToggle.button_pressed, "AI 接管默认关闭")
		_aiToggle.button_pressed = true
	var _deadline := Time.get_ticks_msec() + 120000
	while not _overlay.visible and Time.get_ticks_msec() < _deadline:
		await get_tree().create_timer(0.2).timeout
		if _overlay.visible:
			break
		if not _waitButton.disabled:
			_waitButton.pressed.emit()
	Check(_overlay.visible, "战斗在 120 秒内结算")
	Check(not battleResult.is_empty(), "收到 BATTLE_FINISHED 事件")
	if not battleResult.is_empty():
		Check(battleResult.has("victory"), "结果含 victory 字段（%s）" % ("胜利" if bool(battleResult.get("victory", false)) else "战败"))
		Check(battleResult.has("partyAfter"), "结果含战后队伍快照")
	if _overlay.visible:
		_resultButton.pressed.emit()
	var _deadline2 := Time.get_ticks_msec() + 5000
	while _ui != null and _ui.IsModalOpen() and Time.get_ticks_msec() < _deadline2:
		await get_tree().create_timer(0.1).timeout
	Check(_ui == null or not _ui.IsModalOpen(), "战后 UI 栈已清空")
	Finish()


func OnBattleFinished(payload: Variant) -> void:
	if payload is Dictionary:
		battleResult = payload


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
