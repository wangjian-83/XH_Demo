@tool
extends Window

## 轨迹预设窗口：在一张以"视野"为参照的画布上手工画路线。
##
## 交互（用户 11-03 口径）：
##   · 画布正中是视野边界，格子按等距投影画出来，点按格子存；
##   · 右键空白处加一个控制点，左键点选控制点后可拖动；
##   · 左键点一条线段选中它，右侧可以改成直线/弧线并调弯曲量；
##   · "平滑"对整条路线做一次样条平滑（可反复调，不丢控制点）；
##   · 一个节点可以有多条路径，运行时按随机抽一条。
##
## 记录层（用户 11-03：原来只能做一条，要能新建 N 条并浏览以往创建的）：
##   · 一条"记录"= 一套完整预设（名字 + 视野参数 + 若干条路径）；
##   · "增加"新建记录，顶部下拉浏览以往创建的记录，切换即整套装载；
##   · 保存时所有记录连同当前生效下标一起写回节点；运行时读的仍是顶层
##     （= 当前生效记录），老数据和运行时都不用改。
##
## 这里只负责编辑与产出数据，不碰运行时的鸟；保存后由 AiGraphPanel 写回节点属性。

const PATH_ROUTE := preload("res://Addons/AiGraph/PathRoute.gd")

## 写回载荷：{"records": [记录...], "active": 当前生效下标}。
## 每条记录：{"name", "view": [w, h], "zoom", "margin", "pick", "routes"}。
signal Applied(data: Dictionary)

const DEFAULT_VIEW := Vector2(1920.0, 1080.0)
const DEFAULT_ZOOM := 0.5
const DEFAULT_MARGIN := 2.0

var canvas: PathCanvas = null
var routePicker: OptionButton = null
var recordPicker: OptionButton = null
var viewW: SpinBox = null
var viewH: SpinBox = null
var zoomBox: SpinBox = null
var marginBox: SpinBox = null
var smoothBox: SpinBox = null
var pointX: SpinBox = null
var pointY: SpinBox = null
var segKind: OptionButton = null
var segBend: HSlider = null
var segBendLabel: Label = null
var hint: Label = null
var status: Label = null
var routes: Array = []
var pick := "random"
var viewPx := DEFAULT_VIEW
var zoom := DEFAULT_ZOOM
var margin := DEFAULT_MARGIN
var current := 0
# 记录库：routes/viewPx 等只是"当前记录"的 live 状态，进出都走 StoreRecord/LoadRecord。
var records: Array = []
var record := 0
var syncing := false


func _ready() -> void:
	title = "轨迹预设"
	size = Vector2i(1180, 780)
	BuildUi()
	close_requested.connect(hide)


# ------------------------------------------------------------------ 对外

## 打开并载入节点属性里的记录；老数据（顶层 routes）合成一条记录，不丢东西。
func OpenFor(props: Dictionary) -> void:
	var _action := PathAction(props)
	records = RecordsOf(_action)
	record = clampi(int(_action.get("record", 0)), 0, records.size() - 1)
	LoadRecord()
	# 第一次弹出居中显示；已经在屏上（比如又点了一次按钮）就提到最前，别让用户以为没反应。
	if visible:
		grab_focus()
	else:
		popup_centered(size)


## 找出节点里那个寻路任务动作；没有就返回空字典。
## Path（轨迹预设）节点和普通 State 都把 path 动作放在 actions[] 里，就从那里找。
func PathAction(props: Dictionary) -> Dictionary:
	if str(props.get("action", "")).to_lower() == "path":
		return props
	var _actions: Variant = props.get("actions", [])
	if _actions is Array:
		for _entry in _actions:
			if _entry is Dictionary:
				var _action: Dictionary = _entry
				if str(_action.get("action", "")).to_lower() == "path":
					return _action
	return {}


