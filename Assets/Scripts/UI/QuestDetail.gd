# 任务详情面板 , 展示标题，描述，目标，条件与奖励 , 奖励格可滚动并点击看说明 .
extends Control





# 奖励格场景 .
const QUEST_REWARD_CELL_SCENE := preload("res://Assets/Resources/UI/Quest/QuestRewardCell.tscn")

# 可滚动奖励平面脚本 .
const QUEST_REWARD_PLANE := preload("res://Assets/Scripts/UI/QuestRewardPlane.gd")

# 通用面板拖拽 .
const PANEL_DRAG := preload("res://Assets/Scripts/UI/PanelDrag.gd")


# 面板宽度 .
const PANEL_WIDTH := 440.0

# 面板内边距 .
const PAD := 18.0

# 文本行高 .
const LINE_HEIGHT := 22.0

# 描述区高度 .
const DESC_HEIGHT := 72.0

# 奖励格边长 .
const CELL := 44.0

# 奖励格间距 .
const CELL_GAP := 6.0

# 奖励格步距 .
const CELL_PITCH := CELL + CELL_GAP

# 滚动条宽度 .
const SCROLL_W := 12.0

# 滚动条与内容间距 .
const SCROLL_GAP := 4.0

# 奖励区最多可见行数 .
const MAX_ITEM_ROWS := 2

# 数值奖励行高度 .
const NUMERIC_ROW_H := 24.0

# 道具说明区高度 .
const INFO_HEIGHT := 120.0

# 说明区与奖励区间距 .
const INFO_GAP := 6.0

# 说明区初始提示 .
const INFO_PROMPT := "点击道具查看说明"


# 面板关闭时广播 .
signal Closed


# 任务标题标签 .
@onready var titleLabel: Label = %DetailTitle

# 任务描述标签 .
@onready var descLabel: Label = %DetailDescription

# 目标区标题标签 .
@onready var objHeader: Label = %ObjectivesHeader

# 目标列表正文标签 .
@onready var objBody: Label = %ObjectivesBody

# 条件区标题标签 .
@onready var condHeader: Label = %ConditionsHeader

# 条件列表正文标签 .
@onready var condBody: Label = %ConditionsBody

# 奖励区标题标签 .
@onready var rewardHeader: Label = %RewardsHeader

# 数值奖励行标签 .
@onready var rewardNumeric: Label = %RewardNumeric

# 奖励道具可视区域 .
@onready var rewardArea: QuestRewardPlane = %RewardItemArea

# 奖励道具内容容器 .
@onready var rewardContent: QuestRewardPlane = %RewardItemContent

# 奖励道具纵向滚动条 .
@onready var rewardScroll: VScrollBar = %RewardItemScroll

# 道具说明滚动区域 .
@onready var rewardInfoArea: QuestRewardPlane = %RewardInfoArea

# 道具说明文本标签 .
@onready var rewardInfo: Label = %RewardInfo

# 关闭按钮 .
@onready var closeButton: Button = %DetailClose

# 四边的拖拽把手 .
@onready var dragStrips: Array = [%DragTop, %DragBottom, %DragLeft, %DragRight]


# 当前任务 id .
var questId := ""

# 奖励道具总数 .
var itemCount := 0

# 奖励道具行数 .
var itemRows := 0

# 每行可放道具格数 .
var itemCols := 7

# 道具说明当前滚动偏移 .
var infoValue := 0.0

# 道具说明最大滚动偏移 .
var infoMax := 0.0

# 道具说明内容总高度 .
var infoHeight := 0.0

# 拖拽组件 .
var panelDrag = null



# 绑定关闭，滚动与拖拽 , 初始隐藏 .
func _ready() -> void:
	closeButton.pressed.connect(OnClose)
	rewardScroll.value_changed.connect(OnItemScroll)
	rewardArea.Pitch = CELL_PITCH
	rewardContent.Pitch = CELL_PITCH
	rewardArea.Scrolled.connect(OnScrolled)
	rewardContent.Scrolled.connect(OnScrolled)
	rewardInfoArea.Pitch = 1.0
	rewardInfoArea.Scrolled.connect(OnInfoScrolled)
	
	panelDrag = PANEL_DRAG.new()
	add_child(panelDrag)
	panelDrag.Setup(self, self, get_parent() as Control, dragStrips, "settings/questDetailPos")
	visible = false



