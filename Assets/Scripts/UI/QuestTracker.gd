extends Control





const QUEST_ROW_SCENE := preload("res://Assets/Resources/UI/Quest/QuestRow.tscn")

const PANEL_DRAG := preload("res://Assets/Scripts/UI/PanelDrag.gd")


const ROW_HEIGHT := 78.0

const HEADER_HEIGHT := 30.0


signal QuestClicked(questId: String)


@onready var titleLabel: Label = %QuestTitle

@onready var collapseButton: Button = %CollapseButton

@onready var body: Control = $Body


var rows: Array = []

var collapsed := false

var panelDrag = null



func _ready() -> void:
	collapseButton.pressed.connect(OnCollapsePressed)
	ApplyLayout()
	
	panelDrag = PANEL_DRAG.new()
	add_child(panelDrag)
	panelDrag.Setup(self, self, get_parent() as Control, [titleLabel], "settings/questTrackerPos")



func UiDrag() -> Node:
	return panelDrag



func SetQuests(quests: Array) -> void:
	for _row in rows:
		_row.queue_free()
	rows.clear()
	for _entry in quests:
		var _row := QUEST_ROW_SCENE.instantiate() as Control
		body.add_child(_row)
		_row.anchor_left = 0.0
		_row.anchor_right = 1.0
		_row.offset_left = 0.0
		_row.offset_right = 0.0
		var _index := rows.size()
		_row.offset_top = float(_index) * ROW_HEIGHT
		_row.offset_bottom = float(_index + 1) * ROW_HEIGHT
		_row.SetQuest(str(_entry["id"]), str(_entry["name"]), str(_entry["description"]))
		_row.Pressed.connect(OnRowPressed)
		rows.append(_row)
	ApplyLayout()



func QuestIds() -> Array:
	var _ids: Array = []
	for _row in rows:
		_ids.append(_row.QuestId)
	return _ids



func SetCollapsed(value: bool) -> void:
	collapsed = value
	ApplyLayout()



func IsCollapsed() -> bool:
	return collapsed



func OnCollapsePressed() -> void:
	SetCollapsed(not collapsed)



func OnRowPressed(questId: String) -> void:
	QuestClicked.emit(questId)



func ApplyLayout() -> void:
	var _rowsHeight := float(rows.size()) * ROW_HEIGHT
	collapseButton.text = "+" if collapsed else "−"
	body.visible = not collapsed
	body.offset_top = HEADER_HEIGHT
	body.offset_bottom = HEADER_HEIGHT + _rowsHeight
	offset_bottom = offset_top + HEADER_HEIGHT + (0.0 if collapsed else _rowsHeight)
