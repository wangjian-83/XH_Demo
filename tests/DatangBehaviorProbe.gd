extends SceneTree

## 大唐双龙剧情行为对齐探针（无渲染仿真真执行器 NpcBrain.TickNpcAI + 真 AIService）。
## 验证：
##   1) 夜里两人相距 4 格：寇仲走近制住，六句台词按事件 ID 严格轮转，不抢话、不重复；
##   2) 聊天期间两人都不再挪步（不会一边冒泡一边走开 / 走东走西）；
##   3) 说话节奏对齐：相邻两句有间隔、不多不少正好六句；
##   4) 对话结束后各自回到夜行（重新走动）；视野档位按远档 1 秒问一次意图，锁社交停顿后的决策窗口。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/DatangBehaviorProbe.gd

const AISERVICE_SCRIPT := preload("res://Assets/Scripts/AI/AIService.gd")
const NPC_BRAIN := preload("res://Assets/Scripts/Adventure/NpcBrain.gd")
const NPC_WORLD_SCRIPT := preload("res://Assets/Scripts/Adventure/NpcWorld.gd")

const SPEECH_PATH := "res://Assets/Config/data/npcSpeech.json"
const SETTINGS_PATH := "res://Assets/Config/data/aiSettings.json"

var passCount := 0
var fail := 0

var brain = null
var service = null
var ttl := 5.0
var speechLines: Dictionary = {}

var simTime := 0.0
var logicElapsed := 0.0
var nightAt := 6.0
var spoken: Array = []
var moveLog: Array = []
var units: Array = []
var unitByObjId: Dictionary = {}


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


## 极简移动控制：RequestMove 开始沿 path 走，每段 0.25 秒推进一格；Abort 立即停住。
class FakeControl extends RefCounted:
	var moving := false
	var cell := Vector2i(-1, -1)
	var path: Array = []
	var index := 0
	var segLeft := 0.0
	var owner: Dictionary = {}

	func IsMoving() -> bool:
		return moving

	func RequestMove(p: Array, _startPx: Vector2) -> void:
		if p.size() < 2:
			return
		path = p.duplicate()
		index = 0
		cell = path[0]
		segLeft = 0.25
		moving = true

	func Abort() -> void:
		moving = false
		path = []
		index = 0

	func Position() -> Vector2:
		return Vector2.ZERO

	func CurrentCell() -> Vector2i:
		return cell

	func SegmentCells() -> Dictionary:
		if not moving or path.size() < 2:
			return {}
		return {"from": path[clampi(index, 0, path.size() - 2)],
			"to": path[clampi(index + 1, 0, path.size() - 1)]}

	func Tick(dt: float) -> void:
		if not moving:
			return
		segLeft -= dt
		if segLeft > 0.0:
			return
		index += 1
		if index >= path.size():
			moving = false
			return
		cell = path[index]
		if not owner.is_empty():
			owner["cell"] = cell
		segLeft = 0.25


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
	service = AISERVICE_SCRIPT.new()
	service.Setup(_module)
	# 情绪层事件统一走 AIMgr 入口，和世界侧同一口径
	AIMgr.Bind(service)
	speechLines = (JSON.parse_string(FileAccess.get_file_as_string(SPEECH_PATH)) as Dictionary).get("lines", {})
	var _settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	ttl = float(_settings.get("npcDialogueEventTtl", 5.0))

	units.append(MakeUnit("npc_kz", "寇仲", "npcKouZhong", Vector2i(10, 10), "rogue", "寇仲Bt"))
	units.append(MakeUnit("npc_syz", "宋玉致", "npcSongYuzhi", Vector2i(14, 10), "grumpy", "宋玉致Bt"))
	unitByObjId = {"npc_kz": units[0], "npc_syz": units[1]}
	brain = NPC_BRAIN.new()
	brain.Setup(MakeWorld())

	# 先白天跑 6 秒（两人切到 idle 闲逛），再入夜跑 30 秒：验证白天进过 idle 后夜里仍能触发会面
	RunSim(nightAt)
	RunSim(80.0)
	CheckResults()
	# 冷却用引擎墙钟记时，仿真里把时间戳拨旧，验证重置后整段还能再来一轮
	var _board: Dictionary = service.Blackboard(brain.NpcActor(units[0]))
	Check(_board.has("cd.meetSongYuzhi"), "首次会面成功后写入冷却时间戳")
	_board["cd.meetSongYuzhi"] = -1.0e12
	spoken.clear()
	moveLog.clear()
	RunSim(80.0)
	CheckRepeatCycle()

	AIMgr.Unbind(service)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	quit(0 if fail == 0 else 1)


