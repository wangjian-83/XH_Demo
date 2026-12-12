class_name NullClockService
extends RefCounted

# clock 模块没装载时的空执行块：表永远停着，时间一律读 0。
# 调用点会连那几个信号，所以这里保留同名同参的信号，只从不发射。


signal DayChanged(day: int)
# 空块走停信号 , 从不发射 .
signal RunningChanged(running: bool)
# 空块分钟信号 , 从不发射 .
signal MinuteChanged(hours: float)


# 调用点：Adventure/world_view.gd（进世界开表）
func StartRun() -> void:
	pass


# 调用点：Adventure/world_view.gd（进世界把地图里的昼夜分钟数推给时钟）
func SetDayNight(_dayMinutes: float, _nightMinutes: float) -> void:
	pass


# 调用点：Adventure/world_event_runtime.gd（现实分钟↔游戏小时的换算）
# 表没装载时按默认昼夜给一个固定标尺，免得天气排班算不出小时。
func HourSeconds() -> float:
	return ClockLogic.HourSecondsOf(
		ClockModelDefine.DEFAULT_DAY_MINUTES, ClockModelDefine.DEFAULT_NIGHT_MINUTES)


# 调用点：Adventure/world_view.gd（离开世界停表）
func StopRun() -> void:
	pass


# 调用点：UI/day_veil.gd、UI/clock_dial.gd（false = 压色和表盘都不露）
func IsRunning() -> bool:
	return false


# 调用点：UI/clock_dial.gd（指针配色）
func IsDay() -> bool:
	return false


# 调用点：UI/day_veil.gd、UI/clock_dial.gd（0.0 = 不压暗）
func Darkness() -> float:
	return 0.0


# 调用点：UI/clock_dial.gd（指针角度）
func TimeHours() -> float:
	return 0.0


# 调用点：UI/clock_dial.gd（盘下数字）
func TimeText() -> String:
	return ""


# 调用点：Adventure/world_view.gd（排班与天气按游戏小时/分钟换算）
func DaysElapsed() -> int:
	return 0


# 调用点：世界标题栏
func DateText() -> String:
	return ""
