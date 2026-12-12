extends Node

## D 路联调冒烟（headless）：
##   1) 先在 XunHuanServer 起服务（mock 模式）：npm start（默认 127.0.0.1:8791）
##   2) 再跑：
##      Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetDHttpSmoke.tscn
##   可用 NETD_BASE_URL 覆盖服务地址。每次运行用全新的 mock 账号（mock:netd_probe_<毫秒>）。

const DEFAULT_BASE := "http://127.0.0.1:8791"

var base := DEFAULT_BASE
var passCount := 0
var fail := 0


func _ready() -> void:
	var _envBase := OS.get_environment("NETD_BASE_URL")
	if not _envBase.is_empty():
		base = _envBase
	await Run()
	print("[netD] SUMMARY PASS=%d FAIL=%d base=%s" % [passCount, fail, base])
	get_tree().quit(1 if fail > 0 else 0)


func Check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		passCount += 1
		print("[netD] PASS " + name)
	else:
		fail += 1
		print("[netD] FAIL " + name + ("" if detail.is_empty() else " :: " + detail))


func Req(method: int, path: String, body: Dictionary = {}, token: String = "") -> Dictionary:
	var _http := HTTPRequest.new()
	add_child(_http)
	_http.timeout = 5.0
	var _headers := PackedStringArray(["Content-Type: application/json"])
	if not token.is_empty():
		_headers.append("Authorization: Bearer " + token)
	var _payload := ""
	if method != HTTPClient.METHOD_GET:
		_payload = JSON.stringify(body)
	var _err := _http.request(base + path, _headers, method, _payload)
	if _err != OK:
		_http.queue_free()
		return {"status": -1, "json": {}, "error": "request_err_%d" % _err}
	var _res: Array = await _http.request_completed
	_http.queue_free()
	var _status: int = int(_res[1])
	var _text := (_res[3] as PackedByteArray).get_string_from_utf8()
	var _parsed: Variant = JSON.parse_string(_text)
	var _json: Dictionary = _parsed if _parsed is Dictionary else {}
	return {"status": _status, "json": _json, "text": _text}


func Run() -> void:
	var _code := "mock:netd_probe_%d" % Time.get_unix_time_from_system()

	# 1) 登录
	var _r := await Req(HTTPClient.METHOD_POST, "/login", {
		"code": _code,
		"anonymousCode": "",
		"clientVersion": "netd-probe",
		"apiVersion": 1,
	})
	var _login: Dictionary = _r["json"]
	var _token: String = str(_login.get("token", ""))
	Check("login200", _r["status"] == 200 and bool(_login.get("ok", false)), str(_r["status"]))
	Check("loginUid", float(_login.get("uid", 0)) >= 1000000000000.0, str(_login.get("uid", null)))
	Check("loginNoSave", int(_login.get("saveRev", -1)) == 0 and bool(_login.get("hasSave", true)) == false)
	Check("loginToken", not _token.is_empty())

	# 2) 新账号 GET → 404 no_save
	_r = await Req(HTTPClient.METHOD_GET, "/save", {}, _token)
	Check("getNoSave404", _r["status"] == 404 and str(_r["json"].get("error", "")) == "noSave", str(_r["status"]))

	# 3) 首次 PUT → rev 1
	var _data := {"profile": {"name": "netD", "level": 1}, "settings": {"lang": "zh"}}
	_r = await Req(HTTPClient.METHOD_PUT, "/save", {"schemaVersion": 1, "saveRev": 0, "data": _data}, _token)
	Check("putFirstRev1", _r["status"] == 200 and int(_r["json"].get("saveRev", -1)) == 1, _r["text"])

	# 4) GET 取回
	_r = await Req(HTTPClient.METHOD_GET, "/save", {}, _token)
	var _save: Dictionary = _r["json"]
	var _gotName := ""
	var _prof: Variant = _save.get("data")
	if _prof is Dictionary:
		var _p: Dictionary = _prof.get("profile", {})
		_gotName = str(_p.get("name", ""))
	Check("getRoundtrip", _r["status"] == 200 and int(_save.get("saveRev", -1)) == 1 and _gotName == "netD", _r["text"])

	# 5) 旧 rev → 409 且带服务器当前 rev
	_r = await Req(HTTPClient.METHOD_PUT, "/save", {"schemaVersion": 1, "saveRev": 0, "data": {"profile": {"name": "stale"}}}, _token)
	Check("putStale409", _r["status"] == 409
		and str(_r["json"].get("error", "")) == "revConflict"
		and int(_r["json"].get("saveRev", -1)) == 1, _r["text"])

	# 6) 被拒后存档未变
	_r = await Req(HTTPClient.METHOD_GET, "/save", {}, _token)
	Check("getUnchanged", int(_r["json"].get("saveRev", -1)) == 1, _r["text"])