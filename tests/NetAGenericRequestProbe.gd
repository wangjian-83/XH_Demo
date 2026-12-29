extends Node

## A2 通用鉴权请求出口探针：桩 NetService + FakeTransport/FakeKernel，验证 request() 透传壳，
## 未鉴权拦截，body 透传，online/offline 状态机与"通用口不派发 NETWORK_ERROR"口径。
## 探针自行 new + setup + 注入假 transport，不需要真服务器；login/get_save/put_save 只做回归。
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetAGenericRequestProbe.tscn

const NET_SERVICE_SCRIPT := preload("res://Assets/Scripts/Net/NetService.gd")

var passCount := 0
var fail := 0


class FakeEvents extends RefCounted:
	var dispatches: Array = []

	func Dispatch(topic: StringName, payload: Variant) -> void:
		dispatches.append({"topic": topic, "payload": payload})


class FakeKernel extends Node:
	var Services: Variant = null
	var Events: Variant = null


class FakeTransport extends Node:
	var calls: Array = []
	var responses: Array = []
	var configured: int = 0
	var token: String = ""

	func Configure(networkConfig: Dictionary) -> void:
		configured += 1

	func SetToken(value: String) -> void:
		token = value

	func Request(method: int, path: String, body: Variant = null) -> Dictionary:
		calls.append({"method": method, "path": path, "body": body})
		if responses.is_empty():
			return {"ok": false, "code": 0, "error": "noResponse"}
		var _entry: Variant = responses.pop_front()
		return _entry if _entry is Dictionary else {"ok": false, "code": 0, "error": "badResponse"}


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	print("---- 未鉴权调 request ----")
	await TestNotAuthed()
	print("---- login 后 request(GET /mail) ----")
	await TestRequestGetAfterLogin()
	print("---- request 带 body ----")
	await TestRequestWithBody()
	print("---- 状态机 offline/authed ----")
	await TestStateMachine()
	print("---- 通用口错误不上报 ----")
	await TestErrorNotReported()
	print("---- login/get_save/put_save 回归 ----")
	await TestLegacyEndpoints()
	print("[NETA_GENERIC_REQUEST] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func TestNotAuthed() -> void:
	var _ctx := Make()
	var _net: Variant = _ctx["net"]
	var _transport: FakeTransport = _ctx["transport"]
	var _events: FakeEvents = _ctx["Events"]
	var _res: Dictionary = await _net.call("Request", HTTPClient.METHOD_GET, "/mail")
	Check(not bool(_res.get("ok", true)), "未鉴权 request 返回失败")
	Check(str(_res.get("error", "")) == "notAuthed", "错误 not_authed")
	Check(int(_res.get("code", -1)) == 0, "code=0")
	Check(_transport.calls.is_empty(), "not_authed 不发包")
	Check(str(_net.call("State")) == "offline", "状态仍 offline")
	var _errors := EventsOn(_events, Topics.NETWORK_ERROR)
	Check(_errors.size() == 1 and str(_errors[0].get("op")) == "request", "not_authed 经 _not_authed 派发一次 NETWORK_ERROR(op=request)")


func TestRequestGetAfterLogin() -> void:
	var _ctx := Make()
	var _net: Variant = _ctx["net"]
	var _transport: FakeTransport = _ctx["transport"]
	var _events: FakeEvents = _ctx["Events"]
	var _loginRes: Dictionary = await Login(_net, _transport)
	Check(bool(_loginRes.get("ok", false)), "回归：login 成功")
	Check(bool(_net.call("IsAuthed")), "login 后 is_authed")
	Check(_transport.token == "tokA", "login token 注入 transport")
	Check(str(_net.call("State")) == "authed", "login 后 authed")

	_transport.responses = [{"ok": true, "code": 200, "data": {"list": []}}]
	var _res: Dictionary = await _net.call("Request", HTTPClient.METHOD_GET, "/mail")
	Check(bool(_res.get("ok", false)), "request GET /mail ok")
	Check(int(_res.get("code", 0)) == 200, "code=200")
	var _data: Variant = _res.get("data", null)
	Check(_data is Dictionary and (_data as Dictionary).get("list") is Array, "data 透传 {list:[]}")
	Check(_transport.calls.size() == 2, "login + request 共两条调用")
	if _transport.calls.size() == 2:
		var _last: Dictionary = _transport.calls.back()
		Check(int(_last.get("method", -1)) == HTTPClient.METHOD_GET, "末条 method=GET")
		Check(str(_last.get("path", "")) == "/mail", "末条 path=/mail")
		Check(_last.has("body") and _last["body"] == null, "GET 无 body")
	Check(EventsOn(_events, Topics.NETWORK_ERROR).is_empty(), "成功请求不派发 NETWORK_ERROR")


func TestRequestWithBody() -> void:
	var _ctx := Make()
	var _net: Variant = _ctx["net"]
	var _transport: FakeTransport = _ctx["transport"]
	await Login(_net, _transport)
	_transport.responses = [{"ok": true, "code": 200, "data": {"ok": true}}]
	var _payload := {"id": "m1"}
	var _res: Dictionary = await _net.call("Request", HTTPClient.METHOD_POST, "/mail/claim", _payload)
	Check(bool(_res.get("ok", false)), "request POST /mail/claim ok")
	Check(_transport.calls.size() == 2, "login + claim 共两条调用")
	if _transport.calls.size() == 2:
		var _last: Dictionary = _transport.calls.back()
		Check(int(_last.get("method", -1)) == HTTPClient.METHOD_POST, "method=POST")
		Check(str(_last.get("path", "")) == "/mail/claim", "path=/mail/claim")
		var _got: Variant = _last.get("body")
		Check(_got is Dictionary and str((_got as Dictionary).get("id", "")) == "m1", "body 原样透传 {id:m1}")


func TestStateMachine() -> void:
	var _ctx := Make()
	var _net: Variant = _ctx["net"]
	var _transport: FakeTransport = _ctx["transport"]
	await Login(_net, _transport)
	Check(str(_net.call("State")) == "authed", "前置 authed")

	_transport.responses = [{"ok": false, "code": 0, "error": "transport7"}]
	var _res: Dictionary = await _net.call("Request", HTTPClient.METHOD_GET, "/mail")
	Check(not bool(_res.get("ok", true)) and int(_res.get("code", -1)) == 0, "传输失败壳原样返回")
	Check(str(_net.call("State")) == "offline", "code=0 → offline")

	_transport.responses = [{"ok": true, "code": 200, "data": {"list": []}}]
	_res = await _net.call("Request", HTTPClient.METHOD_GET, "/mail")
	Check(bool(_res.get("ok", false)), "恢复请求成功")
	Check(str(_net.call("State")) == "authed", "code=200 → 回到 authed")
	Check(States(_ctx["Events"]) == ["authed", "offline", "authed"], "状态派发序列 authed→offline→authed")


func TestErrorNotReported() -> void:
	var _ctx := Make()
	var _net: Variant = _ctx["net"]
	var _transport: FakeTransport = _ctx["transport"]
	var _events: FakeEvents = _ctx["Events"]
	await Login(_net, _transport)
	var _before := EventsOn(_events, Topics.NETWORK_ERROR).size()
	_transport.responses = [{"ok": false, "code": 500, "error": "http500"}]
	var _res: Dictionary = await _net.call("Request", HTTPClient.METHOD_GET, "/rank")
	Check(not bool(_res.get("ok", true)) and str(_res.get("error", "")) == "http500" and int(_res.get("code", -1)) == 500, "错误壳原样返回")
	Check(EventsOn(_events, Topics.NETWORK_ERROR).size() == _before, "通用口不派发 NETWORK_ERROR")
	Check(str(_net.call("State")) == "authed", "5xx 仍在线，不落 offline")


func TestLegacyEndpoints() -> void:
	var _ctx := Make()
	var _net: Variant = _ctx["net"]
	var _transport: FakeTransport = _ctx["transport"]
	var _loginRes: Dictionary = await Login(_net, _transport)
	Check(bool(_loginRes.get("ok", false)) and int(_loginRes.get("uid", 0)) == 1000000000001, "login 回归：uid 透传")
	_transport.responses = [{"ok": true, "code": 200, "data": {"ok": true, "saveRev": 3, "data": {"profile": {"name": "x"}}}}]
	var _getRes: Dictionary = await _net.call("GetSave")
	Check(bool(_getRes.get("ok", false)) and int(_getRes.get("saveRev", -1)) == 3, "get_save 回归：save_rev=3")
	_transport.responses = [{"ok": true, "code": 200, "data": {"ok": true, "saveRev": 4}}]
	var _putRes: Dictionary = await _net.call("PutSave", 3, {"profile": {"name": "x"}})
	Check(bool(_putRes.get("ok", false)) and int(_putRes.get("saveRev", -1)) == 4, "put_save 回归：save_rev=4")
	var _calls := _transport.calls
	Check(_calls.size() == 3, "三端点共三条调用")
	if _calls.size() == 3:
		Check(int(_calls[1].get("method", -1)) == HTTPClient.METHOD_GET and (str(_calls[1].get("path")) == "/save" or str(_calls[1].get("path")).begins_with("/save?")), "get_save GET /save")
		Check(int(_calls[2].get("method", -1)) == HTTPClient.METHOD_PUT and str(_calls[2].get("path")) == "/save", "put_save PUT /save")


func Make() -> Dictionary:
	var _kernel := FakeKernel.new()
	_kernel.Events = FakeEvents.new()
	add_child(_kernel)
	var _transport := FakeTransport.new()
	var _net: Variant = NET_SERVICE_SCRIPT.new()
	_net.name = "NetService"
	_kernel.add_child(_net)
	_net.call("Setup", _kernel, {"network": {"baseUrl": "http://probe.local", "requestTimeout": 15.0}}, _transport)
	return {"kernel": _kernel, "Events": _kernel.Events, "transport": _transport, "net": _net}


func LoginShell() -> Dictionary:
	return {
		"ok": true,
		"code": 200,
		"data": {"ok": true, "uid": 1000000000001, "token": "tokA", "saveRev": 0, "hasSave": false},
	}


func Login(net: Variant, transport: FakeTransport) -> Dictionary:
	transport.responses = [LoginShell()]
	return await net.call("Login", "devOpenid", "anon1", "0.1.0")


func EventsOn(Events: FakeEvents, topic: StringName) -> Array:
	var _out: Array = []
	for _entry in Events.dispatches:
		if StringName(_entry.get("topic", &"")) == topic:
			_out.append(_entry.get("payload"))
	return _out


func States(Events: FakeEvents) -> Array:
	var _out: Array = []
	for _payload in EventsOn(Events, Topics.NETWORK_STATE):
		_out.append(str((_payload as Dictionary).get("state", "")))
	return _out


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
