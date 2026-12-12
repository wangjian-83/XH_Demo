extends Node

## E 路探针：地图本地加密单张缓存 (world_cache.gd)。
## 断言：
##  A) 写 → 读回逐字节一致（含 tiles 读回是 int）；
##  B) 替换式：写第二张后目录里只有一张，第一张内容读不到；
##  C) 加密后文件不是明文 JSON（直接读原始文件，不含原始键名/标记）；
##  D) 损坏文件 read 兜底返回 {} 不崩；
##  E) 删除后 exists=false；
##  F) 超过 MAX_RAW_BYTES 拒写，旧图不受影响。
##
## 运行：
##   C:\Godot_v4.5.2-stable_win64\Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetEWorldCacheProbe.tscn

const CACHE := preload("res://Assets/Scripts/Core/worldcache/WorldCache.gd")
const MODEL_DEFINE := preload("res://Assets/Scripts/Core/worldcache/WorldCacheModel.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _cache: RefCounted = CACHE.new()
	# 清场：探针自己的目录，先删掉上一轮留下的缓存，断言从「没有」开始。
	_cache.Delete()

	Check(not _cache.Exists(), "初始没有缓存 exists=false")
	Check(_cache.Read().is_empty(), "没有缓存时 read 返回 {}")

	var _mapA := Map("A", 1)
	Check(_cache.Write(_mapA), "write 返回 true")
	Check(_cache.Exists(), "写入后 exists=true")
	Check(DirFileCount() == 1, "写完第一张目录里只有一张（实际 %d）" % DirFileCount())

	var _back: Dictionary = _cache.Read()
	Check(not _back.is_empty(), "read 读回非空")
	Check(Same(_mapA, _back), "写→读回逐字节一致")
	var _tiles: Variant = _back.get("tiles", [])
	Check(_tiles is Array and (_tiles as Array).size() > 0 and typeof((_tiles as Array)[0][0]) == TYPE_INT, "tiles 读回是 int（与 load_map 同口径）")
	Check(_cache.Exists(), "exists 与文件实况一致")

	var _mapB := Map("B", 2)
	Check(_cache.Replace(_mapB), "replace 返回 true")
	Check(DirFileCount() == 1, "写完第二张目录仍只有一张（实际 %d）" % DirFileCount())
	var _second: Dictionary = _cache.Read()
	Check(Same(_mapB, _second), "第二次读回 = 第二张")
	Check(not Same(_mapA, _second), "第一张内容读不到")

	# 加密：直接读原始文件，不含明文键名与标记。
	var _raw := FileAccess.get_file_as_bytes(FilePath())
	var _rawText := _raw.get_string_from_utf8()
	Check(_raw.size() > 0, "缓存文件有内容（%d 字节）" % _raw.size())
	Check(_rawText.find("tiles") < 0, "原文件不含明文键名 tiles")
	Check(_rawText.find("objects") < 0, "原文件不含明文键名 objects")
	Check(_rawText.find("XHW_SECRET_MARKER_B") < 0, "原文件不含明文标记")

	# 损坏文件兜底。
	var _brokenFile := FileAccess.open(FilePath(), FileAccess.WRITE)
	Check(_brokenFile != null, "能直接写坏文件做破坏测试")
	if _brokenFile != null:
		_brokenFile.store_buffer("not a valid cache file (E probe)".to_utf8_buffer())
		_brokenFile.close()
	var _broken: Dictionary = _cache.Read()
	Check(_broken.is_empty(), "损坏文件 read 返回 {}（不崩）")
	Check(_cache.Exists(), "损坏文件仍在 exists=true")

	Check(_cache.Delete(), "delete 有文件时返回 true")
	Check(not _cache.Exists(), "删除后 exists=false")
	Check(DirFileCount() == 0, "删除后目录空（实际 %d）" % DirFileCount())
	Check(not _cache.Delete(), "再删一次返回 false（本来没有）")

	# 超限拒写：旧图不受影响。
	Check(_cache.Write(_mapA), "超限测试前先放回一张")
	var _huge := {"pad": "x".repeat(MODEL_DEFINE.MAX_RAW_BYTES + 1)}
	Check(not _cache.Write(_huge), "超过 MAX_RAW_BYTES 拒写返回 false")
	Check(Same(_mapA, _cache.Read()), "拒写后旧图还在")
	Check(DirFileCount() == 1, "拒写后目录仍只有一张（实际 %d）" % DirFileCount())
	Check(not _cache.Write({}), "空图拒写返回 false")
	Check(Same(_mapA, _cache.Read()), "空图拒写后旧图还在")

	_cache.Delete()
	print("NETE_WORLD_CACHE_FAILED=%d PASSED=%d" % [fail, passCount])
	get_tree().quit(1 if fail > 0 else 0)


func Check(condition: bool, message: String) -> void:
	if condition:
		passCount += 1
		print("PASS: ", message)
	else:
		fail += 1
		print("FAIL: ", message)


## 「逐字节一致」的口径：Godot JSON 解析把所有数字读成 float（"1"→1.0），
## 所以两边都先过一遍 JSON 往返，再由探针独立复刻 world_cache.read 的
## tiles/counts → int 归一化，最后比序列化字节。
func Same(a: Dictionary, b: Dictionary) -> bool:
	return Canon(a) == Canon(b)


func Canon(map: Dictionary) -> String:
	var _parsed: Variant = JSON.parse_string(JSON.stringify(map))
	if not (_parsed is Dictionary):
		return ""
	var _copy: Dictionary = (_parsed as Dictionary).duplicate(true)
	for _key in ["tiles", "counts"]:
		var _value: Variant = _copy.get(_key, [])
		if _value is Array:
			for _i in range((_value as Array).size()):
				var _item: Variant = (_value as Array)[_i]
				if _item is Array:
					var _row: Array = _item
					for _x in range(_row.size()):
						_row[_x] = int(_row[_x])
				else:
					(_value as Array)[_i] = int(_item)
	return JSON.stringify(_copy)


func DirFileCount() -> int:
	var _dir := DirAccess.open(MODEL_DEFINE.DIR_PATH)
	if _dir == null:
		return 0
	var _count := 0
	for _fileName in _dir.get_files():
		if not str(_fileName).is_empty():
			_count += 1
	return _count


func FilePath() -> String:
	return MODEL_DEFINE.DIR_PATH.path_join(MODEL_DEFINE.FILE_NAME)


func Map(tag: String, n: int) -> Dictionary:
	var _tiles: Array = []
	for _y in range(8):
		var _row: Array = []
		for _x in range(8):
			_row.append((_x + _y + n) % 10)
		_tiles.append(_row)
	return {
		"version": 1,
		"id": "probe_" + tag,
		"name": "探针地图 " + tag,
		"seed": n,
		"width": 8,
		"height": 8,
		"players": 1,
		"zones": [{"id": 0, "x": 1, "y": 1}],
		"tiles": _tiles,
		"objects": [{"type": "tree", "x": 2, "y": 3, "variant": "treePine"}],
		"starts": [{"owner": 1, "town": "townA", "x": 4, "y": 4}],
		"counts": [1, 2, 3, 4, 5, 6, 7, 8, 9, 0],
		"options": {"water": 0.25, "rock": 0.06, "forest": 0.19, "sea": 0.03, "zoneLandCells": 10000},
		"marker": "XHW_SECRET_MARKER_" + tag,
	}