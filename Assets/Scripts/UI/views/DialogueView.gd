extends UIView

# 对话视图, 只把一段对话画出来并把选择抛出去, 不推进对话树 .
# 推进下一段可直接再调 Render 原地换内容 .

# 玩家选了选项 .
signal OptionSelected(index: int, option: Dictionary)
# 无选项时点击继续 .
signal Continued

# 说话人 .
@onready var speakerLabel: Label = %SpeakerName
# 正文 .
@onready var textLabel: RichTextLabel = %DialogueText
# 选项容器 .
@onready var optionsBox: VBoxContainer = %Options
# 选项模板 .
@onready var optionTemplate: Button = %OptionTemplate
# 继续提示 .
@onready var continueHint: Label = %ContinueHint
# 左立绘 .
@onready var portraitLeft: Control = %PortraitLeft
# 右立绘 .
@onready var portraitRight: Control = %PortraitRight
# 左立绘贴图 .
@onready var portraitLeftImage: TextureRect = %PortraitLeftImage
# 右立绘贴图 .
@onready var portraitRightImage: TextureRect = %PortraitRightImage

# 当前选项 .
var options: Array = []
# 是否等待点击继续 .
var awaitContinue := false
# 是否允许关闭 .
var allowClose := true


# 读参数渲染首段 .
func OnOpen() -> void:
	allowClose = bool(Args.get("allowClose", true))
	gui_input.connect(OnRootInput)
	# 按参数原地渲染首段对话 .
	Render(
		str(Args.get("speaker", "")),
		str(Args.get("text", "")),
		Args.get("options", []),
		str(Args.get("portraitSide", "left")),
		str(Args.get("portraitPath", ""))
	)


# 原地渲染一段对话 .
func Render(speaker: String, text: String, optionList: Array, portraitSide: String = "left", portraitPath: String = "") -> void:
	speakerLabel.text = speaker
	textLabel.text = text
	options = optionList
	ApplyPortrait(portraitSide, portraitPath)
	# 清掉旧的选项按钮 .
	for _child in optionsBox.get_children():
		# 不在按钮自己的回调里 free, 先摘出容器再 queue_free .
		optionsBox.remove_child(_child)
		_child.queue_free()
	# 按选项数量复制按钮 .
	for _index in range(optionList.size()):
		# 取当前选项配置 .
		var _option: Dictionary = optionList[_index]
		# 复制选项按钮模板 .
		var _button := optionTemplate.duplicate() as Button
		_button.visible = true
		_button.text = str(_option.get("text", "选项"))
		_button.disabled = bool(_option.get("disabled", false))
		_button.pressed.connect(OnOption.bind(_index))
		optionsBox.add_child(_button)
	# 无选项是纯叙述, 点击发 Continued .
	awaitContinue = optionList.is_empty()
	continueHint.visible = awaitContinue


# 切换左右立绘并填贴图 .
func ApplyPortrait(side: String, portraitPath: String) -> void:
	# 判断立绘放左侧还是右侧 .
	var _showRight := side == "right"
	portraitLeft.visible = not _showRight
	portraitRight.visible = _showRight
	if portraitPath.is_empty():
		return
	# 加载立绘贴图 .
	var _texture: Texture2D = load(portraitPath) as Texture2D
	if _texture == null:
		return
	if _showRight:
		portraitRightImage.texture = _texture
	else:
		portraitLeftImage.texture = _texture


# 选中选项发出信号 .
func OnOption(index: int) -> void:
	if index < 0 or index >= options.size():
		return
	OptionSelected.emit(index, options[index])


# 等待继续时点击发信号 .
func OnRootInput(event: InputEvent) -> void:
	if not awaitContinue:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Continued.emit()


# 返回键按允许关闭决定 .
func OnBack() -> bool:
	if allowClose:
		Close()
		return true
	return false
