extends UIView





@onready var sceneCenter: Control = %SceneCenter

@onready var otherCenter: Control = %OtherCenter

@onready var uiCenter: Control = %UIViewCenter

@onready var boardHolder: Control = %BoardHolder

@onready var bgTexture: TextureRect = %BgTexture

@onready var titleLabel: Label = %Title

@onready var roundLabel: Label = %Round

@onready var turnBar: HBoxContainer = %TurnBar

@onready var board: BattleGridBoard = %Board

@onready var selectedName: Label = %SelectedName

@onready var selectedSub: Label = %SelectedSub

@onready var hpBar: ProgressBar = %HpBar

@onready var hpText: Label = %HpText

@onready var mpBar: ProgressBar = %MpBar

@onready var mpText: Label = %MpText

@onready var statusLabel: Label = %StatusLabel

@onready var skillsScroll: ScrollContainer = %SkillsScroll

@onready var skillsBox: VBoxContainer = %SkillsBox

@onready var itemButton: Button = %ItemButton

@onready var buffScroll: ScrollContainer = %BuffScroll

@onready var buffGrid: GridContainer = %BuffGrid

@onready var skillDesc: Label = %SkillDesc

@onready var skillsTitle: Label = %SkillsTitle

@onready var cancelButton: Button = %CancelButton

@onready var waitButton: Button = %WaitButton

@onready var aiToggle: CheckButton = %AiToggle

@onready var confirmToggle: CheckButton = %SkillConfirmToggle

@onready var logLabel: RichTextLabel = %Log

@onready var resultOverlay: Control = %ResultOverlay

@onready var resultTitle: Label = %ResultTitle

@onready var resultSummary: Label = %ResultSummary

@onready var rewardsLabel: Label = %Rewards

@onready var resultButton: Button = %ResultButton


@warning_ignore("shadowed_global_identifier")
const BATTLE_VIEW_LOGIC := preload("res://Assets/Scripts/Battle/BattleViewLogic.gd")

const BATTLE_INPUT := preload("res://Assets/Scripts/Battle/BattleInput.gd")

const ITEM_RULES := preload("res://Assets/Scripts/Battle/BattleItemRules.gd")

const DEFEAT_SCENE := preload("res://Assets/Resources/UI/Battle/BattleDefeat.tscn")

const REVIVE_FEATHER := "羽毛"


var service: BattleService

var runtime: GridBattle

var busy := true

var phase := "idle"

var targetSkill := ""

var targetItem := ""

var pendingCast: Dictionary = {}

var panelUnitUid := ""

var pinnedDesc := ""

var logLines: Array = []
# 战报跟随状态：用户调整时停自动；拖回最底部（跟到最新）再恢复 .
var logAutoFollow := true
var logScrollGuard := false
var logDirty := false
var logFlushQueued := false

var finished := false

var aiTakeover := false

var defeatOverlay: Control = null

var defeatReviveBusy := false



func _ready() -> void:
	if boardHolder != null:
		boardHolder.resized.connect(SyncBoardRect)
	resized.connect(SyncBoardRect)
	logLabel.scroll_following = false
	logLabel.gui_input.connect(OnLogGuiInput)
	var _logBar := logLabel.get_v_scroll_bar()
	if _logBar != null:
		_logBar.gui_input.connect(OnLogBarGuiInput)
		_logBar.value_changed.connect(OnLogScrollChanged)



func SyncBoardRect() -> void:
	if board == null or boardHolder == null or sceneCenter == null:
		return
	board.position = boardHolder.global_position - sceneCenter.global_position
	board.size = boardHolder.size



func OnOpen() -> void:
	service = Args.get("service") as BattleService
	if service == null:
		Close()
		return
	runtime = service.GetRuntime() as GridBattle
	if runtime == null:
		Close()
		return
	titleLabel.text = service.GetTitle()
	LoadBackground()
	StyleBars()
	StyleSkillScroll()
	board.CellClicked.connect(OnCellClicked)
	board.CellRightClicked.connect(OnCellRightClicked)
	cancelButton.pressed.connect(CancelTargeting)
	itemButton.pressed.connect(OnItemButtonPressed)
	waitButton.pressed.connect(OnWaitPressed)
	aiToggle.button_pressed = false
	aiToggle.toggled.connect(OnAiToggle)
	confirmToggle.set_pressed_no_signal(bool(Kernel.Saves.GetValue("settings/skillConfirm", true)))
	confirmToggle.toggled.connect(OnConfirmToggle)
	resultButton.pressed.connect(OnResultClose)
	cancelButton.hide()
	var _inputUnit := BATTLE_INPUT.new()
	_inputUnit.name = "BattleInput"
	otherCenter.add_child(_inputUnit)
	AppendLog("战斗开始")
	await get_tree().process_frame
	SyncBoardRect()
	board.BuildTokens(runtime.GetState().get("units", []))
	RefreshState()
	await Begin()



func Begin() -> void:
	busy = true
	await PlayEvents(runtime.Start())
	await AfterTurn()



func AfterTurn() -> void:
	targetItem = ""
	if runtime.IsFinished():
		ShowResult()
		return
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty():
		ShowResult()
		return
	RefreshState()
	if str(_unit.get("side", "")) == "blue":
		if aiTakeover:
			phase = "ai"
			busy = true
			board.SetMoveCells({})
			board.SetTargetCells({})
			board.SetTargetFootprints([])
			board.SetCurrentCells(runtime.UnitCells(_unit), FrameColorFor(_unit))
			cancelButton.hide()
			UpdatePanel(_unit)
			await get_tree().create_timer(0.25).timeout
			await AutoTurn(_unit)
			return
		phase = "move"
		busy = false
		board.SetMoveCells(MoveCells(_unit))
		board.SetTargetCells({})
		board.SetTargetFootprints([])
		board.SetCurrentCells(runtime.UnitCells(_unit), FrameColorFor(_unit))
		UpdatePanel(_unit)
	else:
		phase = "enemy"
		busy = true
		board.SetMoveCells({})
		board.SetTargetCells({})
		board.SetTargetFootprints([])
		board.SetCurrentCells(runtime.UnitCells(_unit), FrameColorFor(_unit))
		UpdatePanel(_unit)
		await get_tree().create_timer(0.45).timeout
		await AutoTurn(_unit)



