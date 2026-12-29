# 广告服务 , 负责发奖闸门，重试，超时与存档刷新 .
extends Node

# 发奖成功通知 .
signal RewardGranted(requestId: String)
# 广告失败通知 .
signal AdFailed(kind: String, error: String)

# 缺省最多尝试次数 .
const DEFAULT_MAX_ATTEMPTS := 3
# 广告超时秒数 .
const AD_TIMEOUT_SECONDS := 60.0
# 发奖去重表上限 .
const MAX_GRANTED := 256

# 广告后端注册表 .
const REGISTRY := preload("res://Assets/Scripts/Core/platform/AdBackendRegistry.gd")
# 底座引用 .
var kernel: Node = null
# 平台段配置 .
var platformConfig: Dictionary = {}
# 当前广告后端 .
var backend: Variant = null
# 当前后端名 .
var backendKind := "mock"
# 发奖回调 .
var rewardHandler: Callable
# 已发奖请求表 .
var granted: Dictionary = {}
# 是否暂停接广告。
var paused := false
# 是否正在展示 .
var busy := false


# 设置广告后端。
func Setup(kernelRef: Node, gameConfig: Dictionary) -> void:
	kernel = kernelRef
	# 平台配置 .
	var _platformValue: Variant = gameConfig.get("platform", {})
	platformConfig = _platformValue if _platformValue is Dictionary else {}
	# 指定广告后端名 .
	var _backendName := str(platformConfig.get("backend", "")).strip_edges()
	if _backendName.is_empty():
		_backendName = "mock"
	if ReadBool(platformConfig, ["adForceMock"]):
		_backendName = "mock"
	backend = REGISTRY.Create(_backendName)
	if backend != null:
		backend.Setup(platformConfig)
		backendKind = _backendName


# 按请求 id 发一次奖 , 重复请求不重发（异步版：等待发奖回调完成后再发出完成信号，防止先推档后加币） .
func GrantRewardAsync(requestId: String) -> Dictionary:
	if requestId.is_empty():
		return {"ok": false, "error": "missingRequestId"}
	if granted.has(requestId):
		return {"ok": true, "granted": false, "duplicate": true, "requestId": requestId}
	if granted.size() >= MAX_GRANTED:
		granted.erase(granted.keys()[0])
	granted[requestId] = true
	if rewardHandler.is_valid():
		await rewardHandler.call(requestId)
	if is_instance_valid(self):
		RewardGranted.emit(requestId)
	return {"ok": true, "granted": true, "duplicate": false, "requestId": requestId}


# 按请求 id 发一次奖 , 重复请求不重发 .
func GrantReward(requestId: String) -> Dictionary:
	if requestId.is_empty():
		return {"ok": false, "error": "missingRequestId"}
	# 同一个请求编号只发一次奖励 .
	if granted.has(requestId):
		return {"ok": true, "granted": false, "duplicate": true, "requestId": requestId}
	if granted.size() >= MAX_GRANTED:
		granted.erase(granted.keys()[0])
	granted[requestId] = true
	# 记录已发奖并通知回调 .
	if rewardHandler.is_valid():
		rewardHandler.call(requestId)
	RewardGranted.emit(requestId)
	return {"ok": true, "granted": true, "duplicate": false, "requestId": requestId}


# 设置发奖回调 .
func SetRewardHandler(handler: Callable) -> void:
	rewardHandler = handler


# 预加载激励视频 .
func PreloadRewarded() -> Dictionary:
	return await Preload("rewarded")


# 预加载插屏 .
func PreloadInterstitial() -> Dictionary:
	return await Preload("interstitial")


# 展示激励视频 .
func ShowRewarded(requestId: String = "") -> Dictionary:
	return await ShowAd("rewarded", requestId)


# 展示插屏 .
func ShowInterstitial(requestId: String = "") -> Dictionary:
	return await ShowAd("interstitial", requestId)


# 展示横幅 .
func ShowBanner() -> Dictionary:
	# 横幅广告位 id .
	var _unit := UnitFor("banner")
	if _unit.is_empty():
		return {"ok": false, "kind": "banner", "error": "missingAdUnit"}
	if paused:
		return {"ok": false, "kind": "banner", "error": "adPaused"}
	if backend == null:
		return {"ok": false, "kind": "banner", "error": "adBackendUnavailable"}
	FlushSave()
	# 展示横幅结果 .
	var _result: Dictionary = backend.ShowBanner(_unit)
	FlushSave()
	_result["kind"] = "banner"
	_result["mode"] = "native" if IsNative() else "mock"
	return _result


# 隐藏横幅 .
func HideBanner() -> void:
	if backend != null:
		backend.HideBanner()