# 取拖拽组件 .
func UiDrag() -> Node:
	return panelDrag



# 按视图模型填任务详情并显示面板 .
func Open(viewModel: Dictionary) -> void:
	if viewModel.is_empty():
		return
	questId = str(viewModel.get("id", ""))
	titleLabel.text = str(viewModel.get("title", ""))
	descLabel.text = str(viewModel.get("description", ""))
	# 目标行文本列表 .
	var _objectiveLines: Array = viewModel.get("objectiveLines", [])
	objBody.text = "\n".join(_objectiveLines) if not _objectiveLines.is_empty() else "（无）"
	# 条件行文本列表 .
	var _conditionLines: Array = viewModel.get("conditionLines", [])
	condBody.text = "\n".join(_conditionLines) if not _conditionLines.is_empty() else "（无）"
	rewardNumeric.text = str(viewModel.get("numericText", ""))
	BuildRewardCells(viewModel.get("rewardCells", []))
	Layout(_objectiveLines.size(), _conditionLines.size())
	visible = true



# 隐藏面板并广播关闭 .
func Close() -> void:
	visible = false
	Closed.emit()



# 面板是否打开 .
func IsOpen() -> bool:
	return visible



# 当前显示的任务 id .
func CurrentQuest() -> String:
	return questId



# 关闭按钮回调 .
func OnClose() -> void:
	Close()



# 重建奖励格 , 按列数排布并配置滚动条 .
func BuildRewardCells(cells: Array) -> void:
	# 先清空旧奖励格 .
	for _child in rewardContent.get_children():
		_child.free()
	itemCount = cells.size()
	itemCols = maxi(1, int((PANEL_WIDTH - 2.0 * PAD - SCROLL_W - SCROLL_GAP) / CELL_PITCH))
	itemRows = int(ceil(float(itemCount) / float(itemCols))) if itemCount > 0 else 0
	# 逐个奖励格排布 .
	for _index in range(itemCount):
		# 当前格数据 .
		var _cellData: Dictionary = cells[_index]
		# 所在列 .
		var _col := _index % itemCols
		@warning_ignore("integer_division")
		# 所在行 .
		var _row := _index / itemCols
		# 实例化的奖励格 .
		var _cell := QUEST_REWARD_CELL_SCENE.instantiate()
		_cell.offset_left = float(_col) * CELL_PITCH
		_cell.offset_top = float(_row) * CELL_PITCH
		_cell.offset_right = _cell.offset_left + CELL
		_cell.offset_bottom = _cell.offset_top + CELL
		# 图标资源名 .
		var _iconName := str(_cellData.get("icon", ""))
		# 图标贴图 .
		var _texture: Texture2D = null
		if Kernel.Assets != null and not _iconName.is_empty():
			_texture = Kernel.Assets.LoadIcon(_iconName)
		# 数量角标 .
		var _count := int(_cellData.get("count", 0))
		# 道具说明文本 .
		var _description := str(_cellData.get("description", ""))
		rewardContent.add_child(_cell)
		_cell.Pitch = CELL_PITCH
		_cell.Scrolled.connect(OnScrolled)
		_cell.Activated.connect(OnCellActivated)
		_cell.SetReward(_texture, _count, _description)
	rewardInfo.text = INFO_PROMPT
	infoValue = 0.0
	call_deferred("RefreshInfoScroll")

	rewardContent.offset_left = 0.0
	rewardContent.offset_top = 0.0
	rewardContent.offset_right = float(itemCols) * CELL_PITCH
	rewardContent.offset_bottom = float(itemRows) * CELL_PITCH
	# 滚动条按行数设定范围与页长 .
	rewardScroll.min_value = 0.0
	rewardScroll.max_value = float(itemRows)
	rewardScroll.page = float(maxi(1, mini(itemRows, MAX_ITEM_ROWS)))
	rewardScroll.step = 1.0
	rewardScroll.value = 0.0
	rewardScroll.visible = itemRows > MAX_ITEM_ROWS
	rewardArea.visible = itemCount > 0



