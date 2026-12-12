extends Node

## 地面怪行为树（monsterGuardBt.json）转阶段探针：直接问 AI 服务要意图，按 ctx 断言阶段切换。
## 口径：距离一律按格（欧氏）；actorNear/actorFar 看当前目标，chaseFar 看追逐起点到目标，
## homeNear 看回家目标（有追逐起点时是起点，否则出生格）；阶段用只读的 self.state 复现。
##
## 用法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/MonsterAiProbe.tscn

const TREE := "monsterGuardBt"
const HERO_TREE := "enemyHeroBt"

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	if not await Kernel.Boot():
		Check(false, "boot", "boot failed")
		Finish()
		return
	var _service = AIMgr.Instance
	var _tree: Dictionary = _service.LoadTree(TREE)
	Check(not _tree.is_empty(), "aTreeLoaded", "monsterGuardBt.json 没读到或格式不对")
	if _tree.is_empty():
		Finish()
		return
	Check(str(_tree.get("type", "")) == "behaviorTree", "bIsBt", str(_tree.get("type")))
	# 1) 待机：初始状态是 guard，动作是 wait；站 3 秒转闲逛。
	var _wait: Dictionary = Intent("probe:monster:1", 9999.0, 0.0, 0.0)
	Check(str(_wait.get("state", "")) == "guard", "cStateGuard", str(_wait.get("state")))
	Check(ActionKind(_wait) == "wait", "dGuardActionWait", ActionKind(_wait))
	var _wander: Dictionary = Intent("probe:monster:1", 9999.0, 0.0, 3.0)
	Check(str(_wander.get("state", "")) == "patrol", "eStatePatrol", str(_wander.get("state")))
	Check(ActionKind(_wander) == "wander", "fPatrolActionWander", ActionKind(_wander))
	var _wanderAction: Dictionary = _wander.get("action", {})
	Check(_wanderAction.has("radius") and _wanderAction.has("pause") and _wanderAction.has("speed"),
		"gWanderHasParams", str(_wanderAction.keys()))
	# 2) 同一条命：主角进视野（5 格）转追踪，贴到 1 格转交战。
	var _chase: Dictionary = Intent("probe:monster:1", 5.0, 4.0, 3.0)
	Check(str(_chase.get("state", "")) == "chase", "hStateChase", str(_chase.get("state")))
	Check(ActionKind(_chase) == "chase", "iChaseActionChase", ActionKind(_chase))
	var _chaseAction: Dictionary = _chase.get("action", {})
	Check(_chaseAction.has("stop") and _chaseAction.has("repath"),
		"jChaseHasParams", str(_chaseAction.keys()))
	var _engage: Dictionary = Intent("probe:monster:1", 1.0, 4.0, 4.0)
	Check(str(_engage.get("state", "")) == "engage", "kStateEngage", str(_engage.get("state")))
	Check(ActionKind(_engage) == "engage", "lEngageActionEngage", ActionKind(_engage))
	# 3) 主角退开 3 格：交战转回追踪（actorFar 1.6）。
	var _backChase: Dictionary = Intent("probe:monster:1", 3.0, 4.0, 5.0)
	Check(str(_backChase.get("state", "")) == "chase", "mEngageBackChase",
		str(_backChase.get("state")))
	# 4) 追丢（目标离追逐起点 15 格，超过 14）：转回家；到出生格（homeDist 0.5）转闲逛。
	var _homeward: Dictionary = Intent("probe:monster:1", 9.0, 4.0, 6.0, 15.0)
	Check(str(_homeward.get("state", "")) == "return", "nStateReturn", str(_homeward.get("state")))
	Check(ActionKind(_homeward) == "home", "oReturnActionHome", ActionKind(_homeward))
	var _backPatrol: Dictionary = Intent("probe:monster:1", 11.0, 0.5, 7.0)
	Check(str(_backPatrol.get("state", "")) == "patrol", "pHomeBackPatrol",
		str(_backPatrol.get("state")))
	# 5) 出生时主角就在视野里：guard 直接跳追踪（不掉进"先站两秒"的闲逛）。
	var _fresh: Dictionary = Intent("probe:monster:2", 5.0, 0.0, 0.0)
	Check(str(_fresh.get("state", "")) == "chase", "qGuardSeesChase", str(_fresh.get("state")))
	# 5.5) 关注圈：8 格先进警戒，停在原地盯住；离开 10 格回待机；再进仇恨圈才追。
	var _alert: Dictionary = Intent("probe:monster:4", 8.0, 0.0, 0.0)
	Check(str(_alert.get("state", "")) == "alert", "q2StateAlert", str(_alert.get("state")))
	Check(ActionKind(_alert) == "face", "q3AlertActionFace", ActionKind(_alert))
	var _alertHold: Dictionary = Intent("probe:monster:4", 8.0, 0.0, 1.0)
	Check(str(_alertHold.get("state", "")) == "alert", "q4AlertHolds",
		str(_alertHold.get("state")))
	var _leaveAlert: Dictionary = Intent("probe:monster:4", 11.0, 0.0, 2.0)
	Check(str(_leaveAlert.get("state", "")) == "guard", "q5AlertLeaveGuard",
		str(_leaveAlert.get("state")))
	var _alert2: Dictionary = Intent("probe:monster:5", 8.0, 0.0, 0.0)
	var _chase2: Dictionary = Intent("probe:monster:5", 5.0, 0.0, 1.0)
	Check(str(_alert2.get("state", "")) == "alert"
		and str(_chase2.get("state", "")) == "chase", "q6AlertAggroChase",
		"%s -> %s" % [str(_alert2.get("state", "")), str(_chase2.get("state", ""))])
	# 6) ctx 没给距离（世界侧缺数据）：actorFar 不成立，追击不误判成追丢。
	var _chasing: Dictionary = Intent("probe:monster:3", 5.0, 0.0, 0.0)
	Check(str(_chasing.get("state", "")) == "chase", "rGuardSeesChase",
		str(_chasing.get("state")))
	var _keep: Dictionary = IntentWithoutDistance("probe:monster:3")
	Check(str(_keep.get("state", "")) == "chase", "sMissingDistanceKeepsChase",
		str(_keep.get("state")))
	TestWorldBt()
	TestEnemyHeroTree()
	TestLifeConditions()
	Finish()


