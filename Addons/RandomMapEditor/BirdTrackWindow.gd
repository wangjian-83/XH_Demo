extends Window

## 飞鸟自定义进场轨迹的编辑器.
##
## 中间一块白框代表"当前屏幕", 在白框里点出来的是画面内的点, 点到白框外就是画面外的点
## (起点放在白框外, 鸟才会从屏幕外飞进来). 点的坐标存成相对白框的比例 (0 是左边/上边,
## 1 是右边/下边, 允许超出), 进游戏时按当时的视野矩形换算成世界坐标, 所以换分辨率/缩放后
## 轨迹仍然贴着画面同一位置.
##
## 连线有两种, 折线 (点之间直连) 和曲线 (按曲率平滑). 每条轨迹一个字典, 字段如下.
##   {"mode", "curve", "points"} 三个字段, mode 取 "polyline" 或 "curve", curve 范围 0.0 到 1.0, points 是 [[nx,ny], ...]

signal TrackSaved(track: Dictionary)

# 轨迹平滑函数所在脚本, 曲线模式复用游戏里的 PathTask.SmoothPath.
const PATH_TASK := preload("res://Assets/Scripts/Adventure/PathTask.gd")

# 白色屏幕框固定 16 比 9 宽高比.
const FRAME_ASPECT := 16.0 / 9.0
# 画布四周留给屏幕外区域的边距像素.
const MARGIN := 64.0
# 鼠标点到轨迹点的命中半径像素.
const HIT_RADIUS := 14.0

# 当前编辑的轨迹数据, 含 mode, curve, points.
var track: Dictionary = {}
# 自绘轨迹的画布控件.
var canvas: Control = null
# 连线方式下拉框, 折线或曲线.
var modePicker: OptionButton = null
# 曲线曲率滑块.
var curveSlider: HSlider = null
# 显示当前点数的小标签.
var countLabel: Label = null
# 正在拖动的点序号, 负数表示没在拖.
var dragIndex := -1
## 当前选中的点, 点一下选中 (再按 Delete 或 Backspace 删它), 拖动它时也保持选中.
var selectedIndex := -1
# 鼠标按下时的画布坐标, 用来判断是否算点击.
var pressedAt := Vector2.INF
# 按下时落在空白处, 松开后可能加点.
var pendingAdd := false
# 本次按住是否真的拖动过点.
var dragged := false


# 初始化窗口标题, 尺寸和关闭按钮行为.
func _init() -> void:
	title = "飞行轨迹编辑"
	size = Vector2i(960, 640)
	min_size = Vector2i(720, 520)
	close_requested.connect(OnCancel)


## 打开时传入一条轨迹 (或空字典代表新画一条).
func OpenWith(track: Dictionary) -> void:
	# 复制一份轨迹数据再编辑, 避免改到外部传入的字典.
	track = track.duplicate(true)
	if not (track.get("points", []) is Array):
		track["points"] = []
	dragIndex = -1
	selectedIndex = -1
	pendingAdd = false
	dragged = false
	# 刷新界面控件后把窗口居中弹出.
	SyncControls()
	if canvas != null:
		canvas.queue_redraw()
	popup_centered(size)


# ------------------------------------------------------------------ 界面