# 暂停接广告。
func Pause() -> void:
	paused = true


# 恢复接广告 .
func Resume() -> void:
	paused = false


# 当前是否暂停。
func IsPaused() -> bool:
	return paused


# 当前是否正在展示 .
func IsBusy() -> bool:
	return busy


# 测试口：只对模拟后端生效 .
func SetMockResponses(entries: Array) -> void:
	if backendKind == "mock" and backend != null:
		backend.set("Responses", entries.duplicate())


# 展示广告主流程：重试，超时，发奖 .
func ShowAd(kind: String, requestId: String) -> Dictionary:
	# 广告位 id .
	var _unit := UnitFor(kind)
	if _unit.is_empty():
		return {"ok": false, "kind": kind, "error": "missingAdUnit", "requestId": requestId}
	if paused:
		return {"ok": false, "kind": kind, "error": "adPaused", "requestId": requestId}
	if busy:
		return {"ok": false, "kind": kind, "error": "adBusy", "requestId": requestId}
	if backend == null:
		return {"ok": false, "kind": kind, "error": "adBackendUnavailable", "requestId": requestId}
	# 后端在本机不可用时直接报错 , 不让调用方空等 .
	if backend.has_method("IsAvailable") and not bool(backend.call("IsAvailable")):
		return {"ok": false, "kind": kind, "error": "adBackendUnavailable", "requestId": requestId}
	# 请求标识 .
	var _rid := requestId if not requestId.is_empty() else MakeRequestId(kind)
	busy = true
	FlushSave()
	# 已尝试次数 .
	var _attempts := 0
	# 广告结果字典 .
	var _outcome: Dictionary = {"ok": false, "error": "notStarted"}
	while _attempts < DEFAULT_MAX_ATTEMPTS:
		_attempts += 1
		_outcome = await ShowOnce(kind, _unit)
		if bool(_outcome.get("ok", false)):
			break
		# 环境与配置类错误重试也不会变好 .
		if IsTerminalError(str(_outcome.get("error", ""))):
			break
	# 返回结果 .
	var _result := {
		"ok": bool(_outcome.get("ok", false)),
		"kind": kind,
		"requestId": _rid,
		"attempts": _attempts,
		"mode": "native" if IsNative() else "mock",
		"backend": backendKind,
	}
	# 失败时记录错误并通知失败事件 .
	if not bool(_result.get("ok", false)):
		_result["error"] = str(_outcome.get("error", "adFailed"))
		AdFailed.emit(kind, str(_result["error"]))
		FlushSave()
		busy = false
		return _result
	if kind == "rewarded":
		# 是否应发奖励 .
		var _rewarded := bool(_outcome.get("rewarded", false))
		_result["rewarded"] = _rewarded
		_result["granted"] = false
		if _rewarded:
			# 先完整等待发奖回调落进内存存档，再立即推档并释放忙锁 .
			var _grant: Dictionary = await GrantRewardAsync(_rid)
			_result["granted"] = bool(_grant.get("granted", false))
			_result["duplicate"] = bool(_grant.get("duplicate", false))
	else:
		_result["closed"] = true
	FlushSave()
	busy = false
	return _result


# 判断错误是否不值得重试 .
func IsTerminalError(error: String) -> bool:
	if error.begins_with("missingAdUnit"):
		return true
	# 后端不可用或插件缺失时不再重试 .
	if error.begins_with("adBackendUnavailable"):
		return true
	if error.begins_with("pluginMissing"):
		return true
	if error.begins_with("sdkInitFailed"):
		return true
	# 配置缺失或用户未看完视频也不需要重试 .
	if error.begins_with("appIdEmpty"):
		return true
	if error.begins_with("notRewarded"):
		return true
	return false


# 展示一次广告，等后端返回结果。
func ShowOnce(kind: String, unit: String) -> Dictionary:
	# 完成标记盒 .
	var _done := [false]
	# 结果回填盒 .
	var _box := [{}]
	# 展示成功回调 .
	var _onShown := func(value: Dictionary) -> void:
		if _done[0]:
			return
		_done[0] = true
		_box[0] = value.duplicate(true)
	# 监听后端展示结果 , 只接收一次 .
	backend.Shown.connect(_onShown, CONNECT_ONE_SHOT)
	if kind == "rewarded":
		backend.ShowRewarded(unit)
	else:
		backend.ShowInterstitial(unit)
	# 已等待秒数 .
	var _waited := 0.0
	while not _done[0]:
		if not is_instance_valid(self) or not is_inside_tree():
			return {"ok": false, "error": "adServiceDisposed"}
		await get_tree().process_frame
		if not is_instance_valid(self) or not is_instance_valid(backend):
			return {"ok": false, "error": "adBackendUnavailable"}
		# 引擎挂起恢复时的超大 delta 不能一次打满超时 .
		_waited += minf(float(get_process_delta_time()), 0.1)
		if _waited >= AD_TIMEOUT_SECONDS:
			_done[0] = true
			_box[0] = {"ok": false, "error": "adTimeout"}
	if backend != null and is_instance_valid(backend) and backend.Shown.is_connected(_onShown):
		backend.Shown.disconnect(_onShown)
	return _box[0]


