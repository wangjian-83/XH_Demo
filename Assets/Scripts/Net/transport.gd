extends RefCounted

## 网络传输插座：拼 baseUrl、注入 token、超时、失败重试、结果归一。
## 真插座：构造时接受请求 Callable（默认走 HttpUtil.RequestJson），探针注入假响应即可
## 测 200/401/404/409/413/429/超时/重试，不需要真服务器。
##
## 重试策略（docs/网络模块设计.md 修订版）：**只对 GET 重试**，≤3 次，1s/2s/4s 指数退避。
## PUT 在 rev 语义下不幂等（每接受一次 rev+1）：超时重发同一个 rev 若第一发已落库必吃 409，
## B 路收到 409 会 GET 覆盖 ⇒ 静默丢改动。所以 PUT 的失败原样返回，重发主人只有 B 路。
## 不做离线队列（§5.2 修订：局中掉线由 B 路防抖窗口独占重发，A 路再存队列就是第二套主人）。

const NET_MODEL := preload("res://Assets/Scripts/Net/NetModelDefine.gd")

var baseUrl := ""
var timeout := NET_MODEL.DEFAULT_TIMEOUT

var host: Node = null
var requestCallable: Callable = Callable()
var sleepCallable: Callable = Callable()
var token := ""


func _init(hostRef: Node = null, requestRef: Callable = Callable(), sleepRef: Callable = Callable()) -> void:
	host = hostRef
	requestCallable = requestRef
	sleepCallable = sleepRef


func Configure(networkConfig: Dictionary) -> void:
	baseUrl = TrimBase(str(networkConfig.get("baseUrl", "")))
	var _rawTimeout: Variant = networkConfig.get("requestTimeout", null)
	timeout = float(_rawTimeout) if _rawTimeout != null else NET_MODEL.DEFAULT_TIMEOUT
	if timeout <= 0.0:
		timeout = NET_MODEL.DEFAULT_TIMEOUT


func SetToken(value: String) -> void:
	token = value


func GetToken() -> String:
	return token


## 发一次逻辑请求。返回统一壳：{ok, code, data?|error?}
func Request(method: int, path: String, body: Variant = null) -> Dictionary:
	return await Execute(method, path, body)


func Execute(method: int, path: String, body: Variant) -> Dictionary:
	if baseUrl == "":
		return {"ok": false, "code": 0, "error": "noBaseUrl"}
	var _url := baseUrl + path
	var _text := "" if body == null else JSON.stringify(body)
	var _attempt := 0
	var _raw: Dictionary = {}
	while true:
		_raw = await Send(_url, method, _text)
		if not Retryable(method, _raw) or _attempt >= NET_MODEL.RETRY_MAX:
			break
		_attempt += 1
		await Wait(NET_MODEL.RETRY_BASE_DELAY * pow(NET_MODEL.RETRY_FACTOR, _attempt - 1))
	return Normalize(_raw)


func Send(url: String, method: int, text: String) -> Dictionary:
	var _headers := PackedStringArray(["Content-Type: application/json"])
	if token != "":
		_headers.append("Authorization: Bearer " + token)
	if requestCallable.is_valid():
		var _raw: Variant = requestCallable.call(url, method, text, _headers, timeout)
		if _raw is Signal:
			_raw = await _raw
		if _raw is Dictionary:
			return _raw
		return {"ok": false, "code": 0, "error": "badResponse"}
	if host == null or not is_instance_valid(host):
		return {"ok": false, "code": 0, "error": "noHost"}
	var _result: Dictionary = await HttpUtil.RequestJson(host, url, method, text, _headers, timeout)
	return _result


func Retryable(method: int, raw: Dictionary) -> bool:
	if method != HTTPClient.METHOD_GET:
		return false
	var _error := str(raw.get("error", ""))
	if _error.begins_with("transport") or _error.begins_with("requestStart"):
		return true
	var _code := int(raw.get("code", 0))
	if _code == 0:
		return true
	return _code >= 500


func Normalize(raw: Dictionary) -> Dictionary:
	var _code := int(raw.get("code", 0))
	if bool(raw.get("ok", false)) and _code >= 200 and _code < 300:
		var _data: Variant = raw.get("data")
		if _data is Dictionary:
			return {"ok": true, "code": _code, "data": _data}
		return {"ok": false, "code": _code, "error": "badPayload"}
	var _error := str(raw.get("error", "unknown"))
	var _parsed: Variant = null
	var _bodyText := str(raw.get("body", ""))
	if _bodyText != "":
		var _parser := JSON.new()
		if _parser.parse(_bodyText) == OK:
			_parsed = _parser.data
	if _parsed is Dictionary and str((_parsed as Dictionary).get("error", "")) != "":
		_error = str((_parsed as Dictionary)["error"])
	var _out := {"ok": false, "code": _code, "error": _error}
	if _parsed is Dictionary:
		_out["data"] = _parsed
	return _out


func Wait(seconds: float) -> void:
	if sleepCallable.is_valid():
		var _slept: Variant = sleepCallable.call(seconds)
		if _slept is Signal:
			await _slept
		return
	if host == null or not is_instance_valid(host):
		return
	var _tree := host.get_tree()
	if _tree == null:
		return
	await _tree.create_timer(seconds).timeout


func TrimBase(value: String) -> String:
	var _text := value.strip_edges()
	while _text.ends_with("/"):
		_text = _text.substr(0, _text.length() - 1)
	return _text
