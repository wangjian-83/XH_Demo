class_name NullUtilService
extends RefCounted

# util 模块没装载时的空实现：方法集对准调用方，签名与 UtilService 完全一致。
# 六个转换口（to_int / to_float / to_bool / to_text / to_bytes / from_bytes）是纯计算，
# 这里照真服务给同样的结果，调用方不必为"模块关掉"分叉。
# 中文大写两条目前只有 tests/SocketProbe.gd 会问，给空返回。


func ToInt(value: Variant, fallback: int = 0) -> int:
	if value == null:
		return fallback
	if value is int:
		return value
	if value is float:
		return int(value)
	if value is bool:
		return 1 if value else 0
	# 去空白后的文本 .
	var _text := str(value).strip_edges()
	if _text.is_valid_int():
		return int(_text)
	if _text.is_valid_float():
		return int(float(_text))
	return fallback


# 空块照真服务转浮点 .
func ToFloat(value: Variant, fallback: float = 0.0) -> float:
	if value == null:
		return fallback
	if value is float:
		return value
	if value is int:
		return float(value)
	if value is bool:
		return 1.0 if value else 0.0
	# 去空白后的文本 .
	var _text := str(value).strip_edges()
	if _text.is_valid_float():
		return float(_text)
	return fallback


# 空块照真服务转布尔 .
func ToBool(value: Variant, fallback: bool = false) -> bool:
	if value == null:
		return fallback
	if value is bool:
		return value
	if value is int:
		return value != 0
	if value is float:
		return not is_zero_approx(value)
	# 文本形式识别常见真假值 .
	match str(value).strip_edges().to_lower():
		"true", "1", "yes", "on", "是":
			return true
		"false", "0", "no", "off", "否":
			return false
	return fallback


# 空块照真服务转文本 .
func ToText(value: Variant) -> String:
	if value == null:
		return ""
	return str(value)


# 空块中文大写给空串 .
func ToChineseUpper(_value: Variant) -> String:
	return ""


# 空块中文大写解析给空 .
func FromChineseUpper(_text: String) -> Variant:
	return null


# 空块数据转字节 .
func ToBytes(data: Variant) -> PackedByteArray:
	return var_to_bytes(data)


# 空块字节转数据 .
func FromBytes(bytes: PackedByteArray) -> Variant:
	if bytes.is_empty():
		return null
	return bytes_to_var(bytes)