func OnAiToggle(pressed: bool) -> void:
	aiTakeover = pressed
	if not pressed or busy or finished or runtime.IsFinished():
		return
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty() or str(_unit.get("side", "")) != "blue":
		return
	if phase == "target" or phase == "itemTarget":
		CancelTargeting()
	phase = "ai"
	busy = true
	board.ClearHighlights()
	board.SetCurrentCells(runtime.UnitCells(_unit), FrameColorFor(_unit))
	UpdatePanel(_unit)
	await AutoTurn(_unit)



func AutoTurn(unit: Dictionary) -> void:
	busy = true
	var _plan := runtime.AiPlan(unit)
	match str(_plan.get("action", "wait")):
		"skill":
			await PlayEvents(runtime.UseSkill(str(_plan.get("skillId", "")),
				str(_plan.get("targetUid", "")), _plan.get("targetCell", Vector2i(-1, -1))))
		"moveThenSkill":
			await PlayEvents(runtime.MoveCurrent(_plan.get("cell", Vector2i(-1, -1))))
			if not runtime.IsFinished():
				await PlayEvents(runtime.UseSkill(str(_plan.get("skillId", "")),
					str(_plan.get("targetUid", "")), _plan.get("targetCell", Vector2i(-1, -1))))
		"move":
			await PlayEvents(runtime.MoveCurrent(_plan.get("cell", Vector2i(-1, -1))))
		"useItem":
			
			await PlayEvents(runtime.UseItem(str(_plan.get("itemId", "")),
				str(_plan.get("targetUid", ""))))
		_:
			await get_tree().create_timer(0.2).timeout
	if runtime.IsFinished():
		ShowResult()
		return
	await get_tree().create_timer(0.15).timeout
	await PlayEvents(runtime.EndTurn())
	await AfterTurn()



func OnCellClicked(cell: Vector2i) -> void:
	if busy or finished or runtime.IsFinished():
		return
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty() or str(_unit.get("side", "")) != "blue":
		return
	if phase == "itemTarget":
		if not board.TargetCells.has(cell):
			return
		var _itemTarget := runtime.UnitAt(cell)
		await UseItem(targetItem, str(_itemTarget.get("uid", "")), cell)
		return
	if phase == "target":
		if not board.TargetCells.has(cell):
			return
		if confirmToggle.button_pressed:
			BeginTargetConfirm(cell)
			return
		var _target := runtime.UnitAt(cell)
		await Cast(targetSkill, str(_target.get("uid", "")), cell)
		return
	if phase == "move":
		var _moveCurrent := runtime.CurrentUnit()
		var _moveUid := str(_moveCurrent.get("uid", ""))
		if board.MoveCells.has(cell):
			
			if _moveUid.is_empty() or panelUnitUid != _moveUid:
				if not _moveCurrent.is_empty():
					UpdatePanel(_moveCurrent)
				return
			busy = true
			board.ClearHighlights()
			await PlayEvents(runtime.MoveCurrent(cell))
			phase = "act"
			busy = false
			RefreshState()
			return
		var _other := runtime.UnitAt(cell)
		if not _other.is_empty():
			UpdatePanel(_other)
		else:
			UpdatePanel(runtime.CurrentUnit())



func OnCellRightClicked(_cell: Vector2i) -> void:
	if phase == "target" or phase == "itemTarget":
		CancelTargeting()



func OnSkillPressed(skillId: String) -> void:
	if busy or finished or runtime.IsFinished():
		return
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty() or str(_unit.get("side", "")) != "blue":
		return
	if str(_unit.get("uid", "")) != panelUnitUid:
		return
	if not runtime.CanUseSkill(_unit, skillId):
		return
	pinnedDesc = str(runtime.SkillById(skillId).get("desc", ""))
	ShowSkillDesc(pinnedDesc)
	var _skill := runtime.SkillById(skillId)
	var _shape := str(_skill.get("shape", "point"))
	if _shape == "all" or _shape == "random":
		await Cast(skillId, "")
		return
	if phase == "target" and targetSkill == skillId:
		
		ReleaseInPlace()
		return
	StartTargeting(skillId)



func OnItemButtonPressed() -> void:
	if busy or finished or runtime.IsFinished():
		return
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty() or str(_unit.get("side", "")) != "blue":
		return
	if UIMgr.Instance.IsViewOpen(&"battleItems"):
		UIMgr.Instance.CloseView(&"battleItems")
		return
	if service != null:
		service.RestoreEmptyBattleItems()
	UIMgr.Instance.OpenPopup(&"battleItems", {
		"items": BattleItemEntries(),
		"onSelect": Callable(self, "OnBattleItemSelected"),
	}, true)



func BattleItemEntries() -> Array:
	var _entries: Array = []
	var _pool: Dictionary = runtime.BattleItemsOf("blue")
	for _rawId in _pool.keys():
		var _itemId := str(_rawId)
		var _qty := int(_pool[_rawId])
		if _qty <= 0:
			continue
		var _def: Dictionary = runtime.ItemDef(_itemId)
		if _def.is_empty():
			continue
		var _kind := ITEM_RULES.TypeOf(_def)
		var _entry := {
			"id": _itemId,
			"name": str(_def.get("name", _itemId)),
			"qty": _qty,
			"type": _kind,
			"desc": str(_def.get("desc", "")),
		}
		
		if _kind == "weapon" or _kind == "rune":
			_entry["range"] = ITEM_RULES.RangeOf(_def)
			_entry["shape"] = ITEM_RULES.ShapeOf(_def)
			_entry["radius"] = ITEM_RULES.RadiusOf(_def)
		_entries.append(_entry)
	return _entries