## 节点动作里的记录列表，保证至少一条。老数据（没有 records）把顶层字段合成一条记录。
func RecordsOf(action: Dictionary) -> Array:
	var _out: Array = []
	var _raw: Variant = action.get("records", [])
	if _raw is Array:
		for _entry in _raw:
			if _entry is Dictionary:
				_out.append(NormalizeRecord(_entry))
	if _out.is_empty():
		_out.append(NormalizeRecord({
			"name": "记录 1",
			"view": action.get("view", DEFAULT_VIEW),
			"zoom": action.get("zoom", DEFAULT_ZOOM),
			"margin": action.get("margin", DEFAULT_MARGIN),
			"pick": action.get("pick", "random"),
			"routes": action.get("routes", []),
		}))
	return _out


func NormalizeRecord(raw: Dictionary) -> Dictionary:
	var _view := Vec2Of(raw.get("view", DEFAULT_VIEW), DEFAULT_VIEW)
	var _zoom := maxf(float(raw.get("zoom", DEFAULT_ZOOM)), 0.05)
	var _margin := clampf(float(raw.get("margin", DEFAULT_MARGIN)), 0.0, 20.0)
	var _routes: Array = []
	var _rawRoutes: Variant = raw.get("routes", [])
	if _rawRoutes is Array:
		for _rawRoute in _rawRoutes:
			if _rawRoute is Dictionary:
				_routes.append(NormalizeRoute(_rawRoute, _view, _zoom, _margin))
	if _routes.is_empty():
		_routes.append(PATH_ROUTE.DefaultRoute(_view, _zoom, _margin))
	return {
		"name": str(raw.get("name", "")),
		"view": _view,
		"zoom": _zoom,
		"margin": _margin,
		"pick": "random",
		"routes": _routes,
	}


