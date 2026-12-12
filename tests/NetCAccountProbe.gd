extends Node

## C 路账号探针：桩 net 服务 + 假平台，验证 /login 换 uid/token 与失败口径。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetCAccountProbe.tscn

const ACCOUNT_SERVICE_SCRIPT = preload("res://Assets/Scripts/Core/Platform/AccountService.gd")
const SERVICE_REGISTRY_SCRIPT = preload("res://Assets/Scripts/Core/services/ServiceRegistry.gd")
const CLIENT_VERSION := "probe-1.2.3"

var passCount := 0
var fail := 0


class FakeNet extends RefCounted:
	var calls: Array = []
	var responses: Array = []
	var cleared := 0

	func Login(code: String, anonymousCode: String, clientVersion: String, platform: String = "douyin") -> Dictionary:
		calls.append({"code": code, "anonymousCode": anonymousCode, "clientVersion": clientVersion, "platform": platform})
		if responses.is_empty():
			return {"ok": false, "error": "noResponse"}
		var _entry: Variant = responses.pop_front()
		return _entry if _entry is Dictionary else {"ok": false, "error": "badResponse"}

	func ClearAuth() -> void:
		cleared += 1


class FakePlatform extends RefCounted:
	var responses: Array = []
	var calls := 0

	func Login() -> Dictionary:
		calls += 1
		if responses.is_empty():
			return {"ok": false, "error": "noResponse"}
		var _entry: Variant = responses.pop_front()
		return _entry if _entry is Dictionary else {"ok": false, "error": "badResponse"}

	func IsMock() -> bool:
		return true

	func IsDouyin() -> bool:
		return false


