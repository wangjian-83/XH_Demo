extends TTSDK
class_name TT
# 直播状态变化时触发
signal on_feed_status_change(params: OnFeedStatusChangeArg)

# 小程序切到后台隐藏时触发
signal on_hide()

# 用户触发分享时触发
signal on_share_app_message(args_0: OnShareAppMessageArg)

# 小程序回到前台显示时触发
signal on_show(game_show_params: OnShowArg)

# 添加桌面快捷方式, 等待异步任务完成后返回
func add_shortcut() -> TTAsyncAddShortcut:
	# 创建对应的异步任务
	var task = TTAsyncAddShortcut.new(self)
	await task.invoke()
	return task

# 发起授权, 等待异步任务完成后返回
func authorize(...args: Array[Variant]) -> TTAsyncAuthorize:
	# 创建对应的异步任务
	var task = TTAsyncAuthorize.new(self)
	task._args_assign(args)
	await task.invoke()
	return task

# 创建授权异步任务但不立即执行
func authorize_async() -> TTAsyncAuthorize:
	return TTAsyncAuthorize.new(self)

# 创建横幅广告节点并挂到当前节点
func create_banner_ad(param: Dictionary) -> BannerAd:
	# 转换参数为 js 参数数组
	var args = TTUtils.godot2js_args([param])
	# 调用 js 创建横幅广告
	var jso = TTUtils.invoke_js_argv(_get_javascript_object(), 'createBannerAd', args)
	# 包装为横幅广告节点
	var node = BannerAd.new(jso)
	add_child(node)
	return node

# 查询直播订阅状态, 等待异步结果返回
func check_feed_subscribe_status(...args: Array[Variant]) -> TTAsyncCheckFeedSubscribeStatus:
	# 创建对应的异步任务
	var task = TTAsyncCheckFeedSubscribeStatus.new(self)
	task._args_assign(args)
	await task.invoke()
	return task

# 创建直播订阅状态查询任务但不立即执行
func check_feed_subscribe_status_async() -> TTAsyncCheckFeedSubscribeStatus:
	return TTAsyncCheckFeedSubscribeStatus.new(self)

# 查询场景参数, 等待异步结果返回
func check_scene(...args: Array[Variant]) -> TTAsyncCheckScene:
	# 创建对应的异步任务
	var task = TTAsyncCheckScene.new(self)
	task._args_assign(args)
	await task.invoke()
	return task

# 创建场景查询任务但不立即执行
func check_scene_async() -> TTAsyncCheckScene:
	return TTAsyncCheckScene.new(self)

# 检查登录会话, 等待异步结果返回
func check_session() -> TTAsyncCheckSession:
	# 创建对应的异步任务
	var task = TTAsyncCheckSession.new(self)
	await task.invoke()
	return task

# 检查桌面快捷方式, 等待异步结果返回
func check_shortcut() -> TTAsyncCheckShortcut:
	# 创建对应的异步任务
	var task = TTAsyncCheckShortcut.new(self)
	await task.invoke()
	return task

# 退出小程序, 等待异步结果返回
func exit_mini_program(...args: Array[Variant]) -> TTAsyncExitMiniProgram:
	# 创建对应的异步任务
	var task = TTAsyncExitMiniProgram.new(self)
	task._args_assign(args)
	await task.invoke()
	return task

# 创建退出小程序任务但不立即执行
func exit_mini_program_async() -> TTAsyncExitMiniProgram:
	return TTAsyncExitMiniProgram.new(self)

# 同步读取环境信息
func get_env_info_sync() -> EnvInfo:
	return EnvInfo.new(TTUtils.invoke_js(_get_javascript_object(), 'getEnvInfoSync'))

# 同步读取启动参数
func get_launch_options_sync() -> GetLaunchOptionsSyncResult:
	return GetLaunchOptionsSyncResult.new(TTUtils.invoke_js(_get_javascript_object(), 'getLaunchOptionsSync'))

# 读取用户设置, 等待异步结果返回
func get_setting() -> TTAsyncGetSetting:
	# 创建对应的异步任务
	var task = TTAsyncGetSetting.new(self)
	await task.invoke()
	return task

# 读取系统信息, 等待异步结果返回
func get_system_info() -> TTAsyncGetSystemInfo:
	# 创建对应的异步任务
	var task = TTAsyncGetSystemInfo.new(self)
	await task.invoke()
	return task