func NormalizeRoute(raw: Dictionary, view: Vector2, zoom: float, margin: float) -> Dictionary:
	var _points: Array = []
	var _rawPoints: Variant = raw.get("points", [])
	if _rawPoints is Array:
		for _point in _rawPoints:
			if _point is Array and (_point as Array).size() >= 2:
				var _pair: Array = _point
				_points.append([float(_pair[0]), float(_pair[1])])
	if _points.size() < 2:
		_points = PATH_ROUTE.DefaultRoute(view, zoom, margin)["points"]
	var _bends: Array = []
	var _rawBends: Variant = raw.get("bends", [])
	if _rawBends is Array:
		for _value in _rawBends:
			_bends.append(clampf(float(_value), -1.0, 1.0))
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
	var _margin := MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for _side in ["left", "right", "top", "bottom"]:
		_margin.add_theme_constant_override("margin_" + _side, 8)
	add_child(_margin)
	var _root := VBoxContainer.new()
	_margin.add_child(_root)

	# 记录条：一条记录 = 一套完整预设（视野参数 + 若干条路径）。
	# "增加"新建 N 条，下拉浏览以往创建的记录；删除受下限保护（至少留一条）。
	var _recBar := HBoxContainer.new()
	_root.add_child(_recBar)
	_recBar.add_child(MakeLabel("记录"))
	recordPicker = OptionButton.new()
	recordPicker.custom_minimum_size = Vector2(190, 0)
	recordPicker.item_selected.connect(OnRecordSelected)
	_recBar.add_child(recordPicker)
	var _addRecordBtn := MakeButton("增加", OnAddRecord)
	_addRecordBtn.tooltip_text = "新建一条记录（沿用当前视野参数）。以往创建的记录都在下拉里，可随时切回。"
	_recBar.add_child(_addRecordBtn)
	_recBar.add_child(MakeButton("删除记录", OnRemoveRecord))
	_recBar.add_child(VSeparator.new())
	var _recHint := MakeLabel("一条记录 = 一套完整预设；路径在记录内部，运行时抽当前记录里的路径。")
	_recHint.modulate = Color(0.62, 0.70, 0.80)
	_recBar.add_child(_recHint)

	var _bar := HBoxContainer.new()
	_root.add_child(_bar)
	_bar.add_child(MakeLabel("路径"))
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
	_bar.add_child(MakeLabel("缩放"))
	zoomBox = MakeSpin(0.1, 2.0, 0.05, DEFAULT_ZOOM)
	_bar.add_child(zoomBox)
	_bar.add_child(MakeLabel("外扩格"))
	marginBox = MakeSpin(0.0, 20.0, 0.5, DEFAULT_MARGIN)
	_bar.add_child(marginBox)
	for _box in [viewW, viewH, zoomBox, marginBox]:
		_box.value_changed.connect(OnViewChanged)

	_bar.add_child(VSeparator.new())
	_bar.add_child(MakeLabel("平滑"))
	smoothBox = MakeSpin(0.0, 1.0, 0.05, 0.0)
	smoothBox.value_changed.connect(OnSmoothChanged)
	_bar.add_child(smoothBox)
	_bar.add_child(MakeButton("平滑处理", OnSmoothPressed))

	var _body := HBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_child(_body)

	var _canvasScript := PathCanvas
	canvas = _canvasScript.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.custom_minimum_size = Vector2(760, 520)
	canvas.Changed.connect(OnCanvasChanged)
	canvas.SelectionChanged.connect(RefreshSide)
	_body.add_child(canvas)

	var _side := VBoxContainer.new()
	_side.custom_minimum_size = Vector2(230, 0)
	_body.add_child(_side)
	_side.add_child(MakeLabel("控制点"))
	_side.add_child(MakeLabel("格 X（视野中心为 0）"))
	pointX = MakeSpin(-200.0, 200.0, 0.05, 0.0)
	pointX.value_changed.connect(OnPointMoved)
	_side.add_child(pointX)
	_side.add_child(MakeLabel("格 Y"))
	pointY = MakeSpin(-200.0, 200.0, 0.05, 0.0)
	pointY.value_changed.connect(OnPointMoved)
	_side.add_child(pointY)
	_side.add_child(MakeButton("删除该控制点", OnDeletePoint))

	_side.add_child(HSeparator.new())
	_side.add_child(MakeLabel("线段"))
	segKind = OptionButton.new()
	segKind.add_item("直线")
	segKind.add_item("弧线")
	segKind.item_selected.connect(OnSegKind)
	_side.add_child(segKind)
	segBendLabel = MakeLabel("弯曲量 0.00")
	_side.add_child(segBendLabel)
	segBend = HSlider.new()
	segBend.min_value = -1.0
	segBend.max_value = 1.0
	segBend.step = 0.05
	segBend.value_changed.connect(OnSegBend)
	_side.add_child(segBend)

	_side.add_child(HSeparator.new())
	_side.add_child(MakeLabel("规则"))
	_side.add_child(MakeLabel("多条路径时"))
	var _pickBox := OptionButton.new()
	_pickBox.add_item("随机抽一条")
	_pickBox.disabled = true
	_side.add_child(_pickBox)
	hint = MakeLabel("右键空白处加控制点；左键点选控制点可拖动；Delete 删除。\n路径跟着视野走：镜头移动后仍在屏幕同一位置。")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_side.add_child(hint)

	var _foot := HBoxContainer.new()
	_root.add_child(_foot)
	status = MakeLabel("")
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.modulate = Color(0.75, 0.85, 0.95)
	_foot.add_child(status)
	_foot.add_child(MakeButton("保存到节点", OnApply))
	_foot.add_child(MakeButton("关闭", hide))


func MakeLabel(text: String) -> Label:
	var _label := Label.new()
	_label.text = text
	return _label


func MakeButton(text: String, callback: Callable) -> Button:
	var _button := Button.new()
	_button.text = text
	_button.pressed.connect(callback)
	return _button


func MakeSpin(minValue: float, maxValue: float, step: float, value: float) -> SpinBox:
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
	for _i in range(routes.size()):
		routePicker.add_item("路径 %d" % (_i + 1))
	if routePicker.item_count > 0:
		current = clampi(current, 0, routes.size() - 1)
		routePicker.select(current)
	viewW.value = viewPx.x
	viewH.value = viewPx.y
	zoomBox.value = zoom
	marginBox.value = margin
	syncing = false


func CurrentRoute() -> Dictionary:
	if routes.is_empty():
		return {}
	return routes[clampi(current, 0, routes.size() - 1)]


