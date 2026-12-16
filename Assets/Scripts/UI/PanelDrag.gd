extends Node

# 通用面板拖拽: 四条边条拖 target, 面板夹在 bounds 内, 角色/设置/队伍面板共用 .
# 传了 save_key 时会顺带记住位置，setup 时恢复，松手时存盘。

# 一次拖拽松手后发出 .
signal DragEnded

# 被拖动的面板 .
var targetPanel: Control = null
# 参与夹取的参考面板 .
var rectPanel: Control = null
# 夹取边界 .
var boundsPanel: Control = null
# 是否正在拖拽 .
var dragging := false
# 拖拽偏移 .
var dragOffset := Vector2.ZERO
# 是否已经拖动过 .
var Dragged := false
# 位置存档键, 空表示不记位置 .
var saveKey := ""
# 是否从存档恢复过位置 .
var restored := false


# 接边条信号并尝试恢复位置 .
func Setup(target: Control, rect: Control, bounds: Control, handles: Array,
		saveKey := "") -> void:
	targetPanel = target
	rectPanel = rect
	boundsPanel = bounds
	self.saveKey = saveKey
	# 给每条能收输入的边条接上拖拽回调
	for _handle in handles:
		if _handle is Control:
			(_handle as Control).gui_input.connect(OnHandleInput)
	RestorePosition()


# 是否有可用位置, 恢复过或拖过 .
func HasPosition() -> bool:
	return restored or Dragged


# 主动存盘。没有存档键或还没进游戏时跳过。
func SaveNow() -> void:
	if saveKey.is_empty() or targetPanel == null:
		return
	# 取存档服务，没进游戏就不存盘。
	var _saves := LiveSaves()
	if _saves == null:
		return
	_saves.SetValue(saveKey, [targetPanel.position.x, targetPanel.position.y])


# 从存档恢复位置并延后夹取 .
func RestorePosition() -> void:
	if saveKey.is_empty() or targetPanel == null:
		return
	# 取存档服务, 没进游戏就不恢复
	var _saves := LiveSaves()
	if _saves == null:
		return
	# 读出上次保存的坐标数组
	var _raw: Variant = _saves.GetValue(saveKey, null)
	if _raw is Array and (_raw as Array).size() == 2:
		targetPanel.position = Vector2(float(_raw[0]), float(_raw[1]))
		restored = true
		# 延后夹取, 面板刚挂上时父级布局可能还没完成 .
		call_deferred("ClampIntoView")


# 只在真正 boot 过的游戏里读写存档 .
func LiveSaves() -> Variant:
	if not is_instance_valid(Kernel):
		return null
	if Kernel.ActiveModules().is_empty():
		return null
	return Kernel.Saves


# 把面板夹回可视区 .
func ClampIntoView() -> void:
	if targetPanel == null or rectPanel == null or boundsPanel == null:
		return
	# 面板当前全局矩形
	var _rect := rectPanel.get_global_rect()
	# 可用边界全局矩形
	var _bounds := boundsPanel.get_global_rect()
	# 面板左上角允许的最大坐标
	var _maxPos := _bounds.end - _rect.size
	_maxPos.x = maxf(_maxPos.x, _bounds.position.x)
	_maxPos.y = maxf(_maxPos.y, _bounds.position.y)
	# 夹取后的目标左上角, 再换算成位移
	var _clamped := _rect.position.clamp(_bounds.position, _maxPos)
	targetPanel.position += _clamped - _rect.position


# 处理边条拖拽输入，松手时存盘并发信号。
func OnHandleInput(event: InputEvent) -> void:
	# 只处理鼠标事件
	var _mouse := event as InputEventMouse
	if _mouse == null or targetPanel == null:
		return
	if _mouse.button_mask & MOUSE_BUTTON_MASK_LEFT == 0:
		# 记下松手前是否正在拖动，用来决定要不要存盘和发信号。
		var _wasDragging := dragging
		dragging = false
		ClampIntoView()
		if _wasDragging:
			SaveNow()
			DragEnded.emit()
		return
	# 开始拖拽时记下鼠标到面板的偏移
	if not dragging:
		dragging = true
		dragOffset = _mouse.global_position - targetPanel.position
	targetPanel.position = _mouse.global_position - dragOffset
	Dragged = true
	ClampIntoView()
	get_viewport().set_input_as_handled()
