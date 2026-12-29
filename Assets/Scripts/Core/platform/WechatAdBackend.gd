# 微信激励视频后端 , 走 wx.createRewardedVideoAd .
extends "AdBackend.gd"

# 展示超时秒数 .
const SHOW_TIMEOUT_SECONDS := 60.0

# 微信 JS 接口 .
var wx: JavaScriptObject = null
# 广告节点缓存 .
var ads: Dictionary = {}
# 已绑定事件的广告 .
var bound: Dictionary = {}
# 按广告位保活的回调对 [closeCb, errorCb] .
var callbacks: Dictionary = {}
# 微信接口解析器 , 注入后优先使用 .
var wxResolver: Callable = Callable()
# JS 选项对象工厂 , 注入后优先使用 .
var objectFactory: Callable = Callable()
# JS 回调工厂 , 注入后优先使用 .
var callbackFactory: Callable = Callable()


# 微信接口可用即视为可用 .
func IsAvailable() -> bool:
	# 微信接口对象 .
	var _wx: Variant = _ResolveWx()
	return _wx != null


# 可用即视为原生 .
func IsNative() -> bool:
	return IsAvailable()


# 展示激励视频 .
func ShowRewarded(unit: String) -> void:
	# 激励视频广告对象 .
	var _ad: Variant = EnsureAd(unit)
	if _ad == null:
		Shown.emit({"ok": false, "error": "adCreateFailed"})
		return
	BindEvents(unit, _ad)
	_ad.show()


# 微信不支持插屏 .
func ShowInterstitial(_unit: String) -> void:
	Shown.emit({"ok": false, "error": "adBackendUnavailable"})


# 微信不支持横幅 .
func ShowBanner(_unit: String) -> Dictionary:
	return {"ok": false, "error": "adBackendUnavailable"}


# 按广告位取或创建激励视频 .
func EnsureAd(unit: String) -> Variant:
	if ads.has(unit):
		return ads[unit]
	# 微信接口对象 .
	var _wx: Variant = _ResolveWx()
	if _wx == null:
		return null
	# JS 选项对象 .
	var _opts: Variant = _CreateJsObject()
	if _opts == null:
		return null
	_opts["adUnitId"] = unit
	# 激励视频广告对象 .
	var _ad: Variant = _wx.createRewardedVideoAd(_opts)
	if _ad == null:
		return null
	ads[unit] = _ad
	return _ad


# 绑定关闭与错误回调 .
func BindEvents(unit: String, ad: Variant) -> void:
	if bound.has(unit):
		return
	bound[unit] = true
	# 弱引用目标 .
	var _weakSelf: WeakRef = weakref(self)
	# 关闭回调 .
	var _closeCb: Variant = _CreateJsCallback(_MakeWeakDispatcher(_weakSelf, unit, "_OnClose"))
	# 错误回调 .
	var _errorCb: Variant = _CreateJsCallback(_MakeWeakDispatcher(_weakSelf, unit, "_OnError"))
	callbacks[unit] = [_closeCb, _errorCb]
	ad.onClose(_closeCb)
	ad.onError(_errorCb)


# 解析微信对象 , 注入解析器优先 .
func _ResolveWx() -> Variant:
	if wxResolver.is_valid():
		return wxResolver.call()
	return WxInterface()


# 取微信 JS 接口 .
func WxInterface() -> JavaScriptObject:
	if wx != null:
		return wx
	# 优先走注入的解析器 .
	if wxResolver.is_valid():
		# 解析结果 .
		var _resolved: Variant = wxResolver.call()
		if _resolved is JavaScriptObject:
			wx = _resolved
		return wx
	if not Engine.has_singleton("JavaScriptBridge"):
		return null
	# JavaScriptBridge 单例 .
	var _bridge: Object = Engine.get_singleton("JavaScriptBridge")
	if _bridge == null:
		return null
	# 微信接口对象 .
	var _js: Variant = _bridge.call("get_interface", "wx")
	if _js is JavaScriptObject:
		wx = _js
	return wx


# 创建 JS 选项对象 .
func _CreateJsObject() -> Variant:
	if objectFactory.is_valid():
		return objectFactory.call()
	if not Engine.has_singleton("JavaScriptBridge"):
		return null
	return JavaScriptBridge.eval("({})")


# 创建 JS 回调对象 .
func _CreateJsCallback(fn: Callable) -> Variant:
	if callbackFactory.is_valid():
		return callbackFactory.call(fn)
	return JavaScriptBridge.create_callback(fn)


# 构造弱引用分发回调 , 断开实例引用环 .
static func _MakeWeakDispatcher(weakSelf: WeakRef, unit: String, methodName: String) -> Callable:
	return func(args: Array) -> void:
		# 目标实例 .
		var _inst: Object = weakSelf.get_ref()
		if _inst != null:
			_inst.call(methodName, unit, args)


# 关闭回调 .
func _OnClose(unit: String, args: Array) -> void:
	# 回调结果对象 .
	var _res: Variant = args[0] if args.size() > 0 else null
	# 是否完整看完 .
	var _ended: bool = ReadBool(_res, ["isEnded", "is_ended"])
	Shown.emit({"ok": true, "rewarded": _ended, "closed": true, "unit": unit})


# 错误回调 .
func _OnError(unit: String, args: Array) -> void:
	# 回调结果对象 .
	var _res: Variant = args[0] if args.size() > 0 else null
	Shown.emit({"ok": false, "error": ReadString(_res, ["errMsg", "err_msg"], "adError"), "unit": unit})


# 统计已保活回调数 .
func ActiveCallbackCount() -> int:
	var _count: int = 0
	for _unit in callbacks:
		# 回调对 .
		var _pair: Variant = callbacks[_unit]
		if _pair is Array:
			for _cb in (_pair as Array):
				if _cb != null:
					_count += 1
	return _count


# 清理全部绑定与缓存 .
func Teardown() -> void:
	callbacks.clear()
	bound.clear()
	ads.clear()
	wx = null


# 从回调数据里读布尔 .
func ReadBool(source: Variant, keys: Array) -> bool:
	if source is Dictionary:
		# 逐个候选键查找 .
		for _key in keys:
			if (source as Dictionary).has(_key):
				return bool((source as Dictionary)[_key])
	if source is Object:
		# 逐个候选键查找 .
		for _key in keys:
			# 字段值 .
			var _value: Variant = (source as Object).get(_key)
			if _value != null:
				return bool(_value)
	return false


# 从回调数据里读字符串 .
func ReadString(source: Variant, keys: Array, fallback: String) -> String:
	if source is Dictionary:
		# 逐个候选键查找 .
		for _key in keys:
			if (source as Dictionary).has(_key):
				return str((source as Dictionary)[_key])
	if source is Object:
		# 逐个候选键查找 .
		for _key in keys:
			# 字段值 .
			var _value: Variant = (source as Object).get(_key)
			if _value != null:
				return str(_value)
	return fallback