func LoadCurrent() -> void:
	var _route := CurrentRoute()
	if _route.is_empty() or canvas == null:
		return
	canvas.LoadRoute(_route, viewPx, zoom)
	syncing = true
	smoothBox.value = float(_route.get("smooth", 0.0))
	syncing = false
	canvas.queue_redraw()
	RefreshSide()


func StoreFromCanvas() -> void:
	var _route := CurrentRoute()
	if _route.is_empty() or canvas == null:
		return
	# 画布内部用 Vector2，存盘必须是 [x, y]：JSON 化之后才能被运行时读懂。
	var _points: Array = []
	for _cellPos in canvas.points:
		_points.append([_cellPos.x, _cellPos.y])
	_route["points"] = _points
	_route["bends"] = canvas.bends.duplicate(true)
	_route["smooth"] = canvas.smooth
	_route["anchor"] = "view"


# ------------------------------------------------------------------ 记录

## 顶部记录下拉 = 以往创建记录的浏览入口；文字带上路径数方便辨认是哪条。
func SyncRecordPicker() -> void:
	recordPicker.clear()
	for _i in range(records.size()):
		var _rec: Dictionary = records[_i]
		var _count: int = (_rec.get("routes", []) as Array).size()
		recordPicker.add_item("%s（%d 条路径）" % [str(_rec.get("name", "记录")), _count])
	if recordPicker.item_count > 0:
		recordPicker.select(clampi(record, 0, recordPicker.item_count - 1))


## 把界面上的 live 状态（画布路线 + 视野参数）存回当前记录。
func StoreRecord() -> void:
	if records.is_empty():
		return
	StoreFromCanvas()
	var _rec: Dictionary = records[clampi(record, 0, records.size() - 1)]
	_rec["routes"] = routes.duplicate(true)
	_rec["view"] = viewPx
	_rec["zoom"] = zoom
	_rec["margin"] = margin
	_rec["pick"] = pick


## 把当前记录读进 live 状态并刷新全部控件（路径下拉、视野参数、画布）。
func LoadRecord() -> void:
	if records.is_empty():
		return
	record = clampi(record, 0, records.size() - 1)
	var _rec: Dictionary = records[record]
	routes = (_rec.get("routes", []) as Array).duplicate(true)
	if routes.is_empty():
		routes.append(PATH_ROUTE.DefaultRoute(viewPx, zoom, margin))
	viewPx = Vec2Of(_rec.get("view", DEFAULT_VIEW), DEFAULT_VIEW)
	zoom = maxf(float(_rec.get("zoom", DEFAULT_ZOOM)), 0.05)
	margin = clampf(float(_rec.get("margin", DEFAULT_MARGIN)), 0.0, 20.0)
	pick = "random"
	SyncControls()
	LoadCurrent()


func OnRecordSelected(index: int) -> void:
	if syncing:
		return
	StoreRecord()
	record = index
	LoadRecord()
	SetStatus("已切到 %s。" % RecordName(record))


func OnAddRecord() -> void:
	StoreRecord()
	records.append(BlankRecord())
	record = records.size() - 1
	LoadRecord()
	SetStatus("已新建 %s（共 %d 条记录）。以往创建的记录都在下拉里，可随时切回。" % [
		RecordName(record), records.size()])


func OnRemoveRecord() -> void:
	if records.size() <= 1:
		SetStatus("至少要留一条记录。")
		return
	var _gone := RecordName(record)
	records.remove_at(record)
	record = clampi(record, 0, records.size() - 1)
	LoadRecord()
	SetStatus("已删除 %s，剩 %d 条记录。" % [_gone, records.size()])


## 新记录：沿用当前视野参数，路线给一条默认的（视野外 N 格横穿）。
func BlankRecord() -> Dictionary:
	return {
		"name": NextRecordName(),
		"view": viewPx,
		"zoom": zoom,
		"margin": margin,
		"pick": "random",
		"routes": [PATH_ROUTE.DefaultRoute(viewPx, zoom, margin)],
	}


func RecordName(index: int) -> String:
	if index < 0 or index >= records.size():
		return "记录"
	return str((records[index] as Dictionary).get("name", "记录"))


