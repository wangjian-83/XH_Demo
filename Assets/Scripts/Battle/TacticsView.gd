extends UIView





# 场景层中心节点 用于定位棋盘容器
@onready var sceneCenter: Control = %SceneCenter

# 其他层中心节点 挂载战斗输入节点
@onready var otherCenter: Control = %OtherCenter

# UI 层中心节点
@onready var uiCenter: Control = %UIViewCenter

# 棋盘占位容器 决定棋盘位置与尺寸
@onready var boardHolder: Control = %BoardHolder

# 战斗背景图
@onready var bgTexture: TextureRect = %BgTexture

# 战斗标题文本
@onready var titleLabel: Label = %Title

# 回合数文本
@onready var roundLabel: Label = %Round

# 行动顺序条容器
@onready var turnBar: HBoxContainer = %TurnBar

# 战斗网格棋盘
@onready var board: BattleGridBoard = %Board

# 右侧面板选中单位名字
@onready var selectedName: Label = %SelectedName

# 右侧面板选中单位属性摘要
@onready var selectedSub: Label = %SelectedSub

# 生命条
@onready var hpBar: ProgressBar = %HpBar

# 生命值文本
@onready var hpText: Label = %HpText

# 法力条
@onready var mpBar: ProgressBar = %MpBar

# 法力值文本
@onready var mpText: Label = %MpText

# 状态列表文本
@onready var statusLabel: Label = %StatusLabel

# 技能列表滚动容器
@onready var skillsScroll: ScrollContainer = %SkillsScroll

# 技能按钮竖排容器
@onready var skillsBox: VBoxContainer = %SkillsBox

# 使用物品按钮
@onready var itemButton: Button = %ItemButton

# 状态列表滚动容器
@onready var buffScroll: ScrollContainer = %BuffScroll

# 状态图标网格
@onready var buffGrid: GridContainer = %BuffGrid

# 技能或状态描述文本
@onready var skillDesc: Label = %SkillDesc

# 右栏标题 显示技能或状态
@onready var skillsTitle: Label = %SkillsTitle

# 取消目标选择按钮
@onready var cancelButton: Button = %CancelButton

# 等待并结束回合按钮
@onready var waitButton: Button = %WaitButton

# AI 接管开关
@onready var aiToggle: CheckButton = %AiToggle

# 施法前二次确认开关
@onready var confirmToggle: CheckButton = %SkillConfirmToggle

# 战斗日志富文本
@onready var logLabel: RichTextLabel = %Log

# 结算遮罩层
@onready var resultOverlay: Control = %ResultOverlay

# 结算标题
@onready var resultTitle: Label = %ResultTitle

# 结算摘要
@onready var resultSummary: Label = %ResultSummary

# 奖励文本
@onready var rewardsLabel: Label = %Rewards

# 结算确认按钮
@onready var resultButton: Button = %ResultButton


@warning_ignore("shadowed_global_identifier")
# 战斗界面通用逻辑脚本
const BATTLE_VIEW_LOGIC := preload("res://Assets/Scripts/Battle/BattleViewLogic.gd")

# 战斗输入脚本
const BATTLE_INPUT := preload("res://Assets/Scripts/Battle/BattleInput.gd")

# 战斗物品规则脚本
const ITEM_RULES := preload("res://Assets/Scripts/Battle/BattleItemRules.gd")

# 战败界面场景
const DEFEAT_SCENE := preload("res://Assets/Resources/UI/Battle/BattleDefeat.tscn")

# 复活所需道具 ID
const REVIVE_FEATHER := "羽毛"


# 战斗服务对象
var service: BattleService

# 战斗运行时模型
var runtime: GridBattle

# 是否正在播放或结算 锁定输入
var busy := true

# 当前操作阶段 move target itemTarget act enemy done
var phase := "idle"

# 当前待选目标的技能 ID
var targetSkill := ""

# 当前待选目标的物品 ID
var targetItem := ""

# 二次确认后暂存的施法信息
var pendingCast: Dictionary = {}

# 右侧面板当前展示的单位 UID
var panelUnitUid := ""

# 点选技能后固定的描述文本
var pinnedDesc := ""

# 战报行缓存
var logLines: Array = []
# 战报跟随状态：用户调整时停自动；拖回最底部（跟到最新）再恢复 .
var logAutoFollow := true
# 程序改滚动条位置时忽略滚动回调
var logScrollGuard := false
# 战报是否有未刷新内容
var logDirty := false
# 是否已排队延迟刷新战报
var logFlushQueued := false

# 战斗是否已结算
var finished := false

# 是否由 AI 接管蓝方操作
var aiTakeover := false

# 战败复活遮罩实例
var defeatOverlay: Control = null

# 复活或返回是否正在处理
var defeatReviveBusy := false



# 初始化界面 绑定棋盘 日志与尺寸同步信号
func _ready() -> void:
	if boardHolder != null:
		boardHolder.resized.connect(SyncBoardRect)
	resized.connect(SyncBoardRect)
	logLabel.scroll_following = false
	logLabel.gui_input.connect(OnLogGuiInput)
	# 获取日志滚动条 并接入滚轮与滚动回调
	var _logBar := logLabel.get_v_scroll_bar()
	if _logBar != null:
		_logBar.gui_input.connect(OnLogBarGuiInput)
		_logBar.value_changed.connect(OnLogScrollChanged)



# 把棋盘位置和尺寸同步到占位容器
func SyncBoardRect() -> void:
	if board == null or boardHolder == null or sceneCenter == null:
		return
	board.position = boardHolder.global_position - sceneCenter.global_position
	board.size = boardHolder.size



# 打开战斗界面 读取服务并初始化棋盘与输入
func OnOpen() -> void:
	service = Args.get("service") as BattleService
	if service == null:
		Close()
		return
	runtime = service.GetRuntime() as GridBattle
	if runtime == null:
		Close()
		return
	# 设置标题 背景与血条样式 并挂接棋盘点击信号
	titleLabel.text = service.GetTitle()
	LoadBackground()
	StyleBars()
	StyleSkillScroll()
	board.CellClicked.connect(OnCellClicked)
	board.CellRightClicked.connect(OnCellRightClicked)
	cancelButton.pressed.connect(CancelTargeting)
	itemButton.pressed.connect(OnItemButtonPressed)
	waitButton.pressed.connect(OnWaitPressed)
	# 初始化 AI 开关 确认开关 结果按钮并隐藏取消键
	aiToggle.button_pressed = false
	aiToggle.toggled.connect(OnAiToggle)
	confirmToggle.set_pressed_no_signal(bool(Kernel.Saves.GetValue("settings/skillConfirm", true)))
	confirmToggle.toggled.connect(OnConfirmToggle)
	resultButton.pressed.connect(OnResultClose)
	cancelButton.hide()
	# 创建战斗输入节点挂到其他层
	var _inputUnit := BATTLE_INPUT.new()
	_inputUnit.name = "BattleInput"
	otherCenter.add_child(_inputUnit)
	AppendLog("战斗开始")
	await get_tree().process_frame
	SyncBoardRect()
	board.BuildTokens(runtime.GetState().get("units", []))
	RefreshState()
	await Begin()



# 开始战斗 播放开场事件并进入首回合
func Begin() -> void:
	busy = true
	await PlayEvents(runtime.Start())
	await AfterTurn()



