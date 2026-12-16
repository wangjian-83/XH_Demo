extends Control

# 屏幕顶部中央的小表盘 , 外圈白天金色, 夜晚蓝色, 指针走游戏时间, 盘下是 24 小时制数字 .
# 时间来自 Kernel 的 clock 服务, 切换场景不重置 .

# 白天外圈颜色 .
const DAY_RING := Color(0.91, 0.78, 0.48)
# 夜晚外圈颜色 .
const NIGHT_RING := Color(0.55, 0.70, 0.95)
# 表盘底色 .
const DIAL_BG := Color(0.04, 0.05, 0.08, 0.72)
# 刻度颜色 .
const TICK_COLOR := Color(0.62, 0.60, 0.54, 0.85)
# 指针颜色 .
const HAND_COLOR := Color(0.93, 0.90, 0.84)
# 表盘半径 .
const DIAL_RADIUS := 24.0
# 表盘圆心纵向位置 .
const DIAL_CENTER_Y := 26.0

# 数字时间标签 .
@onready var digital: Label = %Digital

# 时钟服务 .
var clock: Variant = null
# 当前游戏小时 .
var hours := 6.0
# 当前是否白天 .
var day := true
# 上次重绘的分钟数, 去重 .
var shownMinute := -1


# 接时钟服务并订阅运行状态 .
func _ready() -> void:
	clock = ClockMgr.Instance
	Kernel.Events.Subscribe(Topics.CLOCK_RUNNING_CHANGED, ApplyState, 0, false, self)
	if ClockMgr.IsLive() and not clock.MinuteChanged.is_connected(OnMinuteChanged):
		clock.MinuteChanged.connect(OnMinuteChanged)
	ApplyState()


# 每跨一个游戏分钟重绘一次 .
func OnMinuteChanged(_hours: float) -> void:
	if visible:
		Refresh()


# 开表/停表时切换可见状态 .
func ApplyState(_running: bool = false) -> void:
	if not ClockMgr.IsLive():
		visible = false
		return
	visible = bool(clock.IsRunning())
	if visible:
		Refresh()


# 重读时间并在分钟变化时重绘 .
func Refresh() -> void:
	# 当前游戏小时 .
	var _hours: float = clock.TimeHours()
	# 当前是否白天 .
	var _day: bool = clock.IsDay()
	# 当前游戏总分钟数 .
	var _minute := int(floor(_hours * 60.0))
	if _minute == shownMinute and _day == day:
		return
	shownMinute = _minute
	day = _day
	hours = _hours
	digital.text = clock.TimeText()
	queue_redraw()


# 绘制表盘, 刻度与指针 .
func _draw() -> void:
	# 表盘圆心 .
	var _center := Vector2(size.x * 0.5, DIAL_CENTER_Y)
	# 外圈颜色随昼夜切换 .
	var _ring := DAY_RING if day else NIGHT_RING
	draw_circle(_center, DIAL_RADIUS, DIAL_BG)
	draw_arc(_center, DIAL_RADIUS, 0.0, TAU, 64, _ring, 2.0, true)
	# 画十二个刻度 .
	for _i in 12:
		# 刻度方向角 .
		var _angle := TAU * float(_i) / 12.0 - PI * 0.5
		# 刻度单位方向 .
		var _dir := Vector2(cos(_angle), sin(_angle))
		# 每三格一个长刻度 .
		var _longTick := _i % 3 == 0
		# 刻度内端半径 .
		var _inner := DIAL_RADIUS - (8.0 if _longTick else 6.0)
		draw_line(_center + _dir * _inner, _center + _dir * (DIAL_RADIUS - 3.0), TICK_COLOR, 1.6 if _longTick else 1.0, true)
	# 时针角度 .
	var _hourAngle := TAU * fmod(hours, 12.0) / 12.0 - PI * 0.5
	# 分针角度 .
	var _minuteAngle := TAU * fmod(hours, 1.0) - PI * 0.5
	# 时针方向 .
	var _hourDir := Vector2(cos(_hourAngle), sin(_hourAngle))
	# 分针方向 .
	var _minuteDir := Vector2(cos(_minuteAngle), sin(_minuteAngle))
	draw_line(_center, _center + _hourDir * 11.0, HAND_COLOR, 2.6, true)
	draw_line(_center, _center + _minuteDir * 17.0, HAND_COLOR, 1.6, true)
	draw_circle(_center, 2.0, _ring)