# 奖励滚动条变化时移动奖励内容 .
func OnItemScroll(value: float) -> void:
	rewardContent.offset_top = -value * CELL_PITCH
	rewardContent.offset_bottom = rewardContent.offset_top + float(itemRows) * CELL_PITCH



# 奖励平面滚动回调 , 转给滚动条 .
func OnScrolled(deltaRows: float) -> void:
	rewardScroll.value += deltaRows



# 点奖励格时把道具说明写进说明区 .
func OnCellActivated(description: String) -> void:
	rewardInfo.text = description
	infoValue = 0.0
	call_deferred("RefreshInfoScroll")



# 说明区滚动回调 .
func OnInfoScrolled(delta: float) -> void:
	infoValue = clampf(infoValue + delta, 0.0, infoMax)
	ApplyInfoScroll()



# 把说明滚动偏移应用到文本节点 .
func ApplyInfoScroll() -> void:
	rewardInfo.offset_top = -infoValue
	rewardInfo.offset_bottom = -infoValue + infoHeight



# 重算说明文本总高度与可滚动范围 .
func RefreshInfoScroll() -> void:
	# 说明文本总行数 .
	var _lines := rewardInfo.get_line_count()
	# 说明字体 .
	var _font := rewardInfo.get_theme_font("font")
	# 说明字号 .
	var _fontSize := rewardInfo.get_theme_font_size("font_size")
	# 单行占高 .
	var _linePitch := _font.get_height(_fontSize) + rewardInfo.get_theme_constant("line_spacing")
	_linePitch = maxf(_linePitch, 1.0)
	infoHeight = float(_lines) * _linePitch
	infoMax = maxf(0.0, infoHeight - INFO_HEIGHT)
	infoValue = clampf(infoValue, 0.0, infoMax)
	rewardInfoArea.WheelStep = _linePitch
	ApplyInfoScroll()



# 按目标与条件行数从上到下排各控件并定面板高度 .
func Layout(objectiveCount: int, conditionCount: int) -> void:
	# 自上而下的排布游标 .
	var _cursor := 16.0
	Place(titleLabel, _cursor, 28.0)
	_cursor += 36.0
	Place(descLabel, _cursor, DESC_HEIGHT)
	_cursor += DESC_HEIGHT + 8.0
	Place(objHeader, _cursor, 26.0)
	_cursor += 26.0
	# 目标行数, 至少一行 .
	var _objCount := maxi(objectiveCount, 1)
	Place(objBody, _cursor, float(_objCount) * LINE_HEIGHT)
	_cursor += float(_objCount) * LINE_HEIGHT + 10.0
	Place(condHeader, _cursor, 26.0)
	_cursor += 26.0
	# 条件行数, 至少一行 .
	var _condCount := maxi(conditionCount, 1)
	Place(condBody, _cursor, float(_condCount) * LINE_HEIGHT)
	_cursor += float(_condCount) * LINE_HEIGHT + 10.0
	Place(rewardHeader, _cursor, 26.0)
	_cursor += 26.0
	# 数值奖励行高度, 无文本为零 .
	var _numericH := NUMERIC_ROW_H if rewardNumeric.text != "" else 0.0
	Place(rewardNumeric, _cursor, _numericH)
	_cursor += _numericH
	if _numericH > 0.0:
		_cursor += 6.0
	# 可视道具行数 .
	var _visibleRows := mini(itemRows, MAX_ITEM_ROWS)
	# 奖励区总高 .
	var _areaH := float(_visibleRows) * CELL_PITCH
	Place(rewardArea, _cursor, _areaH)
	_cursor += _areaH
	rewardInfoArea.visible = itemCount > 0
	if itemCount > 0:
		_cursor += INFO_GAP
		Place(rewardInfoArea, _cursor, INFO_HEIGHT)
		_cursor += INFO_HEIGHT
	_cursor += 16.0
	# 面板最终高度 .
	var _height := _cursor
	if panelDrag != null and panelDrag.HasPosition():
		
		size.y = _height
	else:
		offset_top = -_height / 2.0
		offset_bottom = _height / 2.0



# 设置控件在面板内的高度区间 .
func Place(node: Control, top: float, height: float) -> void:
	node.offset_top = top
	node.offset_bottom = top + height
