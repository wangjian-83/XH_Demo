extends Node

const BRIDGE_SCRIPT = preload("res://Assets/Scripts/Core/platform/PlatformBridge.gd")
const WECHAT_PLATFORM = preload("res://Assets/Scripts/Core/platform/WechatPlatformBackend.gd")
const WECHAT_AD = preload("res://Assets/Scripts/Core/platform/WechatAdBackend.gd")

var passCount := 0
var fail := 0

func _ready() -> void:
	call_deferred("Run")

func Run() -> void:
	var _p: Variant = WECHAT_PLATFORM.new()
	Check(_p != null, "微信平台后端可实例化")
	Check(_p.IsAvailable() == false, "桌面环境微信不可用")
	var _a: Variant = WECHAT_AD.new()
	Check(_a != null, "微信广告后端可实例化")
	Check(_a.IsAvailable() == false, "桌面环境微信广告不可用")
	var _bridge: Variant = BRIDGE_SCRIPT.new()
	_bridge.Setup({"platform": {"backend": "wechat", "mockLogin": false}})
	Check(str(_bridge.PlatformName()) == "wechat", "平台桥切微信")
	var _r: Dictionary = await _bridge.Login()
	Check(not bool(_r.get("ok", true)), "微信登录桌面不假成功")
	TestWechatAdGuards()
	print("[WECHAT] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


class FakeWxAd extends RefCounted:
	var closeCb: Callable = Callable()
	var errorCb: Callable = Callable()
	var showCount: int = 0

	func onClose(cb: Callable) -> void:
		closeCb = cb

	func onError(cb: Callable) -> void:
		errorCb = cb

	func show() -> void:
		showCount += 1

	func TriggerClose(res: Dictionary) -> void:
		if closeCb.is_valid():
			closeCb.call([res])

	func TriggerError(res: Dictionary) -> void:
		if errorCb.is_valid():
			errorCb.call([res])


class FakeWxApi extends RefCounted:
	var createOptions: Dictionary = {}
	var lastAd: FakeWxAd = null

	func createRewardedVideoAd(opts: Variant) -> FakeWxAd:
		createOptions = opts if opts is Dictionary else {}
		lastAd = FakeWxAd.new()
		return lastAd


func TestWechatAdGuards() -> void:
	var _api: FakeWxApi = FakeWxApi.new()
	var _ad: Variant = WECHAT_AD.new()
	_ad.wxResolver = func() -> Variant: return _api
	_ad.objectFactory = func() -> Variant: return {}
	_ad.callbackFactory = func(fn: Callable) -> Callable: return fn
	Check(bool(_ad.IsAvailable()), "注入 wx 后广告后端可用")
	var _events: Array = []
	_ad.Shown.connect(func(payload: Dictionary) -> void: _events.append(payload))
	_ad.ShowRewarded("unit_test")
	Check(str(_api.createOptions.get("adUnitId", "")) == "unit_test", "createRewardedVideoAd 使用对象工厂传入 adUnitId")
	Check(int(_ad.ActiveCallbackCount()) == 2, "onClose/onError 回调保活计数为 2")
	Check(_api.lastAd != null and _api.lastAd.showCount == 1, "广告展示调用 1 次")
	_api.lastAd.TriggerClose({"isEnded": true})
	var _closeEv: Dictionary = _events[0] if _events.size() >= 1 else {}
	Check(bool(_closeEv.get("ok", false)) and bool(_closeEv.get("rewarded", false)), "onClose 完整观看触发 rewarded=true")
	_api.lastAd.TriggerError({"errMsg": "mockErr"})
	var _errEv: Dictionary = _events[1] if _events.size() >= 2 else {}
	Check(not bool(_errEv.get("ok", true)) and str(_errEv.get("error", "")) == "mockErr", "onError 透传错误码")
	_ad.Teardown()
	Check(int(_ad.ActiveCallbackCount()) == 0, "Teardown 清空保活回调")
	var _leakApi: FakeWxApi = FakeWxApi.new()
	var _weak: WeakRef = _MakeUnclosedAdWeakRef(_leakApi)
	Check(_weak.get_ref() == null, "未调用 Teardown 的微信广告后端无引用环可回收")


func _MakeUnclosedAdWeakRef(api: FakeWxApi) -> WeakRef:
	var _localAd: Variant = WECHAT_AD.new()
	_localAd.wxResolver = func() -> Variant: return api
	_localAd.objectFactory = func() -> Variant: return {}
	_localAd.callbackFactory = func(fn: Callable) -> Callable: return fn
	_localAd.ShowRewarded("unit_leak")
	return weakref(_localAd)

func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
