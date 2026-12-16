extends RefCounted
class_name ExportHelper

# 压缩策略枚举 .
enum BrotliPolicy {
	AUTO=0,
	FAST=1,
	SIZE=2
}
# 压缩策略枚举在编辑器下拉框中的显示文本
const BROTLI_POLICY_HIT_STRING:  = "Auto,Fast,Size"
# 保存主包并处理 bin 与 brotli 压缩 返回导出结果
static func ExportPack(platform: EditorExportPlatform, preset: EditorExportPreset, debug: bool, exportPckPath: String, brotliOn: bool, brotliPolicy: BrotliPolicy, report: ExportReport = null) -> Error:
	# 调用引擎导出平台保存 pck 主包
	var _res = platform.save_pack(preset, debug, exportPckPath);
	if _res.result != Error.OK:
		return _res.result
	# 遍历需要一起打包的动态库文件并打印信息
	for _so in _res.so_files:
		print("so_files: " + _so.path + " [" + str(_so.tags) + "] " + _so.target_folder)

	# 取主包文件名 目前仅用于调试定位
	var _fileName = exportPckPath.get_file()
	
	# 读取刚生成的 pck 文件全部字节
	var _packBytes = FileAccess.get_file_as_bytes(exportPckPath)
	# 构造同名 bin 输出路径 抖音小游戏使用 bin 后缀
	var _exportBinPath = exportPckPath.substr(0, exportPckPath.length() - 4) + ".bin"
	# 打开 bin 文件写入句柄
	var _fileAccessPackBin = FileAccess.open(_exportBinPath, FileAccess.WRITE)
	_fileAccessPackBin.store_buffer(_packBytes)
	_fileAccessPackBin.close()
	if report != null:
		report.packFile = _exportBinPath
	
	# 构造 brotli 压缩输出路径
	var _exportBrPath = exportPckPath.substr(0, exportPckPath.length() - 4) + ".br"
	if brotliOn:
		if brotliPolicy == BrotliPolicy.AUTO:
			brotliPolicy = BrotliPolicy.FAST if debug else BrotliPolicy.SIZE
		
		Brotli.compress_file(_exportBinPath, _exportBrPath, 5 if brotliPolicy == BrotliPolicy.FAST else 9)
		DirAccess.remove_absolute(_exportBinPath)
		if report != null:
			report.packFile = _exportBrPath
	else:
		if FileAccess.file_exists(_exportBrPath):
			DirAccess.remove_absolute(_exportBrPath)
	return Error.OK
	
	



# 通过 HTTPS 下载文本文件并保存到指定路径
static func DownloadFileText(url: String, saveFilePath: String) -> Error:
	# 解析下载地址得到 host 与 path
	var _parsed = ParseUrl(url)
	# 接收响应数据的字节缓冲
	var _recv = PackedByteArray()
	# 同步发起 TLS GET 请求
	var _err = TlsGetSync(_parsed.host, _parsed.path, {}, _recv)
	if _err != OK:
		printerr(GetHttpError())
		return _err
	# 把响应字节按 UTF8 解码成文本
	var _text = _recv.get_string_from_utf8()
	if _text.length() == 0:
		return Error.FAILED
	# 打开目标文件准备写入文本
	var _fa = FileAccess.open(saveFilePath, FileAccess.WRITE)
	_fa.store_string(_text)
	_fa.close()
	return Error.OK

# 通过 HTTPS 下载二进制文件并保存到指定路径
static func DownloadFile(url: String, saveFilePath: String) -> Error:
	# 解析下载地址得到 host 与 path
	var _parsed = ParseUrl(url)
	# 接收响应数据的字节缓冲
	var _recv := PackedByteArray()
	# 同步发起 TLS GET 请求
	var _err = TlsGetSync(_parsed.host, _parsed.path, {}, _recv)
	if _err != OK:
		printerr(GetHttpError())
		return _err
	if _recv.size() == 0:
		return Error.FAILED
	# 打开目标文件准备写入二进制数据
	var _fa = FileAccess.open(saveFilePath, FileAccess.WRITE)
	_fa.store_buffer(_recv)
	_fa.close()
	return Error.OK


# 最近一次 HTTP 请求失败的原因描述
static var httpError: String;

# 返回最近一次 HTTP 请求的错误信息
static func GetHttpError()-> String:
	return httpError;

