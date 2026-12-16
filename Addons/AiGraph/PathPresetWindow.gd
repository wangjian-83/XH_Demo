@tool
extends Window

## 轨迹预设窗口, 在一张以 "视野" 为参照的画布上手工画路线.
##
## 交互 (用户 11.03 约定),
##   * 画布正中是视野边界, 格子按等距投影画出来, 点按格子存;
##   * 右键空白处加一个控制点, 左键点选控制点后可拖动;
##   * 左键点一条线段选中它, 右侧可以改成直线/弧线并调弯曲量;
##   * "平滑"对整条路线做一次样条平滑 (可反复调, 不丢控制点);
##   * 一个节点可以有多条路径, 运行时按随机抽一条.
##
## 记录层 (用户 11.03 提出, 原来只能做一条, 要能新建 N 条并浏览以往创建的),
##   * 一条 "记录" 就是一套完整预设 (名字, 视野参数, 若干条路径);
##   * "增加"新建记录, 顶部下拉浏览以往创建的记录, 切换即整套装载;
##   * 保存时所有记录连同当前生效下标一起写回节点; 运行时读的仍是顶层
##     (即当前生效记录), 老数据和运行时都不用改.
##
## 这里只负责编辑与产出数据, 不碰运行时的鸟; 保存后由 AiGraphPanel 写回节点属性.

const PATH_ROUTE := preload("res://Addons/AiGraph/PathRoute.gd")

## 写回载荷, {"records" 为记录列表, "active" 为当前生效下标}.
## 每条记录包含 {"name", "view" 为 [w, h], "zoom", "margin", "pick", "routes"}.
signal Applied(data: Dictionary)

## 默认视野尺寸, 以显示像素为单位, 打开新记录时作为起点.
const DEFAULT_VIEW := Vector2(1920.0, 1080.0)
## 默认相机缩放, 与运行时视野换算使用的缩放保持一致.
const DEFAULT_ZOOM := 0.5
## 默认视野外扩格数, 新建默认路线的起终点放在视野外这么多格.
const DEFAULT_MARGIN := 2.0

## 画布控件, 负责画等距格网, 视野框, 路线和控制点.
var canvas: PathCanvas = null
## 当前记录内的路径下拉框, 切换要编辑的路径.
var routePicker: OptionButton = null
## 记录下拉框, 浏览和切换以往创建的轨迹预设记录.
var recordPicker: OptionButton = null
## 视野宽度输入框, 单位是显示像素.
var viewW: SpinBox = null
## 视野高度输入框, 单位是显示像素.
var viewH: SpinBox = null
## 相机缩放输入框, 决定世界像素到显示像素的比例.
var zoomBox: SpinBox = null
## 视野外扩格数输入框, 控制默认路线伸出视野的距离.
var marginBox: SpinBox = null
## 整条路线的平滑强度输入框, 范围 0 到 1.
var smoothBox: SpinBox = null
## 选中控制点的格 X 坐标输入框, 视野中心为 0.
var pointX: SpinBox = null
## 选中控制点的格 Y 坐标输入框, 视野中心为 0.
var pointY: SpinBox = null
## 选中线段的类型下拉框, 可选直线或弧线.
var segKind: OptionButton = null
## 选中线段的弯曲量滑块, 范围负 1 到 1.
var segBend: HSlider = null
## 弯曲量数值文字标签, 随滑块实时刷新.
var segBendLabel: Label = null
## 画布操作提示标签, 说明右键加点, 拖动和删除快捷键.
var hint: Label = null
## 窗口底部状态提示标签, 显示切换, 保存和写回结果.
var status: Label = null
## 当前记录里的路径数组, 每条路径包含控制点, 弯曲量和平滑强度.
var routes: Array = []
## 多条路径时的抽取规则, 当前固定只有随机抽一条.
var pick := "random"
## 当前记录的视野显示像素尺寸.
var viewPx := DEFAULT_VIEW
## 当前记录的相机缩放值.
var zoom := DEFAULT_ZOOM
## 当前记录的视野外扩格数.
var margin := DEFAULT_MARGIN
## 当前选中的路径下标.
var current := 0
# 记录库, routes/viewPx 等只是 "当前记录" 的 live 状态, 进出都走 StoreRecord/LoadRecord.
var records: Array = []
## 当前选中的记录下标.
var record := 0
## 同步控件时置为真, 避免程序赋值触发编辑回调.
var syncing := false


## 窗口进入场景树时初始化标题, 尺寸和界面, 关闭按钮改为隐藏窗口.
func _ready() -> void:
	title = "轨迹预设"
	size = Vector2i(1180, 780)
	BuildUi()
	close_requested.connect(hide)


# ------------------------------------------------------------------ 对外

## 打开并载入节点属性里的记录; 老数据 (顶层 routes) 合成一条记录, 不丢东西.
func OpenFor(props: Dictionary) -> void:
	# 找出节点属性里的寻路动作, 准备读取记录列表.
	var _action := PathAction(props)
	records = RecordsOf(_action)
	record = clampi(int(_action.get("record", 0)), 0, records.size() - 1)
	LoadRecord()
	# 第一次弹出居中显示; 已经在屏上 (比如又点了一次按钮) 就提到最前, 别让用户以为没反应.
	if visible:
		grab_focus()
	else:
		popup_centered(size)


## 找出节点里那个寻路任务动作; 没有就返回空字典.
## Path (轨迹预设) 节点和普通 State 都把 path 动作放在 actions[] 里, 就从那里找.
func PathAction(props: Dictionary) -> Dictionary:
	if str(props.get("action", "")).to_lower() == "path":
		return props
	# 没有直接把动作放在顶层时, 去 actions 数组里查找.
	var _actions: Variant = props.get("actions", [])
	if _actions is Array:
		# 遍历动作数组里的每个条目.
		for _entry in _actions:
			if _entry is Dictionary:
				# 把动作条目当字典读取, 检查 action 字段是否为 path.
				var _action: Dictionary = _entry
				if str(_action.get("action", "")).to_lower() == "path":
					return _action
	return {}