# 每次行动结束后刷新状态 并决定下一步操作方
func AfterTurn() -> void:
	targetItem = ""
	if runtime.IsFinished():
		ShowResult()
		return
	# 取得当前行动单位
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty():
		ShowResult()
		return
	RefreshState()
	# 蓝方回合 若开启 AI 接管则自动执行整回合
	if str(_unit.get("side", "")) == "blue":
		if aiTakeover:
			# 自动接管时 清空移动与目标高亮 只标当前单位
			phase = "ai"
			busy = true
			board.SetMoveCells({})
			board.SetTargetCells({})
			board.SetTargetFootprints([])
			board.SetCurrentCells(runtime.UnitCells(_unit), FrameColorFor(_unit))
			# 隐藏取消键 刷新面板 稍作停顿后交给 AI 行动
			cancelButton.hide()
			UpdatePanel(_unit)
			await get_tree().create_timer(0.25).timeout
			await AutoTurn(_unit)
			return
		# 玩家操作时 进入移动阶段并标出可到达格子
		phase = "move"
		busy = false
		board.SetMoveCells(MoveCells(_unit))
		board.SetTargetCells({})
		board.SetTargetFootprints([])
		board.SetCurrentCells(runtime.UnitCells(_unit), FrameColorFor(_unit))
		UpdatePanel(_unit)
	# 红方回合 由 AI 自动行动
	else:
		phase = "enemy"
		busy = true
		# 清空移动与目标高亮 标出当前敌方单位
		board.SetMoveCells({})
		board.SetTargetCells({})
		board.SetTargetFootprints([])
		board.SetCurrentCells(runtime.UnitCells(_unit), FrameColorFor(_unit))
		UpdatePanel(_unit)
		await get_tree().create_timer(0.45).timeout
		await AutoTurn(_unit)



# 切换 AI 接管 若当前为蓝方可操作则立即自动出手
func OnAiToggle(pressed: bool) -> void:
	aiTakeover = pressed
	if not pressed or busy or finished or runtime.IsFinished():
		return
	# 取得当前行动单位
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty() or str(_unit.get("side", "")) != "blue":
		return
	if phase == "target" or phase == "itemTarget":
		CancelTargeting()
	# 切到 AI 阶段 清除高亮并刷新面板后立即行动
	phase = "ai"
	busy = true
	board.ClearHighlights()
	board.SetCurrentCells(runtime.UnitCells(_unit), FrameColorFor(_unit))
	UpdatePanel(_unit)
	await AutoTurn(_unit)



# 执行 AI 决定的行动 并推进回合
func AutoTurn(unit: Dictionary) -> void:
	busy = true
	# 向运行时请求当前单位的行动方案
	var _plan := runtime.AiPlan(unit)
	match str(_plan.get("action", "wait")):
		"skill":
			await PlayEvents(runtime.UseSkill(str(_plan.get("skillId", "")),
				str(_plan.get("targetUid", "")), _plan.get("targetCell", Vector2i(-1, -1))))
		# 先移动到目标格 若战斗未结束再释放技能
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
	# 战斗未结束时 停顿片刻后结束回合并进入下一行动
	if runtime.IsFinished():
		ShowResult()
		return
	await get_tree().create_timer(0.15).timeout
	await PlayEvents(runtime.EndTurn())
	await AfterTurn()



# 点击棋盘格子 按当前阶段执行移动 施法或使用物品
func OnCellClicked(cell: Vector2i) -> void:
	if busy or finished or runtime.IsFinished():
		return
	# 取得当前行动单位
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty() or str(_unit.get("side", "")) != "blue":
		return
	if phase == "itemTarget":
		if not board.TargetCells.has(cell):
			return
		# 取出物品目标格上的单位
		var _itemTarget := runtime.UnitAt(cell)
		await UseItem(targetItem, str(_itemTarget.get("uid", "")), cell)
		return
	if phase == "target":
		if not board.TargetCells.has(cell):
			return
		if confirmToggle.button_pressed:
			BeginTargetConfirm(cell)
			return
		# 取出技能目标格上的单位
		var _target := runtime.UnitAt(cell)
		await Cast(targetSkill, str(_target.get("uid", "")), cell)
		return
	if phase == "move":
		# 重新取得当前行动单位
		var _moveCurrent := runtime.CurrentUnit()
		# 当前行动单位 UID
		var _moveUid := str(_moveCurrent.get("uid", ""))
		if board.MoveCells.has(cell):
			
			if _moveUid.is_empty() or panelUnitUid != _moveUid:
				if not _moveCurrent.is_empty():
					UpdatePanel(_moveCurrent)
				return
			# 面板仍对应当前单位时执行移动 并切到行动阶段
			busy = true
			board.ClearHighlights()
			await PlayEvents(runtime.MoveCurrent(cell))
			phase = "act"
			busy = false
			RefreshState()
			return
		# 点击非移动格时展示被点单位信息
		var _other := runtime.UnitAt(cell)
		if not _other.is_empty():
			UpdatePanel(_other)
		else:
			UpdatePanel(runtime.CurrentUnit())



# 右键棋盘 在选目标阶段取消选择
func OnCellRightClicked(_cell: Vector2i) -> void:
	if phase == "target" or phase == "itemTarget":
		CancelTargeting()



# 点击技能按钮 判断能否直接释放或进入选目标
func OnSkillPressed(skillId: String) -> void:
	if busy or finished or runtime.IsFinished():
		return
	# 取得当前行动单位
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty() or str(_unit.get("side", "")) != "blue":
		return
	if str(_unit.get("uid", "")) != panelUnitUid:
		return
	if not runtime.CanUseSkill(_unit, skillId):
		return
	pinnedDesc = str(runtime.SkillById(skillId).get("desc", ""))
	ShowSkillDesc(pinnedDesc)
	# 查询技能定义
	var _skill := runtime.SkillById(skillId)
	# 技能作用形状
	var _shape := str(_skill.get("shape", "point"))
	if _shape == "all" or _shape == "random":
		await Cast(skillId, "")
		return
	if phase == "target" and targetSkill == skillId:
		
		ReleaseInPlace()
		return
	StartTargeting(skillId)



# 点击使用物品按钮 打开或关闭战斗物品弹窗
func OnItemButtonPressed() -> void:
	if busy or finished or runtime.IsFinished():
		return
	# 取得当前行动单位
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty() or str(_unit.get("side", "")) != "blue":
		return
	if UIMgr.Instance.IsViewOpen(&"battleItems"):
		UIMgr.Instance.CloseView(&"battleItems")
		return
	# 恢复被隐藏的空物品栏位后打开战斗物品弹窗
	if service != null:
		service.RestoreEmptyBattleItems()
	UIMgr.Instance.OpenPopup(&"battleItems", {
		"items": BattleItemEntries(),
		"onSelect": Callable(self, "OnBattleItemSelected"),
	}, true)



# 整理蓝方战斗物品为弹窗条目
func BattleItemEntries() -> Array:
	# 条目结果列表
	var _entries: Array = []
	# 蓝方持有的战斗物品数量表
	var _pool: Dictionary = runtime.BattleItemsOf("blue")
	# 遍历物品池
	for _rawId in _pool.keys():
		# 物品 ID
		var _itemId := str(_rawId)
		# 持有数量
		var _qty := int(_pool[_rawId])
		if _qty <= 0:
			continue
		# 物品定义
		var _def: Dictionary = runtime.ItemDef(_itemId)
		if _def.is_empty():
			continue
		# 物品类型
		var _kind := ITEM_RULES.TypeOf(_def)
		# 弹窗条目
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



