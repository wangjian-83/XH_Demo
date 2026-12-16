extends UIView

# 设置面板, 显示版本与模块, 移动方式, 门触发, 音量, 重置存档 .

# 面板拖拽件 .
const PANEL_DRAG := preload("res://Assets/Scripts/UI/PanelDrag.gd")
# 输入管理器脚本 .
const INPUT_MGR_SCRIPT := preload("res://Assets/Scripts/Input/InputMgr.gd")
# 音量偏好 .
const AUDIO_PREFS := preload("res://Assets/Scripts/Audio/AudioPrefs.gd")

# 居中容器 .
@onready var center: Control = $Center
# 面板框 .
@onready var panelFrame: PanelContainer = $Center/Panel
# 拖拽边条 .
@onready var dragStrips: Array = [%DragTop, %DragBottom, %DragLeft, %DragRight]
# 版本信息 .
@onready var infoLabel: Label = %Info
# 模块列表 .
@onready var modulesLabel: Label = %Modules
# 关闭按钮 .
@onready var closeButton: Button = %CloseButton
# 重置按钮 .
@onready var resetButton: Button = %ResetButton
# 直接移动按钮 .
@onready var moveDirectButton: Button = %MoveDirectButton
# 点击移动按钮 .
@onready var moveClickButton: Button = %MoveClickButton
# 设备提示 .
@onready var moveDeviceLabel: Label = %MoveDevice
# 按键设置按钮 .
@onready var keybindButton: Button = %KeybindButton
# 门自动触发按钮 .
@onready var doorAutoButton: Button = %DoorAutoButton
# 门确认触发按钮 .
@onready var doorConfirmButton: Button = %DoorConfirmButton
# 音乐滑条 .
@onready var musicSlider: HSlider = %MusicSlider
# 音乐数值 .
@onready var musicValue: Label = %MusicValue
# 音效滑条 .
@onready var sfxSlider: HSlider = %SfxSlider
# 音效数值 .
@onready var sfxValue: Label = %SfxValue

# 拖拽件 .
var panelDrag = null


# 填信息并接按钮 .
func OnOpen() -> void:
	# 读游戏配置版本信息 .
	var _gameConfig: Dictionary = Kernel.Config.Config()
	# 读远程内容版本 .
	var _contentVersion := Kernel.Assets.RemoteVersion()
	if _contentVersion.is_empty():
		_contentVersion = "内置"
	# 拼版本 , 内容与节点信息 .
	infoLabel.text = "版本 %s  /  内容 %s\n节点：%s" % [
		str(_gameConfig.get("version", "0.0.0")),
		_contentVersion,
		OS.get_name(),
	]
	# 列出已装载模块 .
	modulesLabel.text = "已装载模块\n" + "  /  ".join(Kernel.ActiveModules())
	# 接关闭与各设置按钮 .
	closeButton.pressed.connect(func() -> void: Close())
	resetButton.pressed.connect(OnResetPressed)
	moveDirectButton.pressed.connect(OnMoveDirectPressed)
	moveClickButton.pressed.connect(OnMoveClickPressed)
	keybindButton.pressed.connect(OnKeybindPressed)
	doorAutoButton.pressed.connect(OnDoorAutoPressed)
	doorConfirmButton.pressed.connect(OnDoorConfirmPressed)
	# 接音量滑条回显 .
	musicSlider.value_changed.connect(OnMusicVolumeChanged)
	sfxSlider.value_changed.connect(OnSfxVolumeChanged)
	RefreshAudio()
	# 挂可拖动面板拖拽件 .
	panelDrag = PANEL_DRAG.new()
	add_child(panelDrag)
	panelDrag.Setup(center, panelFrame, self, dragStrips)
	RefreshMoveMode()
	RefreshDoorTrigger()
	# 判断是否触屏操作 .
	var _touch := PlatformBridge.UsesTouchControls()
	# 按设备拼操作提示 .
	var _controlHint := " · 触屏（按住画面任意处出摇杆）"
	if not _touch:
		_controlHint = " · 键盘（WASD / 方向键）"
		if OS.is_debug_build():
			_controlHint += "，调试版可在画面上按住拖动"
	moveDeviceLabel.text = "当前设备：%s%s" % [OS.get_name(), _controlHint]


# 重置存档, 二次确认 .
func OnResetPressed() -> void:
	UIMgr.Instance.Confirm(
		"重置存档",
		"当前进度会被清空，且无法恢复。确定重置吗？",
		func() -> void:
			Kernel.Saves.Reset()
			if INPUT_MGR_SCRIPT.IsLive():
				INPUT_MGR_SCRIPT.Instance.ResetBindings()
			# 重置后补发初始数据 .
			var _data = DataMgr.Instance
			if _data != null:
				_data.SeedStarterIfNeeded()
			Close()
			Kernel.Scene.Reload(),
		Callable(),
		"重置",
		"取消"
	)