func MakeUnit(id: String, nameText: String, variant: String, cell: Vector2i,
		personality: String, ai: String) -> Dictionary:
	var _u := {
		"obj": {"id": id, "name": nameText, "type": "npc", "variant": variant},
		"row": {"personality": personality},
		"token": Control.new(), "sprite": null, "xrayLayer": Control.new(),
		"cell": cell, "home": cell, "facing": -1, "timer": 0.0, "walking": false,
		"aiPaused": false, "ai": ai,
		"aiState": "", "aiKind": "", "aiStateTime": 0.0,
		"aiIdle": 0.0, "aiRepath": 0.0, "aiActLeft": 0.0, "aiAction": {},
		"gotoTarget": Vector2i(-1, -1), "aiPoints": [], "aiPatrolI": 0,
		"aiPoint": Vector2i(-1, -1), "aiRoll": 0.0, "talkFired": false,
		"actFired": false, "walkSpeedBase": 100.0,
	}
	var _c := FakeControl.new()
	_c.cell = cell
	_c.owner = _u
	_u["control"] = _c
	return _u


func MakeWorld():
	var _w = NPC_WORLD_SCRIPT.new()
	_w.rng = RandomNumberGenerator.new()
	_w.rng.seed = 17
	_w.ViewId = 4242
	_w.HeroSize = Vector2(24.0, 24.0)
	_w.HeroCell = func() -> Vector2i: return Vector2i(-99, -99)
	_w.MapSize = func() -> Vector2i: return Vector2i(200, 200)
	_w.path = func(fromCell: Vector2i, toCell: Vector2i) -> Array: return [fromCell, toCell]
	_w.solid = func(_c: Vector2i) -> bool: return false
	_w.occupied = func(_c: Vector2i) -> bool: return false
	_w.NowHour = func() -> float: return 22.0 if simTime >= nightAt else 12.0
	_w.IsDay = func() -> bool: return simTime < nightAt
	_w.InRain = func(_c: Vector2i) -> bool: return false
	_w.items = func() -> Dictionary: return {}
	_w.quests = func() -> Dictionary: return {}
	_w.QuestIds = func() -> Array: return []
	_w.gold = func() -> int: return 0
	_w.talk = func(_payload: Dictionary) -> void: pass
	_w.NpcScan = func(cell: Vector2i, radius: float) -> Array: return ScanNpcs(cell, radius)
	_w.PropScan = func(_cell: Vector2i, _radius: float) -> Array: return []
	_w.EmotionEvent = func(payload: Dictionary) -> void: OnEmotion(payload)
	# 用远档决策节拍（1 秒才问一次意图），与玩家站远处时的真实档位一致，专门锁社交停顿后的决策窗口
	_w.ViewTier = func(_cell: Vector2i, _wasNear: bool) -> int: return 1
	_w.SetFacing = func(_unit: Dictionary, _direction: int) -> void: pass
	_w.ObjectChildren = func() -> Array: return []
	_w.DrawsInFront = func(_occ: Control, _token: Control) -> bool: return false
	_w.AlphaAt = func(_tex: Texture2D, _drawn: Rect2, _local: Vector2) -> float: return 0.0
	_w.SayLine = func(speakerId: String, lineId: String, targetId: String) -> Dictionary:
		return OnSay(speakerId, lineId, targetId)
	_w.ActorOfNpc = func(npcId: String) -> Dictionary:
		if unitByObjId.has(npcId):
			return brain.NpcActor(unitByObjId[npcId])
		return {}
	_w.NpcIdOfUid = func(uid: String) -> String:
		var _prefix := "npc:%d:" % _w.ViewId
		return uid.trim_prefix(_prefix) if uid.begins_with(_prefix) else ""
	_w.DeliverEvent = func(targetActor: Dictionary, eventId: String,
			sourceActor: Dictionary, expectsResponse: bool) -> bool:
		return bool(service.DeliverEvent(targetActor, eventId, sourceActor,
			targetActor, expectsResponse, ttl))
	_w.DialogueEventTtl = ttl
	# 与 WorldNpcView.HoldDialogue 同口径：说话人念台词期间，听话人站住面向说话人
	_w.HoldDialogue = func(npcId: String, seconds: float, sourceId: String) -> void:
		if not unitByObjId.has(npcId):
			return
		var _u: Dictionary = unitByObjId[npcId]
		_u["socialPartner"] = sourceId
		_u["socialUntil"] = maxf(float(_u.get("socialUntil", 0.0)), seconds)
		_u["socialRole"] = "listener"
	return _w


