extends Node

## NPC 对白泡泡·真世界联动探针（2026-11-15）：
## 真地图、真 AI：泼皮自己走到最近的 NPC 身边挑衅；对白层只读行为状态/情绪，
## 从 npc_speech.json 取台词，用头顶泡泡显示。断言真实运行中至少出现一句对白，
## 且句子的所有权（npc id → 台词表）正确，不是动作名。
## 用法：godot --headless --path . res://tests/NpcSpeechLiveProbe.tscn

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
	PinClock(10.0)
	data = LoadData()
	Check(not data.is_empty(), "npc_speech.json 可读")
	var _speech = view.get("_npc").get("npcSpeech")
	var _markers = view.get("_npc").get("worldMarkers")
	var _units: Dictionary = view.get("_npc").get("npcUnits")
	Check(_speech != null and _markers != null, "对白层/气泡层都已装配")
	Check(Find(_units, "泼皮Bt").size() > 0 and Find(_units, "贤妻Bt").size() > 0,
		"泼皮/贤妻已生成")
	if _speech == null or _markers == null:
		Finish()
		return
	# 站到测试组；泼皮在附近，AI 会自己进入 provoke 状态。
	view.get("inputView").call("TeleportHero", Vector2i(132, 295))
	var _seen: Dictionary = {}
	var _waited := 0.0
	while _waited < 12.0:
		var _table: Variant = _markers.get("_speech")
		if _table is Dictionary:
			for _rawId in (_table as Dictionary).keys():
				var _id := str(_rawId)
				if _seen.has(_id):
					continue
				var _text := BubbleText(_markers, _id)
				if not _text.is_empty():
					_seen[_id] = _text
		# NPC 之间的对话：至少要看到两个不同 NPC 的泡泡（说话方 + 被挑逗方的反应）。
		if _seen.size() >= 2:
			break
		await get_tree().create_timer(0.2).timeout
		_waited += 0.2
	# 2026-11-16 定案：撤掉对白层的自动开口权，开口只由 BT 的 say 决定。
	# 本探针改为断言"不再自动冒泡"；say 驱动的显示链路由 _npc_say_line_probe 覆盖。
	Check(_seen.is_empty(), "不再按状态/情绪自动冒泡（12 秒内实际 %d 个泡泡）" % _seen.size())
	if _seen.is_empty():
		Finish()
		return
	Check(_seen.size() >= 2, "NPC 之间有来有回：至少两个不同 NPC 冒泡（实际 %d）" % _seen.size())
	# 对话双方必须真的在一起：social_partner 指回对方，且距离在说话范围内。
	var _rogue := Find(_units, "泼皮Bt")
	var _wife := Find(_units, "贤妻Bt")
	var _pairOk := false
	if not _rogue.is_empty() and not _wife.is_empty():
		var _rid := str((_rogue.get("obj", {}) as Dictionary).get("id", ""))
		var _wid := str((_wife.get("obj", {}) as Dictionary).get("id", ""))
		var _rc: Vector2i = _rogue.get("cell", Vector2i(-1, -1))
		var _wc: Vector2i = _wife.get("cell", Vector2i(-1, -1))
		var _dist := Vector2(_rc - _wc).length()
		_pairOk = (str(_rogue.get("socialPartner", "")) == _wid
			or str(_wife.get("socialPartner", "")) == _rid) and _dist <= 5.0
		print("PROBE 对话配对：rogue_partner=%s wife_partner=%s dist=%.1f"
			% [str(_rogue.get("socialPartner", "")), str(_wife.get("socialPartner", "")), _dist])
	Check(_pairOk, "对话双方已配对并站在一起（≤5 格）")
	var _checked := 0
	for _rawId in _seen.keys():
		var _id := str(_rawId)
		var _text := str(_seen[_id])
		var _unit := UnitById(_units, _id)
		var _variant := str((_unit.get("obj", {}) as Dictionary).get("variant", ""))
		var _row: Variant = data.get(_variant, null)
		if not (_row is Dictionary):
			continue
		_checked += 1
		Check(LineOwned(_row as Dictionary, _text),
			"对白归属正确：%s 的「%s」来自自己的台词表" % [_variant, _text])
		Check(_text != str(_unit.get("aiState", "")) and _text != str(_unit.get("aiKind", "")),
			"气泡不是状态/动作名（%s）" % _text)
	if _checked == 0:
		print("PROBE 观察到的 id 没有对应台词表（可能是 n 秒内过滤了）")
	# 对白同步进底栏聊天框（HUD 没挂的纯探针环境只能 SKIP，不判失败）。
	var _hud = view.get("hudView").get("hud")
	if _hud == null:
		print("PROBE SKIP 聊天框：WorldView._hud 未挂")
	else:
		var _history: Variant = _hud.get("chatHistory")
		var _chatterFound := false
		if _history is Array:
			for _rawEntry in (_history as Array):
				if _rawEntry is Dictionary:
					var _text := str((_rawEntry as Dictionary).get("text", ""))
					if _text.contains("：") and (_text.contains("柳家娘子") or _text.contains("癞三")):
						_chatterFound = true
						break
		Check(_chatterFound, "NPC 对白同步进底部聊天框")
	Finish()


func Find(units: Dictionary, aiId: String) -> Dictionary:
	for _rawKey in units.keys():
		var _unit: Dictionary = units[_rawKey]
		if str(_unit.get("ai", "")) == aiId:
			return _unit
	return {}


func UnitById(units: Dictionary, id: String) -> Dictionary:
	return units.get(id, {}) as Dictionary


func LoadData() -> Dictionary:
	if not FileAccess.file_exists(SPEECH_PATH):
		return {}
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SPEECH_PATH))
	return _parsed if _parsed is Dictionary else {}


func BubbleText(markers, id: String) -> String:
	var _table: Variant = markers.get("_speech")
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


func LineOwned(row: Dictionary, text: String) -> bool:
	if SectionOwned(row, text):
		return true
	var _targets: Variant = row.get("targets", null)
	if _targets is Dictionary:
		for _rawTarget in (_targets as Dictionary).keys():
			var _targetRow: Variant = (_targets as Dictionary)[_rawTarget]
			if _targetRow is Dictionary and SectionOwned(_targetRow as Dictionary, text):
				return true
	return false


func SectionOwned(row: Dictionary, text: String) -> bool:
	for _section in ["states", "emotions"]:
		var _table: Variant = row.get(_section, null)
		if not (_table is Dictionary):
			continue
		for _rawKey in (_table as Dictionary).keys():
			var _raw: Variant = (_table as Dictionary)[_rawKey]
			if _raw is String and str(_raw) == text:
				return true
			if _raw is Array and (_raw as Array).has(text):
				return true
	return false


func PinClock(hour: float) -> void:
	# 探针不赌真实系统时间：固定到白天，避免晚上跑就切夜间状态。
	var _clock = view.get("loader").get("_clock") if view != null else null
	if _clock == null:
		return
	if _clock.has_method("HourSeconds"):
		_clock.set("totalSeconds", hour * float(_clock.call("HourSeconds")))
	_clock.set("initialized", true)
	_clock.set("running", true)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("PROBE %s FAIL" % label)


func Finish() -> void:
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
