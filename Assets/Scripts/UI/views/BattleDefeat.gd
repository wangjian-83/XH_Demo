extends Control

# 战败结算面板, 复生回出生点全队满状态, 返回回角色选择页 .

# 点复生 .
signal RevivePressed
# 点返回 .
signal BackPressed

# 复生按钮 .
@onready var reviveButton: Button = %ReviveButton
# 返回按钮 .
@onready var backButton: Button = %BackButton
# 消耗提示 .
@onready var costLabel: Label = %CostLabel


# 接按钮并发信号 .
func _ready() -> void:
	reviveButton.pressed.connect(func() -> void: RevivePressed.emit())
	backButton.pressed.connect(func() -> void: BackPressed.emit())


# 置忙时禁用两键 .
func SetBusy(value: bool) -> void:
	reviveButton.disabled = value
	backButton.disabled = value


# 按消耗与拥有数刷新提示, 羽毛不足仍可点 .
func SetReviveCost(cost: int, owned: int) -> void:
	costLabel.text = "复活消耗：羽毛 ×%d（拥有 %d）" % [cost, owned]
	costLabel.add_theme_color_override("font_color",
		Color(0.75, 0.75, 0.75) if owned >= cost else Color("d95c52"))
