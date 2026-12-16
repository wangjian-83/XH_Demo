# 任务追踪面板 , 列当前任务行 , 可折叠 , 可拖拽 , 点行发 QuestClicked .
extends Control





# 任务行场景 .
const QUEST_ROW_SCENE := preload("res://Assets/Resources/UI/Quest/QuestRow.tscn")

# 通用面板拖拽 .
const PANEL_DRAG := preload("res://Assets/Scripts/UI/PanelDrag.gd")


# 单行高度 .
const ROW_HEIGHT := 78.0

# 标题栏高度 .
const HEADER_HEIGHT := 30.0


# 点任务行时广播任务 id .
signal QuestClicked(questId: String)


# 面板标题标签 .
@onready var titleLabel: Label = %QuestTitle

# 折叠按钮 .
@onready var collapseButton: Button = %CollapseButton

# 任务行容器 .
@onready var body: Control = $Body


# 当前任务行节点 .
var rows: Array = []

# 是否折叠 .
var collapsed := false

# 拖拽组件 .
var panelDrag = null



# 绑定折叠按钮 , 刷新布局并装拖拽 .
func _ready() -> void:
	collapseButton.pressed.connect(OnCollapsePressed)
	ApplyLayout()
	
	panelDrag = PANEL_DRAG.new()
	add_child(panelDrag)
	panelDrag.Setup(self, self, get_parent() as Control, [titleLabel], "settings/questTrackerPos")



# 取拖拽组件 .
func UiDrag() -> Node:
	return panelDrag



# 重建任务行列表 .
func SetQuests(quests: Array) -> void:
	# 释放旧任务行 .
	for _row in rows:
		_row.queue_free()
	rows.clear()
	# 逐条任务建行 .
	for _entry in quests:
		# 实例化的任务行 .
		var _row := QUEST_ROW_SCENE.instantiate() as Control
		body.add_child(_row)
		_row.anchor_left = 0.0
		_row.anchor_right = 1.0
		_row.offset_left = 0.0
		_row.offset_right = 0.0
		# 新行序号 .
		var _index := rows.size()
		_row.offset_top = float(_index) * ROW_HEIGHT
		_row.offset_bottom = float(_index + 1) * ROW_HEIGHT
		_row.SetQuest(str(_entry["id"]), str(_entry["name"]), str(_entry["description"]))
		_row.Pressed.connect(OnRowPressed)
		rows.append(_row)
	ApplyLayout()



# 取当前显示的任务 id 列表 .
func QuestIds() -> Array:
	# 收集到的任务 id .
	var _ids: Array = []
	# 逐行取任务 id .
	for _row in rows:
		_ids.append(_row.QuestId)
	return _ids



# 设置折叠状态并刷新布局 .
func SetCollapsed(value: bool) -> void:
	collapsed = value
	ApplyLayout()



# 当前是否折叠 .
func IsCollapsed() -> bool:
	return collapsed



# 折叠按钮回调 .
func OnCollapsePressed() -> void:
	SetCollapsed(not collapsed)



# 任务行点击回调 , 转发任务 id .
func OnRowPressed(questId: String) -> void:
	QuestClicked.emit(questId)



# 按行数重算面板与内容高度 , 折叠时只留标题栏 .
func ApplyLayout() -> void:
	# 全部任务行总高 .
	var _rowsHeight := float(rows.size()) * ROW_HEIGHT
	collapseButton.text = "+" if collapsed else "−"
	body.visible = not collapsed
	body.offset_top = HEADER_HEIGHT
	body.offset_bottom = HEADER_HEIGHT + _rowsHeight
	offset_bottom = offset_top + HEADER_HEIGHT + (0.0 if collapsed else _rowsHeight)
