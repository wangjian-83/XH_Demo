# 全局底座。只负责创建基础服务和装载模块，不写玩法。
extends Node

# 底座装载进度：step 为当前步 , total 为总步数 , text 为展示文案 .
signal BootProgress(step: int, total: int, text: String)
# 底座装载结束：ok 为是否成功 , error 为失败原因 .
signal BootFinished(ok: bool, error: String)

# 模块清单。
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
var exitSaveHandler := Callable()
var quitSequence := 0
# 后台切出存档防重入锁 .
var backgroundFlushInFlight := false


# Godot 就绪回调：创建全部底座服务，模块先保持待装载状态。
func _ready() -> void:
	# 底座服务始终接收帧回调和退出通知 .
	process_mode = Node.PROCESS_MODE_ALWAYS
	Log = GameLog.new()
	Services = ServiceRegistry.new()
	# 创建配置库，事件总线和存档仓库 .
	Config = ConfigDB.new()
	Events = EventBus.new()
	Events.name = "EventBus"
	add_child(Events)
	Saves = SaveStore.new()
	Saves.name = "SaveStore"
	add_child(Saves)
	Saves.UploadSettled.connect(OnSaveUploadSettled)
	# 创建角色名册并绑定存档仓库 .
	Roster = ROSTER.new()
	Roster.name = "CharacterRoster"
	add_child(Roster)
	Roster.Setup(Saves)
	# 创建场景路由 , 平台桥和资源网关 .
	Scene = SceneRouter.new()
	Scene.name = "SceneRouter"
	add_child(Scene)
	Platform = PlatformBridge.new()
	Assets = AssetGateway.new()
	# 游戏配置 .
	var _gameConfig := Config.Config()
	Platform.Setup(_gameConfig)
	Assets.Setup(Platform, _gameConfig)
	HotUpdate = HOT_UPDATE.new()
	HotUpdate.name = "HotUpdateService"
	add_child(HotUpdate)
	HotUpdate.Setup(self, Assets, Platform, _gameConfig)
	# 四个底座服务在 Kernel.Boot() 之前就要用，所以在这里创建，不走 module.gd，也不登记到 modules.json。
	Net = NET.new()
	Net.name = "NetService"
	add_child(Net)
	Net.Setup(self, _gameConfig)
	BindPlatformLifecycle()
	# 创建社交服务 .
	Social = SOCIAL.new()
	Social.name = "SocialService"
	add_child(Social)
	Social.Setup(self, _gameConfig)
	# 创建账号服务 .
	Account = ACCOUNT.new()
	Account.name = "AccountService"
	add_child(Account)
	Account.Setup(self, _gameConfig)
	# 创建广告服务 .
	Ads = ADS.new()
	Ads.name = "AdService"
	add_child(Ads)
	Ads.Setup(self, _gameConfig)
	# 网络状态只发 UI_TOAST , 提示界面由 UI 层接 .
	Notifier = NOTIFIER.new()
	Notifier.name = "NetworkNotifier"
	add_child(Notifier)
	Notifier.Setup(self)
	# 创建性能看门狗节点并挂到事件总线 .
	Perf = PERF_WATCH.new()
	Perf.name = "PerfWatch"
	add_child(Perf)
	Events.Perf = Perf
	# 创建分帧任务阀节点 .
	Jobs = FRAME_JOBS.new()
	Jobs.name = "FrameJobs"
	add_child(Jobs)
	Jobs.set("Perf", Perf)
	# 把底座服务逐个登记到服务注册表 .
	Services.Register(ConstDefine.SERVICE_EVENTS, Events)
	Services.Register(ConstDefine.SERVICE_CONFIG, Config)
	Services.Register(ConstDefine.SERVICE_SAVES, Saves)
	Services.Register(ConstDefine.SERVICE_ASSETS, Assets)
	# 登记资源，场景，平台和热更新服务 .
	Services.Register(ConstDefine.SERVICE_SCENE, Scene)
	Services.Register(ConstDefine.SERVICE_PLATFORM, Platform)
	Services.Register(ConstDefine.SERVICE_HOTUPDATE, HotUpdate)
	# 登记网络，社交，账号和广告服务 .
	Services.Register(ConstDefine.SERVICE_NET, Net)
	Services.Register(ConstDefine.SERVICE_SOCIAL, Social)
	Services.Register(ConstDefine.SERVICE_ACCOUNT, Account)
	Services.Register(ConstDefine.SERVICE_ADS, Ads)
	# 读取本地存档并配置关窗等待流程 .
	Saves.LoadGame()
	# 关窗时要等最后一次上传完成，服务器卡住就超时退出。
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
	# 模块启停配置 .
	var _moduleConfig := Config.ModulesConfig()
	# 启用模块列表 .
	var _enabled: Array = _moduleConfig.get("enabled", [])
	# 禁用模块列表 .
	var _disabled: Array = _moduleConfig.get("disabled", [])
	# 命令行临时关模块 , 给隔离验收用 .
	for _arg in OS.get_cmdline_user_args():
		# 当前启动参数文本 .
		var _text := str(_arg)
		if _text.begins_with("--disable-modules="):
			# 解析命令行禁用列表 .
			for _id in _text.trim_prefix("--disable-modules=").split(",", false):
				_disabled.append(_id.strip_edges())
	if _enabled.is_empty():
		_enabled = MODULE_CATALOG.AllIds()
	# 启用模块集合 .
	var _enabledSet: Dictionary = {}
	# 收集启用模块 .
	for _id in _enabled:
		_enabledSet[str(_id)] = true
	# 剔除禁用模块 .
	for _id in _disabled:
		_enabledSet.erase(str(_id))
	# 模块装载顺序 .
	var _order: Array = []
	# 模块状态表 .
	var _state: Dictionary = {}
	# 逐个排装载顺序 .
	for _id in _enabledSet.keys():
		if not VisitModule(str(_id), _enabledSet, _state, _order, []):
			Log.Warn("模块依赖未满足，已跳过整条链: " + str(_id))
	# 装载总步数 .
	var _total := _order.size()
	# 当前装载步数 .
	var _step := 0
	# 按顺序装载模块 .
	for _id in _order:
		_step += 1
		BootProgress.emit(_step, _total + 1, "装载模块 " + _id)
		await get_tree().process_frame
		# 模块定义 .
		var _def := MODULE_CATALOG.GetDefinition(str(_id))
		# 模块脚本路径 .
		var _scriptPath := str(_def.get("path", ""))
		if not ResourceLoader.exists(_scriptPath):
			Log.Error("模块脚本不存在: " + _scriptPath)
			continue
		# 依赖是否齐全 .
		var _depOk := true
		# 检查每个依赖 .
		for _dep in _def.get("deps", []):
			if not activeOrder.has(str(_dep)):
				_depOk = false
				Log.Warn("依赖未激活，跳过模块 %s（缺 %s）" % [_id, _dep])
				break
		if not _depOk:
			continue
		# 模块脚本资源 .
		var _moduleScript := load(_scriptPath) as Script
		if _moduleScript == null:
			Log.Error("模块脚本加载失败: " + _scriptPath)
			continue
		if _moduleScript is GDScript and not (_moduleScript as GDScript).can_instantiate():
			Log.Error("模块脚本未编译通过，已跳过: " + _scriptPath)
			continue
		# 模块实例 .
		var _module: Variant = _moduleScript.new()
		if not (_module is Node):
			Log.Error("模块必须继承 Node: " + str(_id))
			continue
		# 模块节点 .
		var _node := _module as Node
		_node.name = "Mod_" + str(_id)
		add_child(_node)
		if _node.has_method("Configure"):
			_node.call("Configure", self, {"id": str(_id), "deps": _def.get("deps", [])})
		# 模块 Setup 是否成功。
		var _setupOk := true
		if _node.has_method("Setup"):
			_setupOk = bool(_node.call("Setup"))
		if not _setupOk:
			Log.Error("模块 Setup 失败: " + str(_id))
			_node.queue_free()
			continue
		# 模块激活结果 .
		var _activateOk := true
		if _node.has_method("Activate"):
			_activateOk = bool(_node.call("Activate"))
		# 激活失败时回滚模块并跳过 .
		if not _activateOk:
			Log.Error("模块 Activate 失败: " + str(_id))
			if _node.has_method("Teardown"):
				_node.call("Teardown")
			_node.queue_free()
			continue
		# 记录已激活模块 .
		modules[str(_id)] = _node
		activeOrder.append(str(_id))
	booting = false
	# 缺失的必需模块 .
	var _requiredMissing: Array = []
	# 核对必需模块 .
	for _id in _enabledSet.keys():
		if MODULE_CATALOG.IsRequired(str(_id)) and not activeOrder.has(str(_id)):
			_requiredMissing.append(str(_id))
	if not _requiredMissing.is_empty():
		# 启动失败提示 .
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
	# 模块定义 .
	var _def := MODULE_CATALOG.GetDefinition(id)
	if _def.is_empty():
		Log.Error("未知模块: " + id)
		return false
	state[id] = 1
	stack.append(id)
	# 检查依赖模块 .
	for _dep in _def.get("deps", []):
		# 依赖模块 id .
		var _depId := str(_dep)
		if not enabled.has(_depId):
			stack.pop_back()
			state[id] = 0
			return false
		# 递归解析依赖模块的依赖 .
		if not VisitModule(_depId, enabled, state, order, stack):
			stack.pop_back()
			state[id] = 0
			return false
	# 依赖全部满足后标记完成并加入顺序 .
	stack.pop_back()
	state[id] = 2
	if not order.has(id):
		order.append(id)
	return true