# 同步发起 HTTPS GET 请求 把响应体写入 recv
static func TlsGetSync(host: String, path: String, query: Dictionary, recv: PackedByteArray) -> Error:
	httpError = ""
	# 创建 HTTP 客户端实例
	var _http = HTTPClient.new()
	# 连接目标主机的 443 端口并启用 TLS
	var _err = _http.connect_to_host(host, 443, TLSOptions.client())
	if _err != OK:
		httpError = "connect_to_host failed"
		return _err
	
	# 记录请求起始时间 用于后续 3 秒超时判断
	var _start = Time.get_ticks_msec()
	# 轮询直到域名解析并建立连接
	while Time.get_ticks_msec() - _start < 3000 && _http.get_status() == HTTPClient.STATUS_CONNECTING or _http.get_status() == HTTPClient.STATUS_RESOLVING:
		_http.poll()
		OS.delay_msec(10)
	if _http.get_status() != HTTPClient.STATUS_CONNECTED:
		httpError = "http status error: " + str(_http.get_status())
		return Error.FAILED

	if query.size() > 0:
		path = "%s?%s" % [path, _http.query_string_from_dict(query)]
	_err = _http.request(HTTPClient.METHOD_GET, path, []) # Request a page from the site (this one was chunked..)
	if _err != OK:
		httpError = "http request failed"
		return _err;

	while Time.get_ticks_msec() - _start < 3000 && _http.get_status() == HTTPClient.STATUS_REQUESTING:
		# Keep polling for as long as the request is being processed.
		_http.poll()
		OS.delay_msec(10)
	if _http.get_status() == HTTPClient.STATUS_REQUESTING:
		httpError = "http request timeout"
		return Error.ERR_TIMEOUT;
		
	assert(_http.has_response())

	# 累积响应体的字节数组
	var _rb = PackedByteArray()
	if _http.has_response():
		 # 用于累积响应体数据的字节数组
		while Time.get_ticks_msec() - _start < 3000 && _http.get_status() == HTTPClient.STATUS_BODY:
			# 只要还有响应体数据就持续读取
			_http.poll()
			# 读取一个响应数据块
			var _chunk = _http.read_response_body_chunk()
			if _chunk.size() == 0:
				OS.delay_msec(10)
			else:
				_rb = _rb + _chunk # Append to read buffer.
		if _http.get_status() == HTTPClient.STATUS_BODY:
			httpError = "http response timeout"
			return Error.ERR_TIMEOUT;

	_http.close()
	recv.clear()
	recv.append_array(_rb)
	return OK
	
# 解析 URL 字符串 拆出协议 主机 端口 路径 查询串和片段
static func ParseUrl(url: String) -> Dictionary:
	# 初始化解析结果字典
	var _result := {
		"scheme": "",
		"host": "",
		"port": -1,
		"path": "",
		"query": "",
		"fragment": ""
	}

	# 去掉首尾空白后作为待解析文本
	var _work := url.strip_edges()

	# 1) scheme 协议部分
	var _schemeSplit := _work.split("://", false, 1)
	if _schemeSplit.size() == 2:
		_result.scheme = _schemeSplit[0]
		_work = _schemeSplit[1]
	else:
		_work = _schemeSplit[0]  # no scheme

	# 2) fragment 片段 井号后的内容
	var _fragIdx := _work.find("#")
	if _fragIdx != -1:
		_result.fragment = _work.substr(_fragIdx + 1)
		_work = _work.substr(0, _fragIdx)

	# 3) query 查询串 问号后的内容
	var _queryIdx := _work.find("?")
	if _queryIdx != -1:
		_result.query = _work.substr(_queryIdx + 1)
		_work = _work.substr(0, _queryIdx)

	# 4) host 加可选端口与路径
	# 查找第一个斜杠 作为路径起点
	var _slashIdx := _work.find("/")
	# 主机与端口部分的临时变量
	var _hostPort := ""
	if _slashIdx != -1:
		_hostPort = _work.substr(0, _slashIdx)
		_result.path = _work.substr(_slashIdx)  # keep leading "/"
	else:
		_hostPort = _work
		_result.path = "/"

	# 5) host 与 port 端口
	var _colonIdx := _hostPort.find(":")
	if _colonIdx != -1:
		_result.host = _hostPort.substr(0, _colonIdx)
		# 截取冒号后的端口号文本
		var _portStr := _hostPort.substr(_colonIdx + 1)
		_result.port = int(_portStr)
	else:
		_result.host = _hostPort
		_result.port = -1  # unspecified

	return _result
