class_name WorldSimCodec
extends RefCounted

# WorldSim 线格式编解码 E2 S1, 负责 Vector2i 与 [x,y] 互转, 格键字典与 "x,y" 互转, 迷雾位图与 base64 互转, 以及 RNG state 的整数化 .

# 非法格子的统一占位值, 解析失败时返回这个值 .
const INVALID_CELL := Vector2i(-1, -1)


## 单格处理

# 把格子转成线上格式的两元素数组 [x,y] .
static func CellToWire(cell: Vector2i) -> Array:
	return [cell.x, cell.y]


# 认三种来源, Vector2i, [x,y] 数组, "x,y" 格键 .
static func CellFromWire(value: Variant) -> Vector2i:
	match typeof(value):
		TYPE_VECTOR2I:
			# 把值转成 Vector2i 类型后再返回 .
			var _asVector: Vector2i = value
			return _asVector
		TYPE_ARRAY:
			# 取出两元素数组后校验长度和元素类型 .
			var _arr: Array = value
			if _arr.size() >= 2 and IsNumber(_arr[0]) and IsNumber(_arr[1]):
				return Vector2i(int(_arr[0]), int(_arr[1]))
		TYPE_DICTIONARY:
			# 取出字典后校验 x 和 y 是否都是数字 .
			var _dict: Dictionary = value
			if IsNumber(_dict.get("x", null)) and IsNumber(_dict.get("y", null)):
				return Vector2i(int(_dict.get("x", 0)), int(_dict.get("y", 0)))
		TYPE_STRING:
			return KeyToCell(str(value))
	return INVALID_CELL


# 把格子转成 "x,y" 形式的字典键 .
static func CellToKey(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]


# 把 "x,y" 字符串解析回 Vector2i, 格式不对时返回非法格 .
static func KeyToCell(key: String) -> Vector2i:
	# 按逗号拆分格键, 必须正好两段且都是合法整数 .
	var _parts := key.split(",", false)
	if _parts.size() != 2:
		return INVALID_CELL
	if not _parts[0].is_valid_int() or not _parts[1].is_valid_int():
		return INVALID_CELL
	return Vector2i(int(_parts[0]), int(_parts[1]))


## 格键字典处理

# 把以格子为键的字典转成线上格式, 键统一变成 "x,y" 字符串 .
static func CellsToWire(cells: Dictionary) -> Dictionary:
	# 新建输出字典 .
	var _out := {}
	# 逐个处理原始字典的键 .
	for _rawKey in cells.keys():
		# 先把对应的值递归转成线上格式 .
		var _value: Variant = ToWire(cells[_rawKey])
		if typeof(_rawKey) == TYPE_VECTOR2I:
			# 键是格子时转成 "x,y" 字符串 .
			var _cell: Vector2i = _rawKey
			_out[CellToKey(_cell)] = _value
		else:
			_out[_rawKey] = _value
	return _out


# 把线上格式字典还原成以 Vector2i 为键的字典 .
static func CellsFromWire(wire: Dictionary) -> Dictionary:
	# 新建输出字典 .
	var _out := {}
	# 逐个处理线上字典的键 .
	for _rawKey in wire.keys():
		# 先把对应的值递归还原成原生数据 .
		var _value: Variant = FromWire(wire[_rawKey])
		if typeof(_rawKey) == TYPE_STRING:
			# 键是字符串时尝试解析成格子 .
			var _cell := KeyToCell(str(_rawKey))
			if _cell != INVALID_CELL:
				_out[_cell] = _value
				continue
		_out[_rawKey] = _value
	return _out


## 通用数据转换

# 原生数据转线上格式, Vector2i 值变成 [x,y] 数组, Vector2i 键变成 "x,y" 字符串, 递归处理字典和数组 .
static func ToWire(value: Variant) -> Variant:
	match typeof(value):
		TYPE_VECTOR2I:
			# 把值转成 Vector2i 类型 .
			var _wireCell: Vector2i = value
			return CellToWire(_wireCell)
		TYPE_DICTIONARY:
			# 取出源字典逐项转换 .
			var _srcDict: Dictionary = value
			# 新建输出字典 .
			var _outDict := {}
			# 逐个处理源字典的键 .
			for _rawKey in _srcDict.keys():
				if typeof(_rawKey) == TYPE_VECTOR2I:
					# 键是格子时转成 "x,y" 字符串 .
					var _keyCell: Vector2i = _rawKey
					_outDict[CellToKey(_keyCell)] = ToWire(_srcDict[_rawKey])
				else:
					_outDict[_rawKey] = ToWire(_srcDict[_rawKey])
			return _outDict
		TYPE_ARRAY:
			# 取出源数组逐项转换 .
			var _srcArray: Array = value
			# 新建输出数组 .
			var _outArray: Array = []
			# 逐个把数组元素递归转成线上格式 .
			for _item in _srcArray:
				_outArray.append(ToWire(_item))
			return _outArray
	return value


