class_name UIService
extends Node

# UIView 栈: screen/popup/toast/loading 四层, 玩法模块只登记 view id 不碰 CanvasLayer .

# screen 层号 .
const LAYER_SCREEN := 10
# popup 层号 .
const LAYER_POPUP := 30
# toast 层号 .
const LAYER_TOAST := 40
# loading 层号 .
const LAYER_LOADING := 50

# UI 输入单元脚本 .
const UI_INPUT := preload("res://Assets/Scripts/UI/UIInput.gd")

# 打开这些界面时暂停整棵游戏树 .
const PAUSE_VIEWS := [&"settings", &"keybind"]

# 背景色 .
const COLOR_BG := ConstDefine.COLOR_BG
# 面板色 .
const COLOR_PANEL := ConstDefine.COLOR_PANEL
# 次级面板色 .
const COLOR_PANEL_2 := ConstDefine.COLOR_PANEL_2
# 边框色 .
const COLOR_BORDER := ConstDefine.COLOR_BORDER
# 金色 .
const COLOR_GOLD := ConstDefine.COLOR_GOLD
# 文字色 .
const COLOR_TEXT := ConstDefine.COLOR_TEXT
# 弱化文字色 .
const COLOR_MUTED := ConstDefine.COLOR_MUTED
# 红色 .
const COLOR_RED := ConstDefine.COLOR_RED
# 绿色 .
const COLOR_GREEN := ConstDefine.COLOR_GREEN
# 蓝色 .
const COLOR_BLUE := ConstDefine.COLOR_BLUE

# 所属模块 .
var ModuleRef: Node
# 资源网关 .
var Assets: AssetGateway
# 事件总线 .
var Events: EventBus
# 已登记视图 id 到场景路径 .
var views: Dictionary = {}
# 界面栈, 每项含 id/layer/view/dim/modal .
var stack: Array = []
# 四个层的根节点 .
var layers: Dictionary = {}
# screen 宿主登记, 世界可把某视图挂到自己容器 .
var screenHosts: Dictionary = {}
# 浮动提示容器 .
var toastBox: VBoxContainer
# 读条遮罩根 .
var loadingRoot: Control


# 装配服务, 建层与主题 .
func Setup(module: Node) -> void:
	# 暂停时界面仍要收键, 本服务与视图常驻处理 .
	process_mode = Node.PROCESS_MODE_ALWAYS
	ModuleRef = module
	Assets = module.Assets()
	Events = module.Events()
	EnsureLayers()
	ApplyTheme()
	# 挂 UI 输入单元, 统一转接按键到界面
	var _inputUnit := UI_INPUT.new()
	_inputUnit.name = "UIInput"
	add_child(_inputUnit)


# 建四层 CanvasLayer 与根节点 .
func EnsureLayers() -> void:
	if not layers.is_empty():
		return
	# 逐层建 CanvasLayer 与全屏根节点
	for _layerName in ["screen", "popup", "toast", "loading"]:
		# 新建该层画布并挂到服务节点
		var _canvas := CanvasLayer.new()
		_canvas.name = "UILayer_" + _layerName
		# 按层名设对应层号
		match _layerName:
			"screen":
				_canvas.layer = LAYER_SCREEN
			"popup":
				_canvas.layer = LAYER_POPUP
			"toast":
				_canvas.layer = LAYER_TOAST
			"loading":
				_canvas.layer = LAYER_LOADING
		# 把画布与根节点挂到服务节点并登记
		add_child(_canvas)
		# 每层根节点铺满全屏且不挡鼠标
		var _root := Control.new()
		_root.name = "Root"
		_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_canvas.add_child(_root)
		layers[_layerName] = _root
	# 浮动提示容器靠底部居中排列
	var _toastRoot: Control = layers["toast"]
	toastBox = VBoxContainer.new()
	toastBox.name = "ToastBox"
	toastBox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	toastBox.alignment = BoxContainer.ALIGNMENT_END
	toastBox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toastBox.add_theme_constant_override("separation", 8)
	_toastRoot.add_child(toastBox)
	# 左右下留边距, 提示不贴屏幕边缘
	var _margin := MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.add_theme_constant_override("margin_left", 96)
	_margin.add_theme_constant_override("margin_right", 96)
	_margin.add_theme_constant_override("margin_bottom", 150)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toastBox.add_child(_margin)


# 登记视图 id 与场景路径 .
func RegisterView(viewId: StringName, scenePath: String) -> void:
	if not ResourceLoader.exists(scenePath):
		push_warning("UIView 场景不存在: " + scenePath)
		return
	views[viewId] = scenePath


# 视图是否已登记 .
func HasView(viewId: StringName) -> bool:
	return views.has(viewId)


# 登记 screen 宿主 .
func RegisterScreenHost(viewId: StringName, host: Node) -> void:
	screenHosts[viewId] = host