func OnBattleItemSelected(itemId: String) -> void:
	if busy or finished or runtime.IsFinished():
		return
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty() or str(_unit.get("side", "")) != "blue":
		return
	var _def: Dictionary = runtime.ItemDef(itemId)
	var _use: Dictionary = _def.get("battleUse", {}) as Dictionary
	if str(_use.get("target", "ally")) == "self":
		await UseItem(itemId, str(_unit.get("uid", "")))
		return
	StartItemTargeting(itemId)



func StartItemTargeting(itemId: String) -> void:
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty():
		return
	targetSkill = ""
	targetItem = itemId
	phase = "itemTarget"
	board.SetMoveCells({})
	var _cells: Dictionary = runtime.ItemTargetCells(_unit, itemId)
	board.SetTargetCells(_cells)
	
	var _footprints: Array = []
	var _seen: Dictionary = {}
	for _rawCell in _cells.keys():
		var _cell: Vector2i = _rawCell
		var _target: Dictionary = runtime.UnitAt(_cell)
		var _targetUid := str(_target.get("uid", ""))
		if _targetUid.is_empty() or _seen.has(_targetUid):
			continue
		_seen[_targetUid] = true
		_footprints.append({
			"anchor": _target.get("pos", Vector2i(-1, -1)),
			"size": runtime.UnitSize(_target),
			"uid": _targetUid,
		})
	board.SetTargetFootprints(_footprints)
	board.SetCurrentCells(runtime.UnitCells(_unit), BattleGridBoard.COLOR_CURRENT)
	cancelButton.show()
	UpdatePanel(_unit)



func UseItem(itemId: String, targetUid: String, targetCell: Vector2i = Vector2i(-1, -1)) -> void:
	busy = true
	phase = "act"
	board.ClearHighlights()
	cancelButton.hide()
	var _events: Array = runtime.UseItem(itemId, targetUid, targetCell)
	if _events.is_empty():
		busy = false
		Ui.Toast("无法使用该物品")
		StartItemTargeting(itemId)
		return
	await PlayEvents(_events)
	RefreshState()
	if runtime.IsFinished():
		ShowResult()
		return
	await get_tree().create_timer(0.15).timeout
	await PlayEvents(runtime.EndTurn())
	await AfterTurn()



func ReleaseInPlace() -> void:
	if busy or finished or phase != "target" or targetSkill.is_empty():
		return
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty() or str(_unit.get("side", "")) != "blue":
		return
	var _origin: Vector2i = _unit.get("pos", Vector2i(-1, -1))
	if _origin.x < 0:
		return
	if confirmToggle.button_pressed:
		BeginTargetConfirm(_origin)
	else:
		await Cast(targetSkill, "", _origin)



func InputCancel() -> bool:
	if busy or finished or not is_visible_in_tree():
		return false
	if phase == "target" or phase == "itemTarget":
		CancelTargeting()
	else:
		var _current := runtime.CurrentUnit()
		if not _current.is_empty():
			UpdatePanel(_current)
	return true



func InputCastInPlace() -> bool:
	if phase != "target" or busy or finished or not is_visible_in_tree():
		return false
	ReleaseInPlace()
	return true



func StartTargeting(skillId: String) -> void:
	targetItem = ""
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty():
		return
	var _skill := runtime.SkillById(skillId)
	targetSkill = skillId
	phase = "target"
	board.SetMoveCells({})
	board.SetCurrentCells(runtime.UnitCells(_unit), BattleGridBoard.COLOR_CURRENT)
	board.SetTargetCells(CellsToDict(runtime.SkillRangeCells(_unit, _skill)))
	board.SetTargetFootprints(TargetFootprintsFor(_unit, _skill))
	board.SetHoverPreview(confirmToggle.button_pressed)
	cancelButton.show()
	UpdatePanel(_unit)



func BeginTargetConfirm(cell: Vector2i) -> void:
	busy = true
	board.SetSelectedCells([cell])
	var _target := runtime.UnitAt(cell)
	var _targetUid := str(_target.get("uid", ""))
	var _valid := not _target.is_empty() and runtime.IsValidTarget(targetSkill, _targetUid)
	var _skill := runtime.SkillById(targetSkill)
	pendingCast = {
		"skillId": targetSkill,
		"targetUid": _targetUid if _valid else "",
		"cell": cell,
	}
	var _body := ""
	if _valid:
		_body = "对「%s」释放「%s」？\n点「确定」释放，点「取消」重新选点。" % [
			str(_target.get("name", "")), str(_skill.get("name", targetSkill))]
	else:
		_body = "在 (%d, %d) 释放「%s」？\n点「确定」释放，点「取消」重新选点。" % [
			cell.x + 1, cell.y + 1, str(_skill.get("name", targetSkill))]
	Ui.Confirm("确定攻击点", _body, OnCastConfirmed, OnCastCancelled, "确定", "取消", "right", 0.35)



func OnCastConfirmed() -> void:
	if pendingCast.is_empty():
		return
	var _pending := pendingCast
	pendingCast = {}
	board.SetSelectedCells([])
	await Cast(str(_pending.get("skillId", "")), str(_pending.get("targetUid", "")),
		_pending.get("cell", Vector2i(-1, -1)))



func OnCastCancelled() -> void:
	pendingCast = {}
	board.SetSelectedCells([])
	busy = false
	UpdateActionButtons()



func OnConfirmToggle(pressed: bool) -> void:
	Kernel.Saves.SetValue("settings/skillConfirm", pressed)
	board.SetSelectedCells([])
	board.SetHoverPreview(pressed and not board.TargetCells.is_empty())



func Cast(skillId: String, targetUid: String, targetCell: Vector2i = Vector2i(-1, -1)) -> void:
	busy = true
	phase = "act"
	board.ClearHighlights()
	cancelButton.hide()
	var _events: Array = runtime.UseSkill(skillId, targetUid, targetCell)
	if _events.is_empty():
		
		busy = false
		Ui.Toast("没有命中目标")
		var _shape := str(runtime.SkillById(skillId).get("shape", "point"))
		if _shape == "all" or _shape == "random":
			CancelTargeting()
		else:
			StartTargeting(skillId)
		return
	await PlayEvents(_events)
	RefreshState()
	if runtime.IsFinished():
		ShowResult()
		return
	await get_tree().create_timer(0.15).timeout
	await PlayEvents(runtime.EndTurn())
	await AfterTurn()



