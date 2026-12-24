class_name ClockLogic
extends RefCounted

# 时钟纯计算层：昼夜换算，小数小时，昼夜判定，压色系数，天数与日期文本。
# 只做数学与格式化，不持有状态，不发信号，不碰节点；昼夜多长、天亮天黑几点起由调用方传进来。


# 一个游戏小时多少现实秒：一圈 24 小时摊在「白天+夜晚」这段现实时间里。
static func HourSecondsOf(dayMinutes: float, nightMinutes: float) -> float:
	return (dayMinutes + nightMinutes) * 60.0 / ClockModelDefine.HOURS_PER_DAY


# 入夜的钟点：白天占一圈的 day/(day+night)，从白天起点往后数，越过 24 点绕回来。
static func NightHourOf(dayMinutes: float, nightMinutes: float) -> float:
	# 昼夜总现实分钟数 .
	var _cycle := dayMinutes + nightMinutes
	# 白天占整圈的比例小时数 .
	var _share := ClockModelDefine.HOURS_PER_DAY * dayMinutes / _cycle
	return fmod(ClockModelDefine.DAY_HOUR + _share, ClockModelDefine.HOURS_PER_DAY)


# 黄昏渐暗的小时数：从 duskHour 到入夜点；duskHour 不在白天里时退回按比例过渡。
static func DuskHoursOf(dayMinutes: float, nightMinutes: float, duskHour: float) -> float:
	# 昼夜总现实分钟数 .
	var _cycle := dayMinutes + nightMinutes
	# 入夜钟点 .
	var _nightHour := NightHourOf(dayMinutes, nightMinutes)
	if IsDayAt(duskHour, _nightHour):
		return maxf(Clockwise(duskHour, _nightHour), 0.0)
	# 白天对应的小时数 .
	var _dayHours := ClockModelDefine.HOURS_PER_DAY * dayMinutes / _cycle
	# 夜晚对应的小时数 .
	var _nightHours := ClockModelDefine.HOURS_PER_DAY * nightMinutes / _cycle
	return minf(ClockModelDefine.FALLBACK_TRANSITION_HOURS, minf(_dayHours, _nightHours))


# 黎明渐亮的小时数：从 dawnHour 到白天起点；dawnHour 不在夜里时退回按比例过渡。
static func DawnHoursOf(dayMinutes: float, nightMinutes: float, dawnHour: float) -> float:
	# 昼夜总现实分钟数 .
	var _cycle := dayMinutes + nightMinutes
	# 入夜钟点 .
	var _nightHour := NightHourOf(dayMinutes, nightMinutes)
	if not IsDayAt(dawnHour, _nightHour):
		return maxf(Clockwise(dawnHour, ClockModelDefine.DAY_HOUR), 0.0)
	# 白天对应的小时数 .
	var _dayHours := ClockModelDefine.HOURS_PER_DAY * dayMinutes / _cycle
	# 夜晚对应的小时数 .
	var _nightHours := ClockModelDefine.HOURS_PER_DAY * nightMinutes / _cycle
	return minf(ClockModelDefine.FALLBACK_TRANSITION_HOURS, minf(_dayHours, _nightHours))


# 从 from 顺时针走到 to 走了几个钟点。
static func Clockwise(from: float, to: float) -> float:
	return fmod(to - from + ClockModelDefine.HOURS_PER_DAY, ClockModelDefine.HOURS_PER_DAY)


# 24 小时制的小数小时，0.0–24.0。
static func HoursFromSeconds(totalSeconds: float, secondsPerHour: float) -> float:
	return fmod(totalSeconds / secondsPerHour, ClockModelDefine.HOURS_PER_DAY)


# 判断某钟点是否在白天 .
static func IsDayAt(hour: float, nightHour: float) -> bool:
	return Clockwise(ClockModelDefine.DAY_HOUR, hour) \
		< Clockwise(ClockModelDefine.DAY_HOUR, nightHour)


# 0.0 = 白天全亮，1.0 = 夜晚全暗；入夜前 dusk 小时逐渐变暗，天亮前 dawn 小时逐渐变亮。
static func DarknessAt(hour: float, nightHour: float, dusk: float, dawn: float) -> float:
	# 白天持续小时数 .
	var _dayLength := Clockwise(ClockModelDefine.DAY_HOUR, nightHour)
	# 当前时间在昼夜循环里的位置 .
	var _pos := Clockwise(ClockModelDefine.DAY_HOUR, hour)
	if _pos >= _dayLength:
		# 夜里：黎明过渡从夜晚收尾 dawn 小时处开始变亮，其余全暗 .
		if dawn <= 0.0:
			return 1.0
		# 黎明过渡开始的小时位置 .
		var _dawnStart := ClockModelDefine.HOURS_PER_DAY - dawn
		if _pos >= _dawnStart:
			return clampf(1.0 - (_pos - _dawnStart) / dawn, 0.0, 1.0)
		return 1.0
	# 白天：入夜前 dusk 小时从全亮渐变到全暗 .
	if dusk > 0.0 and _pos >= _dayLength - dusk:
		return clampf((_pos - (_dayLength - dusk)) / dusk, 0.0, 1.0)
	return 0.0


# 小数小时转 HH:MM 文本 .
static func TimeTextAt(hour: float) -> String:
	# 小时整数部分 .
	var _h := int(floor(hour))
	# 分钟数 .
	var _m := int(floor((hour - float(_h)) * 60.0))
	return "%02d:%02d" % [_h, _m]


# 每满一圈 24 个游戏小时加一天。
static func DaysFromSeconds(totalSeconds: float, secondsPerHour: float) -> int:
	return int(floor(totalSeconds / (ClockModelDefine.HOURS_PER_DAY * secondsPerHour)))


# 从起始 unix 时间往后滚 days 天，按公历滚月滚年。
static func DateTextAt(startDateUnix: int, days: int) -> String:
	# 计算出的日期字典 .
	var _date := Time.get_datetime_dict_from_unix_time(startDateUnix + days * 86400)
	return "%d年%d月%d日" % [int(_date.get("year", 0)), int(_date.get("month", 0)), int(_date.get("day", 0))]
