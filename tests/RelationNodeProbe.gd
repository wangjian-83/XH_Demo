extends SceneTree

## 节点侧探针（relationNear 条件 + approach 走近动作）：
##   1) relationNear 业务条件：按轴 / 比较 / 阈值 / 半径 / 方向 / 指定 NPC 判定，缺 ctx 自然为假；
##   2) NpcCtx 喂近邻关系轴快照（npcRelations / npcRelationsReverse），关系回调无效时为空表；
##   3) approach 动作：走到目标 NPC 的到位距离内站住并面向对方，不发任何情绪事件；
##   4) AIService 世界动作透传 approach，target 为空时从黑板 target.npc 补。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/RelationNodeProbe.gd

const AILOGIC := preload("res://Assets/Scripts/AI/AILogic.gd")
const NPC_BRAIN := preload("res://Assets/Scripts/Adventure/NpcBrain.gd")
const NPC_WORLD := preload("res://Assets/Scripts/Adventure/NpcWorld.gd")
const AISERVICE := preload("res://Assets/Scripts/AI/AIService.gd")

var passCount := 0
var fail := 0
var firstFail := ""
var scanNpcs: Array = []
var firedEvents: Array = []
var faceDir := -99


class FakeAssets:
	func LoadJson(path: String, fallback: Variant = null) -> Variant:
		var _full := "res://Assets/Config/" + str(path)
		if not FileAccess.file_exists(_full):
			return fallback
		var _raw := FileAccess.get_file_as_string(_full)
		if _raw.is_empty():
			return fallback
		return JSON.parse_string(_raw)


class FakeModule:
	var assets: FakeAssets
	func _init(a: FakeAssets) -> void:
		assets = a
	func Assets() -> FakeAssets:
		return assets


class FakeControl:
	var moving := false
	var requested: Array = []
	func IsMoving() -> bool:
		return moving
	func RequestMove(path: Array, _pos: Vector2) -> void:
		requested = path.duplicate()
		moving = true
	func Abort() -> void:
		moving = false
	func Position() -> Vector2:
		return Vector2.ZERO
	func SegmentCells() -> Dictionary:
		return {}
	func CurrentCell() -> Vector2i:
		return Vector2i(-1, -1)
	func Tick(_delta: float) -> void:
		pass


func Check(cond: bool, label: String) -> void:
	if cond:
		passCount += 1
		print("PASS %02d: %s" % [passCount, label])
	else:
		fail += 1
		print("FAIL: %s" % label)
		if firstFail.is_empty():
			firstFail = label


func _initialize() -> void:
	Run()
	Finish()


func Run() -> void:
	TestRelationNearCondition()
	TestCtxRelationFeed()
	TestApproachAction()
	TestApproachServicePassThrough()


# ------------------------------------------------------------------ 1) relationNear 条件

