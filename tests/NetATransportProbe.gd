extends Node

## A 路传输探针：NetService + Transport 全链（底座级，探针自行 new + setup + 注册 &"net"），
## 请求 Callable 注入假响应。不依赖 Kernel.Boot()。
## 断言：成功/401/404/409/413/429/超时/5xx、重试次数与退避（只 GET）、POST/PUT 不重试、
## PUT 失败不入队（无隐藏补发）、状态派发次数、NETWORK_STATE/NETWORK_ERROR payload 形状、
## 本地 256KB 护栏、无 base_url、clear_auth。
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetATransportProbe.tscn

const NET_SERVICE_SCRIPT := preload("res://Assets/Scripts/Net/NetService.gd")
const TRANSPORT_SCRIPT := preload("res://Assets/Scripts/Net/Transport.gd")
const NET_MODEL := preload("res://Assets/Scripts/Net/NetModelDefine.gd")

var passCount := 0
var fail := 0
var scripted: Array = []
var calls: Array = []
var sleeps: Array = []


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


func Respond(raw: Dictionary) -> void:
	scripted.append(raw)


func RespondN(count: int, raw: Dictionary) -> void:
	for _i in range(count):
		scripted.append(raw.duplicate(true))


func ResetIo() -> void:
	scripted.clear()
	calls.clear()
	sleeps.clear()


func TransportError() -> Dictionary:
	return {"ok": false, "code": 0, "error": "transport4"}


## 结构性断言：脚本自己的方法表里不许再出现 flush/pending/queue 类方法（离线队列已整体删除）。
func NoResendHubMethods(target: Variant) -> bool:
	var _script: Variant = target.get_script()
	if _script == null:
		return false
	for _method in _script.get_script_method_list():
		var _lower := str(_method.get("name", "")).to_lower()
		if _lower.contains("flush") or _lower.contains("pending") or _lower.contains("queue"):
			return false
	return true


func RequestStub(url: String, method: int, body: String, headers: PackedStringArray, timeout: float) -> Dictionary:
	calls.append({"url": url, "method": method, "body": body, "headers": headers, "timeout": timeout})
	if scripted.is_empty():
		return TransportError()
	return scripted.pop_front()


func SleepStub(seconds: float) -> void:
	sleeps.append(seconds)