## 记录名自动编号：扫现有名字取最大号 + 1，删除后新建也不重号。
func NextRecordName() -> String:
	var _top := 0
	for _rec in records:
		var _text := str((_rec as Dictionary).get("name", ""))
		if _text.begins_with("记录 "):
			_top = maxi(_top, int(_text.trim_prefix("记录 ")))
	return "记录 %d" % (_top + 1)


# ------------------------------------------------------------------ 回调

func OnRouteSelected(index: int) -> void:
	StoreFromCanvas()
	current = index
	LoadCurrent()


func OnAddRoute() -> void:
	StoreFromCanvas()
	routes.append(PATH_ROUTE.DefaultRoute(viewPx, zoom, margin))
	current = routes.size() - 1
	SyncControls()
	LoadCurrent()


func OnRemoveRoute() -> void:
	if routes.size() <= 1:
		SetStatus("至少要留一条路径。")
		return
	routes.remove_at(clampi(current, 0, routes.size() - 1))
	current = clampi(current, 0, routes.size() - 1)
	SyncControls()
	LoadCurrent()


func OnViewChanged(_value: float) -> void:
	if syncing:
		return
	viewPx = Vector2(viewW.value, viewH.value)
	zoom = float(zoomBox.value)
	margin = float(marginBox.value)
	if canvas != null:
		canvas.viewPx = viewPx
		canvas.zoom = zoom
		canvas.queue_redraw()


func OnSmoothChanged(value: float) -> void:
	if syncing or canvas == null:
		return
	canvas.smooth = value
	canvas.queue_redraw()


## "平滑"按钮：把平滑强度推到 0.8，并立刻把结果画出来。
## 只改强度、不动控制点——再拉回 0 就回到原来的折线。
func OnSmoothPressed() -> void:
	if canvas == null:
		return
	syncing = true
	smoothBox.value = 0.8
	syncing = false
	canvas.smooth = 0.8
	canvas.queue_redraw()
	SetStatus("已平滑（拉平滑滑块到 0 可还原折线）。")


func OnCanvasChanged() -> void:
	StoreFromCanvas()
	RefreshSide()


func RefreshSide() -> void:
	if canvas == null:
		return
	syncing = true
	var _pointIndex: int = canvas.selectedPoint
	var _hasPoint := _pointIndex >= 0 and _pointIndex < canvas.points.size()
	pointX.editable = _hasPoint
	pointY.editable = _hasPoint
	if _hasPoint:
		var _cellPos: Vector2 = canvas.points[_pointIndex]
		pointX.value = _cellPos.x
		pointY.value = _cellPos.y
	var _segIndex: int = canvas.selectedSeg
	var _hasSeg := _segIndex >= 0 and _segIndex < canvas.bends.size()
	segKind.disabled = not _hasSeg
	segBend.editable = _hasSeg
	if _hasSeg:
		var _bend := float(canvas.bends[_segIndex])
		segKind.select(0 if absf(_bend) < 0.001 else 1)
		segBend.value = _bend
		segBendLabel.text = "弯曲量 %.2f" % _bend
	else:
		segBendLabel.text = "弯曲量 —"
	syncing = false


func OnPointMoved(_value: float) -> void:
	if syncing or canvas == null or canvas.selectedPoint < 0:
		return
	if canvas.selectedPoint >= canvas.points.size():
		return
	canvas.points[canvas.selectedPoint] = Vector2(pointX.value, pointY.value)
	canvas.queue_redraw()
	StoreFromCanvas()


func OnDeletePoint() -> void:
	if canvas == null:
		return
	canvas.DeleteSelectedPoint()


func OnSegKind(index: int) -> void:
	if syncing or canvas == null:
		return
	var _segIndex: int = canvas.selectedSeg
	if _segIndex < 0 or _segIndex >= canvas.bends.size():
		return
	canvas.bends[_segIndex] = 0.0 if index == 0 else (0.35 if float(canvas.bends[_segIndex]) == 0.0 else canvas.bends[_segIndex])
	canvas.queue_redraw()
	StoreFromCanvas()
	RefreshSide()