func OnWaitPressed() -> void:
	if busy or finished or runtime.IsFinished():
		return
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty() or str(_unit.get("side", "")) != "blue":
		return
	busy = true
	board.ClearHighlights()
	cancelButton.hide()
	await PlayEvents(runtime.EndTurn())
	await AfterTurn()



func CancelTargeting() -> void:
	targetSkill = ""
	targetItem = ""
	pendingCast = {}
	board.SetTargetCells({})
	board.SetTargetFootprints([])
	board.SetSelectedCells([])
	cancelButton.hide()
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty():
		return
	if runtime.HasMoved(_unit):
		phase = "act"
	else:
		phase = "move"
		board.SetMoveCells(MoveCells(_unit))
	board.SetCurrentCells(runtime.UnitCells(_unit), FrameColorFor(_unit))
	UpdatePanel(_unit)



func PlayEvents(events: Array) -> void:
	for _raw in events:
		if not (_raw is Dictionary):
			continue
		var _event: Dictionary = _raw
		match str(_event.get("type", "")):
			"log":
				AppendLog(str(_event.get("text", "")))
			"round":
				roundLabel.text = "第 %d 回合" % int(_event.get("round", 1))
			"turn":
				RefreshTurnBar()
				var _turnUnit := runtime.UnitByUid(str(_event.get("uid", "")))
				board.SetCurrentCells(runtime.UnitCells(_turnUnit), FrameColorFor(_turnUnit))
			"move":
				var _path: Array = _event.get("path", [])
				await board.AnimateMove(str(_event.get("uid", "")), _path)
			"skill":
				var _caster := str(_event.get("uid", ""))
				var _skill := runtime.SkillById(str(_event.get("skillId", "")))
				var _casterPos := PosOf(_caster)
				var _targetUids: Array = _event.get("targetUids", [])
				if _targetUids.is_empty():
					var _origin: Vector2i = _event.get("originCell", Vector2i(-1, -1))
					if _origin.x >= 0:
						board.SpawnFloatAt(_origin, "落空", Color("9c9483"))
				elif runtime.SkillRange(_skill) <= 1 and _casterPos.x >= 0:
					var _targetPos := PosOf(str(_targetUids[0]))
					if _targetPos.x >= 0:
						board.Lunge(_caster, _casterPos, _targetPos)
			"enchant":
				var _enchantUid := str(_event.get("uid", ""))
				var _enchantUnit := runtime.UnitByUid(_enchantUid)
				AppendLog("%s 触发附魔「%s」" % [
					str(_enchantUnit.get("name", "")), str(_event.get("skillName", ""))])
				board.SpawnFloat(_enchantUid, "附魔", Color("c9a227"))
			"damage":
				await PlayDamage(_event)
			"heal":
				var _healPrefix := "附魔 " if bool(_event.get("enchant", false)) else ""
				board.SpawnFloat(str(_event.get("targetUid", "")),
					_healPrefix + "+%d" % int(_event.get("amount", 0)), Color("6cc38d"))
			"death":
				board.KillToken(str(_event.get("uid", "")))
			"status":
				pass
			_:
				pass
	SyncTokens()



func PlayDamage(event: Dictionary) -> void:
	var _targetUid := str(event.get("targetUid", ""))
	if bool(event.get("missed", false)):
		var _text := "闪避" if bool(event.get("dodged", false)) else "未命中"
		board.SpawnFloat(_targetUid, _text, Color("9c9483"))
		await get_tree().create_timer(0.1).timeout
		return
	var _amount := int(event.get("amount", 0))
	var _prefix := ""
	if bool(event.get("counter", false)):
		_prefix += "反击 "
	if bool(event.get("enchant", false)):
		_prefix += "附魔 "
	var _color := Color("e06158")
	if bool(event.get("blocked", false)):
		_color = Color("e0b958")
	if bool(event.get("statusTick", false)):
		_color = Color("e08a4a")
	board.SpawnFloat(_targetUid, _prefix + "-%d" % _amount, _color, bool(event.get("crit", false)))
	board.FlashToken(_targetUid)
	await get_tree().create_timer(0.12).timeout



func RefreshState() -> void:
	var _state := runtime.GetState()
	roundLabel.text = "第 %d 回合" % int(_state.get("round", 1))
	SyncTokens()
	RefreshTurnBar()
	var _unit := runtime.CurrentUnit()
	if not _unit.is_empty():
		board.SetCurrentCells(runtime.UnitCells(_unit), FrameColorFor(_unit))
	UpdatePanel(runtime.CurrentUnit())



func SyncTokens() -> void:
	board.UpdateTokens(runtime.GetState().get("units", []))



func RefreshTurnBar() -> void:
	for _child in turnBar.get_children():
		_child.queue_free()
	var _state := runtime.GetState()
	for _entry in BATTLE_VIEW_LOGIC.TurnBarEntries(_state):
		var _row: Dictionary = _entry
		var _isCurrent := bool(_row.get("isCurrent", false))
		var _chip := PanelContainer.new()
		_chip.custom_minimum_size = Vector2(76, 34)
		var _style := StyleBoxFlat.new()
		_style.bg_color = Color(0.16, 0.14, 0.09, 0.95) if _isCurrent else Color(0.08, 0.1, 0.14, 0.92)
		_style.border_color = Color("6f9fd8") if str(_row.get("side", "")) == "blue" else Color("c86a5c")
		_style.set_border_width_all(2 if _isCurrent else 1)
		_style.set_corner_radius_all(8)
		_chip.add_theme_stylebox_override("panel", _style)
		if bool(_row.get("hasActed", false)) and not _isCurrent:
			_chip.modulate = Color(1, 1, 1, 0.45)
		var _label := Label.new()
		_label.text = str(_row.get("name", ""))
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_label.add_theme_font_size_override("font_size", 14)
		# 行动条名字也按阵营：蓝方淡蓝 / 红方淡红，当前行动者提亮。
		var _side := str(_row.get("side", ""))
		var _nameColor := Color("9fc3ee") if _side == "blue" else Color("ef9c8e")
		if _isCurrent:
			_nameColor = _nameColor.lightened(0.22)
		_label.add_theme_color_override("font_color", _nameColor)
		_chip.add_child(_label)
		turnBar.add_child(_chip)



