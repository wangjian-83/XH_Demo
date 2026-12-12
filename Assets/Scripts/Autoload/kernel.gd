# 全局底座 , 只负责基础设施装配与模块装载 , 不写玩法 .
extends Node

# 底座装载进度：step 为当前步 , total 为总步数 , text 为展示文案 .
signal BootProgress(step: int, total: int, text: String)
# 底座装载结束：ok 为是否成功 , error 为失败原因 .
signal BootFinished(ok: bool, error: String)

# 模块插座清单 .
const MODULE_CATALOG := preload("res://Assets/Scripts/Core/module/ModuleCatalog.gd")
# 热更新服务 .
const HOT_UPDATE := preload("res://Assets/Scripts/Core/hotupdate/HotUpdateService.gd")
# 性能看门狗 .
const PERF_WATCH := preload("res://Assets/Scripts/Util/PerfWatch.gd")
# 分帧任务阀 .
const FRAME_JOBS := preload("res://Assets/Scripts/Core/frame/FrameJobs.gd")
# 网络服务 .
const NET := preload("res://Assets/Scripts/Net/NetService.gd")
# 社交服务 .
const SOCIAL := preload("res://Assets/Scripts/Net/SocialService.gd")
# 账号服务 .
const ACCOUNT := preload("res://Assets/Scripts/Core/platform/AccountService.gd")
# 角色名册 .
const ROSTER := preload("res://Assets/Scripts/Core/save/CharacterRoster.gd")
# 广告服务 .
const ADS := preload("res://Assets/Scripts/Core/platform/AdService.gd")
# 网络状态提示 .
const NOTIFIER := preload("res://Assets/Scripts/Net/NetworkNotifier.gd")

# 关窗等待上传的上限秒数 , 超时也强制退出 .
const QUIT_FLUSH_TIMEOUT := 5.0

# 日志工具 .
var Log: GameLog
# 服务注册表 .
var Services: ServiceRegistry
# 全局事件总线 .
var Events: EventBus
# 配置库 .
var Config: ConfigDB
# 存档仓库 .
var Saves: SaveStore
# 角色名册 .
var Roster: ROSTER
# 内容寻址网关 .
var Assets: AssetGateway
# 平台桥 .
var Platform: PlatformBridge
# 场景路由 .
var Scene: SceneRouter
# 热更新服务 .
var HotUpdate: HOT_UPDATE
# 网络服务 .
var Net: NET
# 社交服务 .
var Social: SOCIAL
# 账号服务 .
var Account: ACCOUNT
# 广告服务 .
var Ads: ADS
# 网络状态提示节点 .
var Notifier: Node
# 性能看门狗节点 .
var Perf: Node
# 分帧任务阀节点 .
var Jobs: Node

# 已装载模块表 , 键为模块 id .
var modules: Dictionary = {}
# 模块装载顺序 , 卸载时反向遍历 .
var activeOrder: Array = []
# 是否已经完成一次装载 .
var booted := false
# 是否正在装载 , 防止重入 .
var booting := false
# 是否正在退出 , 防止重复触发关窗流程 .
var quitting := false


