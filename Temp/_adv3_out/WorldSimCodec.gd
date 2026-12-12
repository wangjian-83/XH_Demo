class_name WorldSimCodec
extends RefCounted

## WorldSim 线格式编解码（E2-S1）：Vector2i ↔ [x,y]、格键字典 ↔ "x,y"、
## 迷雾位图 ↔ base64、RNG state 整数；to_wire / from_wire 递归处理嵌套结构。
## 协议约定：线上格值一律 [x, y] 数组，格键一律 "x,y" 字符串；
## 因而 from_wire 会把“恰好两个整数的数组”还原成 Vector2i（本协议内这类数组只表示格）。
## 纯静态函数，无模块引用、无场景依赖（scene-free）。

## 非法格的统一哨兵（解析失败时返回；正常地图不含负格）。
const INVALID_CELL := Vector2i(-1, -1)


## ---- 单格 ----

static func CellToWire(cell: Vector2i) -> Array:
	return [cell.x, cell.y]


## 认三种来源：Vector2i、[x,y] 数组、"x,y" 格键；解析失败返回 INVALID_CELL。
static func CellFromWire(value: Variant) -> Vector2i:
	match typeof(value):
		TYPE_VECTOR2I:
			var _asVector: Vector2i = value
			return _asVector
		TYPE_ARRAY:
			var _arr: Array = value
			if _arr.size() >= 2 and IsNumber(_arr[0]) and IsNumber(_arr[1]):
				return Vector2i(int(_arr[0]), int(_arr[1]))
		TYPE_DICTIONARY:
			var _dict: Dictionary = value
			if IsNumber(_dict.get("x", null)) and IsNumber(_dict.get("y", null)):
				return Vector2i(int(_dict.get("x", 0)), int(_dict.get("y", 0)))
		TYPE_STRING:
			return KeyToCell(str(value))
	return INVALID_CELL


static func CellToKey(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]


## "x,y" → Vector2i；非两段整数返回 INVALID_CELL（负数合法）。
static func KeyToCell(key: String) -> Vector2i:
	var _parts := key.split(",", false)
	if _parts.size() != 2:
		return INVALID_CELL
	if not _parts[0].is_valid_int() or not _parts[1].is_valid_int():
		return INVALID_CELL
	return Vector2i(int(_parts[0]), int(_parts[1]))


## ---- 格键字典 ----

static func CellsToWire(cells: Dictionary) -> Dictionary:
	var _out := {}
	for _rawKey in cells.keys():
		var _value: Variant = ToWire(cells[_rawKey])
		if typeof(_rawKey) == TYPE_VECTOR2I:
			var _cell: Vector2i = _rawKey
			_out[CellToKey(_cell)] = _value
		else:
			_out[_rawKey] = _value
	return _out


static func CellsFromWire(wire: Dictionary) -> Dictionary:
	var _out := {}
	for _rawKey in wire.keys():
		var _value: Variant = FromWire(wire[_rawKey])
		if typeof(_rawKey) == TYPE_STRING:
			var _cell := KeyToCell(str(_rawKey))
			if _cell != INVALID_CELL:
				_out[_cell] = _value
				continue
		_out[_rawKey] = _value
	return _out


## ---- 通用文档 ----

## 原生 → 线上：Vector2i 值变 [x,y]，Vector2i 键变 "x,y"；其余类型原样，嵌套递归。
static func ToWire(value: Variant) -> Variant:
	match typeof(value):
		TYPE_VECTOR2I:
			var _wireCell: Vector2i = value
			return CellToWire(_wireCell)
		TYPE_DICTIONARY:
			var _srcDict: Dictionary = value
			var _outDict := {}
			for _rawKey in _srcDict.keys():
				if typeof(_rawKey) == TYPE_VECTOR2I:
					var _keyCell: Vector2i = _rawKey
					_outDict[CellToKey(_keyCell)] = ToWire(_srcDict[_rawKey])
				else:
					_outDict[_rawKey] = ToWire(_srcDict[_rawKey])
			return _outDict
		TYPE_ARRAY:
			var _srcArray: Array = value
			var _outArray: Array = []
			for _item in _srcArray:
				_outArray.append(ToWire(_item))
			return _outArray
	return value


## 线上 → 原生：格键字符串还原 Vector2i 键，两整数数组还原 Vector2i 值；嵌套递归。
static func FromWire(value: Variant) -> Variant:
	match typeof(value):
		TYPE_DICTIONARY:
			var _srcDict: Dictionary = value
			var _outDict := {}
			for _rawKey in _srcDict.keys():
				var _item: Variant = FromWire(_srcDict[_rawKey])
				if typeof(_rawKey) == TYPE_STRING:
					var _keyCell := KeyToCell(str(_rawKey))
					if _keyCell != INVALID_CELL:
						_outDict[_keyCell] = _item
						continue
				_outDict[_rawKey] = _item
			return _outDict
		TYPE_ARRAY:
			var _srcArray: Array = value
			if _srcArray.size() == 2 and IsNumber(_srcArray[0]) and IsNumber(_srcArray[1]):
				return Vector2i(int(_srcArray[0]), int(_srcArray[1]))
			var _outArray: Array = []
			for _element in _srcArray:
				_outArray.append(FromWire(_element))
			return _outArray
	return value


## ---- 迷雾位图（与 B4 RunSnapshot.pack_fog/unpack_fog 同格式：行优先 1 bit/格） ----

static func FogPack(cells: Dictionary, width: int, height: int) -> String:
	if width <= 0 or height <= 0:
		return ""
	var _bytes := PackedByteArray()
	_bytes.resize((width * height + 7) / 8)
	var _marked := 0
	for _rawKey in cells.keys():
		var _cell := CellFromWire(_rawKey)
		if _cell == INVALID_CELL:
			continue
		if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
			continue
		var _index := _cell.y * width + _cell.x
		_bytes[_index >> 3] = _bytes[_index >> 3] | (1 << (_index & 7))
		_marked += 1
	if _marked == 0:
		return ""
	return Marshalls.raw_to_base64(_bytes)


## 空串 / 尺寸非法 / 字节数不足（截断）都返回 {}。
static func FogUnpack(packed: String, width: int, height: int) -> Dictionary:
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


## 状态文档的 fog 子文档 ↔ 探索格集合。
static func FogStateToWire(cells: Dictionary, width: int, height: int) -> Dictionary:
	return {"w": width, "h": height, "bits": FogPack(cells, width, height)}


static func FogStateFromWire(fog: Dictionary) -> Dictionary:
	return FogUnpack(str(fog.get("bits", "")), int(fog.get("w", 0)), int(fog.get("h", 0)))


## ---- RNG state ----

## 四条流（map/ai/events/disaster）的 RandomNumberGenerator.state 都是 int；
## 这里做双向归一：数字保留原值，非数字回 0，其余键原样保留。
static func RngToWire(states: Dictionary) -> Dictionary:
	return RngNormalize(states)


static func RngFromWire(wire: Dictionary) -> Dictionary:
	return RngNormalize(wire)


static func RngNormalize(states: Dictionary) -> Dictionary:
	var _out := {}
	for _key in states.keys():
		var _value: Variant = states[_key]
		if IsNumber(_value):
			_out[_key] = int(_value)
		else:
			_out[_key] = 0
	return _out


static func IsNumber(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
