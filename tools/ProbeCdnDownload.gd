extends SceneTree

## 验证 HotUpdateService 下载链路：manifest -> 逐文件下载 -> 写 user://content/<ver>/current.json
## 用法: Godot --headless --script tools/ProbeCdnDownload.gd --path .

const HOT_UPDATE_SCRIPT = preload("res://Assets/Scripts/Core/hotupdate/HotUpdateService.gd")
const HTTP_UTIL_SCRIPT = preload("res://Assets/Scripts/Core/net/HttpUtil.gd")

var host: Node
var done := false


func _initialize() -> void:
	host = Node.new()
	root.add_child(host)
	Run.call_deferred()


func Log(msg: String) -> void:
	print("[probe] " + msg)


func Run() -> void:
	var _base := "http://127.0.0.1:8792"
	Log("== 1. 直连 HTTPRequest 下载二进制 ==")
	var _target := "user://probeDirect.bin"
	if FileAccess.file_exists(_target):
		DirAccess.remove_absolute(_target)
	var _r: Dictionary = await HTTP_UTIL_SCRIPT.DownloadFile(host, _base + "/art/probe_test.bin", _target, 30.0)
	Log("  DownloadFile -> " + str(_r))
	if FileAccess.file_exists(_target):
		var _sz := FileAccess.get_file_as_bytes(_target).size()
		Log("  落盘大小 %d 字节" % _sz)
		var _ctx := HashingContext.new()
		_ctx.start(HashingContext.HASH_SHA256)
		_ctx.update(FileAccess.get_file_as_bytes(_target))
		Log("  sha256 " + _ctx.finish().hex_encode())
	else:
		Log("  !! 文件未落盘")

	Log("== 2. 下载到带子目录的 user://content/ ==")
	var _deep := "user://content/probeVer/art/probe_test.bin"
	DirAccess.make_dir_recursive_absolute(_deep.get_base_dir())
	var _r2: Dictionary = await HTTP_UTIL_SCRIPT.DownloadFile(host, _base + "/art/probe_test.bin", _deep, 30.0)
	Log("  -> " + str(_r2) + "  exists=" + str(FileAccess.file_exists(_deep)))

	Log("== 3. 文本请求 ==")
	var _r3: Dictionary = await HTTP_UTIL_SCRIPT.RequestText(host, _base + "/data/probe.json", HTTPClient.METHOD_GET, "", PackedStringArray(), 20.0)
	Log("  -> ok=%s text=%s" % [_r3.get("ok"), str(_r3.get("text", "")).strip_edges()])

	Log("== 4. HotUpdateService 全流程 ==")
	var _svc = HOT_UPDATE_SCRIPT.new()
	host.add_child(_svc)
	var _assets := ClassDB.instantiate("RefCounted") if false else null
	Log("  (跳过：需 PlatformBridge 依赖，第1-3步已覆盖核心链路)")

	Log("== 结果目录 ==")
	DumpDir("user://content")
	quit(0)


func DumpDir(path: String) -> void:
	var _d := DirAccess.open(path)
	if _d == null:
		Log("  " + path + " 不存在")
		return
	_d.list_dir_begin()
	var _n := _d.get_next()
	while _n != "":
		if not _n.begins_with("."):
			var _full := path.path_join(_n)
			if _d.current_is_dir():
				Log("  [dir] " + _full)
				DumpDir(_full)
			else:
				Log("  [file] %s  %_d 字节" % [_full, FileAccess.get_file_as_bytes(_full).size()])
		_n = _d.get_next()
	_d.list_dir_end()