# 同步读取系统信息
func get_system_info_sync() -> SystemInfo:
	return SystemInfo.new(TTUtils.invoke_js(_get_javascript_object(), 'getSystemInfoSync'))

# 创建网格游戏面板节点并挂到当前节点
func create_grid_game_panel(params: Dictionary) -> GridGamePanel:
	# 转换参数为 js 参数数组
	var args = TTUtils.godot2js_args([params])
	# 调用 js 创建网格游戏面板
	var jso = TTUtils.invoke_js_argv(_get_javascript_object(), 'createGridGamePanel', args)
	# 包装为网格游戏面板节点
	var node = GridGamePanel.new(jso)
	add_child(node)
	return node

# 按地址创建视频流, 优先使用平台实现
func create_video_stream(url: String) -> VideoStream:
	if ClassDB.class_exists("TTVideoStream"):
		# 平台存在原生视频流时直接实例化
		var stream: VideoStream = ClassDB.instantiate("TTVideoStream")
		stream.set_file(url)
		return stream

	if url.get_extension().to_lower() == "ogv":
		# ogv 地址回退到 Godot 内置视频流
		var stream := VideoStreamTheora.new()
		stream.set_file(url)
		return stream

	# 其他格式使用模拟视频流
	var stream: VideoStream = load("res://addons/ttsdk/mock/video.gd").new()
	stream.set_file(url)
	return stream

# 隐藏分享菜单, 等待异步结果返回
func hide_share_menu() -> TTAsyncHideShareMenu:
	# 创建对应的异步任务
	var task = TTAsyncHideShareMenu.new(self)
	await task.invoke()
	return task

# 创建插屏广告节点并挂到当前节点
func create_interstitial_ad(params: Dictionary) -> InterstitialAd:
	# 转换参数为 js 参数数组
	var args = TTUtils.godot2js_args([params])
	# 调用 js 创建插屏广告
	var jso = TTUtils.invoke_js_argv(_get_javascript_object(), 'createInterstitialAd', args)
	# 包装为插屏广告节点
	var node = InterstitialAd.new(jso)
	add_child(node)
	return node

# 加载分包, 等待异步结果返回
func load_subpackage(...args: Array[Variant]) -> TTAsyncLoadSubpackage:
	# 创建对应的异步任务
	var task = TTAsyncLoadSubpackage.new(self)
	task._args_assign(args)
	await task.invoke()
	return task

# 创建分包加载任务但不立即执行
func load_subpackage_async() -> TTAsyncLoadSubpackage:
	return TTAsyncLoadSubpackage.new(self)

# 登录小程序, 等待异步结果返回
func login(...args: Array[Variant]) -> TTAsyncLogin:
	# 创建对应的异步任务
	var task = TTAsyncLogin.new(self)
	task._args_assign(args)
	await task.invoke()
	return task

# 创建登录任务但不立即执行
func login_async() -> TTAsyncLogin:
	return TTAsyncLogin.new(self)

# 跳转到指定场景, 等待异步结果返回
func navigate_to_scene(...args: Array[Variant]) -> TTAsyncNavigateToScene:
	# 创建对应的异步任务
	var task = TTAsyncNavigateToScene.new(self)
	task._args_assign(args)
	await task.invoke()
	return task

# 创建场景跳转任务但不立即执行
func navigate_to_scene_async() -> TTAsyncNavigateToScene:
	return TTAsyncNavigateToScene.new(self)

# 跳转到视频页面, 等待异步结果返回
func navigate_to_video_view(...args: Array[Variant]) -> TTAsyncNavigateToVideoView:
	# 创建对应的异步任务
	var task = TTAsyncNavigateToVideoView.new(self)
	task._args_assign(args)
	await task.invoke()
	return task

# 创建视频页面跳转任务但不立即执行
func navigate_to_video_view_async() -> TTAsyncNavigateToVideoView:
	return TTAsyncNavigateToVideoView.new(self)

# 打开设置页, 等待异步结果返回
func open_setting() -> TTAsyncOpenSetting:
	# 创建对应的异步任务
	var task = TTAsyncOpenSetting.new(self)
	await task.invoke()
	return task

