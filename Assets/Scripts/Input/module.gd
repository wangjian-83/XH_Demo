# 输入模块 , 负责输入路由装配与拉档后键位重放 .
extends GameModule

# 输入服务 .
const INPUT_SERVICE := preload("res://Assets/Scripts/Input/InputService.gd")
# 输入模块入口 .
const INPUT_MGR := preload("res://Assets/Scripts/Input/InputMgr.gd")

# 输入服务实例 .
var Service
# 拉档事件订阅句柄 .
var playerLoaded := -1


# 装配输入服务并登记 .
func Setup() -> bool:
	Service = INPUT_SERVICE.new()
	Service.name = "InputService"
	add_child(Service)
	Service.Setup(Events(), Saves())
	RegisterService(ConstDefine.SERVICE_INPUT, Service)
	INPUT_MGR.Bind(Service)
	return true


# 订阅拉档事件 .
func Activate() -> bool:
	playerLoaded = Events().Subscribe(Topics.PLAYER_LOADED, OnPlayerLoaded, 0, false, self)
	return true


# 拉档后按服务器档重放键位 .
func OnPlayerLoaded(_payload: Variant) -> void:
	if Service != null:
		Service.ReloadBindings()


# 摘掉服务与订阅 .
func Teardown() -> void:
	if playerLoaded >= 0:
		Events().Unsubscribe(Topics.PLAYER_LOADED, playerLoaded)
		playerLoaded = -1
	INPUT_MGR.Unbind(Service)
	Service = null
	super.Teardown()