## 节点动作里的记录列表, 保证至少一条. 老数据 (没有 records) 把顶层字段合成一条记录.
func RecordsOf(action: Dictionary) -> Array:
	# 新建记录数组收集规范化后的记录.
	var _out: Array = []
	# 读取动作里的 records 字段, 缺省为空数组.
	var _raw: Variant = action.get("records", [])
	if _raw is Array:
		# 逐个检查记录条目, 只接收字典并做规范化.
		for _entry in _raw:
			if _entry is Dictionary:
				_out.append(NormalizeRecord(_entry))
	if _out.is_empty():
		# 老数据没有 records 字段时, 用顶层视野参数和路径合成第一条记录.
		_out.append(NormalizeRecord({
			"name": "记录 1",
			"view": action.get("view", DEFAULT_VIEW),
			"zoom": action.get("zoom", DEFAULT_ZOOM),
			"margin": action.get("margin", DEFAULT_MARGIN),
			"pick": action.get("pick", "random"),
			"routes": action.get("routes", []),
		}))
	return _out


## 规范化单条记录, 补齐视野参数, 默认路径和抽取规则.
func NormalizeRecord(raw: Dictionary) -> Dictionary:
	# 读取视野尺寸, 不是合法二维值就用默认视野.
	var _view := Vec2Of(raw.get("view", DEFAULT_VIEW), DEFAULT_VIEW)
	# 读取缩放值, 过小时夹到 0.05 避免除零.
	var _zoom := maxf(float(raw.get("zoom", DEFAULT_ZOOM)), 0.05)
	# 读取外扩格数并限制在 0 到 20 之间.
	var _margin := clampf(float(raw.get("margin", DEFAULT_MARGIN)), 0.0, 20.0)
	# 收集规范化后的路径列表.
	var _routes: Array = []
	# 读取记录里的 routes 字段, 缺省为空数组.
	var _rawRoutes: Variant = raw.get("routes", [])
	if _rawRoutes is Array:
		# 逐条检查路径字典并规范化.
		for _rawRoute in _rawRoutes:
			if _rawRoute is Dictionary:
				_routes.append(NormalizeRoute(_rawRoute, _view, _zoom, _margin))
	if _routes.is_empty():
		_routes.append(PATH_ROUTE.DefaultRoute(_view, _zoom, _margin))
	# 返回补齐默认值和默认路线后的完整记录字典.
	return {
		"name": str(raw.get("name", "")),
		"view": _view,
		"zoom": _zoom,
		"margin": _margin,
		"pick": "random",
		"routes": _routes,
	}


## 规范化单条路径, 校验控制点, 弯曲量和平滑强度.
func NormalizeRoute(raw: Dictionary, view: Vector2, zoom: float, margin: float) -> Dictionary:
	# 收集规范化后的控制点数组, 每个元素是 [x, y].
	var _points: Array = []
	# 读取原始控制点数组, 缺省为空数组.
	var _rawPoints: Variant = raw.get("points", [])
	if _rawPoints is Array:
		# 逐个控制点检查是否为至少两个数的数组.
		for _point in _rawPoints:
			if _point is Array and (_point as Array).size() >= 2:
				# 把控制点坐标转成浮点数对, 保持两列格式.
				var _pair: Array = _point
				_points.append([float(_pair[0]), float(_pair[1])])
	if _points.size() < 2:
		_points = PATH_ROUTE.DefaultRoute(view, zoom, margin)["points"]
	# 收集每段的弯曲量, 数值夹到负 1 到 1.
	var _bends: Array = []
	# 读取原始弯曲量数组, 缺省为空数组.
	var _rawBends: Variant = raw.get("bends", [])
	if _rawBends is Array:
		# 逐个弯曲值转成浮点数并做范围限制.
		for _value in _rawBends:
			_bends.append(clampf(float(_value), -1.0, 1.0))
	# 弯曲量数量不足时补 0, 保证每段都有一个弯曲值.
	while _bends.size() < _points.size() - 1:
		_bends.append(0.0)
	return {
		"anchor": str(raw.get("anchor", "view")),
		"smooth": clampf(float(raw.get("smooth", 0.0)), 0.0, 1.0),
		"points": _points,
		"bends": _bends,
	}


# ------------------------------------------------------------------ 界面

