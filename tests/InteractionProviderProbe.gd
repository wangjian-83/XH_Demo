extends Node

## 交互 provider + 网关探针：挖掘 provider 的地形/冷却/发奖，和网关 local/queued 双模。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/InteractionProviderProbe.tscn

const DIG_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/DigProvider.gd")
const GATHER_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/GatherProvider.gd")
const INTERACTION_GATEWAY := preload("res://Assets/Scripts/Adventure/interactions/InteractionGateway.gd")
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

var passCount := 0
var fail := 0


class FakeEvents extends RefCounted:
	var dispatched: Array = []

	func Dispatch(topic: StringName, payload: Variant = null) -> void:
		dispatched.append({"topic": str(topic), "payload": payload})


class FakeStore extends RefCounted:
	var cells: Dictionary = {}

	func Has(cell: Vector2i) -> bool:
		return cells.has(cell)


class FakeLedger extends RefCounted:
	func Dig(_cell: Vector2i) -> Dictionary:
		return {"done": true}


class FakeService extends RefCounted:
	var _ledger := FakeLedger.new()

	func DigLedger():
		return _ledger

	var storeRef := FakeStore.new()
	var eventsRef := FakeEvents.new()
	var granted: Array = []
	var notes: Array = []
	var terrains: Dictionary = {}

	func Store():
		return storeRef

	func Events():
		return eventsRef

	func TerrainAt(cell: Vector2i) -> int:
		return int(terrains.get(cell, MODEL_DEFINE.GRASS))

	func GrantRewards(rewards: Array) -> Array:
		granted.append(rewards)
		return ["石头 ×1"]

	func Notify(text: String) -> void:
		notes.append(text)

	func BeginTimed(_duration: float, _title: String, action: Callable,
			_cancelAction: Callable = Callable()) -> bool:
		action.call()
		return true


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _gather = GATHER_PROVIDER.new()
	Check(_gather.Matches({"type": "resource"}) and _gather.Matches({"type": "mine"}),
		"采集认资源点/矿洞")
	Check(_gather.Matches({"type": "rock"}) and _gather.Matches({"type": "mountain"}),
		"采集认石头/山脉")
	Check(_gather.Matches({"type": "prop", "variant": "rockFormation"})
		and _gather.Matches({"type": "prop", "variant": "treePine"}),
		"采集认石阵景物/树景物")
	Check(not _gather.Matches({"type": "prop", "variant": "inn"}),
		"建筑不归采集")
	var _provider = DIG_PROVIDER.new()
	var _service := FakeService.new()
	var _cell := Vector2i(4, 4)
	Check(_provider.MatchesGround(_cell, _service), "草地可挖")
	_service.terrains[Vector2i(5, 5)] = MODEL_DEFINE.WATER
	Check(not _provider.MatchesGround(Vector2i(5, 5), _service), "水面不可挖")
	_service.storeRef.cells[Vector2i(6, 6)] = true
	_service.terrains[Vector2i(6, 6)] = MODEL_DEFINE.GRASS
	Check(not _provider.MatchesGround(Vector2i(6, 6), _service), "有物件的格不可挖")
	Check(_provider.InteractGround(_service, _cell, Vector2i(4, 5)), "挖草地返回成功")
	Check(_service.granted.size() == 1, "挖掘发了一次奖励")
	Check(_service.eventsRef.dispatched.size() == 1
		and str((_service.eventsRef.dispatched[0] as Dictionary).get("topic", "")) == "interact.groundDug",
		"挖掘广播 GROUND_DUG")
	var _notesBefore := _service.notes.size()
	Check(_provider.InteractGround(_service, _cell, Vector2i(4, 5)) and _service.granted.size() == 1
		and _service.notes.size() == _notesBefore + 1, "冷却中再挖不发奖只提示")

	# 网关：local 同步；queued 只入队，poll 后解析；重复 request_id 幂等。
	var _calls: Array = []
	var _gateway = INTERACTION_GATEWAY.new()
	_gateway.Setup(func(req: Dictionary) -> Dictionary:
		_calls.append(req)
		return {"ok": true, "requestId": int(req.get("requestId", 0))})
	var _out: Dictionary = _gateway.Submit({"kind": "object", "requestId": 1})
	Check(bool(_out.get("ok", false)) and _calls.size() == 1, "local 模式同步解析")
	_gateway.SetMode(INTERACTION_GATEWAY.MODE_QUEUED)
	var _queued: Dictionary = _gateway.Submit({"kind": "object", "requestId": 2})
	Check(bool(_queued.get("accepted", false)) and _calls.size() == 1, "queued 模式只入队")
	_gateway.Poll()
	Check(_calls.size() == 2 and _gateway.Mode() == INTERACTION_GATEWAY.MODE_QUEUED, "poll 后解析一次")
	var _dup: Dictionary = _gateway.Submit({"kind": "object", "requestId": 2})
	Check(_calls.size() == 2 and bool(_dup.get("queued", true) or _dup.get("duplicate", false)),
		"重复 request_id 不重复执行")
	print("PROBE interaction_provider done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		print("PROBE %s FAIL" % label)
