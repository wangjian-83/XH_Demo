extends Node

## 点敌方单位只能查看，不能操控：敌方技能按钮/待命全部禁用，按了也不会进入选点。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/UiEnemyClick.tscn

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/uiEnemyClickSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "uiEnemyClickSlot"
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
		"title": "点敌方单位测试",
		"enemies": ["白泽"],
		"level": 1,
		"loot": "battleCommon",
		"lootCount": 1,
		"seed": 7,
		"party": _party,
	})
	await get_tree().create_timer(0.5).timeout
	var _view := get_tree().root.find_child("TacticsView", true, false)
	var _board := _view.find_child("Board", true, false)
	Check(_view != null and _board != null, "战旗界面打开")
	if _view == null or _board == null:
		Finish()
		return
	var _runtime: Variant = _battle.GetRuntime()
	var _hero: Dictionary = _runtime.CurrentUnit()
	Check(str(_hero.get("uid", "")) == "hero:trial", "英雄先手")
	var _wolf: Dictionary = {}
	for _candidate in _runtime.Units:
		if str(_candidate.get("side", "")) == "red":
			_wolf = _candidate
			break
	Check(not _wolf.is_empty(), "找到敌方单位")
	if _wolf.is_empty():
		Finish()
		return
	var _heroToken: Control = (_board.get("_tokens") as Dictionary).get(str(_hero.get("uid", "")))
	Check(_heroToken != null and str(_heroToken.get("OutlineMode")) == "gold", "当前行动角色金色描边")
	var _boardBeforeSize: Vector2 = _board.size
	var _tokenBeforePos: Vector2 = _heroToken.position

	_wolf["statuses"]["burn"] = {"stacks": 2, "duration": 3}
	_board.emit_signal("CellClicked", _wolf.get("pos", Vector2i(-1, -1)))
	await get_tree().create_timer(0.2).timeout
	var _nameLabel := _view.find_child("SelectedName", true, false) as Label
	Check(_nameLabel.text == str(_wolf.get("name", "")), "点敌方单位只查看信息")
	Check(str(_heroToken.get("OutlineMode")) == "gold", "查看敌方时当前角色仍是金边")
	Check(_board.size.is_equal_approx(_boardBeforeSize), "查看敌方时棋盘尺寸不变")
	Check(_heroToken.position.is_equal_approx(_tokenBeforePos), "查看敌方时棋子位置不变")

	var _skillsBox := _view.find_child("SkillsBox", true, false)
	var _enabled := 0
	var _firstRow: Button = null
	for _child in _skillsBox.get_children():
		if _child is Button:
			if _firstRow == null:
				_firstRow = _child as Button
			if not (_child as Button).disabled:
				_enabled += 1
	Check(_enabled == 0, "敌方技能按钮全部不可用")
	var _scroll := _view.find_child("SkillsScroll", true, false) as ScrollContainer
	Check(not _scroll.visible, "查看敌方时技能区隐藏")
	var _skillsTitle := _view.find_child("SkillsTitle", true, false) as Label
	Check(_skillsTitle.visible and _skillsTitle.text == "状态", "查看敌方时标题变成状态")
	var _buffScroll := _view.find_child("BuffScroll", true, false) as ScrollContainer
	Check(_buffScroll.visible, "查看敌方时显示状态方块区")
	var _buffGrid := _view.find_child("BuffGrid", true, false) as GridContainer
	var _burnTile: Button = null
	for _child in _buffGrid.get_children():
		if not (_child is Button):
			continue
		for _label in (_child as Node).find_children("*", "Label", true, false):
			if str((_label as Label).text).contains("灼烧"):
				_burnTile = _child as Button
				break
		if _burnTile != null:
			break
	Check(_burnTile != null, "状态方块显示灼烧")
	if _burnTile != null:
		_burnTile.pressed.emit()
	await get_tree().create_timer(0.1).timeout
	var _desc := _view.find_child("SkillDesc", true, false) as Label
	Check(_desc.text.contains("灼烧") and _desc.text.contains("层数 ×2") and _desc.text.contains("剩余 3 回合"),
		"点状态方块显示详细描述")
	var _waitButton := _view.find_child("WaitButton", true, false) as Button
	Check(not _waitButton.visible and _waitButton.disabled, "查看敌方时待命隐藏")
	var _subLabel := _view.find_child("SelectedSub", true, false) as Label
	Check(_subLabel.text.contains("查看中") and _subLabel.text.contains("敌方"), "面板标明正在查看敌方")
	var _hpText := _view.find_child("HpText", true, false) as Label
	Check(_hpText.text.begins_with("生命"), "显示敌方生命")
	var _statusLabel := _view.find_child("StatusLabel", true, false) as Label
	Check(_statusLabel.text.begins_with("状态："), "显示敌方状态栏")
	if _firstRow != null:
		_firstRow.pressed.emit()
	await get_tree().create_timer(0.2).timeout
	Check((_board.get("TargetCells") as Dictionary).is_empty(), "按敌方技能不会进入选点")
	Check(str(_runtime.CurrentUnit().get("uid", "")) == "hero:trial", "行动单位没变")

	_view.call("InputCancel")
	await get_tree().create_timer(0.2).timeout
	Check((_view.find_child("SelectedName", true, false) as Label).text == str(_hero.get("name", ""))
		and _scroll.visible and _skillsTitle.text == "技能" and not _buffScroll.visible,
		"Esc 回到当前角色并恢复技能区")
	_board.emit_signal("CellClicked", _wolf.get("pos", Vector2i(-1, -1)))
	await get_tree().create_timer(0.2).timeout
	Check((_view.find_child("SelectedName", true, false) as Label).text == str(_wolf.get("name", "")),
		"再次查看敌方")

	_board.emit_signal("CellClicked", _hero.get("pos", Vector2i(-1, -1)))
	await get_tree().create_timer(0.2).timeout
	Check((_view.find_child("SelectedName", true, false) as Label).text == str(_hero.get("name", "")),
		"点回自己恢复面板")
	Check(_scroll.visible and not _buffScroll.visible and _skillsTitle.text == "技能", "点回自己后技能区恢复")
	Check(_waitButton.visible, "点回自己后操作区恢复")
	var _heroEnabled := 0
	for _child in _skillsBox.get_children():
		if _child is Button and not (_child as Button).disabled:
			_heroEnabled += 1
	Check(_heroEnabled > 0, "回到自己后技能按钮恢复可用")

	_board.emit_signal("CellClicked", _wolf.get("pos", Vector2i(-1, -1)))
	await get_tree().create_timer(0.2).timeout
	_board.emit_signal("CellClicked", Vector2i(11, 0))
	await get_tree().create_timer(0.2).timeout
	Check((_view.find_child("SelectedName", true, false) as Label).text == str(_hero.get("name", ""))
		and _scroll.visible, "点空地也能恢复当前单位面板")

	# 查看敌方时点绿色移动格：不许走，只切回当前单位；再点一次才走
	_board.emit_signal("CellClicked", _wolf.get("pos", Vector2i(-1, -1)))
	await get_tree().create_timer(0.2).timeout
	var _beforePos: Vector2i = _hero.get("pos", Vector2i(-1, -1))
	var _moveCell := Vector2i(-1, -1)
	for _rawCell in (_board.get("MoveCells") as Dictionary).keys():
		_moveCell = _rawCell
		break
	Check(_moveCell.x >= 0, "有可移动格")
	if _moveCell.x >= 0:
		MouseClick(_board, _moveCell)
		await get_tree().create_timer(0.2).timeout
		Check(_hero.get("pos", Vector2i(-1, -1)) == _beforePos, "查看敌方时点地面不移动")
		Check((_view.find_child("SelectedName", true, false) as Label).text == str(_hero.get("name", "")),
			"点地面先切回当前单位")
		MouseClick(_board, _moveCell)
		await get_tree().create_timer(1.2).timeout
		Check(_hero.get("pos", Vector2i(-1, -1)) == _moveCell, "选中自己后再点才移动")
	Finish()


func MouseClick(board: Node, cell: Vector2i) -> void:
	var _pos: Vector2 = board.call("CellCenter", cell)
	for _pressed in [true, false]:
		var _event := InputEventMouseButton.new()
		_event.button_index = MOUSE_BUTTON_LEFT
		_event._pressed = _pressed
		_event.position = _pos
		board.call("_gui_input", _event)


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