# Godot 就绪回调：装配全部底座服务并把模块留在待装载状态 .
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Log = GameLog.new()
	Services = ServiceRegistry.new()
	Config = ConfigDB.new()
	Events = EventBus.new()
	Events.name = "EventBus"
	add_child(Events)
	Saves = SaveStore.new()
	Saves.name = "SaveStore"
	add_child(Saves)
	Roster = ROSTER.new()
	Roster.name = "CharacterRoster"
	add_child(Roster)
	Roster.Setup(Saves)
	Scene = SceneRouter.new()
	Scene.name = "SceneRouter"
	add_child(Scene)
	Platform = PlatformBridge.new()
	Assets = AssetGateway.new()
	var _gameConfig := Config.Config()
	Platform.Setup(_gameConfig)
	Assets.Setup(Platform, _gameConfig)
	HotUpdate = HOT_UPDATE.new()
	HotUpdate.name = "HotUpdateService"
	add_child(HotUpdate)
	HotUpdate.Setup(self, Assets, Platform, _gameConfig)
	# 底座级四服务在 Kernel.Boot() 之前就要用 , 不写 module.gd , 不进 modules.json .
	Net = NET.new()
	Net.name = "NetService"
	add_child(Net)
	Net.Setup(self, _gameConfig)
	Social = SOCIAL.new()
	Social.name = "SocialService"
	add_child(Social)
	Social.Setup(self, _gameConfig)
	Account = ACCOUNT.new()
	Account.name = "AccountService"
	add_child(Account)
	Account.Setup(self, _gameConfig)
	Ads = ADS.new()
	Ads.name = "AdService"
	add_child(Ads)
	Ads.Setup(self, _gameConfig)
	# 网络状态只发 UI_TOAST , 提示界面由 UI 层接 .
	Notifier = NOTIFIER.new()
	Notifier.name = "NetworkNotifier"
	add_child(Notifier)
	Notifier.Setup(self)
	Perf = PERF_WATCH.new()
	Perf.name = "PerfWatch"
	add_child(Perf)
	Events.Perf = Perf
	Jobs = FRAME_JOBS.new()
	Jobs.name = "FrameJobs"
	add_child(Jobs)
	Jobs.set("Perf", Perf)
	Services.Register(ConstDefine.SERVICE_EVENTS, Events)
	Services.Register(ConstDefine.SERVICE_CONFIG, Config)
	Services.Register(ConstDefine.SERVICE_SAVES, Saves)
	Services.Register(ConstDefine.SERVICE_ASSETS, Assets)
	Services.Register(ConstDefine.SERVICE_SCENE, Scene)
	Services.Register(ConstDefine.SERVICE_PLATFORM, Platform)
	Services.Register(ConstDefine.SERVICE_HOTUPDATE, HotUpdate)
	Services.Register(ConstDefine.SERVICE_NET, Net)
	Services.Register(ConstDefine.SERVICE_SOCIAL, Social)
	Services.Register(ConstDefine.SERVICE_ACCOUNT, Account)
	Services.Register(ConstDefine.SERVICE_ADS, Ads)
	Saves.LoadGame()
	# 关窗要等最后一次上传落地 , 服务器卡住时用超时兜底 .
	get_tree().auto_accept_quit = false
	Log.Info("Kernel ready", {"godot": Engine.get_version_info().string, "content": Assets.RemoteVersion()})


# 按服务 id 取服务 , 不存在返回空 .
func GetService(id: Variant) -> Variant:
	return Services.GetService(StringName(id))


# 按服务 id 取服务 , 不存在时报错并返回空 .
func RequireService(id: Variant) -> Variant:
	return Services.Require(StringName(id))


# 判断服务是否已注册 .
func HasService(id: Variant) -> bool:
	return Services.Has(StringName(id))


# 按模块 id 取已装载模块 , 未装载返回空 .
func GetModule(id: String) -> Node:
	return modules.get(id)


# 判断模块是否已装载并激活 .
func IsModuleActive(id: String) -> bool:
	return modules.has(id) and activeOrder.has(id)


# 取当前已激活模块的顺序副本 .
func ActiveModules() -> Array:
	return activeOrder.duplicate()