func TestRelationNearCondition() -> void:
	var _actor := {"uid": "probe:a", "name": "a", "side": "neutral", "hp": 1.0, "maxHp": 1.0}
	var _ctx := {
		"npcDists": {"npcB": 3.0, "npcC": 10.0},
		"npcRelations": {"npcB": {"grudge": 35.0}, "npcC": {"grudge": 90.0}},
		"npcRelationsReverse": {"npcB": {"affection": 25.0}},
	}
	Check(AILOGIC.CheckCondition({"check": "relationNear", "axis": "grudge", "compare": "gte",
		"value": 30, "radius": 8}, _actor, _ctx, 0.4),
		"relationNear：3 格内 grudge 35 ≥ 30 → true")
	Check(not AILOGIC.CheckCondition({"check": "relationNear", "axis": "grudge", "compare": "gte",
		"value": 50, "radius": 8}, _actor, _ctx, 0.4),
		"relationNear：50 阈值在 8 格内没人达到 → false")
	Check(AILOGIC.CheckCondition({"check": "relationNear", "axis": "grudge", "compare": "gte",
		"value": 50, "radius": 12}, _actor, _ctx, 0.4),
		"relationNear：放宽到 12 格后 npcC 的 90 达标 → true")
	Check(AILOGIC.CheckCondition({"check": "relationNear", "axis": "affection", "compare": "gte",
		"value": 20, "radius": 8, "direction": "other"}, _actor, _ctx, 0.4),
		"relationNear：direction=other 读对方对我（affection 25）→ true")
	Check(not AILOGIC.CheckCondition({"check": "relationNear", "axis": "affection", "compare": "gte",
		"value": 20, "radius": 8, "direction": "self"}, _actor, _ctx, 0.4),
		"relationNear：direction=self 时同一轴没有值 → false")
	Check(not AILOGIC.CheckCondition({"check": "relationNear", "axis": "grudge", "compare": "gte",
		"value": 30, "radius": 8, "key": "npcC"}, _actor, _ctx, 0.4),
		"relationNear：指定 npcC 但 10 格超出半径 → false")
	Check(AILOGIC.CheckCondition({"check": "relationNear", "axis": "grudge", "compare": "gte",
		"value": 30, "radius": 12, "key": "npcC"}, _actor, _ctx, 0.4),
		"relationNear：指定 npcC 且半径够 → true")
	Check(AILOGIC.CheckCondition({"check": "relationNear", "axis": "grudge", "compare": "gt",
		"value": 34.9, "radius": 8}, _actor, _ctx, 0.4),
		"relationNear：compare=gt 35 > 34.9 → true")
	Check(not AILOGIC.CheckCondition({"check": "relationNear", "axis": "grudge", "compare": "lt",
		"value": 30, "radius": 8}, _actor, _ctx, 0.4),
		"relationNear：compare=lt 35 < 30 → false")
	Check(AILOGIC.CheckCondition({"check": "relationNear", "axis": "grudge", "compare": "lte",
		"value": 35, "radius": 8}, _actor, _ctx, 0.4),
		"relationNear：compare=lte 35 ≤ 35 → true")
	Check(not AILOGIC.CheckCondition({"check": "relationNear", "value": 30}, _actor, _ctx, 0.4),
		"relationNear：空轴 → false")
	Check(not AILOGIC.CheckCondition({"check": "relationNear", "axis": "grudge", "value": 30},
		_actor, {}, 0.4), "relationNear：ctx 缺关系表 → false（安全落空）")
	# writeTarget：命中时把最近命中的身份键写进黑板 target.npc（供后续动作沿用）
	var _bb := {}
	var _ctxBb: Dictionary = _ctx.duplicate(true)
	_ctxBb["bb"] = _bb
	Check(AILOGIC.CheckCondition({"check": "relationNear", "axis": "grudge", "compare": "gte",
		"value": 30, "radius": 12, "writeTarget": true}, _actor, _ctxBb, 0.4),
		"relationNear：writeTarget 命中仍回 true")
	Check(str(_bb.get("target.npc", "")) == "npcB",
		"relationNear：writeTarget 写最近命中对象（%s）" % str(_bb.get("target.npc", "")))
	_bb.clear()
	Check(AILOGIC.CheckCondition({"check": "relationNear", "axis": "grudge", "compare": "gte",
		"value": 50, "radius": 12, "writeTarget": true}, _actor, _ctxBb, 0.4)
		and str(_bb.get("target.npc", "")) == "npcC",
		"relationNear：只 npcC 达标时写 npcC（%s）" % str(_bb.get("target.npc", "")))
	_bb.clear()
	Check(not AILOGIC.CheckCondition({"check": "relationNear", "axis": "grudge", "compare": "gte",
		"value": 200, "radius": 12, "writeTarget": true}, _actor, _ctxBb, 0.4)
		and _bb.is_empty(), "relationNear：没命中不写黑板")


# ------------------------------------------------------------------ 2) ctx 喂关系快照

