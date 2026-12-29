# 热更新服务 , 只更新数据与图片音频 , 不下载脚本 .
class_name HotUpdateService
extends Node

# 更新进度 .
signal Progress(done: int, total: int, text: String)

# 底座引用 .
var kernel: Node
# 内容网关 .
var assets: AssetGateway
# 平台桥 .
var platform: PlatformBridge
# 游戏配置快照 .
var gameConfig: Dictionary = {}
# 是否正在更新 .
var running := false


# 保存底座相关对象。
func Setup(kernelRef: Node, assetsRef: AssetGateway, platformRef: PlatformBridge, configRef: Dictionary) -> void:
	kernel = kernelRef
	assets = assetsRef
	platform = platformRef
	gameConfig = configRef


# 配置里是否启用热更 .
func IsEnabled() -> bool:
	return bool((gameConfig.get("update", {}) as Dictionary).get("enabled", false))


# 当前已安装内容版本 .
func CurrentVersion() -> String:
	# 当前内容版本记录路径 .
	var _path := "user://content/current.json"
	if not FileAccess.file_exists(_path):
		return ""
	# 版本记录文本 .
	var _text := FileAccess.get_file_as_string(_path)
	# JSON 解析器 .
	var _parser := JSON.new()
	if _parser.parse(_text) != OK or not (_parser.data is Dictionary):
		return ""
	return str((_parser.data as Dictionary).get("version", ""))


# 检查并下载新内容 , 返回结果壳 .
func CheckAndDownload() -> Dictionary:
	if running:
		return {"ok": false, "error": "updateAlreadyRunning"}
	if not IsEnabled():
		return {"ok": true, "skipped": true, "reason": "disabled"}
	running = true
	# 远端清单地址 .
	var _manifestUrl := str((gameConfig.get("update", {}) as Dictionary).get("manifestUrl", ""))
	# 平台 CDN 基础地址 .
	var _baseUrl := platform.GetCdnBaseUrl()
	if _baseUrl.is_empty():
		_baseUrl = str(gameConfig.get("cdnBaseUrl", ""))
	if _manifestUrl.is_empty() and not _baseUrl.is_empty():
		_manifestUrl = _baseUrl.trim_suffix("/") + "/manifest.json"
	if _manifestUrl.is_empty():
		running = false
		return {"ok": false, "error": "missingManifestUrl"}
	Progress.emit(0, 1, "检查更新")
	# 清单请求响应（收紧超时至 5 秒，避免断源拖慢启动 20 秒）.
	var _response: Dictionary = await HttpUtil.RequestJson(self, _manifestUrl, HTTPClient.METHOD_GET, "", PackedStringArray(), 5.0)
	if not bool(_response.get("ok", false)):
		running = false
		return {"ok": false, "error": str(_response.get("error", "manifestFailed"))}
	# 清单数据 .
	var _manifest: Variant = _response.get("data", {})
	if not (_manifest is Dictionary):
		running = false
		return {"ok": false, "error": "manifestInvalid"}
	# 清单字典 .
	var _manifestDict := _manifest as Dictionary
	# 远端内容版本号（白名单校验防路径穿越）.
	var _version := str(_manifestDict.get("version", ""))
	if _version.is_empty():
		running = false
		return {"ok": false, "error": "manifestVersionMissing"}
	if not IsValidVersion(_version):
		running = false
		return {"ok": false, "error": "manifestVersionInvalid"}
	if _version == CurrentVersion():
		running = false
		Progress.emit(1, 1, "内容已是最新")
		return {"ok": true, "skipped": true, "version": _version}
	# 清单文件列表 .
	var _files: Array = _manifestDict.get("files", [])
	# 新版本安装目录 .
	var _installRoot := "user://content/" + _version
	if not EnsureDir(_installRoot):
		running = false
		return {"ok": false, "error": "mkdirFailed"}
	# 旧版本目录 .
	var _previousRoot := ""
	# 当前已安装版本 .
	var _installedVersion := CurrentVersion()
	if not _installedVersion.is_empty() and _installedVersion != _version:
		_previousRoot = "user://content/" + _installedVersion
	# 待下载文件数 .
	var _total := _files.size()
	# 下载失败记录 .
	var _failures: Array = []
	# 逐个下载清单文件 .
	for _i in range(_files.size()):
		# 当前文件条目 .
		var _entry: Variant = _files[_i]
		if not (_entry is Dictionary):
			continue
		# 文件条目字典 .
		var _fileInfo := _entry as Dictionary
		# 去前导斜杠的相对路径（严格禁止反斜杠、冒号、.. 与绝对路径，防 Godot path_join 覆盖根目录）.
		var _rel := str(_fileInfo.get("path", "")).strip_edges()
		if not IsSafeRelativePath(_rel):
			_failures.append("invalidPath")
			break
		_rel = _rel.trim_prefix("/")
		# 期望的 sha256 值（必填，拒绝无哈希条目）.
		var _expectedSha := str(_fileInfo.get("sha256", "")).strip_edges()
		if _expectedSha.is_empty():
			_failures.append(_rel + ":missingSha256")
			break
		# 目标文件路径 .
		var _target := _installRoot.path_join(_rel)
		if FileMatches(_target, _expectedSha):
			Progress.emit(_i + 1, _total, "已存在 " + _rel)
			continue
		if not EnsureDir(_target.get_base_dir()):
			_failures.append("mkdir:" + _rel)
			continue
		if not _previousRoot.is_empty():
			# 旧版本里的源文件路径 .
			var _source := _previousRoot.path_join(_rel)
			if FileMatches(_source, _expectedSha) and CopyFile(_source, _target):
				Progress.emit(_i + 1, _total, "复用 " + _rel)
				continue
		# 文件下载地址（须与 CDN 基址或 manifest 同主机，防越权跳转下载）.
		var _fileUrl := str(_fileInfo.get("url", ""))
		if _fileUrl.is_empty():
			_fileUrl = _baseUrl.trim_suffix("/") + "/" + _rel
		elif not IsAllowedFileUrl(_fileUrl, _baseUrl, _manifestUrl):
			_failures.append(_rel + ":untrustedHost")
			break
		Progress.emit(_i, _total, "下载 " + _rel)
		# 下载结果 .
		var _downloaded := await DownloadWithRetry(_fileUrl, _target, _expectedSha)
		if not bool(_downloaded.get("ok", false)):
			_failures.append(_rel + ":" + str(_downloaded.get("error", "downloadFailed")))
			break
		Progress.emit(_i + 1, _total, "完成 " + _rel)
	if not _failures.is_empty():
		running = false
		return {"ok": false, "error": _failures[0], "failures": _failures}
	# 新版版本记录内容 .
	var _current := {
		"version": _version,
		"installedAt": Time.get_unix_time_from_system(),
		"files": _files,
	}
	# 写入新版本记录并清理旧版本 .
	if not WriteTextAtomic("user://content/current.json", JSON.stringify(_current, "\t")):
		running = false
		return {"ok": false, "error": "manifestWriteFailed"}
	CleanupOldVersions(_version)
	# 让资源网关刷新到新版本 .
	assets.Refresh()
	running = false
	Progress.emit(_total, _total, "更新完成")
	return {"ok": true, "version": _version, "files": _total}


