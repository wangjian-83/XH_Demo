extends RefCounted

# 物品阶与角色稀有度到外框色的统一取色, 物品卡与角色卡共用 .
# 档位名与颜色来自 GradeDefine .

# 阶位定义脚本 .
const GRADE_DEFINE := preload("res://Assets/Scripts/Core/define/GradeDefine.gd")

# 可套边框的按钮状态 .
const STATES := ["normal", "hover", "pressed", "focus"]


# 物品阶外框色, 有品质取品质否则取阶位 .
static func TierColor(itemDef: Dictionary) -> Color:
	# 品质档位, 0 表示未设 .
	var _quality := int(itemDef.get("quality", 0))
	if _quality > 0:
		return GRADE_DEFINE.ColorOf(_quality)
	return GRADE_DEFINE.ColorOf(int(itemDef.get("tier", 0)))


# 角色稀有度外框色 .
static func RarityColor(heroDef: Dictionary) -> Color:
	return GRADE_DEFINE.ColorOf(int(heroDef.get("rarity", 0)))


# 物品阶文字 .
static func TierText(itemDef: Dictionary) -> String:
	# 品质档位, 0 表示未设 .
	var _quality := int(itemDef.get("quality", 0))
	if _quality > 0:
		return ["白色", "绿色", "蓝色", "紫色", "橙色", "红色", "金色"][_quality - 1]
	return GRADE_DEFINE.NameOf(int(itemDef.get("tier", 0)))


# 角色稀有度文字 .
static func RarityText(heroDef: Dictionary) -> String:
	return GRADE_DEFINE.NameOf(int(heroDef.get("rarity", 0)))


# 物品阶文字颜色 .
static func TierTextColor(itemDef: Dictionary) -> Color:
	# 品质档位, 0 表示未设 .
	var _quality := int(itemDef.get("quality", 0))
	if _quality > 0:
		return GRADE_DEFINE.TextColorOf(_quality)
	return GRADE_DEFINE.TextColorOf(int(itemDef.get("tier", 0)))


# 物品描述展示文本, 参数决定的时长在这里补上 .
static func DescText(itemDef: Dictionary) -> String:
	# 去掉首尾空白的原描述 .
	var _desc := str(itemDef.get("desc", "")).strip_edges()
	# 道具效果参数 .
	var _grant: Dictionary = itemDef.get("grant", {}) if itemDef.get("grant") is Dictionary else {}
	if str(_grant.get("type", "")) != "buff":
		return _desc
	# 增益持续秒数 .
	var _seconds := int(round(float(_grant.get("durationSeconds", 0.0))))
	if _seconds <= 0:
		return _desc
	# 拼好的持续时长文本 .
	var _durationText := "持续 %d 秒" % _seconds
	if _desc.is_empty():
		return _durationText + "。"
	return "%s（%s）。" % [_desc.trim_suffix("。"), _durationText]


# 套按钮边框, 只改边框色不动背景圆角 .
static func ApplyBorder(button: Control, color: Color) -> void:
	# 逐个状态复制样式并改边色 .
	for _state in STATES:
		# 该状态原样式 .
		var _base := button.get_theme_stylebox(_state)
		if _base == null:
			continue
		# 复制出的独立样式 .
		var _style := _base.duplicate() as StyleBoxFlat
		if _style == null:
			continue
		_style.border_color = color
		button.add_theme_stylebox_override(_state, _style)


# 还原按钮边框 .
static func ResetBorder(button: Control) -> void:
	# 逐个状态移除样式覆盖 .
	for _state in STATES:
		button.remove_theme_stylebox_override(_state)


# 套面板边框 .
static func ApplyPanelBorder(panel: Control, color: Color) -> void:
	# 面板原样式 .
	var _base := panel.get_theme_stylebox("panel")
	if _base == null:
		return
	# 复制出的独立样式 .
	var _style := _base.duplicate() as StyleBoxFlat
	if _style == null:
		return
	_style.border_color = color
	panel.add_theme_stylebox_override("panel", _style)


# 还原面板边框 .
static func ResetPanelBorder(panel: Control) -> void:
	panel.remove_theme_stylebox_override("panel")
