extends Node




var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/uiSkillOffSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "uiSkillOffSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.SetValue("settings/skillConfirm", false)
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
		"title": "技能关闭确认试炼",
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
	var _wolf: Dictionary = {}
	for _candidate in _runtime.Units:
		if str(_candidate.get("side", "")) == "red":
			_wolf = _candidate
			break
	Check(not _wolf.is_empty(), "找到敌方单位")
	var _confirmToggle := _view.find_child("SkillConfirmToggle", true, false) as CheckButton
	Check(_confirmToggle != null and not _confirmToggle.button_pressed, "读取存档后开关保持关闭")
	_board.emit_signal("CellClicked", Vector2i(9, 4))
	await get_tree().create_timer(1.6).timeout
	var _skillsBox := _view.find_child("SkillsBox", true, false)
	var _flameButton: Button = null
	for _child in _skillsBox.get_children():
		if not (_child is Button):
			continue
		for _label in (_child as Node).find_children("*", "Label", true, false):
			if str((_label as Label).text).contains("烈焰斩"):
				_flameButton = _child as Button
				break
		if _flameButton != null:
			break
	Check(_flameButton != null, "技能按钮「烈焰斩」存在")
	if _flameButton == null:
		Finish()
		return
	var _wolfBefore := float(_wolf.get("hp", 0.0))
	_flameButton.pressed.emit()
	await get_tree().create_timer(0.2).timeout
	Check((_board.get("TargetCells") as Dictionary).has(Vector2i(10, 4)), "目标格已点亮")
	_board.emit_signal("CellClicked", Vector2i(10, 4))
	await get_tree().create_timer(1.6).timeout
	var _dialog := get_tree().root.find_child("ConfirmView", true, false)
	Check(_dialog == null, "开关关闭时不弹确定框")
	Check((_board.get("SelectedCells") as Dictionary).is_empty(), "开关关闭时不标紫")
	var _wolfAfter := float(_wolf.get("hp", 0.0))
	Check(_wolfAfter < _wolfBefore, "点格直接释放（%.0f -> %.0f）" % [_wolfBefore, _wolfAfter])
	Finish()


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