# 选中战斗物品 自身目标直接使用 否则进入选目标
func OnBattleItemSelected(itemId: String) -> void:
	if busy or finished or runtime.IsFinished():
		return
	# 取得当前行动单位
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty() or str(_unit.get("side", "")) != "blue":
		return
	# 物品定义
	var _def: Dictionary = runtime.ItemDef(itemId)
	# 物品战斗使用配置
	var _use: Dictionary = _def.get("battleUse", {}) as Dictionary
	if str(_use.get("target", "ally")) == "self":
		await UseItem(itemId, str(_unit.get("uid", "")))
		return
	StartItemTargeting(itemId)



# 进入物品选目标阶段 标出可选格子
func StartItemTargeting(itemId: String) -> void:
	# 取得当前行动单位
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty():
		return
	targetSkill = ""
	targetItem = itemId
	phase = "itemTarget"
	board.SetMoveCells({})
	# 物品可选目标格
	var _cells: Dictionary = runtime.ItemTargetCells(_unit, itemId)
	board.SetTargetCells(_cells)
	
	# 目标单位脚印列表
	var _footprints: Array = []
	# 已记录脚印的单位
	var _seen: Dictionary = {}
	# 遍历可选目标格
	for _rawCell in _cells.keys():
		# 目标格坐标
		var _cell: Vector2i = _rawCell
		# 格子上的单位
		var _target: Dictionary = runtime.UnitAt(_cell)
		# 格子上的单位 UID
		var _targetUid := str(_target.get("uid", ""))
		if _targetUid.is_empty() or _seen.has(_targetUid):
			continue
		_seen[_targetUid] = true
		_footprints.append({
			"anchor": _target.get("pos", Vector2i(-1, -1)),
			"size": runtime.UnitSize(_target),
			"uid": _targetUid,
		})
	# 将目标脚印与当前单位高亮交给棋盘 并显示取消键
	board.SetTargetFootprints(_footprints)
	board.SetCurrentCells(runtime.UnitCells(_unit), BattleGridBoard.COLOR_CURRENT)
	cancelButton.show()
	UpdatePanel(_unit)



# 使用物品 播放结果事件并推进回合
func UseItem(itemId: String, targetUid: String, targetCell: Vector2i = Vector2i(-1, -1)) -> void:
	busy = true
	phase = "act"
	board.ClearHighlights()
	cancelButton.hide()
	# 让运行时执行物品使用
	var _events: Array = runtime.UseItem(itemId, targetUid, targetCell)
	if _events.is_empty():
		busy = false
		Ui.Toast("无法使用该物品")
		StartItemTargeting(itemId)
		return
	# 播放物品事件 刷新界面并判定胜负或结束回合
	await PlayEvents(_events)
	RefreshState()
	if runtime.IsFinished():
		ShowResult()
		return
	await get_tree().create_timer(0.15).timeout
	await PlayEvents(runtime.EndTurn())
	await AfterTurn()



# 原地释放当前选中技能 用于再点同一技能或快捷键
func ReleaseInPlace() -> void:
	if busy or finished or phase != "target" or targetSkill.is_empty():
		return
	# 取得当前行动单位
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty() or str(_unit.get("side", "")) != "blue":
		return
	# 当前单位所在格子
	var _origin: Vector2i = _unit.get("pos", Vector2i(-1, -1))
	if _origin.x < 0:
		return
	if confirmToggle.button_pressed:
		BeginTargetConfirm(_origin)
	else:
		await Cast(targetSkill, "", _origin)



# 取消键处理 选目标时取消 否则恢复当前单位面板
func InputCancel() -> bool:
	if busy or finished or not is_visible_in_tree():
		return false
	if phase == "target" or phase == "itemTarget":
		CancelTargeting()
	else:
		# 取得当前行动单位
		var _current := runtime.CurrentUnit()
		if not _current.is_empty():
			UpdatePanel(_current)
	return true



# 原地施法快捷键处理
func InputCastInPlace() -> bool:
	if phase != "target" or busy or finished or not is_visible_in_tree():
		return false
	ReleaseInPlace()
	return true



# 进入技能选目标阶段 标出可选格与目标脚印
func StartTargeting(skillId: String) -> void:
	targetItem = ""
	# 取得当前行动单位
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty():
		return
	# 技能定义
	var _skill := runtime.SkillById(skillId)
	targetSkill = skillId
	phase = "target"
	# 清空移动高亮 标出目标格与脚印 显示取消键
	board.SetMoveCells({})
	board.SetCurrentCells(runtime.UnitCells(_unit), BattleGridBoard.COLOR_CURRENT)
	board.SetTargetCells(CellsToDict(runtime.SkillRangeCells(_unit, _skill)))
	board.SetTargetFootprints(TargetFootprintsFor(_unit, _skill))
	board.SetHoverPreview(confirmToggle.button_pressed)
	cancelButton.show()
	UpdatePanel(_unit)



# 弹出二次确认框 暂存待释放技能与目标
func BeginTargetConfirm(cell: Vector2i) -> void:
	busy = true
	board.SetSelectedCells([cell])
	# 目标格上的单位
	var _target := runtime.UnitAt(cell)
	# 目标单位 UID
	var _targetUid := str(_target.get("uid", ""))
	# 目标是否有效
	var _valid := not _target.is_empty() and runtime.IsValidTarget(targetSkill, _targetUid)
	# 技能定义
	var _skill := runtime.SkillById(targetSkill)
	pendingCast = {
		"skillId": targetSkill,
		"targetUid": _targetUid if _valid else "",
		"cell": cell,
	}
	# 确认框正文
	var _body := ""
	if _valid:
		_body = "对「%s」释放「%s」？\n点「确定」释放，点「取消」重新选点。" % [
			str(_target.get("name", "")), str(_skill.get("name", targetSkill))]
	else:
		_body = "在 (%d, %d) 释放「%s」？\n点「确定」释放，点「取消」重新选点。" % [
			cell.x + 1, cell.y + 1, str(_skill.get("name", targetSkill))]
	Ui.Confirm("确定攻击点", _body, OnCastConfirmed, OnCastCancelled, "确定", "取消", "right", 0.35)



# 二次确认通过后执行施法
func OnCastConfirmed() -> void:
	if pendingCast.is_empty():
		return
	# 取出暂存的施法信息
	var _pending := pendingCast
	pendingCast = {}
	board.SetSelectedCells([])
	await Cast(str(_pending.get("skillId", "")), str(_pending.get("targetUid", "")),
		_pending.get("cell", Vector2i(-1, -1)))



# 二次确认取消后清理暂存并恢复操作
func OnCastCancelled() -> void:
	pendingCast = {}
	board.SetSelectedCells([])
	busy = false
	UpdateActionButtons()



# 切换施法二次确认开关并保存设置
func OnConfirmToggle(pressed: bool) -> void:
	Kernel.Saves.SetValue("settings/skillConfirm", pressed)
	board.SetSelectedCells([])
	board.SetHoverPreview(pressed and not board.TargetCells.is_empty())



# 释放技能 播放事件并推进回合
func Cast(skillId: String, targetUid: String, targetCell: Vector2i = Vector2i(-1, -1)) -> void:
	busy = true
	phase = "act"
	board.ClearHighlights()
	cancelButton.hide()
	# 让运行时执行技能
	var _events: Array = runtime.UseSkill(skillId, targetUid, targetCell)
	if _events.is_empty():
		
		busy = false
		Ui.Toast("没有命中目标")
		# 技能作用形状
		var _shape := str(runtime.SkillById(skillId).get("shape", "point"))
		if _shape == "all" or _shape == "random":
			CancelTargeting()
		else:
			StartTargeting(skillId)
		return
	# 播放技能事件 刷新界面后判定胜负或结束回合
	await PlayEvents(_events)
	RefreshState()
	if runtime.IsFinished():
		ShowResult()
		return
	await get_tree().create_timer(0.15).timeout
	await PlayEvents(runtime.EndTurn())
	await AfterTurn()