func Run() -> void:
	print("---- 装配：StubKernel + NetService（底座级，探针自行注册） ----")
	var _kernel := StubKernel.new()
	add_child(_kernel)
	var _net: Variant = NET_SERVICE_SCRIPT.new()
	_net.name = "NetService"
	_kernel.add_child(_net)
	# 注入：真 Transport + 假请求/假睡眠（不走真 HTTP，不等真时间）。
	var _transport: Variant = TRANSPORT_SCRIPT.new(null, RequestStub, SleepStub)
	_net.call("Setup", _kernel, {"network": {"baseUrl": "http://probe.local/", "requestTimeout": 15.0}}, _transport)
	_kernel.Services.Register(&"net", _net)
	Check(_kernel.Services.Require(&"net") == _net, "服务 &\"net\" 已注册")
	Check(str(_net.call("State")) == "offline", "初始状态 offline")
	Check(not bool(_net.call("IsAuthed")), "初始未登录")
	Check(int(_net.call("AuthUid")) == 0, "初始 uid=0")

	var _states: Array = []
	var _errors: Array = []
	_kernel.Events.Subscribe(Topics.NETWORK_STATE, func(payload: Variant) -> void: _states.append(payload))
	_kernel.Events.Subscribe(Topics.NETWORK_ERROR, func(payload: Variant) -> void: _errors.append(payload))
	Check(_states.is_empty() and _errors.is_empty(), "无请求时零派发（不轮询）")

	print("---- 未登录调 get_save ----")
	ResetIo()
	var _r: Dictionary = await _net.call("GetSave")
	Check(not bool(_r.get("ok", true)) and str(_r.get("error")) == "notAuthed", "未登录 get_save → not_authed")
	Check(calls.is_empty(), "not_authed 不发包")
	Check(_errors.size() == 1 and str(_errors[0].get("op")) == "getSave", "not_authed 派发 NETWORK_ERROR")
	Check(_states.is_empty(), "not_authed 不改状态")

	print("---- login 成功 ----")
	ResetIo()
	Respond({"ok": true, "code": 200, "data": {"ok": true, "uid": 1000000000001.0, "token": "tokDev", "saveRev": 0.0, "hasSave": false}})
	var _beforeStates := _states.size()
	_r = await _net.call("Login", "devOpenid", "anon1", "0.1.0")
	Check(bool(_r.get("ok", false)), "login 成功")
	Check(int(_r.get("uid", 0)) == 1000000000001, "login uid 转 int")
	Check(str(_r.get("token", "")) == "tokDev", "login token 透传")
	Check(int(_r.get("saveRev", -1)) == 0, "login save_rev 转 int")
	Check(bool(_r.get("hasSave", true)) == false, "login has_save=false")
	Check(calls.size() == 1, "login 只发一次")
	Check(str(calls[0]["url"]) == "http://probe.local/login", "base_url 去尾斜杠拼接")
	Check(int(calls[0]["method"]) == HTTPClient.METHOD_POST, "login 用 POST")
	Check(is_equal_approx(float(calls[0]["timeout"]), 15.0), "超时 15 秒")
	Check(str(calls[0]["headers"][0]) == "Content-Type: application/json", "公共头 Content-Type")
	var _loginBody: Variant = JSON.parse_string(str(calls[0]["body"]))
	Check(_loginBody is Dictionary, "login body 是 JSON")
	if _loginBody is Dictionary:
		Check(str(_loginBody.get("code")) == "devOpenid", "login code 逐字")
		Check(str(_loginBody.get("anonymousCode")) == "anon1", "login anonymous_code 逐字")
		Check(str(_loginBody.get("clientVersion")) == "0.1.0", "login client_version 逐字")
		Check(int(_loginBody.get("apiVersion", 0)) == 1, "login api_version=1")
	Check(bool(_net.call("IsAuthed")), "login 后 is_authed")
	Check(int(_net.call("AuthUid")) == 1000000000001, "AuthUid")
	Check(_states.size() == _beforeStates + 1 and str(_states.back().get("state")) == "authed", "状态派发 authed 一次")
	Check(_states.back().size() == 1, "NETWORK_STATE payload 只有 state")
	Check(_errors.size() == 1, "login 成功不派发 NETWORK_ERROR")

	print("---- get_save 成功 ----")
	ResetIo()
	_beforeStates = _states.size()
	var _testData := {"profile": {"name": "循环"}, "inventory": []}
	Respond({"ok": true, "code": 200, "data": {"ok": true, "saveRev": 3.0, "data": _testData}})
	_r = await _net.call("GetSave")
	Check(bool(_r.get("ok", false)) and int(_r.get("saveRev", -1)) == 3, "get_save save_rev=3")
	Check((_r.get("data") as Dictionary).get("profile") == _testData["profile"], "get_save data 透传")
	Check(calls.size() == 1 and int(calls[0]["method"]) == HTTPClient.METHOD_GET, "get_save 用 GET")
	Check(str(calls[0]["body"]) == "", "GET 无 body")
	var _authHeader := ""
	for _header in calls[0]["headers"]:
		if str(_header).begins_with("Authorization:"):
			_authHeader = str(_header)
	Check(_authHeader == "Authorization: Bearer tok_dev", "token 注入 Bearer")
	Check(_states.size() == _beforeStates, "状态未变不重复派发")

	print("---- get_save 404 no_save ----")
	ResetIo()
	var _beforeErrors := _errors.size()
	Respond({"ok": false, "code": 404, "error": "http404", "body": "{\"ok\":false,\"error\":\"noSave\"}"})
	_r = await _net.call("GetSave")
	Check(not bool(_r.get("ok", true)) and str(_r.get("error")) == "noSave" and int(_r.get("code", 0)) == 404, "404 → no_save")
	Check(calls.size() == 1, "404 不重试")
	Check(_errors.size() == _beforeErrors, "no_save 是正常分支，不派发 NETWORK_ERROR")

	print("---- get_save 401 invalid_token ----")
	ResetIo()
	_beforeErrors = _errors.size()
	_beforeStates = _states.size()
	Respond({"ok": false, "code": 401, "error": "http401", "body": "{\"ok\":false,\"error\":\"invalidToken\"}"})
	_r = await _net.call("GetSave")
	Check(str(_r.get("error")) == "invalidToken" and int(_r.get("code", 0)) == 401, "401 → invalid_token")
	Check(_errors.size() == _beforeErrors + 1, "401 派发 NETWORK_ERROR 一次")
	Check(str(_errors.back().get("op")) == "getSave" and str(_errors.back().get("error")) == "invalidToken" and int(_errors.back().get("code", 0)) == 401, "NETWORK_ERROR payload 逐字")
	Check(_errors.back().size() == 3, "NETWORK_ERROR payload 恰好 op/error/code")
	Check(_states.size() == _beforeStates, "401 仍在线，不派发 offline")

	print("---- put_save 成功 ----")
	ResetIo()
	Respond({"ok": true, "code": 200, "data": {"ok": true, "saveRev": 4.0}})
	_r = await _net.call("PutSave", 3, {"profile": {"name": "循环"}})
	Check(bool(_r.get("ok", false)) and int(_r.get("saveRev", -1)) == 4, "put_save → save_rev=4")
	Check(calls.size() == 1 and int(calls[0]["method"]) == HTTPClient.METHOD_PUT, "put_save 用 PUT")
	var _putBody: Variant = JSON.parse_string(str(calls[0]["body"]))
	Check(_putBody is Dictionary, "put body 是 JSON")
	if _putBody is Dictionary:
		Check(int(_putBody.get("schemaVersion", 0)) == 1, "put schema_version=1")
		Check(int(_putBody.get("saveRev", -1)) == 3, "put save_rev=3")
		Check((_putBody.get("data") as Dictionary).get("profile") == {"name": "循环"}, "put data 逐字")

	print("---- put_save 409 rev_conflict ----")
	ResetIo()
	_beforeErrors = _errors.size()
	Respond({"ok": false, "code": 409, "error": "http409", "body": "{\"ok\":false,\"error\":\"revConflict\",\"saveRev\":9}"})
	_r = await _net.call("PutSave", 3, {"profile": {}})
	Check(str(_r.get("error")) == "revConflict" and int(_r.get("saveRev", -1)) == 9, "409 → rev_conflict + 服务器 rev")
	Check(calls.size() == 1, "409 不重试")
	Check(_errors.size() == _beforeErrors, "rev_conflict 不派发 NETWORK_ERROR")

	print("---- put_save 413（服务器壳） ----")
	ResetIo()
	_beforeErrors = _errors.size()
	Respond({"ok": false, "code": 413, "error": "http413", "body": "{\"ok\":false,\"error\":\"tooLarge\"}"})
	_r = await _net.call("PutSave", 4, {"profile": {}})
	Check(str(_r.get("error")) == "tooLarge" and int(_r.get("code", 0)) == 413, "413 → too_large")
	Check(_errors.size() == _beforeErrors + 1 and str(_errors.back().get("error")) == "tooLarge", "413 派发 NETWORK_ERROR")

	print("---- put_save 本地 256KB 护栏 ----")
	ResetIo()
	_beforeErrors = _errors.size()
	var _huge := "x".repeat(300 * 1024)
	_r = await _net.call("PutSave", 5, {"blob": _huge})
	Check(str(_r.get("error")) == "tooLarge" and int(_r.get("code", 0)) == 413, "本地护栏 → too_large")
	Check(calls.is_empty(), "超 256KB 不发包")
	Check(_errors.size() == _beforeErrors + 1, "本地护栏派发 NETWORK_ERROR")

	print("---- put_save 429 rate_limited ----")
	ResetIo()
	Respond({"ok": false, "code": 429, "error": "http429", "body": "{\"ok\":false,\"error\":\"rateLimited\"}"})
	_r = await _net.call("PutSave", 4, {"profile": {}})
	Check(str(_r.get("error")) == "rateLimited" and int(_r.get("code", 0)) == 429, "429 → rate_limited")
	Check(calls.size() == 1, "429 不重试")

	print("---- GET 传输失败：重试 3 次 + 指数退避 ----")
	ResetIo()
	_beforeErrors = _errors.size()
	_beforeStates = _states.size()
	RespondN(4, TransportError())
	_r = await _net.call("GetSave")
	Check(calls.size() == 4, "GET 传输失败共试 4 次（1+3 重试）")
	Check(sleeps.size() == 3, "退避睡 3 次")
	if sleeps.size() == 3:
		Check(is_equal_approx(float(sleeps[0]), 1.0) and is_equal_approx(float(sleeps[1]), 2.0) and is_equal_approx(float(sleeps[2]), 4.0), "退避 1/2/4 秒")
	Check(int(_r.get("code", -1)) == 0 and str(_r.get("error")).begins_with("transport"), "重试耗尽返回传输错误")
	Check(_errors.size() == _beforeErrors + 1, "重试只派发 NETWORK_ERROR 一次")
	Check(_states.size() == _beforeStates + 1 and str(_states.back().get("state")) == "offline", "断网派发 offline 一次")

	print("---- POST login 传输失败：不重试 ----")
	ResetIo()
	_beforeStates = _states.size()
	RespondN(1, TransportError())
	_r = await _net.call("Login", "c", "a", "v")
	Check(calls.size() == 1, "POST 不重试（只 1 次）")
	Check(not bool(_r.get("ok", true)) and int(_r.get("code", -1)) == 0, "login 传输失败返回错误")
	Check(_states.size() == _beforeStates, "已 offline，不重复派发")

	print("---- 5xx 重试后成功 ----")
	ResetIo()
	_beforeStates = _states.size()
	RespondN(2, {"ok": false, "code": 503, "error": "http503", "body": ""})
	Respond({"ok": true, "code": 200, "data": {"ok": true, "saveRev": 3.0, "data": {}}})
	_r = await _net.call("GetSave")
	Check(bool(_r.get("ok", false)), "503×2 后成功")
	Check(calls.size() == 3 and sleeps.size() == 2, "5xx 重试 2 次")
	Check(_states.size() == _beforeStates + 1 and str(_states.back().get("state")) == "authed", "恢复后派发 authed")

	print("---- PUT 传输级失败：不重试，原样透传 ----")
	ResetIo()
	_beforeStates = _states.size()
	_beforeErrors = _errors.size()
	Respond({"ok": false, "code": 0, "error": "transportTimeout"})
	_r = await _net.call("PutSave", 4, {"profile": {"n": 1}})
	Check(calls.size() == 1, "PUT 传输失败只发 1 次（不重试）")
	Check(str(_r.get("error")) == "transportTimeout" and int(_r.get("code", -1)) == 0, "PUT 失败原样透传 transportTimeout")
	Check(sleeps.is_empty(), "PUT 失败不退避重发")
	Check(_states.size() == _beforeStates + 1 and str(_states.back().get("state")) == "offline", "PUT 断网派发 offline 一次")
	Check(_errors.size() == _beforeErrors + 1 and str(_errors.back().get("op")) == "putSave", "PUT 失败派发 NETWORK_ERROR 一次")

	print("---- PUT 失败不入队：第二次仍真实发出 ----")
	ResetIo()
	Respond({"ok": false, "code": 0, "error": "transportTimeout"})
	_r = await _net.call("PutSave", 4, {"profile": {"n": 2}})
	Check(calls.size() == 1, "第二次 PUT 真实发出 1 次")
	Check(not bool(_r.get("ok", true)) and str(_r.get("error")) == "transportTimeout", "第二次 PUT 失败透传")
	Check(NoResendHubMethods(_net), "NetService 脚本无任何队列/flush 方法（队列已删）")
	Check(NoResendHubMethods(_transport), "Transport 脚本无任何队列/flush 方法（队列已删）")
	# 给一次 GET 成功（服务器在线），若存在隐藏队列此刻会偷偷补发；断言只有这一次 GET。
	ResetIo()
	_beforeStates = _states.size()
	Respond({"ok": true, "code": 200, "data": {"ok": true, "saveRev": 5.0, "data": {}}})
	_r = await _net.call("GetSave")
	Check(calls.size() == 1 and int(calls[0]["method"]) == HTTPClient.METHOD_GET, "恢复在线后无隐藏补发（只有这次 GET）")
	Check(_states.size() == _beforeStates + 1 and str(_states.back().get("state")) == "authed", "恢复在线派发 authed 一次")

	print("---- clear_auth ----")
	# 上一段 GET 成功后状态已是 authed，这里直接测登出转 online。
	_beforeStates = _states.size()
	_net.call("ClearAuth")
	Check(not bool(_net.call("IsAuthed")) and int(_net.call("AuthUid")) == 0, "clear_auth 清空身份")
	Check(_states.size() == _beforeStates + 1 and str(_states.back().get("state")) == "online", "clear_auth 派发 online 一次")
	_net.call("ClearAuth")
	Check(_states.size() == _beforeStates + 1, "重复 clear_auth 不再派发")

	print("---- 无 base_url ----")
	ResetIo()
	_beforeStates = _states.size()
	_net.call("Setup", _kernel, {"network": {"baseUrl": "", "requestTimeout": 15.0}}, TRANSPORT_SCRIPT.new(null, RequestStub, SleepStub))
	_r = await _net.call("Login", "c", "a", "v")
	Check(str(_r.get("error")) == "noBaseUrl", "空 base_url → no_base_url")
	Check(calls.is_empty(), "空 base_url 不发包")
	Check(_states.size() == _beforeStates + 1 and str(_states.back().get("state")) == "offline", "no_base_url 派发 offline")

	print("RESULT: %d passed, %d failed" % [passCount, fail])
	print("PROBE_DONE")
	get_tree().quit(0 if fail == 0 else 1)