func TestCtxRelationFeed() -> void:
	var _world = MakeWorld()
	var _brain = NPC_BRAIN.new()
	_brain.Setup(_world)
	var _unit := Unit("me", Vector2i(50, 50), "npcMe")
	scanNpcs = [
		{"id": "me", "cell": Vector2i(50, 50), "dist": 0.0, "angry": false, "variant": "npcMe", "tags": ["npc"]},
		{"id": "other", "cell": Vector2i(52, 50), "dist": 2.0, "angry": false, "variant": "npcB", "tags": ["npc"]},
		{"id": "stranger", "cell": Vector2i(51, 50), "dist": 1.0, "angry": false, "variant": "npcNobody", "tags": ["npc"]},
	]
	_world.RelationValues = func(holder: String, target: String) -> Dictionary:
		if holder == "npcMe" and target == "npcB":
			return {"grudge": 40.0}
		if holder == "npcB" and target == "npcMe":
			return {"affection": 15.0}
		return {}
	var _ctx: Dictionary = _brain.NpcCtx(_unit)
	var _selfMap: Dictionary = _ctx.get("npcRelations", {})
	var _revMap: Dictionary = _ctx.get("npcRelationsReverse", {})
	Check(is_equal_approx(float(((_selfMap.get("npcB", {}) as Dictionary) as Dictionary).get("grudge", -1.0)), 40.0),
		"ctx.npcRelations 喂入 npcB 的 grudge 40（%s）" % str(_selfMap.get("npcB", {})))
	Check(is_equal_approx(float(((_revMap.get("npcB", {}) as Dictionary) as Dictionary).get("affection", -1.0)), 15.0),
		"ctx.npcRelationsReverse 喂入 npcB 的 affection 15（%s）" % str(_revMap.get("npcB", {})))
	Check(not _selfMap.has("npcNobody") and not _revMap.has("npcNobody"),
		"没有关系记录的对象不进关系表（读不建脏条目）")
	# 关系回调无效（库拔掉）时两张表为空，不报错
	_world.RelationValues = Callable()
	var _ctx2: Dictionary = _brain.NpcCtx(_unit)
	Check((_ctx2.get("npcRelations", {}) as Dictionary).is_empty()
		and (_ctx2.get("npcRelationsReverse", {}) as Dictionary).is_empty(),
		"关系回调缺省时两张关系表为空（不出错）")
	# 喂出来的 ctx 直接能判 relationNear
	Check(AILOGIC.CheckCondition({"check": "relationNear", "axis": "grudge", "compare": "gte",
		"value": 30, "radius": 5}, {"uid": "probe:a"}, _ctx, 0.4),
		"ctx 喂完，relationNear 判定 grudge≥30 成立")
	# 怪物/精英观察者：同一份四类扫描 + 关系库（自身身份键 = 名字）
	scanNpcs = [
		{"id": "npc5", "cell": Vector2i(52, 50), "dist": 2.0, "angry": false, "variant": "5", "tags": ["npc"], "kind": "npc"},
		{"id": "m_other", "cell": Vector2i(54, 50), "dist": 4.0, "angry": false, "variant": "1004", "tags": ["monster", "enemy"], "kind": "monster"},
		{"id": "hero", "cell": Vector2i(50, 52), "dist": 2.0, "angry": false, "variant": "1001", "tags": ["player"], "kind": "player"},
	]
	_world.RelationValues = func(holder: String, target: String) -> Dictionary:
		if holder == "1004" and target == "5":
			return {"grudge": 30.0}
		return {}
	var _stepUnit := {"_stepMode": true, "_uid": "probe:mon1",
		"obj": {"id": "monster_1", "name": "白泽", "enemyId": "白泽"}, "row": {},
		"cell": Vector2i(50, 50), "home": Vector2i(50, 50),
		"_rng": RandomNumberGenerator.new()}
	var _stepCtx: Dictionary = _brain.NpcCtx(_stepUnit)
	var _stepRel: Dictionary = _stepCtx.get("npcRelations", {})
	Check(_stepRel.has("5") and is_equal_approx(float(((_stepRel["5"]) as Dictionary).get("grudge", 0.0)), 30.0),
		"怪 ctx：四类快照 + 关系值（自身身份键=名字 白泽 → 5，%s）" % str(_stepRel))
	var _stepDists: Dictionary = _stepCtx.get("npcDists", {})
	Check(_stepDists.has("1001") and _stepDists.has("5") and _stepDists.has("1004"),
		"怪 ctx 距离表含玩家/NPC/怪四类身份（%s）" % str(_stepDists.keys()))
	var _stepHit: Dictionary = _brain.ResolveTargetEntity(_stepUnit, {"targetTags": ["player"], "dist": 8})
	Check(str(_stepHit.get("variant", "")) == "1001",
		"怪动作 targetTags=[player] 解析到受控角色（%s）" % str(_stepHit.get("id", "")))


