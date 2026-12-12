extends Node

## zone_id 客户端探针：NetService 只做协议预留，不依赖真服务器。
## 断言：login/get_save/put_save 默认带 main；network.zone_id 可覆盖；set_zone_id 后立即生效。
## 跑法：
##   Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetZoneProbe.tscn

const NET_SERVICE_SCRIPT := preload("res://Assets/Scripts/Net/NetService.gd")
const TRANSPORT_SCRIPT := preload("res://Assets/Scripts/Net/Transport.gd")

var passCount := 0
var fail := 0
var scripted: Array = []
var calls: Array = []


class StubKernel extends Node:
	var Services := ServiceRegistry.new()
	var Events := EventBus.new()
	var Config := ConfigDB.new()


func _ready() -> void:
	call_deferred("Run")


func Check(cond: bool, label: String) -> void:
	if cond:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func RequestStub(url: String, method: int, body: String, headers: PackedStringArray, timeout: float) -> Dictionary:
	calls.append({"url": url, "method": method, "body": body, "headers": headers, "timeout": timeout})
	if scripted.is_empty():
		return {"ok": false, "code": 0, "error": "transport4"}
	return scripted.pop_front()


func SleepStub(_seconds: float) -> void:
	pass


func LoginShell(zone: String) -> Dictionary:
	return {
		"ok": true,
		"code": 200,
		"data": {
			"ok": true,
			"uid": 1000000000001.0,
			"zoneId": zone,
			"token": "tokZone",
			"saveRev": 0.0,
			"hasSave": false,
		},
	}


func NewNet(kernel: Node, network: Dictionary) -> Variant:
	var _net: Variant = NET_SERVICE_SCRIPT.new()
	kernel.add_child(_net)
	_net.call("Setup", kernel, {"network": network}, TRANSPORT_SCRIPT.new(null, RequestStub, SleepStub))
	kernel.Services.Register(&"net", _net)
	return _net


func Body(call: Dictionary) -> Variant:
	return JSON.parse_string(str(call.get("body", "")))


func Run() -> void:
	var _kernel := StubKernel.new()
	add_child(_kernel)
	var _net: Variant = NewNet(_kernel, {"baseUrl": "http://probe.local/", "zoneId": "main"})
	Check(str(_net.call("ZoneId")) == "main", "setup 读取 network.zone_id=main")

	# 默认 main：login / GET / PUT 都带 zone
	calls.clear()
	scripted.clear()
	scripted.append(LoginShell("main"))
	scripted.append({"ok": true, "code": 200, "data": {"ok": true, "saveRev": 1.0, "data": {}}})
	scripted.append({"ok": true, "code": 200, "data": {"ok": true, "saveRev": 2.0}})
	var _r: Dictionary = await _net.call("Login", "c", "a", "v")
	Check(bool(_r.get("ok", false)), "login 成功")
	var _loginBody: Variant = Body(calls[0])
	Check(_loginBody is Dictionary and str(_loginBody.get("zoneId", "")) == "main", "login body zone_id=main")

	_r = await _net.call("GetSave")
	Check(bool(_r.get("ok", false)), "get_save 成功")
	Check(str(calls[1]["url"]) == "http://probe.local/save?zoneId=main", "get_save URL 带 zone_id=main")
	Check(str(calls[1]["body"]) == "", "get_save 仍无 body")

	_r = await _net.call("PutSave", 1, {"profile": {"name": "x"}})
	Check(bool(_r.get("ok", false)), "put_save 成功")
	var _putBody: Variant = Body(calls[2])
	Check(_putBody is Dictionary and str(_putBody.get("zoneId", "")) == "main", "put body zone_id=main")

	# 切区后立即生效
	_net.call("SetZoneId", "z2")
	Check(str(_net.call("ZoneId")) == "z2", "set_zone_id 生效")
	calls.clear()
	scripted.clear()
	scripted.append({"ok": true, "code": 200, "data": {"ok": true, "saveRev": 1.0, "data": {}}})
	scripted.append({"ok": true, "code": 200, "data": {"ok": true, "saveRev": 2.0}})
	_r = await _net.call("GetSave")
	Check(bool(_r.get("ok", false)), "切区后 get_save 成功")
	Check(str(calls[0]["url"]) == "http://probe.local/save?zoneId=z2", "切区后 URL zone_id=z2")
	_r = await _net.call("PutSave", 1, {"profile": {}})
	Check(bool(_r.get("ok", false)), "切区后 put_save 成功")
	_putBody = Body(calls[1])
	Check(_putBody is Dictionary and str(_putBody.get("zoneId", "")) == "z2", "切区后 put body zone_id=z2")

	# 空值回落 main
	_net.call("SetZoneId", "")
	Check(str(_net.call("ZoneId")) == "main", "空 zone 回落 main")

	# 不配 network.zone_id 也默认 main
	var _netDefault: Variant = NewNet(_kernel, {"baseUrl": "http://probe.local/"})
	Check(str(_netDefault.call("ZoneId")) == "main", "缺省配置 zone_id=main")
	calls.clear()
	scripted.clear()
	scripted.append(LoginShell("main"))
	await _netDefault.call("Login", "c", "a", "v")
	_loginBody = Body(calls[0])
	Check(_loginBody is Dictionary and str(_loginBody.get("zoneId", "")) == "main", "缺省 login body zone_id=main")

	# 配置显式 z3
	var _netZ3: Variant = NewNet(_kernel, {"baseUrl": "http://probe.local/", "zoneId": "z3"})
	Check(str(_netZ3.call("ZoneId")) == "z3", "配置 zone_id=z3")
	calls.clear()
	scripted.clear()
	scripted.append(LoginShell("z3"))
	await _netZ3.call("Login", "c", "a", "v")
	_loginBody = Body(calls[0])
	Check(_loginBody is Dictionary and str(_loginBody.get("zoneId", "")) == "z3", "z3 login body 逐字")

	print("RESULT: %d passed, %d failed" % [passCount, fail])
	print("PROBE_DONE")
	get_tree().quit(0 if fail == 0 else 1)
