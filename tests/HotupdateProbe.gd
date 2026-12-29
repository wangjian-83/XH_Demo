extends Node

## 热更端到端回归（headless）：
##   Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/HotupdateProbe.tscn
## 探针自起本地源（node Temp/hotupdate_src/serve.mjs <端口> <根目录>），不读产品 game.json。
## 场景：首次安装 / 版本相等跳过 / 断点续传（缺文件只补缺）/ 跨版本复用 / 旧版回收 / 坏 sha 拒绝。
## 期望不跳过的文件在清单里填死端口 URL：一旦被重新下载就会失败，用来证明它确实被本地复用。

const PORT := 8793
const DEAD := "http://127.0.0.1:9793/"
const SRC := "user://hotupdateProbeSrc"
const BAK := "user://hotupdateProbeBak"
const SERVER := "res://Temp/hotupdate_src/serve.mjs"
const R1 := "probe-r1"
const R2 := "probe-r2"
const R3 := "probe-r3"
const BAD := "probe-bad"

var passCount := 0
var fail := 0
var serverPid := -1
var hadCurrent := false
var currentBackup := ""
var moved: Array = []


func _ready() -> void:
	await Run()
	print("[hotupdate] SUMMARY PASS=%d FAIL=%d" % [passCount, fail])
	Cleanup()
	get_tree().quit(1 if fail > 0 else 0)


func Check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		passCount += 1
		print("[hotupdate] PASS " + name)
	else:
		fail += 1
		print("[hotupdate] FAIL " + name + ("" if detail.is_empty() else " :: " + detail))