# 注销 screen 宿主 .
func UnregisterScreenHost(viewId: StringName) -> void:
	screenHosts.erase(viewId)


# 打开 screen 层视图 .
func OpenScreen(viewId: StringName, viewArgs: Dictionary = {}) -> UIView:
	# 按 id 造出 screen 视图
	var _view := Instantiate(viewId)
	if _view == null:
		return null
	if not stack.is_empty():
		# 旧顶层也是 screen 就先隐藏
		var _top: Dictionary = stack.back()
		if str(_top.get("layer", "")) == "screen":
			# 取旧顶层视图并隐藏
			var _topView: UIView = _top.get("view")
			if _topView != null and is_instance_valid(_topView):
				_topView.hide()
	# 有登记宿主就挂宿主, 否则挂 screen 层根
	var _host: Node = screenHosts.get(viewId)
	if _host != null and is_instance_valid(_host):
		_host.add_child(_view)
	else:
		# 取 screen 层根节点
		var _root: Control = layers["screen"]
		_root.add_child(_view)
	stack.append({"id": viewId, "layer": "screen", "view": _view, "dim": null, "modal": false})
	_view.Open(viewArgs, self)
	UpdatePauseState()
	return _view


# 打开 popup 层视图, modal 时加暗底 .
func OpenPopup(viewId: StringName, viewArgs: Dictionary = {}, modal: bool = false, dimAlpha: float = 0.58) -> UIView:
	# 按 id 造出 popup 视图
	var _view := Instantiate(viewId)
	if _view == null:
		return null
	# 取 popup 层根节点
	var _root: Control = layers["popup"]
	# 模态时铺暗底并挡住下层输入
	var _dim: ColorRect = null
	if modal:
		_dim = ColorRect.new()
		_dim.color = Color(0, 0, 0, dimAlpha)
		_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_dim.mouse_filter = Control.MOUSE_FILTER_STOP
		_root.add_child(_dim)
	# 视图加入 popup 层并压栈
	_root.add_child(_view)
	stack.append({"id": viewId, "layer": "popup", "view": _view, "dim": _dim, "modal": modal})
	_view.Open(viewArgs, self)
	UpdatePauseState()
	return _view


# 视图关闭回报, 出栈并恢复下层 .
func NotifyViewClosing(view: UIView, result: Dictionary) -> void:
	# 从栈顶向下找目标视图
	for _i in range(stack.size() - 1, -1, -1):
		# 当前栈项与对应视图
		var _entry: Dictionary = stack[_i]
		if _entry.get("view") != view:
			continue
		stack.remove_at(_i)
		# 释放该项的暗底
		var _dim: ColorRect = _entry.get("dim")
		if _dim != null and is_instance_valid(_dim):
			_dim.queue_free()
		if str(_entry.get("layer", "")) == "screen":
			# 关的是 screen 时把下面最近的 screen 重新显示
			for _j in range(stack.size() - 1, -1, -1):
				# 取下方栈项
				var _below: Dictionary = stack[_j]
				if str(_below.get("layer", "")) == "screen":
					# 取下方 screen 视图并显示
					var _belowView: UIView = _below.get("view")
					if _belowView != null and is_instance_valid(_belowView):
						_belowView.show()
					break
		break
	UpdatePauseState()


# 关闭最上层, 交回它自己的返回处理 .
func CloseTop() -> bool:
	if stack.is_empty():
		return false
	# 取栈顶项与其视图
	var _entry: Dictionary = stack.back()
	# 交回视图自己的返回处理
	var _view: UIView = _entry.get("view")
	if _view != null and is_instance_valid(_view):
		return _view.OnBack()
	return false


# 关闭全部视图 .
func CloseAll() -> void:
	# 从栈顶往下逐个关闭并清空栈
	for _i in range(stack.size() - 1, -1, -1):
		# 取该层视图并关闭
		var _view: UIView = stack[_i].get("view")
		if _view != null and is_instance_valid(_view):
			_view.Close()
	stack.clear()
	UpdatePauseState()


# 是否有任意界面开着 .
func IsModalOpen() -> bool:
	return not stack.is_empty()


# 是否有 screen 层界面开着（全屏接管画面，如战斗或建筑内景），世界键位要让位 .
func HasScreenView() -> bool:
	for _entry in stack:
		if str(_entry.get("layer", "")) == "screen":
			return true
	return false


# 是否有会挡输入的模态界面 .
func IsModalBlocking() -> bool:
	# 任一项是模态则算阻挡
	for _entry in stack:
		if bool(_entry.get("modal", false)):
			return true
	return false


