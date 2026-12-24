extends Node

## NPC 对白泡泡探针（2026-11-16 迁移：ID 驱动 + 全 BT 定案）：
##   旧口径（状态变化自动冒泡/冷却/情绪上涨）已随 n8pc_speech 自动开口权一起撤掉；
##   本探针改为验证对白层的新职责：
##   1) 对白层按 lines 段装配；
##   2) WorldView 不再有 _tick_npc_speech（没有自动驱动）；
##   3) say_line 按 ID 取词并出泡泡，返回 expects_response；
##   4) 未知 ID 走默认行（不崩）。
## 只读世界内存，不写存档；运行时先关 WorldView._process，手动驱动对白层，结果确定。
## 用法：godot --headless --path . res://tests/NpcSpeechProbe.tscn

const SPEECH_PATH := "res://Assets/Config/data/npcSpeech.json"

var view: Node = null
var frames := 0
var started := false
var passCount := 0
var fail := 0
var firstFail := ""
var data: Dictionary = {}


func _ready() -> void:
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if view.get("loaded") != true:
		if frames > 20000:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().create_timer(0.8).timeout
	view.set_process(false)
	var _units: Dictionary = view.get("npc").get("NpcUnits")
	var _rogue := Find(_units, "泼皮Bt")
	var _vendor := Find(_units, "商贩Bt")
	var _speech = view.get("npc").get("npcSpeech")
	var _markers = view.get("npc").get("worldMarkers")
	Check(_speech != null, "对白层已装配（WorldView._npc_speech）")
	Check(_markers != null, "气泡层已装配（WorldView._world_markers）")
	Check(not _rogue.is_empty() and not _vendor.is_empty(), "泼皮/商贩两个单位都在")
	if _speech == null or _markers == null or _rogue.is_empty() or _vendor.is_empty():
		Finish()
		return
	data = LoadData()
	Check(not data.is_empty(), "npc_speech.json 可读")
	var _lines: Variant = data.get("lines", {})
	Check(_lines is Dictionary and not (_lines as Dictionary).is_empty(), "lines 段存在")

	# 没有自动驱动：WorldView 不再每帧 tick 对白层。
	Check(not view.has_method("tickNpcSpeech"), "WorldView 没有 _tick_npc_speech（无自动开口权）")
	Check(not _speech.has_method("Tick"), "对白层没有 tick（无自动选句）")

	var _rogueUnit: Dictionary = _rogue["unit"]
	var _vendorUnit: Dictionary = _vendor["unit"]
	var _rogueId := str((_rogueUnit.get("obj", {}) as Dictionary).get("id", ""))
	var _vendorId := str((_vendorUnit.get("obj", {}) as Dictionary).get("id", ""))

	# say_line：按 ID 取词 → 出泡泡；返回 expects_response / line_id。
	# 不调 markers.Tick：无头下说话人 token 不可见, Tick 会把气泡当"看不见的人"丢掉。
	var _meta: Dictionary = _speech.call("SayLine", _vendorId, "vendor.retort", _rogueId)
	var _vendorText := BubbleText(_markers, _vendorId)
	Check(not _vendorText.is_empty(), "say_line 按 ID 出泡泡")
	Check(InLineVariants("vendor.retort", _vendorText),
		"泡泡文本来自 vendor.retort 的台词行（%s）" % _vendorText)
	Check(bool(_meta.get("expectsResponse", false)), "回怼行 expects_response=true")
	Check(str(_meta.get("lineId", "")) == "vendor.retort", "回传的是行 ID 不是文本")

	# 未知 ID：先看说话人自己的分块有没有词, 没有才落 vendor.default; 总之不崩且有话说。
	var _unknownMeta: Dictionary = _speech.call("SayLine", _rogueId, "no.such.line", "")
	var _unknownLine := str(_unknownMeta.get("lineId", ""))
	Check(_unknownLine == "vendor.default" or _unknownLine == "no.such.line",
		"未知 ID 走分块或兜底行（%s）" % _unknownLine)
	Check(not BubbleText(_markers, _rogueId).is_empty(), "未知 ID 也有泡泡")
	# 说话人没有分块词时, 未知 ID 必须落到 vendor.default
	var _bareMeta: Dictionary = _speech.call("SayLine", "npcNoBlock", "no.such.line", "")
	Check(str(_bareMeta.get("lineId", "")) == "vendor.default",
		"无分块的说话人遇未知 ID 落 vendor.default（%s）" % str(_bareMeta.get("lineId", "")))

	Finish()


func Find(units: Dictionary, aiId: String) -> Dictionary:
	for _rawKey in units.keys():
		var _unit: Dictionary = units[_rawKey]
		if str(_unit.get("ai", "")) == aiId:
			return {"key": str(_rawKey), "unit": _unit}
	return {}


func LoadData() -> Dictionary:
	if not FileAccess.file_exists(SPEECH_PATH):
		return {}
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SPEECH_PATH))
	return _parsed if _parsed is Dictionary else {}


func InLineVariants(lineId: String, text: String) -> bool:
	var _lines: Dictionary = data.get("lines", {})
	if not _lines.has(lineId):
		return false
	var _row: Dictionary = _lines[lineId]
	var _raw: Variant = _row.get("text", [])
	if _raw is String:
		return str(_raw).strip_edges() == text
	if _raw is Array:
		for _entry in _raw as Array:
			if str(_entry).strip_edges() == text:
				return true
	return false


func BubbleText(markers, id: String) -> String:
	var _table: Variant = markers.get("speech")
	if not (_table is Dictionary) or not (_table as Dictionary).has(id):
		return ""
	var _entry: Variant = (_table as Dictionary)[id]
	if not (_entry is Dictionary):
		return ""
	var _node := (_entry as Dictionary).get("node") as Control
	if _node == null or not is_instance_valid(_node):
		return ""
	var _label := _node.get_node_or_null("SpeechText") as Label
	return _label.text if _label != null else ""


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL  " + label)


func Finish() -> void:
	print("")
	if not firstFail.is_empty():
		print("first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)
