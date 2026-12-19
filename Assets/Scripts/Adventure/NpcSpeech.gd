extends RefCounted

# NPC 对白层, 按台词编号取词并触发气泡显示, 台词数据由数据表驱动

# 气泡默认显示时长, 单位秒
const BUBBLE_SECONDS := 3.2

# NPC 单位表, 按编号取单位数据
var units: Dictionary = {}
# 对白数据字典, 包含 lines 台词表
var data: Dictionary = {}
# 显示气泡的回调, 由视图注入
var say: Callable = Callable()
# 文本变体随机挑选用的随机数生成器
var rng := RandomNumberGenerator.new()


# 装配对白层, 保存单位表与数据并初始化随机种子
func Setup(units: Dictionary, data: Dictionary, say: Callable) -> void:
	self.units = units
	self.data = data if data is Dictionary else {}
	self.say = say
	rng.randomize()


# 清空对白层里的单位表与数据
func Clear() -> void:
	units = {}
	data = {}


# 按台词编号取词并显示一行, 文本变体随机挑一个, 语气与时长来自数据行
func SayLine(speakerId: String, lineId: String, targetId: String) -> Dictionary:
	# 取出全部台词行
	var _lines: Dictionary = data.get("lines", {}) if data.has("lines") else {}
	# 命中的台词数据行
	var _row: Dictionary = {}
	# 实际命中的台词编号
	var _resolvedId := lineId
	if _lines.has(lineId) and _lines[lineId] is Dictionary:
		_row = _lines[lineId]
	elif _lines.has("vendor.default") and _lines["vendor.default"] is Dictionary:
		_row = _lines["vendor.default"]
		_resolvedId = "vendor.default"
	else:
		return {}
	# 这句台词是否期待对方回应
	var _expects := bool(_row.get("expectsResponse", false))
	# 从文本变体里挑一句台词
	var _text := PickText(_row.get("text", ""))
	if _text.is_empty():
		return {"expectsResponse": _expects, "lineId": _resolvedId}
	# 说话人的中文名
	var _speakerName := NameOf(speakerId)
	# 对话对象的中文名
	var _targetName := NameOf(targetId)
	# 气泡显示时长, 没配就用默认值
	var _seconds := float(_row.get("seconds", BUBBLE_SECONDS))
	# 台词语气标记
	var _tone := str(_row.get("tone", ""))
	if say.is_valid():
		say.call(speakerId, _text, _seconds, _tone, _speakerName, _targetName, targetId)
	return {"expectsResponse": _expects, "lineId": _resolvedId, "seconds": _seconds}


# 从原始文本里挑一句, 支持字符串或字符串数组
func PickText(raw: Variant) -> String:
	if raw is String:
		return str(raw).strip_edges()
	if raw is Array:
		# 过滤后非空的文本候选
		var _choices: Array = []
		# 逐个筛选数组里的文本变体
		for _entry in raw as Array:
			# 单条文本去掉首尾空白
			var _line := str(_entry).strip_edges()
			if not _line.is_empty():
				_choices.append(_line)
		if not _choices.is_empty():
			return str(_choices[rng.randi_range(0, _choices.size() - 1)])
	return ""


# 取 NPC 的中文名, 从单位表的 obj.name 读取, 编号为空时返回空串
func NameOf(npcId: String) -> String:
	if npcId.is_empty():
		return ""
	# 按编号取单位记录
	var _raw: Variant = units.get(npcId, null)
	if not (_raw is Dictionary):
		return ""
	return str((_raw as Dictionary).get("obj", {}).get("name", ""))
