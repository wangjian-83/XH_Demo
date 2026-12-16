extends Control

# 采集读条面板, 只管显示与计时, 不判定成败也不发物品 .
# 逻辑层接 Completed/Cancelled 信号自行结算, 读条期间世界照常运行 .

# 读条填满信号 .
signal Completed
# 读条被打断信号 .
signal Cancelled

# 结果停留秒数 .
const RESULT_HOLD := 1.2

# 条体 .
@onready var bar: Panel = %Bar
# 标题标签 .
@onready var titleLabel: Label = %Title
# 进度条 .
@onready var progress: ProgressBar = %Progress
# 百分比标签 .
@onready var percentLabel: Label = %Percent
# 取消按钮 .
@onready var cancelButton: Button = %Cancel
# 结果标签 .
@onready var resultLabel: Label = %Result

# 读条总时长 .
var duration := 0.0
# 已读时间 .
var elapsed := 0.0
# 是否在读条 .
var running := false
# 结果停留补间 .
var resultTween: Tween = null


# 接取消按钮并先隐藏 .
func _ready() -> void:
	cancelButton.pressed.connect(Cancel)
	visible = false
	set_process(false)


# 开始一段读条, duration 秒, label 为条上标题 .
func Begin(durationSeconds: float, label: String = "采集中") -> void:
	KillResultTween()
	duration = maxf(durationSeconds, 0.01)
	elapsed = 0.0
	running = true
	# 重置标题与进度显示 .
	titleLabel.text = label
	progress.value = 0.0
	percentLabel.text = "0%"
	resultLabel.visible = false
	progress.visible = true
	percentLabel.visible = true
	cancelButton.visible = true
	visible = true
	set_process(true)


# 打断读条, 收起并发 Cancelled .
func Cancel() -> void:
	if not visible:
		return
	running = false
	set_process(false)
	KillResultTween()
	visible = false
	Cancelled.emit()


# 展示读条结果, success 决定绿红, hold 秒后自动收起 .
func ShowResult(success: bool, text: String, hold: float = RESULT_HOLD) -> void:
	running = false
	set_process(false)
	KillResultTween()
	# 收起读条控件只显示结果 .
	progress.visible = false
	percentLabel.visible = false
	cancelButton.visible = false
	resultLabel.visible = true
	resultLabel.text = text
	resultLabel.add_theme_color_override("font_color", ConstDefine.COLOR_GREEN if success else ConstDefine.COLOR_RED)
	# 结果停留后自动收起 .
	visible = true
	resultTween = create_tween()
	resultTween.tween_interval(maxf(hold, 0.0))
	resultTween.tween_callback(HideResult)


# 收起结果 .
func HideResult() -> void:
	KillResultTween()
	visible = false
	resultLabel.visible = false


# 当前是否在读条 .
func IsRunning() -> bool:
	return running


# 推进进度, 填满发 Completed .
func _process(delta: float) -> void:
	if not running:
		return
	elapsed += delta
	# 把进度限制在 0 到 1 之间 .
	var _t := clampf(elapsed / duration, 0.0, 1.0)
	progress.value = _t * 100.0
	percentLabel.text = "%d%%" % int(round(_t * 100.0))
	if _t >= 1.0:
		running = false
		set_process(false)
		Completed.emit()


# 停掉结果补间 .
func KillResultTween() -> void:
	if resultTween != null and resultTween.is_valid():
		resultTween.kill()
	resultTween = null