# ------------------------------------------------------------------ 3) approach 动作

func TestApproachAction() -> void:
	var _world = MakeWorld()
	var _brain = NPC_BRAIN.new()
	_brain.Setup(_world)
	scanNpcs = [
		{"id": "me", "cell": Vector2i(50, 50), "dist": 0.0, "angry": false, "variant": "npcMe"},
		{"id": "t1", "cell": Vector2i(55, 50), "dist": 5.0, "angry": false, "variant": "npcT1"},
	]
	# 远：发起移动，且不发任何情绪事件
	var _far := Unit("me", Vector2i(50, 50), "npcMe")
	var _farCtrl := FakeControl.new()
	_far["control"] = _farCtrl
	_far["aiAction"] = {"action": "approach", "target": "npcT1", "dist": 8, "reach": 2}
	firedEvents.clear()
	faceDir = -99
	_brain.TickNpcApproach(_far)
	Check(not _farCtrl.requested.is_empty(), "approach：距离远时发起移动")
	Check(firedEvents.is_empty(), "approach：不发任何情绪事件")
	# 近：到位后站住并面向对方
	var _near := Unit("me", Vector2i(54, 50), "npcMe")
	var _nearCtrl := FakeControl.new()
	_near["control"] = _nearCtrl
	_near["aiAction"] = {"action": "approach", "target": "npcT1", "dist": 8, "reach": 2}
	firedEvents.clear()
	faceDir = -99
	_brain.TickNpcApproach(_near)
	Check(_nearCtrl.requested.is_empty(), "approach：已在到位距离内不再移动")
	Check(faceDir != -99, "approach：到位后面向对方（方向 %s）" % str(faceDir))
	Check(firedEvents.is_empty(), "approach：到位也不发情绪事件")
	# target 留空且没写 targetTags → 不动（不再隐式默认最近/主角）
	var _auto := Unit("me", Vector2i(50, 50), "npcMe")
	var _autoCtrl := FakeControl.new()
	_auto["control"] = _autoCtrl
	_auto["aiAction"] = {"action": "approach", "dist": 8, "reach": 2}
	firedEvents.clear()
	_brain.TickNpcApproach(_auto)
	Check(_autoCtrl.requested.is_empty(), "approach：target 留空且无类别时不移动（不再默认主角/最近）")
	Check(firedEvents.is_empty(), "approach：无目标也不发情绪事件")
	# targetTags：按类别找最近的匹配对象（四类范围同一份快照）
	scanNpcs = [
		{"id": "me", "cell": Vector2i(50, 50), "dist": 0.0, "angry": false, "variant": "npcMe", "tags": ["npc"]},
		{"id": "t1", "cell": Vector2i(55, 50), "dist": 5.0, "angry": false, "variant": "npcT1", "tags": ["npc"]},
		{"id": "hero", "cell": Vector2i(52, 50), "dist": 2.0, "angry": false, "variant": "5", "name": "剑客", "kind": "player", "tags": ["player"]},
		{"id": "m_far", "cell": Vector2i(58, 50), "dist": 8.0, "angry": false, "variant": "白泽", "name": "白泽", "kind": "monster", "tags": ["monster", "enemy"]},
		{"id": "m_near", "cell": Vector2i(53, 50), "dist": 3.0, "angry": false, "variant": "白泽", "name": "白泽", "kind": "monster", "tags": ["monster", "enemy"]},
	]
	var _tagged := Unit("me", Vector2i(50, 50), "npcMe")
	var _taggedCtrl := FakeControl.new()
	_tagged["control"] = _taggedCtrl
	_tagged["aiAction"] = {"action": "approach", "targetTags": ["player"], "dist": 8, "reach": 1}
	firedEvents.clear()
	_brain.TickNpcApproach(_tagged)
	Check(not _taggedCtrl.requested.is_empty(), "approach：targetTags=[player] 走近最近的玩家角色")
	# 指定身份（同名怪多只）→ 取最近的那只
	var _dupHit: Dictionary = _brain.ResolveTargetEntity(_tagged, {"target": "白泽", "dist": 9})
	Check(str(_dupHit.get("id", "")) == "m_near" and float(_dupHit.get("dist", 99.0)) <= 3.0,
		"指定身份『白泽』同名多只取最近（%s）" % str(_dupHit.get("id", "")))
	var _tagHit: Dictionary = _brain.ResolveTargetEntity(_tagged, {"targetTags": ["monster"], "dist": 9})
	Check(str(_tagHit.get("id", "")) == "m_near", "targetTags=[monster] 取最近匹配（%s）" % str(_tagHit.get("id", "")))
	scanNpcs = [
		{"id": "me", "cell": Vector2i(50, 50), "dist": 0.0, "angry": false, "variant": "npcMe", "tags": ["npc"]},
		{"id": "t1", "cell": Vector2i(55, 50), "dist": 5.0, "angry": false, "variant": "npcT1", "tags": ["npc"]},
	]
	# 指定了半径外的目标 → 不动
	var _miss := Unit("me", Vector2i(50, 50), "npcMe")
	var _missCtrl := FakeControl.new()
	_miss["control"] = _missCtrl
	_miss["aiAction"] = {"action": "approach", "target": "npcT1", "dist": 3, "reach": 2}
	_brain.TickNpcApproach(_miss)
	Check(_missCtrl.requested.is_empty(), "approach：目标在搜索半径外时不移动")
	# 目标类别规整：单字符串/数组都认、转小写去重
	Check(_brain.ScopeTags("Player") == ["player"] and _brain.ScopeTags(["elite", "ENEMY", "elite"]) == ["elite", "enemy"],
		"ScopeTags 规整（%s / %s）" % [str(_brain.ScopeTags("Player")), str(_brain.ScopeTags(["elite", "ENEMY", "elite"]))])
	# 数值参数引用分值：没接情绪层/没该分时回退固定半径
	var _wanderUnit := Unit("wanderer", Vector2i(50, 50), "npcMe")
	var _radiusNoRef: int = _brain.NpcWanderRadius(_wanderUnit, {"radius": 4})
	var _radiusWithRef: int = _brain.NpcWanderRadius(_wanderUnit,
		{"radius": 4, "radiusRef": "emotion.happy", "radiusScale": 0.5})
	Check(_radiusWithRef == _radiusNoRef and _radiusWithRef == 4,
		"wander radiusRef 没该分值/没接情绪层回退固定半径（%d / %d）" % [_radiusNoRef, _radiusWithRef])