## 世界侧行为树：叶子节点 id 当状态 id，动作原样透传给执行器。
func TestWorldBt() -> void:
	var _definition := {
		"version": 1,
		"type": "behaviorTree",
		"id": "probeWorldBt",
		"tree": {"root": {"id": "root", "type": "selector", "props": {}, "children": [
			{"id": "seeHero", "type": "sequence", "props": {}, "children": [
				{"id": "condHeroNear", "type": "condition",
					"props": {"check": "actorNear", "value": 6}},
				{"id": "leafChase", "type": "action",
					"props": {"action": "chase", "speed": 130}},
			]},
			{"id": "leafWander", "type": "action",
				"props": {"action": "wander", "radius": 3}},
		]}},
	}
	var _near := BtIntent(_definition, 5.0)
	Check(str(_near.get("state", "")) == "leafChase", "tBtNearStateLeaf",
		str(_near.get("state")))
	var _nearAction: Dictionary = _near.get("action", {})
	Check(str(_nearAction.get("action", "")) == "chase" and float(_nearAction.get("speed", 0.0)) == 130.0,
		"uBtNearActionPassthrough", str(_nearAction))
	var _far := BtIntent(_definition, 12.0)
	Check(str(_far.get("state", "")) == "leafWander", "vBtFarStateLeaf",
		str(_far.get("state")))
	var _farAction: Dictionary = _far.get("action", {})
	Check(str(_farAction.get("action", "")) == "wander" and _farAction.has("radius"),
		"wBtFarActionWander", str(_farAction))
	# 待机叶子也要出意图（执行器靠它站住）；未登记动作要整条落空。
	var _waitTree := {
		"version": 1, "type": "behaviorTree", "id": "probeWait",
		"tree": {"root": {"id": "leafWait", "type": "action", "props": {"action": "wait"}}},
	}
	var _waitIntent := BtIntent(_waitTree, 5.0)
	Check(str(_waitIntent.get("state", "")) == "leafWait"
		and str((_waitIntent.get("action", {}) as Dictionary).get("action", "")) == "wait",
		"xBtWaitLeafIntent", str(_waitIntent))
	var _badTree := {
		"version": 1, "type": "behaviorTree", "id": "probeBad",
		"tree": {"root": {"id": "leafBad", "type": "action", "props": {"action": "dance"}}},
	}
	var _badIntent := BtIntent(_badTree, 5.0)
	Check(_badIntent.is_empty(), "yBtUnknownActionEmpty", str(_badIntent))


