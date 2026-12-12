extends Window

## 飞鸟自定义进场轨迹的编辑器。
##
## 中间一块白框代表"当前屏幕"：在白框里点出来的是画面内的点，点到白框外就是画面外的点
## （起点放在白框外，鸟才会从屏幕外飞进来）。点的坐标存成**相对白框的比例**（0=左边/上边，
## 1=右边/下边，允许超出），进游戏时按当时的视野矩形换算成世界坐标，所以换分辨率/缩放后
## 轨迹仍然贴着画面同一位置。
##
## 连线有两种：折线（点之间直连）和曲线（按曲率平滑）。每条轨迹一个字典：
##   {"mode": "polyline"|"curve", "curve": 0.0~1.0, "points": [[nx,ny], ...]}

signal TrackSaved(track: Dictionary)

const PATH_TASK := preload("res://Assets/Scripts/Adventure/PathTask.gd")

const FRAME_ASPECT := 16.0 / 9.0
const MARGIN := 64.0
const HIT_RADIUS := 14.0

var track: Dictionary = {}
var canvas: Control = null
var modePicker: OptionButton = null
var curveSlider: HSlider = null
var countLabel: Label = null
var dragIndex := -1
## 当前选中的点：点一下选中（再按 Delete/Backspace 删它），拖动它时也保持选中。
var selectedIndex := -1
var pressedAt := Vector2.INF
var pendingAdd := false
var dragged := false


func _init() -> void:
	title = "飞行轨迹编辑"
	size = Vector2i(960, 640)
	min_size = Vector2i(720, 520)
	close_requested.connect(OnCancel)


## 打开时传入一条轨迹（或空字典 = 新画一条）。
func OpenWith(track: Dictionary) -> void:
	track = track.duplicate(true)
	if not (track.get("points", []) is Array):
		track["points"] = []
	dragIndex = -1
	selectedIndex = -1
	pendingAdd = false
	dragged = false
	SyncControls()
	if canvas != null:
		canvas.queue_redraw()
	popup_centered(size)


# ------------------------------------------------------------------ 界面

func _ready() -> void:
	var _root := VBoxContainer.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_theme_constant_override("separation", 8)
	add_child(_root)

	var _hint := Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.text = "白框 = 当前屏幕。左键点空白处加点，按住已有点可拖动；右键删最近的点。" \
		+ "起点放白框外，鸟才会从画面外飞进来。"
	_root.add_child(_hint)

	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 8)
	_root.add_child(_row)
	var _modeLabel := Label.new()
	_modeLabel.text = "连线"
	_row.add_child(_modeLabel)
	modePicker = OptionButton.new()
	modePicker.add_item("折线", 0)
	modePicker.add_item("曲线", 1)
	modePicker.item_selected.connect(func(_index: int) -> void:
		track["mode"] = "curve" if modePicker.selected == 1 else "polyline"
		SyncControls()
		canvas.queue_redraw())
	_row.add_child(modePicker)
	var _curveLabel := Label.new()
	_curveLabel.text = "曲率"
	_row.add_child(_curveLabel)
	curveSlider = HSlider.new()
	curveSlider.min_value = 0.0
	curveSlider.max_value = 1.0
	curveSlider.step = 0.05
	curveSlider.custom_minimum_size = Vector2(180, 0)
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

	var _buttons := HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_END
	_buttons.add_theme_constant_override("separation", 8)
	_root.add_child(_buttons)
	var _clearButton := Button.new()
	_clearButton.text = "清空"
	_clearButton.pressed.connect(func() -> void:
		track["points"] = []
		selectedIndex = -1
		SyncControls()
		canvas.queue_redraw())
	_buttons.add_child(_clearButton)
	var _cancelButton := Button.new()
	_cancelButton.text = "取消"
	_cancelButton.pressed.connect(OnCancel)
	_buttons.add_child(_cancelButton)
	var _saveButton := Button.new()
	_saveButton.text = "保存这条轨迹"
	_saveButton.pressed.connect(OnSave)
	_buttons.add_child(_saveButton)

	SyncControls()


func SyncControls() -> void:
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
	var _raw: Variant = track.get("points", [])
	return _raw if _raw is Array else []


## 白框（= 屏幕）在画布里的矩形：按 16:9 塞进画布，四周留 MARGIN 给画面外。
func FrameRect() -> Rect2:
	var _size := canvas.size
	var _avail := _size - Vector2(MARGIN, MARGIN) * 2.0
	if _avail.x <= 10.0 or _avail.y <= 10.0:
		return Rect2(Vector2.ZERO, _size)
	var _width := _avail.x
	var _height := _width / FRAME_ASPECT
	if _height > _avail.y:
		_height = _avail.y
		_width = _height * FRAME_ASPECT
	return Rect2((_size - Vector2(_width, _height)) * 0.5, Vector2(_width, _height))


## 归一化坐标 → 画布坐标（白框外也合法）。
func ToCanvas(norm: Vector2) -> Vector2:
	var _frame := FrameRect()
	return _frame.position + Vector2(norm.x * _frame.size.x, norm.y * _frame.size.y)


func ToNorm(pos: Vector2) -> Vector2:
	var _frame := FrameRect()
	if _frame.size.x <= 1.0 or _frame.size.y <= 1.0:
		return Vector2.ZERO
	return Vector2((pos.x - _frame.position.x) / _frame.size.x,
		(pos.y - _frame.position.y) / _frame.size.y)