class FakeKernel extends Node:
	var Services: Object
	var Platform: Variant = null

	func _init(registry: Object) -> void:
		Services = registry


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	await TestLoginSuccessMock()
	await TestInvalidCodeRetry()
	await TestInvalidTokenRetry()
	await TestPlatformUnavailable()
	await TestPlatformLoginFail()
	await TestEmptyCode()
	await TestNetMissing()
	await TestClear()
	print("[NETC_ACCOUNT] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func TestLoginSuccessMock() -> void:
	var _net := FakeNet.new()
	_net.responses = [{"ok": true, "uid": 1000000000001, "token": "tokA", "saveRev": 0, "hasSave": false}]
	var _scene := Make(_net)
	var _platform: Object = _scene["Platform"]
	_platform.responses = [{"ok": true, "mock": true, "openid": "devOpenid"}]
	var _service: Object = _scene["service"]
	var _result: Dictionary = await _service.Login()
	Check(bool(_result.get("ok", false)), "mock 登录成功")
	Check(int(_result.get("uid", 0)) == 1000000000001, "uid 透传 1000000000001")
	Check(str(_result.get("token", "")) == "tokA", "token 透传")
	Check(int(_result.get("saveRev", -1)) == 0, "save_rev 透传 0")
	Check(_result.has("hasSave") and not bool(_result.get("hasSave", true)), "has_save=false 透传")
	Check(_net.calls.size() == 1, "net.login 只调一次")
	if _net.calls.size() == 1:
		var _call: Dictionary = _net.calls[0]
		Check(str(_call.get("code", "")) == "devOpenid", "mock code=dev_openid")
		Check(str(_call.get("anonymousCode", "x")) == "", "mock anonymous_code 为空")
		Check(str(_call.get("clientVersion", "")) == CLIENT_VERSION, "client_version 来自 game.json")
	Check(_service.IsLoggedIn() and _service.Uid() == 1000000000001 and _service.Token() == "tokA", "本地身份已保存")


func TestInvalidCodeRetry() -> void:
	var _net := FakeNet.new()
	_net.responses = [
		{"ok": false, "error": "invalidCode"},
		{"ok": true, "uid": 1000000000002, "token": "tokB", "saveRev": 4, "hasSave": true},
	]
	var _scene := Make(_net)
	var _platform: Object = _scene["Platform"]
	_platform.responses = [{"ok": true, "mock": true}, {"ok": true, "mock": true}]
	var _service: Object = _scene["service"]
	var _result: Dictionary = await _service.Login()
	Check(bool(_result.get("ok", false)) and int(_result.get("uid", 0)) == 1000000000002, "invalid_code 重登成功")
	Check(_net.calls.size() == 2, "invalid_code 后 net.login 调两次")
	Check(_platform.calls == 2, "重新 tt.login 取新 code")
	Check(_net.cleared == 1, "重试前 clear_auth 一次")
	Check(int(_result.get("saveRev", -1)) == 4 and bool(_result.get("hasSave", false)), "第二轮 save_rev/has_save 生效")


func TestInvalidTokenRetry() -> void:
	var _net := FakeNet.new()
	_net.responses = [
		{"ok": false, "error": "invalidToken"},
		{"ok": true, "uid": 1000000000003, "token": "tokC", "saveRev": 7, "hasSave": true},
	]
	var _scene := Make(_net)
	var _platform: Object = _scene["Platform"]
	_platform.responses = [{"ok": true, "mock": true}, {"ok": true, "mock": true}]
	var _service: Object = _scene["service"]
	var _result: Dictionary = await _service.Login()
	Check(bool(_result.get("ok", false)) and str(_result.get("token", "")) == "tokC", "invalid_token 重登成功")
	Check(_net.calls.size() == 2, "invalid_token 后 net.login 调两次")
	Check(_net.cleared == 1, "invalid_token 重试前 clear_auth 一次")


func TestPlatformUnavailable() -> void:
	var _net := FakeNet.new()
	_net.responses = [{"ok": false, "error": "platformUnavailable"}]
	var _scene := Make(_net)
	var _platform: Object = _scene["Platform"]
	_platform.responses = [{"ok": true, "mock": true}]
	var _service: Object = _scene["service"]
	var _result: Dictionary = await _service.Login()
	Check(not bool(_result.get("ok", true)), "platform_unavailable 返回失败")
	Check(str(_result.get("error", "")) == "platformUnavailable", "错误码原样返回")
	Check(_net.calls.size() == 1, "platform_unavailable 不重试")
	Check(not _result.has("uid"), "失败不夹带 uid（不静默放行）")
	Check(not _service.IsLoggedIn(), "失败后未登录")


func TestPlatformLoginFail() -> void:
	var _net := FakeNet.new()
	var _scene := Make(_net)
	var _platform: Object = _scene["Platform"]
	_platform.responses = [{"ok": false, "error": "loginFailed"}]
	var _service: Object = _scene["service"]
	var _result: Dictionary = await _service.Login()
	Check(not bool(_result.get("ok", true)) and str(_result.get("error", "")) == "loginFailed", "平台登录失败原样返回")
	Check(_net.calls.size() == 0, "平台失败时不打 /login")


func TestEmptyCode() -> void:
	var _net := FakeNet.new()
	var _scene := Make(_net)
	var _platform: Object = _scene["Platform"]
	_platform.responses = [{"ok": true}]
	var _service: Object = _scene["service"]
	var _result: Dictionary = await _service.Login()
	Check(not bool(_result.get("ok", true)) and str(_result.get("error", "")) == "emptyLoginCode", "空 code 拒绝登录")
	Check(_net.calls.size() == 0, "空 code 时不打 /login")


func TestNetMissing() -> void:
	var _scene := Make(null)
	var _platform: Object = _scene["Platform"]
	_platform.responses = [{"ok": true, "mock": true}]
	var _service: Object = _scene["service"]
	var _result: Dictionary = await _service.Login()
	Check(not bool(_result.get("ok", true)) and str(_result.get("error", "")) == "offline", "net 未注册时返回 offline")
	Check(_platform.calls == 0, "net 缺失时不再打平台登录")


func TestClear() -> void:
	var _net := FakeNet.new()
	_net.responses = [{"ok": true, "uid": 1000000000001, "token": "tokA", "saveRev": 0, "hasSave": false}]
	var _scene := Make(_net)
	var _platform: Object = _scene["Platform"]
	_platform.responses = [{"ok": true, "mock": true}]
	var _service: Object = _scene["service"]
	await _service.Login()
	_service.Clear()
	Check(_service.Uid() == 0 and _service.Token().is_empty() and not _service.IsLoggedIn(), "clear 清本地身份")
	Check(_net.cleared == 1, "clear 调 net.clear_auth 一次")


func Make(net: Variant) -> Dictionary:
	var _registry: Object = SERVICE_REGISTRY_SCRIPT.new()
	if net != null:
		_registry.call("Register", &"net", net)
	var _platform: Object = FakePlatform.new()
	var _kernel: Variant = FakeKernel.new(_registry)
	_kernel.Platform = _platform
	var _service: Object = ACCOUNT_SERVICE_SCRIPT.new()
	_service.Setup(_kernel, {"version": CLIENT_VERSION})
	return {"service": _service, "net": net, "Platform": _platform, "kernel": _kernel}


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
