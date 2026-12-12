extends RefCounted

## 跑局本地快照（B4）：整份跑局 dict 走 E 路单张加密缓存（user://world_cache/world.bin）。
## 一期全本地：不进服务器/数据库；缓存丢失 = 该局结束，账号数据不受影响。
## 负载形状（v=1）：
##   { "v":1, "map":<当前 map 含活 objects>, "hero":[x,y],
##     "fog":<base64 位图>, "fog_w":w, "fog_h":h,
##     "clock":{...}, "trees":[...], "debris":[...], "scorched":[...],
##     "craft_capabilities":[...] }
## 迷雾用位图存：65k 格约 8KB，不存 65k 个格坐标数组。

const WORLD_CACHE := preload("res://Assets/Scripts/Core/worldcache/WorldCache.gd")

## 快照负载版本：格式不兼容时调用方按"空快照"处理，重新生成。
const VERSION := 1

var cache = WORLD_CACHE.new()


## 写快照：空 dict / 超限 / IO 失败返回 false（旧快照保持不动）。
func Save(data: Dictionary) -> bool:
	return cache.Write(data)


## 是否存在可恢复的跑局快照（登录分流用：有则直接回上次场景）。
func Exists() -> bool:
	return cache.Exists()


## 读快照：不存在 / 损坏 / 版本不符一律返回 {}，不崩。
## 地图在负载里是嵌套的 "map"：缓存的 _normalize 只看顶层 tiles/counts，
## 这里按同一口径把 map.tiles / map.counts 收回 int（JSON 数字回来是浮点）。
@warning_ignore("shadowed_global_identifier")
func Load() -> Dictionary:
	var _snap: Dictionary = cache.Read()
	var _saved: Variant = _snap.get("map", null)
	if _saved is Dictionary:
		NormalizeMap(_saved)
	return _snap


## 作废快照（回营地/开新局）：返回 true = 确实删掉了一张已有的快照。
func Clear() -> bool:
	return cache.Delete()


func Has() -> bool:
	return cache.Exists()


## 探索字典 → base64 位图字符串（行优先，1 bit/格）。
## 字典键认 Vector2i 与 [x, y]；越界格跳过。没有任何有效格返回空字符串（不产全零位图）。
static func PackFog(explored: Dictionary, width: int, height: int) -> String:
	if width <= 0 or height <= 0:
		return ""
	var _bytes := PackedByteArray()
	_bytes.resize((width * height + 7) / 8)
	var _marked := 0
	for _raw in explored.keys():
		var _cell := CellOf(_raw)
		if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
			continue
		var _index := _cell.y * width + _cell.x
		_bytes[_index >> 3] = _bytes[_index >> 3] | (1 << (_index & 7))
		_marked += 1
	if _marked == 0:
		return ""
	return Marshalls.raw_to_base64(_bytes)


## base64 位图 → 探索字典（键 Vector2i，值 true）。
## 空串 / 尺寸非法 / 字节数不够（截断）都返回 {}。
static func UnpackFog(packed: String, width: int, height: int) -> Dictionary:
	var _out := {}
	if packed.is_empty() or width <= 0 or height <= 0:
		return _out
	var _bytes := Marshalls.base64_to_raw(packed)
	if _bytes.size() < (width * height + 7) / 8:
		return _out
	for _y in range(height):
		var _base := _y * width
		for _x in range(width):
			var _index := _base + _x
			if _bytes[_index >> 3] & (1 << (_index & 7)) != 0:
				_out[Vector2i(_x, _y)] = true
	return _out


static func CellOf(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value
	if value is Array and (value as Array).size() >= 2:
		var _arr: Array = value
		return Vector2i(int(_arr[0]), int(_arr[1]))
	return Vector2i(-1, -1)


## 与 world_cache._normalize 同口径：tiles 二维、counts 一维全部转 int。
static func NormalizeMap(map: Dictionary) -> void:
	var _tiles: Variant = map.get("tiles", [])
	if _tiles is Array:
		for _rowRaw in _tiles:
			if _rowRaw is Array:
				var _row: Array = _rowRaw
				for _x in range(_row.size()):
					_row[_x] = int(_row[_x])
	var _counts: Variant = map.get("counts", [])
	if _counts is Array:
		var _list: Array = _counts
		for _i in range(_list.size()):
			_list[_i] = int(_list[_i])