# 上报埋点数据
func report_analytics(event: String, data: Dictionary) -> void:
	# 转换参数为 js 参数数组
	var args = TTUtils.godot2js_args([event, data])
	TTUtils.invoke_js_argv(_get_javascript_object(), 'reportAnalytics', args)

# 上报场景信息, 等待异步结果返回
func report_scene(...args: Array[Variant]) -> TTAsyncReportScene:
	# 创建对应的异步任务
	var task = TTAsyncReportScene.new(self)
	task._args_assign(args)
	await task.invoke()
	return task

# 创建场景上报任务但不立即执行
func report_scene_async() -> TTAsyncReportScene:
	return TTAsyncReportScene.new(self)

# 请求直播订阅, 等待异步结果返回
func request_feed_subscribe(...args: Array[Variant]) -> TTAsyncRequestFeedSubscribe:
	# 创建对应的异步任务
	var task = TTAsyncRequestFeedSubscribe.new(self)
	task._args_assign(args)
	await task.invoke()
	return task

# 创建直播订阅请求任务但不立即执行
func request_feed_subscribe_async() -> TTAsyncRequestFeedSubscribe:
	return TTAsyncRequestFeedSubscribe.new(self)

# 请求订阅消息, 等待异步结果返回
func request_subscribe_message(...args: Array[Variant]) -> TTAsyncRequestSubscribeMessage:
	# 创建对应的异步任务
	var task = TTAsyncRequestSubscribeMessage.new(self)
	task._args_assign(args)
	await task.invoke()
	return task

# 创建订阅消息请求任务但不立即执行
func request_subscribe_message_async() -> TTAsyncRequestSubscribeMessage:
	return TTAsyncRequestSubscribeMessage.new(self)

# 同步重启小程序
func restart_mini_program_sync() -> void:
	TTUtils.invoke_js(_get_javascript_object(), 'restartMiniProgramSync')

# 创建激励视频广告节点并挂到当前节点
func create_rewarded_video_ad(params: Dictionary) -> RewardedVideoAd:
	# 转换参数为 js 参数数组
	var args = TTUtils.godot2js_args([params])
	# 调用 js 创建激励视频广告
	var jso = TTUtils.invoke_js_argv(_get_javascript_object(), 'createRewardedVideoAd', args)
	# 包装为激励视频广告节点
	var node = RewardedVideoAd.new(jso)
	add_child(node)
	return node

# 分享应用消息, 等待异步结果返回
func share_app_message(...args: Array[Variant]) -> TTAsyncShareAppMessage:
	# 创建对应的异步任务
	var task = TTAsyncShareAppMessage.new(self)
	task._args_assign(args)
	await task.invoke()
	return task

# 创建应用消息分享任务但不立即执行
func share_app_message_async() -> TTAsyncShareAppMessage:
	return TTAsyncShareAppMessage.new(self)

# 分享消息给好友, 等待异步结果返回
func share_message_to_friend(...args: Array[Variant]) -> TTAsyncShareMessageToFriend:
	# 创建对应的异步任务
	var task = TTAsyncShareMessageToFriend.new(self)
	task._args_assign(args)
	await task.invoke()
	return task

# 创建好友分享任务但不立即执行
func share_message_to_friend_async() -> TTAsyncShareMessageToFriend:
	return TTAsyncShareMessageToFriend.new(self)

# 展示抖音开放授权, 等待异步结果返回
func show_douyin_open_auth(...args: Array[Variant]) -> TTAsyncShowDouyinOpenAuth:
	# 创建对应的异步任务
	var task = TTAsyncShowDouyinOpenAuth.new(self)
	task._args_assign(args)
	await task.invoke()
	return task

# 创建抖音开放授权任务但不立即执行
func show_douyin_open_auth_async() -> TTAsyncShowDouyinOpenAuth:
	return TTAsyncShowDouyinOpenAuth.new(self)

# 显示分享菜单, 等待异步结果返回
func show_share_menu() -> TTAsyncShowShareMenu:
	# 创建对应的异步任务
	var task = TTAsyncShowShareMenu.new(self)
	await task.invoke()
	return task

# 读取剪贴板数据, 等待异步结果返回
func get_clipboard_data() -> TTAsyncGetClipboardData:
	# 创建对应的异步任务
	var task = TTAsyncGetClipboardData.new(self)
	await task.invoke()
	return task