func UpdatePanel(unit: Dictionary) -> void:
	if unit.is_empty():
		return
	var _current := runtime.CurrentUnit()
	var _isCurrent := not _current.is_empty() and str(_current.get("uid", "")) == str(unit.get("uid", ""))
	selectedName.text = str(unit.get("name", ""))
	selectedName.add_theme_color_override("font_color",
		Color("9fc3ee") if str(unit.get("side", "")) == "blue" else Color("ef9c8e"))
	var _prefix := ""
	if not _isCurrent:
		_prefix = "查看中 · %s · " % ("敌方" if str(unit.get("side", "")) == "red" else "友方")
	selectedSub.text = _prefix + "Lv.%d · 攻 %d · 防 %d · 速 %d · 移 %d" % [
		int(unit.get("level", 1)),
		int(round(float(unit.get("atk", 0.0)))),
		int(round(float(unit.get("def", 0.0)))),
		int(round(float(unit.get("speed", 0.0)))),
		int(unit.get("move", 0)),
	]
	var _maxHp := maxf(1.0, float(unit.get("maxHp", 1.0)))
	var _hp := clampf(float(unit.get("hp", 0.0)), 0.0, _maxHp)
	hpBar.max_value = _maxHp
	hpBar.value = _hp
	hpText.text = "生命 %d / %d" % [int(ceil(_hp)), int(ceil(_maxHp))]
	var _maxMp := float(unit.get("maxMp", 0.0))
	mpBar.visible = _maxMp > 0.0
	mpText.visible = _maxMp > 0.0
	if _maxMp > 0.0:
		var _mp := clampf(float(unit.get("mp", 0.0)), 0.0, _maxMp)
		mpBar.max_value = _maxMp
		mpBar.value = _mp
		mpText.text = "法力 %d / %d" % [int(ceil(_mp)), int(ceil(_maxMp))]
	var _statusParts: Array = []
	var _statuses: Dictionary = unit.get("statuses", {})
	for _statusId in _statuses.keys():
		var _entry: Dictionary = _statuses[_statusId]
		_statusParts.append("%s×%d(%d)" % [
			runtime.StatusName(str(_statusId)),
			int(_entry.get("stacks", 1)),
			int(_entry.get("duration", 0)),
		])
	statusLabel.text = BATTLE_VIEW_LOGIC.StatusLineText(_statusParts)
	if _isCurrent:
		BuildSkillButtons(unit)
	else:
		BuildBuffGrid(unit)
		skillDesc.text = "点状态查看描述"
	SetActionVisibility(_isCurrent)
	UpdateActionButtons(unit)



func SetActionVisibility(isCurrent: bool) -> void:
	skillsTitle.visible = true
	skillsTitle.text = "技能" if isCurrent else "状态"
	skillsScroll.visible = isCurrent
	buffScroll.visible = not isCurrent
	skillDesc.visible = true
	itemButton.visible = isCurrent
	itemButton.text = "使用物品"
	waitButton.visible = isCurrent
	aiToggle.visible = isCurrent
	confirmToggle.visible = isCurrent
	cancelButton.visible = isCurrent and (phase == "target" or phase == "itemTarget")



func BuildBuffGrid(unit: Dictionary) -> void:
	for _child in buffGrid.get_children():
		_child.queue_free()
	if unit.is_empty():
		return
	var _statuses: Dictionary = unit.get("statuses", {})
	if _statuses.is_empty():
		var _empty := Label.new()
		_empty.text = "无状态"
		_empty.add_theme_font_size_override("font_size", 14)
		_empty.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
		buffGrid.add_child(_empty)
		return
	for _rawId in _statuses.keys():
		var _statusId := str(_rawId)
		var _entry: Dictionary = _statuses[_rawId]
		var _def := runtime.StatusDef(_statusId)
		var _statusNameText := str(_def.get("name", _statusId))
		var _stacks := int(_entry.get("stacks", 1))
		var _duration := int(_entry.get("duration", 0))
		var _harmful := bool(_def.get("harmful", true))
		var _detail := BATTLE_VIEW_LOGIC.BuffDetailText(_statusNameText, str(_def.get("desc", "")), _stacks, _duration)
		var _tile := Button.new()
		_tile.custom_minimum_size = Vector2(60, 60)
		_tile.pressed.connect(ShowSkillDesc.bind(_detail))
		StyleBuffTile(_tile, _harmful)
		var _margin := MarginContainer.new()
		_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_margin.add_theme_constant_override("margin_left", 2)
		_margin.add_theme_constant_override("margin_top", 4)
		_margin.add_theme_constant_override("margin_right", 2)
		_margin.add_theme_constant_override("margin_bottom", 4)
		var _box := VBoxContainer.new()
		_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_box.add_theme_constant_override("separation", 0)
		_margin.add_child(_box)
		var _nameLabel := Label.new()
		_nameLabel.text = _statusNameText
		_nameLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_nameLabel.add_theme_font_size_override("font_size", 14)
		_nameLabel.add_theme_color_override("font_color", Color("f0b0a4") if _harmful else Color("9fe0b0"))
		_nameLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_box.add_child(_nameLabel)
		var _countLabel := Label.new()
		_countLabel.text = BATTLE_VIEW_LOGIC.BuffCountText(_stacks, _duration)
		_countLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_countLabel.add_theme_font_size_override("font_size", 10)
		_countLabel.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
		_countLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_box.add_child(_countLabel)
		_tile.add_child(_margin)
		buffGrid.add_child(_tile)