func _ready() -> void:
	# 根竖排容器, 铺满整个窗口.
	var _root := VBoxContainer.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_theme_constant_override("separation", 8)
	add_child(_root)

	# 顶部操作提示文字.
	var _hint := Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.text = "白框 = 当前屏幕。左键点空白处加点，按住已有点可拖动；右键删最近的点。" \
		+ "起点放白框外，鸟才会从画面外飞进来。"
	_root.add_child(_hint)

	# 顶部横排, 包含连线方式, 曲率滑块和点数标签.
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 8)
	_root.add_child(_row)
	# 连线方式标签.
	var _modeLabel := Label.new()
	_modeLabel.text = "连线"
	_row.add_child(_modeLabel)
	# 连线方式下拉框, 切换时写回 track 的 mode 并刷新画布.
	modePicker = OptionButton.new()
	modePicker.add_item("折线", 0)
	modePicker.add_item("曲线", 1)
	modePicker.item_selected.connect(func(_index: int) -> void:
		track["mode"] = "curve" if modePicker.selected == 1 else "polyline"
		SyncControls()
		canvas.queue_redraw())
	_row.add_child(modePicker)
	# 曲率标签.
	var _curveLabel := Label.new()
	_curveLabel.text = "曲率"
	_row.add_child(_curveLabel)
	# 曲率滑块, 只在曲线模式下可调, 范围 0 到 1.
	curveSlider = HSlider.new()
	curveSlider.min_value = 0.0
	curveSlider.max_value = 1.0
	curveSlider.step = 0.05
	curveSlider.custom_minimum_size = Vector2(180, 0)
	# 曲率变化时写回轨迹数据并请求重绘画布.
	curveSlider.value_changed.connect(func(value: float) -> void:
		track["curve"] = value
		canvas.queue_redraw())
	_row.add_child(curveSlider)
	countLabel = Label.new()
	_row.add_child(countLabel)

	canvas = Control.new()
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.clip_contents = true
	canvas.focus_mode = Control.FOCUS_ALL
	canvas.draw.connect(DrawCanvas)
	canvas.gui_input.connect(OnCanvasInput)
	_root.add_child(canvas)

	# 底部按钮横排.
	var _buttons := HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_END
	_buttons.add_theme_constant_override("separation", 8)
	_root.add_child(_buttons)
	# 清空全部点的按钮.
	var _clearButton := Button.new()
	_clearButton.text = "清空"
	_clearButton.pressed.connect(func() -> void:
		track["points"] = []
		selectedIndex = -1
		SyncControls()
		canvas.queue_redraw())
	_buttons.add_child(_clearButton)
	# 取消并关闭窗口的按钮.
	var _cancelButton := Button.new()
	_cancelButton.text = "取消"
	_cancelButton.pressed.connect(OnCancel)
	_buttons.add_child(_cancelButton)
	# 保存轨迹并通知外部的按钮.
	var _saveButton := Button.new()
	_saveButton.text = "保存这条轨迹"
	_saveButton.pressed.connect(OnSave)
	_buttons.add_child(_saveButton)

	SyncControls()


# 把轨迹数据同步到下拉框, 滑块和点数标签.
func SyncControls() -> void:
	# 当前是否为曲线模式.
	var _curveMode := str(track.get("mode", "polyline")) == "curve"
	if modePicker != null:
		modePicker.select(1 if _curveMode else 0)
	if curveSlider != null:
		curveSlider.editable = _curveMode
		curveSlider.value = float(track.get("curve", 0.5))
	if countLabel != null:
		countLabel.text = "点：%d" % Points().size()


# ------------------------------------------------------------------ 画布

func Points() -> Array:
	# 取出轨迹点原始数据.
	var _raw: Variant = track.get("points", [])
	return _raw if _raw is Array else []


## 白框 (即屏幕) 在画布里的矩形, 按 16 比 9 塞进画布, 四周留 MARGIN 给画面外.
func FrameRect() -> Rect2:
	# 画布当前尺寸.
	var _size := canvas.size
	# 扣掉四周边距后的可用区域.
	var _avail := _size - Vector2(MARGIN, MARGIN) * 2.0
	if _avail.x <= 10.0 or _avail.y <= 10.0:
		return Rect2(Vector2.ZERO, _size)
	# 按可用宽度试算屏幕框宽度.
	var _width := _avail.x
	# 按 16 比 9 算出对应高度.
	var _height := _width / FRAME_ASPECT
	if _height > _avail.y:
		_height = _avail.y
		_width = _height * FRAME_ASPECT
	return Rect2((_size - Vector2(_width, _height)) * 0.5, Vector2(_width, _height))


## 比例坐标转成画布坐标 (白框外也合法).
func ToCanvas(norm: Vector2) -> Vector2:
	# 取得屏幕框矩形.
	var _frame := FrameRect()
	return _frame.position + Vector2(norm.x * _frame.size.x, norm.y * _frame.size.y)


