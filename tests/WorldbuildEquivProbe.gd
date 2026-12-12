extends Node

## world-build 改动的机械等价探针（只读，不改产品）：
##   1) 地面 type_map 快写：WorldLogic.RgbaWord + create_from_data 与逐格 set_pixel 逐字节一致；
##   2) 小地图底图快写：同上，覆盖 12 色表 + 超界洋红；
##   3) deep_water 分块 BFS 与整块版在真实 world.json 上集合完全一致。
## 用法：Godot --headless --path . res://tests/WorldbuildEquivProbe.tscn

const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const MAP_PATH := "res://Assets/Resources/MapData/world.json"
const SHALLOW_WATER_MAX_CELLS := 4

var passCount := 0
var fail := 0


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	CheckGroundPixels()
	CheckMinimapPixels()
	CheckDeepWater()
	print("WORLDBUILD EQUIV RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func CheckGroundPixels() -> void:
	var _colors: Array[Color] = []
	for _i in range(256):
		_colors.append(Color(float(_i) / 255.0, 0.0, 0.0, 1.0))
	ComparePixels("ground", _colors)


func CheckMinimapPixels() -> void:
	var _table: Array[Color] = [
		Color("6f9a4a"), Color("9a7a48"), Color("4a6b3a"),
		Color("3a6f9a"), Color("6e6e6e"), Color("b89a62"),
		Color("9aa4ae"), Color("8f8578"), Color("cfc8b8"), Color("7f8f9e"),
		Color("787068"), Color("b8452a"),
	]
	var _colors: Array[Color] = []
	for _i in range(256):
		_colors.append(_table[_i] if _i < _table.size() else Color.MAGENTA)
	ComparePixels("minimap", _colors)


func ComparePixels(label: String, colors: Array[Color]) -> void:
	var _reference := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var _words := PackedInt32Array()
	_words.resize(colors.size())
	for _i in range(colors.size()):
		_reference.set_pixel(_i % 16, _i / 16, colors[_i])
		_words[_i] = WORLD_LOGIC.RgbaWord(colors[_i])
	var _fast := Image.create_from_data(16, 16, false, Image.FORMAT_RGBA8, _words.to_byte_array())
	var _a = _reference.get_data()
	var _b = _fast.get_data()
	if _a == _b:
		passCount += 1
		print("  PASS %s 像素逐字节一致（%d 格）" % [label, colors.size()])
		return
	fail += 1
	print("  FAIL %s 像素不一致 ref=%d fast=%d" % [label, _a.size(), _b.size()])
	for _i in range(mini(_a.size(), _b.size())):
		if _a[_i] != _b[_i]:
			print("    first diff byte=%d ref=%d fast=%d" % [_i, _a[_i], _b[_i]])
			break


func CheckDeepWater() -> void:
	var _text := FileAccess.get_file_as_string(MAP_PATH)
	var _parser := JSON.new()
	if _parser.parse(_text) != OK or not (_parser.data is Dictionary):
		fail += 1
		print("  FAIL deep_water 读取地图失败: %s" % MAP_PATH)
		return
	var _map: Dictionary = _parser.data
	var _w := int(_map.get("width", 0))
	var _h := int(_map.get("height", 0))
	if _w <= 0 or _h <= 0:
		fail += 1
		print("  FAIL deep_water 地图尺寸无效 %dx%d" % [_w, _h])
		return
	var _old := WORLD_LOGIC.DeepWaterCells(_map, _w, _h, SHALLOW_WATER_MAX_CELLS)
	var _state := WORLD_LOGIC.DeepWaterScanBegin(_map, _w, _h, SHALLOW_WATER_MAX_CELLS)
	var _guard := 0
	while not WORLD_LOGIC.DeepWaterScanStep(_state, 2000000) and _guard < 10000:
		_guard += 1
	var _staged: Dictionary = WORLD_LOGIC.DeepWaterScanResult(_state)
	var _same := _old.size() == _staged.size()
	if _same:
		for _key in _old.keys():
			if not _staged.has(_key):
				_same = false
				break
	if _same:
		for _key in _staged.keys():
			if not _old.has(_key):
				_same = false
				break
	if _same:
		passCount += 1
		print("  PASS deep_water 分块与整块一致（%d 格，%dx%d）" % [_old.size(), _w, _h])
	else:
		fail += 1
		print("  FAIL deep_water 集合不一致 整块=%d 分块=%d" % [_old.size(), _staged.size()])