func StyleBuffTile(tile: Button, harmful: bool) -> void:
	var _normal := StyleBoxFlat.new()
	_normal.bg_color = Color(0.16, 0.10, 0.12, 0.95) if harmful else Color(0.09, 0.15, 0.13, 0.95)
	_normal.border_color = Color("c86a5c") if harmful else Color("6cc38d")
	_normal.set_border_width_all(1)
	_normal.set_corner_radius_all(8)
	var _hover := _normal.duplicate() as StyleBoxFlat
	_hover.bg_color = Color(0.24, 0.15, 0.17, 0.98) if harmful else Color(0.13, 0.22, 0.18, 0.98)
	_hover.border_width_top = 2
	_hover.border_width_bottom = 2
	_hover.border_width_left = 2
	_hover.border_width_right = 2
	tile.add_theme_stylebox_override("normal", _normal)
	tile.add_theme_stylebox_override("hover", _hover)
	tile.add_theme_stylebox_override("pressed", _hover)



func BuildSkillButtons(unit: Dictionary) -> void:
	for _child in skillsBox.get_children():
		_child.queue_free()
	var _unitUid := str(unit.get("uid", ""))
	if _unitUid != panelUnitUid:
		panelUnitUid = _unitUid
		pinnedDesc = ""
	var _rawSkills: Array = unit.get("skills", [])
	if _rawSkills.is_empty():
		var _empty := Label.new()
		_empty.text = "无技能"
		_empty.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
		skillsBox.add_child(_empty)
		ShowSkillDesc(IdleDescText())
		return
	var _current := runtime.CurrentUnit()
	var _isCurrent := not _current.is_empty() and str(_current.get("uid", "")) == str(unit.get("uid", ""))
	var _playerTurn := IsPlayerTurn() and _isCurrent
	for _entry in _rawSkills:
		var _skillId := str(_entry.get("id", ""))
		var _skill := runtime.SkillById(_skillId)
		if _skill.is_empty():
			continue
		var _descText := str(_skill.get("desc", ""))
		var _row := Button.new()
		_row.custom_minimum_size = Vector2(0, 48)
		_row.disabled = busy or not _playerTurn or runtime.HasActed(unit) or not runtime.CanUseSkill(unit, _skillId)
		if _row.disabled:
			_row.modulate = Color(1, 1, 1, 0.55)
		_row.pressed.connect(OnSkillPressed.bind(_skillId))
		_row.mouse_entered.connect(OnSkillHover.bind(_descText))
		_row.mouse_exited.connect(OnSkillUnhover)
		_row.add_child(SkillRow(unit, _skillId, _skill, _entry))
		skillsBox.add_child(_row)
	ShowSkillDesc(IdleDescText())



func OnSkillHover(desc: String) -> void:
	ShowSkillDesc(desc)



func OnSkillUnhover() -> void:
	ShowSkillDesc(IdleDescText())



func IdleDescText() -> String:
	return pinnedDesc if not pinnedDesc.is_empty() else "点技能查看描述"



func ShowSkillDesc(text: String) -> void:
	if skillDesc != null:
		skillDesc.text = text



func SkillRow(unit: Dictionary, skillId: String, skill: Dictionary, entry: Dictionary) -> Control:
	var _margin := MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_theme_constant_override("margin_left", 8)
	_margin.add_theme_constant_override("margin_top", 3)
	_margin.add_theme_constant_override("margin_right", 8)
	_margin.add_theme_constant_override("margin_bottom", 3)
	var _box := VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 0)
	_margin.add_child(_box)
	var _title := HBoxContainer.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var _nameLabel := Label.new()
	_nameLabel.text = str(skill.get("name", skillId))
	_nameLabel.size_flags_horizontal = 3
	_nameLabel.add_theme_font_size_override("font_size", 18)
	_nameLabel.add_theme_color_override("font_color", ConstDefine.COLOR_GOLD)
	_nameLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_child(_nameLabel)
	var _levelLabel := Label.new()
	_levelLabel.text = "Lv.%d" % int(entry.get("level", 1))
	_levelLabel.add_theme_font_size_override("font_size", 12)
	_levelLabel.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
	_levelLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_child(_levelLabel)
	_box.add_child(_title)
	var _shapeText := BATTLE_VIEW_LOGIC.ShapeTextWithAoe(str(skill.get("shape", "point")), int(skill.get("aoeRadius", 0)))
	var _info := Label.new()
	_info.text = "伤害 %s · %s · 范围%d · %s" % [
		SkillDamageText(skill),
		SkillCostText(unit, skillId, skill),
		runtime.SkillRange(skill),
		_shapeText,
	]
	_info.add_theme_font_size_override("font_size", 12)
	_info.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
	_info.clip_text = true
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_info)
	return _margin



func SkillDamageText(skill: Dictionary) -> String:
	return BATTLE_VIEW_LOGIC.SkillDamageText(skill)



func SkillCostText(unit: Dictionary, skillId: String, skill: Dictionary) -> String:
	return BATTLE_VIEW_LOGIC.SkillCostText(skill.get("costs", []), runtime.CooldownLeft(unit, skillId))



func UpdateActionButtons(unit: Dictionary = {}) -> void:
	if unit.is_empty():
		unit = runtime.CurrentUnit()
	var _current := runtime.CurrentUnit()
	var _isCurrent := not unit.is_empty() and not _current.is_empty() \
		and str(unit.get("uid", "")) == str(_current.get("uid", ""))
	var _canAct := IsPlayerTurn() and _isCurrent and not busy and not runtime.HasActed(_current)
	waitButton.disabled = not _canAct
	itemButton.disabled = not _canAct
	cancelButton.visible = _isCurrent and (phase == "target" or phase == "itemTarget")



func IsPlayerTurn() -> bool:
	if runtime.IsFinished():
		return false
	var _unit := runtime.CurrentUnit()
	return not _unit.is_empty() and str(_unit.get("side", "")) == "blue"



