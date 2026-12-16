extends UIView

# 钓鱼面板, 钓鱼时由 UI 栈 load, 不嵌世界与 HUD 场景 .
# 左为参数区, 右为钓鱼背包加鱼篓计数, 底部甩杆/收线/收杆 .
# 表现回调由世界经 Args 传入, 面板不直接摸世界节点 .
# 甩杆时一次算定上钩时刻, 咬钩后 2 秒窗口内收线掷鱼, 鱼篓是会话内计数 .

# 钓鱼规则 .
const FISHING_RULES := preload("res://Assets/Scripts/Adventure/FishingRules.gd")
# 飞鱼过场 .
const FLY_FISH := preload("res://Assets/Scripts/UI/FishingFlyFish.gd")

# 上钩时刻下限秒 .
const BITE_WAIT_MIN := 2.0
# 上钩时刻上限秒 .
const BITE_WAIT_MAX := 10.0
# 咬钩窗口秒 .
const BITE_WINDOW_SEC := 2.0
# 鱼篓容量 .
const BASKET_CAP := 20

# 钓鱼阶段 .
enum Phase { IDLE, WAITING, BITE, ESCAPED }

# 鱼点标签 .
@onready var spotLabel: Label = %SpotLabel
# 状态标签 .
@onready var statusLabel: Label = %StatusLabel
# 甩杆按钮 .
@onready var rodButton: Button = %RodButton
# 收线按钮 .
@onready var reelButton: Button = %ReelButton
# 离开按钮 .
@onready var quitButton: Button = %QuitButton
# 鱼篓标题 .
@onready var basketTitle: Label = %BasketTitle
# 鱼篓格 .
@onready var basketGrid: GridContainer = %BasketGrid
# 钓鱼背包格 .
@onready var bagGrid: GridContainer = %BagGrid
# 事件横幅 .
@onready var banner: Label = %Banner
# 放线进度条 .
@onready var waitBar: ProgressBar = %WaitBar

# 甩杆表现回调 .
var onCast := Callable()
# 收线表现回调 .
var onReel := Callable()
# 鱼漂扑腾回调 .
var onBite := Callable()
# 鱼点屏幕位回调, 上鱼过场起点 .
var spotScreen := Callable()
# 当前阶段 .
var phase := Phase.IDLE
# 当前阶段剩余秒数 .
var countdown := 0.0
# 本竿已等待秒数 .
var waitElapsed := 0.0
# 鱼篓内容 .
var basket: Array[String] = []
# 横幅补间 .
var bannerTween: Tween = null


# 接按钮与参数, 首轮刷新鱼篓 .
func OnOpen() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	rodButton.pressed.connect(OnRodPressed)
	reelButton.pressed.connect(OnReelPressed)
	quitButton.pressed.connect(OnQuitPressed)
	reelButton.disabled = true
	# 读入世界传入的表现回调 .
	onCast = Args.get("onCast", Callable())
	onReel = Args.get("onReel", Callable())
	onBite = Args.get("onBite", Callable())
	spotScreen = Args.get("spotScreenPos", Callable())
	statusLabel.text = "未甩杆"
	# 原始鱼点坐标参数 .
	var _spot: Variant = Args.get("spot", null)
	if _spot is Array and (_spot as Array).size() >= 2:
		# 转成数组读取 .
		var _arr: Array = _spot
		spotLabel.text = "鱼点 (%d, %d)" % [int(_arr[0]) + 1, int(_arr[1]) + 1]
	else:
		spotLabel.text = "鱼点"
	RefreshBasket()


# 按真实时间推进咬钩时间线 .
func _process(delta: float) -> void:
	if phase != Phase.WAITING and phase != Phase.BITE:
		return
	if phase == Phase.WAITING:
		waitElapsed += delta
		waitBar.value = clampf(waitElapsed / BITE_WAIT_MAX * 100.0, 0.0, 100.0)
	countdown -= delta
	if countdown > 0.0:
		return
	# 倒计时归零后进入咬钩窗口 .
	if phase == Phase.WAITING:
		phase = Phase.BITE
		countdown = BITE_WINDOW_SEC
		waitBar.visible = false
		SetStatus("咬钩了！快收线！", ConstDefine.COLOR_GOLD)
		ShowBanner("鱼上钩了！快收线！", ConstDefine.COLOR_GOLD, 2.0)
		if onBite.is_valid():
			onBite.call(true)
	else:
		# 窗口内没收线, 鱼跑, 竿不收 .
		phase = Phase.ESCAPED
		SetStatus("鱼跑了…收线再甩杆", ConstDefine.COLOR_BLUE)
		ShowBanner("鱼跑了…", ConstDefine.COLOR_BLUE)
		if onBite.is_valid():
			onBite.call(false)


# 甩杆, 切姿态, 开始等上钩 .
func OnRodPressed() -> void:
	if phase != Phase.IDLE:
		return
	phase = Phase.WAITING
	countdown = randf_range(BITE_WAIT_MIN, BITE_WAIT_MAX)
	waitElapsed = 0.0
	waitBar.value = 0.0
	waitBar.visible = true
	# 切换按钮状态与提示文本 .
	rodButton.disabled = true
	rodButton.text = "已甩杆"
	reelButton.disabled = false
	SetStatus("等待咬钩…", ConstDefine.COLOR_BLUE)
	ShowBanner("已甩杆，等待鱼上钩…", ConstDefine.COLOR_BLUE, 1.6)
	if onCast.is_valid():
		onCast.call()