# 点击等待按钮 直接结束当前回合
func OnWaitPressed() -> void:
	if busy or finished or runtime.IsFinished():
		return
	# 取得当前行动单位
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty() or str(_unit.get("side", "")) != "blue":
		return
	busy = true
	board.ClearHighlights()
	cancelButton.hide()
	await PlayEvents(runtime.EndTurn())
	await AfterTurn()



# 取消目标选择 清理高亮并恢复移动或行动阶段
func CancelTargeting() -> void:
	targetSkill = ""
	targetItem = ""
	pendingCast = {}
	board.SetTargetCells({})
	board.SetTargetFootprints([])
	board.SetSelectedCells([])
	cancelButton.hide()
	# 取得当前行动单位
	var _unit := runtime.CurrentUnit()
	if _unit.is_empty():
		return
	# 按是否已移动恢复行动或移动阶段 并刷新范围与面板
	if runtime.HasMoved(_unit):
		phase = "act"
	else:
		phase = "move"
		board.SetMoveCells(MoveCells(_unit))
	board.SetCurrentCells(runtime.UnitCells(_unit), FrameColorFor(_unit))
	UpdatePanel(_unit)



# 依次播放运行时事件 驱动日志 动画与棋子阵亡
func PlayEvents(events: Array) -> void:
	# 遍历事件列表
	for _raw in events:
		if not (_raw is Dictionary):
			continue
		# 当前事件字典
		var _event: Dictionary = _raw
		match str(_event.get("type", "")):
			"log":
				AppendLog(str(_event.get("text", "")))
			"round":
				roundLabel.text = "第 %d 回合" % int(_event.get("round", 1))
			"turn":
				RefreshTurnBar()
				# 回合切换到的单位
				var _turnUnit := runtime.UnitByUid(str(_event.get("uid", "")))
				board.SetCurrentCells(runtime.UnitCells(_turnUnit), FrameColorFor(_turnUnit))
			"move":
				# 移动路径
				var _path: Array = _event.get("path", [])
				await board.AnimateMove(str(_event.get("uid", "")), _path)
			"skill":
				# 施法者 UID
				var _caster := str(_event.get("uid", ""))
				# 技能定义
				var _skill := runtime.SkillById(str(_event.get("skillId", "")))
				# 施法者位置
				var _casterPos := PosOf(_caster)
				# 被命中的目标 UID 列表
				var _targetUids: Array = _event.get("targetUids", [])
				if _targetUids.is_empty():
					# 技能落点格子
					var _origin: Vector2i = _event.get("originCell", Vector2i(-1, -1))
					if _origin.x >= 0:
						board.SpawnFloatAt(_origin, "落空", Color("9c9483"))
				elif runtime.SkillRange(_skill) <= 1 and _casterPos.x >= 0:
					# 首个目标位置
					var _targetPos := PosOf(str(_targetUids[0]))
					if _targetPos.x >= 0:
						board.Lunge(_caster, _casterPos, _targetPos)
			"enchant":
				# 触发附魔的单位 UID
				var _enchantUid := str(_event.get("uid", ""))
				# 触发附魔的单位
				var _enchantUnit := runtime.UnitByUid(_enchantUid)
				AppendLog("%s 触发附魔「%s」" % [
					str(_enchantUnit.get("name", "")), str(_event.get("skillName", ""))])
				board.SpawnFloat(_enchantUid, "附魔", Color("c9a227"))
			"damage":
				await PlayDamage(_event)
			"heal":
				# 治疗飘字前缀 附魔治疗单独标记
				var _healPrefix := "附魔 " if bool(_event.get("enchant", false)) else ""
				board.SpawnFloat(str(_event.get("targetUid", "")),
					_healPrefix + "+%d" % int(_event.get("amount", 0)), Color("6cc38d"))
			# 死亡事件移除棋子 其余事件忽略 最后同步全部棋子
			"death":
				board.KillToken(str(_event.get("uid", "")))
			"status":
				pass
			_:
				pass
	SyncTokens()



# 播放伤害事件 显示未命中或伤害飘字
func PlayDamage(event: Dictionary) -> void:
	# 受击单位 UID
	var _targetUid := str(event.get("targetUid", ""))
	if bool(event.get("missed", false)):
		# 未命中飘字文本
		var _text := "闪避" if bool(event.get("dodged", false)) else "未命中"
		board.SpawnFloat(_targetUid, _text, Color("9c9483"))
		await get_tree().create_timer(0.1).timeout
		return
	# 伤害数值
	var _amount := int(event.get("amount", 0))
	# 伤害前缀 反击或附魔
	var _prefix := ""
	if bool(event.get("counter", false)):
		_prefix += "反击 "
	if bool(event.get("enchant", false)):
		_prefix += "附魔 "
	# 伤害飘字颜色 默认红色
	var _color := Color("e06158")
	if bool(event.get("blocked", false)):
		_color = Color("e0b958")
	if bool(event.get("statusTick", false)):
		_color = Color("e08a4a")
	board.SpawnFloat(_targetUid, _prefix + "-%d" % _amount, _color, bool(event.get("crit", false)))
	board.FlashToken(_targetUid)
	await get_tree().create_timer(0.12).timeout



# 刷新整页状态 包括回合 棋子 行动条和右侧面板
func RefreshState() -> void:
	# 战斗状态字典
	var _state := runtime.GetState()
	roundLabel.text = "第 %d 回合" % int(_state.get("round", 1))
	SyncTokens()
	RefreshTurnBar()
	# 取得当前行动单位
	var _unit := runtime.CurrentUnit()
	if not _unit.is_empty():
		board.SetCurrentCells(runtime.UnitCells(_unit), FrameColorFor(_unit))
	UpdatePanel(runtime.CurrentUnit())



# 按最新状态同步棋盘棋子
func SyncTokens() -> void:
	board.UpdateTokens(runtime.GetState().get("units", []))



# 重建顶部行动顺序条
func RefreshTurnBar() -> void:
	# 清空旧的行动条节点
	for _child in turnBar.get_children():
		_child.queue_free()
	# 战斗状态字典
	var _state := runtime.GetState()
	# 遍历行动条条目
	for _entry in BATTLE_VIEW_LOGIC.TurnBarEntries(_state):
		# 单个行动条条目
		var _row: Dictionary = _entry
		# 是否为当前行动单位
		var _isCurrent := bool(_row.get("isCurrent", false))
		# 行动条单元容器
		var _chip := PanelContainer.new()
		_chip.custom_minimum_size = Vector2(76, 34)
		# 单元背景样式
		var _style := StyleBoxFlat.new()
		_style.bg_color = Color(0.16, 0.14, 0.09, 0.95) if _isCurrent else Color(0.08, 0.1, 0.14, 0.92)
		_style.border_color = BATTLE_VIEW_LOGIC.SideAccentColor(str(_row.get("side", "")))
		_style.set_border_width_all(2 if _isCurrent else 1)
		_style.set_corner_radius_all(8)
		_chip.add_theme_stylebox_override("panel", _style)
		if bool(_row.get("hasActed", false)) and not _isCurrent:
			_chip.modulate = Color(1, 1, 1, 0.45)
		# 行动条名字文本
		var _label := Label.new()
		_label.text = str(_row.get("name", ""))
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_label.add_theme_font_size_override("font_size", 14)
		# 行动条名字按阵营着色，当前行动者提亮。
		var _side := str(_row.get("side", ""))
		var _nameColor := BATTLE_VIEW_LOGIC.SideNameColor(_side)
		if _isCurrent:
			_nameColor = _nameColor.lightened(0.22)
		_label.add_theme_color_override("font_color", _nameColor)
		_chip.add_child(_label)
		turnBar.add_child(_chip)



