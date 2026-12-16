extends GameModule

# 时钟模块入口。时间状态挂在模块上，切到营地或世界场景都不会丢。
# 两层都挂在模块自建的 CanvasLayer 上，靠层号决定盖住谁：
#   第 4 层 昼夜压色——盖住场景本体和世界 HUD，日夜整屏变暗；
#   第 5 层 时钟表盘——在压色之上，始终清晰；
# 战斗/弹窗/读条在 10 层以上，盖住这两层，所以进战斗看不到表盘，时间也同时停住。

const CLOCK_SERVICE := preload("res://Assets/Scripts/Clock/ClockService.gd")
# 表盘场景 .
const CLOCK_SCENE := "res://Assets/Resources/UI/Clock/ClockDial.tscn"
# 昼夜压色场景 .
const VEIL_SCENE := "res://Assets/Resources/UI/Clock/DayVeil.tscn"
# 压色层号 .
const VEIL_LAYER := 4
# 表盘层号 .
const CLOCK_LAYER := 5

# 时钟服务实例 .
var Service
# 事件订阅句柄 .
var handles: Array = []


# 装配时钟服务并登记 .
func Setup() -> bool:
	Service = CLOCK_SERVICE.new()
	Service.name = "ClockService"
	add_child(Service)
	Service.DayChanged.connect(OnDayChanged)
	Service.RunningChanged.connect(OnRunningChanged)
	RegisterService(ConstDefine.SERVICE_CLOCK, Service)
	ClockMgr.Bind(Service)
	return true


# 服务自己只发本地信号；跨模块的两条状态改走总线，订阅方不认时钟实现类。
func OnDayChanged(day: int) -> void:
	Events().Dispatch(Topics.CLOCK_DAY_CHANGED, day)


# 走停变化转总线消息 .
func OnRunningChanged(running: bool) -> void:
	Events().Dispatch(Topics.CLOCK_RUNNING_CHANGED, running)


# 停表靠消息，不靠每帧去问战斗模块：开战 / 结束各订阅一条。
# 战斗模块没装载时这两条消息永远不会来，时钟就当他们不存在，照常走。
func Activate() -> bool:
	handles.append(Events().Subscribe(Topics.BATTLE_STARTED, OnBattleStarted, 0, false, self))
	handles.append(Events().Subscribe(Topics.BATTLE_FINISHED, OnBattleFinished, 0, false, self))
	AddLayer("VeilLayer", VEIL_LAYER, VEIL_SCENE)
	AddLayer("ClockLayer", CLOCK_LAYER, CLOCK_SCENE)
	return true


# 开战停表 .
func OnBattleStarted(_payload: Variant) -> void:
	Service.SetBattlePaused(true)


# 战斗结束续表 .
func OnBattleFinished(_payload: Variant) -> void:
	Service.SetBattlePaused(false)


# 挂一层场景 .
func AddLayer(layerName: String, layerIndex: int, scenePath: String) -> void:
	# 层场景资源 .
	var _packed := load(scenePath) as PackedScene
	if _packed == null:
		push_error("昼夜层场景不存在: " + scenePath)
		return
	# 新建的 CanvasLayer .
	var _canvas := CanvasLayer.new()
	# 设置层级节点名称和层号后挂到模块下 .
	_canvas.name = layerName
	_canvas.layer = layerIndex
	add_child(_canvas)
	_canvas.add_child(_packed.instantiate())


# 摘掉订阅与时钟服务 .
func Teardown() -> void:
	# 退订战斗事件 .
	for _handle in handles:
		Events().Unsubscribe(Topics.BATTLE_STARTED, int(_handle))
		Events().Unsubscribe(Topics.BATTLE_FINISHED, int(_handle))
	handles.clear()
	ClockMgr.Unbind(Service)
	Service = null
	super.Teardown()