# 设置或按键界面在栈里就暂停游戏树 .
func UpdatePauseState() -> void:
	# 栈里有设置或按键界面就暂停游戏树
	var _shouldPause := false
	# 查栈内是否有需要暂停的界面
	for _entry in stack:
		if PAUSE_VIEWS.has(_entry.get("id", &"")):
			_shouldPause = true
			break
	# 取场景树并同步暂停状态
	var _tree := get_tree()
	if _tree != null:
		_tree.paused = _shouldPause


# 指定界面是否开着 .
func IsViewOpen(viewId: StringName) -> bool:
	# 查栈内是否有该界面
	for _entry in stack:
		if _entry.get("id") == viewId:
			return true
	return false


# 关闭指定界面, 从栈顶往下找第一个 .
func CloseView(viewId: StringName) -> bool:
	# 从栈顶往下找指定界面
	for _i in range(stack.size() - 1, -1, -1):
		# 当前栈项与视图
		var _entry: Dictionary = stack[_i]
		if _entry.get("id") != viewId:
			continue
		# 找到就交回它自己的返回处理
		var _view: UIView = _entry.get("view")
		if _view != null and is_instance_valid(_view):
			return _view.OnBack()
		return false
	return false


# 退树时恢复时间流速 .
func _exit_tree() -> void:
	if get_tree() != null:
		get_tree().paused = false


# 弹一条浮动提示, kind 取 info/warn/error 决定文字颜色 .
func Toast(text: String, duration: float = 2.0, kind: String = "info") -> void:
	EnsureLayers()
	# 提示底板, 不挡鼠标且水平居中
	var _panel := PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# 提示文字, 颜色按类型区分
	var _color := COLOR_TEXT
	if kind == "error":
		_color = COLOR_RED
	elif kind == "warn":
		_color = COLOR_GOLD
	var _label := Label.new()
	_label.text = text
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_color_override("font_color", _color)
	_label.add_theme_font_size_override("font_size", 24)
	_panel.add_child(_label)
	# 取带边距的容器, 把提示排到底部
	var _holder: MarginContainer = toastBox.get_child(0) as MarginContainer
	_holder.add_child(_panel)
	_panel.modulate.a = 0.0
	# 淡入, 停留, 淡出后释放
	var _tween := create_tween()
	_tween.tween_property(_panel, "modulate:a", 1.0, 0.15)
	_tween.tween_interval(duration)
	_tween.tween_property(_panel, "modulate:a", 0.0, 0.25)
	_tween.tween_callback(_panel.queue_free)


# 弹确认框 .
func Confirm(title: String, body: String, onOk: Callable = Callable(), onCancel: Callable = Callable(), okText: String = "确定", cancelText: String = "取消", placement: String = "center", dimAlpha: float = 0.58) -> UIView:
	# 用模态 confirm 弹窗并传入文案与回调
	return OpenPopup(&"confirm", {
		"title": title,
		"body": body,
		"okText": okText,
		"cancelText": cancelText,
		"onOk": onOk,
		"onCancel": onCancel,
		"placement": placement,
	}, true, dimAlpha)


# 显示读条遮罩 .
func ShowLoading(text: String = "加载中") -> void:
	EnsureLayers()
	HideLoading()
	# 取 loading 层根节点
	var _root: Control = layers["loading"]
	loadingRoot = Control.new()
	loadingRoot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loadingRoot.mouse_filter = Control.MOUSE_FILTER_STOP
	# 半透明暗底挡住全部输入
	var _dim := ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.55)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loadingRoot.add_child(_dim)
	# 居中面板与提示文字
	var _panel := PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.custom_minimum_size = Vector2(360, 120)
	_panel.position = Vector2(-180, -60)
	# 读条提示文字
	var _label := Label.new()
	_label.text = text
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_panel.add_child(_label)
	loadingRoot.add_child(_panel)
	_root.add_child(loadingRoot)


# 隐藏读条遮罩 .
func HideLoading() -> void:
	if loadingRoot != null and is_instance_valid(loadingRoot):
		loadingRoot.queue_free()
	loadingRoot = null


# 改读条状态行 .
func SetLoadingText(text: String) -> void:
	if loadingRoot == null or not is_instance_valid(loadingRoot):
		return
	# 取第一个 Label 改状态文字
	var _labels := loadingRoot.find_children("*", "Label", true, false)
	if not _labels.is_empty():
		(_labels[0] as Label).text = text


# 按 id 实例化视图场景 .
func Instantiate(viewId: StringName) -> UIView:
	if not views.has(viewId):
		push_error("未注册的 UIView: " + str(viewId))
		return null
	# 加载并检查场景
	var _scene := load(str(views[viewId])) as PackedScene
	if _scene == null:
		return null
	# 实例化并校验根节点是 UIView
	var _node := _scene.instantiate()
	if not (_node is UIView):
		push_error("UIView 场景根节点必须使用 UIView 脚本: " + str(views[viewId]))
		if _node != null:
			_node.queue_free()
		return null
	return _node as UIView


