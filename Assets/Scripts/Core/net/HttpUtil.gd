# HTTP 小工具 , 统一带超时与失败壳 .
class_name HttpUtil
extends RefCounted

# 小于 1KB 的请求体不压缩 , 避免额外开销 .
const GZIP_MIN_BYTES := 1024


# 请求并解析 JSON .
static func RequestJson(host: Node, url: String, method: int = HTTPClient.METHOD_GET, body: String = "", headers: PackedStringArray = PackedStringArray(), timeout: float = 15.0) -> Dictionary:
	if host == null or not is_instance_valid(host):
		return {"ok": false, "code": 0, "error": "noHost"}
	# HTTP 请求对象 .
	var _req := NewRequest(timeout)
	# 局部请求头副本 , 不改调用方传入的数组 .
	var _sendHeaders := headers.duplicate()
	if body != "" and not HasHeader(_sendHeaders, "Content-Type"):
		_sendHeaders.append("Content-Type: application/json")
	host.add_child(_req)
	# 发起请求返回码 .
	var _err: Error = OK
	if body != "" and not HasHeader(_sendHeaders, "Content-Encoding"):
		var _prepared := PrepareBodyForSend(body, ShouldCompressUpload())
		if bool(_prepared["compressed"]):
			_sendHeaders.append("Content-Encoding: gzip")
			var _bytes: PackedByteArray = _prepared["bytes"]
			_err = _req.request_raw(url, _sendHeaders, method, _bytes)
		else:
			_err = _req.request(url, _sendHeaders, method, body)
	else:
		_err = _req.request(url, _sendHeaders, method, body)
	if _err != OK:
		if is_instance_valid(_req):
			_req.queue_free()
		return {"ok": false, "code": 0, "error": "requestStart%d" % _err}
	# 请求完成回调结果 .
	var _result: Array = await _req.request_completed
	# HTTP 响应码 .
	var _responseCode := int(_result[1])
	# 响应体字节 .
	var _responseBody: PackedByteArray = _result[3]
	if is_instance_valid(_req):
		_req.queue_free()
	if int(_result[0]) != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "code": _responseCode, "error": "transport%d" % int(_result[0])}
	if _responseCode < 200 or _responseCode >= 300:
		return {"ok": false, "code": _responseCode, "error": "http%d" % _responseCode, "body": _responseBody.get_string_from_utf8()}
	# 响应体文本 .
	var _text := _responseBody.get_string_from_utf8()
	# JSON 解析器 .
	var _parser := JSON.new()
	if _parser.parse(_text) != OK:
		return {"ok": false, "code": _responseCode, "error": "jsonParse", "body": _text}
	return {"ok": true, "code": _responseCode, "data": _parser.data, "body": _text}


# 请求并返回纯文本 .
static func RequestText(host: Node, url: String, method: int = HTTPClient.METHOD_GET, body: String = "", headers: PackedStringArray = PackedStringArray(), timeout: float = 15.0) -> Dictionary:
	if host == null or not is_instance_valid(host):
		return {"ok": false, "code": 0, "error": "noHost"}
	# HTTP 请求对象 .
	var _req := NewRequest(timeout)
	host.add_child(_req)
	# 发起请求返回码 .
	var _err := _req.request(url, headers, method, body)
	if _err != OK:
		if is_instance_valid(_req):
			_req.queue_free()
		return {"ok": false, "code": 0, "error": "requestStart%d" % _err}
	# 请求完成回调结果 .
	var _result: Array = await _req.request_completed
	# HTTP 响应码 .
	var _responseCode := int(_result[1])
	# 响应体字节 .
	var _responseBody: PackedByteArray = _result[3]
	if is_instance_valid(_req):
		_req.queue_free()
	if int(_result[0]) != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "code": _responseCode, "error": "transport%d" % int(_result[0])}
	if _responseCode < 200 or _responseCode >= 300:
		return {"ok": false, "code": _responseCode, "error": "http%d" % _responseCode}
	return {"ok": true, "code": _responseCode, "text": _responseBody.get_string_from_utf8()}


# 下载文件并保存到磁盘，先读到内存再写，兼容小游戏虚拟盘。
static func DownloadFile(host: Node, url: String, target: String, timeout: float = 60.0) -> Dictionary:
	if host == null or not is_instance_valid(host):
		return {"ok": false, "code": 0, "error": "noHost"}
	# HTTP 请求对象 .
	var _req := NewRequest(timeout)
	host.add_child(_req)
	# 发起请求返回码 .
	var _err := _req.request(url)
	if _err != OK:
		if is_instance_valid(_req):
			_req.queue_free()
		return {"ok": false, "code": 0, "error": "requestStart%d" % _err}
	# 请求完成回调结果 .
	var _result: Array = await _req.request_completed
	# HTTP 响应码 .
	var _responseCode := int(_result[1])
	# 响应体字节 .
	var _body: PackedByteArray = _result[3]
	if is_instance_valid(_req):
		_req.queue_free()
	if int(_result[0]) != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "code": _responseCode, "error": "transport%d" % int(_result[0])}
	if _responseCode < 200 or _responseCode >= 300:
		return {"ok": false, "code": _responseCode, "error": "http%d" % _responseCode}
	if _body.is_empty():
		return {"ok": false, "code": _responseCode, "error": "emptyBody"}
	# 目标文件所在目录 .
	var _dir := target.get_base_dir()
	if not _dir.is_empty() and not DirAccess.dir_exists_absolute(_dir):
		# 建目录返回码 .
		var _mk := DirAccess.make_dir_recursive_absolute(_dir)
		if _mk != OK:
			return {"ok": false, "code": _responseCode, "error": "mkdir%d" % _mk}
	# 目标写入文件 .
	var _out := FileAccess.open(target, FileAccess.WRITE)
	if _out == null:
		return {"ok": false, "code": _responseCode, "error": "openWrite%d" % FileAccess.get_open_error()}
	_out.store_buffer(_body)
	_out.close()
	if not FileAccess.file_exists(target):
		return {"ok": false, "code": _responseCode, "error": "missingDownloadedFile"}
	return {"ok": true, "code": _responseCode, "bytes": _body.size()}


