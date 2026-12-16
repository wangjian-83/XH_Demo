extends SceneTree

## AI 图机制冒烟：黑板（set/add/bb_*）+ 子树 + 结构节点。
## 用假 module/assets 喂图定义，不读盘，不依赖 Kernel；只测 AIService 的图执行语义。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/AiGraphsProbe.gd

const AISERVICE_SCRIPT := preload("res://Assets/Scripts/AI/AIService.gd")

var passCount := 0
var fail := 0
var firstFail := ""
var service = null
var assets = null


class FakeAssets extends RefCounted:
	var trees: Dictionary = {}

	func LoadJson(path: String, fallback: Variant = null) -> Variant:
		var _id := path.get_file().get_basename()
		if trees.has(_id):
			return (trees[_id] as Dictionary).duplicate(true)
		return fallback


class FakeModule extends RefCounted:
	var assetsRef = null

	func Assets():
		return assetsRef


func _initialize() -> void:
	Run()


func Run() -> void:
	service = AISERVICE_SCRIPT.new()
	assets = FakeAssets.new()
	var _module = FakeModule.new()
	_module.assetsRef = assets
	Check(service.setup(_module), "service.setup 成功")
	InstallTrees()
	TestBlackboard()
	TestBlackboardSeed()
	TestSubtree()
	TestCycleGuard()
	TestStructureNodes()
	TestPrioritySelector()
	Finish()


## 假图库：一张被引用的行为树（出去闲逛）+ 一张自引用循环图。
func InstallTrees() -> void:
	assets.trees["probeLeaf"] = {
		"version": 1, "type": "behaviorTree", "id": "probeLeaf",
		"tree": {"root": {"id": "leafWander", "type": "action",
			"props": {"action": "wander", "radius": 4}}},
	}
	assets.trees["probeLoop"] = {
		"version": 1, "type": "behaviorTree", "id": "probeLoop",
		"tree": {"root": {"id": "loopSub", "type": "subtree",
			"props": {"tree": "probeLoop"}}},
	}


func TestBlackboard() -> void:
	# 写：set 10 → add 5 → wait 叶子；序列里的写不 halt，同一拍继续走到 wait。
	var _writer := {
		"id": "bbWriter", "type": "behaviorTree",
		"tree": {"root": {"id": "root", "type": "sequence", "props": {}, "children": [
			{"id": "setAnger", "type": "action",
				"props": {"action": "set", "key": "anger", "value": 10}},
			{"id": "addAnger", "type": "action",
				"props": {"action": "add", "key": "anger", "value": 5}},
			{"id": "leafWait", "type": "action", "props": {"action": "wait"}},
		]}},
	}
	var _wrote: Dictionary = service.ChooseIntentFromTree(Actor("probe:bb:1"), Ctx(), _writer)
	Check(str(_wrote.get("state", "")) == "leafWait", "黑板: 写完继续走到 wait 叶子",
		str(_wrote.get("state")))
	var _board: Dictionary = service.blackboard(Actor("probe:bb:1"))
	Check(int(_board.get("anger", -1)) == 15, "黑板: set + add = 15（实际 %s）"
		% str(_board.get("anger")))
	# 读：bb_gt 12 成立走闲逛；把黑板改小后落回 wait。
	var _reader := {
		"id": "bbReader", "type": "behaviorTree",
		"tree": {"root": {"id": "root", "type": "selector", "props": {}, "children": [
			{"id": "high", "type": "sequence", "props": {}, "children": [
				{"id": "condAnger", "type": "condition",
					"props": {"check": "gt", "left": "bb", "key": "anger", "value": 12}},
				{"id": "leafWander", "type": "action",
					"props": {"action": "wander", "radius": 2}},
			]},
			{"id": "leafWait", "type": "action", "props": {"action": "wait"}},
		]}},
	}
	var _high: Dictionary = service.ChooseIntentFromTree(Actor("probe:bb:1"), Ctx(), _reader)
	Check(str(_high.get("state", "")) == "leafWander", "黑板: 大于(黑板) 成立走闲逛",
		str(_high.get("state")))
	_board["anger"] = 3
	var _low: Dictionary = service.ChooseIntentFromTree(Actor("probe:bb:1"), Ctx(), _reader)
	Check(str(_low.get("state", "")) == "leafWait", "黑板: 大于(黑板) 不成立落回 wait",
		str(_low.get("state")))
	# bb_has：有键走 wait，抹掉键走闲逛。
	var _hasTree := {
		"id": "bbExists", "type": "behaviorTree",
		"tree": {"root": {"id": "root", "type": "selector", "props": {}, "children": [
			{"id": "has", "type": "sequence", "props": {}, "children": [
				{"id": "condHas", "type": "condition",
					"props": {"check": "exists", "left": "bb", "key": "anger"}},
				{"id": "leafWait", "type": "action", "props": {"action": "wait"}},
			]},
			{"id": "leafWander", "type": "action",
				"props": {"action": "wander", "radius": 2}},
		]}},
	}
	var _hasHit: Dictionary = service.ChooseIntentFromTree(Actor("probe:bb:1"), Ctx(), _hasTree)
	Check(str(_hasHit.get("state", "")) == "leafWait", "黑板: 存在(黑板键)", str(_hasHit.get("state")))
	_board.erase("anger")
	var _hasMiss: Dictionary = service.ChooseIntentFromTree(Actor("probe:bb:1"), Ctx(), _hasTree)
	Check(str(_hasMiss.get("state", "")) == "leafWander", "黑板: 存在(黑板无键)",
		str(_hasMiss.get("state")))
	# 黑板按 uid 隔离：换个单位不应看到上一个单位的 anger。
	var _other: Dictionary = service.blackboard(Actor("probe:bb:2"))
	Check(_other.is_empty(), "黑板: 不同 uid 各自一块")