# 带重试下载单个文件 , 并校验哈希 .
func DownloadWithRetry(url: String, target: String, expectedSha256: String, attempts: int = 3) -> Dictionary:
	# 临时分片文件路径 .
	var _part := target + ".part"
	# 最近一次下载错误 .
	var _lastError := ""
	# 按次数重试下载 .
	for _attempt in range(attempts):
		if FileAccess.file_exists(_part):
			DirAccess.remove_absolute(_part)
		# 本次下载结果 .
		var _result: Dictionary = await HttpUtil.DownloadFile(self, url, _part, 90.0)
		if not bool(_result.get("ok", false)):
			_lastError = str(_result.get("error", "downloadFailed"))
			continue
		if not expectedSha256.is_empty():
			# 实际文件 sha256 值 .
			var _actual := Sha256File(_part)
			if _actual.to_lower() != expectedSha256.to_lower():
				_lastError = "sha256Mismatch"
				DirAccess.remove_absolute(_part)
				continue
		if FileAccess.file_exists(target):
			DirAccess.remove_absolute(target)
		# 重命名结果 .
		var _renamed := DirAccess.rename_absolute(_part, target)
		if _renamed != OK:
			# 分片文件字节 .
			var _data := FileAccess.get_file_as_bytes(_part)
			# 目标写入文件 .
			var _out := FileAccess.open(target, FileAccess.WRITE)
			if _out == null:
				_lastError = "renameFailed"
				continue
			_out.store_buffer(_data)
			_out.close()
			DirAccess.remove_absolute(_part)
		return {"ok": true, "attempts": _attempt + 1}
	return {"ok": false, "error": _lastError}


# 清掉除当前版本外的旧内容目录 .
func CleanupOldVersions(keep: String) -> void:
	# 内容目录句柄 .
	var _dir := DirAccess.open("user://content")
	if _dir == null:
		return
	# 遍历内容子目录 .
	for _name in _dir.get_directories():
		if str(_name) == keep:
			continue
		RemoveDirRecursive("user://content".path_join(str(_name)))


# 递归删目录 .
func RemoveDirRecursive(path: String) -> void:
	# 目标目录句柄 .
	var _dir := DirAccess.open(path)
	if _dir == null:
		return
	# 遍历目录文件 .
	for _name in _dir.get_files():
		_dir.remove(_name)
	# 遍历子目录 .
	for _sub in _dir.get_directories():
		RemoveDirRecursive(path.path_join(str(_sub)))
	DirAccess.remove_absolute(path)