# 预加载一次，等后端返回结果。
func Preload(kind: String) -> Dictionary:
	# 广告位 id .
	var _unit := UnitFor(kind)
	if _unit.is_empty():
		return {"ok": false, "kind": kind, "error": "missingAdUnit"}
	if paused:
		return {"ok": false, "kind": kind, "error": "adPaused"}
	if backend == null:
		return {"ok": false, "kind": kind, "error": "adBackendUnavailable"}
	# 完成标记盒 .
	var _done := [false]
	# 状态回填盒 .
	var _box := [{"ok": true, "loaded": true}]
	# 状态回调 .
	var _onState := func(value: Dictionary) -> void:
		if _done[0]:
			return
		_done[0] = true
		_box[0] = value.duplicate(true)
	# 超时回调 .
	var _onTimeout := func() -> void:
		if _done[0]:
			return
		_done[0] = true
		_box[0] = {"ok": false, "error": "adLoadTimeout"}
	backend.LoadState.connect(_onState, CONNECT_ONE_SHOT)
	# 超时计时器 .
	var _timer := get_tree().create_timer(AD_TIMEOUT_SECONDS)
	_timer.timeout.connect(_onTimeout, CONNECT_ONE_SHOT)
	# 按广告类型开始预加载 .
	if kind == "rewarded":
		backend.PreloadRewarded(_unit)
	else:
		backend.PreloadInterstitial(_unit)
	while not _done[0]:
		if not is_instance_valid(self) or not is_inside_tree():
			return {"ok": false, "kind": kind, "error": "adServiceDisposed"}
		await get_tree().process_frame
		if not is_instance_valid(self) or not is_instance_valid(backend):
			return {"ok": false, "kind": kind, "error": "adBackendUnavailable"}
	# 等待预加载结束并清理信号和计时器 .
	if backend != null and is_instance_valid(backend) and backend.LoadState.is_connected(_onState):
		backend.LoadState.disconnect(_onState)
	if _timer.timeout.is_connected(_onTimeout):
		_timer.timeout.disconnect(_onTimeout)
	# 加载状态结果 .
	var _state: Dictionary = _box[0]
	_state["kind"] = kind
	return _state


# 当前后端是否原生 .
func IsNative() -> bool:
	return backend != null and bool(backend.call("IsNative"))


# 取某类广告的广告位 id .
func UnitFor(kind: String) -> String:
	# 预热广告位 id .
	var _unit := ""
	# 按广告类型读取配置里的广告位编号 .
	match kind:
		"rewarded":
			_unit = str(platformConfig.get("rewardAdUnitId", ""))
		"interstitial":
			_unit = str(platformConfig.get("interstitialAdUnitId", ""))
		"banner":
			_unit = str(platformConfig.get("bannerAdUnitId", ""))
	# 不是原生平台，又允许降级时，用模拟广告位。
	if _unit.is_empty() and not IsNative() and ReadBool(platformConfig, ["adMockFallback"]):
		return "mockUnit"
	return _unit


# 展示前后各刷一次存档 .
func FlushSave() -> void:
	if kernel == null:
		return
	# 存档仓库 .
	var _saves: Variant = kernel.get("Saves")
	if _saves is Object and is_instance_valid(_saves) and (_saves as Object).has_method("Flush"):
		(_saves as Object).call("Flush")


# 每次启动生成的随机会话 nonce 与请求序号（替代进程时钟）.
var sessionNonce := ""
var requestSeq := 0


# 生成一个基于 Crypto 会话 nonce 的幂等请求 id（禁止使用进程时钟）.
func MakeRequestId(kind: String) -> String:
	if sessionNonce.is_empty():
		var _crypto := Crypto.new()
		sessionNonce = _crypto.generate_random_bytes(8).hex_encode()
	requestSeq += 1
	return "%s_%s_%d" % [kind, sessionNonce, requestSeq]


# 从字典或对象里读布尔 .
func ReadBool(source: Variant, keys: Array) -> bool:
	# 读到的字段值 .
	var _value: Variant = ReadValue(source, keys)
	return false if _value == null else bool(_value)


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
