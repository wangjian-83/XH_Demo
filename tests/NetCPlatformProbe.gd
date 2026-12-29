extends Node

## 平台后端探针：默认桌面，按配置选抖音/微信/安卓，未注册名字必须明确失败。
## 不碰真机，不发网络请求，只验“换平台名就换后端”和“未接入不假装成功”。

const BRIDGE_SCRIPT = preload("res://Assets/Scripts/Core/platform/PlatformBridge.gd")
const REGISTRY_SCRIPT = preload("res://Assets/Scripts/Core/platform/PlatformBackendRegistry.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestDefaultDesktop()
	await TestDesktopLogin()
	await TestUnregisteredBackend()
	await TestUnavailableDouyin()
	await TestWechatSkeleton()
	await TestWechatCallbackCleanup()
	await TestAndroidSkeleton()
	await TestTiktokSkeleton()
	await TestTaptapSkeleton()
	TestRegistryEntries()
	print("[NETC_PLATFORM] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func TestDefaultDesktop() -> void:
	var _bridge: Object = BRIDGE_SCRIPT.new()
	_bridge.Setup({"platform": {}})
	Check(str(_bridge.PlatformName()) == "desktop", "未写平台名默认桌面")
	Check(_bridge.IsNative() == false, "桌面对外不算原生")


func TestDesktopLogin() -> void:
	var _bridge: Object = BRIDGE_SCRIPT.new()
	_bridge.Setup({"platform": {"backend": "desktop", "mockLogin": true}})
	var _result: Dictionary = await _bridge.Login()
	Check(bool(_result.get("ok", false)) and bool(_result.get("mock", false)), "桌面登录走模拟凭据")


func TestUnregisteredBackend() -> void:
	var _bridge: Object = BRIDGE_SCRIPT.new()
	_bridge.Setup({"platform": {"backend": "notAPlatform", "mockLogin": false}})
	var _result: Dictionary = await _bridge.Login()
	Check(not bool(_result.get("ok", true)), "未注册平台登录失败")
	Check(str(_result.get("error", "")) == "platformBackendUnavailable", "未注册平台错误明确")
	Check(_bridge.IsNative() == false, "未注册平台不算原生")


func TestUnavailableDouyin() -> void:
	var _bridge: Object = BRIDGE_SCRIPT.new()
	_bridge.Setup({"platform": {"backend": "douyin", "mockLogin": false}})
	Check(str(_bridge.PlatformName()) == "douyin", "平台名切到抖音")
	Check(_bridge.IsNative() == false, "桌面环境抖音后端不可用")


func TestWechatSkeleton() -> void:
	var _bridge: Object = BRIDGE_SCRIPT.new()
	_bridge.Setup({"platform": {"backend": "wechat", "mockLogin": false}})
	var _result: Dictionary = await _bridge.Login()
	Check(str(_bridge.PlatformName()) == "wechat", "平台名切到微信")
	Check(not bool(_result.get("ok", true)) and str(_result.get("error", "")) == "platformBackendUnavailable", "微信未接入不假装登录成功")


func TestAndroidSkeleton() -> void:
	var _bridge: Object = BRIDGE_SCRIPT.new()
	_bridge.Setup({"platform": {"backend": "android", "mockLogin": false}})
	var _result: Dictionary = await _bridge.Login()
	Check(str(_bridge.PlatformName()) == "android", "平台名切到安卓")
	Check(not bool(_result.get("ok", true)) and str(_result.get("error", "")) == "platformBackendUnavailable", "安卓未接入不假装登录成功")


func TestTiktokSkeleton() -> void:
	await TestReservedSkeleton("tiktok", "TikTok")


func TestTaptapSkeleton() -> void:
	await TestReservedSkeleton("taptap", "TapTap")


func TestReservedSkeleton(backendName: String, label: String) -> void:
	Check(REGISTRY_SCRIPT.Has(backendName), label + " 已在注册表登记")
	var _backend: Variant = REGISTRY_SCRIPT.Create(backendName)
	Check(_backend != null, label + " Create 返回非空后端")
	if _backend != null:
		Check(bool(_backend.call("IsAvailable")) == false, label + " 骨架后端 IsAvailable 为 false")
		Check(bool(_backend.call("IsNative")) == false, label + " 骨架后端 IsNative 为 false")
		var _direct: Dictionary = await _backend.call("Login")
		Check(not bool(_direct.get("ok", true)) and str(_direct.get("error", "")) == "platformNotImplemented", label + " 直接 Login 返回 platformNotImplemented")
	var _bridge: Object = BRIDGE_SCRIPT.new()
	_bridge.Setup({"platform": {"backend": backendName, "mockLogin": false, "forceMockLogin": false}})
	Check(str(_bridge.PlatformName()) == backendName, label + " 平台名切换正确")
	Check(_bridge.IsNative() == false, label + " 经平台桥 IsNative 为 false")
	var _result: Dictionary = await _bridge.Login()
	Check(not bool(_result.get("ok", true)) and str(_result.get("error", "")) == "platformBackendUnavailable", label + " 关闭 mock 时经平台桥登录明确失败不假装成功")


func TestRegistryEntries() -> void:
	Check(REGISTRY_SCRIPT.Has("desktop"), "注册表含桌面")
	Check(REGISTRY_SCRIPT.Has("douyin"), "注册表含抖音")
	Check(REGISTRY_SCRIPT.Has("wechat"), "注册表含微信")
	Check(REGISTRY_SCRIPT.Has("android"), "注册表含安卓")
	Check(REGISTRY_SCRIPT.Has("tiktok"), "注册表含 TikTok")
	Check(REGISTRY_SCRIPT.Has("taptap"), "注册表含 TapTap")
	Check(REGISTRY_SCRIPT.Create("notAPlatform") == null, "未注册平台取不到后端")


func TestWechatCallbackCleanup() -> void:
	# 1. 成功登录 .
	var _okBackend := FakeWechatBackend.new()
	_okBackend.fakeWx.mode = "success"
	var _okResult: Dictionary = await _okBackend.Login()
	Check(bool(_okResult.get("ok", false)), "微信成功登录 ok 为 true")
	Check(str(_okResult.get("code", "")) == "wxCode123", "微信成功登录 code 为 wxCode123")
	Check(_okBackend.callbacks.size() == 0, "微信成功登录后 callbacks 清空")
	Check(_okBackend.fakeWx.lastOpts.has("success") and _okBackend.fakeWx.lastOpts.has("fail"), "假微信记录到最近一次登录选项与回调")

	# 2. 失败登录 .
	var _failBackend := FakeWechatBackend.new()
	_failBackend.fakeWx.mode = "fail"
	var _failResult: Dictionary = await _failBackend.Login()
	Check(not bool(_failResult.get("ok", true)), "微信失败登录 ok 为 false")
	Check(str(_failResult.get("error", "")) == "userCancel", "微信失败登录 error 为 userCancel")
	Check(_failBackend.callbacks.size() == 0, "微信失败登录后 callbacks 清空")

	# 3. 空 code 登录 .
	var _emptyBackend := FakeWechatBackend.new()
	_emptyBackend.fakeWx.mode = "emptyCode"
	var _emptyResult: Dictionary = await _emptyBackend.Login()
	Check(not bool(_emptyResult.get("ok", true)), "微信空 code 登录 ok 为 false")
	Check(str(_emptyResult.get("error", "")) == "emptyLoginCode", "微信空 code 登录 error 为 emptyLoginCode")
	Check(_emptyBackend.callbacks.size() == 0, "微信空 code 登录后 callbacks 清空")

	# 4. 超时与迟到回调 .
	var _timeoutBackend := FakeWechatBackend.new()
	_timeoutBackend.fakeWx.mode = "timeout"
	_timeoutBackend.loginTimeoutSeconds = 0.05
	var _timeoutResult: Dictionary = await _timeoutBackend.Login()
	Check(not bool(_timeoutResult.get("ok", true)), "微信超时登录 ok 为 false")
	Check(str(_timeoutResult.get("error", "")) == "wxLoginTimeout", "微信超时登录 error 为 wxLoginTimeout")
	Check(_timeoutBackend.callbacks.size() == 0, "微信超时后 callbacks 清空")
	_timeoutBackend.fakeWx.triggerLateSuccess()
	await get_tree().process_frame
	await get_tree().process_frame
	Check(_timeoutBackend.callbacks.size() == 0, "微信超时后迟到成功回调被忽略且 callbacks 仍为 0")

	# 5. 连续混合登录 .
	var _mixBackend := FakeWechatBackend.new()
	_mixBackend.loginTimeoutSeconds = 0.02
	var _mixModes: Array[String] = ["success", "fail", "timeout", "emptyCode", "success", "timeout"]
	var _mixAllClean := true
	for _mode in _mixModes:
		_mixBackend.fakeWx.mode = _mode
		await _mixBackend.Login()
		if _mixBackend.callbacks.size() != 0:
			_mixAllClean = false
		if _mode == "timeout":
			_mixBackend.fakeWx.triggerLateSuccess()
			await get_tree().process_frame
			if _mixBackend.callbacks.size() != 0:
				_mixAllClean = false
	Check(_mixAllClean, "微信连续 6 次混合登录每次结束及迟到回调后 callbacks 均清空")
	Check(_mixBackend.callbacks.size() == 0, "微信连续多次混合登录结束后 callbacks.size() 为 0")

	# 补充边界：JS 回调或选项创建失败时不污染 callbacks .
	var _nullCbBackend := FakeWechatBackend.new()
	_nullCbBackend.callbackMode = "null"
	var _nullCbResult: Dictionary = await _nullCbBackend.Login()
	Check(not bool(_nullCbResult.get("ok", true)) and str(_nullCbResult.get("error", "")) == "wxUnavailable" and _nullCbBackend.callbacks.size() == 0, "微信回调创建返回 null 时明确失败且不追加 callbacks")

	var _nullOptsBackend := FakeWechatBackend.new()
	_nullOptsBackend.optionMode = "null"
	var _nullOptsResult: Dictionary = await _nullOptsBackend.Login()
	Check(not bool(_nullOptsResult.get("ok", true)) and str(_nullOptsResult.get("error", "")) == "wxUnavailable" and _nullOptsBackend.callbacks.size() == 0, "微信登录选项为 null 时明确失败且 callbacks 为 0")


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


# 假微信 JS 接口 , 按脚本模式触发回调并记录选项与回调引用 .
class FakeWx:
	var mode := "success"
	var lastOpts: Dictionary = {}
	var lastSuccess: Callable = Callable()
	var lastFail: Callable = Callable()

	func login(opts: Variant) -> void:
		if opts is Dictionary:
			lastOpts = (opts as Dictionary).duplicate()
		if opts is Object:
			lastOpts = {
				"success": opts.get("success"),
				"fail": opts.get("fail"),
			}
		var _rawSuccess: Variant = lastOpts.get("success", Callable())
		if _rawSuccess is Callable:
			lastSuccess = _rawSuccess
		var _rawFail: Variant = lastOpts.get("fail", Callable())
		if _rawFail is Callable:
			lastFail = _rawFail
		match mode:
			"success":
				lastSuccess.call([{"code": "wxCode123"}])
			"fail":
				lastFail.call([{"errMsg": "userCancel"}])
			"emptyCode":
				lastSuccess.call([{"code": ""}])
			"timeout":
				pass

	func triggerLateSuccess() -> void:
		if lastSuccess.is_valid():
			lastSuccess.call([{"code": "wxLateCode"}])


# 注入假微信对象的微信后端子类 , 回调直接以 Callable 形式同步调用 .
class FakeWechatBackend extends "res://Assets/Scripts/Core/platform/WechatPlatformBackend.gd":
	var fakeWx: FakeWx = FakeWx.new()
	var callbackMode := "normal"
	var optionMode := "normal"

	func ResolveWx() -> Variant:
		return fakeWx

	func ResolveOptions() -> Variant:
		if optionMode == "null":
			return null
		return {}

	func CreateJsCallback(fn: Callable) -> Variant:
		if callbackMode == "null":
			return null
		return fn
