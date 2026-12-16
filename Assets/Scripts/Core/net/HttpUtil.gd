# HTTP 小工具 , 统一带超时与失败壳 .
class_name HttpUtil
extends RefCounted


# 请求并解析 JSON .
static func RequestJson(host: Node, url: String, method: int = HTTPClient.METHOD_GET, body: String = "", headers: PackedStringArray = PackedStringArray(), timeout: float = 15.0) -> Dictionary:
	# HTTP 请求对象 .
	var _req := NewRequest(timeout)
	if body != "" and not HasHeader(headers, "Content-Type"):
		headers.append("Content-Type: application/json")
	host.add_child(_req)
	# 发起请求返回码 .
	var _err := _req.request(url, headers, method, body)
	if _err != OK:
		_req.queue_free()
		return {"ok": false, "code": 0, "error": "requestStart%d" % _err}
	# 请求完成回调结果 .
	var _result: Array = await _req.request_completed
	# HTTP 响应码 .
	var _responseCode := int(_result[1])
	# 响应体字节 .
	var _responseBody: PackedByteArray = _result[3]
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
	# HTTP 请求对象 .
	var _req := NewRequest(timeout)
	host.add_child(_req)
	# 发起请求返回码 .
	var _err := _req.request(url, headers, method, body)
	if _err != OK:
		_req.queue_free()
		return {"ok": false, "code": 0, "error": "requestStart%d" % _err}
	# 请求完成回调结果 .
	var _result: Array = await _req.request_completed
	# HTTP 响应码 .
	var _responseCode := int(_result[1])
	# 响应体字节 .
	var _responseBody: PackedByteArray = _result[3]
	_req.queue_free()
	if int(_result[0]) != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "code": _responseCode, "error": "transport%d" % int(_result[0])}
	if _responseCode < 200 or _responseCode >= 300:
		return {"ok": false, "code": _responseCode, "error": "http%d" % _responseCode}
	return {"ok": true, "code": _responseCode, "text": _responseBody.get_string_from_utf8()}


# 下载文件并保存到磁盘，先读到内存再写，兼容小游戏虚拟盘。
static func DownloadFile(host: Node, url: String, target: String, timeout: float = 60.0) -> Dictionary:
	# HTTP 请求对象 .
	var _req := NewRequest(timeout)
	host.add_child(_req)
	# 发起请求返回码 .
	var _err := _req.request(url)
	if _err != OK:
		_req.queue_free()
		return {"ok": false, "code": 0, "error": "requestStart%d" % _err}
	# 请求完成回调结果 .
	var _result: Array = await _req.request_completed
	# HTTP 响应码 .
	var _responseCode := int(_result[1])
	# 响应体字节 .
	var _body: PackedByteArray = _result[3]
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
	# 抖音预览适配层无 Content-Encoding 时也会尝试解压 , 显式关掉 gzip 协商 .
	_req.accept_gzip = false
	_req.timeout = timeout
	return _req


# 判断请求头里是否已有某个字段 .
static func HasHeader(headers: PackedStringArray, name: String) -> bool:
	# 小写化的头名 .
	var _lower := name.to_lower()
	# 遍历已有请求头 .
	for _header in headers:
		if _header.to_lower().begins_with(_lower + ":"):
			return true
	return false