# 画布坐标转成相对白框的比例坐标.
func ToNorm(pos: Vector2) -> Vector2:
	# 取得屏幕框矩形.
	var _frame := FrameRect()
	if _frame.size.x <= 1.0 or _frame.size.y <= 1.0:
		return Vector2.ZERO
	return Vector2((pos.x - _frame.position.x) / _frame.size.x,
		(pos.y - _frame.position.y) / _frame.size.y)


# 重绘整块画布, 包括背景, 白框, 连线和轨迹点.
func DrawCanvas() -> void:
	# 取得屏幕框矩形.
	var _frame := FrameRect()
	canvas.draw_rect(Rect2(Vector2.ZERO, canvas.size), Color(0.07, 0.09, 0.12))
	canvas.draw_rect(_frame, Color(0.95, 0.97, 1.0), false, 2.0)
	canvas.draw_string(ThemeDB.fallback_font, _frame.position + Vector2(8, 18),
		"屏幕", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.75, 0.8, 0.88))
	# 取出轨迹点列表.
	var _points := Points()
	if _points.is_empty():
		return
	# 各点换算成画布坐标后的集合.
	var _world := PackedVector2Array()
	# 遍历每个原始点, 合法就转成画布坐标.
	for _raw in _points:
		if _raw is Array and (_raw as Array).size() >= 2:
			_world.append(ToCanvas(Vector2(float((_raw as Array)[0]), float((_raw as Array)[1]))))
	if _world.size() >= 2:
		# 默认按折线画, 曲线模式会替换成平滑点.
		var _drawPoints := _world
		if str(track.get("mode", "polyline")) == "curve":
			# 调用游戏内轨迹平滑函数生成曲线点.
			var _smoothed: PackedVector2Array = PATH_TASK.SmoothPath(
				_world, clampf(float(track.get("curve", 0.5)), 0.0, 1.0), 10.0)
			if _smoothed.size() >= 2:
				_drawPoints = _smoothed
		# 逐段画出连线.
		for _i in range(_drawPoints.size() - 1):
			canvas.draw_line(_drawPoints[_i], _drawPoints[_i + 1], Color(0.62, 0.82, 1.0), 2.0)
	# 逐点画出圆点和序号.
	for _i in range(_world.size()):
		# 普通点用淡黄色, 首尾点另行着色.
		var _color := Color(0.95, 0.85, 0.5)
		if _i == 0:
			_color = Color(0.5, 0.95, 0.6)
		elif _i == _world.size() - 1:
			_color = Color(1.0, 0.55, 0.5)
		# 画出圆点, 选中时加白色高亮圈, 旁边标出点的序号.
		canvas.draw_circle(_world[_i], 5.0, _color)
		if _i == selectedIndex:
			canvas.draw_arc(_world[_i], 10.0, 0.0, TAU, 24, Color(1, 1, 1, 0.95), 2.0)
		canvas.draw_string(ThemeDB.fallback_font, _world[_i] + Vector2(8, 4),
			str(_i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, _color)


# 处理画布上的鼠标按下, 松开和拖动.
func OnCanvasInput(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		# 转成鼠标按键事件.
		var _mouse := event as InputEventMouseButton
		# 右键按下时删掉离点击位置最近的点.
		if _mouse.button_index == MOUSE_BUTTON_RIGHT and _mouse.pressed:
			RemoveNearest(_mouse.position)
			canvas.accept_event()
			return
		if _mouse.button_index != MOUSE_BUTTON_LEFT:
			return
		# 左键按下时记下位置, 命中已有点就选中它, 否则标记待加点.
		if _mouse.pressed:
			canvas.grab_focus()
			pressedAt = _mouse.position
			dragged = false
			pendingAdd = false
			# 找按下位置附近已有点的序号.
			dragIndex = Nearest(_mouse.position)
			if dragIndex >= 0:
				selectedIndex = dragIndex
				canvas.queue_redraw()
			else:
				pendingAdd = true
		else:
			# 从按下到松开移动了多远.
			var _moved := _mouse.position.distance_to(pressedAt)
			if dragIndex >= 0:
				dragIndex = -1
			elif pendingAdd and _moved < 6.0:
				AddPoint(_mouse.position)
			pendingAdd = false
			dragged = false
		canvas.accept_event()
	elif event is InputEventMouseMotion and dragIndex >= 0:
		# 转成鼠标移动事件.
		var _motion := event as InputEventMouseMotion
		if _motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			# 取出轨迹点列表.
			var _points := Points()
			if dragIndex < _points.size():
				dragged = true
				# 把鼠标位置转成比例坐标.
				var _norm := ToNorm(_motion.position)
				_points[dragIndex] = [_norm.x, _norm.y]
				track["points"] = _points
				canvas.queue_redraw()


# 窗口可见时处理 Delete 和 Backspace 删除选中点.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if not (event is InputEventKey):
		return
	# 转成键盘事件.
	var _key := event as InputEventKey
	if not _key.pressed or _key.echo:
		return
	if _key.keycode == KEY_DELETE or _key.keycode == KEY_BACKSPACE:
		if DeleteSelected():
			get_viewport().set_input_as_handled()


## 删掉当前选中的点, 没选中返回 false (右键删最近点走另一条).
func DeleteSelected() -> bool:
	if selectedIndex < 0:
		return false
	# 取出轨迹点列表.
	var _points := Points()
	if selectedIndex >= _points.size():
		selectedIndex = -1
		return false
	# 删掉选中点后把选中序号收拢到有效范围并刷新.
	_points.remove_at(selectedIndex)
	track["points"] = _points
	selectedIndex = mini(selectedIndex, _points.size() - 1)
	SyncControls()
	canvas.queue_redraw()
	return true


# 在画布坐标处追加一个轨迹点并选中它.
func AddPoint(pos: Vector2) -> void:
	# 转成相对白框的比例坐标.
	var _norm := ToNorm(pos)
	# 取出轨迹点列表.
	var _points := Points()
	_points.append([_norm.x, _norm.y])
	track["points"] = _points
	selectedIndex = _points.size() - 1
	SyncControls()
	canvas.queue_redraw()


# 找离给定位置最近且在命中半径内的点.
func Nearest(pos: Vector2) -> int:
	# 取出轨迹点列表.
	var _points := Points()
	# 最近点的序号, 小于 0 表示没找到.
	var _best := -1
	# 初始命中半径为上限.
	var _bestDist := HIT_RADIUS
	# 逐个点算距离.
	for _i in range(_points.size()):
		# 当前点的原始数据.
		var _raw: Variant = _points[_i]
		if not (_raw is Array) or (_raw as Array).size() < 2:
			continue
		# 当前点在画布上的位置.
		var _at := ToCanvas(Vector2(float((_raw as Array)[0]), float((_raw as Array)[1])))
		# 到目标位置的距离.
		var _dist := _at.distance_to(pos)
		if _dist <= _bestDist:
			_bestDist = _dist
			_best = _i
	return _best


# 右键删除离点击位置最近的点.
func RemoveNearest(pos: Vector2) -> void:
	# 先找到最近点序号.
	var _index := Nearest(pos)
	if _index < 0:
		return
	# 取出轨迹点列表.
	var _points := Points()
	_points.remove_at(_index)
	track["points"] = _points
	if selectedIndex == _index:
		selectedIndex = -1
	elif selectedIndex > _index:
		selectedIndex -= 1
	SyncControls()
	canvas.queue_redraw()


# ------------------------------------------------------------------ 结果

func OnSave() -> void:
	# 取出轨迹点列表.
	var _points := Points()
	if _points.size() < 2:
		return
	# 打包成干净的轨迹字典发给外部.
	var _out := {
		"mode": "curve" if str(track.get("mode", "polyline")) == "curve" else "polyline",
		"curve": clampf(float(track.get("curve", 0.5)), 0.0, 1.0),
		"points": _points.duplicate(true),
	}
	TrackSaved.emit(_out)
	hide()


# 取消编辑, 直接隐藏窗口.
func OnCancel() -> void:
	hide()
