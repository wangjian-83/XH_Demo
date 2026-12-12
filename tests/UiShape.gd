extends Node

## 界面形状链：注入方阵技能 -> 点技能 -> 点亮基点格 -> 点基点 -> 多个敌人同时掉血。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/UiShape.tscn

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/uiShapeSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "uiShapeSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	Check(await Kernel.Boot(), "Kernel.boot")
	var _skills: Dictionary = (Kernel.GetService("skills") as SkillService).all()
	_skills["tShapeUi"] = {
		"id": "tShapeUi", "name": "测试方阵", "desc": "形状测试",
		"category": "special", "target": "enemy", "targetSide": "enemy",
		"shape": "rect", "aoeRadius": 2, "gridRange": 9,
		"maxTargets": 9, "minRange": 0, "maxRange": 9,
		"power": 1.0, "flat": 0.0, "cooldown": 0, "tags": ["attack"],
		"effects": [{"type": "trueDamage", "ratio": 1.0, "flat": 0}],
	}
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
		"skills": [{"id": "tShapeUi", "level": 1}],
		"skillMods": [],
		"triggers": [],
		"statuses": {},
		"cooldowns": {},
	}]
	var _battle: BattleService = Kernel.GetService("battle")
	_battle.StartBattle({
		"title": "形状试炼",
		"enemies": ["白泽", "白泽", "白泽"],
		"level": 1,
		"loot": "battleCommon",
		"lootCount": 1,
		"seed": 11,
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
	var _hero: Dictionary = _runtime.ByUid["hero:trial"]
	var _reds: Array = []
	for _unit in _runtime.Units:
		if str(_unit.get("side", "")) == "red":
			_reds.append(_unit)
	Check(_reds.size() == 3, "3 个敌人上场")
	if _reds.size() != 3:
		Finish()
		return
	_runtime.Occupied.clear()
	_hero["pos"] = Vector2i(2, 4)
	_runtime.Occupy(_hero)
	var _rows := [2, 4, 6]
	for _i in range(_reds.size()):
		var _wolf: Dictionary = _reds[_i]
		_wolf["pos"] = Vector2i(9, int(_rows[_i]))
		_runtime.Occupy(_wolf)
	_board.UpdateTokens(_runtime.GetState().get("units", []))
	var _hpBefore: Dictionary = {}
	for _wolf in _reds:
		_hpBefore[str(_wolf.get("uid", ""))] = float(_wolf.get("hp", 0.0))
	var _skillsBox := _view.find_child("SkillsBox", true, false)
	var _button: Button = null
	for _child in _skillsBox.get_children():
		if not (_child is Button):
			continue
		for _label in (_child as Node).find_children("*", "Label", true, false):
			if str((_label as Label).text).contains("测试方阵"):
				_button = _child as Button
				break
		if _button != null:
			break
	Check(_button != null, "技能按钮「测试方阵」存在")
	if _button == null:
		Finish()
		return
	_button.pressed.emit()
	await get_tree().create_timer(0.2).timeout
	var _targets: Dictionary = _board.get("TargetCells")
	Check(_targets.has(Vector2i(9, 4)), "基点格已点亮")
	Check(_runtime.UnitAt(Vector2i(8, 4)).is_empty(), "选一块没有敌人的空地作为施法点")
	_board.emit_signal("CellClicked", Vector2i(8, 4))
	await get_tree().create_timer(0.2).timeout
	var _dialog := get_tree().root.find_child("ConfirmView", true, false)
	Check(_dialog != null and _dialog.visible, "形状技能选点后也弹确定框")
	if _dialog == null:
		Finish()
		return
	(_dialog.find_child("OkButton", true, false) as Button).pressed.emit()
	await get_tree().create_timer(1.6).timeout
	var _hit := 0
	for _wolf in _reds:
		if float(_wolf.get("hp", 0.0)) < float(_hpBefore[str(_wolf.get("uid", ""))]):
			_hit += 1
	Check(_hit == 3, "方阵同时命中 3 个敌人（实际 %d）" % _hit)
	Check(str((_view.find_child("Log", true, false) as RichTextLabel).text).contains("测试方阵"), "战报记录技能名")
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
