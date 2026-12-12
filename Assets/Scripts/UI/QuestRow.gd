extends Control

# 任务追踪面板的单行: 标题加内容, 布局在 tscn, 本脚本只填数据转发点击 .

# 本行被点击 .
signal Pressed(questId: String)

# 本行对应的任务 id .
var QuestId := ""

# 标题标签 .
@onready var titleLabel: Label = %RowTitle
# 内容标签 .
@onready var contentLabel: Label = %RowContent


# 填任务名与描述 .
func SetQuest(id: String, displayName: String, description: String) -> void:
	QuestId = id
	titleLabel.text = displayName
	contentLabel.text = description


# 左键点击发 Pressed .
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Pressed.emit(QuestId)
		accept_event()
