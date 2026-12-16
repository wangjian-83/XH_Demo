extends Control

## 任务详情面板（MVC 的 V，纯渲染）：只接收控制器拆解好的视图模型来画，不读表、不合并、不做业务。
## 按 L 或点追踪行时，控制器 quest_service.QuestView() 备好 {标题/描述/目标行/条件行/数值横排/奖励格} 喂进来。
## 点对点：各段都在 quest_detail.tscn 里，脚本按内容算 Y 游标逐段摆偏移，不用容器。
## 奖励格按「索引→行列×格距」摆，最多两排，超出出竖向滑动条；滚轮/拖拽/点格子看说明都是渲染自己的交互。

const QUEST_REWARD_CELL_SCENE := preload("res://Assets/Resources/UI/Quest/QuestRewardCell.tscn")
const QUEST_REWARD_PLANE := preload("res://Assets/Scripts/UI/QuestRewardPlane.gd")

const PANEL_WIDTH := 440.0
const PAD := 18.0
const LINE_HEIGHT := 22.0
const DESC_HEIGHT := 72.0
const CELL := 44.0
const CELL_GAP := 6.0
const CELL_PITCH := CELL + CELL_GAP
const SCROLL_W := 12.0
const SCROLL_GAP := 4.0
const MAX_ITEM_ROWS := 2
const NUMERIC_ROW_H := 24.0
const INFO_HEIGHT := 120.0
const INFO_GAP := 6.0
const INFO_PROMPT := "点击道具查看说明"

signal Closed

@onready var titleLabel: Label = %DetailTitle
@onready var descLabel: Label = %DetailDescription
@onready var objHeader: Label = %ObjectivesHeader
@onready var objBody: Label = %ObjectivesBody
@onready var condHeader: Label = %ConditionsHeader
@onready var condBody: Label = %ConditionsBody
@onready var rewardHeader: Label = %RewardsHeader
@onready var rewardNumeric: Label = %RewardNumeric
@onready var rewardArea: QUEST_REWARD_PLANE = %RewardItemArea
@onready var rewardContent: QUEST_REWARD_PLANE = %RewardItemContent
@onready var rewardScroll: VScrollBar = %RewardItemScroll
@onready var rewardInfoArea: QUEST_REWARD_PLANE = %RewardInfoArea
@onready var rewardInfo: Label = %RewardInfo
@onready var closeButton: Button = %DetailClose

var questId := ""
var itemCount := 0
var itemRows := 0
var itemCols := 7
var infoValue := 0.0
var infoMax := 0.0
var infoHeight := 0.0


func _ready() -> void:
	closeButton.pressed.connect(OnClose)
	rewardScroll.valueChanged.connect(OnItemScroll)
	rewardArea.pitch = CELL_PITCH
	rewardContent.pitch = CELL_PITCH
	rewardArea.scrolled.connect(OnScrolled)
	rewardContent.scrolled.connect(OnScrolled)
	rewardInfoArea.pitch = 1.0
	rewardInfoArea.scrolled.connect(OnInfoScrolled)
	visible = false


## 渲染入口：控制器把拆解好的视图模型喂进来，本面板只按规则画。空模型不显示。
func Open(viewModel: Dictionary) -> void:
	if viewModel.is_empty():
		return
	questId = str(viewModel.get("id", ""))
	titleLabel.text = str(viewModel.get("title", ""))
	descLabel.text = str(viewModel.get("description", ""))
	var _objectiveLines: Array = viewModel.get("objectiveLines", [])
	objBody.text = "\n".join(_objectiveLines) if not _objectiveLines.is_empty() else "（无）"
	var _conditionLines: Array = viewModel.get("conditionLines", [])
	condBody.text = "\n".join(_conditionLines) if not _conditionLines.is_empty() else "（无）"
	rewardNumeric.text = str(viewModel.get("numericText", ""))
	BuildRewardCells(viewModel.get("rewardCells", []))
	Layout(_objectiveLines.size(), _conditionLines.size())
	visible = true


func Close() -> void:
	visible = false
	Closed.emit()


func IsOpen() -> bool:
	return visible


func CurrentQuest() -> String:
	return questId


func OnClose() -> void:
	Close()


