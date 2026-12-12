extends SceneTree

## 第 1 步探针：事件 ID 契约（投递/目标过滤/单槽/过期/消费清除）。
## 只跑 AIService 纯逻辑，不碰世界场景，不改任何数据文件。

const AI := preload("res://Assets/Scripts/AI/AIService.gd")

var failed := false


func SchemaArray(value: Variant) -> Array:
	return value if value is Array else []


func Fail(cond: bool, msg: String) -> void:
	if not cond:
		failed = true
		push_error("FAIL: " + msg)


func _initialize() -> void:
	call_deferred("Run")


func Run() -> void:
	var _service = AI.new()
	_service.Setup(null)
	var _a := {"uid": "npc:1:a", "name": "rogue", "side": "neutral"}
	var _b := {"uid": "npc:1:b", "name": "vendor", "side": "neutral"}
	var _c := {"uid": "npc:1:c", "name": "wife", "side": "neutral"}

	# 投递到 b：BT 可读，a/c 读不到。
	Fail(_service.DeliverEvent(_b, "rogue.taunt", _a, _b, true, 5.0), "deliver to target")
	Fail(_service.PendingEventId(_b) == "rogue.taunt", "target sees event id")
	Fail(_service.PendingEventId(_a) == "", "non-target sees event id")
	Fail(_service.PendingEventId(_c) == "", "bystander sees event id")
	var _bb := _service.Blackboard(_b)
	Fail(str(_bb.get("event.source", "")) == "npc:1:a", "event.source")
	Fail(str(_bb.get("event.target", "")) == "npc:1:b", "event.target")

	# 单槽覆盖：同目标新事件顶掉旧事件。
	Fail(_service.DeliverEvent(_b, "greet", _a, _b, true, 5.0), "deliver second event")
	Fail(_service.PendingEventId(_b) == "greet", "single slot overwrite")

	# 不期待回应：不写对方黑板。
	Fail(not _service.DeliverEvent(_c, "vendor.ignore", _b, _c, false, 5.0), "no-response delivery")
	Fail(_service.PendingEventId(_c) == "", "no-response writes target")

	# 消费清除：say 落地后由执行器调用。
	_service.ConsumeEvent(_b)
	Fail(_service.PendingEventId(_b) == "", "consume clears event")
	Fail(not _bb.has("event.id") and not _bb.has("event.expiresAt"), "consume clears keys")

	# 过期：时间推进到 TTL 之后自动清；未到期不清。
	_service.ExpireEvents(0.0)
	Fail(_service.DeliverEvent(_b, "rogue.taunt", _a, _b, true, 2.0), "deliver event with ttl")
	_service.ExpireEvents(1.0)
	Fail(_service.PendingEventId(_b) == "rogue.taunt", "expire before ttl")
	_service.ExpireEvents(2.0)
	Fail(_service.PendingEventId(_b) == "", "expire at ttl")

	# 没有事件时行为不变：黑板查询不创建事件键。
	Fail(_service.PendingEventId(_a) == "", "no-event idle")
	Fail(not _service.Blackboard(_a).has("event.id"), "no-event writes key")

	# BT 条件能从黑板读到事件：bb_has / bb_str_eq 都能命中，动作字典不读文本。
	var _definition := {
		"version": 1,
		"type": "behaviorTree",
		"unit": "daily",
		"id": "probeEventDispatch",
		"tree": {"root": {
			"id": "root", "type": "selector", "props": {},
			"children": [{
				"id": "eventBranch", "type": "sequence", "props": {},
				"children": [
					{"id": "has", "type": "condition", "props": {
						"check": "exists", "left": "bb", "key": "event.id"}},
					{"id": "eq", "type": "condition", "props": {
						"check": "eq", "left": "bb", "key": "event.id", "value": "greet"}},
					{"id": "body", "type": "action", "props": {
						"action": "wait", "stateName": "eventHit"} }
				]
			}]
		}}
	}
	Fail(_service.DeliverEvent(_b, "greet", _a, _b, true, 5.0), "deliver for BT")
	var _intent := _service.ChooseIntentFromTree(_b, {}, _definition)
	Fail(str(_intent.get("state", "")) == "eventHit", "BT branch on event id")
	var _action: Dictionary = _intent.get("action", {})
	for _key in _action.keys():
		Fail(str(_key).find("text") < 0, "AI action carries text: " + str(_key))

	# say 词条：AI 只透传 line/target 两个 ID，文本不在动作字典里。
	var _sayTree := {
		"version": 1, "type": "behaviorTree", "unit": "daily", "id": "probeSay",
		"tree": {"root": {
			"id": "root", "type": "action", "props": {
				"action": "say", "line": "vendor.retort", "target": "npcAiRogue"} }}
	}
	var _sayIntent := _service.ChooseIntentFromTree(_b, {}, _sayTree)
	var _sayAction: Dictionary = _sayIntent.get("action", {})
	Fail(str(_sayAction.get("action", "")) == "say", "say action passthrough")
	Fail(str(_sayAction.get("line", "")) == "vendor.retort", "say line id only")
	Fail(str(_sayAction.get("target", "")) == "npcAiRogue", "say target id only")
	for _key in _sayAction.keys():
		Fail(str(_key).find("text") < 0 and str(_key) != "seconds" and str(_key) != "tone",
				"say AI action carries display field: " + str(_key))

	# 面板词表：schema 有 say，单位只 npc，字段是台词行来源 + NPC 目标。
	var _parser := JSON.new()
	Fail(_parser.parse(FileAccess.get_file_as_string(
			"res://Addons/AiGraph/paramSchema.json")) == OK, "schema parses")
	var _schema: Dictionary = _parser.data
	var _sayEntry: Dictionary = {}
	for _entry in SchemaArray(_schema.get("actions", [])):
		if _entry is Dictionary and str(_entry.get("id", "")) == "say":
			_sayEntry = _entry
	Fail(not _sayEntry.is_empty(), "schema has say action")
	var _units: Array = _sayEntry.get("units", [])
	Fail(_units.size() == 1 and str(_units[0]) == "daily", "say only for daily")
	var _fieldTypes := {}
	for _field in SchemaArray(_sayEntry.get("fields", [])):
		if _field is Dictionary:
			_fieldTypes[str(_field.get("key", ""))] = str(_field.get("type", ""))
	Fail(str(_fieldTypes.get("line", "")) == "speechLine", "say line field source")
	Fail(str(_fieldTypes.get("target", "")) == "npc", "say target npc picker")

	print("DIALOGUE_EVENT_PROBE ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