func ShowResult() -> void:
	if finished:
		return
	finished = true
	busy = true
	phase = "done"
	board.ClearHighlights()
	cancelButton.hide()
	var _result := service.PrepareResult()
	
	var _outcome := str(_result.get("outcome", ""))
	var _victory := _outcome == "victory"
	if _outcome == "defeat":
		
		resultOverlay.hide()
		ShowDefeatOverlay()
		return
	match _outcome:
		"victory":
			resultTitle.text = "胜利"
		"timeout":
			resultTitle.text = "超时"
		_:
			resultTitle.text = "败北"
	resultTitle.add_theme_color_override("font_color", Color("e8c77a") if _victory else Color("d95c52"))
	var _alive := BATTLE_VIEW_LOGIC.AliveCount(runtime.GetState().get("units", []), "blue")
	resultSummary.text = "回合 %d  /  %d 人存活" % [int(_result.get("rounds", 0)), _alive]
	rewardsLabel.text = FormatRewards(_result)
	resultOverlay.show()



func FormatRewards(result: Dictionary) -> String:
	return FormatResultRewards(result, DataMgr.Instance)



static func FormatResultRewards(result: Dictionary, dataService: Variant) -> String:
	if not bool(result.get("victory", false)):
		return "没有获得战利品。"
	var _parts: Array = []
	var _lootTotals: Dictionary = {}
	var _lootOrder: Array = []
	for _raw in result.get("rewards", []):
		if not (_raw is Dictionary):
			continue
		var _entry: Dictionary = _raw
		var _itemId := str(_entry.get("id", "")).strip_edges()
		var _qty := maxi(0, int(_entry.get("qty", 1)))
		if _itemId.is_empty() or _qty <= 0:
			continue
		if not _lootTotals.has(_itemId):
			_lootTotals[_itemId] = 0
			_lootOrder.append(_itemId)
		_lootTotals[_itemId] = int(_lootTotals[_itemId]) + _qty
	for _itemId in _lootOrder:
		var _def: Dictionary = {}
		if dataService != null:
			_def = dataService.Item(str(_itemId))
		_parts.append("%s ×%d" % [str(_def.get("name", _itemId)), int(_lootTotals[_itemId])])
	var _currency: Dictionary = result.get("currencyRewards", {})
	if int(_currency.get("gold", 0)) > 0:
		_parts.append("金币 ×%d" % int(_currency["gold"]))
	if int(_currency.get("enchantDust", 0)) > 0:
		_parts.append("附魔尘 ×%d" % int(_currency["enchantDust"]))
	var _expRows: Array = result.get("expRewards", [])
	if not _expRows.is_empty():
		var _expParts: Array = []
		for _raw in _expRows:
			var _row: Dictionary = _raw
			var _heroId := str(_row.get("heroId", ""))
			var _heroDef: Dictionary = {}
			if dataService != null:
				_heroDef = dataService.Hero(_heroId)
			var _label := "%s +%d" % [str(_heroDef.get("name", _heroId)), int(_row.get("exp", 0))]
			if bool(_row.get("levelUp", false)):
				_label += "（升级）"
			_expParts.append(_label)
		_parts.append("经验 " + "、".join(_expParts))
	return "  /  ".join(_parts) if not _parts.is_empty() else "没有获得战利品。"



func OnResultClose() -> void:
	if not finished:
		return
	Close()
	service.CompleteBattle()



func ShowDefeatOverlay() -> void:
	var _node: Control = DEFEAT_SCENE.instantiate()
	add_child(_node)
	_node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	_node.z_as_relative = false
	_node.z_index = 4096
	defeatOverlay = _node
	defeatReviveBusy = false
	_node.SetBusy(false)
	if MetaMgr.IsLive():
		
		MetaMgr.Instance.MarkReviveSkipped()
	RefreshDefeatCost()
	_node.RevivePressed.connect(OnDefeatRevive)
	_node.BackPressed.connect(OnDefeatBack)



func ReviveCost() -> int:
	return MetaMgr.Instance.ReviveCost() if MetaMgr.IsLive() else 1



func FeatherCount() -> int:
	var _data := Kernel.GetService("data")
	return int(_data.CountItem(REVIVE_FEATHER)) if _data != null else 0



func RefreshDefeatCost() -> void:
	if defeatOverlay != null and is_instance_valid(defeatOverlay):
		defeatOverlay.SetReviveCost(ReviveCost(), FeatherCount())



func SetDefeatBusy(value: bool) -> void:
	defeatReviveBusy = value
	if defeatOverlay != null and is_instance_valid(defeatOverlay):
		defeatOverlay.SetBusy(value)



func OnDefeatRevive() -> void:
	if defeatReviveBusy or closing:
		return
	SetDefeatBusy(true)
	var _cost := ReviveCost()
	var _owned := FeatherCount()
	if _owned < _cost:
		PromptFeatherAd(_owned, _cost)
		return
	var _data := Kernel.GetService("data")
	if _data == null or not _data.TakeItem(REVIVE_FEATHER, _cost):
		SetDefeatBusy(false)
		return
	if MetaMgr.IsLive():
		MetaMgr.Instance.MarkRevive()
		MetaMgr.Instance.SetPendingDefeat(false)
	var _world := get_tree().current_scene
	OnResultClose()
	if _world != null and is_instance_valid(_world) and _world.has_method("ReviveAtStart"):
		_world.ReviveAtStart()



func PromptFeatherAd(owned: int, cost: int) -> void:
	if not UIMgr.IsLive():
		SetDefeatBusy(false)
		return
	UIMgr.Instance.Confirm("羽毛不足",
		"复活需要羽毛 ×%d（拥有 %d）。\n观看一段视频可获得 1 个羽毛。" % [cost, owned],
		OnFeatherAdConfirmed, func() -> void: SetDefeatBusy(false), "确定", "取消")



func OnFeatherAdConfirmed() -> void:
	var _result: Dictionary = await Kernel.Ads.ShowRewarded()
	if not (bool(_result.get("ok", false)) and bool(_result.get("rewarded", false)) and bool(_result.get("granted", false))):
		if UIMgr.IsLive():
			UIMgr.Instance.Toast("广告未能完成，请稍后再试。")
		SetDefeatBusy(false)
		return
	var _data := Kernel.GetService("data")
	if _data != null:
		_data.AddItem(REVIVE_FEATHER, 1)
	RefreshDefeatCost()
	SetDefeatBusy(false)



