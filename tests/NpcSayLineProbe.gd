extends Node

## say 显示链路·真世界探针（2026-11-16，第 2 步）：
## 真地图装好 NPC 后，直接调门面 say_line：断言指定 NPC 头顶出泡泡、文本来自
## 台词行 ID 的数据池、聊天框出现同一句；再断言 expects_response 行经 deliver_event
## 投递后目标黑板能读到 event.id，AI 动作字典全程不带文本。
## 本探针只验第 2 步显示与事件入口，BT 事件支线（第 5 步）另有探针。
## 用法：godot --headless --path . res://tests/NpcSayLineProbe.tscn

var view: Node = null
var frames := 0
var started := false
var passCount := 0
var fail := 0
var firstFail := ""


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


func Check(cond: bool, msg: String) -> void:
	if cond:
		passCount += 1
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = msg


func Run() -> void:
	await get_tree().create_timer(0.5).timeout
	var _units: Dictionary = view.get("npc").get("NpcUnits")
	var _markers = view.get("npc").get("worldMarkers")
	# 找泼皮和商贩的真 id（obj.id）。
	var _rogueId := IdOfVariant(_units, "npcAiRogue")
	var _vendorId := IdOfVariant(_units, "npcAiVendor")
	Check(not _rogueId.is_empty() and not _vendorId.is_empty(), "泼皮/商贩已生成")
	# 门面装配：say_line / deliver_event / actor_of_npc 都在视图 _setup_npc_brain 里灌进 npc_world。
	var _brain = view.get("npc").get("npcBrain")
	var _world = _brain.get("_world") if _brain != null else null
	var _sayLine: Callable = _world.get("SayLine") if _world != null else Callable()
	var _deliver: Callable = _world.get("DeliverEvent") if _world != null else Callable()
	var _actorOf: Callable = _world.get("ActorOfNpc") if _world != null else Callable()
	Check(_sayLine.is_valid() and _deliver.is_valid() and _actorOf.is_valid(),
		"门面三条 Callable（say_line/deliver_event/actor_of_npc）已灌好")
	if not _sayLine.is_valid() or _markers == null:
		Finish()
		return
	# 直接说一句 vendor.retort（文本来自数据池，不写死在探针判据里）。
	var _meta: Dictionary = _sayLine.call(_vendorId, "vendor.retort", _rogueId)
	Check(bool(_meta.get("expectsResponse", false)), "行数据 expects_response 回传正确")
	Check(str(_meta.get("lineId", "")) == "vendor.retort", "回传的是行 ID 不是文本")
	# 泡泡：商贩头顶出现气泡，文本属于该行的文本变体之一。
	await get_tree().create_timer(0.1).timeout
	var _bubble := BubbleText(_markers, _vendorId)
	var _variants: Array = LineVariants("vendor.retort")
	Check(not _bubble.is_empty(), "say_line 后商贩头顶出泡泡")
	Check(_variants.has(_bubble), "泡泡文本来自 vendor.retort 的数据行（%s）" % _bubble)
	# 聊天框：出现同一句（HUD 没挂的纯探针环境 SKIP）。
	var _hud = view.get("hudView").get("hud")
	if _hud == null:
		print("PROBE SKIP 聊天框：_hud 未挂")
	else:
		var _history: Variant = _hud.get("chatHistory")
		var _found := false
		if _history is Array:
			for _raw in _history as Array:
				if _raw is Dictionary and str((_raw as Dictionary).get("text", "")).contains(_bubble):
					_found = true
					break
		Check(_found, "聊天框出现与泡泡同一句")
	# 事件入口：期待回应的行经 deliver_event 投递后，目标黑板能读到 event.id，非目标读不到。
	if _actorOf.is_valid() and _deliver.is_valid() and AIMgr.IsLive():
		var _targetActor: Dictionary = _actorOf.call(_rogueId)
		var _selfActor: Dictionary = _actorOf.call(_vendorId)
		Check(not _targetActor.is_empty(), "actor_of_npc 返回真 actor")
		Check(bool(_deliver.call(_targetActor, "vendor.retort", _selfActor, true)),
			"deliver_event 投递成功")
		Check(str(AIMgr.Instance.PendingEventId(_targetActor)) == "vendor.retort",
			"目标黑板读到 event.id")
		Check(str(AIMgr.Instance.PendingEventId(_selfActor)) == "",
			"说话方自己黑板没有该事件")
	Finish()


func IdOfVariant(units: Dictionary, variant: String) -> String:
	for _rawKey in units.keys():
		var _unit: Dictionary = units[_rawKey]
		if str((_unit.get("obj", {}) as Dictionary).get("variant", "")) == variant:
			return str((_unit.get("obj", {}) as Dictionary).get("id", ""))
	return ""


func LineVariants(lineId: String) -> Array:
	var _data: Variant = JSON.parse_string(FileAccess.get_file_as_string(
			"res://Assets/Config/data/npcSpeech.json"))
	if not (_data is Dictionary):
		return []
	var _lines: Dictionary = (_data as Dictionary).get("lines", {})
	if not _lines.has(lineId):
		return []
	var _row: Dictionary = _lines[lineId]
	var _text: Variant = _row.get("text", [])
	return _text if _text is Array else [str(_text)]


func BubbleText(markers, npcId: String) -> String:
	var _table: Variant = markers.get("_speech")
	if not (_table is Dictionary) or not (_table as Dictionary).has(npcId):
		return ""
	var _entry: Variant = (_table as Dictionary)[npcId]
	if not (_entry is Dictionary):
		return ""
	var _node := (_entry as Dictionary).get("node") as Control
	if _node == null or not is_instance_valid(_node):
		return ""
	var _label := _node.get_node_or_null("SpeechText") as Label
	return _label.text if _label != null else ""


func Finish() -> void:
	print("NPC_SAY_LINE_PROBE pass=%d fail=%d %s" % [
			passCount, fail, "FIRST_FAIL=" + firstFail if fail > 0 else ""])
	get_tree().quit(1 if fail > 0 else 0)
