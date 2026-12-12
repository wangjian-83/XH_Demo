extends Node

## A1 版本闸门客户端探针：boot"请更新"文案 + account 透传 upgrade_required 不重试 +
## net_service 对 426 归一 + 正常登录不被闸门破坏。桩 transport/net/平台，不依赖真服务器。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetAVersionGateProbe.tscn

const ACCOUNT_SERVICE_SCRIPT = preload("res://Assets/Scripts/Core/Platform/AccountService.gd")
const NET_SERVICE_SCRIPT = preload("res://Assets/Scripts/Net/NetService.gd")
const SERVICE_REGISTRY_SCRIPT = preload("res://Assets/Scripts/Core/services/ServiceRegistry.gd")
const BOOT_SCRIPT = preload("res://Assets/Scripts/Boot/Boot.gd")
const CLIENT_VERSION := "probe-1.2.3"

var passCount := 0
var fail := 0


class FakeNet extends RefCounted:
	var calls: Array = []
	var responses: Array = []
	var cleared := 0

	func Login(code: String, anonymousCode: String, clientVersion: String, platformName: String = "douyin") -> Dictionary:
		calls.append({"code": code, "clientVersion": clientVersion})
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


class FakeTransport extends RefCounted:
	var responses: Array = []
	var token := ""
	var calls: Array = []

	func Configure(_cfg: Dictionary) -> void:
		pass

	func SetToken(value: String) -> void:
		token = value

	func Request(method: int, path: String, body: Variant) -> Dictionary:
		calls.append({"method": method, "path": path, "body": body})
		if responses.is_empty():
			return {"ok": false, "code": 0, "error": "noResponse"}
		var _entry: Variant = responses.pop_front()
		return _entry if _entry is Dictionary else {"ok": false, "code": 0, "error": "badResponse"}


class FakeEvents extends RefCounted:
	var dispatched: Array = []

	func Dispatch(topic: StringName, payload: Variant = null) -> void:
		dispatched.append({"topic": topic, "payload": payload})


class FakeKernel extends Node:
	var Services: Object
	var Platform: Variant = null
	var Events: Object

	func _init(registry: Object, ev: Object) -> void:
		Services = registry
		Events = ev


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestBootMessage()
	await TestAccountUpgradeNoRetry()
	await TestNet426Normalize()
	await TestNetLoginStillOk()
	print("[NETA_VERSION_GATE] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func TestBootMessage() -> void:
	Check(BOOT_SCRIPT.LoginFailMessage("upgradeRequired") == "版本过旧，请更新到最新版后重新进入", "boot 旧版本走请更新文案")
	Check(BOOT_SCRIPT.LoginFailMessage("offline") == "登录失败：offline", "boot 其余错误走通用文案")
	Check(BOOT_SCRIPT.LoginFailMessage("") == "登录失败：", "boot 空错误兜底")


func TestAccountUpgradeNoRetry() -> void:
	var _net := FakeNet.new()
	_net.responses = [{"ok": false, "error": "upgradeRequired", "code": 426}]
	var _scene := MakeAccount(_net)
	var _platform: Object = _scene["Platform"]
	_platform.responses = [{"ok": true, "mock": true}, {"ok": true, "mock": true}]
	var _service: Object = _scene["service"]
	var _result: Dictionary = await _service.Login()
	Check(not bool(_result.get("ok", true)) and str(_result.get("error", "")) == "upgradeRequired", "account 透传 upgrade_required")
	Check(_net.calls.size() == 1, "upgrade_required 不重试（net.login 只一次）")
	Check(_platform.calls == 1, "upgrade_required 不重新 tt.login")
	Check(_net.cleared == 0, "upgrade_required 不 clear_auth")
	Check(not _service.IsLoggedIn(), "upgrade_required 后未登录")


func TestNet426Normalize() -> void:
	var _transport := FakeTransport.new()
	_transport.responses = [{
		"ok": false, "code": 426, "error": "upgradeRequired",
		"body": "{\"ok\":false,\"error\":\"upgradeRequired\",\"minClientVersion\":\"9.0.0\",\"minApiVersion\":2}",
	}]
	var _net: Object = MakeNet(_transport)
	var _res: Dictionary = await _net.Login("devOpenid", "", CLIENT_VERSION)
	Check(not bool(_res.get("ok", true)) and str(_res.get("error", "")) == "upgradeRequired", "net 426 归一为 upgrade_required")
	Check(int(_res.get("code", 0)) == 426, "net 保留 426 状态码")
	Check(not _net.IsAuthed(), "426 后未鉴权")
	Check(_transport.calls.size() == 1, "POST 不重试（只一次）")
	var _sent: Dictionary = _transport.calls[0]
	var _body: Dictionary = _sent["body"]
	Check(str(_body.get("clientVersion", "")) == CLIENT_VERSION and int(_body.get("apiVersion", 0)) == 1, "登录体带 client_version/api_version")


func TestNetLoginStillOk() -> void:
	var _transport := FakeTransport.new()
	_transport.responses = [{
		"ok": true, "code": 200,
		"data": {"ok": true, "uid": 1000000000001, "token": "tokOk", "saveRev": 0, "hasSave": false},
	}]
	var _net: Object = MakeNet(_transport)
	var _res: Dictionary = await _net.Login("devOpenid", "", CLIENT_VERSION)
	Check(bool(_res.get("ok", false)) and int(_res.get("uid", 0)) == 1000000000001, "正常登录仍成功（闸门未破坏）")
	Check(_net.IsAuthed() and str(_net.AuthUid()) == "1000000000001", "正常登录后已鉴权")
	Check(_transport.token == "tokOk", "成功后 token 注入 transport")


func MakeAccount(net: Variant) -> Dictionary:
	var _registry: Object = SERVICE_REGISTRY_SCRIPT.new()
	if net != null:
		_registry.call("Register", &"net", net)
	var _platform: Object = FakePlatform.new()
	var _kernel: Variant = FakeKernel.new(_registry, FakeEvents.new())
	_kernel.Platform = _platform
	var _service: Object = ACCOUNT_SERVICE_SCRIPT.new()
	_service.Setup(_kernel, {"version": CLIENT_VERSION})
	return {"service": _service, "net": net, "Platform": _platform, "kernel": _kernel}


func MakeNet(transport: Variant) -> Object:
	var _kernel: Variant = FakeKernel.new(SERVICE_REGISTRY_SCRIPT.new(), FakeEvents.new())
	var _net: Object = NET_SERVICE_SCRIPT.new()
	_net.Setup(_kernel, {"network": {"baseUrl": "http://probe.local"}}, transport)
	return _net


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)