# 刷新右侧单位面板 显示属性 条值 状态或技能
func UpdatePanel(unit: Dictionary) -> void:
	if unit.is_empty():
		return
	# 当前行动单位
	var _current := runtime.CurrentUnit()
	# 面板单位是否为当前行动单位
	var _isCurrent := not _current.is_empty() and str(_current.get("uid", "")) == str(unit.get("uid", ""))
	selectedName.text = str(unit.get("name", ""))
	selectedName.add_theme_color_override("font_color",
		BATTLE_VIEW_LOGIC.SideNameColor(str(unit.get("side", ""))))
	# 非当前单位时加查看中前缀
	var _prefix := ""
	if not _isCurrent:
		_prefix = "查看中 · %s · " % ("敌方" if str(unit.get("side", "")) == "red" else "友方")
	# 拼出等级 攻防 速度 移动等属性摘要文本
	selectedSub.text = _prefix + "Lv.%d · 攻 %d · 防 %d · 速 %d · 移 %d" % [
		int(unit.get("level", 1)),
		int(round(float(unit.get("atk", 0.0)))),
		int(round(float(unit.get("def", 0.0)))),
		int(round(float(unit.get("speed", 0.0)))),
		int(unit.get("move", 0)),
	]
	# 最大生命值 至少为 1
	var _maxHp := maxf(1.0, float(unit.get("maxHp", 1.0)))
	# 当前生命值 限制在有效范围
	var _hp := clampf(float(unit.get("hp", 0.0)), 0.0, _maxHp)
	hpBar.max_value = _maxHp
	hpBar.value = _hp
	hpText.text = "生命 %d / %d" % [int(ceil(_hp)), int(ceil(_maxHp))]
	# 最大法力值
	var _maxMp := float(unit.get("maxMp", 0.0))
	mpBar.visible = _maxMp > 0.0
	mpText.visible = _maxMp > 0.0
	if _maxMp > 0.0:
		# 当前法力值 限制在有效范围
		var _mp := clampf(float(unit.get("mp", 0.0)), 0.0, _maxMp)
		mpBar.max_value = _maxMp
		mpBar.value = _mp
		mpText.text = "法力 %d / %d" % [int(ceil(_mp)), int(ceil(_maxMp))]
	# 状态片段列表
	var _statusParts: Array = []
	# 单位状态表
	var _statuses: Dictionary = unit.get("statuses", {})
	# 遍历单位状态
	for _statusId in _statuses.keys():
		# 单个状态记录
		var _entry: Dictionary = _statuses[_statusId]
		_statusParts.append("%s×%d(%d)" % [
			runtime.StatusName(str(_statusId)),
			int(_entry.get("stacks", 1)),
			int(_entry.get("duration", 0)),
		])
	# 写入状态栏 当前单位显示技能列表 其他单位显示状态格
	statusLabel.text = BATTLE_VIEW_LOGIC.StatusLineText(_statusParts)
	if _isCurrent:
		BuildSkillButtons(unit)
	else:
		BuildBuffGrid(unit)
		skillDesc.text = "点状态查看描述"
	SetActionVisibility(_isCurrent)
	UpdateActionButtons(unit)



# 根据是否当前单位 控制右栏技能或状态区显示
func SetActionVisibility(isCurrent: bool) -> void:
	skillsTitle.visible = true
	skillsTitle.text = "技能" if isCurrent else "状态"
	skillsScroll.visible = isCurrent
	buffScroll.visible = not isCurrent
	skillDesc.visible = true
	# 操作按钮只在当前单位面板显示 取消键仅在选目标时出现
	itemButton.visible = isCurrent
	itemButton.text = "使用物品"
	waitButton.visible = isCurrent
	aiToggle.visible = isCurrent
	confirmToggle.visible = isCurrent
	cancelButton.visible = isCurrent and (phase == "target" or phase == "itemTarget")



# 构建状态网格 每个状态显示名字和层数回合
func BuildBuffGrid(unit: Dictionary) -> void:
	# 清空旧的状态格
	for _child in buffGrid.get_children():
		_child.queue_free()
	if unit.is_empty():
		return
	# 单位状态表
	var _statuses: Dictionary = unit.get("statuses", {})
	if _statuses.is_empty():
		# 无状态时显示的提示文本
		var _empty := Label.new()
		_empty.text = "无状态"
		_empty.add_theme_font_size_override("font_size", 14)
		_empty.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
		buffGrid.add_child(_empty)
		return
	# 遍历单位状态
	for _rawId in _statuses.keys():
		# 状态 ID
		var _statusId := str(_rawId)
		# 状态记录
		var _entry: Dictionary = _statuses[_rawId]
		# 状态定义
		var _def := runtime.StatusDef(_statusId)
		# 状态显示名
		var _statusNameText := str(_def.get("name", _statusId))
		# 状态层数
		var _stacks := int(_entry.get("stacks", 1))
		# 状态剩余回合
		var _duration := int(_entry.get("duration", 0))
		# 是否为有害状态
		var _harmful := bool(_def.get("harmful", true))
		# 状态详细描述
		var _detail := BATTLE_VIEW_LOGIC.BuffDetailText(_statusNameText, str(_def.get("desc", "")), _stacks, _duration)
		# 单个状态按钮
		var _tile := Button.new()
		_tile.custom_minimum_size = Vector2(60, 60)
		_tile.pressed.connect(ShowSkillDesc.bind(_detail))
		StyleBuffTile(_tile, _harmful)
		# 状态内容边距容器
		var _margin := MarginContainer.new()
		_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_margin.add_theme_constant_override("margin_left", 2)
		_margin.add_theme_constant_override("margin_top", 4)
		_margin.add_theme_constant_override("margin_right", 2)
		_margin.add_theme_constant_override("margin_bottom", 4)
		# 状态名字与层数竖排容器
		var _box := VBoxContainer.new()
		_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_box.add_theme_constant_override("separation", 0)
		_margin.add_child(_box)
		# 状态名字标签
		var _nameLabel := Label.new()
		_nameLabel.text = _statusNameText
		_nameLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_nameLabel.add_theme_font_size_override("font_size", 14)
		_nameLabel.add_theme_color_override("font_color", Color("f0b0a4") if _harmful else Color("9fe0b0"))
		_nameLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_box.add_child(_nameLabel)
		# 状态层数与回合标签
		var _countLabel := Label.new()
		_countLabel.text = BATTLE_VIEW_LOGIC.BuffCountText(_stacks, _duration)
		_countLabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_countLabel.add_theme_font_size_override("font_size", 10)
		_countLabel.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
		_countLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_box.add_child(_countLabel)
		_tile.add_child(_margin)
		buffGrid.add_child(_tile)