## 图级黑板声明：第一次跑图把 blackboard.vars 的初值补进单位黑板；
## emotion.* 跳过（情绪层写）；已有值不覆盖。
func TestBlackboardSeed() -> void:
	var _seeded := {
		"id": "bbSeed", "type": "behaviorTree",
		"blackboard": {"vars": [
			{"key": "hunger", "name": "饥饿", "type": "number", "default": 42},
			{"key": "target.npc", "name": "社交目标", "type": "string", "default": ""},
			{"key": "emotion.angry", "name": "怒气", "type": "number", "default": 99},
		]},
		"tree": {"root": {"id": "leafWait", "type": "action", "props": {"action": "wait"}}},
	}
	var _actor := Actor("probe:bb:seed")
	service.ChooseIntentFromTree(_actor, Ctx(), _seeded)
	var _board: Dictionary = service.blackboard(_actor)
	Check(int(_board.get("hunger", -1)) == 42, "黑板声明: 初值补进单位黑板（hunger=42）",
		str(_board.get("hunger")))
	Check(_board.has("target.npc") and str(_board.get("target.npc")) == "",
		"黑板声明: 文本初值也按声明补（target.npc 空串）", str(_board.get("target.npc")))
	Check(not _board.has("emotion.angry"), "黑板声明: emotion.* 不写（情绪层唯一写）",
		str(_board.get("emotion.angry")))
	_board["hunger"] = 7
	service.ChooseIntentFromTree(_actor, Ctx(), _seeded)
	Check(int(_board.get("hunger", -1)) == 7, "黑板声明: 已有值不被初值覆盖",
		str(_board.get("hunger")))


## 子树：引用图的状态名带前缀，叶子动作原样透传；引用不存在的图整条落空。
func TestSubtree() -> void:
	var _root := {
		"id": "useSub", "type": "behaviorTree",
		"tree": {"root": {"id": "sub1", "type": "subtree", "props": {"tree": "probeLeaf"}}},
	}
	var _intent: Dictionary = service.ChooseIntentFromTree(Actor("probe:sub:1"), Ctx(), _root)
	Check(str(_intent.get("state", "")) == "probeLeaf:leafWander",
		"子树: 状态 id 带引用图名", str(_intent.get("state")))
	var _action: Dictionary = _intent.get("action", {})
	Check(str(_action.get("action", "")) == "wander" and int(_action.get("radius", 0)) == 4,
		"子树: 动作原样透传", str(_action))
	var _missing := {
		"id": "useMissing", "type": "behaviorTree",
		"tree": {"root": {"id": "subBad", "type": "subtree", "props": {"tree": "noSuchTree"}}},
	}
	var _miss: Dictionary = service.ChooseIntentFromTree(Actor("probe:sub:1"), Ctx(), _missing)
	Check(_miss.is_empty(), "子树: 引用不存在的图整条落空", str(_miss))


