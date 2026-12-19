extends CanvasLayer

# 世界读条独立场景, layer=10 压在 UI 之上, 由世界运行时 load 进界面中心 .
# 进度行与百分比由世界逻辑写 .

# 读条根 .
@onready var loadingRoot: Control = %LoadingRoot
# 状态行 .
@onready var loadingStatus: Label = %LoadingStatus
# 进度条 .
@onready var loadingProgress: ProgressBar = %LoadingProgress
# 百分比 .
@onready var loadingPercent: Label = %LoadingPercent


func setTitle(text: String) -> void:
	%Title.text = text