# 设置状态格的普通 悬停和按下样式
func StyleBuffTile(tile: Button, harmful: bool) -> void:
	# 状态格普通样式
	var _normal := StyleBoxFlat.new()
	_normal.bg_color = Color(0.16, 0.10, 0.12, 0.95) if harmful else Color(0.09, 0.15, 0.13, 0.95)
	_normal.border_color = Color("c86a5c") if harmful else Color("6cc38d")
	_normal.set_border_width_all(1)
	_normal.set_corner_radius_all(8)
	# 状态格悬停与按下样式
	var _hover := _normal.duplicate() as StyleBoxFlat
	_hover.bg_color = Color(0.24, 0.15, 0.17, 0.98) if harmful else Color(0.13, 0.22, 0.18, 0.98)
	_hover.border_width_top = 2
	_hover.border_width_bottom = 2
	_hover.border_width_left = 2
	_hover.border_width_right = 2
	tile.add_theme_stylebox_override("normal", _normal)
	tile.add_theme_stylebox_override("hover", _hover)
	tile.add_theme_stylebox_override("pressed", _hover)



# 构建技能按钮列表 当前单位可操作时显示
func BuildSkillButtons(unit: Dictionary) -> void:
	# 清空旧的技能按钮
	for _child in skillsBox.get_children():
		_child.queue_free()
	# 单位 UID
	var _unitUid := str(unit.get("uid", ""))
	if _unitUid != panelUnitUid:
		panelUnitUid = _unitUid
		pinnedDesc = ""
	# 单位技能列表
	var _rawSkills: Array = unit.get("skills", [])
	if _rawSkills.is_empty():
		# 无技能时显示的提示文本
		var _empty := Label.new()
		_empty.text = "无技能"
		_empty.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
		skillsBox.add_child(_empty)
		ShowSkillDesc(IdleDescText())
		return
	# 当前行动单位
	var _current := runtime.CurrentUnit()
	# 面板单位是否为当前行动单位
	var _isCurrent := not _current.is_empty() and str(_current.get("uid", "")) == str(unit.get("uid", ""))
	# 是否轮到玩家操作该单位
	var _playerTurn := IsPlayerTurn() and _isCurrent
	# 遍历单位技能
	for _entry in _rawSkills:
		# 技能 ID
		var _skillId := str(_entry.get("id", ""))
		# 技能定义, 按单位掌握的最高等级放大 .
		var _skill := runtime.SkillForCast(unit, _skillId)
		if _skill.is_empty():
			continue
		# 技能描述文本
		var _descText := str(_skill.get("desc", ""))
		# 单个技能按钮
		var _row := Button.new()
		_row.custom_minimum_size = Vector2(0, 48)
		_row.disabled = busy or not _playerTurn or runtime.HasActed(unit) or not runtime.CanUseSkill(unit, _skillId)
		if _row.disabled:
			_row.modulate = Color(1, 1, 1, 0.55)
		# 绑定技能按钮点击与悬停回调 移出时恢复空闲描述
		_row.pressed.connect(OnSkillPressed.bind(_skillId))
		_row.mouse_entered.connect(OnSkillHover.bind(_descText))
		_row.mouse_exited.connect(OnSkillUnhover)
		_row.add_child(SkillRow(unit, _skillId, _skill, _entry))
		skillsBox.add_child(_row)
	ShowSkillDesc(IdleDescText())



# 技能悬停时显示该技能描述
func OnSkillHover(desc: String) -> void:
	ShowSkillDesc(desc)



# 技能移出时恢复默认或固定描述
func OnSkillUnhover() -> void:
	ShowSkillDesc(IdleDescText())



# 空闲时技能描述区显示文本
func IdleDescText() -> String:
	return pinnedDesc if not pinnedDesc.is_empty() else "点技能查看描述"



# 设置技能描述区文本
func ShowSkillDesc(text: String) -> void:
	if skillDesc != null:
		skillDesc.text = text



# 生成单个技能按钮的内部排版
func SkillRow(unit: Dictionary, skillId: String, skill: Dictionary, entry: Dictionary) -> Control:
	# 技能行边距容器
	var _margin := MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_theme_constant_override("margin_left", 8)
	_margin.add_theme_constant_override("margin_top", 3)
	_margin.add_theme_constant_override("margin_right", 8)
	_margin.add_theme_constant_override("margin_bottom", 3)
	# 技能名与信息竖排容器
	var _box := VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 0)
	_margin.add_child(_box)
	# 技能标题横排容器
	var _title := HBoxContainer.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 技能名字标签
	var _nameLabel := Label.new()
	_nameLabel.text = str(skill.get("name", skillId))
	_nameLabel.size_flags_horizontal = 3
	_nameLabel.add_theme_font_size_override("font_size", 18)
	_nameLabel.add_theme_color_override("font_color", ConstDefine.COLOR_GOLD)
	_nameLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_child(_nameLabel)
	# 技能等级标签
	var _levelLabel := Label.new()
	_levelLabel.text = "Lv.%d" % maxi(1, int(entry.get("level", 1)))
	_levelLabel.add_theme_font_size_override("font_size", 12)
	_levelLabel.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
	_levelLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_child(_levelLabel)
	_box.add_child(_title)
	# 技能范围形状文本
	var _shapeText := BATTLE_VIEW_LOGIC.ShapeTextWithAoe(str(skill.get("shape", "point")), int(skill.get("aoeRadius", 0)))
	# 技能伤害与消耗信息标签
	var _info := Label.new()
	_info.text = "伤害 %s · %s · 范围%d · %s" % [
		SkillDamageText(skill),
		SkillCostText(unit, skillId, skill),
		runtime.SkillRange(skill),
		_shapeText,
	]
	# 用小字显示技能伤害 消耗 射程与范围形状
	_info.add_theme_font_size_override("font_size", 12)
	_info.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
	_info.clip_text = true
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_info)
	return _margin



# 技能伤害文本 复用通用逻辑
func SkillDamageText(skill: Dictionary) -> String:
	return BATTLE_VIEW_LOGIC.SkillDamageText(skill)



# 技能消耗文本 显示冷却与资源
func SkillCostText(unit: Dictionary, skillId: String, skill: Dictionary) -> String:
	return BATTLE_VIEW_LOGIC.SkillCostText(skill.get("costs", []), runtime.CooldownLeft(unit, skillId))



# 刷新等待 物品和取消按钮的可用状态
func UpdateActionButtons(unit: Dictionary = {}) -> void:
	if unit.is_empty():
		unit = runtime.CurrentUnit()
	# 当前行动单位
	var _current := runtime.CurrentUnit()
	# 面板单位是否为当前行动单位
	var _isCurrent := not unit.is_empty() and not _current.is_empty() \
		and str(unit.get("uid", "")) == str(_current.get("uid", ""))
	# 玩家能否操作当前单位
	var _canAct := IsPlayerTurn() and _isCurrent and not busy and not runtime.HasActed(_current)
	waitButton.disabled = not _canAct
	itemButton.disabled = not _canAct
	cancelButton.visible = _isCurrent and (phase == "target" or phase == "itemTarget")



# 判断当前是否为玩家可操作的蓝方回合
func IsPlayerTurn() -> bool:
	if runtime.IsFinished():
		return false
	# 当前行动单位
	var _unit := runtime.CurrentUnit()
	return not _unit.is_empty() and str(_unit.get("side", "")) == "blue"