func BuildUi() -> void:
	# 外层边距容器, 让窗口四周留出统一留白.
	var _margin := MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 四个方向统一设置 8 像素边距.
	for _side in ["left", "right", "top", "bottom"]:
		_margin.add_theme_constant_override("margin_" + _side, 8)
	add_child(_margin)
	# 根竖向容器, 从上到下放记录条, 路径工具条, 画布区和底部按钮.
	var _root := VBoxContainer.new()
	_margin.add_child(_root)

	# 记录条, 一条记录就是一套完整预设 (视野参数加若干条路径).
	# "增加"新建 N 条, 下拉浏览以往创建的记录; 删除受下限保护 (至少留一条).
	var _recBar := HBoxContainer.new()
	_root.add_child(_recBar)
	_recBar.add_child(MakeLabel("记录"))
	recordPicker = OptionButton.new()
	recordPicker.custom_minimum_size = Vector2(190, 0)
	recordPicker.item_selected.connect(OnRecordSelected)
	_recBar.add_child(recordPicker)
	# 增加记录按钮, 新建一条沿用当前视野参数的记录.
	var _addRecordBtn := MakeButton("增加", OnAddRecord)
	_addRecordBtn.tooltip_text = "新建一条记录（沿用当前视野参数）。以往创建的记录都在下拉里，可随时切回。"
	_recBar.add_child(_addRecordBtn)
	_recBar.add_child(MakeButton("删除记录", OnRemoveRecord))
	_recBar.add_child(VSeparator.new())
	# 记录说明标签, 解释记录与路径的包含关系.
	var _recHint := MakeLabel("一条记录 = 一套完整预设；路径在记录内部，运行时抽当前记录里的路径。")
	_recHint.modulate = Color(0.62, 0.70, 0.80)
	_recBar.add_child(_recHint)

	# 路径工具条, 放路径下拉, 增删按钮和视野参数输入框.
	var _bar := HBoxContainer.new()
	_root.add_child(_bar)
	_bar.add_child(MakeLabel("路径"))
	# 路径下拉框列出当前记录里的全部路径.
	routePicker = OptionButton.new()
	routePicker.custom_minimum_size = Vector2(150, 0)
	routePicker.item_selected.connect(OnRouteSelected)
	_bar.add_child(routePicker)
	_bar.add_child(MakeButton("新增路径", OnAddRoute))
	_bar.add_child(MakeButton("删除路径", OnRemoveRoute))
	_bar.add_child(VSeparator.new())

	_bar.add_child(MakeLabel("视野宽"))
	viewW = MakeSpin(320, 7680, 1, DEFAULT_VIEW.x)
	_bar.add_child(viewW)
	_bar.add_child(MakeLabel("高"))
	viewH = MakeSpin(240, 4320, 1, DEFAULT_VIEW.y)
	_bar.add_child(viewH)
	# 缩放和外扩格输入框, 缩放决定世界像素到画布的换算比例.
	_bar.add_child(MakeLabel("缩放"))
	zoomBox = MakeSpin(0.1, 2.0, 0.05, DEFAULT_ZOOM)
	_bar.add_child(zoomBox)
	_bar.add_child(MakeLabel("外扩格"))
	marginBox = MakeSpin(0.0, 20.0, 0.5, DEFAULT_MARGIN)
	_bar.add_child(marginBox)
	# 四个视野参数变化时统一刷新画布比例和网格.
	for _box in [viewW, viewH, zoomBox, marginBox]:
		_box.value_changed.connect(OnViewChanged)

	_bar.add_child(VSeparator.new())
	_bar.add_child(MakeLabel("平滑"))
	smoothBox = MakeSpin(0.0, 1.0, 0.05, 0.0)
	smoothBox.value_changed.connect(OnSmoothChanged)
	_bar.add_child(smoothBox)
	_bar.add_child(MakeButton("平滑处理", OnSmoothPressed))

	# 主体横向容器, 左边是画布, 右边是控制点和线段属性面板.
	var _body := HBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_child(_body)

	# 取内嵌画布类引用, 新建画布控件.
	var _canvasScript := PathCanvas
	canvas = _canvasScript.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.custom_minimum_size = Vector2(760, 520)
	canvas.Changed.connect(OnCanvasChanged)
	canvas.SelectionChanged.connect(RefreshSide)
	_body.add_child(canvas)

	# 右侧属性栏, 放控制点坐标, 线段弯曲量和规则提示.
	var _side := VBoxContainer.new()
	_side.custom_minimum_size = Vector2(230, 0)
	_body.add_child(_side)
	# 控制点坐标区, 格坐标以视野中心为原点.
	_side.add_child(MakeLabel("控制点"))
	_side.add_child(MakeLabel("格 X（视野中心为 0）"))
	pointX = MakeSpin(-200.0, 200.0, 0.05, 0.0)
	pointX.value_changed.connect(OnPointMoved)
	_side.add_child(pointX)
	# 纵坐标输入框, 与横坐标一起联动移动选中控制点.
	_side.add_child(MakeLabel("格 Y"))
	pointY = MakeSpin(-200.0, 200.0, 0.05, 0.0)
	pointY.value_changed.connect(OnPointMoved)
	_side.add_child(pointY)
	_side.add_child(MakeButton("删除该控制点", OnDeletePoint))

	_side.add_child(HSeparator.new())
	_side.add_child(MakeLabel("线段"))
	# 线段类型下拉框, 直线和弧线两种, 选中线段后可切换.
	segKind = OptionButton.new()
	segKind.add_item("直线")
	segKind.add_item("弧线")
	segKind.item_selected.connect(OnSegKind)
	_side.add_child(segKind)
	segBendLabel = MakeLabel("弯曲量 0.00")
	_side.add_child(segBendLabel)
	# 弯曲量滑块, 负值和正值分别向两侧弯曲, 0 为直线.
	segBend = HSlider.new()
	segBend.min_value = -1.0
	segBend.max_value = 1.0
	segBend.step = 0.05
	segBend.value_changed.connect(OnSegBend)
	_side.add_child(segBend)

	_side.add_child(HSeparator.new())
	_side.add_child(MakeLabel("规则"))
	_side.add_child(MakeLabel("多条路径时"))
	# 多路径规则下拉框, 目前固定为随机抽一条且不可改.
	var _pickBox := OptionButton.new()
	_pickBox.add_item("随机抽一条")
	_pickBox.disabled = true
	_side.add_child(_pickBox)
	hint = MakeLabel("右键空白处加控制点；左键点选控制点可拖动；Delete 删除。\n路径跟着视野走：镜头移动后仍在屏幕同一位置。")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_side.add_child(hint)

	# 底部横向栏, 左边状态文字, 右边保存和关闭按钮.
	var _foot := HBoxContainer.new()
	_root.add_child(_foot)
	status = MakeLabel("")
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.modulate = Color(0.75, 0.85, 0.95)
	_foot.add_child(status)
	_foot.add_child(MakeButton("保存到节点", OnApply))
	_foot.add_child(MakeButton("关闭", hide))


## 创建普通文本标签并写入文本.
func MakeLabel(text: String) -> Label:
	# 新建标签控件.
	var _label := Label.new()
	_label.text = text
	return _label


## 创建按钮并绑定点击回调.
func MakeButton(text: String, callback: Callable) -> Button:
	# 新建按钮控件.
	var _button := Button.new()
	_button.text = text
	_button.pressed.connect(callback)
	return _button


## 创建数值输入框, 统一设置范围, 步进, 初值和宽度.
func MakeSpin(minValue: float, maxValue: float, step: float, value: float) -> SpinBox:
	# 新建数值输入框控件.
	var _box := SpinBox.new()
	_box.min_value = minValue
	_box.max_value = maxValue
	_box.step = step
	_box.value = value
	_box.custom_minimum_size = Vector2(86, 0)
	return _box


# ------------------------------------------------------------------ 载入 / 同步