# ------------------------------------------------------------------ 4) AIService 透传与 target.npc 回填

func TestApproachServicePassThrough() -> void:
	var _svc = AISERVICE.new()
	Check(_svc.Setup(FakeModule.new(FakeAssets.new())), "AIService.Setup 成功（approach）")
	var _res: Dictionary = _svc.RunActionNode({"action": "approach"},
		{"uid": "probe:a"}, {"bb": {"target.npc": "5"}})
	var _act: Dictionary = _res.get("action", {}) if _res.get("action", null) is Dictionary else {}
	Check(bool(_res.get("success", false)) and str(_act.get("action", "")) == "approach",
		"AIService 透传 approach 世界动作（%s）" % str(_res))
	Check(str(_act.get("target", "")) == "5",
		"approach target 留空时从黑板 target.npc 补（%s）" % str(_act.get("target", "")))
	var _res2: Dictionary = _svc.RunActionNode({"action": "approach", "target": "6"},
		{"uid": "probe:a"}, {"bb": {"target.npc": "5"}})
	var _act2: Dictionary = _res2.get("action", {}) if _res2.get("action", null) is Dictionary else {}
	Check(str(_act2.get("target", "")) == "6", "approach 显式 target 不被黑板覆盖")
	# 写了 targetTags 就按类别，不被黑板 target.npc 覆盖
	var _res3: Dictionary = _svc.RunActionNode({"action": "approach", "targetTags": ["player"]},
		{"uid": "probe:a"}, {"bb": {"target.npc": "5"}})
	var _act3: Dictionary = _res3.get("action", {}) if _res3.get("action", null) is Dictionary else {}
	Check(str(_act3.get("target", "")).is_empty() and (_act3.get("targetTags", []) as Array).has("player"),
		"写了 targetTags 时不被黑板 target.npc 补 target（%s）" % str(_act3))
	# 跟随等世界动作同样从黑板 target.npc 补目标
	var _res4: Dictionary = _svc.RunActionNode({"action": "follow", "stop": 2},
		{"uid": "probe:a"}, {"bb": {"target.npc": "5"}})
	var _act4: Dictionary = _res4.get("action", {}) if _res4.get("action", null) is Dictionary else {}
	Check(str(_act4.get("target", "")) == "5", "follow target 留空时从黑板 target.npc 补（%s）" % str(_act4.get("target", "")))


