# 网页与抖音后端 , 经官方 tt 节点拿登录凭据与广告 .
extends RefCounted

# 平台登录结束信号。
signal LoginFinished(result: Dictionary)
# 激励视频结束信号。
signal RewardAdFinished(result: Dictionary)

# 登录超时秒数 .
const LOGIN_TIMEOUT_SECONDS := 10.0
# 广告超时秒数 .
const AD_TIMEOUT_SECONDS := 15.0

# 平台段配置 .
var config: Dictionary = {}
# JavaScript 接口缓存 .
var ttJs: JavaScriptObject = null
# tt 节点缓存 .
var ttNode: Node = null
# 是否正在登录 .
var loginPending := false
# 登录序号 .
var loginSeq := 0
# 最近一次登录结果 .
var lastLoginResult: Dictionary = {}
# 是否正在展示广告 .
var adPending := false
# 广告序号 .
var adSeq := 0
# 最近一次广告结果 .
var lastAdResult: Dictionary = {}
# 当前激励视频节点 .
var rewardAd: Node = null


# 设置平台配置。
func Setup(configRef: Dictionary) -> void:
	config = configRef


# 当前环境能否走 tt .
func IsAvailable() -> bool:
	# 抖音 tt 节点 .
	var _ttNode := ResolveTt()
	if _ttNode != null and _ttNode.has_method("is_run_in_tt"):
		return bool(_ttNode.call("is_run_in_tt"))
	return JsInterface() != null


# 取官方 tt 节点 .
func ResolveTt() -> Node:
	if ttNode != null and is_instance_valid(ttNode):
		return ttNode
	# 主循环对象 .
	var _main := Engine.get_main_loop()
	if _main is SceneTree:
		ttNode = (_main as SceneTree).root.get_node_or_null("tt") as Node
	return ttNode


# 登录 , 等 tt 回调或超时 .
func Login() -> Dictionary:
	if loginPending:
		return {"ok": false, "error": "loginInFlight"}
	# 抖音 tt 节点 .
	var _ttNode := ResolveTt()
	if _ttNode == null or not _ttNode.has_method("login_async"):
		return {"ok": false, "error": "ttUnavailable"}
	# 异步登录任务 .
	var _task: Variant = _ttNode.call("login_async")
	if _task == null or not (_task is Object):
		return {"ok": false, "error": "ttUnavailable"}
	# 标记登录中并启动超时计时 .
	loginPending = true
	loginSeq += 1
	lastLoginResult = {}
	StartTimeout(LOGIN_TIMEOUT_SECONDS, OnLoginTimeout.bind(loginSeq))
	# 绑定登录成功和失败回调 .
	if (_task as Object).has_signal("success"):
		(_task as Object).connect("success", OnTtLoginSuccess, CONNECT_ONE_SHOT)
	if (_task as Object).has_signal("fail"):
		(_task as Object).connect("fail", OnTtLoginFail, CONNECT_ONE_SHOT)
	if not (_task as Object).has_method("invoke"):
		loginPending = false
		return {"ok": false, "error": "ttUnavailable"}
	# 这里不 await invoke，结果通过 success/fail 信号返回。
	(_task as Object).call("invoke")
	if not loginPending:
		return lastLoginResult
	return await LoginFinished


# tt 登录成功回调 .
func OnTtLoginSuccess(res: Variant) -> void:
	if not loginPending:
		return
	loginPending = false
	# 读取平台返回的授权码并发出登录完成信号 .
	lastLoginResult = {
		"ok": true,
		"code": ReadString(res, ["code"], ""),
		"anonymousCode": ReadString(res, ["anonymous_code", "anonymousCode"], ""),
	}
	LoginFinished.emit(lastLoginResult)


# tt 登录失败回调 .
func OnTtLoginFail(res: Variant) -> void:
	if not loginPending:
		return
	loginPending = false
	lastLoginResult = {"ok": false, "error": ReadString(res, ["err_msg", "errMsg"], "loginFailed")}
	LoginFinished.emit(lastLoginResult)


# 登录超时回调 .
func OnLoginTimeout(seq: int) -> void:
	if not loginPending or seq != loginSeq:
		return
	loginPending = false
	lastLoginResult = {"ok": false, "error": "loginTimeout"}
	LoginFinished.emit(lastLoginResult)