## 精英英雄树：共用战斗子树 + 待机/巡逻/工作日常线。
func TestEnemyHeroTree() -> void:
	var _tree: Dictionary = AIMgr.Instance.LoadTree(HERO_TREE)
	Check(not _tree.is_empty(), "heroATreeLoaded", HERO_TREE)
	if _tree.is_empty():
		return
	var _guard: Dictionary = Intent("probe:hero:1", 9999.0, 0.0, 0.0, 0.0, HERO_TREE)
	Check(str(_guard.get("state", "")) == "guard" and ActionKind(_guard) == "wait",
		"heroBGuard", str(_guard.get("state")))
	var _patrol: Dictionary = Intent("probe:hero:1", 9999.0, 0.0, 3.0, 0.0, HERO_TREE)
	Check(str(_patrol.get("state", "")) == "patrol" and ActionKind(_patrol) == "wander",
		"heroCPatrol", str(_patrol.get("state")))
	var _work: Dictionary = Intent("probe:hero:1", 9999.0, 0.0, 7.0, 0.0, HERO_TREE)
	Check(str(_work.get("state", "")) == "work" and ActionKind(_work) == "work",
		"heroDWork", str(_work.get("state")))
	var _backGuard: Dictionary = Intent("probe:hero:1", 9999.0, 0.0, 6.0, 0.0, HERO_TREE)
	Check(str(_backGuard.get("state", "")) == "guard", "heroEWorkGuard",
		str(_backGuard.get("state")))
	# 第二只：待机→巡逻→工作，工作中进关注圈警戒、进仇恨圈追、起点超 14 回家。
	Intent("probe:hero:2", 9999.0, 0.0, 0.0, 0.0, HERO_TREE)
	Intent("probe:hero:2", 9999.0, 0.0, 3.0, 0.0, HERO_TREE)
	var _h2Work: Dictionary = Intent("probe:hero:2", 9999.0, 0.0, 7.0, 0.0, HERO_TREE)
	Check(str(_h2Work.get("state", "")) == "work", "heroFWorkReady",
		str(_h2Work.get("state")))
	var _alert: Dictionary = Intent("probe:hero:2", 8.0, 0.0, 1.0, 0.0, HERO_TREE)
	Check(str(_alert.get("state", "")) == "alert" and ActionKind(_alert) == "face",
		"heroGWorkAlert", str(_alert.get("state")))
	var _chase: Dictionary = Intent("probe:hero:2", 5.0, 0.0, 2.0, 0.0, HERO_TREE)
	Check(str(_chase.get("state", "")) == "chase", "heroHAlertChase",
		str(_chase.get("state")))
	var _homeward: Dictionary = Intent("probe:hero:2", 9.0, 4.0, 3.0, 15.0, HERO_TREE)
	Check(str(_homeward.get("state", "")) == "return" and ActionKind(_homeward) == "home",
		"heroIChaseReturn", str(_homeward.get("state")))


## 生活条件：pointNear / isDay / hour_gt 真正参与选枝。
func TestLifeConditions() -> void:
	var _pointTree := {
		"id": "probePoint", "type": "behaviorTree",
		"tree": {"root": {"id": "root", "type": "selector", "props": {}, "children": [
			{"id": "atPoint", "type": "sequence", "props": {}, "children": [
				{"id": "condPoint", "type": "condition",
					"props": {"check": "pointNear", "value": 1}},
				{"id": "leafArrive", "type": "action", "props": {"action": "wait"}},
			]},
			{"id": "leafKeep", "type": "action", "props": {"action": "wander"}},
		]}},
	}
	var _arrived := BtIntentWith(_pointTree, {"pointDist": 0.5})
	Check(str(_arrived.get("state", "")) == "leafArrive", "pointNear: 到了选到达枝",
		str(_arrived.get("state")))
	var _away := BtIntentWith(_pointTree, {"pointDist": 5.0})
	Check(str(_away.get("state", "")) == "leafKeep", "pointNear: 没到选继续枝",
		str(_away.get("state")))

	var _dayTree := {
		"id": "probeDay", "type": "behaviorTree",
		"tree": {"root": {"id": "root", "type": "selector", "props": {}, "children": [
			{"id": "dayBranch", "type": "sequence", "props": {}, "children": [
				{"id": "condDay", "type": "condition", "props": {"check": "isDay"}},
				{"id": "leafDay", "type": "action", "props": {"action": "wander"}},
			]},
			{"id": "leafNight", "type": "action", "props": {"action": "wait"}},
		]}},
	}
	var _day := BtIntentWith(_dayTree, {"isDay": true})
	Check(str(_day.get("state", "")) == "leafDay", "isDay: 白天走日枝", str(_day.get("state")))
	var _night := BtIntentWith(_dayTree, {"isDay": false})
	Check(str(_night.get("state", "")) == "leafNight", "isDay: 夜里落夜枝",
		str(_night.get("state")))

	var _hourTree := {
		"id": "probeHour", "type": "behaviorTree",
		"tree": {"root": {"id": "root", "type": "selector", "props": {}, "children": [
			{"id": "lateBranch", "type": "sequence", "props": {}, "children": [
				{"id": "condHour", "type": "condition",
					"props": {"check": "gt", "left": "hour", "value": 12}},
				{"id": "leafLate", "type": "action", "props": {"action": "wander"}},
			]},
			{"id": "leafEarly", "type": "action", "props": {"action": "wait"}},
		]}},
	}
	var _late := BtIntentWith(_hourTree, {"hour": 18.0})
	Check(str(_late.get("state", "")) == "leafLate", "hour_gt: 18 点走晚枝",
		str(_late.get("state")))
	var _early := BtIntentWith(_hourTree, {"hour": 6.0})
	Check(str(_early.get("state", "")) == "leafEarly", "hour_gt: 6 点走早枝",
		str(_early.get("state")))


