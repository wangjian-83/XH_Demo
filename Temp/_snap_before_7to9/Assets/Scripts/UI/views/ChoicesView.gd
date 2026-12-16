extends UIView

# 通用选择视图, 按 Args 的选项列表动态建按钮, 选中后回调 .

# 标题 .
@onready var titleLabel: Label = %Title
# 正文 .
@onready var bodyLabel: Label = %Body
# 选项容器 .
@onready var optionsBox: VBoxContainer = %Options
# 关闭按钮 .
@onready var closeButton: Button = %Close

# 是否允许关闭 .
var allowClose := true


# 读参数建选项 .
func OnOpen() -> void:
	titleLabel.text = str(Args.get("title", "选择"))
	bodyLabel.text = str(Args.get("body", ""))
	allowClose = bool(Args.get("allowClose", true))
	closeButton.visible = allowClose
	closeButton.pressed.connect(Close)
	var _options: Array = Args.get("options", [])
	for _i in range(_options.size()):
		var _option: Dictionary = _options[_i]
		var _panel := PanelContainer.new()
		var _margin := MarginContainer.new()
		_margin.add_theme_constant_override("margin_left", 12)
		_margin.add_theme_constant_override("margin_top", 8)
		_margin.add_theme_constant_override("margin_right", 12)
		_margin.add_theme_constant_override("margin_bottom", 8)
		_panel.add_child(_margin)
		var _column := VBoxContainer.new()
		_column.add_theme_constant_override("separation", 2)
		_margin.add_child(_column)
		var _button := Button.new()
		_button.text = str(_option.get("title", "选项"))
		_button.custom_minimum_size = Vector2(0, 48)
		_button.disabled = bool(_option.get("disabled", false))
		_button.pressed.connect(OnOption.bind(_i))
		_column.add_child(_button)
		var _desc := str(_option.get("desc", ""))
		if not _desc.is_empty():
			var _label := Label.new()
			_label.text = _desc
			_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_label.add_theme_font_size_override("font_size", 17)
			_label.add_theme_color_override("font_color", UIService.COLOR_MUTED)
			_column.add_child(_label)
		optionsBox.add_child(_panel)
	if _options.is_empty():
		var _empty := Label.new()
		_empty.text = "没有可选项。"
		_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_empty.add_theme_color_override("font_color", UIService.COLOR_MUTED)
		optionsBox.add_child(_empty)


# 选中一个选项并回调 .
func OnOption(index: int) -> void:
	var _options: Array = Args.get("options", [])
	if index < 0 or index >= _options.size():
		return
	var _callback: Variant = (_options[index] as Dictionary).get("onSelect", null)
	Close()
	if _callback is Callable and (_callback as Callable).is_valid():
		(_callback as Callable).call()


# 返回键关闭 .
func OnBack() -> bool:
	if allowClose:
		Close()
		return true
	return false
