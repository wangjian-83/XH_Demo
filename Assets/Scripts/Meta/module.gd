extends GameModule

# 服务器档的结构修复走 PLAYER_LOADED 重放（setup 早于拉档，那时修的是默认值）。

var Service: MetaService
# 拉档事件订阅句柄 .
var playerLoaded := -1


# 装配养成服务并登记 .
func Setup() -> bool:
	Service = MetaService.new()
	if not Service.Setup(self):
		push_error("MetaService 初始化失败")
		return false
	RegisterService(ConstDefine.SERVICE_META, Service)
	MetaMgr.Bind(Service)
	return true


# 订阅拉档事件 .
func Activate() -> bool:
	playerLoaded = Events().Subscribe(Topics.PLAYER_LOADED, OnPlayerLoaded, 0, false, self)
	return true


# 每帧推进日常增益倒计时 .
func _process(delta: float) -> void:
	# 日常增益按“在游戏里”的时长走表：世界，营地，战斗都算，关游戏/退到标题才算停。
	# 挂在模块节点上而不是某个场景，就是为了不随场景切换断表。
	if Service != null:
		Service.TickBuffs(delta)


# 拉档后修复养成结构 .
func OnPlayerLoaded(_payload: Variant) -> void:
	if Service != null:
		Service.OnPlayerLoaded()


# 摘掉订阅与服务 .
func Teardown() -> void:
	if playerLoaded >= 0:
		Events().Unsubscribe(Topics.PLAYER_LOADED, playerLoaded)
		playerLoaded = -1
	MetaMgr.Unbind(Service)
	Service = null
	super.Teardown()
