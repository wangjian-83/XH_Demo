extends UIView

# 通用确认框, 标题正文加确定取消, 可放右侧 .

# 标题 .
@onready var titleLabel: Label = %Title
# 正文 .
@onready var bodyLabel: Label = %Body
# 确定按钮 .
@onready var okButton: Button = %OkButton
# 取消按钮 .
@onready var cancelButton: Button = %CancelButton


# 读参数填内容并接按钮 .
func OnOpen() -> void:
	titleLabel.text = str(Args.get("title", "提示"))
	bodyLabel.text = str(Args.get("body", ""))
	okButton.text = str(Args.get("okText", "确定"))
	cancelButton.text = str(Args.get("cancelText", "取消"))
	# 接确定与取消按钮 .
	okButton.pressed.connect(OnOkPressed)
	cancelButton.pressed.connect(OnCancelPressed)
	if str(Args.get("cancelText", "取消")).is_empty():
		cancelButton.hide()
	if str(Args.get("placement", "center")) == "right":
		PlaceRight()


# 放到右侧面板上方, 避免盖住棋盘标记 .
func PlaceRight() -> void:
	# 定位居中容器到右侧 .
	var _center := $Center as CenterContainer
	_center.anchor_left = 0.735
	_center.anchor_top = 0.04
	_center.anchor_right = 1.0
	_center.anchor_bottom = 0.96
	_center.offset_left = 0.0
	_center.offset_right = -8.0
	# 右侧面板固定最小宽 .
	var _panel := $Center/Panel as PanelContainer
	_panel.custom_minimum_size = Vector2(284, 0)
	# 正文标签保留最小高度 .
	var _body := $Center/Panel/Margin/VBox/Body as Label
	_body.custom_minimum_size = Vector2(224, 80)


# 确定并回调 .
func OnOkPressed() -> void:
	# 取确定回调 .
	var _callback: Variant = Args.get("onOk")
	Close({"ok": true})
	if _callback is Callable and (_callback as Callable).is_valid():
		(_callback as Callable).call()


# 取消并回调 .
func OnCancelPressed() -> void:
	# 取取消回调 .
	var _callback: Variant = Args.get("onCancel")
	Close({"ok": false})
	if _callback is Callable and (_callback as Callable).is_valid():
		(_callback as Callable).call()


# 返回键等同取消 .
func OnBack() -> bool:
	OnCancelPressed()
	return true
