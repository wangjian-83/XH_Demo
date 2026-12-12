extends Node

## E 路实测：地图快照 gzip 后的真实 KB（文档`地图(实现思路)`写 1024² 预计 200~300KB，
## 那是预计值不是实测；本探针给真实数字）。
##
## 口径：
##  1) 现有 res://Assets/Resources/MapData/world.json（编辑器存盘格式，tab 缩进）→ gzip；
##  2) 同一份内容重新 JSON.stringify 紧凑 → gzip（world_cache 落盘实际用紧凑格式）；
##  3) 用产品自己的 map_gen_job 现场生成 512² / 1024²（固定 seed）→ 紧凑 JSON → gzip；
##  4) 1024² 那份走 world_cache.write 落盘，报加密文件真实字节数（含 gzip 与加密头开销）。
## 耗时只打印作参考：5 路 agent 并行跑 headless，墙钟不可信，不作验收判据。
##
## 运行：
##   C:\Godot_v4.5.2-stable_win64\Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetEWorldCacheMeasure.tscn

const CACHE := preload("res://Assets/Scripts/Core/worldcache/WorldCache.gd")
const MODEL_DEFINE := preload("res://Assets/Scripts/Core/worldcache/WorldCacheModel.gd")
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")

const WORLD_JSON := "res://Assets/Resources/MapData/world.json"
const GEN_SEED := 20261118

## 与当前模板 world.json 的 options 一致（只改尺寸；组不参与，快照体积与组数量无关）。
const BASE_OPTIONS := {
	"players": 1,
	"water": 0.27,
	"rock": 0.06,
	"forest": 0.19,
	"sea": 0.03,
	"zoneLandCells": 10000,
}

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	get_tree().create_timer(900.0).timeout.connect(func() -> void:
		print("WATCHDOG TIMEOUT")
		get_tree().quit(1))
	MeasureSavedWorld()
	MeasureGenerated(512)
	MeasureGenerated(1024)
	print("NETE_MEASURE_FAILED=%d PASSED=%d" % [fail, passCount])
	get_tree().quit(1 if fail > 0 else 0)


func MeasureSavedWorld() -> void:
	var _t0 := Time.get_ticks_msec()
	var _text := FileAccess.get_file_as_string(WORLD_JSON)
	Check(not _text.is_empty(), "现有 world.json 可读")
	if _text.is_empty():
		return
	var _bytes := _text.to_utf8_buffer()
	var _gzTab := _bytes.compress(FileAccess.COMPRESSION_GZIP)
	var _parsed: Variant = JSON.parse_string(_text)
	var _compact := ""
	if _parsed is Dictionary:
		_compact = JSON.stringify(_parsed as Dictionary)
	var _gzCompact := _compact.to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP)
	var _width := int((_parsed as Dictionary).get("width", 0)) if _parsed is Dictionary else 0
	var _height := int((_parsed as Dictionary).get("height", 0)) if _parsed is Dictionary else 0
	print("[saved world.json] %dx%d raw=%d tab_gzip=%d (%.1fKB) compact_gzip=%d (%.1fKB) elapsed=%dms" % [
		_width, _height, _bytes.size(), _gzTab.size(), _gzTab.size() / 1024.0,
		_gzCompact.size(), _gzCompact.size() / 1024.0, Time.get_ticks_msec() - _t0])
	Check(_gzCompact.size() > 0, "现有 world.json 可 gzip")


func MeasureGenerated(side: int) -> void:
	var _options: Dictionary = BASE_OPTIONS.duplicate()
	_options["width"] = side
	_options["height"] = side
	_options["seed"] = GEN_SEED
	var _t0 := Time.get_ticks_msec()
	var _job: Variant = GEN.CreateJob(_options)
	while not _job.Done:
		_job.Step()
	var _genMs := Time.get_ticks_msec() - _t0
	var _map: Dictionary = _job.Map
	Check(not _map.is_empty(), "%d² 生成成功" % side)
	if _map.is_empty():
		return
	var _t1 := Time.get_ticks_msec()
	var _compact := JSON.stringify(_map)
	var _bytes := _compact.to_utf8_buffer()
	var _gz := _bytes.compress(FileAccess.COMPRESSION_GZIP)
	var _tabBytes := JSON.stringify(_map, "\t").to_utf8_buffer()
	var _gzTab := _tabBytes.compress(FileAccess.COMPRESSION_GZIP)
	var _serMs := Time.get_ticks_msec() - _t1
	var _objects: Array = _map.get("objects", [])
	print("[gen %d²] objects=%d raw_compact=%d (%.2fMB) gzip_compact=%d (%.1fKB) gzip_tab=%d (%.1fKB) gen=%dms ser+gzip=%dms" % [
		side, _objects.size(), _bytes.size(), _bytes.size() / 1048576.0,
		_gz.size(), _gz.size() / 1024.0, _gzTab.size(), _gzTab.size() / 1024.0,
		_genMs, _serMs])
	Check(_gz.size() > 0, "%d² 快照可 gzip" % side)
	Check(_gz.size() <= MODEL_DEFINE.MAX_FILE_BYTES, "%d² gzip 体积 %d ≤ MAX_FILE_BYTES" % [side, _gz.size()])
	if side == 1024:
		var _cache: RefCounted = CACHE.new()
		_cache.Delete()
		var _wrote: bool = _cache.Write(_map)
		var _fileBytes := 0
		if _wrote:
			_fileBytes = FileAccess.get_file_as_bytes(FilePath()).size()
		Check(_wrote and _fileBytes > 0, "1024² 快照能写入 world_cache")
		print("[1024 cache file] encrypted=%d (%.1fKB)" % [_fileBytes, _fileBytes / 1024.0])
		Check(_fileBytes > 0 and _fileBytes <= MODEL_DEFINE.MAX_FILE_BYTES, "加密文件 %d ≤ MAX_FILE_BYTES" % _fileBytes)
		var _t2 := Time.get_ticks_msec()
		var _back: Dictionary = _cache.Read()
		var _readMs := Time.get_ticks_msec() - _t2
		Check(not _back.is_empty() and int(_back.get("width", 0)) == 1024, "1024² 快照能读回")
		print("[1024 cache read] elapsed=%dms（参考值，5 路并行墙钟不可信）" % _readMs)
		_cache.Delete()


func Check(condition: bool, message: String) -> void:
	if condition:
		passCount += 1
		print("PASS: ", message)
	else:
		fail += 1
		print("FAIL: ", message)


func FilePath() -> String:
	return MODEL_DEFINE.DIR_PATH.path_join(MODEL_DEFINE.FILE_NAME)