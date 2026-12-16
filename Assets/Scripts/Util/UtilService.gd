class_name UtilService
extends RefCounted

# 通用转换工具：类型互转，数字与中文大写互转，数据与二进制互转。

const CN_DIGITS := ["零", "壹", "贰", "叁", "肆", "伍", "陆", "柒", "捌", "玖"]
# 中文大写节内单位 .
const CN_UNITS := ["", "拾", "佰", "仟"]
# 中文大写分组单位 .
const CN_GROUPS := ["", "万", "亿", "万亿"]
# 中文数字到数值 .
const CN_DIGIT_INDEX := {
	"零": 0, "壹": 1, "贰": 2, "叁": 3, "肆": 4,
	"伍": 5, "陆": 6, "柒": 7, "捌": 8, "玖": 9,
}
# 中文单位到数值 .
const CN_UNIT_VALUE := {"拾": 10, "佰": 100, "仟": 1000, "万": 10000, "亿": 100000000}


# 转整数 , 失败回退 .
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


# 转浮点 , 失败回退 .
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


# 转布尔 , 失败回退 .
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


# 转文本 .
func ToText(value: Variant) -> String:
	if value == null:
		return ""
	return str(value)


# 数字 -> 中文大写（1 -> 壹，123 -> 壹佰贰拾叁，1.5 -> 壹点伍）。
func ToChineseUpper(value: Variant) -> String:
	# 待转换的数值 .
	var _number := ToFloat(value, 0.0)
	# 是否为负数 .
	var _negative := _number < 0.0
	# 绝对值 .
	var _absolute := absf(_number)
	# 整数部分的中文大写 .
	var _text := IntToChinese(int(floor(_absolute)))
	# 小数部分 .
	var _fraction: float = _absolute - floorf(_absolute)
	if _fraction > 0.0000001:
		# 小数部分数字串 .
		var _fractionText := String.num(_fraction, 6).split(".")[1].rstrip("0")
		if not _fractionText.is_empty():
			_text += "点"
			# 逐位转成中文数字 .
			for _index in range(_fractionText.length()):
				_text += CN_DIGITS[int(_fractionText[_index])]
	return ("负" if _negative else "") + _text


# 中文大写 -> 数字（壹佰贰拾叁 -> 123，壹点伍 -> 1.5）；不认识返回 null。
func FromChineseUpper(text: String) -> Variant:
	# 去空白后的输入文本 .
	var _source := text.strip_edges()
	if _source.is_empty():
		return null
	# 是否带负号 .
	var _negative := false
	if _source.begins_with("负"):
		_negative = true
		_source = _source.substr(1)
	if _source.is_empty():
		return null
	# 按小数点拆分整数和小数 .
	var _parts := _source.split("点")
	if _parts.size() > 2:
		return null
	# 整数部分解析结果 .
	var _integerPart: Variant = ParseUpperInteger(_parts[0])
	if _integerPart == null:
		return null
	# 最终解析结果 .
	var _result: Variant = _integerPart
	if _parts.size() == 2:
		# 小数部分文本 .
		var _fractionSource := _parts[1]
		if _fractionSource.is_empty():
			return null
		# 小数部分数值 .
		var _fraction := 0.0
		# 小数位权值 .
		var _scale := 1.0
		# 逐位解析小数 .
		for _index in range(_fractionSource.length()):
			# 当前位中文数字对应的数值 .
			var _digit: Variant = CN_DIGIT_INDEX.get(_fractionSource[_index])
			if _digit == null:
				return null
			_scale *= 10.0
			_fraction += float(_digit) / _scale
		_result = float(_integerPart) + _fraction
	if _negative:
		_result = -_result
	return _result


# 数据转字节 .
func ToBytes(data: Variant) -> PackedByteArray:
	return var_to_bytes(data)


# 字节转数据 .
func FromBytes(bytes: PackedByteArray) -> Variant:
	if bytes.is_empty():
		return null
	return bytes_to_var(bytes)


# 整数转中文大写 .
func IntToChinese(number: int) -> String:
	if number == 0:
		return "零"
	# 每四位一组的数值 .
	var _groups: Array[int] = []
	# 剩余待分组数值 .
	var _rest := number
	while _rest > 0:
		_groups.append(_rest % 10000)
		@warning_ignore("integer_division")
		_rest = _rest / 10000
	# 中文大写结果 .
	var _text := ""
	# 是否需要补零 .
	var _zeroPending := false
	# 从高位到低位拼接每组 .
	for _index in range(_groups.size() - 1, -1, -1):
		# 当前四位分组 .
		var _group: int = _groups[_index]
		if _group == 0:
			if not _text.is_empty():
				_zeroPending = true
			continue
		# 非零分组前按需补零 , 再拼上分组单位和内容 .
		if not _text.is_empty() and (_zeroPending or _group < 1000):
			_text += "零"
		_text += SectionToChinese(_group) + CN_GROUPS[_index]
		_zeroPending = false
	return _text


# 四位一节转中文大写 .
func SectionToChinese(section: int) -> String:
	# 当前四位组的中文大写 .
	var _text := ""
	# 是否需要补零 .
	var _zeroPending := false
	# 当前位单位下标 .
	var _unit := 0
	# 剩余待处理数字 .
	var _rest := section
	while _rest > 0:
		# 当前位数字 .
		var _digit := _rest % 10
		# 记录数字间的零 , 非零位拼上数字和单位 .
		if _digit == 0:
			if not _zeroPending and not _text.is_empty():
				_zeroPending = true
		else:
			if _zeroPending:
				_text = "零" + _text
				_zeroPending = false
			# 将当前位数字，单位和已有结果拼接 .
			_text = CN_DIGITS[_digit] + CN_UNITS[_unit] + _text
		@warning_ignore("integer_division")
		_rest = _rest / 10
		_unit += 1
	return _text


# 中文大写整数转数值 .
func ParseUpperInteger(source: String) -> Variant:
	if source.is_empty():
		return null
	# 已累加的总数值 .
	var _total := 0
	# 当前节内数值 .
	var _section := 0
	# 当前数字 .
	var _number := 0
	# 逐个字符解析 .
	for _index in range(source.length()):
		# 当前字符 .
		var _character := source[_index]
		if CN_DIGIT_INDEX.has(_character):
			_number = int(CN_DIGIT_INDEX[_character])
			continue
		# 当前字符对应的单位值 .
		var _unit := int(CN_UNIT_VALUE.get(_character, 0))
		if _unit == 0:
			return null
		# 遇到亿位时整体进到下一节 .
		if _unit == 100000000:
			_section += _number
			_total = (_total + _section) * _unit
			_section = 0
			_number = 0
		# 遇到万位时把当前节累加到总数 .
		elif _unit == 10000:
			_section += _number
			_total += _section * _unit
			_section = 0
			_number = 0
		# 普通单位按位数累加到当前节 .
		else:
			if _number == 0:
				_number = 1
			_section += _number * _unit
			_number = 0
	return _total + _section + _number
