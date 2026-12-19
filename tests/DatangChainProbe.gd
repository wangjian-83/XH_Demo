extends SceneTree

## 大唐双龙传剧情链探针：六句台词按事件 ID 逐句轮转，制住动作参数正确。
const AISERVICE_SCRIPT := preload("res://Assets/Scripts/AI/AIService.gd")

var passCount := 0
var fail := 0

class FakeAssets extends RefCounted:
	func LoadJson(path: String, fallback: Variant = null) -> Variant:
		var _full := "res://Assets/Config/" + str(path)
		if not FileAccess.file_exists(_full):
			return fallback
		return JSON.parse_string(FileAccess.get_file_as_string(_full))

class FakeModule extends RefCounted:
	var assets = null
	func Assets():
		return assets

func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("PASS ", label)
	else:
		fail += 1
		printerr("FAIL ", label)

func _initialize() -> void:
	var _module := FakeModule.new()
	_module.assets = FakeAssets.new()
	var _service = AISERVICE_SCRIPT.new()
	_service.Setup(_module)
	var _kz := {"uid": "probe:kz", "name": "寇仲", "side": "neutral", "ai": "寇仲Bt",
		"personality": "rogue", "hp": 1.0, "maxHp": 1.0}
	var _syz := {"uid": "probe:syz", "name": "宋玉致", "side": "neutral", "ai": "宋玉致Bt",
		"personality": "grumpy", "hp": 1.0, "maxHp": 1.0}
	# 1) 寇仲夜行遇宋玉致 → perform/subdue，带第一句台词与 insult
	var _ctx := {"isDay": false, "isNight": true, "stateTime": 0.0, "roll": 0.5,
		"npcDists": {"npcSongYuzhi": 3.0}, "npcDist": 3.0, "selfState": ""}
	var _first: Dictionary = _service.ChooseIntent(_kz, _ctx)
	var _act: Dictionary = _first.get("action", {})
	Check(str(_first.get("state", "")) == "subdue", "寇仲遇宋玉致 → 状态 subdue")
	Check(str(_act.get("action", "")) == "perform" and str(_act.get("type", "")) == "subdue",
		"动作是 perform(type=subdue)")
	Check(str(_act.get("anim", "")) == "subdue", "表现 key = subdue")
	Check(str(_act.get("line", "")) == "kouzhong.startle", "第一句 = kouzhong.startle")
	Check(str(_act.get("event", "")) == "insult", "目标情绪包 = insult")
	# 2) 六句台词链按事件 ID 逐句轮转
	var _chain := [
		["宋玉致Bt", "kouzhong.startle", "songyuzhi.trade", "reply1"],
		["寇仲Bt", "songyuzhi.trade", "kouzhong.tease", "reply1"],
		["宋玉致Bt", "kouzhong.tease", "songyuzhi.warn", "reply2"],
		["寇仲Bt", "songyuzhi.warn", "kouzhong.mock", "reply2"],
		["宋玉致Bt", "kouzhong.mock", "songyuzhi.calm", "reply3"],
	]
	for _step in _chain:
		var _actor := _kz if str(_step[0]) == "寇仲Bt" else _syz
		_service.DeliverEvent(_actor, str(_step[1]), {"uid": "probe:src"}, _actor, true, 5.0)
		var _reply: Dictionary = _service.ChooseIntent(_actor, {"isDay": false, "isNight": true})
		_service.ConsumeEvent(_actor)
		var _a: Dictionary = _reply.get("action", {})
		Check(str(_reply.get("state", "")) == str(_step[3])
			and str(_a.get("action", "")) == "say" and str(_a.get("line", "")) == str(_step[2]),
			"%s 收到 %s → 说 %s（state=%s）" % [str(_step[0]), str(_step[1]), str(_step[2]),
				str(_reply.get("state", ""))])
	# 3) 台词表里前五条期待回应，最后一条收场
	var _lines: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://Assets/Config/data/npcSpeech.json")).get("lines", {})
	for _lid in ["kouzhong.startle", "songyuzhi.trade", "kouzhong.tease", "songyuzhi.warn", "kouzhong.mock"]:
		Check(bool((_lines.get(_lid, {}) as Dictionary).get("expectsResponse", false)),
			"台词 %s 期待回应" % _lid)
	Check(not bool((_lines.get("songyuzhi.calm", {}) as Dictionary).get("expectsResponse", true)),
		"台词 songyuzhi.calm 不期待回应（收场）")
	# 4) 关联：NPC 行 ai 引用两棵 BT；随机地图模板 world.json 的组里有这两个 NPC
	var _npcs: Array = JSON.parse_string(FileAccess.get_file_as_string(
		"res://Assets/Config/data/npcs.json"))
	var _npcAi := {}
	for _row in _npcs:
		if _row is Dictionary:
			_npcAi[str((_row as Dictionary).get("id", ""))] = str((_row as Dictionary).get("ai", ""))
	Check(str(_npcAi.get("npcKouZhong", "")) == "寇仲Bt", "npcs.json 寇仲 ai 引用 寇仲Bt")
	Check(str(_npcAi.get("npcSongYuzhi", "")) == "宋玉致Bt", "npcs.json 宋玉致 ai 引用 宋玉致Bt")
	var _world: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://Assets/Resources/MapData/world.json"))
	var _inGroup: Array = []
	for _raw in (_world.get("groups", []) as Array):
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == "grp_datatang":
			for _el in ((_raw as Dictionary).get("elements", []) as Array):
				if _el is Dictionary and str((_el as Dictionary).get("kind", "")) == "npc":
					_inGroup.append(str((_el as Dictionary).get("npc", "")))
	Check(_inGroup.has("npcKouZhong") and _inGroup.has("npcSongYuzhi"),
		"world.json 的 grp_datatang 里放了寇仲/宋玉致（%s）" % str(_inGroup))
	# 5) 事件过期时钟：ExpireEvents 的参数要写进成员时钟；世界跑过 10 秒后投递的事件仍按 10+ttl 到期
	var _svc2 = AISERVICE_SCRIPT.new()
	_svc2.Setup(_module)
	_svc2.ExpireEvents(10.0)
	var _ta := {"uid": "probe:ta", "name": "a", "side": "neutral"}
	var _tb := {"uid": "probe:tb", "name": "b", "side": "neutral"}
	_svc2.DeliverEvent(_tb, "greet", _ta, _tb, true, 5.0)
	Check(is_equal_approx(float(_svc2.Blackboard(_tb).get("event.expiresAt", -1.0)), 15.0),
		"到期时刻 = 世界秒 10 + ttl 5（实际 %s）" % str(_svc2.Blackboard(_tb).get("event.expiresAt", -1.0)))
	_svc2.ExpireEvents(14.0)
	Check(_svc2.PendingEventId(_tb) == "greet", "到期前仍在（14 < 15）")
	_svc2.ExpireEvents(15.0)
	Check(_svc2.PendingEventId(_tb) == "", "到点过期清掉（15 >= 15）")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	quit(0 if fail == 0 else 1)