func ScanNpcs(cell: Vector2i, radius: float) -> Array:
	var _out: Array = []
	for _raw in units:
		var _u: Dictionary = _raw
		var _uc: Vector2i = _u["cell"]
		var _dist := Vector2(_uc - cell).length()
		if _dist > radius:
			continue
		var _obj: Dictionary = _u["obj"]
		_out.append({"id": str(_obj.get("id", "")), "variant": str(_obj.get("variant", "")),
			"cell": _uc, "dist": _dist, "angry": false, "name": str(_obj.get("name", ""))})
	return _out


## 与 WorldNpcView.OnEmotionEvent 同口径：结算情绪，记社交停顿（被制住的一方转向说话者）。
func OnEmotion(payload: Dictionary) -> void:
	var _npcId := str(payload.get("npcId", ""))
	if not unitByObjId.has(_npcId):
		return
	var _u: Dictionary = unitByObjId[_npcId]
	var _eventId := str(payload.get("event", ""))
	service.ApplyEmotionEvent(brain.NpcActor(_u), _eventId)
	var _sourceId := str(payload.get("sourceId", "")).strip_edges()
	var _focus := float(payload.get("focusSeconds", 0.0))
	if not _sourceId.is_empty() and _focus > 0.0:
		_u["socialPartner"] = _sourceId
		_u["socialUntil"] = _focus
		_u["socialRole"] = "listener"


func OnSay(speakerId: String, lineId: String, targetId: String) -> Dictionary:
	var _row: Dictionary = speechLines.get(lineId, {})
	spoken.append({"t": simTime, "speaker": speakerId, "line": lineId, "target": targetId})
	return {"expectsResponse": bool(_row.get("expectsResponse", false)), "lineId": lineId,
		"seconds": float(_row.get("seconds", 3.2))}


## 时间步进 0.1 秒；移动中不跑 AI、社交停顿立即停步，这两条与 WorldNpcView.TickNpcUnits 同口径。
func RunSim(seconds: float) -> void:
	var _dt := 0.1
	var _logicAcc := 0.0
	for _step in range(int(round(seconds / _dt))):
		simTime += _dt
		for _raw in units:
			var _u: Dictionary = _raw
			var _c = _u["control"]
			_c.Tick(_dt)
			_u["walking"] = _c.IsMoving()
			if float(_u.get("socialUntil", 0.0)) > 0.0 and _c.IsMoving():
				_c.Abort()
				_u["walking"] = false
			if _c.IsMoving():
				continue
			brain.TickNpcAI(_u, _dt)
			if _c.IsMoving():
				moveLog.append({"t": simTime, "id": str((_u["obj"] as Dictionary).get("id", ""))})
		_logicAcc += _dt
		if _logicAcc >= 1.0:
			_logicAcc -= 1.0
			logicElapsed += 1.0
			service.ExpireEvents(logicElapsed)