# 显示战斗结算 胜利或超时走普通结算 战败走复活遮罩
func ShowResult() -> void:
	if finished:
		return
	finished = true
	busy = true
	phase = "done"
	board.ClearHighlights()
	cancelButton.hide()
	# 让服务生成结算结果
	var _result: Dictionary = await service.PrepareResult()
	
	# 结算结果类型
	var _outcome := str(_result.get("outcome", ""))
	# 是否为胜利
	var _victory := _outcome == "victory"
	if _outcome == "defeat":
		
		resultOverlay.hide()
		ShowDefeatOverlay()
		return
	# 按结果类型设置胜利 超时或败北标题与颜色
	match _outcome:
		"victory":
			resultTitle.text = "胜利"
		"timeout":
			resultTitle.text = "超时"
		_:
			resultTitle.text = "败北"
	resultTitle.add_theme_color_override("font_color", Color("e8c77a") if _victory else Color("d95c52"))
	# 蓝方存活人数
	var _alive := BATTLE_VIEW_LOGIC.AliveCount(runtime.GetState().get("units", []), "blue")
	resultSummary.text = "回合 %d  /  %d 人存活" % [int(_result.get("rounds", 0)), _alive]
	rewardsLabel.text = FormatRewards(_result)
	resultOverlay.show()



# 格式化结算奖励文本
func FormatRewards(result: Dictionary) -> String:
	return FormatResultRewards(result, DataMgr.Instance)



# 静态格式化奖励 合并物品 金币 附魔尘与经验
static func FormatResultRewards(result: Dictionary, dataService: Variant) -> String:
	if not bool(result.get("victory", false)):
		return "没有获得战利品。"
	# 奖励文本片段
	var _parts: Array = []
	# 按物品合并的数量表
	var _lootTotals: Dictionary = {}
	# 物品首次出现顺序
	var _lootOrder: Array = []
	# 遍历奖励物品
	for _raw in result.get("rewards", []):
		if not (_raw is Dictionary):
			continue
		# 单条奖励记录
		var _entry: Dictionary = _raw
		# 物品 ID
		var _itemId := str(_entry.get("id", "")).strip_edges()
		# 奖励数量
		var _qty := maxi(0, int(_entry.get("qty", 1)))
		if _itemId.is_empty() or _qty <= 0:
			continue
		if not _lootTotals.has(_itemId):
			_lootTotals[_itemId] = 0
			_lootOrder.append(_itemId)
		_lootTotals[_itemId] = int(_lootTotals[_itemId]) + _qty
	# 按首次出现顺序输出物品奖励
	for _itemId in _lootOrder:
		# 物品定义
		var _def: Dictionary = {}
		if dataService != null:
			_def = dataService.Item(str(_itemId))
		_parts.append("%s ×%d" % [str(_def.get("name", _itemId)), int(_lootTotals[_itemId])])
	# 货币奖励
	var _currency: Dictionary = result.get("currencyRewards", {})
	if int(_currency.get("gold", 0)) > 0:
		_parts.append("金币 ×%d" % int(_currency["gold"]))
	if int(_currency.get("enchantDust", 0)) > 0:
		_parts.append("附魔尘 ×%d" % int(_currency["enchantDust"]))
	# 经验奖励列表
	var _expRows: Array = result.get("expRewards", [])
	if not _expRows.is_empty():
		# 经验奖励片段
		var _expParts: Array = []
		# 遍历经验奖励
		for _raw in _expRows:
			# 单条经验记录
			var _row: Dictionary = _raw
			# 英雄 ID
			var _heroId := str(_row.get("heroId", ""))
			# 英雄定义
			var _heroDef: Dictionary = {}
			if dataService != null:
				_heroDef = dataService.Hero(_heroId)
			# 英雄经验文本
			var _label := "%s +%d" % [str(_heroDef.get("name", _heroId)), int(_row.get("exp", 0))]
			if bool(_row.get("levelUp", false)):
				_label += "（升级）"
			_expParts.append(_label)
		_parts.append("经验 " + " / ".join(_expParts))
	return "  /  ".join(_parts) if not _parts.is_empty() else "没有获得战利品。"



# 关闭结算界面并通知服务完成战斗
func OnResultClose() -> void:
	if not finished:
		return
	Close()
	service.CompleteBattle()



# 创建战败复活遮罩并绑定按钮
func ShowDefeatOverlay() -> void:
	# 实例化战败场景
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



# 取得当前复活羽毛消耗
func ReviveCost() -> int:
	return MetaMgr.Instance.ReviveCost() if MetaMgr.IsLive() else 1



# 统计拥有的复活羽毛数量
func FeatherCount() -> int:
	# 数据服务
	var _data := Kernel.GetService("data")
	return int(_data.CountItem(REVIVE_FEATHER)) if _data != null else 0



# 刷新战败遮罩上的复活消耗与持有数量
func RefreshDefeatCost() -> void:
	if defeatOverlay != null and is_instance_valid(defeatOverlay):
		defeatOverlay.SetReviveCost(ReviveCost(), FeatherCount())



# 设置战败遮罩忙碌状态 防止重复点击
func SetDefeatBusy(value: bool) -> void:
	defeatReviveBusy = value
	if defeatOverlay != null and is_instance_valid(defeatOverlay):
		defeatOverlay.SetBusy(value)



# 点击复活 扣除羽毛并回到起点继续游戏
func OnDefeatRevive() -> void:
	if defeatReviveBusy or closing:
		return
	SetDefeatBusy(true)
	# 所需羽毛数量
	var _cost := ReviveCost()
	# 当前拥有羽毛数量
	var _owned := FeatherCount()
	if _owned < _cost:
		PromptFeatherAd(_owned, _cost)
		return
	# 数据服务
	var _data := Kernel.GetService("data")
	if _data == null:
		SetDefeatBusy(false)
		return
	var _isRemoteFeather := bool(_data.IsFeatherRemote()) if _data.has_method("IsFeatherRemote") else false
	var _spendRes: Dictionary = await _data.SpendFeatherAsync("revive", "", "", _cost)
	if not is_instance_valid(self):
		return
	if not bool(_spendRes.get("ok", false)):
		RefreshDefeatCost()
		if UIMgr.IsLive():
			var _err := str(_spendRes.get("error", ""))
			UIMgr.Instance.Toast("羽毛不足，请先获取羽毛。" if _err == "insufficientFunds" else "复活请求失败，请稍后重试。")
		SetDefeatBusy(false)
		return
	if MetaMgr.IsLive():
		if not _isRemoteFeather:
			MetaMgr.Instance.MarkRevive()
		MetaMgr.Instance.SetPendingDefeat(false)
	# 当前世界场景
	var _world := get_tree().current_scene
	OnResultClose()
	if _world != null and is_instance_valid(_world) and _world.has_method("ReviveAtStart"):
		_world.ReviveAtStart()



# 羽毛不足时提示观看广告获取
func PromptFeatherAd(owned: int, cost: int) -> void:
	if not UIMgr.IsLive():
		SetDefeatBusy(false)
		return
	UIMgr.Instance.Confirm("羽毛不足",
		"复活需要羽毛 ×%d（拥有 %d）。\n观看一段视频可获得 1 个羽毛。" % [cost, owned],
		OnFeatherAdConfirmed, func() -> void: SetDefeatBusy(false), "确定", "取消")



# 广告确认后发放奖励并刷新复活消耗
func OnFeatherAdConfirmed() -> void:
	# 请求播放激励广告
	var _result: Dictionary = await Kernel.Ads.ShowRewarded()
	if not is_instance_valid(self):
		return
	if not (bool(_result.get("ok", false)) and bool(_result.get("rewarded", false)) and bool(_result.get("granted", false))):
		if UIMgr.IsLive():
			UIMgr.Instance.Toast("广告未能完成，请稍后再试。")
		SetDefeatBusy(false)
		return
	# 数据服务
	var _data := Kernel.GetService("data")
	if _data != null:
		var _adRes: Dictionary = await _data.ClaimFeatherAdRewardAsync(str(_result.get("requestId", "")))
		if not is_instance_valid(self):
			return
		if not bool(_adRes.get("ok", false)) and UIMgr.IsLive():
			var _adErr := str(_adRes.get("error", ""))
			if _adErr == "adDailyLimit":
				UIMgr.Instance.Toast("今日广告奖励已达上限。")
			elif _adErr == "adCooldown":
				var _waitSec := maxi(1, int(ceil(float(_adRes.get("retryAfterMs", 1000)) / 1000.0)))
				UIMgr.Instance.Toast("广告冷却中，请 %d 秒后再试。" % _waitSec)
			else:
				UIMgr.Instance.Toast("奖励领取失败，请稍后再试。")
	RefreshDefeatCost()
	SetDefeatBusy(false)