# 写入剪贴板数据, 等待异步结果返回
func set_clipboard_data(...args: Array[Variant]) -> TTAsyncSetClipboardData:
	# 创建对应的异步任务
	var task = TTAsyncSetClipboardData.new(self)
	task._args_assign(args)
	await task.invoke()
	return task

# 创建剪贴板写入任务但不立即执行
func set_clipboard_data_async() -> TTAsyncSetClipboardData:
	return TTAsyncSetClipboardData.new(self)

# 读取菜单按钮布局
func get_menu_button_layout() -> MenuButtonLayout:
	return MenuButtonLayout.new(TTUtils.invoke_js(_get_javascript_object(), 'getMenuButtonLayout'))

# 隐藏加载提示, 等待异步结果返回
func hide_loading() -> TTAsyncHideLoading:
	# 创建对应的异步任务
	var task = TTAsyncHideLoading.new(self)
	await task.invoke()
	return task

# 显示加载提示, 等待异步结果返回
func show_loading(...args: Array[Variant]) -> TTAsyncShowLoading:
	# 创建对应的异步任务
	var task = TTAsyncShowLoading.new(self)
	task._args_assign(args)
	await task.invoke()
	return task

# 创建加载提示任务但不立即执行
func show_loading_async() -> TTAsyncShowLoading:
	return TTAsyncShowLoading.new(self)

# 读取用户信息, 等待异步结果返回
func get_user_info(...args: Array[Variant]) -> TTAsyncGetUserInfo:
	# 创建对应的异步任务
	var task = TTAsyncGetUserInfo.new(self)
	task._args_assign(args)
	await task.invoke()
	return task

# 创建用户信息查询任务但不立即执行
func get_user_info_async() -> TTAsyncGetUserInfo:
	return TTAsyncGetUserInfo.new(self)

# 获取启动参数的结果对象 .
class GetLaunchOptionsSyncResult extends TTObject:
	# 启动场景值
	var scene: String:
		get:
			return _get_by_key_with_default('scene', '')
	
	# 启动时的查询参数
	var query: Dictionary:
		get:
			# 读取 js 中的查询字段
			var jso = _get_by_key('query')
			if jso != null:
				query = TTUtils.dictionary_from_js(jso)
			return query
	
	# 启动时的附加参数
	var extra: Dictionary:
		get:
			# 读取 js 中的附加字段
			var jso = _get_by_key('extra')
			if jso != null:
				extra = TTUtils.dictionary_from_js(jso)
			return extra
	
	# 格式化为调试字符串
	func _to_string() -> String:
		return 'GetLaunchOptionsSyncResult{ ' \
		  + 'scene=' + str(scene) + ', ' \
		  + 'query=' + str(query) + ', ' \
		  + 'extra=' + str(extra) + ', ' \
		+ '}'
	
# 视频流状态变化事件的参数对象 .
class OnFeedStatusChangeArg extends TTObject:
	# 状态类型
	var type: String:
		get:
			return _get_by_key_with_default('type', '')
	
	# 格式化为调试字符串
	func _to_string() -> String:
		return 'OnFeedStatusChangeArg{ ' \
		  + 'type=' + str(type) + ', ' \
		+ '}'
	
# 分享操作事件的参数对象 .
class OnShareAppMessageArg extends TTObject:
	# 分享渠道
	var channel: String:
		get:
			return _get_by_key_with_default('channel', '')
	
	# 格式化为调试字符串
	func _to_string() -> String:
		return 'OnShareAppMessageArg{ ' \
		  + 'channel=' + str(channel) + ', ' \
		+ '}'
	