# ------------------------------------------------------------------ 夹具

func MakeWorld():
	var _world = NPC_WORLD.new()
	_world.rng = RandomNumberGenerator.new()
	_world.rng.seed = 7
	_world.HeroCell = func() -> Vector2i: return Vector2i(80, 80)
	_world.MapSize = func() -> Vector2i: return Vector2i(200, 200)
	_world.path = func(fromCell: Vector2i, toCell: Vector2i) -> Array: return [fromCell, toCell]
	_world.solid = func(_cell: Vector2i) -> bool: return false
	_world.occupied = func(_cell: Vector2i) -> bool: return false
	_world.NowHour = func() -> float: return 12.0
	_world.IsDay = func() -> bool: return true
	_world.items = func() -> Dictionary: return {}
	_world.quests = func() -> Dictionary: return {}
	_world.QuestIds = func() -> Array: return []
	_world.gold = func() -> int: return 0
	_world.talk = func(_payload: Dictionary) -> void: pass
	_world.ViewTier = func(_cell: Vector2i, _wasNear: bool) -> int: return 0
	_world.SetFacing = func(_u: Dictionary, direction: int) -> void: faceDir = direction
	_world.ObjectChildren = func() -> Array: return []
	_world.DrawsInFront = func(_occ: Control, _token: Control) -> bool: return false
	_world.AlphaAt = func(_texture: Texture2D, _drawn: Rect2, _local: Vector2) -> float: return 0.0
	_world.NpcScan = func(_cell: Vector2i, _radius: float) -> Array: return scanNpcs
	_world.PropScan = func(_cell: Vector2i, _radius: float) -> Array: return []
	_world.EmotionEvent = func(payload: Dictionary) -> void: firedEvents.append(payload.duplicate(true))
	return _world


func Unit(id: String, cell: Vector2i, npcId: String) -> Dictionary:
	return {
		"obj": {"id": id, "name": id, "type": "npc", "variant": npcId},
		"row": {"id": npcId}, "token": Control.new(), "sprite": null, "control": null,
		"xrayLayer": Control.new(),
		"cell": cell, "home": cell, "facing": -1,
		"timer": 0.0, "walking": false, "aiPaused": false, "ai": "",
		"aiState": "", "aiKind": "", "aiStateTime": 0.0,
		"aiIdle": 0.0, "aiRepath": 0.0, "aiActLeft": 0.0,
		"aiAction": {}, "gotoTarget": Vector2i(-1, -1),
		"aiPoints": [], "aiPatrolI": 0, "aiPoint": Vector2i(-1, -1),
		"aiRoll": 0.0, "talkFired": false, "actFired": false,
	}


func Finish() -> void:
	print("")
	if not firstFail.is_empty():
		print("first_fail: " + firstFail)
	if fail == 0:
		print("RESULT: ALL PASS (%d)" % passCount)
	else:
		print("RESULT: %d passed, %d failed" % [passCount, fail])
	quit(0 if fail == 0 else 1)