func SyncControls() -> void:
	syncing = true
	SyncRecordPicker()
	routePicker.clear()
	# 按路径数量重建路径下拉项, 保持当前路径下标不越界.
	for _i in range(routes.size()):
		routePicker.add_item("路径 %d" % (_i + 1))
	if routePicker.item_count > 0:
		current = clampi(current, 0, routes.size() - 1)
		routePicker.select(current)
	# 把视野尺寸, 缩放和外扩格回填到输入框.
	viewW.value = viewPx.x
	viewH.value = viewPx.y
	zoomBox.value = zoom
	marginBox.value = margin
	syncing = false


## 返回当前选中的路径字典, 没有路径时返回空字典.
func CurrentRoute() -> Dictionary:
	if routes.is_empty():
		return {}
	return routes[clampi(current, 0, routes.size() - 1)]


## 把当前路径和视野参数装载进画布并刷新右侧控件.
func LoadCurrent() -> void:
	# 取当前路径字典, 没有路径或画布未建时直接返回.
	var _route := CurrentRoute()
	if _route.is_empty() or canvas == null:
		return
	canvas.LoadRoute(_route, viewPx, zoom)
	syncing = true
	smoothBox.value = float(_route.get("smooth", 0.0))
	syncing = false
	canvas.queue_redraw()
	RefreshSide()


## 把画布上的控制点, 弯曲量和平滑强度写回当前路径字典.
func StoreFromCanvas() -> void:
	# 取当前路径字典, 没有路径或画布未建时直接返回.
	var _route := CurrentRoute()
	if _route.is_empty() or canvas == null:
		return
	# 画布内部用 Vector2, 存盘必须是 [x, y], JSON 化之后才能被运行时读懂.
	var _points: Array = []
	# 逐个把画布内部的 Vector2 控制点转成 [x, y] 数组.
	for _cellPos in canvas.points:
		_points.append([_cellPos.x, _cellPos.y])
	_route["points"] = _points
	_route["bends"] = canvas.bends.duplicate(true)
	_route["smooth"] = canvas.smooth
	_route["anchor"] = "view"


# ------------------------------------------------------------------ 记录

## 顶部记录下拉是浏览以往创建记录的入口; 文字带上路径数方便辨认是哪条.
func SyncRecordPicker() -> void:
	recordPicker.clear()
	# 逐个遍历记录, 在下拉里添加带路径数的显示名.
	for _i in range(records.size()):
		# 取当前记录字典, 准备读取名称和路径数量.
		var _rec: Dictionary = records[_i]
		# 统计该记录下的路径数量, 显示在下拉文字里方便辨认.
		var _count: int = (_rec.get("routes", []) as Array).size()
		recordPicker.add_item("%s（%d 条路径）" % [str(_rec.get("name", "记录")), _count])
	if recordPicker.item_count > 0:
		recordPicker.select(clampi(record, 0, recordPicker.item_count - 1))


## 把界面上的 live 状态 (画布路线加视野参数) 存回当前记录.
func StoreRecord() -> void:
	if records.is_empty():
		return
	StoreFromCanvas()
	# 取当前记录字典, 写入画布路线和视野参数.
	var _rec: Dictionary = records[clampi(record, 0, records.size() - 1)]
	_rec["routes"] = routes.duplicate(true)
	_rec["view"] = viewPx
	_rec["zoom"] = zoom
	_rec["margin"] = margin
	_rec["pick"] = pick


## 把当前记录读进 live 状态并刷新全部控件 (路径下拉, 视野参数, 画布).
func LoadRecord() -> void:
	if records.is_empty():
		return
	record = clampi(record, 0, records.size() - 1)
	# 取出当前记录并复制路径列表, 空列表补一条默认路径.
	var _rec: Dictionary = records[record]
	routes = (_rec.get("routes", []) as Array).duplicate(true)
	if routes.is_empty():
		routes.append(PATH_ROUTE.DefaultRoute(viewPx, zoom, margin))
	# 读取视野尺寸, 缩放和外扩格并做范围保护, 然后刷新控件.
	viewPx = Vec2Of(_rec.get("view", DEFAULT_VIEW), DEFAULT_VIEW)
	zoom = maxf(float(_rec.get("zoom", DEFAULT_ZOOM)), 0.05)
	margin = clampf(float(_rec.get("margin", DEFAULT_MARGIN)), 0.0, 20.0)
	pick = "random"
	SyncControls()
	LoadCurrent()


## 记录下拉切换回调, 切走前先保存当前记录, 再装载新记录.
func OnRecordSelected(index: int) -> void:
	if syncing:
		return
	StoreRecord()
	record = index
	LoadRecord()
	SetStatus("已切到 %s。" % RecordName(record))


## 增加记录回调, 新建空白记录并切到新记录.
func OnAddRecord() -> void:
	StoreRecord()
	records.append(BlankRecord())
	record = records.size() - 1
	LoadRecord()
	SetStatus("已新建 %s（共 %d 条记录）。以往创建的记录都在下拉里，可随时切回。" % [
		RecordName(record), records.size()])


## 删除记录回调, 至少保留一条记录, 删除后装载相邻记录.
func OnRemoveRecord() -> void:
	if records.size() <= 1:
		SetStatus("至少要留一条记录。")
		return
	# 先记住被删记录名用于状态提示.
	var _gone := RecordName(record)
	records.remove_at(record)
	record = clampi(record, 0, records.size() - 1)
	LoadRecord()
	SetStatus("已删除 %s，剩 %d 条记录。" % [_gone, records.size()])


## 新记录, 沿用当前视野参数, 路线给一条默认的 (视野外 N 格横穿).
func BlankRecord() -> Dictionary:
	return {
		"name": NextRecordName(),
		"view": viewPx,
		"zoom": zoom,
		"margin": margin,
		"pick": "random",
		"routes": [PATH_ROUTE.DefaultRoute(viewPx, zoom, margin)],
	}


## 读取指定下标记录的显示名, 越界时返回默认记录名.
func RecordName(index: int) -> String:
	if index < 0 or index >= records.size():
		return "记录"
	return str((records[index] as Dictionary).get("name", "记录"))


