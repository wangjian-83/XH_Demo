extends GameModule

# 清理存档数据，按 flag 补发新手包。新手包只发一次，重复触发不会重复发。
# 登录时模块先装好，存档后拉，所以不能在 Setup 里改（会被服务器存档整个覆盖），改由 PLAYER_LOADED 触发。

const CRAFT_SERVICE := preload("res://Assets/Scripts/Craft/CraftService.gd")

# 数据服务实例 .
var Service: DataService
# 制作服务实例 .
var Craft: Node
# 拉档事件订阅句柄 .
var playerLoaded := -1


# 装配数据服务，制作服务并登记 .
func Setup() -> bool:
	Service = DataService.new()
	# 初始化数据服务并登记服务 .
	if not Service.Setup(self):
		push_error("DataService 初始化失败")
		return false
	RegisterService(ConstDefine.SERVICE_DATA, Service)
	DataMgr.Bind(Service)
	# 创建制作服务并绑定数据服务 .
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