# 选直接移动 .
func OnMoveDirectPressed() -> void:
	SetMoveMode(ConstDefine.MOVE_MODE_DIRECT)


# 选点击移动 .
func OnMoveClickPressed() -> void:
	SetMoveMode(ConstDefine.MOVE_MODE_CLICK)


# 打开改键面板 .
func OnKeybindPressed() -> void:
	UIMgr.Instance.OpenPopup(&"keybind", {}, true)


# 写存档并广播移动方式 .
func SetMoveMode(mode: String) -> void:
	if mode != ConstDefine.MOVE_MODE_DIRECT and mode != ConstDefine.MOVE_MODE_CLICK:
		return
	Kernel.Saves.SetValue(ConstDefine.FIELD_MOVE_MODE, mode)
	Kernel.Events.Dispatch(Topics.MOVE_MODE_CHANGED, mode)
	RefreshMoveMode()


# 读当前移动方式 .
func CurrentMoveMode() -> String:
	# 读存档里的移动方式 .
	var _mode := str(Kernel.Saves.GetValue(
		ConstDefine.FIELD_MOVE_MODE, ConstDefine.MOVE_MODE_CLICK))
	return _mode if _mode == ConstDefine.MOVE_MODE_DIRECT else ConstDefine.MOVE_MODE_CLICK


# 刷新移动方式按钮 .
func RefreshMoveMode() -> void:
	# 取当前移动方式 .
	var _mode := CurrentMoveMode()
	moveDirectButton.button_pressed = _mode == ConstDefine.MOVE_MODE_DIRECT
	moveClickButton.button_pressed = _mode == ConstDefine.MOVE_MODE_CLICK


# 选门自动触发 .
func OnDoorAutoPressed() -> void:
	SetDoorTrigger(ConstDefine.DOOR_TRIGGER_AUTO)


# 选门确认触发 .
func OnDoorConfirmPressed() -> void:
	SetDoorTrigger(ConstDefine.DOOR_TRIGGER_CONFIRM)


# 写存档并广播门触发方式 .
func SetDoorTrigger(mode: String) -> void:
	if mode != ConstDefine.DOOR_TRIGGER_AUTO and mode != ConstDefine.DOOR_TRIGGER_CONFIRM:
		return
	Kernel.Saves.SetValue(ConstDefine.FIELD_DOOR_TRIGGER, mode)
	Kernel.Events.Dispatch(Topics.DOOR_TRIGGER_CHANGED, mode)
	RefreshDoorTrigger()


# 读当前门触发方式 .
func CurrentDoorTrigger() -> String:
	# 读存档里的门触发方式 .
	var _mode := str(Kernel.Saves.GetValue(
		ConstDefine.FIELD_DOOR_TRIGGER, ConstDefine.DOOR_TRIGGER_CONFIRM))
	return _mode if _mode == ConstDefine.DOOR_TRIGGER_AUTO else ConstDefine.DOOR_TRIGGER_CONFIRM


# 刷新门触发按钮 .
func RefreshDoorTrigger() -> void:
	# 取当前门触发方式 .
	var _mode := CurrentDoorTrigger()
	doorAutoButton.button_pressed = _mode == ConstDefine.DOOR_TRIGGER_AUTO
	doorConfirmButton.button_pressed = _mode == ConstDefine.DOOR_TRIGGER_CONFIRM


# 滑条回显当前音量并推给总线 .
func RefreshAudio() -> void:
	musicSlider.set_value_no_signal(AUDIO_PREFS.MusicVolume())
	sfxSlider.set_value_no_signal(AUDIO_PREFS.SfxVolume())
	UpdateAudioLabels()
	AUDIO_PREFS.Apply()


# 刷新音量数值文本 .
func UpdateAudioLabels() -> void:
	musicValue.text = "%d%%" % int(round(musicSlider.value * 100.0))
	sfxValue.text = "%d%%" % int(round(sfxSlider.value * 100.0))


# 音乐音量变更 .
func OnMusicVolumeChanged(value: float) -> void:
	AUDIO_PREFS.SetMusic(value)
	UpdateAudioLabels()


# 音效音量变更 .
func OnSfxVolumeChanged(value: float) -> void:
	AUDIO_PREFS.SetSfx(value)
	UpdateAudioLabels()


# 返回键关闭 .
func OnBack() -> bool:
	Close()
	return true
