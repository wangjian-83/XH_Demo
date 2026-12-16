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
	await TestAndroidSkeleton()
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


func TestRegistryEntries() -> void:
	Check(REGISTRY_SCRIPT.Has("desktop"), "注册表含桌面")
	Check(REGISTRY_SCRIPT.Has("douyin"), "注册表含抖音")
	Check(REGISTRY_SCRIPT.Has("wechat"), "注册表含微信")
	Check(REGISTRY_SCRIPT.Has("android"), "注册表含安卓")
	Check(REGISTRY_SCRIPT.Create("notAPlatform") == null, "未注册平台取不到后端")


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