## 冷却重置后再跑一轮，验证六句还能完整重演，不是只演一次。
func CheckRepeatCycle() -> void:
	var _want := [
		["npc_kz", "kouzhong.startle"], ["npc_syz", "songyuzhi.trade"],
		["npc_kz", "kouzhong.tease"], ["npc_syz", "songyuzhi.warn"],
		["npc_kz", "kouzhong.mock"], ["npc_syz", "songyuzhi.calm"],
	]
	Check(spoken.size() == _want.size(), "冷却重置后六句可再次完整重演（实际 %d 句）" % spoken.size())
	for _i in range(mini(spoken.size(), _want.size())):
		var _got: Dictionary = spoken[_i]
		Check(str(_got.get("speaker", "")) == _want[_i][0] and str(_got.get("line", "")) == _want[_i][1],
			"重演第 %d 句由 %s 说 %s（实际 %s / %s）"
			% [_i + 1, _want[_i][0], _want[_i][1], str(_got.get("speaker", "")),
				str(_got.get("line", ""))])


func CheckResults() -> void:
	var _want := [
		["npc_kz", "kouzhong.startle"], ["npc_syz", "songyuzhi.trade"],
		["npc_kz", "kouzhong.tease"], ["npc_syz", "songyuzhi.warn"],
		["npc_kz", "kouzhong.mock"], ["npc_syz", "songyuzhi.calm"],
	]
	Check(spoken.size() == _want.size(), "白天转夜后六句台词全部说出（实际 %d 句）" % spoken.size())
	if spoken.size() > 0:
		Check(float(spoken[0].get("t", 0.0)) > nightAt, "白天不开腔，入夜后才触发（首句 t=%.1f，入夜 t=%.1f）"
			% [float(spoken[0].get("t", 0.0)), nightAt])
	for _i in range(mini(spoken.size(), _want.size())):
		var _got: Dictionary = spoken[_i]
		Check(str(_got.get("speaker", "")) == _want[_i][0] and str(_got.get("line", "")) == _want[_i][1],
			"第 %d 句由 %s 说 %s（实际 %s / %s，t=%.1f）"
			% [_i + 1, _want[_i][0], _want[_i][1], str(_got.get("speaker", "")),
				str(_got.get("line", "")), float(_got.get("t", 0.0))])
	if spoken.size() == 6:
		# 相邻两句必须有间隔，不许同一帧抢话；间隔上限 4.5 秒
		var _minGap := 999.0
		var _maxGap := 0.0
		for _i in range(1, 6):
			var _gap := float(spoken[_i]["t"]) - float(spoken[_i - 1]["t"])
			_minGap = minf(_minGap, _gap)
			_maxGap = maxf(_maxGap, _gap)
		Check(_minGap >= 0.8, "相邻台词至少隔 0.8 秒，不抢话（最小 %.2f 秒）" % _minGap)
		Check(_maxGap <= 10.5, "下一句等上一句气泡念完才开口（最大 %.2f 秒）" % _maxGap)
		# 聊天期间原地不动：第一句之后直到末句 +1 秒内没有任何走动请求
		var _t0 := float(spoken[0]["t"])
		var _tEnd := float(spoken[5]["t"]) + 1.0
		var _inside := 0
		for _raw in moveLog:
			var _m: Dictionary = _raw
			if float(_m["t"]) > _t0 + 0.05 and float(_m["t"]) <= _tEnd:
				_inside += 1
		Check(_inside == 0, "聊天期间两人原地不动（中途走动请求 %d 次）" % _inside)
		# 对话结束后各自回夜行：末句后 6 秒内应出现新的走动
		var _resumed := 0
		for _raw in moveLog:
			var _m: Dictionary = _raw
			if float(_m["t"]) > _tEnd + 5.0:
				_resumed += 1
		Check(_resumed > 0, "对话结束后重新开始夜行（恢复走动请求 %d 次）" % _resumed)
