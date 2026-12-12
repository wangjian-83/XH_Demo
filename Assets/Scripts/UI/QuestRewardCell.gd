extends "res://Assets/Scripts/UI/QuestRewardPlane.gd"

# 任务奖励道具格: 小图标加右下数量角标, 口径同背包格 .
# 继承奖励平面自带滚轮与拖拽, 本格再加干净点击发说明 .

# 本格说明被点击 .
signal Activated(description: String)

# 图标 .
@onready var iconRect: TextureRect = %Icon
# 数量角标 .
@onready var qtyLabel: Label = %Qty

# 本格说明文本 .
var description := ""


# 填图标, 数量与说明 .
func SetReward(texture: Texture2D, count: int, tooltip: String) -> void:
	iconRect.texture = texture
	qtyLabel.text = str(count)
	qtyLabel.visible = count > 0
	description = tooltip
	tooltip_text = tooltip


# 左键抬起且没拖动算一次干净点击, 发出说明 .
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and not event.pressed and pressing and not dragging:
		Activated.emit(description)
	super(event)
