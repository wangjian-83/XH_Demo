extends RefCounted
class_name ExportHelper

enum BrotliPolicy {
	AUTO=0,
	FAST=1,
	SIZE=2
}
const BROTLI_POLICY_HIT_STRING:  = "Auto,Fast,Size"
static func ExportPack(platform: EditorExportPlatform, preset: EditorExportPreset, debug: bool, exportPckPath: String, brotliOn: bool, brotliPolicy: BrotliPolicy, report: ExportReport = null) -> Error:
	var _res = platform.save_pack(preset, debug, exportPckPath);
	if _res.result != Error.OK:
		return _res.result
	for _so in _res.so_files:
		print("so_files: " + _so.path + " [" + str(_so.tags) + "] " + _so.target_folder)

	var _fileName = exportPckPath.get_file()
	
	var _packBytes = FileAccess.get_file_as_bytes(exportPckPath)
	var _exportBinPath = exportPckPath.substr(0, exportPckPath.length() - 4) + ".bin"
	var _fileAccessPackBin = FileAccess.open(_exportBinPath, FileAccess.WRITE)
	_fileAccessPackBin.store_buffer(_packBytes)
	_fileAccessPackBin.close()
	if report != null:
		report.packFile = _exportBinPath
	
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
	
	



static func DownloadFileText(url: String, saveFilePath: String) -> Error:
	var _parsed = ParseUrl(url)
	var _recv = PackedByteArray()
	var _err = TlsGetSync(_parsed.host, _parsed.path, {}, _recv)
	if _err != OK:
		printerr(GetHttpError())
		return _err
	var _text = _recv.get_string_from_utf8()
	if _text.length() == 0:
		return Error.FAILED
	var _fa = FileAccess.open(saveFilePath, FileAccess.WRITE)
	_fa.store_string(_text)
	_fa.close()
	return Error.OK

static func DownloadFile(url: String, saveFilePath: String) -> Error:
	var _parsed = ParseUrl(url)
	var _recv := PackedByteArray()
	var _err = TlsGetSync(_parsed.host, _parsed.path, {}, _recv)
	if _err != OK:
		printerr(GetHttpError())
		return _err
	if _recv.size() == 0:
		return Error.FAILED
	var _fa = FileAccess.open(saveFilePath, FileAccess.WRITE)
	_fa.store_buffer(_recv)
	_fa.close()
	return Error.OK


static var httpError: String;

static func GetHttpError()-> String:
	return httpError;

static func TlsGetSync(host: String, path: String, query: Dictionary, recv: PackedByteArray) -> Error:
	httpError = ""
	var _http = HTTPClient.new()
	var _err = _http.connect_to_host(host, 443, TLSOptions.client())
	if _err != OK:
		httpError = "connect_to_host failed"
		return _err
	
	var _start = Time.get_ticks_msec()
	# Wait until resolved and connected.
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

	var _rb = PackedByteArray()
	if _http.has_response():
		 # Array that will hold the data.
		while Time.get_ticks_msec() - _start < 3000 && _http.get_status() == HTTPClient.STATUS_BODY:
			# While there is body left to be read
			_http.poll()
			# Get a _chunk.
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
	
static func ParseUrl(url: String) -> Dictionary:
	var _result := {
		"scheme": "",
		"host": "",
		"port": -1,
		"path": "",
		"query": "",
		"fragment": ""
	}

	var _work := url.strip_edges()

	# 1) scheme
	var _schemeSplit := _work.split("://", false, 1)
	if _schemeSplit.size() == 2:
		_result.scheme = _schemeSplit[0]
		_work = _schemeSplit[1]
	else:
		_work = _schemeSplit[0]  # no scheme

	# 2) fragment (#xxx)
	var _fragIdx := _work.find("#")
	if _fragIdx != -1:
		_result.fragment = _work.substr(_fragIdx + 1)
		_work = _work.substr(0, _fragIdx)

	# 3) query (?xxx)
	var _queryIdx := _work.find("?")
	if _queryIdx != -1:
		_result.query = _work.substr(_queryIdx + 1)
		_work = _work.substr(0, _queryIdx)

	# 4) host + optional port + path
	# find first slash (path start)
	var _slashIdx := _work.find("/")
	var _hostPort := ""
	if _slashIdx != -1:
		_hostPort = _work.substr(0, _slashIdx)
		_result.path = _work.substr(_slashIdx)  # keep leading "/"
	else:
		_hostPort = _work
		_result.path = "/"

	# 5) host:port
	var _colonIdx := _hostPort.find(":")
	if _colonIdx != -1:
		_result.host = _hostPort.substr(0, _colonIdx)
		var _portStr := _hostPort.substr(_colonIdx + 1)
		_result.port = int(_portStr)
	else:
		_result.host = _hostPort
		_result.port = -1  # unspecified

	return _result
