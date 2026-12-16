class_name NullClockService
extends RefCounted

# clock 模块没装载时的空实现：表永远停着，时间一律读 0。
# 调用方会连那几个信号，所以这里保留同名同参的信号，只从不发射。


signal DayChanged(day: int)
# 空块走停信号 , 从不发射 .
signal RunningChanged(running: bool)
# 空块分钟信号 , 从不发射 .
signal MinuteChanged(hours: float)


func StartRun() -> void:
	pass


func SetDayNight(_dayMinutes: float, _nightMinutes: float) -> void:
	pass


# 表没装载时按默认昼夜给一个固定标尺，免得天气排班算不出小时。
func HourSeconds() -> float:
	return ClockLogic.HourSecondsOf(
		ClockModelDefine.DEFAULT_DAY_MINUTES, ClockModelDefine.DEFAULT_NIGHT_MINUTES)


func StopRun() -> void:
	pass


func IsRunning() -> bool:
	return false


func IsDay() -> bool:
	return false


func Darkness() -> float:
	return 0.0


func TimeHours() -> float:
	return 0.0


func TimeText() -> String:
	return ""


func DaysElapsed() -> int:
	return 0


func DateText() -> String:
	return ""
