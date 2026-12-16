extends Control

## 任务追踪面板（仿 WOW，挂小地图下方）：标题栏常驻 + 可折叠任务列表。
## 点对点布局：任务行用 quest_row.tscn 实例，按「行索引×行高」逐条摆偏移，不用 VBox 自动排。
## 折叠/展开只改 Body 显隐与根节点 offset_bottom。本脚本只摆位/填数据/转发信号，业务在 world_view。

const QUEST_ROW_SCENE := preload("res://Assets/Resources/UI/Quest/QuestRow.tscn")

const ROW_HEIGHT := 78.0
const HEADER_HEIGHT := 30.0

signal QuestClicked( questId: String)

@onready var titleLabel: Label = %QuestTitle
@onready var collapseButton: Button = %CollapseButton
@onready var body: Control = $Body

var rows: Array = []
var collapsed := false


func _ready() -> void:
	collapseButton.pressed.connect(OnCollapsePressed)
	ApplyLayout()


## 喂一批任务（QuestStore.Quests() 的归一化字典数组），逐条建行摆位。
func SetQuests(quests: Array) -> void:
	for _row in rows:
		_row.queue_free()
	rows.clear()
	for _entry in quests:
		var _row := QUEST_ROW_SCENE.instantiate() as Control
		body.add_child(_row)
		_row.anchorLeft = 0.0
		_row.anchorRight = 1.0
		_row.offsetLeft = 0.0
		_row.offsetRight = 0.0
		var _index := rows.size()
		_row.offsetTop = float(_index) * ROW_HEIGHT
		_row.offsetBottom = float(_index + 1) * ROW_HEIGHT
		_row.SetQuest(str(_entry["id"]), str(_entry["name"]), str(_entry["description"]))
		_row.pressed.connect(OnRowPressed)
		rows.append(_row)
	ApplyLayout()


func QuestIds() -> Array:
	var _ids: Array = []
	for _row in rows:
		_ids.append(_row.questId)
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
	body.offsetTop = HEADER_HEIGHT
	body.offsetBottom = HEADER_HEIGHT + _rowsHeight
	offset_bottom = offset_top + HEADER_HEIGHT + (0.0 if collapsed else _rowsHeight)