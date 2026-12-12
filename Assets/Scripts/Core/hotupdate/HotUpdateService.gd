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


# 装配底座依赖 .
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
	var _path := "user://content/current.json"
	if not FileAccess.file_exists(_path):
		return ""
	var _text := FileAccess.get_file_as_string(_path)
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
	var _manifestUrl := str((gameConfig.get("update", {}) as Dictionary).get("manifestUrl", ""))
	var _baseUrl := platform.GetCdnBaseUrl()
	if _baseUrl.is_empty():
		_baseUrl = str(gameConfig.get("cdnBaseUrl", ""))
	if _manifestUrl.is_empty() and not _baseUrl.is_empty():
		_manifestUrl = _baseUrl.trim_suffix("/") + "/manifest.json"
	if _manifestUrl.is_empty():
		running = false
		return {"ok": false, "error": "missingManifestUrl"}
	Progress.emit(0, 1, "检查更新")
	var _response: Dictionary = await HttpUtil.RequestJson(self, _manifestUrl, HTTPClient.METHOD_GET, "", PackedStringArray(), 20.0)
	if not bool(_response.get("ok", false)):
		running = false
		return {"ok": false, "error": str(_response.get("error", "manifestFailed"))}
	var _manifest: Variant = _response.get("data", {})
	if not (_manifest is Dictionary):
		running = false
		return {"ok": false, "error": "manifestInvalid"}
	var _manifestDict := _manifest as Dictionary
	var _version := str(_manifestDict.get("version", ""))
	if _version.is_empty():
		running = false
		return {"ok": false, "error": "manifestVersionMissing"}
	if _version == CurrentVersion():
		running = false
		Progress.emit(1, 1, "内容已是最新")
		return {"ok": true, "skipped": true, "version": _version}
	var _files: Array = _manifestDict.get("files", [])
	var _installRoot := "user://content/" + _version
	if not EnsureDir(_installRoot):
		running = false
		return {"ok": false, "error": "mkdirFailed"}
	var _previousRoot := ""
	var _installedVersion := CurrentVersion()
	if not _installedVersion.is_empty() and _installedVersion != _version:
		_previousRoot = "user://content/" + _installedVersion
	var _total := _files.size()
	var _failures: Array = []
	for _i in range(_files.size()):
		var _entry: Variant = _files[_i]
		if not (_entry is Dictionary):
			continue
		var _fileInfo := _entry as Dictionary
		var _rel := str(_fileInfo.get("path", "")).trim_prefix("/")
		if _rel.is_empty() or _rel.contains(".."):
			_failures.append("invalidPath")
			continue
		var _expectedSha := str(_fileInfo.get("sha256", ""))
		var _target := _installRoot.path_join(_rel)
		if FileMatches(_target, _expectedSha):
			Progress.emit(_i + 1, _total, "已存在 " + _rel)
			continue
		if not EnsureDir(_target.get_base_dir()):
			_failures.append("mkdir:" + _rel)
			continue
		if not _previousRoot.is_empty():
			var _source := _previousRoot.path_join(_rel)
			if FileMatches(_source, _expectedSha) and CopyFile(_source, _target):
				Progress.emit(_i + 1, _total, "复用 " + _rel)
				continue
		var _fileUrl := str(_fileInfo.get("url", ""))
		if _fileUrl.is_empty():
			_fileUrl = _baseUrl.trim_suffix("/") + "/" + _rel
		Progress.emit(_i, _total, "下载 " + _rel)
		var _downloaded := await DownloadWithRetry(_fileUrl, _target, _expectedSha)
		if not bool(_downloaded.get("ok", false)):
			_failures.append(_rel + ":" + str(_downloaded.get("error", "downloadFailed")))
			break
		Progress.emit(_i + 1, _total, "完成 " + _rel)
	if not _failures.is_empty():
		running = false
		return {"ok": false, "error": _failures[0], "failures": _failures}
	var _current := {
		"version": _version,
		"installedAt": Time.get_unix_time_from_system(),
		"files": _files,
	}
	if not WriteTextAtomic("user://content/current.json", JSON.stringify(_current, "\t")):
		running = false
		return {"ok": false, "error": "manifestWriteFailed"}
	CleanupOldVersions(_version)
	assets.Refresh()
	running = false
	Progress.emit(_total, _total, "更新完成")
	return {"ok": true, "version": _version, "files": _total}


# 带重试下载单个文件 , 并校验哈希 .
func DownloadWithRetry(url: String, target: String, expectedSha256: String, attempts: int = 3) -> Dictionary:
	var _part := target + ".part"
	var _lastError := ""
	for _attempt in range(attempts):
		if FileAccess.file_exists(_part):
			DirAccess.remove_absolute(_part)
		var _result: Dictionary = await HttpUtil.DownloadFile(self, url, _part, 90.0)
		if not bool(_result.get("ok", false)):
			_lastError = str(_result.get("error", "downloadFailed"))
			continue
		if not expectedSha256.is_empty():
			var _actual := Sha256File(_part)
			if _actual.to_lower() != expectedSha256.to_lower():
				_lastError = "sha256Mismatch"
				DirAccess.remove_absolute(_part)
				continue
		if FileAccess.file_exists(target):
			DirAccess.remove_absolute(target)
		var _renamed := DirAccess.rename_absolute(_part, target)
		if _renamed != OK:
			var _data := FileAccess.get_file_as_bytes(_part)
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
	var _dir := DirAccess.open("user://content")
	if _dir == null:
		return
	for _name in _dir.get_directories():
		if str(_name) == keep:
			continue
		RemoveDirRecursive("user://content".path_join(str(_name)))


# 递归删目录 .
func RemoveDirRecursive(path: String) -> void:
	var _dir := DirAccess.open(path)
	if _dir == null:
		return
	for _name in _dir.get_files():
		_dir.remove(_name)
	for _sub in _dir.get_directories():
		RemoveDirRecursive(path.path_join(str(_sub)))
	DirAccess.remove_absolute(path)


# 文件是否存在且哈希一致 .
func FileMatches(path: String, expectedSha256: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	if expectedSha256.is_empty():
		return true
	return Sha256File(path).to_lower() == expectedSha256.to_lower()


# 复制文件 .
func CopyFile(source: String, target: String) -> bool:
	var _input := FileAccess.open(source, FileAccess.READ)
	if _input == null:
		return false
	var _data := _input.get_buffer(int(_input.get_length()))
	_input.close()
	var _out := FileAccess.open(target, FileAccess.WRITE)
	if _out == null:
		return false
	_out.store_buffer(_data)
	_out.close()
	return true


# 计算文件 sha256 .
func Sha256File(path: String) -> String:
	var _file := FileAccess.open(path, FileAccess.READ)
	if _file == null:
		return ""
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
	var _tmp := path + ".tmp"
	var _file := FileAccess.open(_tmp, FileAccess.WRITE)
	if _file == null:
		return false
	_file.store_string(text)
	_file.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	if DirAccess.rename_absolute(_tmp, path) == OK:
		return true
	var _fallback := FileAccess.open(path, FileAccess.WRITE)
	if _fallback == null:
		return false
	_fallback.store_string(text)
	_fallback.close()
	DirAccess.remove_absolute(_tmp)
	return true