func OnDefeatBack() -> void:
	if defeatReviveBusy or closing:
		return
	SetDefeatBusy(true)
	var _world := get_tree().current_scene
	if MetaMgr.IsLive():
		MetaMgr.Instance.SetPendingDefeat(false)
	OnResultClose()
	if _world != null and is_instance_valid(_world) and _world.has_method("EndRunAndBack"):
		await _world.EndRunAndBack()



func OnBack() -> bool:
	if defeatOverlay != null and is_instance_valid(defeatOverlay):
		return true
	if finished:
		OnResultClose()
	return true



func LoadBackground() -> void:
	var _texture := Kernel.Assets.LoadTexture("art/bg/battle.webp")
	if _texture != null:
		bgTexture.texture = _texture
		bgTexture.show()
	else:
		bgTexture.hide()



func StyleBars() -> void:
	var _hpFill := StyleBoxFlat.new()
	_hpFill.bg_color = Color("6cc38d")
	_hpFill.set_corner_radius_all(5)
	hpBar.add_theme_stylebox_override("fill", _hpFill)
	var _mpFill := StyleBoxFlat.new()
	_mpFill.bg_color = Color("5f8ec4")
	_mpFill.set_corner_radius_all(5)
	mpBar.add_theme_stylebox_override("fill", _mpFill)



func StyleSkillScroll() -> void:
	StyleScroll(skillsScroll)
	StyleScroll(buffScroll)



func StyleScroll(scroll: ScrollContainer) -> void:
	if scroll == null:
		return
	scroll.scroll_deadzone = 12
	var _bar: VScrollBar = scroll.get_v_scroll_bar()
	_bar.custom_minimum_size = Vector2(12, 0)
	_bar.add_theme_stylebox_override("scroll", ScrollStyle(Color(0.06, 0.08, 0.11, 0.7)))
	_bar.add_theme_stylebox_override("grabber", ScrollStyle(Color(0.55, 0.58, 0.66, 0.9)))
	_bar.add_theme_stylebox_override("grabber_highlight", ScrollStyle(Color(0.78, 0.82, 0.90, 0.95)))
	_bar.add_theme_stylebox_override("grabber_pressed", ScrollStyle(Color(0.85, 0.88, 0.95, 1.0)))



func ScrollStyle(color: Color) -> StyleBoxFlat:
	var _style := StyleBoxFlat.new()
	_style.bg_color = color
	_style.set_corner_radius_all(6)
	return _style



func CellsToDict(cells: Array) -> Dictionary:
	return BATTLE_VIEW_LOGIC.CellsToDict(cells)



func FrameColorFor(unit: Dictionary) -> Color:
	if BATTLE_VIEW_LOGIC.IsMoveFrame(phase, str(unit.get("side", "")), runtime.HasMoved(unit)):
		return BattleGridBoard.COLOR_CURRENT_MOVE
	return BattleGridBoard.COLOR_CURRENT



func TargetFootprintsFor(caster: Dictionary, skill: Dictionary) -> Array:
	var _result: Array = []
	for _target in runtime.TargetsFor(caster, skill):
		var _pos: Vector2i = _target.get("pos", Vector2i(-1, -1))
		if _pos.x < 0:
			continue
		_result.append({"anchor": _pos, "size": runtime.UnitSize(_target), "uid": str(_target.get("uid", ""))})
	return _result



func MoveCells(unit: Dictionary) -> Dictionary:
	var _result: Dictionary = {}
	var _size: Vector2i = unit.get("size", Vector2i(1, 1))
	for _raw in runtime.ReachableCells(unit):
		var _anchor: Vector2i = _raw
		for _cell in runtime.BlockCells(_anchor, _size):
			_result[_cell] = true
	return _result



func PosOf(uid: String) -> Vector2i:
	var _unit := runtime.UnitByUid(uid)
	return _unit.get("pos", Vector2i(-1, -1))



func AppendLog(text: String) -> void:
	if text.is_empty():
		return
	logLines.append(text)
	if logAutoFollow:
		while logLines.size() > 200:
			logLines.pop_front()
	logDirty = true
	if not logFlushQueued:
		logFlushQueued = true
		call_deferred("FlushLog")


# 一帧只重建一次战报文本，避免连续伤害/状态行每条都重排 RichTextLabel。
func FlushLog() -> void:
	logFlushQueued = false
	if not logDirty or logLabel == null:
		return
	logDirty = false
	var _bar := logLabel.get_v_scroll_bar()
	var _saved := _bar.value if _bar != null else 0.0
	logScrollGuard = true
	logLabel.text = "\n".join(logLines)
	if logAutoFollow:
		logLabel.scroll_to_line(maxi(0, logLines.size() - 1))
	elif _bar != null:
		_bar.value = _saved
	call_deferred("EndLogScrollGuard")


func EndLogScrollGuard() -> void:
	logScrollGuard = false


# 用户调整战报：先停自动；如果调整后落在最底部，就恢复跟随最新。
func OnLogGuiInput(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed \
			and (event.button_index == MOUSE_BUTTON_WHEEL_UP
				or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		logAutoFollow = false
		call_deferred("SyncLogAutoFollowFromBottom")


func OnLogBarGuiInput(_event: InputEvent) -> void:
	logAutoFollow = false
	call_deferred("SyncLogAutoFollowFromBottom")


func OnLogScrollChanged(value: float) -> void:
	if logScrollGuard or logLabel == null:
		return
	var _bar := logLabel.get_v_scroll_bar()
	if _bar == null:
		return
	logAutoFollow = value >= _bar.max_value - _bar.page - 1.0


func SyncLogAutoFollowFromBottom() -> void:
	if logLabel == null:
		return
	var _bar := logLabel.get_v_scroll_bar()
	if _bar == null:
		return
	if _bar.value >= _bar.max_value - _bar.page - 1.0:
		logAutoFollow = true