# 小程序切到前台事件的参数对象 .
class OnShowArg extends TTObject:
	# 启动时的查询参数
	var query: Dictionary:
		get:
			# 读取 js 中的查询字段
			var jso = _get_by_key('query')
			if jso != null:
				query = TTUtils.dictionary_from_js(jso)
			return query
	
	# 场景值
	var scene: String:
		get:
			return _get_by_key_with_default('scene', '')
	
	# 子场景值
	var sub_scene: String:
		get:
			return _get_by_key_with_default('subScene', '')
	
	# 分享票据
	var share_ticket: String:
		get:
			return _get_by_key_with_default('shareTicket', '')
	
	# 来源信息
	var referer_info: RefererInfo:
		get:
			if referer_info == null:
				# 读取 js 中的来源信息
				var jso = _get_by_key('refererInfo')
				if jso != null:
					referer_info = RefererInfo.new(jso)
			return referer_info
	
	# 展示来源
	var show_from: Variant:
		get:
			return _get_by_key_with_default('showFrom', null)
	
	# 启动来源
	var launch_from: String:
		get:
			return _get_by_key_with_default('launch_from', '')
	
	# 页面路径
	var location: String:
		get:
			return _get_by_key_with_default('location', '')
	
	# 分享来源信息对象 .
	class RefererInfo extends TTObject:
		# 来源应用编号
		var app_id: String:
			get:
				return _get_by_key_with_default('appId', '')
		
		# 来源附加数据
		var extra_data: Dictionary:
			get:
				# 读取 js 中的附加数据
				var jso = _get_by_key('extraData')
				if jso != null:
					extra_data = TTUtils.dictionary_from_js(jso)
				return extra_data
		
		# 格式化为调试字符串
		func _to_string() -> String:
			return 'RefererInfo{ ' \
			  + 'app_id=' + str(app_id) + ', ' \
			  + 'extra_data=' + str(extra_data) + ', ' \
			+ '}'
		
	# 格式化为调试字符串
	func _to_string() -> String:
		# 拼接各字段的调试字符串
		return 'OnShowArg{ ' \
		  + 'query=' + str(query) + ', ' \
		  + 'scene=' + str(scene) + ', ' \
		  # 拼接场景与来源字段
		  + 'sub_scene=' + str(sub_scene) + ', ' \
		  + 'share_ticket=' + str(share_ticket) + ', ' \
		  + 'referer_info=' + str(referer_info) + ', ' \
		  + 'show_from=' + str(show_from) + ', ' \
		  + 'launch_from=' + str(launch_from) + ', ' \
		  + 'location=' + str(location) + ', ' \
		+ '}'
	
# 运行环境信息对象 .
class EnvInfo extends TTObject:
	# 小程序信息
	var microapp: Microapp:
		get:
			if microapp == null:
				# 读取 js 中的小程序信息
				var jso = _get_by_key('microapp')
				if jso != null:
					microapp = Microapp.new(jso)
			return microapp
	
	# 插件信息
	var plugin: Dictionary:
		get:
			# 读取 js 中的插件信息
			var jso = _get_by_key('plugin')
			if jso != null:
				plugin = TTUtils.dictionary_from_js(jso)
			return plugin
	
	# 通用信息
	var common: Common:
		get:
			if common == null:
				# 读取 js 中的通用信息
				var jso = _get_by_key('common')
				if jso != null:
					common = Common.new(jso)
			return common
	
	# 小程序基础信息对象 .
	class Microapp extends TTObject:
		# 小程序版本
		var mp_version: String:
			get:
				return _get_by_key_with_default('mpVersion', '')
		
		# 运行环境类型
		var env_type: String:
			get:
				return _get_by_key_with_default('envType', '')
		
		# 应用编号
		var app_id: String:
			get:
				return _get_by_key_with_default('appId', '')
		
		# 格式化为调试字符串
		func _to_string() -> String:
			return 'Microapp{ ' \
			  + 'mp_version=' + str(mp_version) + ', ' \
			  + 'env_type=' + str(env_type) + ', ' \
			  + 'app_id=' + str(app_id) + ', ' \
			+ '}'
		
	# 通用目录信息对象 .
	class Common extends TTObject:
		# 用户数据目录
		var user_data_path: String:
			get:
				return _get_by_key_with_default('USER_DATA_PATH', '')
		
		# 格式化为调试字符串
		func _to_string() -> String:
			return 'Common{ ' \
			  + 'user_data_path=' + str(user_data_path) + ', ' \
			+ '}'
		
	# 格式化为调试字符串
	func _to_string() -> String:
		return 'EnvInfo{ ' \
		  + 'microapp=' + str(microapp) + ', ' \
		  + 'plugin=' + str(plugin) + ', ' \
		  + 'common=' + str(common) + ', ' \
		+ '}'
	