func OnSegBend(value: float) -> void:
	if syncing or canvas == null:
		return
	var _segIndex: int = canvas.selectedSeg
	if _segIndex < 0 or _segIndex >= canvas.bends.size():
		return
	canvas.bends[_segIndex] = value
	segBendLabel.text = "弯曲量 %.2f" % value
	canvas.queue_redraw()
	StoreFromCanvas()


func OnApply() -> void:
	# 窗口没经过 OpenFor（理论上不会发生）也能兜底：live 状态合成一条记录再存。
	if records.is_empty():
		var _blank := BlankRecord()
		_blank["routes"] = []
		records.append(_blank)
	StoreRecord()
	var _records: Array = []
	for _rec in records:
		var _entry: Dictionary = _rec
		var _routes: Array = []
		for _route in (_entry.get("routes", []) as Array):
			_routes.append({
				"anchor": str(_route.get("anchor", "view")),
				"smooth": clampf(float(_route.get("smooth", 0.0)), 0.0, 1.0),
				"points": (_route.get("points", []) as Array).duplicate(true),
				"bends": (_route.get("bends", []) as Array).duplicate(true),
			})
		if _routes.is_empty():
			continue
		var _view := Vec2Of(_entry.get("view", DEFAULT_VIEW), DEFAULT_VIEW)
		_records.append({
			"name": str(_entry.get("name", "")),
			"view": [_view.x, _view.y],
			"zoom": float(_entry.get("zoom", DEFAULT_ZOOM)),
			"margin": float(_entry.get("margin", DEFAULT_MARGIN)),
			"pick": str(_entry.get("pick", "random")),
			"routes": _routes,
		})
	if _records.is_empty():
		SetStatus("没有可保存的记录。")
		return
	var _active := clampi(record, 0, _records.size() - 1)
	Applied.emit({"records": _records, "active": _active})
	SetStatus("已写回节点：共 %d 条记录，当前生效第 %d 条（记得在面板上点“应用修改”或直接保存文件）。" % [
		_records.size(), _active + 1])


func SetStatus(text: String) -> void:
	if status != null:
		status.text = text


func Vec2Of(value: Variant, fallback: Vector2) -> Vector2:
	if value is Array and (value as Array).size() >= 2:
		var _pair: Array = value
		return Vector2(float(_pair[0]), float(_pair[1]))
	if value is Vector2:
		return value
	return fallback


# ================================================================== 画布

