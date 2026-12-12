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


# 微信接口可用即视为可用 .
func IsAvailable() -> bool:
	return WxInterface() != null


# 可用即视为原生 .
func IsNative() -> bool:
	return IsAvailable()


# 展示激励视频 .
func ShowRewarded(unit: String) -> void:
	var _ad := EnsureAd(unit)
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
	var _wx := WxInterface()
	if _wx == null:
		return null
	var _ad: Variant = _wx.createRewardedVideoAd({"adUnitId": unit})
	if _ad == null:
		return null
	ads[unit] = _ad
	return _ad


# 绑定关闭与错误回调 .
func BindEvents(unit: String, ad: Variant) -> void:
	if bound.has(unit):
		return
	bound[unit] = true
	var _closeCb := JavaScriptBridge.create_callback(func(args: Array) -> void:
		var _res: Variant = args[0] if args.size() > 0 else null
		var _ended := ReadBool(_res, ["isEnded", "is_ended"])
		Shown.emit({"ok": true, "rewarded": _ended, "closed": true, "unit": unit})
	)
	var _errorCb := JavaScriptBridge.create_callback(func(args: Array) -> void:
		var _res: Variant = args[0] if args.size() > 0 else null
		Shown.emit({"ok": false, "error": ReadString(_res, ["errMsg", "err_msg"], "adError"), "unit": unit})
	)
	ad.onClose(_closeCb)
	ad.onError(_errorCb)


# 取微信 JS 接口 .
func WxInterface() -> JavaScriptObject:
	if wx != null:
		return wx
	if not Engine.has_singleton("JavaScriptBridge"):
		return null
	var _bridge: Object = Engine.get_singleton("JavaScriptBridge")
	if _bridge == null:
		return null
	var _js: Variant = _bridge.call("get_interface", "wx")
	if _js is JavaScriptObject:
		wx = _js
	return wx


# 从回调数据里读布尔 .
func ReadBool(source: Variant, keys: Array) -> bool:
	if source is Dictionary:
		for _key in keys:
			if (source as Dictionary).has(_key):
				return bool((source as Dictionary)[_key])
	if source is Object:
		for _key in keys:
			var _value: Variant = (source as Object).get(_key)
			if _value != null:
				return bool(_value)
	return false


# 从回调数据里读字符串 .
func ReadString(source: Variant, keys: Array, fallback: String) -> String:
	if source is Dictionary:
		for _key in keys:
			if (source as Dictionary).has(_key):
				return str((source as Dictionary)[_key])
	if source is Object:
		for _key in keys:
			var _value: Variant = (source as Object).get(_key)
			if _value != null:
				return str(_value)
	return fallback