## 记录名自动编号, 扫现有名字取最大号加 1, 删除后新建也不重号.
func NextRecordName() -> String:
	# 记录当前扫到的最大编号, 从 0 开始.
	var _top := 0
	# 遍历现有记录, 找出名称里编号最大的那条.
	for _rec in records:
		# 取记录名, 只处理以 "记录 " 开头的自动编号名称.
		var _text := str((_rec as Dictionary).get("name", ""))
		if _text.begins_with("记录 "):
			_top = maxi(_top, int(_text.trim_prefix("记录 ")))
	return "记录 %d" % (_top + 1)


# ------------------------------------------------------------------ 回调

func OnRouteSelected(index: int) -> void:
	StoreFromCanvas()
	current = index
	LoadCurrent()


## 新增路径回调, 先保存当前画布内容再追加一条默认路线.
func OnAddRoute() -> void:
	StoreFromCanvas()
	routes.append(PATH_ROUTE.DefaultRoute(viewPx, zoom, margin))
	current = routes.size() - 1
	SyncControls()
	LoadCurrent()


## 删除路径回调, 至少保留一条路径并切到相邻路径.
func OnRemoveRoute() -> void:
	if routes.size() <= 1:
		SetStatus("至少要留一条路径。")
		return
	routes.remove_at(clampi(current, 0, routes.size() - 1))
	current = clampi(current, 0, routes.size() - 1)
	SyncControls()
	LoadCurrent()


## 视野宽高, 缩放或外扩格数量变化时更新 live 状态并刷新画布.
func OnViewChanged(_value: float) -> void:
	if syncing:
		return
	viewPx = Vector2(viewW.value, viewH.value)
	zoom = float(zoomBox.value)
	margin = float(marginBox.value)
	# 画布存在时同步视野尺寸和缩放并重画.
	if canvas != null:
		canvas.viewPx = viewPx
		canvas.zoom = zoom
		canvas.queue_redraw()


## 平滑强度滑块变化时更新画布平滑值并重画.
func OnSmoothChanged(value: float) -> void:
	if syncing or canvas == null:
		return
	canvas.smooth = value
	canvas.queue_redraw()


## "平滑"按钮, 把平滑强度推到 0.8, 并立刻把结果画出来.
## 只改强度, 不动控制点, 再拉回 0 就回到原来的折线.
func OnSmoothPressed() -> void:
	if canvas == null:
		return
	syncing = true
	smoothBox.value = 0.8
	syncing = false
	canvas.smooth = 0.8
	canvas.queue_redraw()
	SetStatus("已平滑（拉平滑滑块到 0 可还原折线）。")


## 画布内容变化回调, 把变更写回当前路径并刷新右侧属性.
func OnCanvasChanged() -> void:
	StoreFromCanvas()
	RefreshSide()


## 根据画布当前选中状态刷新右侧控制点和线段控件.
func RefreshSide() -> void:
	if canvas == null:
		return
	syncing = true
	# 取当前选中控制点下标, 判断是否落在控制点范围内.
	var _pointIndex: int = canvas.selectedPoint
	# 有选中控制点时启用坐标输入框.
	var _hasPoint := _pointIndex >= 0 and _pointIndex < canvas.points.size()
	pointX.editable = _hasPoint
	pointY.editable = _hasPoint
	if _hasPoint:
		# 把选中控制点的格坐标填进输入框.
		var _cellPos: Vector2 = canvas.points[_pointIndex]
		pointX.value = _cellPos.x
		pointY.value = _cellPos.y
	# 取当前选中线段下标, 判断是否落在弯曲量范围内.
	var _segIndex: int = canvas.selectedSeg
	# 有选中线段时启用类型下拉和弯曲滑块.
	var _hasSeg := _segIndex >= 0 and _segIndex < canvas.bends.size()
	segKind.disabled = not _hasSeg
	segBend.editable = _hasSeg
	if _hasSeg:
		# 把线段弯曲量填进滑块和文字标签.
		var _bend := float(canvas.bends[_segIndex])
		segKind.select(0 if absf(_bend) < 0.001 else 1)
		segBend.value = _bend
		segBendLabel.text = "弯曲量 %.2f" % _bend
	else:
		segBendLabel.text = "弯曲量 —"
	syncing = false


## 控制点坐标输入回调, 把新格坐标写回画布并触发变更.
func OnPointMoved(_value: float) -> void:
	if syncing or canvas == null or canvas.selectedPoint < 0:
		return
	if canvas.selectedPoint >= canvas.points.size():
		return
	canvas.points[canvas.selectedPoint] = Vector2(pointX.value, pointY.value)
	canvas.queue_redraw()
	StoreFromCanvas()


## 删除控制点按钮回调, 交给画布删除当前选中的控制点.
func OnDeletePoint() -> void:
	if canvas == null:
		return
	canvas.DeleteSelectedPoint()


## 线段类型下拉回调, 直线把弯曲量设为 0, 弧线给一个默认弯曲量.
func OnSegKind(index: int) -> void:
	if syncing or canvas == null:
		return
	# 取当前选中线段下标并检查范围.
	var _segIndex: int = canvas.selectedSeg
	if _segIndex < 0 or _segIndex >= canvas.bends.size():
		return
	canvas.bends[_segIndex] = 0.0 if index == 0 else (0.35 if float(canvas.bends[_segIndex]) == 0.0 else canvas.bends[_segIndex])
	canvas.queue_redraw()
	StoreFromCanvas()
	RefreshSide()


## 弯曲量滑块回调, 更新当前线段弯曲量并同步文字和画布.
func OnSegBend(value: float) -> void:
	if syncing or canvas == null:
		return
	# 取当前选中线段下标并检查范围.
	var _segIndex: int = canvas.selectedSeg
	if _segIndex < 0 or _segIndex >= canvas.bends.size():
		return
	canvas.bends[_segIndex] = value
	segBendLabel.text = "弯曲量 %.2f" % value
	canvas.queue_redraw()
	StoreFromCanvas()