# 反向卸载全部模块并清空底座服务 , 等最后一次上传落地 .
func Shutdown() -> void:
	# 反向卸载模块 .
	for _i in range(activeOrder.size() - 1, -1, -1):
		# 模块 id .
		var _id := str(activeOrder[_i])
		# 模块节点 .
		var _module: Node = modules.get(_id)
		if _module != null and is_instance_valid(_module):
			# 依次调用模块停用和卸载 .
			if _module.has_method("Deactivate"):
				_module.call("Deactivate")
			if _module.has_method("Teardown"):
				_module.call("Teardown")
			_module.queue_free()
		# 清空模块记录并等待最后一次存档上传 .
		modules.erase(_id)
	activeOrder.clear()
	booted = false
	await Saves.FlushAsync()
	# 清空服务注册表和事件总线 .
	Services.clear()
	Events.clear()


# Godot 通知回调：拦关窗与全平台切后台挂起走防重入存档上传，回到前台派发 APP_RESUMED .
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		OnCloseRequest()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		OnBackgroundFlush()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		OnForegroundResume("notification")


# 在常驻底座挂载小游戏切后台/回前台回调，避免随 Boot 场景释放而失效 .
func BindPlatformLifecycle() -> void:
	var _tt: Node = get_node_or_null("/root/tt")
	if _tt != null:
		if _tt.has_signal("on_hide") and not _tt.is_connected("on_hide", OnBackgroundFlush):
			_tt.connect("on_hide", OnBackgroundFlush)
		if _tt.has_signal("on_show") and not _tt.is_connected("on_show", OnTtShowResume):
			_tt.connect("on_show", OnTtShowResume)