# 装载全部已启用模块 , 成功返回 true .
func Boot() -> bool:
	if booted:
		return true
	if booting:
		return false
	booting = true
	var _moduleConfig := Config.ModulesConfig()
	var _enabled: Array = _moduleConfig.get("enabled", [])
	var _disabled: Array = _moduleConfig.get("disabled", [])
	# 命令行临时关模块 , 给隔离验收用 .
	for _arg in OS.get_cmdline_user_args():
		var _text := str(_arg)
		if _text.begins_with("--disable-modules="):
			for _id in _text.trim_prefix("--disable-modules=").split(",", false):
				_disabled.append(_id.strip_edges())
	if _enabled.is_empty():
		_enabled = MODULE_CATALOG.AllIds()
	var _enabledSet: Dictionary = {}
	for _id in _enabled:
		_enabledSet[str(_id)] = true
	for _id in _disabled:
		_enabledSet.erase(str(_id))
	var _order: Array = []
	var _state: Dictionary = {}
	for _id in _enabledSet.keys():
		if not VisitModule(str(_id), _enabledSet, _state, _order, []):
			Log.Warn("模块依赖未满足，已跳过整条链: " + str(_id))
	var _total := _order.size()
	var _step := 0
	for _id in _order:
		_step += 1
		BootProgress.emit(_step, _total + 1, "装载模块 " + _id)
		await get_tree().process_frame
		var _def := MODULE_CATALOG.GetDefinition(str(_id))
		var _scriptPath := str(_def.get("path", ""))
		if not ResourceLoader.exists(_scriptPath):
			Log.Error("模块脚本不存在: " + _scriptPath)
			continue
		var _depOk := true
		for _dep in _def.get("deps", []):
			if not activeOrder.has(str(_dep)):
				_depOk = false
				Log.Warn("依赖未激活，跳过模块 %s（缺 %s）" % [_id, _dep])
				break
		if not _depOk:
			continue
		var _moduleScript := load(_scriptPath) as Script
		if _moduleScript == null:
			Log.Error("模块脚本加载失败: " + _scriptPath)
			continue
		if _moduleScript is GDScript and not (_moduleScript as GDScript).can_instantiate():
			Log.Error("模块脚本未编译通过，已跳过: " + _scriptPath)
			continue
		var _module: Variant = _moduleScript.new()
		if not (_module is Node):
			Log.Error("模块必须继承 Node: " + str(_id))
			continue
		var _node := _module as Node
		_node.name = "Mod_" + str(_id)
		add_child(_node)
		if _node.has_method("Configure"):
			_node.call("Configure", self, {"id": str(_id), "deps": _def.get("deps", [])})
		var _setupOk := true
		if _node.has_method("Setup"):
			_setupOk = bool(_node.call("Setup"))
		if not _setupOk:
			Log.Error("模块 Setup 失败: " + str(_id))
			_node.queue_free()
			continue
		var _activateOk := true
		if _node.has_method("Activate"):
			_activateOk = bool(_node.call("Activate"))
		if not _activateOk:
			Log.Error("模块 Activate 失败: " + str(_id))
			if _node.has_method("Teardown"):
				_node.call("Teardown")
			_node.queue_free()
			continue
		modules[str(_id)] = _node
		activeOrder.append(str(_id))
	booting = false
	var _requiredMissing: Array = []
	for _id in _enabledSet.keys():
		if MODULE_CATALOG.IsRequired(str(_id)) and not activeOrder.has(str(_id)):
			_requiredMissing.append(str(_id))
	if not _requiredMissing.is_empty():
		var _message := "必需模块未装载: " + " / ".join(_requiredMissing)
		Log.Error(_message)
		BootFinished.emit(false, _message)
		return false
	booted = true
	BootProgress.emit(_total + 1, _total + 1, "进入游戏")
	BootFinished.emit(true, "")
	Log.Info("Modules active", activeOrder)
	return true


# 深度优先解析模块依赖 , 产出装载顺序 .
func VisitModule(id: String, enabled: Dictionary, state: Dictionary, order: Array, stack: Array) -> bool:
	if not enabled.has(id):
		return false
	if int(state.get(id, 0)) == 2:
		return true
	if int(state.get(id, 0)) == 1:
		Log.Error("模块循环依赖: " + " -> ".join(stack + [id]))
		return false
	var _def := MODULE_CATALOG.GetDefinition(id)
	if _def.is_empty():
		Log.Error("未知模块: " + id)
		return false
	state[id] = 1
	stack.append(id)
	for _dep in _def.get("deps", []):
		var _depId := str(_dep)
		if not enabled.has(_depId):
			stack.pop_back()
			state[id] = 0
			return false
		if not VisitModule(_depId, enabled, state, order, stack):
			stack.pop_back()
			state[id] = 0
			return false
	stack.pop_back()
	state[id] = 2
	if not order.has(id):
		order.append(id)
	return true


# 反向卸载全部模块并清空底座服务 , 等最后一次上传落地 .
func Shutdown() -> void:
	for _i in range(activeOrder.size() - 1, -1, -1):
		var _id := str(activeOrder[_i])
		var _module: Node = modules.get(_id)
		if _module != null and is_instance_valid(_module):
			if _module.has_method("Deactivate"):
				_module.call("Deactivate")
			if _module.has_method("Teardown"):
				_module.call("Teardown")
			_module.queue_free()
		modules.erase(_id)
	activeOrder.clear()
	booted = false
	await Saves.FlushAsync()
	Services.clear()
	Events.clear()


# Godot 通知回调：拦关窗请求走带上传的退出流程 .
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		OnCloseRequest()


# 接住关窗请求 , 触发一次带超时的上传退出 .
func OnCloseRequest() -> void:
	if quitting:
		return
	quitting = true
	FlushAndQuit()
	get_tree().create_timer(QUIT_FLUSH_TIMEOUT).timeout.connect(QuitNow, CONNECT_ONE_SHOT)


# 等存档上传落地后再退出 .
func FlushAndQuit() -> void:
	await Saves.FlushAsync()
	QuitNow()


# 真正退出进程 .
func QuitNow() -> void:
	get_tree().quit()