## 自引用子树：靠 depth/budget 兜底，不能把栈跑爆。
func TestCycleGuard() -> void:
	var _actor := Actor("probe:loop:1")
	_actor["ai"] = "probeLoop"
	var _intent: Dictionary = service.ChooseIntent(_actor, Ctx())
	Check(_intent.is_empty(), "子树自引用: 有上限，返回空而不是死循环", str(_intent))


## 结构节点：并行 / 随机选择 / 冷却 / 强制成功失败。
func TestStructureNodes() -> void:
	var _randomTree := {
		"id": "probeRandom", "type": "behaviorTree",
		"tree": {"root": {"id": "rnd", "type": "randomSelector", "props": {}, "children": [
			{"id": "leafWander", "type": "action", "props": {"action": "wander"}},
			{"id": "leafWait", "type": "action", "props": {"action": "wait"}},
		]}},
	}
	var _low: Dictionary = AskTree(_randomTree, "probe:struct:rnd", {"roll": 0.1})
	Check(str(_low.get("state", "")) == "leafWander", "randomSelector: roll 0.1 选第一支",
		str(_low.get("state")))
	var _high: Dictionary = AskTree(_randomTree, "probe:struct:rnd", {"roll": 0.9})
	Check(str(_high.get("state", "")) == "leafWait", "randomSelector: roll 0.9 选第二支",
		str(_high.get("state")))

	var _cdTree := {
		"id": "probeCd", "type": "behaviorTree",
		"tree": {"root": {"id": "cd", "type": "cooldown", "props": {"key": "probe", "seconds": 100},
			"children": [{"id": "leafWander", "type": "action", "props": {"action": "wander"}}]}},
	}
	var _first: Dictionary = AskTree(_cdTree, "probe:struct:cd", {})
	Check(str(_first.get("state", "")) == "leafWander", "cooldown: 首次可用", str(_first.get("state")))
	var _second: Dictionary = AskTree(_cdTree, "probe:struct:cd", {})
	Check(_second.is_empty(), "cooldown: 冷却中整支失败", str(_second))

	var _parallelOk := {
		"id": "probeParallel", "type": "behaviorTree",
		"tree": {"root": {"id": "par", "type": "parallel", "props": {}, "children": [
			{"id": "condOk", "type": "condition", "props": {"check": "always"}},
			{"id": "leafWait", "type": "action", "props": {"action": "wait"}},
		]}},
	}
	var _par: Dictionary = AskTree(_parallelOk, "probe:struct:par", {})
	Check(str(_par.get("state", "")) == "leafWait", "parallel: 条件并行后取动作",
		str(_par.get("state")))
	var _parallelFail := {
		"id": "probeParallelFail", "type": "behaviorTree",
		"tree": {"root": {"id": "par", "type": "parallel", "props": {}, "children": [
			{"id": "condBad", "type": "condition", "props": {"check": "never"}},
			{"id": "leafWait", "type": "action", "props": {"action": "wait"}},
		]}},
	}
	Check(AskTree(_parallelFail, "probe:struct:parf", {}).is_empty(),
		"parallel: 任一条件失败整支失败")
	# 单动作语义锁定（2026-11-14 定案：parallel 不是真并发）：两个动作子节点只产出
	# 第一个 halt 动作，第二个不跑。升级 Running/多动作时这条会红——那是有意为之，
	# 改语义必须连执行模型（一拍一动作/执行器承担持续）一起重审，见总表第五章。
	var _parallelSingle := {
		"id": "probeParallelSingle", "type": "behaviorTree",
		"tree": {"root": {"id": "par", "type": "parallel", "props": {}, "children": [
			{"id": "leafWait", "type": "action", "props": {"action": "wait"}},
			{"id": "leafWander", "type": "action", "props": {"action": "wander"}},
		]}},
	}
	var _parSingle: Dictionary = AskTree(_parallelSingle, "probe:struct:pars", {})
	Check(str(_parSingle.get("state", "")) == "leafWait",
		"parallel: 单动作语义（两动作只取第一个 halt，第二个不执行）", str(_parSingle.get("state")))

	var _forceOk := {
		"id": "probeForceOk", "type": "behaviorTree",
		"tree": {"root": {"id": "root", "type": "sequence", "props": {}, "children": [
			{"id": "fs", "type": "forceSuccess", "props": {}, "children": [
				{"id": "condBad", "type": "condition", "props": {"check": "never"}},
			]},
			{"id": "leafWait", "type": "action", "props": {"action": "wait"}},
		]}},
	}
	var _forced: Dictionary = AskTree(_forceOk, "probe:struct:fs", {})
	Check(str(_forced.get("state", "")) == "leafWait", "forceSuccess: 失败条件被强制成功",
		str(_forced.get("state")))
	var _forceBad := {
		"id": "probeForceBad", "type": "behaviorTree",
		"tree": {"root": {"id": "root", "type": "selector", "props": {}, "children": [
			{"id": "seq", "type": "sequence", "props": {}, "children": [
				{"id": "ff", "type": "forceFail", "props": {}, "children": [
					{"id": "condOk", "type": "condition", "props": {"check": "always"}},
				]},
				{"id": "leafWait", "type": "action", "props": {"action": "wait"}},
			]},
			{"id": "leafWander", "type": "action", "props": {"action": "wander"}},
		]}},
	}
	var _fb: Dictionary = AskTree(_forceBad, "probe:struct:ff", {})
	Check(str(_fb.get("state", "")) == "leafWander", "forceFail: 已满足的条件被强制失败",
		str(_fb.get("state")))


