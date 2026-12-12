extends Control





const QUEST_REWARD_CELL_SCENE := preload("res://Assets/Resources/UI/Quest/QuestRewardCell.tscn")

const QUEST_REWARD_PLANE := preload("res://Assets/Scripts/UI/QuestRewardPlane.gd")

const PANEL_DRAG := preload("res://Assets/Scripts/UI/PanelDrag.gd")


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

@onready var rewardArea: QuestRewardPlane = %RewardItemArea

@onready var rewardContent: QuestRewardPlane = %RewardItemContent

@onready var rewardScroll: VScrollBar = %RewardItemScroll

@onready var rewardInfoArea: QuestRewardPlane = %RewardInfoArea

@onready var rewardInfo: Label = %RewardInfo

@onready var closeButton: Button = %DetailClose

@onready var dragStrips: Array = [%DragTop, %DragBottom, %DragLeft, %DragRight]


var questId := ""

var itemCount := 0

var itemRows := 0

var itemCols := 7

var infoValue := 0.0

var infoMax := 0.0

var infoHeight := 0.0

var panelDrag = null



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



func UiDrag() -> Node:
	return panelDrag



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
		_cell.offset_left = float(_col) * CELL_PITCH
		_cell.offset_top = float(_row) * CELL_PITCH
		_cell.offset_right = _cell.offset_left + CELL
		_cell.offset_bottom = _cell.offset_top + CELL
		var _iconName := str(_cellData.get("icon", ""))
		var _texture: Texture2D = null
		if Kernel.Assets != null and not _iconName.is_empty():
			_texture = Kernel.Assets.LoadIcon(_iconName)
		var _count := int(_cellData.get("count", 0))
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
	rewardScroll.min_value = 0.0
	rewardScroll.max_value = float(itemRows)
	rewardScroll.page = float(maxi(1, mini(itemRows, MAX_ITEM_ROWS)))
	rewardScroll.step = 1.0
	rewardScroll.value = 0.0
	rewardScroll.visible = itemRows > MAX_ITEM_ROWS
	rewardArea.visible = itemCount > 0



func OnItemScroll(value: float) -> void:
	rewardContent.offset_top = -value * CELL_PITCH
	rewardContent.offset_bottom = rewardContent.offset_top + float(itemRows) * CELL_PITCH



func OnScrolled(deltaRows: float) -> void:
	rewardScroll.value += deltaRows



func OnCellActivated(description: String) -> void:
	rewardInfo.text = description
	infoValue = 0.0
	call_deferred("RefreshInfoScroll")



func OnInfoScrolled(delta: float) -> void:
	infoValue = clampf(infoValue + delta, 0.0, infoMax)
	ApplyInfoScroll()



func ApplyInfoScroll() -> void:
	rewardInfo.offset_top = -infoValue
	rewardInfo.offset_bottom = -infoValue + infoHeight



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
	if panelDrag != null and panelDrag.HasPosition():
		
		size.y = _height
	else:
		offset_top = -_height / 2.0
		offset_bottom = _height / 2.0



func Place(node: Control, top: float, height: float) -> void:
	node.offset_top = top
	node.offset_bottom = top + height