# 新建一个配置好的请求节点 .
static func NewRequest(timeout: float) -> HTTPRequest:
	# 请求节点 .
	var _req := HTTPRequest.new()
	# 按运行环境协商 gzip , 仅抖音 Web / 预览适配层关闭 .
	_req.accept_gzip = ShouldAcceptGzip()
	_req.timeout = timeout
	return _req


# 纯函数 : 按 Web 标记 / 平台名 / tt 节点与可选配置覆盖判定是否协商 gzip .
static func ShouldAcceptGzipFor(isWeb: bool, platformName: String, hasTtNode: bool, configOverride: Variant = null) -> bool:
	if configOverride is bool:
		return bool(configOverride)
	if isWeb and (hasTtNode or platformName.strip_edges().to_lower() == "douyin"):
		return false
	return true


# 读取当前运行环境与 network.acceptGzip 配置判定是否协商 gzip .
static func ShouldAcceptGzip() -> bool:
	# 可选配置覆盖 .
	var _override: Variant = null
	# 平台名 .
	var _platformName := ""
	# 是否存在 tt 节点 .
	var _hasTtNode := false
	# 主循环场景树 .
	var _tree := Engine.get_main_loop() as SceneTree
	if _tree != null:
		if _tree.root.get_node_or_null("tt") != null:
			_hasTtNode = true
		var _kernel := _tree.root.get_node_or_null("Kernel")
		if _kernel != null:
			var _cfgDb: Variant = _kernel.get("Config")
			if _cfgDb != null and _cfgDb.has_method("Config"):
				var _network: Variant = (_cfgDb.call("Config") as Dictionary).get("network", {})
				if _network is Dictionary:
					_override = (_network as Dictionary).get("acceptGzip", null)
			var _platform: Variant = _kernel.get("Platform")
			if _platform != null and _platform.has_method("PlatformName"):
				_platformName = str(_platform.call("PlatformName"))
	return ShouldAcceptGzipFor(OS.has_feature("web"), _platformName, _hasTtNode, _override)


# 是否压缩上传请求体 : 优先 network.compressUpload , 缺省复用 gzip 协商判定 .
static func ShouldCompressUpload() -> bool:
	# 主循环场景树 .
	var _tree := Engine.get_main_loop() as SceneTree
	if _tree != null:
		var _kernel := _tree.root.get_node_or_null("Kernel")
		if _kernel != null:
			var _cfgDb: Variant = _kernel.get("Config")
			if _cfgDb != null and _cfgDb.has_method("Config"):
				var _network: Variant = (_cfgDb.call("Config") as Dictionary).get("network", {})
				if _network is Dictionary:
					var _compressOverride: Variant = (_network as Dictionary).get("compressUpload", null)
					if _compressOverride is bool:
						return bool(_compressOverride)
	return ShouldAcceptGzip()


# 纯函数 : 达到阈值且压缩更小时 gzip 压缩请求体 , 否则返回原始字节 .
static func PrepareBodyForSend(body: String, allowGzip: bool, threshold: int = GZIP_MIN_BYTES) -> Dictionary:
	# 原始 UTF-8 字节 .
	var _raw := body.to_utf8_buffer()
	if not allowGzip or _raw.size() < threshold:
		return {"compressed": false, "bytes": _raw, "rawBytes": _raw.size(), "wireBytes": _raw.size()}
	# gzip 压缩字节 .
	var _gz := _raw.compress(FileAccess.COMPRESSION_GZIP)
	if _gz.is_empty() or _gz.size() >= _raw.size():
		return {"compressed": false, "bytes": _raw, "rawBytes": _raw.size(), "wireBytes": _raw.size()}
	return {"compressed": true, "bytes": _gz, "rawBytes": _raw.size(), "wireBytes": _gz.size()}


# 判断请求头里是否已有某个字段 .
static func HasHeader(headers: PackedStringArray, name: String) -> bool:
	# 小写化的头名 .
	var _lower := name.to_lower()
	# 遍历已有请求头 .
	for _header in headers:
		if _header.to_lower().begins_with(_lower + ":"):
			return true
	return false
