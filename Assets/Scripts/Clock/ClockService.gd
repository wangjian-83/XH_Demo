# 世界时钟 , 计时状态，昼夜换算与信号 .
class_name ClockService
extends Node

# 时钟纯计算 .
const CLOCK_LOGIC := preload("res://Assets/Scripts/Clock/ClockLogic.gd")

# 日期变化 .
signal DayChanged(day: int)
# 走停变化 .
signal RunningChanged(running: bool)
# 每跨过一个游戏分钟响一次 .
signal MinuteChanged(hours: float)

# 日历起始时间 .
var startDateUnix := 0
# 累计现实秒 .
var totalSeconds := 0.0
# 已过天数 .
var gameDays := 0
# 当前游戏分钟序号 .
var gameMinute := -1
# 是否走表 .
var clockRunning := false
# 是否已取过初始时间 .
var initialized := false
# 战斗期间停表 .
var pausedForBattle := false
# 白天现实分钟 .
var dayMinutes := ClockModelDefine.DEFAULT_DAY_MINUTES
# 夜晚现实分钟 .
var nightMinutes := ClockModelDefine.DEFAULT_NIGHT_MINUTES
# 天黑渐变起点钟点 .
var duskStartHour := ClockModelDefine.DUSK_START_HOUR
# 天亮渐变起点钟点 .
var dawnStartHour := ClockModelDefine.DAWN_START_HOUR
# 每游戏小时现实秒 .
var secondsPerHour := 0.0
# 入夜钟点 .
var nightHour := 0.0
# 黄昏渐暗小时数 .
var duskHours := 0.0
# 黎明渐亮小时数 .
var dawnHours := 0.0

# 接上的世界模拟 , 非空时本服务是纯显示壳 .
var worldSim = null
# 显示壳分钟缓存 .
var shellMinute := -1
# 跨场景携带的时间状态 .
var carryState: Dictionary = {}


# Godot 就绪回调：记录日历起点并算换算量 .
func _ready() -> void:
	# 设置面板暂停游戏树时这块表也要停 .
	process_mode = Node.PROCESS_MODE_PAUSABLE
	startDateUnix = int(Time.get_unix_time_from_datetime_dict({
		"year": 1, "month": 1, "day": 1, "hour": 0, "minute": 0, "second": 0,
	}))
	RefreshCycle()


# 接上世界模拟 , 之后读数与导入导出都走它 .
func BindSim(sim) -> void:
	worldSim = sim
	if sim == null:
		return
	if not carryState.is_empty():
		# 不带 days：让新 sim 按当前地图昼夜比例从累计秒重算天数 .
		var _carry := carryState.duplicate()
		_carry.erase("days")
		sim.ImportClockState(_carry)
		if bool(carryState.get("running", false)):
			sim.StartClock(-1.0)
		else:
			sim.StopClock()
		carryState = {}
	shellMinute = sim.GameMinute()


# 断开世界模拟并保存时间状态 .
func UnbindSim() -> void:
	if worldSim != null:
		# 导出的时钟状态原始值 .
		var _carried: Variant = worldSim.ExportClockState()
		carryState = _carried if _carried is Dictionary else {}
		carryState["running"] = bool(worldSim.ClockRunning())
	worldSim = null


# 是否已接上世界模拟 .
func SimBound() -> bool:
	return worldSim != null


# 设置昼夜现实分钟并重算换算量 .
func SetDayNight(dayMinutes: float, nightMinutes: float) -> void:
	if dayMinutes <= 0.0 or nightMinutes <= 0.0:
		return
	self.dayMinutes = dayMinutes
	self.nightMinutes = nightMinutes
	RefreshCycle()
	if worldSim != null:
		worldSim.SetDayNight(dayMinutes, nightMinutes)


# 设置天亮/天黑渐变起点钟点并重算渐变长度 .
func SetLightHours(duskHour: float, dawnHour: float) -> void:
	duskStartHour = fposmod(duskHour, ClockModelDefine.HOURS_PER_DAY)
	dawnStartHour = fposmod(dawnHour, ClockModelDefine.HOURS_PER_DAY)
	RefreshCycle()


# 重算昼夜换算量 .
func RefreshCycle() -> void:
	secondsPerHour = CLOCK_LOGIC.HourSecondsOf(dayMinutes, nightMinutes)
	nightHour = CLOCK_LOGIC.NightHourOf(dayMinutes, nightMinutes)
	duskHours = CLOCK_LOGIC.DuskHoursOf(dayMinutes, nightMinutes, duskStartHour)
	dawnHours = CLOCK_LOGIC.DawnHoursOf(dayMinutes, nightMinutes, dawnStartHour)


# 一个游戏小时多少现实秒 .
func HourSeconds() -> float:
	if worldSim != null:
		return float(worldSim.HourSeconds())
	return secondsPerHour


# 每帧推进时钟并记性能 .
func _process(delta: float) -> void:
	if worldSim != null:
		return
	# 性能看门狗 .
	var _perf: Variant = Kernel.Perf
	# 没有性能统计时直接推进一拍 .
	if _perf == null:
		Tick(delta)
		return
	# 计时起点 .
	var _started := Time.get_ticks_usec()
	Tick(delta)
	_perf.call("NoteSpan", "时钟拍", Time.get_ticks_usec() - _started)


