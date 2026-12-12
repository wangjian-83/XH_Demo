extends RefCounted

## NPC 对白层（2026-11-16 起：ID 驱动 + 全 BT 定案）。
##
## 这一层现在只做一件事：按台词行 ID 从 data/npc_speech.json 的 lines 段取词
## （文本变体 / 语气 / 时长），交给世界头顶气泡 + 聊天框显示。
## 开口权完全在行为树的 say 动作里；对白层不再按状态/情绪自动选句、不自动冒泡。
## “什么时候说、说哪一行、说给谁”全由 BT 决定；这里不读 ai_state / 情绪 / 事件。
## AI 层零文本：只有执行器经这里取词，文本不到黑板、不进动作字典。

## 气泡显示时长缺省（秒）；实际时长由台词行的 seconds 给出，缺字段才用它。
const BUBBLE_SECONDS := 3.2

var units: Dictionary = {}
var data: Dictionary = {}
var say: Callable = Callable()
var rng := RandomNumberGenerator.new()


func Setup(units: Dictionary, data: Dictionary, say: Callable) -> void:
	units = units
	data = data if data is Dictionary else {}
	say = say
	rng.randomize()


func Clear() -> void:
	units = {}
	data = {}


## 按台词行 ID 取词并显示一行：文本变体随机挑一个，语气/时长来自数据行。
## 未知 ID 走 vendor.default；整行缺失返回空字典（不崩、不刷屏）。
## 返回 {expects_response, line_id}，只给执行器决定要不要发下一轮事件，不含文本。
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


## 一行台词可能是字符串或字符串数组；数组里挑一个非空变体。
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


## 说话人/对象的中文名：从单位表的 obj.name 取，缺 id 给空。
func NameOf(npcId: String) -> String:
	if npcId.is_empty():
		return ""
	var _raw: Variant = units.get(npcId, null)
	if not (_raw is Dictionary):
		return ""
	return str((_raw as Dictionary).get("obj", {}).get("name", ""))
