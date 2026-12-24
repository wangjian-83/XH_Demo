extends ColorRect

# 全屏昼夜压色 , 夜里整屏乘一层偏蓝暗色, 白天回原亮度 .
# 挂在 CanvasLayer 第 4 层, 盖场景与世界 HUD, 压在时钟与弹窗之下 .

# 白天颜色 .
const DAY_TINT := Color(1.0, 1.0, 1.0, 1.0)
# 夜晚颜色, 深蓝偏黑, 夜里明显变暗 .
const NIGHT_TINT := Color(0.22, 0.27, 0.46, 1.0)

# 时钟服务 .
var clock: Variant = null


# 接时钟服务并订阅运行状态 .
func _ready() -> void:
	clock = ClockMgr.Instance
	Kernel.Events.Subscribe(Topics.CLOCK_RUNNING_CHANGED, ApplyState, 0, false, self)
	if ClockMgr.IsLive() and not clock.MinuteChanged.is_connected(OnMinuteChanged):
		clock.MinuteChanged.connect(OnMinuteChanged)
	ApplyState()


# 跨分钟时按黑暗系数重算颜色 .
func OnMinuteChanged(_hours: float) -> void:
	if visible and ClockMgr.IsLive():
		color = DAY_TINT.lerp(NIGHT_TINT, float(clock.Darkness()))


# 开表/停表时切换可见状态并重算颜色 .
func ApplyState(_running: bool = false) -> void:
	if not ClockMgr.IsLive():
		visible = false
		return
	visible = bool(clock.IsRunning())
	if visible:
		color = DAY_TINT.lerp(NIGHT_TINT, float(clock.Darkness()))