# 点击返回 清理状态并结束本次探索
func OnDefeatBack() -> void:
	if defeatReviveBusy or closing:
		return
	SetDefeatBusy(true)
	# 当前世界场景
	var _world := get_tree().current_scene
	if MetaMgr.IsLive():
		MetaMgr.Instance.SetPendingDefeat(false)
	OnResultClose()
	if _world != null and is_instance_valid(_world) and _world.has_method("EndRunAndBack"):
		await _world.EndRunAndBack()



# 返回键处理 有遮罩或已结算时拦截
func OnBack() -> bool:
	if defeatOverlay != null and is_instance_valid(defeatOverlay):
		return true
	if finished:
		OnResultClose()
	return true



# 加载战斗背景图
func LoadBackground() -> void:
	# 读取战斗背景纹理
	var _texture := Kernel.Assets.LoadTexture("art/bg/battle.webp")
	if _texture != null:
		bgTexture.texture = _texture
		bgTexture.show()
	else:
		bgTexture.hide()



# 设置生命条与法力条的填充样式
func StyleBars() -> void:
	# 生命条填充样式
	var _hpFill := StyleBoxFlat.new()
	_hpFill.bg_color = Color("6cc38d")
	_hpFill.set_corner_radius_all(5)
	hpBar.add_theme_stylebox_override("fill", _hpFill)
	# 法力条填充样式
	var _mpFill := StyleBoxFlat.new()
	_mpFill.bg_color = Color("5f8ec4")
	_mpFill.set_corner_radius_all(5)
	mpBar.add_theme_stylebox_override("fill", _mpFill)



# 设置技能与状态滚动条样式
func StyleSkillScroll() -> void:
	StyleScroll(skillsScroll)
	StyleScroll(buffScroll)



# 设置单个滚动容器的滚动条外观
func StyleScroll(scroll: ScrollContainer) -> void:
	if scroll == null:
		return
	scroll.scroll_deadzone = 12
	# 容器竖向滚动条
	var _bar: VScrollBar = scroll.get_v_scroll_bar()
	_bar.custom_minimum_size = Vector2(12, 0)
	_bar.add_theme_stylebox_override("scroll", ScrollStyle(Color(0.06, 0.08, 0.11, 0.7)))
	_bar.add_theme_stylebox_override("grabber", ScrollStyle(Color(0.55, 0.58, 0.66, 0.9)))
	_bar.add_theme_stylebox_override("grabber_highlight", ScrollStyle(Color(0.78, 0.82, 0.90, 0.95)))
	_bar.add_theme_stylebox_override("grabber_pressed", ScrollStyle(Color(0.85, 0.88, 0.95, 1.0)))



# 生成圆角滚动条样式
func ScrollStyle(color: Color) -> StyleBoxFlat:
	# 滚动条样式
	var _style := StyleBoxFlat.new()
	_style.bg_color = color
	_style.set_corner_radius_all(6)
	return _style



# 把格子数组转换为字典集合
func CellsToDict(cells: Array) -> Dictionary:
	return BATTLE_VIEW_LOGIC.CellsToDict(cells)



# 根据阶段与移动状态决定当前单位边框颜色
func FrameColorFor(unit: Dictionary) -> Color:
	if BATTLE_VIEW_LOGIC.IsMoveFrame(phase, str(unit.get("side", "")), runtime.HasMoved(unit)):
		return BattleGridBoard.COLOR_CURRENT_MOVE
	return BattleGridBoard.COLOR_CURRENT



# 构建技能影响范围的目标脚印列表
func TargetFootprintsFor(caster: Dictionary, skill: Dictionary) -> Array:
	# 脚印列表
	var _result: Array = []
	# 遍历技能目标
	for _target in runtime.TargetsFor(caster, skill):
		# 目标所在格子
		var _pos: Vector2i = _target.get("pos", Vector2i(-1, -1))
		if _pos.x < 0:
			continue
		_result.append({"anchor": _pos, "size": runtime.UnitSize(_target), "uid": str(_target.get("uid", ""))})
	return _result



# 计算当前单位可移动格子集合
func MoveCells(unit: Dictionary) -> Dictionary:
	# 结果集合
	var _result: Dictionary = {}
	# 单位占位尺寸
	var _size: Vector2i = unit.get("size", Vector2i(1, 1))
	# 遍历可达锚点
	for _raw in runtime.ReachableCells(unit):
		# 可达锚点坐标
		var _anchor: Vector2i = _raw
		# 展开单位占位覆盖的格子
		for _cell in runtime.BlockCells(_anchor, _size):
			_result[_cell] = true
	return _result



# 查询单位位置
func PosOf(uid: String) -> Vector2i:
	# 按 UID 取单位
	var _unit := runtime.UnitByUid(uid)
	return _unit.get("pos", Vector2i(-1, -1))



# 追加一行战报 并按需要排队延迟刷新
func AppendLog(text: String) -> void:
	if text.is_empty():
		return
	logLines.append(text)
	if logAutoFollow:
		while logLines.size() > 200:
			logLines.pop_front()
	# 标记战报需要刷新 同一帧只排队一次延迟重建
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
	# 日志竖向滚动条
	var _bar := logLabel.get_v_scroll_bar()
	# 刷新前保存滚动位置
	var _saved := _bar.value if _bar != null else 0.0
	logScrollGuard = true
	logLabel.text = "\n".join(logLines)
	if logAutoFollow:
		logLabel.scroll_to_line(maxi(0, logLines.size() - 1))
	elif _bar != null:
		_bar.value = _saved
	call_deferred("EndLogScrollGuard")


# 结束滚动保护 允许后续滚动回调更新跟随状态
func EndLogScrollGuard() -> void:
	logScrollGuard = false


# 用户调整战报：先停自动；如果调整后落在最底部，就恢复跟随最新。
func OnLogGuiInput(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed \
			and (event.button_index == MOUSE_BUTTON_WHEEL_UP
				or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		logAutoFollow = false
		call_deferred("SyncLogAutoFollowFromBottom")


# 拖动日志滚动条时停止自动跟随
func OnLogBarGuiInput(_event: InputEvent) -> void:
	logAutoFollow = false
	call_deferred("SyncLogAutoFollowFromBottom")


# 日志滚动变化时更新是否跟随最新
func OnLogScrollChanged(value: float) -> void:
	if logScrollGuard or logLabel == null:
		return
	# 日志竖向滚动条
	var _bar := logLabel.get_v_scroll_bar()
	if _bar == null:
		return
	logAutoFollow = value >= _bar.max_value - _bar.page - 1.0


# 滚动后若已到最底 则恢复自动跟随
func SyncLogAutoFollowFromBottom() -> void:
	if logLabel == null:
		return
	# 日志竖向滚动条
	var _bar := logLabel.get_v_scroll_bar()
	if _bar == null:
		return
	if _bar.value >= _bar.max_value - _bar.page - 1.0:
		logAutoFollow = true