# 走表一拍：推进天数与分钟 .
func Tick(delta: float) -> void:
	if not clockRunning or pausedForBattle:
		return
	totalSeconds += delta
	# 当前完整天数 .
	var _day := DaysElapsed()
	# 天数变化时发出日期变化信号 .
	if _day != gameDays:
		gameDays = _day
		DayChanged.emit(_day)
	# 当前游戏分钟序号 .
	var _minute := int(totalSeconds / secondsPerHour * 60.0)
	# 分钟变化时发出分钟变化信号 .
	if _minute != gameMinute:
		gameMinute = _minute
		MinuteChanged.emit(TimeHours())


# 进世界开表 , 首次按系统时间取起点 .
func StartRun() -> void:
	if worldSim != null:
		worldSim.StartClock(SystemHours())
		shellMinute = int(worldSim.GameMinute())
		return
	# 首次运行时按系统时间同步时间 .
	if not initialized:
		initialized = true
		SyncRealTime()
	# 已经在走表就不重复广播 .
	if clockRunning:
		return
	clockRunning = true
	RunningChanged.emit(true)


# 玩家当前系统时间折算成小数小时 .
func SystemHours() -> float:
	# 当前系统时间字典 .
	var _now := Time.get_time_dict_from_system()
	return float(_now.get("hour", 0)) + float(_now.get("minute", 0)) / 60.0 \
		+ float(_now.get("second", 0)) / 3600.0


# 按系统时间同步累计秒 .
func SyncRealTime() -> void:
	totalSeconds = SystemHours() * secondsPerHour


# 回营地停表 .
func StopRun() -> void:
	if worldSim != null:
		worldSim.StopClock()
		return
	if not clockRunning:
		return
	clockRunning = false
	RunningChanged.emit(false)


# 当前是否走表 .
func IsRunning() -> bool:
	if worldSim != null:
		return bool(worldSim.ClockRunning())
	return clockRunning


# 战斗开始/结束时暂停或续表 .
func SetBattlePaused(paused: bool) -> void:
	if worldSim != null:
		worldSim.SetBattlePaused(paused)
		return
	if pausedForBattle == paused:
		return
	pausedForBattle = paused


# 当前是否白天 .
func IsDay() -> bool:
	return CLOCK_LOGIC.IsDayAt(TimeHours(), nightHour)


# 0.0 白天全亮 , 1.0 夜晚全暗 .
func Darkness() -> float:
	return CLOCK_LOGIC.DarknessAt(TimeHours(), nightHour, duskHours, dawnHours)


# 24 小时制的小数小时 .
func TimeHours() -> float:
	if worldSim != null:
		return float(worldSim.TimeHours())
	return CLOCK_LOGIC.HoursFromSeconds(totalSeconds, secondsPerHour)


# 当前时间文本 .
func TimeText() -> String:
	return CLOCK_LOGIC.TimeTextAt(TimeHours())


# 进游戏至今过了几个完整游戏日 .
func DaysElapsed() -> int:
	if worldSim != null:
		return int(worldSim.DaysElapsed())
	return CLOCK_LOGIC.DaysFromSeconds(totalSeconds, secondsPerHour)


# 当前日期文本 .
func DateText() -> String:
	return CLOCK_LOGIC.DateTextAt(startDateUnix, DaysElapsed())


# 视图把 sim 的时钟事件转进来 .
func NotifyFromSim(kind: String, day: int = 0) -> void:
	if worldSim == null:
		return
	# 日期变化消息 .
	if kind == "day":
		gameDays = day if day > 0 else int(worldSim.DaysElapsed())
		DayChanged.emit(gameDays)
		gameMinute = int(worldSim.GameMinute())
		shellMinute = gameMinute
		MinuteChanged.emit(TimeHours())
	# 分钟变化消息 .
	elif kind == "minute":
		# 世界模拟里的当前分钟序号 .
		var _minute := int(worldSim.GameMinute())
		if _minute == shellMinute:
			return
		shellMinute = _minute
		MinuteChanged.emit(TimeHours())
	# 走停变化消息 .
	elif kind == "running":
		RunningChanged.emit(bool(worldSim.ClockRunning()))


# 导出时间三件套 .
func ExportState() -> Dictionary:
	if worldSim != null:
		# 导出的时钟状态原始值 .
		var _value: Variant = worldSim.ExportClockState()
		# 时钟状态字典 .
		var _state: Dictionary = _value if _value is Dictionary else {}
		# 补上日历起始时间后返回 .
		_state["startDateUnix"] = startDateUnix
		return _state
	return {
		"startDateUnix": startDateUnix,
		"totalSeconds": totalSeconds,
		"days": gameDays,
	}


# 恢复快照时间 .
func ImportState(state: Dictionary) -> void:
	if state.is_empty():
		return
	startDateUnix = int(state.get("startDateUnix", startDateUnix))
	# 接入世界模拟时把状态交给模拟对象 .
	if worldSim != null:
		worldSim.ImportClockState(state)
		shellMinute = int(worldSim.GameMinute())
		MinuteChanged.emit(TimeHours())
		return
	# 没有世界模拟时直接恢复本地累计秒 .
	totalSeconds = maxf(float(state.get("totalSeconds", totalSeconds)), 0.0)
	RefreshCycle()
	gameDays = int(state.get("days", DaysElapsed()))
	initialized = true
	gameMinute = int(totalSeconds / secondsPerHour * 60.0)
	MinuteChanged.emit(TimeHours())