## 优先级选择：数字大的先执行；同优先级保持连线顺序。
func TestPrioritySelector() -> void:
	var _highFirst := {
		"id": "probePrioHigh", "type": "behaviorTree",
		"tree": {"root": {"id": "prio", "type": "prioritySelector", "props": {}, "children": [
			{"id": "leafLow", "type": "action", "props": {"action": "wander", "priority": 1}},
			{"id": "leafHigh", "type": "action", "props": {"action": "wait", "priority": 9}},
		]}},
	}
	var _highHit: Dictionary = AskTree(_highFirst, "probe:prio:high", {})
	Check(str(_highHit.get("state", "")) == "leafHigh",
		"prioritySelector: 优先级 9 先于 1", str(_highHit.get("state")))
	var _fallback := {
		"id": "probePrioLow", "type": "behaviorTree",
		"tree": {"root": {"id": "prio", "type": "prioritySelector", "props": {}, "children": [
			{"id": "condHigh", "type": "condition",
				"props": {"check": "never", "priority": 9}},
			{"id": "leafLow", "type": "action", "props": {"action": "wander", "priority": 1}},
		]}},
	}
	var _lowHit: Dictionary = AskTree(_fallback, "probe:prio:low", {})
	Check(str(_lowHit.get("state", "")) == "leafLow",
		"prioritySelector: 高优先级失败后按顺序落到低优先级", str(_lowHit.get("state")))
	var _tie := {
		"id": "probePrioTie", "type": "behaviorTree",
		"tree": {"root": {"id": "prio", "type": "prioritySelector", "props": {}, "children": [
			{"id": "leafFirst", "type": "action", "props": {"action": "wander", "priority": 5}},
			{"id": "leafSecond", "type": "action", "props": {"action": "wait", "priority": 5}},
		]}},
	}
	var _tieHit: Dictionary = AskTree(_tie, "probe:prio:tie", {})
	Check(str(_tieHit.get("state", "")) == "leafFirst",
		"prioritySelector: 同优先级保持连线顺序", str(_tieHit.get("state")))


## 用一份 ctx 覆盖值跑 inline 图（结构节点测试用）。
func AskTree(definition: Dictionary, uid: String, overrides: Dictionary) -> Dictionary:
	var _actor := Actor(uid)
	var _ctx := Ctx()
	for _key in overrides.keys():
		_ctx[_key] = overrides[_key]
	var _reply = service.ChooseIntentFromTree(_actor, _ctx, definition)
	return _reply if _reply is Dictionary else {}


func Actor(uid: String) -> Dictionary:
	return {
		"uid": uid, "name": "probe", "side": "neutral", "ai": "",
		"hp": 1.0, "maxHp": 1.0,
	}


func Ctx() -> Dictionary:
	return {
		"round": 0,
		"actorDist": 10.0,
		"homeDist": 0.0,
		"stateTime": 0.0,
		"enemies": [],
		"allies": [],
		"data": null,
	}


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("  FAIL  %s%s" % [label, "" if detail.is_empty() else "  [" + detail + "]"])


func Finish() -> void:
	print("")
	if not firstFail.is_empty():
		print("first_fail: " + firstFail)
	var _total := passCount + fail
	if fail == 0:
		print("RESULT: ALL PASS (%d/%d)" % [passCount, _total])
		quit(0)
	else:
		print("RESULT: FAIL (%d failed / %d checks)" % [fail, _total])
		quit(1)