# 文件是否存在且哈希一致（空 sha256 一律视为不匹配）.
func FileMatches(path: String, expectedSha256: String) -> bool:
	if expectedSha256.strip_edges().is_empty():
		return false
	if not FileAccess.file_exists(path):
		return false
	return Sha256File(path).to_lower() == expectedSha256.to_lower()


# 校验版本号仅含安全字符且不含 ..（防路径穿越）.
static func IsValidVersion(version: String) -> bool:
	var _clean := version.strip_edges()
	if _clean.is_empty() or _clean.length() > 64 or _clean.contains(".."):
		return false
	var _re := RegEx.new()
	if _re.compile("^[A-Za-z0-9._-]+$") != OK:
		return false
	return _re.search(_clean) != null


# 校验热更新条目相对路径（禁止反斜杠、驱动器/协议冒号、.. 及多层前导斜杠）.
static func IsSafeRelativePath(rawPath: String) -> bool:
	var _clean := rawPath.strip_edges()
	if _clean.is_empty() or _clean.contains("\\") or _clean.contains(":") or _clean.contains(".."):
		return false
	if _clean.begins_with("//"):
		return false
	var _rel := _clean.trim_prefix("/")
	if _rel.is_empty() or _rel.begins_with("/"):
		return false
	for _i in range(_rel.length()):
		if _rel.unicode_at(_i) < 32:
			return false
	return true


# 从 URL 提取小写主机名（仅允许 http/https，剥离 userinfo@ 与端口/路径）.
static func ExtractHost(rawUrl: String) -> String:
	var _s := rawUrl.strip_edges()
	var _idx := _s.find("://")
	if _idx < 0:
		return ""
	var _scheme := _s.substr(0, _idx).to_lower()
	if _scheme != "http" and _scheme != "https":
		return ""
	var _rest := _s.substr(_idx + 3)
	var _end := _rest.length()
	for _sep in ["/", "?", "#"]:
		var _p := _rest.find(_sep)
		if _p >= 0 and _p < _end:
			_end = _p
	var _authority := _rest.substr(0, _end)
	var _at := _authority.rfind("@")
	if _at >= 0:
		_authority = _authority.substr(_at + 1)
	var _colon := _authority.rfind(":")
	if _colon >= 0:
		_authority = _authority.substr(0, _colon)
	return _authority.to_lower()


# 校验条目 URL 是否与允许的 CDN / 清单基址同主机 .
static func IsAllowedFileUrl(fileUrl: String, allowedBaseUrl: String, manifestUrl: String) -> bool:
	var _fileHost := ExtractHost(fileUrl)
	if _fileHost.is_empty():
		return false
	var _baseHost := ExtractHost(allowedBaseUrl)
	if not _baseHost.is_empty() and _fileHost == _baseHost:
		return true
	var _manifestHost := ExtractHost(manifestUrl)
	if not _manifestHost.is_empty() and _fileHost == _manifestHost:
		return true
	return false


# 复制文件 .
func CopyFile(source: String, target: String) -> bool:
	# 源文件读取句柄 .
	var _input := FileAccess.open(source, FileAccess.READ)
	if _input == null:
		return false
	# 源文件字节 .
	var _data := _input.get_buffer(int(_input.get_length()))
	_input.close()
	# 目标写入文件 .
	var _out := FileAccess.open(target, FileAccess.WRITE)
	if _out == null:
		return false
	_out.store_buffer(_data)
	_out.close()
	return true


# 计算文件 sha256 .
func Sha256File(path: String) -> String:
	# 待校验文件句柄 .
	var _file := FileAccess.open(path, FileAccess.READ)
	if _file == null:
		return ""
	# 哈希计算上下文 .
	var _context := HashingContext.new()
	_context.start(HashingContext.HASH_SHA256)
	while not _file.eof_reached():
		_context.update(_file.get_buffer(65536))
	_file.close()
	return _context.finish().hex_encode()


# 确保目录存在 .
func EnsureDir(path: String) -> bool:
	if DirAccess.dir_exists_absolute(path):
		return true
	return DirAccess.make_dir_recursive_absolute(path) == OK


# 先写临时文件再替换 , 避免半截文件 .
func WriteTextAtomic(path: String, text: String) -> bool:
	# 临时写入路径 .
	var _tmp := path + ".tmp"
	# 临时文件写入句柄 .
	var _file := FileAccess.open(_tmp, FileAccess.WRITE)
	if _file == null:
		return false
	_file.store_string(text)
	_file.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	if DirAccess.rename_absolute(_tmp, path) == OK:
		return true
	# 回退写入文件 .
	var _fallback := FileAccess.open(path, FileAccess.WRITE)
	if _fallback == null:
		return false
	_fallback.store_string(text)
	_fallback.close()
	DirAccess.remove_absolute(_tmp)
	return true
