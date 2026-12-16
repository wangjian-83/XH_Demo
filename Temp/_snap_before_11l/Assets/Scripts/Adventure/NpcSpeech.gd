extends RefCounted

# NPC 对白层（2026-11-16 起,ID 驱动 + 全 BT 定案） .

# 气泡显示时长缺省（秒） .
const BUBBLE_SECONDS := 3.2

# units .
var units: Dictionary = {}
# 数据 .
var data: Dictionary = {}
# say .
var say: Callable = Callable()
# rng .
var rng := RandomNumberGenerator.new()


# 装配 .
func Setup(units: Dictionary, data: Dictionary, say: Callable) -> void:
	self.units = units
	self.data = data if data is Dictionary else {}
	self.say = say
	rng.randomize()


# 清空 .
func Clear() -> void:
	units = {}
	data = {}


# 按台词行 ID 取词并显示一行,文本变体随机挑一个，语气/时长来自数据行 .
func SayLine(speakerId: String, lineId: String, targetId: String) -> Dictionary:
	var _lines: Dictionary = data.get("lines", {}) if data.has("lines") else {}
	var _row: Dictionary = {}
	var _resolvedId := lineId
	if _lines.has(lineId) and _lines[lineId] is Dictionary:
		_row = _lines[lineId]
	elif _lines.has("vendor.default") and _lines["vendor.default"] is Dictionary:
		_row = _lines["vendor.default"]
		_resolvedId = "vendor.default"
	else:
		return {}
	var _expects := bool(_row.get("expectsResponse", false))
	var _text := PickText(_row.get("text", ""))
	if _text.is_empty():
		return {"expectsResponse": _expects, "lineId": _resolvedId}
	var _speakerName := NameOf(speakerId)
	var _targetName := NameOf(targetId)
	var _seconds := float(_row.get("seconds", BUBBLE_SECONDS))
	var _tone := str(_row.get("tone", ""))
	if say.is_valid():
		say.call(speakerId, _text, _seconds, _tone, _speakerName, _targetName)
	return {"expectsResponse": _expects, "lineId": _resolvedId}


# 一行台词可能是字符串或字符串数组 .
func PickText(raw: Variant) -> String:
	if raw is String:
		return str(raw).strip_edges()
	if raw is Array:
		var _choices: Array = []
		for _entry in raw as Array:
			var _line := str(_entry).strip_edges()
			if not _line.is_empty():
				_choices.append(_line)
		if not _choices.is_empty():
			return str(_choices[rng.randi_range(0, _choices.size() - 1)])
	return ""


# 说话人/对象的中文名,从单位表的 obj.name 取，缺 id 给空 .
func NameOf(npcId: String) -> String:
	if npcId.is_empty():
		return ""
	var _raw: Variant = units.get(npcId, null)
	if not (_raw is Dictionary):
		return ""
	return str((_raw as Dictionary).get("obj", {}).get("name", ""))