## 保存按钮回调, 整理全部记录为写回载荷并通知面板写回节点属性.
func OnApply() -> void:
	# 窗口没经过 OpenFor (理论上不会发生) 也能兜底, live 状态合成一条记录再存.
	if records.is_empty():
		# 窗口未经 OpenFor 打开时兜底新建一条空白记录.
		var _blank := BlankRecord()
		_blank["routes"] = []
		records.append(_blank)
	StoreRecord()
	# 收集整理后的记录数组, 作为写回载荷里的 records 内容.
	var _records: Array = []
	# 逐条把界面记录整理成运行时能读懂的字典.
	for _rec in records:
		# 取当前记录字典, 后续读取字段.
		var _entry: Dictionary = _rec
		# 收集当前记录下所有有效的路径.
		var _routes: Array = []
		# 逐条复制路径的控制点, 弯曲量和平滑强度.
		for _route in (_entry.get("routes", []) as Array):
			_routes.append({
				"anchor": str(_route.get("anchor", "view")),
				"smooth": clampf(float(_route.get("smooth", 0.0)), 0.0, 1.0),
				"points": (_route.get("points", []) as Array).duplicate(true),
				"bends": (_route.get("bends", []) as Array).duplicate(true),
			})
		if _routes.is_empty():
			continue
		# 读取记录的视野尺寸, 非法值回退默认视野.
		var _view := Vec2Of(_entry.get("view", DEFAULT_VIEW), DEFAULT_VIEW)
		_records.append({
			"name": str(_entry.get("name", "")),
			"view": [_view.x, _view.y],
			"zoom": float(_entry.get("zoom", DEFAULT_ZOOM)),
			"margin": float(_entry.get("margin", DEFAULT_MARGIN)),
			"pick": str(_entry.get("pick", "random")),
			"routes": _routes,
		})
	# 没有任何有效记录时提示并放弃写回.
	if _records.is_empty():
		SetStatus("没有可保存的记录。")
		return
	# 当前生效下标限制在有效范围内, 连同记录列表一起发出写回信号.
	var _active := clampi(record, 0, _records.size() - 1)
	Applied.emit({"records": _records, "active": _active})
	SetStatus("已写回节点：共 %d 条记录，当前生效第 %d 条（记得在面板上点“应用修改”或直接保存文件）。" % [
		_records.size(), _active + 1])


## 更新窗口底部状态文字, 状态标签存在时才写入.
func SetStatus(text: String) -> void:
	if status != null:
		status.text = text


## 把数组或 Vector2 转成二维向量, 无法解析时返回兜底向量.
func Vec2Of(value: Variant, fallback: Vector2) -> Vector2:
	if value is Array and (value as Array).size() >= 2:
		# 把数组前两项转成浮点数构造向量.
		var _pair: Array = value
		return Vector2(float(_pair[0]), float(_pair[1]))
	if value is Vector2:
		return value
	return fallback


# ================================================================== 画布