# 线上格式转回原生数据, "x,y" 格键还原成 Vector2i 键, 两整数数组还原成 Vector2i 值, 递归处理字典和数组 .
static func FromWire(value: Variant) -> Variant:
	match typeof(value):
		TYPE_DICTIONARY:
			# 取出源字典逐项转换 .
			var _srcDict: Dictionary = value
			# 新建输出字典 .
			var _outDict := {}
			# 逐个处理源字典的键 .
			for _rawKey in _srcDict.keys():
				# 先把对应的值递归还原成原生数据 .
				var _item: Variant = FromWire(_srcDict[_rawKey])
				if typeof(_rawKey) == TYPE_STRING:
					# 键是字符串时尝试解析成格子 .
					var _keyCell := KeyToCell(str(_rawKey))
					if _keyCell != INVALID_CELL:
						_outDict[_keyCell] = _item
						continue
				_outDict[_rawKey] = _item
			return _outDict
		TYPE_ARRAY:
			# 取出源数组逐项转换 .
			var _srcArray: Array = value
			if _srcArray.size() == 2 and IsNumber(_srcArray[0]) and IsNumber(_srcArray[1]):
				return Vector2i(int(_srcArray[0]), int(_srcArray[1]))
			# 新建输出数组 .
			var _outArray: Array = []
			# 逐个把数组元素递归还原成原生数据 .
			for _element in _srcArray:
				_outArray.append(FromWire(_element))
			return _outArray
	return value


## 迷雾位图处理, 与 B4 RunSnapshot.PackFog 和 UnpackFog 格式一致, 行优先, 每格 1 bit

# 把探索格集合压成 base64 位图字符串, 尺寸非法或没有探索格时返回空串 .
static func FogPack(cells: Dictionary, width: int, height: int) -> String:
	if width <= 0 or height <= 0:
		return ""
	# 新建字节数组作为位图缓冲 .
	var _bytes := PackedByteArray()
	@warning_ignore("integer_division")
	_bytes.resize((width * height + 7) / 8)
	# 记录已标记的格子数量 .
	var _marked := 0
	# 逐个处理探索格字典的键 .
	for _rawKey in cells.keys():
		# 把键解析成格子 .
		var _cell := CellFromWire(_rawKey)
		if _cell == INVALID_CELL:
			continue
		if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
			continue
		# 算出该格在行优先位图里的下标 .
		var _index := _cell.y * width + _cell.x
		_bytes[_index >> 3] = _bytes[_index >> 3] | (1 << (_index & 7))
		_marked += 1
	if _marked == 0:
		return ""
	return Marshalls.raw_to_base64(_bytes)


# 把 base64 位图还原成探索格集合, 空串, 尺寸非法或字节数不足时返回空字典 .
static func FogUnpack(packed: String, width: int, height: int) -> Dictionary:
	# 新建输出字典 .
	var _out := {}
	if packed.is_empty() or width <= 0 or height <= 0:
		return _out
	# 把 base64 字符串解成字节数组 .
	var _bytes := Marshalls.base64_to_raw(packed)
	@warning_ignore("integer_division")
	if _bytes.size() < (width * height + 7) / 8:
		return _out
	# 按行遍历位图 .
	for _y in range(height):
		# 计算这一行在位图里的起始下标 .
		var _base := _y * width
		# 按列遍历这一行的每个格子 .
		for _x in range(width):
			# 算出该格在位图里的下标 .
			var _index := _base + _x
			if _bytes[_index >> 3] & (1 << (_index & 7)) != 0:
				_out[Vector2i(_x, _y)] = true
	return _out


# 把探索格集合写进状态数据的 fog 子项，带宽高和位图。
static func FogStateToWire(cells: Dictionary, width: int, height: int) -> Dictionary:
	return {"w": width, "h": height, "bits": FogPack(cells, width, height)}


# 从状态数据的 fog 子项还原探索格集合。
static func FogStateFromWire(fog: Dictionary) -> Dictionary:
	return FogUnpack(str(fog.get("bits", "")), int(fog.get("w", 0)), int(fog.get("h", 0)))


## RNG 状态处理

# 四条流 map, ai, events, disaster 的 RandomNumberGenerator.state 都是整数, 线上直接存整数 .
static func RngToWire(states: Dictionary) -> Dictionary:
	return RngNormalize(states)


# 从线上格式还原 RNG 状态字典 .
static func RngFromWire(wire: Dictionary) -> Dictionary:
	return RngNormalize(wire)


# 把 RNG 状态字典里的值统一转成整数, 非数字按 0 处理 .
static func RngNormalize(states: Dictionary) -> Dictionary:
	# 新建输出字典 .
	var _out := {}
	# 逐个处理状态字典的键 .
	for _key in states.keys():
		# 取出对应的状态值 .
		var _value: Variant = states[_key]
		if IsNumber(_value):
			_out[_key] = int(_value)
		else:
			_out[_key] = 0
	return _out


# 判断值是否为整数或浮点数 .
static func IsNumber(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