# 抖音回前台回调 .
func OnTtShowResume() -> void:
	OnForegroundResume("tt.onShow")


# 切后台时先同步写本地待传快照 , 再防重入尝试后台上传 .
func OnBackgroundFlush() -> void:
	if Saves == null:
		return
	Saves.PersistPendingSnapshot()
	if backgroundFlushInFlight:
		return
	backgroundFlushInFlight = true
	await Saves.FlushAsync()
	backgroundFlushInFlight = false


# 回到前台广播恢复事件，供长连接重置退避重连 .
func OnForegroundResume(source: String) -> void:
	if Events != null:
		Events.Dispatch(Topics.APP_RESUMED, {"source": source})


# 接住关窗请求：先把未上传数据同步落本地待传快照 , 再按平台决定退出方式 .
func OnCloseRequest() -> void:
	if quitting:
		return
	if exitSaveHandler.is_valid() and not bool(exitSaveHandler.call()):
		return
	quitting = true
	quitSequence += 1
	var sequence := quitSequence
	if Saves != null:
		Saves.PersistPendingSnapshot()
	if not IsDesktopRuntime():
		# 手机小游戏关闭时进程会被平台回收 , 不等待网络 , 下次启动用本地快照补传 .
		QuitNow()
		return
	# 桌面端先隐藏窗口让玩家看到已经关闭 , 进程留后台继续上传 .
	HideWindowForClose()
	FlushAndQuit(sequence)
	get_tree().create_timer(QUIT_FLUSH_TIMEOUT).timeout.connect(onQuitTimeout.bind(sequence), CONNECT_ONE_SHOT)


# 是否桌面端运行时 , 用来区分关窗后要不要隐藏窗口等待后台上传 .
func IsDesktopRuntime() -> bool:
	if OS.has_feature("web") or OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		return false
	return OS.has_feature("pc")


# 桌面关窗时立即最小化隐藏窗口 , 主窗口不能直接 hide , 随后进程在后台传完退出 .
func HideWindowForClose() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not IsDesktopRuntime():
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)


# 后台上传存档 , 成功或失败都退出 ; 失败时本地待传快照留给下次启动补传 .
func FlushAndQuit(sequence: int) -> void:
	var _result: Dictionary = await Saves.FlushAsync()
	if not quitting or sequence != quitSequence:
		return
	QuitNow()


# 关窗上传超时兜底 , 超时也退出 , 本地待传快照仍在 .
func onQuitTimeout(sequence: int) -> void:
	if not quitting or sequence != quitSequence:
		return
	QuitNow()


# 存档上传成功后刷新本机退出快照指针版本 , 同机重登不会被误判成跨设备旧快照 .
func OnSaveUploadSettled(result: Dictionary) -> void:
	if not bool(result.get("ok", false)) or not bool(result.get("uploaded", false)):
		return
	if Account == null or Saves == null:
		return
	var _uid := int(Account.AuthUid())
	if _uid <= 0:
		return
	var _exitStore := load("res://Assets/Scripts/Adventure/ExitResumeStore.gd")
	if _exitStore != null:
		_exitStore.StampSaveRev(_uid, int(Saves.SaveRev))


# 真正退出进程 .
func QuitNow() -> void:
	get_tree().quit()