class PathCanvas extends Control:
	## 内嵌类看不见外层的常量，几何换算要在这里再引一次。
	const PATH_ROUTE := preload("res://Addons/AiGraph/PathRoute.gd")

	signal Changed
	signal SelectionChanged

	var points: Array = []
	var bends: Array = []
	var smooth := 0.0
	var viewPx := Vector2(1920.0, 1080.0)
	var zoom := 0.5
	var selectedPoint := -1
	var selectedSeg := -1

	var drag := -1
	const HIT_POINT := 10.0
	const HIT_LINE := 8.0

	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_STOP
		clip_contents = true

	func LoadRoute(route: Dictionary, newView: Vector2, newZoom: float) -> void:
		points = []
		var _rawPoints: Variant = route.get("points", [])
		if _rawPoints is Array:
			for _point in _rawPoints:
				if _point is Array and (_point as Array).size() >= 2:
					var _pair: Array = _point
					points.append(Vector2(float(_pair[0]), float(_pair[1])))
		bends = []
		var _rawBends: Variant = route.get("bends", [])
		if _rawBends is Array:
			for _value in _rawBends:
				bends.append(clampf(float(_value), -1.0, 1.0))
		while bends.size() < maxi(points.size() - 1, 0):
			bends.append(0.0)
		smooth = clampf(float(route.get("smooth", 0.0)), 0.0, 1.0)
		viewPx = newView
		zoom = newZoom
		selectedPoint = -1
		selectedSeg = -1
		queue_redraw()

	# ---------------------------------------------------------- 坐标

	func ViewWorld() -> Vector2:
		return viewPx / maxf(zoom, 0.01)

	## 世界像素 -> 画布：视野框占画布的 1/1.5，四周留出画 "外扩格" 的余地。
	func Scale() -> float:
		var _world := ViewWorld()
		if _world.x <= 1.0 or _world.y <= 1.0:
			return 1.0
		return minf(size.x / (_world.x * 1.5), size.y / (_world.y * 1.5))

	func Center() -> Vector2:
		return size * 0.5

	func WorldToCanvas(worldPos: Vector2) -> Vector2:
		return Center() + worldPos * Scale()

	func CanvasToWorld(canvasPos: Vector2) -> Vector2:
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

	## 等距格网：两组斜线。太密看不清，所以每 5 格一条亮的、每格一条极淡的。
	func DrawGrid() -> void:
		var _a := Vector2(PATH_ROUTE.CELL.x, PATH_ROUTE.CELL.y)
		var _b := Vector2(-PATH_ROUTE.CELL.x, PATH_ROUTE.CELL.y)
		var _s := Scale()
		var _span := 4000.0
		for _i in range(-40, 41):
			var _through := _b * float(_i)
			var _color := Color(1, 1, 1, 0.12 if _i % 5 == 0 else 0.04)
			draw_line(WorldToCanvas(_through - _a * _span), WorldToCanvas(_through + _a * _span), _color, 1.0)
			_through = _a * float(_i)
			draw_line(WorldToCanvas(_through - _b * _span), WorldToCanvas(_through + _b * _span), _color, 1.0)
		# 视野中心
		draw_circle(WorldToCanvas(Vector2.ZERO), 3.0, Color(0.9, 0.9, 0.9, 0.5))

	func DrawViewBox() -> void:
		var _half := ViewWorld() * 0.5
		var _topLeft := WorldToCanvas(-_half)
		var _box := Rect2(_topLeft, ViewWorld() * Scale())
		draw_rect(_box, Color(0.35, 0.65, 1.0, 0.10))
		draw_rect(_box, Color(0.45, 0.75, 1.0, 0.85), false, 2.0)
		var _font := ThemeDB.fallback_font
		var _fontSize := get_theme_default_font_size()
		draw_string(_font, _topLeft + Vector2(8, 18), "视野 %d×%d" % [int(viewPx.x), int(viewPx.y)],
			HORIZONTAL_ALIGNMENT_LEFT, -1, _fontSize, Color(0.75, 0.88, 1.0))

	func DrawPath() -> void:
		if points.size() < 2:
			return
		# 原始折线（淡）
		var _control := PackedVector2Array()
		for _cellPos in points:
			_control.append(WorldToCanvas(PATH_ROUTE.CellToWorld(_cellPos)))
		draw_polyline(_control, Color(1, 1, 1, 0.18), 1.0)
		# 生效曲线：每段弯曲 + 整体平滑
		var _worldPts: PackedVector2Array = PATH_ROUTE.RoutePoints(points, bends, smooth)
		var _canvasPts := PackedVector2Array()
		for _worldPos in _worldPts:
			_canvasPts.append(WorldToCanvas(_worldPos))
		if _canvasPts.size() >= 2:
			draw_polyline(_canvasPts, Color(1.0, 0.82, 0.35), 2.0)
		# 选中线段高亮
		if selectedSeg >= 0 and selectedSeg < points.size() - 1:
			var _a := WorldToCanvas(PATH_ROUTE.CellToWorld(points[selectedSeg]))
			var _b := WorldToCanvas(PATH_ROUTE.CellToWorld(points[selectedSeg + 1]))
			draw_line(_a, _b, Color(1.0, 0.45, 0.35, 0.9), 3.0)

	func DrawPoints() -> void:
		var _font := ThemeDB.fallback_font
		var _fontSize := get_theme_default_font_size()
		for _i in range(points.size()):
			var _canvasPos := WorldToCanvas(PATH_ROUTE.CellToWorld(points[_i]))
			var _color := Color(0.95, 0.35, 0.7)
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
			var _mouse := event as InputEventMouseButton
			if _mouse.button_index == MOUSE_BUTTON_RIGHT and _mouse.pressed:
				AddPointAt(_mouse.position)
				accept_event()
				return
			if _mouse.button_index == MOUSE_BUTTON_LEFT and _mouse.pressed:
				grab_focus()
				PickAt(_mouse.position)
				accept_event()
				return
			if _mouse.button_index == MOUSE_BUTTON_LEFT and not _mouse.pressed:
				if drag >= 0:
					drag = -1
					accept_event()
				return
		elif event is InputEventMouseMotion:
			var _motion := event as InputEventMouseMotion
			if drag >= 0 and drag < points.size():
				points[drag] = PATH_ROUTE.WorldToCell(CanvasToWorld(_motion.position))
				queue_redraw()
				Changed.emit()
				SelectionChanged.emit()
				accept_event()
		elif event is InputEventKey:
			var _key := event as InputEventKey
			if _key.pressed and (_key.keycode == KEY_DELETE or _key.keycode == KEY_BACKSPACE):
				DeleteSelectedPoint()
				accept_event()

	## 右键：插在离点击位置最近的那一段后面；没选中就在末尾追加。
	func AddPointAt(canvasPos: Vector2) -> void:
		var _cellPos := PATH_ROUTE.WorldToCell(CanvasToWorld(canvasPos))
		var _insertAt := points.size()
		if points.size() >= 2:
			var _best := 1.0e9
			for _i in range(points.size() - 1):
				var _a := WorldToCanvas(PATH_ROUTE.CellToWorld(points[_i]))
				var _b := WorldToCanvas(PATH_ROUTE.CellToWorld(points[_i + 1]))
				var _closest := Geometry2D.get_closest_point_to_segment(canvasPos, _a, _b)
				var _dist := canvasPos.distance_to(_closest)
				if _dist < _best:
					_best = _dist
					_insertAt = _i + 1
		points.insert(_insertAt, _cellPos)
		bends.insert(maxi(_insertAt - 1, 0), 0.0)
		while bends.size() < points.size() - 1:
			bends.append(0.0)
		while bends.size() > points.size() - 1:
			bends.remove_at(bends.size() - 1)
		selectedPoint = _insertAt
		selectedSeg = -1
		queue_redraw()
		Changed.emit()
		SelectionChanged.emit()

	func PickAt(canvasPos: Vector2) -> void:
		selectedPoint = -1
		selectedSeg = -1
		var _best := HIT_POINT
		for _i in range(points.size()):
			var _p := WorldToCanvas(PATH_ROUTE.CellToWorld(points[_i]))
			var _dist := canvasPos.distance_to(_p)
			if _dist <= _best:
				_best = _dist
				selectedPoint = _i
		if selectedPoint >= 0:
			drag = selectedPoint
			queue_redraw()
			SelectionChanged.emit()
			return
		# 没点到控制点就选线段：按生效曲线判，弧形段也能点中。
		var _bestSeg := HIT_LINE
		for _i in range(points.size() - 1):
			var _a := WorldToCanvas(PATH_ROUTE.CellToWorld(points[_i]))
			var _b := WorldToCanvas(PATH_ROUTE.CellToWorld(points[_i + 1]))
			var _closest := Geometry2D.get_closest_point_to_segment(canvasPos, _a, _b)
			var _dist := canvasPos.distance_to(_closest)
			if _dist <= _bestSeg:
				_bestSeg = _dist
				selectedSeg = _i
		queue_redraw()
		SelectionChanged.emit()

	func DeleteSelectedPoint() -> void:
		if selectedPoint < 0 or selectedPoint >= points.size():
			return
		if points.size() <= 2:
			return
		points.remove_at(selectedPoint)
		if selectedPoint > 0 and selectedPoint - 1 < bends.size():
			bends.remove_at(selectedPoint - 1)
		else:
			bends.remove_at(0)
		while bends.size() < points.size() - 1:
			bends.append(0.0)
		selectedPoint = -1
		selectedSeg = -1
		queue_redraw()
		Changed.emit()
		SelectionChanged.emit()