func BtIntent(definition: Dictionary, actorDist: float) -> Dictionary:
	return BtIntentWith(definition, {"actorDist": actorDist})


## 用一份 ctx 覆盖值跑 inline 图：生活条件（点位/昼夜/小时）都从这里喂。
func BtIntentWith(definition: Dictionary, overrides: Dictionary) -> Dictionary:
	var _ctx := {
		"round": 0,
		"actorDist": 10.0,
		"chaseDist": 0.0,
		"homeDist": 0.0,
		"pointDist": 9999.0,
		"hour": 12.0,
		"isDay": true,
		"stateTime": 0.0,
		"enemies": [],
		"allies": [],
		"data": null,
	}
	for _key in overrides.keys():
		_ctx[_key] = overrides[_key]
	var _actor := {
		"uid": "probe:bt:1", "name": "npc", "side": "neutral", "ai": "probeWorldBt",
		"hp": 1.0, "maxHp": 1.0,
	}
	var _reply = AIMgr.Instance.ChooseIntentFromTree(_actor, _ctx, definition)
	return _reply if _reply is Dictionary else {}


## 单位上一拍的对外状态名（= 执行器每拍照镜子进 ctx.selfState 的那份）。
## 守卫式图靠 self.state 判“我现在在哪个阶段”，不回喂就永远走第一支。
var selfState: Dictionary = {}


func Intent(uid: String, actorDist: float, homeDist: float, stateTime: float,
		chaseDist := 0.0, treeId := TREE) -> Dictionary:
	var _ctx := {
		"round": 0,
		"actorDist": actorDist,
		"chaseDist": chaseDist,
		"homeDist": homeDist,
		"stateTime": stateTime,
		"selfState": str(selfState.get(uid, "")),
		"enemies": [],
		"allies": [],
		"data": null,
	}
	return Ask(uid, _ctx, treeId)


func IntentWithoutDistance(uid: String) -> Dictionary:
	var _ctx := {
		"round": 0,
		"stateTime": 4.0,
		"selfState": str(selfState.get(uid, "")),
		"enemies": [],
		"allies": [],
		"data": null,
	}
	return Ask(uid, _ctx)


func Ask(uid: String, ctx: Dictionary, treeId := TREE) -> Dictionary:
	var _actor := {
		"uid": uid, "name": "monster", "side": "enemy", "ai": treeId,
		"hp": 1.0, "maxHp": 1.0,
	}
	var _reply = AIMgr.Instance.ChooseIntent(_actor, ctx)
	var _intent: Dictionary = _reply if _reply is Dictionary else {}
	# 与执行器同口径：本拍产出的状态名留到下一拍当 self.state 用。
	selfState[uid] = str(_intent.get("state", ""))
	return _intent


func ActionKind(reply: Dictionary) -> String:
	var _action: Variant = reply.get("action", {})
	if _action is Dictionary:
		return str((_action as Dictionary).get("action", ""))
	return ""


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("PROBE %s FAIL%s" % [label, "" if detail.is_empty() else ": " + detail])


func Finish() -> void:
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
