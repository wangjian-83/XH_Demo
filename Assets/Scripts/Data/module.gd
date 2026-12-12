extends GameModule

# 存档形状清理与新手包按 flag 幂等补发。登录页流程下模块先于拉档装载，
# 所以不能在 Setup 里动存档（会被随后拉到的服务器档整包覆盖），改由 PLAYER_LOADED 驱动。

const CRAFT_SERVICE := preload("res://Assets/Scripts/Craft/CraftService.gd")

# 数据服务实例 .
var Service: DataService
# 制作服务实例 .
var Craft: Node
# 拉档事件订阅句柄 .
var playerLoaded := -1


# 装配数据服务、制作服务并登记 .
func Setup() -> bool:
	Service = DataService.new()
	if not Service.Setup(self):
		push_error("DataService 初始化失败")
		return false
	RegisterService(ConstDefine.SERVICE_DATA, Service)
	DataMgr.Bind(Service)
	Craft = CRAFT_SERVICE.new()
	Craft.name = "CraftService"
	add_child(Craft)
	Craft.Setup(Service)
	RegisterService(ConstDefine.SERVICE_CRAFT, Craft)
	return true


# 订阅拉档事件 .
func Activate() -> bool:
	playerLoaded = Events().Subscribe(Topics.PLAYER_LOADED, OnPlayerLoaded, 0, false, self)
	return true


# 拉档后通知数据服务重建 .
func OnPlayerLoaded(_payload: Variant) -> void:
	if Service != null:
		Service.OnPlayerLoaded()


# 摘掉订阅与服务 .
func Teardown() -> void:
	if playerLoaded >= 0:
		Events().Unsubscribe(Topics.PLAYER_LOADED, playerLoaded)
		playerLoaded = -1
	DataMgr.Unbind(Service)
	Service = null
	super.Teardown()