# 收线, 竿收回, 咬钩窗口内才掷鱼 .
func OnReelPressed() -> void:
	if phase == Phase.IDLE:
		return
	# 是否处于咬钩窗口 .
	var _hooked: bool = phase == Phase.BITE
	# 是否已错过咬钩窗口 .
	var _escaped: bool = phase == Phase.ESCAPED
	phase = Phase.IDLE
	countdown = 0.0
	waitBar.visible = false
	rodButton.disabled = false
	rodButton.text = "甩杆"
	reelButton.disabled = true
	if _hooked:
		# 扑腾中收线, 先停扑腾再结算 .
		if onBite.is_valid():
			onBite.call(false)
		LandCatch()
	# 空竿与未咬钩的提示分支 .
	elif _escaped:
		SetStatus("收线了，这竿空了", ConstDefine.COLOR_BLUE)
		ShowBanner("收线了，这竿空了", ConstDefine.COLOR_BLUE, 1.6)
	else:
		SetStatus("还没咬钩，收线了", ConstDefine.COLOR_BLUE)
		ShowBanner("还没上钩呢，收线了", ConstDefine.COLOR_BLUE, 1.6)
	if onReel.is_valid():
		onReel.call()


# 掷鱼结算, 成功走飞鱼过场, 落篓才加一 .
func LandCatch() -> void:
	# 掷出的鱼名, 空为脱钩 .
	var _fish := FISHING_RULES.RollCatch()
	if _fish.is_empty():
		SetStatus("鱼脱钩了…", ConstDefine.COLOR_BLUE)
		ShowBanner("鱼脱钩了…", ConstDefine.COLOR_BLUE)
		return
	# 鱼篓满时提示放回 .
	if basket.size() >= BASKET_CAP:
		SetStatus("鱼篓满了，%s 只能放回去" % _fish, ConstDefine.COLOR_BLUE)
		ShowBanner("鱼篓满了，%s 只能放回去" % _fish, ConstDefine.COLOR_BLUE)
		return
	SetStatus("上鱼了！", ConstDefine.COLOR_GOLD)
	FlyToBasket(_fish)


# 小鱼从鱼点飞到鱼篓, 落点加一 .
func FlyToBasket(fish: String) -> void:
	# 过场起飞点, 面板局部坐标 .
	var _from := Vector2.ZERO
	if spotScreen.is_valid():
		# 鱼点屏幕坐标 .
		var _screen: Variant = spotScreen.call()
		if _screen is Vector2:
			_from = ToPanelLocal(_screen)
	if _from == Vector2.ZERO:
		# 拿不到鱼点屏幕位, 直接落篓不演过场 .
		CommitCatch(fish)
		return
	# 鱼飞过场节点 .
	var _fly := FLY_FISH.new()
	add_child(_fly)
	# 鱼篓标题处的落点 .
	var _to := ToPanelLocal(basketTitle.get_global_rect().get_center())
	_fly.Fly(_from, _to)
	_fly.connect(&"Arrived", func() -> void: CommitCatch(fish))


# 全局坐标转面板局部坐标 .
func ToPanelLocal(globalPoint: Vector2) -> Vector2:
	return get_global_transform().affine_inverse() * globalPoint


# 鱼进篓, 加一, 刷新, 提示 .
func CommitCatch(fish: String) -> void:
	basket.append(fish)
	RefreshBasket(fish)
	SetStatus("钓到一条%s！鱼篓 %d/%d" % [fish, basket.size(), BASKET_CAP],
		ConstDefine.COLOR_GOLD)
	ShowBanner("钓到一条%s！已放入鱼篓 %d/%d" % [fish, basket.size(), BASKET_CAP],
		ConstDefine.COLOR_GOLD, 2.6)


# 离开面板 .
func OnQuitPressed() -> void:
	Close()


# 事件横幅, 短暂停留后淡出 .
func ShowBanner(text: String, color: Color, hold := 2.2) -> void:
	banner.text = text
	banner.add_theme_color_override("font_color", color)
	banner.modulate.a = 1.0
	if bannerTween != null and bannerTween.is_valid():
		bannerTween.kill()
	bannerTween = create_tween()
	bannerTween.tween_interval(hold)
	bannerTween.tween_property(banner, "modulate:a", 0.0, 0.5)


# 改状态行文本与颜色 .
func SetStatus(text: String, color: Color) -> void:
	statusLabel.text = text
	statusLabel.add_theme_color_override("font_color", color)


# 重建鱼篓与背包格子, 新鱼标金色 .
func RefreshBasket(fresh := "") -> void:
	basketTitle.text = "鱼篓 %d/%d" % [basket.size(), BASKET_CAP]
	# 清空两处格子 .
	for _grid in [bagGrid, basketGrid]:
		# 逐个子节点释放 .
		for _child in _grid.get_children():
			_grid.remove_child(_child)
			_child.queue_free()
	# 每条鱼在背包与鱼篓各占一格 .
	for _fishName in basket:
		bagGrid.add_child(MakeFishCell(_fishName, _fishName == fresh))
		basketGrid.add_child(MakeFishCell(_fishName, _fishName == fresh))


# 造一个鱼名格子 .
func MakeFishCell(fishName: String, fresh: bool) -> Label:
	# 鱼名标签格 .
	var _cell := Label.new()
	_cell.text = fishName
	_cell.add_theme_font_size_override("font_size", 12)
	_cell.add_theme_color_override("font_color",
		ConstDefine.COLOR_GOLD if fresh else ConstDefine.COLOR_TEXT)
	return _cell