func Run() -> void:
	Check("servePresent", FileAccess.file_exists(SERVER))
	AssetGateway.AllowRemoteInEditorForTest = true
	IsolateExisting()
	BackupCurrent()
	WriteSourceFiles()
	WriteManifest(R1, [{"path": "data/probe_a.json"}])
	StartServer()
	Check("serverReady", await WaitServer())
	var _probeFile: Dictionary = await HttpUtil.RequestText(self, "http://127.0.0.1:%d/data/probe_a.json" % PORT, HTTPClient.METHOD_GET, "", PackedStringArray(), 2.0)
	Check("serverServesFile", bool(_probeFile.get("ok", false)), str(_probeFile))

	var _gameConfig := {
		"update": {"enabled": true, "required": false, "manifestUrl": "http://127.0.0.1:%d/manifest.json" % PORT},
		"cdnBaseUrl": "http://127.0.0.1:%d" % PORT,
	}
	var _gateway := AssetGateway.new()
	_gateway.Setup(Kernel.Platform, _gameConfig)
	var _svc := HotUpdateService.new()
	add_child(_svc)
	_svc.Setup(null, _gateway, Kernel.Platform, _gameConfig)
	Check("serviceEnabled", _svc.IsEnabled())

	var _r1: Dictionary = await _svc.CheckAndDownload()
	Check("v1Ok", bool(_r1.get("ok", false)), str(_r1))
	Check("v1Version", str(_r1.get("version", "")) == R1, str(_r1))
	Check("v1File", FileAccess.file_exists("user://content/%s/data/probe_a.json" % R1))
	Check("v1Marker", MarkerVersion() == R1, MarkerVersion())

	var _r2: Dictionary = await _svc.CheckAndDownload()
	Check("sameVersionSkipped", bool(_r2.get("ok", false)) and bool(_r2.get("skipped", false)) and str(_r2.get("version", "")) == R1, str(_r2))

	# 断点续传：v2 = a(占位，死 URL) + b + c；预置 a 模拟上次装到一半
	CopyFile("user://content/%s/data/probe_a.json" % R1, "user://content/%s/data/probe_a.json" % R2)
	var _aPath := "user://content/%s/data/probe_a.json" % R2
	var _aMtime := FileAccess.get_modified_time(_aPath)
	await get_tree().create_timer(1.2).timeout
	WriteManifest(R2, [
		{"path": "data/probe_a.json", "url": DEAD + "data/probe_a.json"},
		{"path": "data/probe_b.json"},
		{"path": "data/probe_c.json"},
	])
	var _r3: Dictionary = await _svc.CheckAndDownload()
	Check("resumeOk", bool(_r3.get("ok", false)), str(_r3))
	Check("resumeFiles", int(_r3.get("files", -1)) == 3, str(_r3))
	Check("resumeB", FileAccess.file_exists("user://content/%s/data/probe_b.json" % R2))
	Check("resumeC", FileAccess.file_exists("user://content/%s/data/probe_c.json" % R2))
	Check("resumeAUntouched", FileAccess.get_modified_time(_aPath) == _aMtime, "%d -> %d" % [_aMtime, FileAccess.get_modified_time(_aPath)])
	Check("resumeMarker", MarkerVersion() == R2, MarkerVersion())
	Check("gcV1Removed", not DirAccess.dir_exists_absolute("user://content/" + R1))

	# 跨版本复用：v3 = a/b(死 URL，只能复用 v2 本地文件) + d(新文件)
	WriteManifest(R3, [
		{"path": "data/probe_a.json", "url": DEAD + "data/probe_a.json"},
		{"path": "data/probe_b.json", "url": DEAD + "data/probe_b.json"},
		{"path": "data/probe_d.json"},
	])
	var _r4: Dictionary = await _svc.CheckAndDownload()
	Check("reuseOk", bool(_r4.get("ok", false)), str(_r4))
	Check("reuseDownloadedD", FileAccess.file_exists("user://content/%s/data/probe_d.json" % R3))
	Check("reuseAContent", FileAccess.get_file_as_string("user://content/%s/data/probe_a.json" % R3).contains("probe-a"))
	Check("reuseMarker", MarkerVersion() == R3, MarkerVersion())
	Check("gcV2Removed", not DirAccess.dir_exists_absolute("user://content/" + R2))
	_gateway.Refresh()
	Check("gatewayVersion", _gateway.RemoteVersion() == R3, _gateway.RemoteVersion())

	# 坏 sha：版本不同但文件校验不过 → 失败，不写标记
	WriteManifest(BAD, [{"path": "data/probe_a.json", "sha256": "0".repeat(64)}])
	var _r5: Dictionary = await _svc.CheckAndDownload()
	Check("badShaRejected", not bool(_r5.get("ok", false)) and str(_r5.get("error", "")).contains("sha256Mismatch"), str(_r5))
	Check("badNotInstalled", not FileAccess.file_exists("user://content/%s/data/probe_a.json" % BAD))
	Check("badMarkerUntouched", MarkerVersion() == R3, MarkerVersion())

	# 安全护栏：路径穿越版本号 / 缺失 sha256 / 越权第三方 host
	Check("rejectTraversalVersion", not HotUpdateService.IsValidVersion("../evil"))
	Check("allowNormalVersion", HotUpdateService.IsValidVersion("1.2.3-rc1"))
	Check("rejectEmptyShaMatch", not _svc.FileMatches("user://content/%s/data/probe_a.json" % R3, ""))
	Check("rejectUntrustedHost", not HotUpdateService.IsAllowedFileUrl("https://evil.example.net/a.json", "http://127.0.0.1:%d" % PORT, ""))
	Check("allowSameHost", HotUpdateService.IsAllowedFileUrl("http://127.0.0.1:%d/a.json" % PORT, "http://127.0.0.1:%d" % PORT, ""))


func MarkerVersion() -> String:
	if not FileAccess.file_exists("user://content/current.json"):
		return ""
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://content/current.json"))
	if not (_parsed is Dictionary):
		return ""
	return str((_parsed as Dictionary).get("version", ""))


func WriteSourceFiles() -> void:
	DirAccess.make_dir_recursive_absolute(SRC.path_join("data"))
	for _name in ["probe_a", "probe_b", "probe_c", "probe_d"]:
		var _out := FileAccess.open(SRC.path_join("data/%s.json" % _name), FileAccess.WRITE)
		if _out != null:
			_out.store_string('{"marker":"%s"}' % _name.replace("_", "-"))
			_out.close()