class PathCanvas extends Control:
	## 内嵌类看不见外层的常量, 几何换算要在这里再引一次.
	const PATH_ROUTE := preload("res://Addons/AiGraph/PathRoute.gd")

	## 画布路线内容变化信号, 通知窗口把变更写回当前路径.
	signal Changed
	## 画布选中状态变化信号, 通知窗口刷新右侧属性栏.
	signal SelectionChanged

	## 控制点数组, 每个元素是相对视野中心的格坐标 Vector2.
	var points: Array = []
	## 每段弯曲量数组, 长度比控制点少一.
	var bends: Array = []
	## 整条路线的平滑强度, 范围 0 到 1.
	var smooth := 0.0
	## 画布对应的视野显示像素尺寸.
	var viewPx := Vector2(1920.0, 1080.0)
	## 画布对应的相机缩放值.
	var zoom := 0.5
	## 当前选中的控制点下标, 没有选中时为负 1.
	var selectedPoint := -1
	## 当前选中的线段下标, 没有选中时为负 1.
	var selectedSeg := -1

	## 正在拖动的控制点下标, 没有拖动时为负 1.
	var drag := -1
	## 点选控制点的命中半径, 单位是画布像素.
	const HIT_POINT := 10.0
	## 点选线段的命中距离, 单位是画布像素.
	const HIT_LINE := 8.0

	## 初始化画布控件, 允许聚焦, 接收鼠标事件并裁剪超出内容.
	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true

	## 把一条路径数据装载进画布, 同时更新视野尺寸和缩放.
	func LoadRoute(route: Dictionary, newView: Vector2, newZoom: float) -> void:
		points = []
		# 读取路径里的控制点数组, 缺省为空数组.
		var _rawPoints: Variant = route.get("points", [])
		if _rawPoints is Array:
			# 逐个控制点检查是否为至少两个数的数组.
			for _point in _rawPoints:
				if _point is Array and (_point as Array).size() >= 2:
					# 把格坐标控制点转成 Vector2 存进画布.
					var _pair: Array = _point
					points.append(Vector2(float(_pair[0]), float(_pair[1])))
		bends = []
		# 读取路径里的弯曲量数组, 缺省为空数组.
		var _rawBends: Variant = route.get("bends", [])
		if _rawBends is Array:
			# 逐个弯曲值转成浮点数并限制在负 1 到 1.
			for _value in _rawBends:
				bends.append(clampf(float(_value), -1.0, 1.0))
		while bends.size() < maxi(points.size() - 1, 0):
			bends.append(0.0)
		# 补齐弯曲量后记录平滑强度和视野参数, 重置选中状态并重画.
		smooth = clampf(float(route.get("smooth", 0.0)), 0.0, 1.0)
		viewPx = newView
		zoom = newZoom
		selectedPoint = -1
		selectedSeg = -1
		queue_redraw()

	# ---------------------------------------------------------- 坐标

	func ViewWorld() -> Vector2:
		return viewPx / maxf(zoom, 0.01)

	## 世界像素转画布, 视野框占画布的 1/1.5, 四周留出画 "外扩格" 的余地.
	func Scale() -> float:
		# 取视野世界尺寸, 尺寸过小时直接返回 1.0 兜底.
		var _world := ViewWorld()
		if _world.x <= 1.0 or _world.y <= 1.0:
			return 1.0
		return minf(size.x / (_world.x * 1.5), size.y / (_world.y * 1.5))

	## 返回画布中心点坐标.
	func Center() -> Vector2:
		return size * 0.5

	## 世界像素坐标转画布坐标, 以画布中心为原点按比例缩放.
	func WorldToCanvas(worldPos: Vector2) -> Vector2:
		return Center() + worldPos * Scale()

	## 画布坐标转世界像素坐标, 缩放过小时返回原点.
	func CanvasToWorld(canvasPos: Vector2) -> Vector2:
		# 取当前画布缩放比例, 过小时避免除以接近零的数.
		var _s := Scale()
		if _s <= 0.0001:
			return Vector2.ZERO
		return (canvasPos - Center()) / _s

	# ---------------------------------------------------------- 绘制

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.10, 0.12, 0.15))
		DrawGrid()
		DrawViewBox()
		DrawPath()
		DrawPoints()

	## 等距格网, 两组斜线. 太密看不清, 所以每 5 格一条亮的, 每格一条极淡的.
	func DrawGrid() -> void:
		# 取等距投影一组斜线的方向步长, 横向 88 纵向 44.
		var _a := Vector2(PATH_ROUTE.CELL.x, PATH_ROUTE.CELL.y)
		# 取另一组反向斜线的方向步长, 横向为负 88 纵向 44.
		var _b := Vector2(-PATH_ROUTE.CELL.x, PATH_ROUTE.CELL.y)
		# 取世界像素到画布的缩放比例.
		var _s := Scale()
		# 斜线向两侧延伸到足够远, 覆盖整个可见画布.
		var _span := 4000.0
		# 以视野中心为基准向两侧画 40 组平行斜线.
		for _i in range(-40, 41):
			# 取当前斜线经过的偏移位置.
			var _through := _b * float(_i)
			# 每 5 格画一条较亮的线, 其余格线用很淡的透明度.
			var _color := Color(1, 1, 1, 0.12 if _i % 5 == 0 else 0.04)
			draw_line(WorldToCanvas(_through - _a * _span), WorldToCanvas(_through + _a * _span), _color, 1.0)
			_through = _a * float(_i)
			draw_line(WorldToCanvas(_through - _b * _span), WorldToCanvas(_through + _b * _span), _color, 1.0)
		# 视野中心
		draw_circle(WorldToCanvas(Vector2.ZERO), 3.0, Color(0.9, 0.9, 0.9, 0.5))

	## 绘制视野范围框和视野尺寸文字, 框占画布中心区域.
	func DrawViewBox() -> void:
		# 取视野世界尺寸的一半, 用来计算视野框左上角.
		var _half := ViewWorld() * 0.5
		# 把负半宽世界坐标转成画布上的左上角位置.
		var _topLeft := WorldToCanvas(-_half)
		# 按视野世界尺寸乘画布比例得到视野框矩形.
		var _box := Rect2(_topLeft, ViewWorld() * Scale())
		draw_rect(_box, Color(0.35, 0.65, 1.0, 0.10))
		draw_rect(_box, Color(0.45, 0.75, 1.0, 0.85), false, 2.0)
		# 取默认字体和字号用于绘制视野尺寸文字.
		var _font := ThemeDB.fallback_font
		# 取当前主题默认字号.
		var _fontSize := get_theme_default_font_size()
		draw_string(_font, _topLeft + Vector2(8, 18), "视野 %d×%d" % [int(viewPx.x), int(viewPx.y)],
			HORIZONTAL_ALIGNMENT_LEFT, -1, _fontSize, Color(0.75, 0.88, 1.0))

	## 绘制路线主体, 先画控制点连成的原始折线, 再画生效曲线.
	func DrawPath() -> void:
		if points.size() < 2:
			return
		# 原始折线 (淡)
		var _control := PackedVector2Array()
		# 逐个控制点把格坐标转成世界坐标再转画布坐标.
		for _cellPos in points:
			_control.append(WorldToCanvas(PATH_ROUTE.CellToWorld(_cellPos)))
		draw_polyline(_control, Color(1, 1, 1, 0.18), 1.0)
		# 生效曲线, 每段弯曲加整体平滑
		var _worldPts: PackedVector2Array = PATH_ROUTE.RoutePoints(points, bends, smooth)
		# 收集生效曲线在画布上的折线点.
		var _canvasPts := PackedVector2Array()
		# 把生效曲线上的每个世界坐标点转成画布坐标.
		for _worldPos in _worldPts:
			_canvasPts.append(WorldToCanvas(_worldPos))
		if _canvasPts.size() >= 2:
			draw_polyline(_canvasPts, Color(1.0, 0.82, 0.35), 2.0)
		# 选中线段高亮
		if selectedSeg >= 0 and selectedSeg < points.size() - 1:
			# 选中线段的起点画布坐标.
			var _a := WorldToCanvas(PATH_ROUTE.CellToWorld(points[selectedSeg]))
			# 选中线段的终点画布坐标.
			var _b := WorldToCanvas(PATH_ROUTE.CellToWorld(points[selectedSeg + 1]))
			draw_line(_a, _b, Color(1.0, 0.45, 0.35, 0.9), 3.0)

	## 绘制所有控制点圆点和序号, 选中点用不同颜色和更大半径.
	func DrawPoints() -> void:
		# 取默认字体用于绘制控制点序号.
		var _font := ThemeDB.fallback_font
		# 取当前主题默认字号.
		var _fontSize := get_theme_default_font_size()
		# 逐个控制点绘制圆点和序号.
		for _i in range(points.size()):
			# 把控制点格坐标换成本地画布坐标.
			var _canvasPos := WorldToCanvas(PATH_ROUTE.CellToWorld(points[_i]))
			# 普通控制点用粉色, 选中点改用橙色.
			var _color := Color(0.95, 0.35, 0.7)
			# 普通控制点半径 6, 选中点半径放大到 8.
			var _radius := 6.0
			if _i == selectedPoint:
				_color = Color(1.0, 0.65, 0.25)
				_radius = 8.0
			draw_circle(_canvasPos, _radius, _color)
			draw_circle(_canvasPos, _radius + 1.5, Color(0, 0, 0, 0.45), false, 1.0)
			draw_string(_font, _canvasPos + Vector2(9, -8), str(_i + 1),
				HORIZONTAL_ALIGNMENT_LEFT, -1, _fontSize, Color(0.9, 0.9, 0.9, 0.8))

	# ---------------------------------------------------------- 交互

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			# 把鼠标按钮事件转成具体按钮类型.
			var _mouse := event as InputEventMouseButton
			# 右键按下时在点击位置插入新控制点, 并消费该事件.
			if _mouse.button_index == MOUSE_BUTTON_RIGHT and _mouse.pressed:
				AddPointAt(_mouse.position)
				accept_event()
				return
			# 左键按下时聚焦画布, 并点选控制点或线段.
			if _mouse.button_index == MOUSE_BUTTON_LEFT and _mouse.pressed:
				grab_focus()
				PickAt(_mouse.position)
				accept_event()
				return
			if _mouse.button_index == MOUSE_BUTTON_LEFT and not _mouse.pressed:
				# 左键抬起时结束当前拖动状态.
				if drag >= 0:
					drag = -1
					accept_event()
				return
		elif event is InputEventMouseMotion:
			# 鼠标移动时若正在拖动控制点, 把鼠标位置转成格坐标更新控制点.
			var _motion := event as InputEventMouseMotion
			if drag >= 0 and drag < points.size():
				points[drag] = PATH_ROUTE.WorldToCell(CanvasToWorld(_motion.position))
				queue_redraw()
				Changed.emit()
				SelectionChanged.emit()
				accept_event()
		elif event is InputEventKey:
			# 把键盘事件转成具体按键类型.
			var _key := event as InputEventKey
			if _key.pressed and (_key.keycode == KEY_DELETE or _key.keycode == KEY_BACKSPACE):
				DeleteSelectedPoint()
				accept_event()

	## 右键, 插在离点击位置最近的那一段后面; 没选中就在末尾追加.
	func AddPointAt(canvasPos: Vector2) -> void:
		# 把点击位置的画布坐标转成格坐标, 作为新控制点.
		var _cellPos := PATH_ROUTE.WorldToCell(CanvasToWorld(canvasPos))
		# 默认插在末尾, 有线段时会改插到最近线段后面.
		var _insertAt := points.size()
		if points.size() >= 2:
			# 记录当前找到的最近线段距离, 初始设一个很大的数.
			var _best := 1.0e9
			# 遍历相邻控制点组成的每条线段, 找离点击位置最近的一条.
			for _i in range(points.size() - 1):
				# 线段起点的画布坐标.
				var _a := WorldToCanvas(PATH_ROUTE.CellToWorld(points[_i]))
				# 线段终点的画布坐标.
				var _b := WorldToCanvas(PATH_ROUTE.CellToWorld(points[_i + 1]))
				# 求点击位置到该线段最近点的坐标.
				var _closest := Geometry2D.get_closest_point_to_segment(canvasPos, _a, _b)
				# 计算点击位置到线段的距离.
				var _dist := canvasPos.distance_to(_closest)
				if _dist < _best:
					_best = _dist
					_insertAt = _i + 1
		# 把新控制点插到目标位置, 并同步补齐或裁剪弯曲量数组.
		points.insert(_insertAt, _cellPos)
		bends.insert(maxi(_insertAt - 1, 0), 0.0)
		while bends.size() < points.size() - 1:
			bends.append(0.0)
		while bends.size() > points.size() - 1:
			bends.remove_at(bends.size() - 1)
		# 选中新插入的控制点并通知窗口刷新属性栏.
		selectedPoint = _insertAt
		selectedSeg = -1
		queue_redraw()
		Changed.emit()
		SelectionChanged.emit()

	## 在画布上点选控制点或线段, 优先命中控制点.
	func PickAt(canvasPos: Vector2) -> void:
		selectedPoint = -1
		selectedSeg = -1
		# 记录最近的控制点距离, 初始命中阈值为 10 像素.
		var _best := HIT_POINT
		# 遍历所有控制点, 找离点击位置最近且在命中范围内的点.
		for _i in range(points.size()):
			# 把控制点格坐标换成画布坐标.
			var _p := WorldToCanvas(PATH_ROUTE.CellToWorld(points[_i]))
			# 计算点击位置到控制点的距离.
			var _dist := canvasPos.distance_to(_p)
			if _dist <= _best:
				_best = _dist
				selectedPoint = _i
		if selectedPoint >= 0:
			drag = selectedPoint
			queue_redraw()
			SelectionChanged.emit()
			return
		# 没点到控制点就选线段, 按生效曲线判, 弧形段也能点中.
		var _bestSeg := HIT_LINE
		# 遍历每条线段, 按生效曲线判断点击位置是否落在附近.
		for _i in range(points.size() - 1):
			# 线段起点的画布坐标.
			var _a := WorldToCanvas(PATH_ROUTE.CellToWorld(points[_i]))
			# 线段终点的画布坐标.
			var _b := WorldToCanvas(PATH_ROUTE.CellToWorld(points[_i + 1]))
			# 求点击位置到该线段的最近点.
			var _closest := Geometry2D.get_closest_point_to_segment(canvasPos, _a, _b)
			# 计算点击位置到线段的距离.
			var _dist := canvasPos.distance_to(_closest)
			if _dist <= _bestSeg:
				_bestSeg = _dist
				selectedSeg = _i
		queue_redraw()
		SelectionChanged.emit()

	## 删除当前选中的控制点, 至少保留两个控制点并同步弯曲量数组.
	func DeleteSelectedPoint() -> void:
		if selectedPoint < 0 or selectedPoint >= points.size():
			return
		if points.size() <= 2:
			return
		# 移除选中控制点, 并删除其前方对应的弯曲量.
		points.remove_at(selectedPoint)
		if selectedPoint > 0 and selectedPoint - 1 < bends.size():
			bends.remove_at(selectedPoint - 1)
		else:
			bends.remove_at(0)
		while bends.size() < points.size() - 1:
			bends.append(0.0)
		# 清空选中状态并通知窗口刷新画布和属性栏.
		selectedPoint = -1
		selectedSeg = -1
		queue_redraw()
		Changed.emit()
		SelectionChanged.emit()
