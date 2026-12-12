extends PanelContainer





signal BehaviorChanged(heroId: String, mode: String)

signal Closed


const PANEL_DRAG := preload("res://Assets/Scripts/UI/PanelDrag.gd")


const MODE_HOLD := "hold"

const MODE_FOLLOW := "follow"

const BAR_GAP := 156.0

const TOP_Z := 4096

const POS_SAVE_KEY := "settings/teamAiPanelPos"


var rows: Array = []

var rowIds: Array = []

var panelDrag = null

var lastPos := Vector2.ZERO

var hasLastPos := false


@onready var dragStrips: Array = [%DragTop, %DragBottom, %DragLeft, %DragRight]



func _ready() -> void:
	for _i in range(1, 8):
		var _row := get_node("Margin/Box/Row%d" % _i) as HBoxContainer
		var _mode := _row.get_node("Mode") as OptionButton
		_mode.add_item("驻守")
		_mode.add_item("跟随")
		_mode.item_selected.connect(OnModeSelected.bind(_i - 1))
		rows.append(_row)
	(%CloseButton as Button).pressed.connect(OnClose)
	LoadSavedPosition()
	
	panelDrag = PANEL_DRAG.new()
	add_child(panelDrag)
	panelDrag.Setup(self, self, get_parent() as Control, dragStrips)
	
	panelDrag.connect("DragEnded", SavePosition)
	visibility_changed.connect(OnVisibilityChanged)



func OpenPanel(roster: Array, names: Dictionary, behaviors: Dictionary) -> void:
	rowIds.clear()
	for _i in range(rows.size()):
		var _row: HBoxContainer = rows[_i]
		if _i >= roster.size():
			_row.visible = false
			continue
		var _id := str(roster[_i])
		rowIds.append(_id)
		_row.visible = true
		(_row.get_node("Name") as Label).text = "%d %s" % [_i + 1, str(names.get(_id, _id))]
		var _mode := _row.get_node("Mode") as OptionButton
		_mode.select(1 if str(behaviors.get(_id, MODE_HOLD)) == MODE_FOLLOW else 0)
	var _keep := visible
	visible = true
	size = get_combined_minimum_size()
	
	if not _keep:
		position = lastPos if hasLastPos else get_viewport_rect().size - size - Vector2(14, BAR_GAP)
	
	z_index = TOP_Z
	move_to_front()
	if panelDrag != null:
		panelDrag.ClampIntoView()
	RememberPosition()



func OnModeSelected(index: int, rowIndex: int) -> void:
	if rowIndex < 0 or rowIndex >= rowIds.size():
		return
	BehaviorChanged.emit(rowIds[rowIndex], MODE_FOLLOW if index == 1 else MODE_HOLD)



func OnClose() -> void:
	visible = false
	Closed.emit()



func RememberPosition() -> void:
	lastPos = position
	hasLastPos = true



func SavePosition() -> void:
	RememberPosition()
	var _saves: Variant = Kernel.Saves
	if _saves == null:
		return
	_saves.SetValue(POS_SAVE_KEY, [lastPos.x, lastPos.y])



func LoadSavedPosition() -> void:
	var _saves: Variant = Kernel.Saves
	if _saves == null:
		return
	var _raw: Variant = _saves.GetValue(POS_SAVE_KEY, null)
	if _raw is Array and (_raw as Array).size() == 2:
		lastPos = Vector2(float(_raw[0]), float(_raw[1]))
		hasLastPos = true



func OnVisibilityChanged() -> void:
	if not visible and is_inside_tree() and hasLastPos:
		SavePosition()