func WriteManifest(version: String, entries: Array) -> void:
	var _files: Array = []
	for _raw in entries:
		var _entry := _raw as Dictionary
		var _rel := str(_entry.get("path", ""))
		var _buf := FileAccess.get_file_as_bytes(SRC.path_join(_rel))
		var _sha := str(_entry.get("sha256", ""))
		if _sha.is_empty():
			var _ctx := HashingContext.new()
			_ctx.start(HashingContext.HASH_SHA256)
			_ctx.update(_buf)
			_sha = _ctx.finish().hex_encode()
		var _item := {"path": _rel, "size": _buf.size(), "sha256": _sha}
		_item["url"] = str(_entry.get("url", "http://127.0.0.1:%d/%s" % [PORT, _rel]))
		_files.append(_item)
	var _out := FileAccess.open(SRC.path_join("manifest.json"), FileAccess.WRITE)
	if _out != null:
		_out.store_string(JSON.stringify({"version": version, "files": _files}, "\t"))
		_out.close()


func StartServer() -> void:
	serverPid = OS.create_process("node", [
		ProjectSettings.globalize_path(SERVER),
		str(PORT),
		ProjectSettings.globalize_path(SRC),
	])


func WaitServer() -> bool:
	for _i in range(50):
		var _r: Dictionary = await HttpUtil.RequestText(self, "http://127.0.0.1:%d/manifest.json" % PORT, HTTPClient.METHOD_GET, "", PackedStringArray(), 2.0)
		if bool(_r.get("ok", false)):
			return true
		await get_tree().create_timer(0.1).timeout
	return false


func CopyFile(source: String, target: String) -> void:
	DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	var _data := FileAccess.get_file_as_bytes(source)
	var _out := FileAccess.open(target, FileAccess.WRITE)
	if _out != null:
		_out.store_buffer(_data)
		_out.close()


func IsolateExisting() -> void:
	RemoveTree(BAK)
	DirAccess.make_dir_recursive_absolute(BAK)
	var _dir := DirAccess.open("user://content")
	if _dir == null:
		return
	for _name in _dir.get_directories():
		var _folder := str(_name)
		if DirAccess.rename_absolute("user://content".path_join(_folder), BAK.path_join(_folder)) == OK:
			moved.append(_folder)


func RestoreExisting() -> void:
	for _folder in moved:
		DirAccess.rename_absolute(BAK.path_join(str(_folder)), "user://content".path_join(str(_folder)))
	moved.clear()
	RemoveTree(BAK)


func BackupCurrent() -> void:
	hadCurrent = FileAccess.file_exists("user://content/current.json")
	if hadCurrent:
		currentBackup = FileAccess.get_file_as_string("user://content/current.json")


func Cleanup() -> void:
	if serverPid > 0:
		OS.kill(serverPid)
	for _version in [R1, R2, R3, BAD]:
		RemoveTree("user://content/" + str(_version))
	if hadCurrent:
		var _out := FileAccess.open("user://content/current.json", FileAccess.WRITE)
		if _out != null:
			_out.store_string(currentBackup)
			_out.close()
	elif FileAccess.file_exists("user://content/current.json"):
		DirAccess.remove_absolute("user://content/current.json")
	RestoreExisting()
	RemoveTree(SRC)
	AssetGateway.AllowRemoteInEditorForTest = false


func RemoveTree(dirPath: String) -> void:
	var _dir := DirAccess.open(dirPath)
	if _dir == null:
		return
	_dir.list_dir_begin()
	var _name := _dir.get_next()
	while _name != "":
		if _name != "." and _name != "..":
			var _child := dirPath.path_join(_name)
			if _dir.current_is_dir():
				RemoveTree(_child)
			else:
				DirAccess.remove_absolute(_child)
		_name = _dir.get_next()
	_dir.list_dir_end()
	DirAccess.remove_absolute(dirPath)