# 设备系统信息对象 .
class SystemInfo extends TTObject:
	# 操作系统
	var system: String:
		get:
			return _get_by_key_with_default('system', '')
	
	# 平台标识
	var platform: String:
		get:
			return _get_by_key_with_default('platform', '')
	
	# 设备品牌
	var brand: String:
		get:
			return _get_by_key_with_default('brand', '')
	
	# 设备型号
	var model: String:
		get:
			return _get_by_key_with_default('model', '')
	
	# 系统版本
	var version: String:
		get:
			return _get_by_key_with_default('version', '')
	
	# 应用名称
	var app_name: String:
		get:
			return _get_by_key_with_default('appName', '')
	
	# 原生 SDK 版本
	var native_sdk_version: String:
		get:
			return _get_by_key_with_default('nativeSDKVersion', '')
	
	# SDK 版本
	var sdk_version: String:
		get:
			return _get_by_key_with_default('SDKVersion', '')
	
	# SDK 更新版本
	var sdk_update_version: String:
		get:
			return _get_by_key_with_default('SDKUpdateVersion', '')
	
	# 屏幕宽度
	var screen_width: Variant:
		get:
			return _get_by_key_with_default('screenWidth', null)
	
	# 屏幕高度
	var screen_height: Variant:
		get:
			return _get_by_key_with_default('screenHeight', null)
	
	# 窗口宽度
	var window_width: Variant:
		get:
			return _get_by_key_with_default('windowWidth', null)
	
	# 窗口高度
	var window_height: Variant:
		get:
			return _get_by_key_with_default('windowHeight', null)
	
	# 状态栏高度
	var status_bar_height: Variant:
		get:
			return _get_by_key_with_default('statusBarHeight', null)
	
	# 安全区域
	var safe_area: SafeArea:
		get:
			if safe_area == null:
				# 读取 js 中的安全区域
				var jso = _get_by_key('safeArea')
				if jso != null:
					safe_area = SafeArea.new(jso)
			return safe_area
	
	# 像素密度
	var pixel_ratio: Variant:
		get:
			return _get_by_key_with_default('pixelRatio', null)
	
	# 字体大小设置
	var font_size_setting: Variant:
		get:
			return _get_by_key_with_default('fontSizeSetting', null)
	
	# 电量百分比
	var battery: Variant:
		get:
			return _get_by_key_with_default('battery', null)
	
	# 无线网络信号
	var wifi_signal: Variant:
		get:
			return _get_by_key_with_default('wifiSignal', null)
	
	# 系统语言
	var language: String:
		get:
			return _get_by_key_with_default('language', '')
	
	# 设备性能评分
	var device_score: DeviceScore:
		get:
			if device_score == null:
				# 读取 js 中的设备评分
				var jso = _get_by_key('deviceScore')
				if jso != null:
					device_score = DeviceScore.new(jso)
			return device_score
	
	# 屏幕宽高比
	var screen_ratio: Variant:
		get:
			return _get_by_key_with_default('screenRatio', null)
	
	# 设备方向
	var device_orientation: String:
		get:
			return _get_by_key_with_default('deviceOrientation', '')
	
	# 屏幕安全区域对象 .
	class SafeArea extends TTObject:
		# 左边界
		var left: Variant:
			get:
				return _get_by_key_with_default('left', null)
		
		# 右边界
		var right: Variant:
			get:
				return _get_by_key_with_default('right', null)
		
		# 上边界
		var top: Variant:
			get:
				return _get_by_key_with_default('top', null)
		
		# 下边界
		var bottom: Variant:
			get:
				return _get_by_key_with_default('bottom', null)
		
		# 宽度
		var width: Variant:
			get:
				return _get_by_key_with_default('width', null)
		
		# 高度
		var height: Variant:
			get:
				return _get_by_key_with_default('height', null)
		
		# 格式化为调试字符串
		func _to_string() -> String:
			return 'SafeArea{ ' \
			  + 'left=' + str(left) + ', ' \
			  + 'right=' + str(right) + ', ' \
			  + 'top=' + str(top) + ', ' \
			  + 'bottom=' + str(bottom) + ', ' \
			  + 'width=' + str(width) + ', ' \
			  + 'height=' + str(height) + ', ' \
			+ '}'
		
	# 设备性能评分对象 .
	class DeviceScore extends TTObject:
		# 处理器评分
		var cpu: Variant:
			get:
				return _get_by_key_with_default('cpu', null)
		
		# 图形处理器评分
		var gpu: Variant:
			get:
				return _get_by_key_with_default('gpu', null)
		
		# 内存评分
		var memory: Variant:
			get:
				return _get_by_key_with_default('memory', null)
		
		# 综合评分
		var overall: Variant:
			get:
				return _get_by_key_with_default('overall', null)
		
		# 格式化为调试字符串
		func _to_string() -> String:
			return 'DeviceScore{ ' \
			  + 'cpu=' + str(cpu) + ', ' \
			  + 'gpu=' + str(gpu) + ', ' \
			  + 'memory=' + str(memory) + ', ' \
			  + 'overall=' + str(overall) + ', ' \
			+ '}'
		
	# 格式化为调试字符串
	func _to_string() -> String:
		# 拼接各字段的调试字符串
		return 'SystemInfo{ ' \
		  # 拼接系统与设备基础字段
		  + 'system=' + str(system) + ', ' \
		  + 'platform=' + str(platform) + ', ' \
		  + 'brand=' + str(brand) + ', ' \
		  + 'model=' + str(model) + ', ' \
		  + 'version=' + str(version) + ', ' \
		  + 'app_name=' + str(app_name) + ', ' \
		  + 'native_sdk_version=' + str(native_sdk_version) + ', ' \
		  + 'sdk_version=' + str(sdk_version) + ', ' \
		  + 'sdk_update_version=' + str(sdk_update_version) + ', ' \
		  # 拼接屏幕与窗口尺寸字段
		  + 'screen_width=' + str(screen_width) + ', ' \
		  + 'screen_height=' + str(screen_height) + ', ' \
		  + 'window_width=' + str(window_width) + ', ' \
		  + 'window_height=' + str(window_height) + ', ' \
		  + 'status_bar_height=' + str(status_bar_height) + ', ' \
		  + 'safe_area=' + str(safe_area) + ', ' \
		  + 'pixel_ratio=' + str(pixel_ratio) + ', ' \
		  + 'font_size_setting=' + str(font_size_setting) + ', ' \
		  # 拼接电量与设备评分字段
		  + 'battery=' + str(battery) + ', ' \
		  + 'wifi_signal=' + str(wifi_signal) + ', ' \
		  + 'language=' + str(language) + ', ' \
		  + 'device_score=' + str(device_score) + ', ' \
		  + 'screen_ratio=' + str(screen_ratio) + ', ' \
		  + 'device_orientation=' + str(device_orientation) + ', ' \
		+ '}'
	