# 展示激励视频 .
func ShowRewardAd(adUnitId: String = "") -> Dictionary:
	if adPending:
		return {"ok": false, "error": "adBusy"}
	# 广告位 id .
	var _unit := adUnitId
	if _unit.is_empty():
		_unit = str(config.get("rewardAdUnitId", ""))
	if _unit.is_empty():
		return {"ok": false, "error": "missingAdUnit"}
	# 抖音 tt 节点 .
	var _ttNode := ResolveTt()
	if _ttNode == null or not _ttNode.has_method("create_rewarded_video_ad"):
		return {"ok": false, "error": "ttUnavailable"}
	# 激励视频广告对象 .
	var _ad: Variant = _ttNode.call("create_rewarded_video_ad", {"adUnitId": _unit})
	# 确认广告节点和广告位编号可用 .
	if _ad == null or not (_ad is Node):
		return {"ok": false, "error": "adCreateFailed"}
	# 保存广告节点并开始展示流程 .
	rewardAd = _ad as Node
	adPending = true
	adSeq += 1
	lastAdResult = {}
	StartTimeout(AD_TIMEOUT_SECONDS, OnRewardAdTimeout.bind(adSeq))
	# 绑定广告加载，关闭和错误回调 .
	if rewardAd.has_signal("on_load"):
		rewardAd.connect("on_load", OnRewardAdLoad, CONNECT_ONE_SHOT)
	if rewardAd.has_signal("on_close"):
		rewardAd.connect("on_close", OnRewardAdClose)
	if rewardAd.has_signal("on_error"):
		rewardAd.connect("on_error", OnRewardAdError)
	# 有加载步骤时先加载 , 否则直接展示 .
	if rewardAd.has_signal("on_load") and rewardAd.has_method("load"):
		rewardAd.call("load")
	else:
		ShowRewardAdNow()
	if not adPending:
		return lastAdResult
	return await RewardAdFinished


# 广告加载完成后展示 .
func OnRewardAdLoad() -> void:
	if not adPending:
		return
	ShowRewardAdNow()


# 真正调起激励视频 .
func ShowRewardAdNow() -> void:
	if not adPending:
		return
	if rewardAd == null or not is_instance_valid(rewardAd) or not rewardAd.has_method("show"):
		adPending = false
		lastAdResult = {"ok": false, "error": "adCreateFailed"}
		RewardAdFinished.emit(lastAdResult)
		return
	rewardAd.call("show")


# 激励视频关闭回调 .
func OnRewardAdClose(input: Variant) -> void:
	if not adPending:
		return
	adPending = false
	lastAdResult = {"ok": true, "rewarded": ReadBool(input, ["is_ended", "isEnded"])}
	RewardAdFinished.emit(lastAdResult)


# 激励视频错误回调 .
func OnRewardAdError(input: Variant) -> void:
	if not adPending:
		return
	adPending = false
	lastAdResult = {"ok": false, "error": ReadString(input, ["err_msg", "errMsg"], "adError")}
	RewardAdFinished.emit(lastAdResult)


# 激励视频超时回调 .
func OnRewardAdTimeout(seq: int) -> void:
	if not adPending or seq != adSeq:
		return
	adPending = false
	lastAdResult = {"ok": false, "error": "adTimeout"}
	RewardAdFinished.emit(lastAdResult)


# 起一个一次性的超时计时器 .
func StartTimeout(seconds: float, callback: Callable) -> void:
	# 主循环对象 .
	var _main := Engine.get_main_loop()
	if _main is SceneTree:
		(_main as SceneTree).create_timer(seconds).timeout.connect(callback, CONNECT_ONE_SHOT)


# 短震动 .
func VibrateShort() -> void:
	# 脚本桥接口 .
	var _js := JsInterface()
	if _js != null:
		_js.vibrateShort({})


# 显示或隐藏侧边栏 .
func SetSidebarHidden(hidden: bool) -> void:
	# 脚本桥接口 .
	var _js := JsInterface()
	if _js != null and _js.has_method("setSidebarHidden"):
		_js.setSidebarHidden({"hidden": hidden})


# 取 tt 的 JavaScript 接口 .
func JsInterface() -> JavaScriptObject:
	if ttJs == null and Engine.has_singleton("JavaScriptBridge"):
		# JavaScriptBridge 单例 .
		var _bridge: Object = Engine.get_singleton("JavaScriptBridge")
		if _bridge != null and _bridge.has_method("get_interface"):
			ttJs = _bridge.call("get_interface", "tt")
	return ttJs


# 从回调数据里读布尔 .
func ReadBool(source: Variant, keys: Array) -> bool:
	# 读到的字段值 .
	var _value: Variant = ReadValue(source, keys)
	return false if _value == null else bool(_value)


# 从回调数据里读字符串 .
func ReadString(source: Variant, keys: Array, fallback: String) -> String:
	# 读到的字段值 .
	var _value: Variant = ReadValue(source, keys)
	return fallback if _value == null else str(_value)


# 从字典或对象里按候选键取值 .
func ReadValue(source: Variant, keys: Array) -> Variant:
	if source is Dictionary:
		# 逐个候选键查找 .
		for _key in keys:
			if (source as Dictionary).has(_key):
				return (source as Dictionary)[_key]
		return null
	if source is Object:
		# 逐个候选键查找 .
		for _key in keys:
			# 字段值 .
			var _value: Variant = (source as Object).get(_key)
			if _value != null:
				return _value
	return null