# 建全局主题 .
func ApplyTheme() -> void:
	# 新建全局主题
	var _theme := Theme.new()
	# 主界面固定用主包字体, 避免和远程字体混用 .
	var _font: Font = null
	if ResourceLoader.exists("res://Assets/Fonts/ui.ttf"):
		_font = load("res://Assets/Fonts/ui.ttf") as Font
	if _font == null and Assets != null:
		_font = Assets.LoadFont("fonts/ZcoolQingke.ttf")
	if _font != null:
		_theme.default_font = _font
	_theme.default_font_size = 26
	# 各控件文字色与按钮各状态字色
	_theme.set_color("font_color", "Label", COLOR_TEXT)
	_theme.set_color("font_color", "Button", COLOR_TEXT)
	_theme.set_color("font_hover_color", "Button", COLOR_GOLD)
	_theme.set_color("font_pressed_color", "Button", COLOR_GOLD)
	_theme.set_color("font_disabled_color", "Button", Color(COLOR_MUTED, 0.55))
	# 富文本与输入框文字色
	_theme.set_color("font_color", "RichTextLabel", COLOR_TEXT)
	_theme.set_color("font_color", "LineEdit", COLOR_TEXT)
	_theme.set_color("default_color", "RichTextLabel", COLOR_TEXT)
	_theme.set_font_size("font_size", "Label", 26)
	_theme.set_font_size("font_size", "Button", 26)
	_theme.set_font_size("font_size", "RichTextLabel", 24)
	_theme.set_font_size("font_size", "LineEdit", 24)
	# 按钮常态样式与内边距
	var _buttonNormal := Style(COLOR_PANEL_2, COLOR_BORDER, 1, 12)
	_buttonNormal.content_margin_left = 20
	_buttonNormal.content_margin_right = 20
	_buttonNormal.content_margin_top = 12
	_buttonNormal.content_margin_bottom = 12
	# 悬停态样式
	var _buttonHover := Style(ConstDefine.COLOR_BUTTON_HOVER, COLOR_GOLD, 1, 12)
	_buttonHover.content_margin_left = 20
	_buttonHover.content_margin_right = 20
	_buttonHover.content_margin_top = 12
	_buttonHover.content_margin_bottom = 12
	# 按下态样式
	var _buttonPressed := Style(ConstDefine.COLOR_BUTTON_PRESSED, COLOR_GOLD, 2, 12)
	_buttonPressed.content_margin_left = 20
	_buttonPressed.content_margin_right = 20
	_buttonPressed.content_margin_top = 12
	_buttonPressed.content_margin_bottom = 12
	# 禁用态样式
	var _buttonDisabled := Style(ConstDefine.COLOR_BUTTON_DISABLED, ConstDefine.COLOR_BUTTON_DISABLED_BORDER, 1, 12)
	_theme.set_stylebox("normal", "Button", _buttonNormal)
	_theme.set_stylebox("hover", "Button", _buttonHover)
	_theme.set_stylebox("pressed", "Button", _buttonPressed)
	_theme.set_stylebox("disabled", "Button", _buttonDisabled)
	# 去掉焦点框底色, 再套面板与进度条样式
	_theme.set_stylebox("focus", "Button", Style(Color(0, 0, 0, 0), COLOR_GOLD, 1, 12))
	_theme.set_stylebox("panel", "PanelContainer", Style(COLOR_PANEL, COLOR_BORDER, 1, 16))
	_theme.set_stylebox("panel", "Panel", Style(COLOR_PANEL, COLOR_BORDER, 1, 16))
	_theme.set_stylebox("background", "ProgressBar", Style(ConstDefine.COLOR_FIELD, ConstDefine.COLOR_FIELD_BORDER, 1, 6))
	_theme.set_stylebox("fill", "ProgressBar", Style(COLOR_GOLD, COLOR_GOLD, 0, 6))
	_theme.set_stylebox("normal", "LineEdit", Style(ConstDefine.COLOR_FIELD, COLOR_BORDER, 1, 10))
	_theme.set_stylebox("focus", "LineEdit", Style(ConstDefine.COLOR_FIELD, COLOR_GOLD, 1, 10))
	get_tree().root.theme = _theme
	# CanvasLayer 下不自动继承 Window 主题, 这里显式下发 .
	for _layerRoot in layers.values():
		if _layerRoot is Control:
			(_layerRoot as Control).theme = _theme


# 造一个圆角带边框的样式 .
func Style(bg: Color, border: Color, borderWidth: int, radius: int) -> StyleBoxFlat:
	# 新建圆角样式并套上背景, 边框与圆角
	var _style := StyleBoxFlat.new()
	_style.bg_color = bg
	_style.border_color = border
	_style.set_border_width_all(borderWidth)
	_style.set_corner_radius_all(radius)
	return _style