# 菜单按钮布局对象 .
class MenuButtonLayout extends TTObject:
	# 按钮宽度
	var width: Variant:
		get:
			return _get_by_key_with_default('width', null)
	
	# 按钮高度
	var height: Variant:
		get:
			return _get_by_key_with_default('height', null)
	
	# 上边距
	var top: Variant:
		get:
			return _get_by_key_with_default('top', null)
	
	# 下边距
	var bottom: Variant:
		get:
			return _get_by_key_with_default('bottom', null)
	
	# 右边距
	var right: Variant:
		get:
			return _get_by_key_with_default('right', null)
	
	# 左边距
	var left: Variant:
		get:
			return _get_by_key_with_default('left', null)
	
	# 格式化为调试字符串
	func _to_string() -> String:
		return 'MenuButtonLayout{ ' \
		  + 'width=' + str(width) + ', ' \
		  + 'height=' + str(height) + ', ' \
		  + 'top=' + str(top) + ', ' \
		  + 'bottom=' + str(bottom) + ', ' \
		  + 'right=' + str(right) + ', ' \
		  + 'left=' + str(left) + ', ' \
		+ '}'
	
# 进入场景树时注册全部事件监听
func _enter_tree() -> void:
	_register_event('onFeedStatusChange', 'offFeedStatusChange', 'on_feed_status_change', 1, [1,OnFeedStatusChangeArg])
	_register_event('onHide', 'offHide', 'on_hide', 0, [])
	_register_event('onShareAppMessage', 'offShareAppMessage', 'on_share_app_message', 1, [1,OnShareAppMessageArg])
	_register_event('onShow', 'offShow', 'on_show', 1, [1,OnShowArg])
