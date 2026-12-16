extends RefCounted

## 发 HTTP 请求。负责拼地址，带 token，处理超时和失败重试，最后返回统一格式。
## 默认用 HttpUtil.RequestJson 发请求，也可以传自己的请求函数进来，直接返回响应，不用连服务器。
## 覆盖 200 / 401 / 404 / 409 / 413 / 429 / 超时和重试，不需要真服务器。
##
## 只有 GET 会重试，最多 3 次，每次等待时间翻倍：1 秒，2 秒，4 秒。
## PUT 不重试。每成功上传一次，服务器的 rev 就加 1；超时后重发同一个 rev，如果第一次其实已经写进去了，服务器会返回 409。
## 收到 409 后，存档流程会重新拉服务器存档覆盖本地，玩家的改动就悄悄没了。所以 PUT 失败直接原样返回，不在这里重发。
## 这里也不做离线队列。断线后的重发由存档流程统一管，这里再存一份队列就变成两套重发逻辑了。

const NET_MODEL := preload("res://Assets/Scripts/Net/NetModelDefine.gd")

# 请求基地址，末尾多余的斜杠会去掉。
var baseUrl := ""
# 单次请求超时秒数，没配置就用默认值。
var timeout := NET_MODEL.DEFAULT_TIMEOUT

# 宿主节点，默认用它来发 HTTP 请求。
var host: Node = null
# 自己传进来的请求函数，优先级比默认的 HTTP 请求高。
var requestCallable: Callable = Callable()
# 自己传进来的等待函数，用来等重试间隔。
var sleepCallable: Callable = Callable()
# 当前登录 token，有值时会放到请求头里。
var token := ""


# 构造请求对象。可以传入宿主节点，请求函数和等待函数。
func _init(hostRef: Node = null, requestRef: Callable = Callable(), sleepRef: Callable = Callable()) -> void:
	host = hostRef
	requestCallable = requestRef
	sleepCallable = sleepRef


# 读取网络配置，设置基地址和超时时间。
func Configure(networkConfig: Dictionary) -> void:
	baseUrl = TrimBase(str(networkConfig.get("baseUrl", "")))
	# 配置里的超时原始值。
	var _rawTimeout: Variant = networkConfig.get("requestTimeout", null)
	timeout = float(_rawTimeout) if _rawTimeout != null else NET_MODEL.DEFAULT_TIMEOUT
	if timeout <= 0.0:
		timeout = NET_MODEL.DEFAULT_TIMEOUT


# 设置登录 token。
func SetToken(value: String) -> void:
	token = value


# 取当前登录 token。
func GetToken() -> String:
	return token


## 发一次请求，返回 {ok, code, data} 或 {ok, code, error}。
func Request(method: int, path: String, body: Variant = null) -> Dictionary:
	return await Execute(method, path, body)


# 发请求。按规则决定要不要重试，最后返回整理好的结果。
func Execute(method: int, path: String, body: Variant) -> Dictionary:
	if baseUrl == "":
		return {"ok": false, "code": 0, "error": "noBaseUrl"}
	# 基地址加路径得到的完整地址。
	var _url := baseUrl + path
	# 请求体转成 JSON 文本，没有请求体就是空串。
	var _text := "" if body == null else JSON.stringify(body)
	# 已经重试了几次。
	var _attempt := 0
	# 最近一次请求的原始响应。
	var _raw: Dictionary = {}
	while true:
		_raw = await Send(_url, method, _text)
		if not Retryable(method, _raw) or _attempt >= NET_MODEL.RETRY_MAX:
			break
		_attempt += 1
		await Wait(NET_MODEL.RETRY_BASE_DELAY * pow(NET_MODEL.RETRY_FACTOR, _attempt - 1))
	return Normalize(_raw)


# 发一次 HTTP 请求。有自定义请求函数就用它，否则走默认实现。
func Send(url: String, method: int, text: String) -> Dictionary:
	# 请求头，默认声明 JSON 请求体。
	var _headers := PackedStringArray(["Content-Type: application/json"])
	if token != "":
		_headers.append("Authorization: Bearer " + token)
	if requestCallable.is_valid():
		# 自定义请求函数返回的原始响应。
		var _raw: Variant = requestCallable.call(url, method, text, _headers, timeout)
		if _raw is Signal:
			_raw = await _raw
		if _raw is Dictionary:
			return _raw
		return {"ok": false, "code": 0, "error": "badResponse"}
	if host == null or not is_instance_valid(host):
		return {"ok": false, "code": 0, "error": "noHost"}
	# 默认 HTTP 请求返回的原始响应。
	var _result: Dictionary = await HttpUtil.RequestJson(host, url, method, text, _headers, timeout)
	return _result


# 判断这次失败要不要重试。只有 GET 的网络错误和 5xx 才重试。
func Retryable(method: int, raw: Dictionary) -> bool:
	if method != HTTPClient.METHOD_GET:
		return false
	# 响应里的错误原因。
	var _error := str(raw.get("error", ""))
	if _error.begins_with("transport") or _error.begins_with("requestStart"):
		return true
	# 响应里的状态码。
	var _code := int(raw.get("code", 0))
	if _code == 0:
		return true
	return _code >= 500


# 把原始响应整理成统一格式。成功取 data，失败尽量读出服务器给的错误码。
func Normalize(raw: Dictionary) -> Dictionary:
	# 响应状态码。
	var _code := int(raw.get("code", 0))
	if bool(raw.get("ok", false)) and _code >= 200 and _code < 300:
		# 响应里的业务数据。
		var _data: Variant = raw.get("data")
		if _data is Dictionary:
			return {"ok": true, "code": _code, "data": _data}
		return {"ok": false, "code": _code, "error": "badPayload"}
	# 失败原因，默认 unknown。
	var _error := str(raw.get("error", "unknown"))
	# 从失败响应体解析出来的 JSON。
	var _parsed: Variant = null
	# 失败响应体的原始文本。
	var _bodyText := str(raw.get("body", ""))
	if _bodyText != "":
		# 用来解析响应体的 JSON 解析器。
		var _parser := JSON.new()
		if _parser.parse(_bodyText) == OK:
			_parsed = _parser.data
	if _parsed is Dictionary and str((_parsed as Dictionary).get("error", "")) != "":
		_error = str((_parsed as Dictionary)["error"])
	# 准备返回的失败结果。
	var _out := {"ok": false, "code": _code, "error": _error}
	if _parsed is Dictionary:
		_out["data"] = _parsed
	return _out


# 等待指定秒数。有自己的等待函数就用它，否则用场景树的计时器。
func Wait(seconds: float) -> void:
	if sleepCallable.is_valid():
		# 自定义等待函数返回的信号或结果。
		var _slept: Variant = sleepCallable.call(seconds)
		if _slept is Signal:
			await _slept
		return
	if host == null or not is_instance_valid(host):
		return
	# 宿主节点所在的场景树，用来创建计时器。
	var _tree := host.get_tree()
	if _tree == null:
		return
	await _tree.create_timer(seconds).timeout


# 去掉基地址首尾空白和末尾多余的斜杠。
func TrimBase(value: String) -> String:
	# 去掉首尾空白后的基地址。
	var _text := value.strip_edges()
	while _text.ends_with("/"):
		_text = _text.substr(0, _text.length() - 1)
	return _text