## 奖励格渲染：控制器已把同编号堆叠合并好，这里只按格数据（图标名/数量/说明）逐格摆位画出来。
## 图标贴图是渲染侧装载（Kernel.Assets 是底座 sanctioned 定位器）；说明文案由控制器备好，本格不再拼。
func BuildRewardCells(cells: Array) -> void:
	for _child in rewardContent.get_children():
		_child.free()
	itemCount = cells.size()
	itemCols = maxi(1, int((PANEL_WIDTH - 2.0 * PAD - SCROLL_W - SCROLL_GAP) / CELL_PITCH))
	itemRows = int(ceil(float(itemCount) / float(itemCols))) if itemCount > 0 else 0
	for _index in range(itemCount):
		var _cellData: Dictionary = cells[_index]
		var _col := _index % itemCols
		var _row := _index / itemCols
		var _cell := QUEST_REWARD_CELL_SCENE.instantiate()
		_cell.offsetLeft = float(_col) * CELL_PITCH
		_cell.offsetTop = float(_row) * CELL_PITCH
		_cell.offsetRight = _cell.offsetLeft + CELL
		_cell.offsetBottom = _cell.offsetTop + CELL
		var _iconName := str(_cellData.get("icon", ""))
		var _texture: Texture2D = null
		if Kernel.Assets != null and not _iconName.is_empty():
			_texture = Kernel.Assets.LoadIcon(_iconName)
		var _count := int(_cellData.get("count", 0))
		var _description := str(_cellData.get("description", ""))
		rewardContent.add_child(_cell)
		_cell.pitch = CELL_PITCH
		_cell.scrolled.connect(OnScrolled)
		_cell.activated.connect(OnCellActivated)
		_cell.SetReward(_texture, _count, _description)
	rewardInfo.text = INFO_PROMPT
	infoValue = 0.0
	call_deferred("RefreshInfoScroll")

	rewardContent.offsetLeft = 0.0
	rewardContent.offsetTop = 0.0
	rewardContent.offsetRight = float(itemCols) * CELL_PITCH
	rewardContent.offsetBottom = float(itemRows) * CELL_PITCH
	rewardScroll.minValue = 0.0
	rewardScroll.maxValue = float(itemRows)
	rewardScroll.page = float(maxi(1, mini(itemRows, MAX_ITEM_ROWS)))
	rewardScroll.step = 1.0
	rewardScroll.value = 0.0
	rewardScroll.visible = itemRows > MAX_ITEM_ROWS
	rewardArea.visible = itemCount > 0


func OnItemScroll(value: float) -> void:
	rewardContent.offsetTop = -value * CELL_PITCH
	rewardContent.offsetBottom = rewardContent.offsetTop + float(itemRows) * CELL_PITCH


## 格子/平面的滚轮与拖拽都发「行增量」到这里，统一推进滑动条；滑动条再带动内容偏移。
## 不溢出时滑动条取值范围为 0，滚轮/拖拽自然不动。
func OnScrolled(deltaRows: float) -> void:
	rewardScroll.value += deltaRows


## 移动端点格子看说明：把该格富文本写进说明区（PC 悬停已有原生 tooltip，点击同样填这里）。
func OnCellActivated(description: String) -> void:
	rewardInfo.text = description
	infoValue = 0.0
	call_deferred("RefreshInfoScroll")


## 说明区滚动（像素刻度，无滑动条）：滚轮一次走一行高，拖拽 1:1 像素，超出全文高度即夹住。
func OnInfoScrolled(delta: float) -> void:
	infoValue = clampf(infoValue + delta, 0.0, infoMax)
	ApplyInfoScroll()


func ApplyInfoScroll() -> void:
	rewardInfo.offsetTop = -infoValue
	rewardInfo.offsetBottom = -infoValue + infoHeight


## 文字换行后按真实行高算全文高度，定出可滚范围；行高取自字体度量，保证滚一行正好对齐一行。
func RefreshInfoScroll() -> void:
	var _lines := rewardInfo.get_line_count()
	var _font := rewardInfo.get_theme_font("font")
	var _fontSize := rewardInfo.get_theme_font_size("font_size")
	var _linePitch := _font.get_height(_fontSize) + rewardInfo.get_theme_constant("line_spacing")
	_linePitch = maxf(_linePitch, 1.0)
	infoHeight = float(_lines) * _linePitch
	infoMax = maxf(0.0, infoHeight - INFO_HEIGHT)
	infoValue = clampf(infoValue, 0.0, infoMax)
	rewardInfoArea.WheelStep = _linePitch
	ApplyInfoScroll()


## 逐段摆位：按目标/条件行数与奖励格排数算 Y 游标，最后整体居中。纯渲染布局，不涉及业务。
func Layout(objectiveCount: int, conditionCount: int) -> void:
	var _cursor := 16.0
	Place(titleLabel, _cursor, 28.0)
	_cursor += 36.0
	Place(descLabel, _cursor, DESC_HEIGHT)
	_cursor += DESC_HEIGHT + 8.0
	Place(objHeader, _cursor, 26.0)
	_cursor += 26.0
	var _objCount := maxi(objectiveCount, 1)
	Place(objBody, _cursor, float(_objCount) * LINE_HEIGHT)
	_cursor += float(_objCount) * LINE_HEIGHT + 10.0
	Place(condHeader, _cursor, 26.0)
	_cursor += 26.0
	var _condCount := maxi(conditionCount, 1)
	Place(condBody, _cursor, float(_condCount) * LINE_HEIGHT)
	_cursor += float(_condCount) * LINE_HEIGHT + 10.0
	Place(rewardHeader, _cursor, 26.0)
	_cursor += 26.0
	var _numericH := NUMERIC_ROW_H if rewardNumeric.text != "" else 0.0
	Place(rewardNumeric, _cursor, _numericH)
	_cursor += _numericH
	if _numericH > 0.0:
		_cursor += 6.0
	var _visibleRows := mini(itemRows, MAX_ITEM_ROWS)
	var _areaH := float(_visibleRows) * CELL_PITCH
	Place(rewardArea, _cursor, _areaH)
	_cursor += _areaH
	rewardInfoArea.visible = itemCount > 0
	if itemCount > 0:
		_cursor += INFO_GAP
		Place(rewardInfoArea, _cursor, INFO_HEIGHT)
		_cursor += INFO_HEIGHT
	_cursor += 16.0
	var _height := _cursor
	offset_top = -_height / 2.0
	offset_bottom = _height / 2.0


func Place(node: Control, top: float, height: float) -> void:
	node.offsetTop = top
	node.offsetBottom = top + height