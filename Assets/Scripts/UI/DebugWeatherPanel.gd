extends GridContainer

# 世界场景左下的测试按钮列 , 天气/天灾各一个按钮加飞鸟, 只发信号 .
# 触发逻辑在 Adventure 侧, 面板不碰 runtime .

# 天气/天灾请求, kind 是天气 id 或天灾 id .
signal WeatherRequested(kind: String)
# 飞鸟请求 .
signal BirdRequested()

# 按钮条目, kind 决定触发目标 .
const ITEMS := [
	{"kind": "lightRain", "text": "小雨", "tip": "立刻下一场小雨，钉在玩家位置，替换现有天气"},
	{"kind": "moderateRain", "text": "中雨", "tip": "立刻下一场中雨，钉在玩家位置，替换现有天气"},
	{"kind": "heavyRain", "text": "大雨", "tip": "立刻下一场大雨，钉在玩家位置，替换现有天气"},
	{"kind": "thunder", "text": "雷击", "tip": "立刻劈一次雷；没雨会先自动补一场大雨。不看 Editor 勾选与概率"},
	# 风类条目 .
	{"kind": "lightWind", "text": "微风", "tip": "立刻在玩家周围起微风（风圈内的树按微风那一档摆，圈外的树不动）；会换掉正在吹的另一档风，但不碰正在下的雨雪"},
	{"kind": "moderateWind", "text": "中风", "tip": "立刻在玩家周围起中风（风圈内的树摆得更大更快，雨/雪/雾/云影照旧按微风那一格）；会换掉正在吹的另一档风，但不碰正在下的雨雪"},
	# 云, 雾, 雪条目 .
	{"kind": "cloud", "text": "云", "tip": "立刻飘云影，钉在玩家位置，替换现有天气"},
	{"kind": "fog", "text": "雾", "tip": "立刻起雾，钉在玩家位置，替换现有天气"},
	{"kind": "snow", "text": "雪", "tip": "立刻下雪，钉在玩家位置，替换现有天气"},
	# 飓风与飞鸟条目 .
	{"kind": "typhoon", "text": "飓风", "tip": "立刻在玩家脚下起一场飓风（龙卷风）；附近有树和小石头会被卷上天，没有也能看到风柱"},
	{"kind": "bird", "text": "飞鸟", "tip": "立刻飞进一只鸟（夜晚鸟不活动，会提示原因）"},
]


# 建两列按钮 .
func _ready() -> void:
	columns = 2
	add_theme_constant_override("h_separation", 4)
	add_theme_constant_override("v_separation", 4)
	# 每条配置建一个按钮 .
	for _item in ITEMS:
		add_child(MakeButton(_item))


# 按条目建一个按钮并接请求信号 .
func MakeButton(item: Dictionary) -> Button:
	# 按钮本体 .
	var _button := Button.new()
	_button.text = str(item["text"])
	_button.tooltip_text = str(item["tip"])
	_button.custom_minimum_size = Vector2(80, 34)
	_button.add_theme_font_size_override("font_size", 13)
	_button.focus_mode = Control.FOCUS_NONE
	# 按钮对应的天气或天灾 id .
	var _kind := str(item["kind"])
	if _kind == "bird":
		_button.pressed.connect(func() -> void: BirdRequested.emit())
	else:
		_button.pressed.connect(func() -> void: WeatherRequested.emit(_kind))
	return _button