func DrawCanvas() -> void:
	var _frame := FrameRect()
	canvas.draw_rect(Rect2(Vector2.ZERO, canvas.size), Color(0.07, 0.09, 0.12))
	canvas.draw_rect(_frame, Color(0.95, 0.97, 1.0), false, 2.0)
	canvas.draw_string(ThemeDB.fallback_font, _frame.position + Vector2(8, 18),
		"屏幕", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.75, 0.8, 0.88))
	var _points := Points()
	if _points.is_empty():
		return
	var _world := PackedVector2Array()
	for _raw in _points:
		if _raw is Array and (_raw as Array).size() >= 2:
			_world.append(ToCanvas(Vector2(float((_raw as Array)[0]), float((_raw as Array)[1]))))
	if _world.size() >= 2:
		var _drawPoints := _world
		if str(track.get("mode", "polyline")) == "curve":
			var _smoothed: PackedVector2Array = PATH_TASK.SmoothPath(
				_world, clampf(float(track.get("curve", 0.5)), 0.0, 1.0), 10.0)
			if _smoothed.size() >= 2:
				_drawPoints = _smoothed
		for _i in range(_drawPoints.size() - 1):
			canvas.draw_line(_drawPoints[_i], _drawPoints[_i + 1], Color(0.62, 0.82, 1.0), 2.0)
	for _i in range(_world.size()):
		var _color := Color(0.95, 0.85, 0.5)
		if _i == 0:
			_color = Color(0.5, 0.95, 0.6)
		elif _i == _world.size() - 1:
			_color = Color(1.0, 0.55, 0.5)
		canvas.draw_circle(_world[_i], 5.0, _color)
		if _i == selectedIndex:
			canvas.draw_arc(_world[_i], 10.0, 0.0, TAU, 24, Color(1, 1, 1, 0.95), 2.0)
		canvas.draw_string(ThemeDB.fallback_font, _world[_i] + Vector2(8, 4),
			str(_i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, _color)


func OnCanvasInput(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var _mouse := event as InputEventMouseButton
		if _mouse.button_index == MOUSE_BUTTON_RIGHT and _mouse.pressed:
			RemoveNearest(_mouse.position)
			canvas.accept_event()
			return
		if _mouse.button_index != MOUSE_BUTTON_LEFT:
			return
		if _mouse.pressed:
			canvas.grab_focus()
			pressedAt = _mouse.position
			dragged = false
			pendingAdd = false
			dragIndex = Nearest(_mouse.position)
			if dragIndex >= 0:
				selectedIndex = dragIndex
				canvas.queue_redraw()
			else:
				pendingAdd = true
		else:
			var _moved := _mouse.position.distance_to(pressedAt)
			if dragIndex >= 0:
				dragIndex = -1
			elif pendingAdd and _moved < 6.0:
				AddPoint(_mouse.position)
			pendingAdd = false
			dragged = false
		canvas.accept_event()
	elif event is InputEventMouseMotion and dragIndex >= 0:
		var _motion := event as InputEventMouseMotion
		if _motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			var _points := Points()
			if dragIndex < _points.size():
				dragged = true
				var _norm := ToNorm(_motion.position)
				_points[dragIndex] = [_norm.x, _norm.y]
				track["points"] = _points
				canvas.queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if not (event is InputEventKey):
		return
	var _key := event as InputEventKey
	if not _key.pressed or _key.echo:
		return
	if _key.keycode == KEY_DELETE or _key.keycode == KEY_BACKSPACE:
		if DeleteSelected():
			get_viewport().set_input_as_handled()


## 删掉当前选中的点；没选中返回 false（右键删最近点走另一条）。
func DeleteSelected() -> bool:
	if selectedIndex < 0:
		return false
	var _points := Points()
	if selectedIndex >= _points.size():
		selectedIndex = -1
		return false
	_points.remove_at(selectedIndex)
	track["points"] = _points
	selectedIndex = mini(selectedIndex, _points.size() - 1)
	SyncControls()
	canvas.queue_redraw()
	return true


func AddPoint(pos: Vector2) -> void:
	var _norm := ToNorm(pos)
	var _points := Points()
	_points.append([_norm.x, _norm.y])
	track["points"] = _points
	selectedIndex = _points.size() - 1
	SyncControls()
	canvas.queue_redraw()


func Nearest(pos: Vector2) -> int:
	var _points := Points()
	var _best := -1
	var _bestDist := HIT_RADIUS
	for _i in range(_points.size()):
		var _raw: Variant = _points[_i]
		if not (_raw is Array) or (_raw as Array).size() < 2:
			continue
		var _at := ToCanvas(Vector2(float((_raw as Array)[0]), float((_raw as Array)[1])))
		var _dist := _at.distance_to(pos)
		if _dist <= _bestDist:
			_bestDist = _dist
			_best = _i
	return _best


func RemoveNearest(pos: Vector2) -> void:
	var _index := Nearest(pos)
	if _index < 0:
		return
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
	var _points := Points()
	if _points.size() < 2:
		return
	var _out := {
		"mode": "curve" if str(track.get("mode", "polyline")) == "curve" else "polyline",
		"curve": clampf(float(track.get("curve", 0.5)), 0.0, 1.0),
		"points": _points.duplicate(true),
	}
	TrackSaved.emit(_out)
	hide()


func OnCancel() -> void:
	hide()
