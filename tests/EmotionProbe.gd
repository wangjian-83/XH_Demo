extends SceneTree

## 情绪层冒烟：事件加减 → 黑板镜像 → 小翠Bt 按情绪分换分支 → 时间衰减。
## 用真实情绪数据/图文件（res://Assets/Config），通过假 module/assets 喂给 AIService，不依赖 Kernel。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/EmotionProbe.gd

const AISERVICE_SCRIPT := preload("res://Assets/Scripts/AI/AIService.gd")
const AILOGIC_SCRIPT := preload("res://Assets/Scripts/AI/AILogic.gd")
const KNOWLEDGE_SERVICE := preload("res://Assets/Scripts/AI/libraries/knowledge/KnowledgeService.gd")
const KNOWLEDGE_MGR := preload("res://Assets/Scripts/AI/libraries/knowledge/KnowledgeMgr.gd")

var passCount := 0
var fail := 0
var firstFail := ""
var service = null


class FakeAssets extends RefCounted:
	var trees: Dictionary = {}
	var data: Dictionary = {}

	func LoadJson(path: String, fallback: Variant = null) -> Variant:
		if path.get_file() == "emotions.json":
			return data.duplicate(true) if not data.is_empty() else fallback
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
	var _assets := FakeAssets.new()
	_assets.data = LoadJson("res://Assets/Config/data/emotions.json")
	for _treeId in ["小翠Bt", "城镇日常Bt"]:
		var _definition = LoadJson("res://Assets/Config/ai/%s.json" % _treeId)
		if _definition is Dictionary:
			_assets.trees[_treeId] = _definition
	var _module := FakeModule.new()
	_module.assetsRef = _assets
	Check(service.Setup(_module), "service.setup 成功（情绪数据已载入）")
	service.LoadPersonalityRules(LoadJson("res://Assets/Config/data/personality.json"))
	TestInitialCalm()
	TestEventToMoved()
	TestEmotionWriteRejected()
	TestDecay()
	TestPersonalityMirrorAndScoring()
	TestScoreSelector()
	TestStepSequenceFlow()
	Finish()


func TestInitialCalm() -> void:
	var _intent: Dictionary = Intent()
	Check(str(_intent.get("state", "")) == "calm", "初始情绪：calm", str(_intent.get("state")))
	var _action: Dictionary = _intent.get("action", {})
	Check(str(_action.get("action", "")) == "wander", "calm 状态跑平静图（wander）",
		str(_action.get("action")))
	var _board: Dictionary = service.Blackboard(Actor())
	Check(_board.has("emotion.angry") and _board.has("emotion.moved"),
		"黑板镜像了 emotion.*（%s）" % str(_board.keys()))


func TestEventToMoved() -> void:
	service.ApplyEmotionEvent(Actor(), "reunion")
	service.ApplyEmotionEvent(Actor(), "reunion")
	var _values: Dictionary = service.EmotionValues(Actor())
	Check(is_equal_approx(float(_values.get("moved", 0.0)), 60.0),
		"久别重逢两次 → moved 60（实际 %s）" % str(_values.get("moved")))
	Check(is_equal_approx(float(_values.get("angry", 0.0)), 0.0),
		"愤怒被事件压到 0（实际 %s）" % str(_values.get("angry")))
	Check(service.CurrentEmotion(Actor()) == "moved", "当前情绪 = moved")
	var _intent: Dictionary = Intent()
	Check(str(_intent.get("state", "")) == "moved", "情绪分支切到 moved", str(_intent.get("state")))
	var _action: Dictionary = _intent.get("action", {})
	Check(str(_action.get("action", "")) == "follow", "moved 状态跑感动图（follow）",
		str(_action.get("action")))


func TestEmotionWriteRejected() -> void:
	# 行为图写 emotion.angry 必须被拒（只有情绪层能改分）；序列失败后选择器落到 wait。
	var _tree := {
		"id": "probeWriteEmotion", "type": "behaviorTree",
		"tree": {"root": {"id": "root", "type": "selector", "props": {}, "children": [
			{"id": "writeBranch", "type": "sequence", "props": {}, "children": [
				{"id": "setEmotion", "type": "action",
					"props": {"action": "set", "key": "emotion.angry", "value": 99}},
				{"id": "leafAfterSet", "type": "action", "props": {"action": "wait"}},
			]},
			{"id": "leafFallback", "type": "action", "props": {"action": "wait"}},
		]}},
	}
	var _intent: Dictionary = service.ChooseIntentFromTree(Actor(), {}, _tree)
	Check(str((_intent.get("action", {}) as Dictionary).get("action", "")) == "wait",
		"写情绪被拒后选择器落到 fallback（wait）", str(_intent))
	var _values: Dictionary = service.EmotionValues(Actor())
	Check(is_equal_approx(float(_values.get("angry", 0.0)), 0.0),
		"行为图写 emotion.* 被拒（angry 仍为 %s）" % str(_values.get("angry")))


func TestDecay() -> void:
	service.TickEmotions(1800.0)
	var _values: Dictionary = service.EmotionValues(Actor())
	Check(is_equal_approx(float(_values.get("moved", -1.0)), 0.0),
		"30 分钟衰减回 0（实际 %s）" % str(_values.get("moved")))
	Check(service.CurrentEmotion(Actor()) == "calm", "衰减后当前情绪 = calm")
	var _intent: Dictionary = Intent()
	Check(str(_intent.get("state", "")) == "calm", "情绪分支切回 calm", str(_intent.get("state")))


class RealConfigAssets extends RefCounted:
	func LoadJson(path: String, fallback: Variant = null) -> Variant:
		var _full := "res://Assets/Config/" + path
		if not FileAccess.file_exists(_full):
			return fallback
		var _raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(_full))
		return _raw if _raw != null else fallback


func TestPersonalityMirrorAndScoring() -> void:
	# 性格分来自真实 personality.json，走 AIService.PersonalityValues 读取与黑板镜像
	var _actor := {"uid": "probe:score:p4", "name": "泼皮", "side": "neutral", "ai": "",
		"hp": 1.0, "maxHp": 1.0, "npcId": "4"}
	var _scores: Dictionary = service.PersonalityValues(_actor)
	Check(is_equal_approx(float(_scores.get(1, -1.0)), 10.0)
		and is_equal_approx(float(_scores.get(2, -1.0)), 85.0)
		and is_equal_approx(float(_scores.get(3, -1.0)), 90.0),
		"性格分按 NPC id 读取（NPC4 文雅10/外向85/胆大90）")
	var _ctx: Dictionary = service.ContextWithBb(_actor, {})
	var _bb: Dictionary = _ctx.get("bb", {})
	Check(is_equal_approx(float(_bb.get("personality.1", -1.0)), 10.0),
		"黑板镜像 personality.<维度id>")
	var _reject: Dictionary = service.WriteBlackboard("set", {"key": "personality.1", "value": 99}, _ctx)
	Check(not bool(_reject.get("success", true))
		and is_equal_approx(float(_bb.get("personality.1", -1.0)), 10.0),
		"图里写 personality.* 被拒")
	# 只改数据即生效：新增维度 / 改分数；未配维度补 0
	service.LoadPersonalityRules({
		"axes": [{"id": 1, "name": "文雅"}, {"id": 5, "name": "好奇"}],
		"scores": [{"id": 88, "items": [{"axisId": 5, "value": 77}]}],
	})
	var _custom: Dictionary = service.PersonalityValues({"npcId": 88})
	Check(_custom.size() == 2 and is_equal_approx(float(_custom.get(5, 0.0)), 77.0)
		and is_equal_approx(float(_custom.get(1, -1.0)), 0.0),
		"只改性格表数据即生效，未配维度补 0（%s）" % str(_custom))
	service.LoadPersonalityRules(LoadJson("res://Assets/Config/data/personality.json"))
	# 线性打分与取分/加权纯计算
	var _values := AILOGIC_SCRIPT.ScoreValuesOf({"angry": 20.0}, {1: 60.0})
	var _score := AILOGIC_SCRIPT.LinearScore(2.0,
		{"personality.1": 0.5, "emotion.angry": -0.2}, _values)
	Check(is_equal_approx(_score, 2.0 + 30.0 - 4.0), "线性打分公式正确（%s）" % str(_score))
	Check(AILOGIC_SCRIPT.BestScoreIndex([1.0, 9.0, 9.0]) == 1, "同分取靠前最高分下标")
	Check(AILOGIC_SCRIPT.WeightedScoreIndex([1.0, 3.0], 0.0) == 0
		and AILOGIC_SCRIPT.WeightedScoreIndex([1.0, 3.0], 0.9) == 1,
		"按分加权随机按 roll 落点")


func TestScoreSelector() -> void:
	var _actor := {"uid": "probe:score:tree4", "name": "泼皮", "side": "neutral", "ai": "",
		"hp": 1.0, "maxHp": 1.0, "npcId": "4"}
	var _t1 := {"id": "probeScore1", "type": "behaviorTree", "tree": {"root": {
		"id": "root", "type": "scoreSelector", "props": {"mode": "max"}, "children": [
			_makeScoreCandidate("candA", {"check": "gte", "left": "bb", "key": "personality.1", "value": 50}, 999.0, {}),
			_makeScoreCandidate("candB", {}, 0.0, {"personality.3": 1.0}),
			_makeScoreCandidate("candC", {}, 95.0, {}),
		]}}}
	var _i1: Dictionary = service.ChooseIntentFromTree(_actor, {}, _t1)
	Check(str(_i1.get("state", "")) == "candC", "scoreSelector 先筛硬条件再取最高分（%s）" % str(_i1))
	var _t2 := {"id": "probeScore2", "type": "behaviorTree", "tree": {"root": {
		"id": "root", "type": "scoreSelector", "props": {"mode": "max"}, "children": [
			_makeScoreCandidate("candB", {}, 0.0, {"personality.3": 2.0}),
			_makeScoreCandidate("candC", {}, 95.0, {}),
		]}}}
	var _i2: Dictionary = service.ChooseIntentFromTree(_actor, {}, _t2)
	Check(str(_i2.get("state", "")) == "candB", "scoreSelector 性格权重影响反超（%s）" % str(_i2))
	var _t3 := {"id": "probeScore3", "type": "behaviorTree", "tree": {"root": {
		"id": "root", "type": "scoreSelector", "props": {"mode": "weighted"}, "children": [
			_makeScoreCandidate("candB", {}, 0.0, {"personality.3": 1.0}),
			_makeScoreCandidate("candC", {}, 0.0, {"personality.1": 1.0}),
		]}}}
	var _i3a: Dictionary = service.ChooseIntentFromTree(_actor, {"roll": 0.0}, _t3)
	var _i3b: Dictionary = service.ChooseIntentFromTree(_actor, {"roll": 0.95}, _t3)
	Check(str(_i3a.get("state", "")) == "candB" and str(_i3b.get("state", "")) == "candC",
		"scoreSelector weighted 按 roll 稳定抽分支（%s / %s）" % [str(_i3a.get("state", "")), str(_i3b.get("state", ""))])
	var _ksvc = KNOWLEDGE_SERVICE.new()
	_ksvc.Setup(RealConfigAssets.new())
	KNOWLEDGE_MGR.Bind(_ksvc)
	var _t4 := {"id": "probeScore4", "type": "behaviorTree", "tree": {"root": {
		"id": "root", "type": "scoreSelector", "props": {"mode": "max"}, "children": [
			_makeScoreCandidate("tryRecite", {}, 100.0, {}, {"action": "recite", "category": 1}),
			_makeScoreCandidate("fallback", {}, 1.0, {}),
		]}}}
	var _i4: Dictionary = service.ChooseIntentFromTree(_actor, {}, _t4)
	Check(str(_i4.get("state", "")) == "fallback", "scoreSelector 候选执行失败回落后备（%s）" % str(_i4))
	KNOWLEDGE_MGR.Unbind(_ksvc)


func _makeScoreCandidate(id: String, condition: Dictionary, baseScore: float, weights: Dictionary,
		overrides: Dictionary = {}) -> Dictionary:
	var _children: Array = []
	if not condition.is_empty():
		_children.append({"id": id + "Cond", "type": "condition", "props": condition})
	var _props := {"action": "wait", "stateName": id}
	for _key in overrides.keys():
		_props[_key] = overrides[_key]
	_children.append({"id": id + "Act", "type": "action", "props": _props})
	return {"id": id, "type": "sequence", "props": {
		"baseScore": baseScore, "scoreWeights": weights}, "children": _children}


func TestStepSequenceFlow() -> void:
	var _ksvc = KNOWLEDGE_SERVICE.new()
	_ksvc.Setup(RealConfigAssets.new())
	KNOWLEDGE_MGR.Bind(_ksvc)
	service.LoadPersonalityRules(LoadJson("res://Assets/Config/data/personality.json"))
	var _tree := _buildErrandTree()
	var _actor := {"uid": "probe:flow:1", "name": "测试居民", "side": "neutral", "ai": "",
		"hp": 1.0, "maxHp": 1.0, "npcId": "14"}

	# 1) 三步顺序推进：当前步未完成不动，actionDone 后才进下一步
	var _c := {"isDay": true, "actionDone": false, "selfState": "", "interruptGen": 0, "roll": 0.1}
	var _i1: Dictionary = service.ChooseIntentFromTree(_actor, _c, _tree)
	Check(str(_i1.get("state", "")) == "goInn" and str(service.Blackboard(_actor).get("flow.current", "")) == "errand",
		"流程起步进入第 1 步 goInn 并标记 flow.current（%s）" % str(_i1.get("state", "")))
	_c["selfState"] = "goInn"
	var _i2: Dictionary = service.ChooseIntentFromTree(_actor, _c, _tree)
	Check(str(_i2.get("state", "")) == "goInn",
		"第 1 步未完成时保持原步不抢跑（%s）" % str(_i2.get("state", "")))
	_c["actionDone"] = true
	var _i3: Dictionary = service.ChooseIntentFromTree(_actor, _c, _tree)
	Check(str(_i3.get("state", "")) == "restInn",
		"第 1 步完成后推进到第 2 步 restInn（%s）" % str(_i3.get("state", "")))
	_c["selfState"] = "restInn"
	_c["actionDone"] = false
	_c["dialogue"] = true
	_c["interruptGen"] = 1
	var _iHold: Dictionary = service.ChooseIntentFromTree(_actor, _c, _tree)
	Check(str(_iHold.get("state", "")) == "restInn" and int((_boardOf(_actor).get("flow.errand", {}) as Dictionary).get("i", -1)) == 1,
		"对话按住期间原地等待且保留当前步号（%s）" % str(_iHold.get("state", "")))

	# 2) 当前步 restInn 的 onInterrupt=restart：松手恢复后重发当前步（带 _restartStep），且只重发一次
	_c["dialogue"] = false
	_c["actionDone"] = false
	var _iRestart: Dictionary = service.ChooseIntentFromTree(_actor, _c, _tree)
	Check(str(_iRestart.get("state", "")) == "restInn"
		and bool((_iRestart.get("action", {}) as Dictionary).get("_restartStep", false))
		and int((_boardOf(_actor).get("flow.errand", {}) as Dictionary).get("i", -1)) == 1,
		"restart 策略：打断恢复后重做当前步 restInn 且不跳步（%s）" % str(_iRestart))
	_c["selfState"] = "restInn"
	var _iAfterRestart: Dictionary = service.ChooseIntentFromTree(_actor, _c, _tree)
	Check(not bool((_iAfterRestart.get("action", {}) as Dictionary).get("_restartStep", false)),
		"restart 只重发一次，下一拍恢复正常跟踪")

	# 3) continue 策略（第 1 步 onInterrupt=continue）：高优分支抢占后回来接着做当前步，不重计时
	var _actorC := {"uid": "probe:flow:cont", "name": "甲", "side": "neutral", "ai": "", "hp": 1.0, "maxHp": 1.0, "npcId": "14"}
	var _cC := {"isDay": true, "actionDone": false, "selfState": "", "interruptGen": 0, "roll": 0.1}
	service.ChooseIntentFromTree(_actorC, _cC, _tree)
	_cC["selfState"] = "otherBranch" # 外部高优分支抢占，selfState 偏离 lastOut
	var _iCont: Dictionary = service.ChooseIntentFromTree(_actorC, _cC, _tree)
	Check(str(_iCont.get("state", "")) == "goInn"
		and not bool((_iCont.get("action", {}) as Dictionary).get("_restartStep", false)),
		"continue 策略：被抢占后回来接着做当前步 goInn（%s）" % str(_iCont))

	# 4) drop 策略（第 3 步 sayBye 的 onInterrupt=drop）：被按住打断后作罢，写入 outcome=drop 并交由上层结算不满意
	var _actorD := {"uid": "probe:flow:drop", "name": "乙", "side": "neutral", "ai": "", "hp": 1.0, "maxHp": 1.0, "npcId": "14"}
	var _cD := {"isDay": true, "actionDone": false, "selfState": "", "interruptGen": 0, "roll": 0.1}
	service.ChooseIntentFromTree(_actorD, _cD, _tree)
	_cD["selfState"] = "goInn"
	_cD["actionDone"] = true
	service.ChooseIntentFromTree(_actorD, _cD, _tree)
	_cD["selfState"] = "restInn"
	service.ChooseIntentFromTree(_actorD, _cD, _tree)
	_cD["selfState"] = "sayBye"
	_cD["actionDone"] = false
	service.ChooseIntentFromTree(_actorD, _cD, _tree)
	_cD["dialogue"] = true
	_cD["interruptGen"] = 5
	service.ChooseIntentFromTree(_actorD, _cD, _tree)
	_cD["dialogue"] = false
	var _iDrop: Dictionary = service.ChooseIntentFromTree(_actorD, _cD, _tree)
	var _bbD := _boardOf(_actorD)
	Check(str(_iDrop.get("state", "")) == "runErrand_drop" and str(_bbD.get("flow.outcome", "")) == "drop"
		and not _bbD.has("flow.errand") and str(_bbD.get("flow.current", "")) == "",
		"drop 策略：作罢后清进度、写 flow.outcome=drop 并停拍（%s / %s / cur=%s）" % [
			str(_iDrop.get("state", "")), str(_bbD.get("flow.outcome")), str(_bbD.get("flow.current", "<absent>"))])
	_cD["selfState"] = str(_iDrop.get("state", ""))
	_cD["actionDone"] = false
	var _iDropSettle: Dictionary = service.ChooseIntentFromTree(_actorD, _cD, _tree)
	Check(str(_iDropSettle.get("state", "")) == "dropSettled" and float(_bbD.get("mood.satisfied", 0)) == -1.0
		and str(_bbD.get("flow.outcome", "")) == "handled",
		"作罢结算：mood.satisfied 写成 -1（不满意），outcome 归位（state=%s mood=%s outcome=%s）" % [
			str(_iDropSettle.get("state", "")), str(_bbD.get("mood.satisfied")), str(_bbD.get("flow.outcome"))])

	# 5) 全部做完：写 flow.done / outcome=done，再由 scoreSelector 结算满意标记
	var _actorOk := {"uid": "probe:flow:ok", "name": "丙", "side": "neutral", "ai": "", "hp": 1.0, "maxHp": 1.0, "npcId": "14"}
	var _cOk := {"isDay": true, "actionDone": false, "selfState": "", "interruptGen": 0, "roll": 0.0}
	var _s0: Dictionary = service.ChooseIntentFromTree(_actorOk, _cOk, _tree)
	_cOk["selfState"] = str(_s0.get("state", ""))
	_cOk["actionDone"] = true
	var _s1: Dictionary = service.ChooseIntentFromTree(_actorOk, _cOk, _tree)
	_cOk["selfState"] = str(_s1.get("state", ""))
	_cOk["actionDone"] = true
	var _s2: Dictionary = service.ChooseIntentFromTree(_actorOk, _cOk, _tree)
	_cOk["selfState"] = str(_s2.get("state", ""))
	_cOk["actionDone"] = true
	var _iDone: Dictionary = service.ChooseIntentFromTree(_actorOk, _cOk, _tree)
	var _bbOk := _boardOf(_actorOk)
	Check(str(_s0.get("state", "")) == "goInn" and str(_s1.get("state", "")) == "restInn"
		and str(_s2.get("state", "")) == "sayBye"
		and str(_bbOk.get("flow.done", "")) == "errand" and str(_bbOk.get("flow.outcome", "")) == "done"
		and not _bbOk.has("flow.errand") and str(_iDone.get("action", {}).get("action", "")) == "wait",
		"流程走完：清进度、写 flow.done=errand 与 outcome=done 并歇拍")
	_cOk["selfState"] = str(_iDone.get("state", ""))
	_cOk["actionDone"] = true
	_cOk["roll"] = 0.0
	var _iSettle: Dictionary = service.ChooseIntentFromTree(_actorOk, _cOk, _tree)
	Check(str(_bbOk.get("flow.outcome", "")) == "handled" and _bbOk.get("mood.satisfied", 0) != 0
		and str(_iSettle.get("state", "")).begins_with("done"),
		"完成结算：scoreSelector 按分给出 mood.satisfied=%s 并置 outcome=handled" % str(_bbOk.get("mood.satisfied")))

	# 6) 互斥：另一件流程（visitTask）在进行时，新流程（otherFlow 分更高）在 scoreSelector 预判里被淘汰
	_boardOf(_actorOk)["flow.current"] = "visitTask"
	var _mutexTree := {"id": "probeMutex", "type": "behaviorTree", "tree": {"root": {
		"id": "root", "type": "scoreSelector", "props": {"mode": "max"}, "children": [
			{"id": "otherCand", "type": "sequence", "props": {"baseScore": 999.0}, "children": [
				{"id": "otherFlow", "type": "stepSequence", "props": {"flowKey": "otherFlow"}, "children": [
					{"id": "otherAct", "type": "action", "props": {"action": "wait", "stateName": "otherAct"}}]}]},
			{"id": "curCand", "type": "sequence", "props": {"baseScore": 1.0}, "children": [
				{"id": "errandFlow", "type": "stepSequence", "props": {"flowKey": "visitTask"}, "children": [
					{"id": "curAct", "type": "action", "props": {"action": "wait", "stateName": "curAct"}}]}]},
		]}}}
	var _iMutex: Dictionary = service.ChooseIntentFromTree(_actorOk, _cOk, _mutexTree)
	Check(str(_iMutex.get("state", "")) == "curAct",
		"互斥：flow.current=visitTask 时 scoreSelector 淘汰其他流程候选，只跑当前 visitTask（%s）" % str(_iMutex.get("state", "")))

	# 7) 真实落盘树 AI居民日常Bt 全链：柳青衣（npcId=14，文雅高）走 poemTask → 去茅亭 → 念类别 4 风物诗 → 满意结算
	var _realTree: Dictionary = LoadJson("res://Assets/Config/ai/AI居民日常Bt.json")
	var _actorReal := {"uid": "probe:flow:real14", "name": "说书人", "side": "neutral", "ai": "AI居民日常Bt",
		"hp": 1.0, "maxHp": 1.0, "npcId": "14"}
	# placeDists 模拟站在茅亭旁（有感而发条件：placeNear pavilion）
	var _cReal := {"isDay": true, "isNight": false, "actionDone": false, "selfState": "", "interruptGen": 0, "roll": 0.0,
		"placeDists": {"pavilion": 2.0}}
	# 扫 roll 找到能命中 poemTask（toPavilion）的抽样点
	var _foundPoem := false
	for _rIdx in range(100):
		_cReal["roll"] = float(_rIdx) * 0.01
		var _bbR := _boardOf(_actorReal)
		_bbR["flow.current"] = ""
		var _ir: Dictionary = service.ChooseIntentFromTree(_actorReal, _cReal, _realTree)
		if str(_ir.get("state", "")) == "toPavilion":
			_foundPoem = true
			break
	Check(_foundPoem, "真实树 AI居民日常Bt 的 scoreSelector 能选中吟诗流程 poemTask（首态 toPavilion）")
	if _foundPoem:
		_cReal["selfState"] = "toPavilion"
		_cReal["actionDone"] = true
		var _iPoem: Dictionary = service.ChooseIntentFromTree(_actorReal, _cReal, _realTree)
		Check(str(_iPoem.get("state", "")) == "recitePoem"
			and str((_iPoem.get("action", {}) as Dictionary).get("action", "")) == "recite"
			and int((_iPoem.get("action", {}) as Dictionary).get("category", 0)) == 4,
			"真实树 poemTask 第 2 步念风物诗 recite(category=4)（%s）" % str(_iPoem.get("action", {})))
		_cReal["selfState"] = "recitePoem"
		_cReal["actionDone"] = true
		service.ChooseIntentFromTree(_actorReal, _cReal, _realTree)
		var _bbReal := _boardOf(_actorReal)
		Check(str(_bbReal.get("flow.done", "")) == "poemTask" and str(_bbReal.get("flow.outcome", "")) == "done",
			"真实树 poemTask 念完进完成态（flow.done=%s outcome=%s）" % [str(_bbReal.get("flow.done", "")), str(_bbReal.get("flow.outcome", ""))])
		_cReal["selfState"] = "poemDoneRest"
		_cReal["actionDone"] = true
		var _iRealSettle: Dictionary = service.ChooseIntentFromTree(_actorReal, _cReal, _realTree)
		_bbReal = _boardOf(_actorReal)
		Check(str(_bbReal.get("flow.outcome", "")) == "handled" and (_bbReal.get("mood.satisfied", 0) == 1 or _bbReal.get("mood.satisfied", 0) == -1),
			"真实树完成后结算出满意/不满意轻量标记（mood.satisfied=%s，state=%s）" % [str(_bbReal.get("mood.satisfied", "")), str(_iRealSettle.get("state", ""))])

	# 8) 真实树打断策略配置落点：poemTask 首步跟随流程默认 restart，visitTask 第 2 步 restart / 第 3 步 drop
	var _poemStepPolicy := ""
	var _visitPolicies: Array = []
	var _scanStack: Array = [(_realTree.get("tree", {}) as Dictionary).get("root", {})]
	while not _scanStack.is_empty():
		var _nn: Variant = _scanStack.pop_back()
		if not (_nn is Dictionary):
			continue
		var _nd: Dictionary = _nn
		if str(_nd.get("type", "")) == "stepSequence":
			var _fk := str((_nd.get("props", {}) as Dictionary).get("flowKey", ""))
			var _ch: Array = _nd.get("children", [])
			if _fk == "poemTask" and _ch.size() >= 1:
				_poemStepPolicy = _StepOnInterrupt(_ch[0])
			elif _fk == "visitTask" and _ch.size() >= 3:
				_visitPolicies = [
					_StepOnInterrupt(_ch[1]),
					_StepOnInterrupt(_ch[2])]
		for _scanChild in (_nd.get("children", []) as Array):
			_scanStack.append(_scanChild)
	Check((_poemStepPolicy == "" or _poemStepPolicy == "restart") and _visitPolicies == ["restart", "drop"],
		"真实树配置含三种打断策略：poemTask 首步跟随默认 restart（%s），visitTask 第 2/3 步 %s" % [_poemStepPolicy, str(_visitPolicies)])

	var _actorR2 := {"uid": "probe:flow:real14:restart", "name": "说书人", "side": "neutral", "ai": "AI居民日常Bt",
		"hp": 1.0, "maxHp": 1.0, "npcId": "14"}
	var _bbR2 := _boardOf(_actorR2)
	_bbR2["flow.current"] = "poemTask"
	_bbR2["flow.poemTask"] = {"i": 0, "gen": 0, "lastOut": "toPavilion"}
	var _iR2: Dictionary = service.ChooseIntentFromTree(_actorR2,
		{"isDay": true, "isNight": false, "actionDone": false, "selfState": "toPavilion", "interruptGen": 1, "roll": 0.0}, _realTree)
	Check(str(_iR2.get("state", "")) == "toPavilion"
		and bool((_iR2.get("action", {}) as Dictionary).get("_restartStep", false))
		and int((_bbR2.get("flow.poemTask", {}) as Dictionary).get("i", -1)) == 0,
		"真实树 poemTask 首步被打断按 restart 重做 toPavilion（%s / %s）" % [str(_iR2.get("state", "")), str(_iR2.get("action", {}))])

	var _actorR3 := {"uid": "probe:flow:real14:visit", "name": "采药郎", "side": "neutral", "ai": "AI居民日常Bt",
		"hp": 1.0, "maxHp": 1.0, "npcId": "15"}
	var _bbR3 := _boardOf(_actorR3)
	_bbR3["flow.current"] = "visitTask"
	_bbR3["flow.visitTask"] = {"i": 1, "gen": 0, "lastOut": "innRest"}
	var _iR3: Dictionary = service.ChooseIntentFromTree(_actorR3,
		{"isDay": true, "isNight": false, "actionDone": false, "selfState": "innRest", "interruptGen": 1, "roll": 0.0}, _realTree)
	Check(str(_iR3.get("state", "")) == "innRest"
		and bool((_iR3.get("action", {}) as Dictionary).get("_restartStep", false)),
		"真实树 visitTask 第 2 步 innRest 被打断按 restart 重做（%s）" % str(_iR3.get("state", "")))

	_bbR3["flow.current"] = "visitTask"
	_bbR3["flow.visitTask"] = {"i": 2, "gen": 0, "lastOut": "innGreet"}
	var _iR4: Dictionary = service.ChooseIntentFromTree(_actorR3,
		{"isDay": true, "isNight": false, "actionDone": false, "selfState": "innGreet", "interruptGen": 1, "roll": 0.0}, _realTree)
	Check(str(_iR4.get("state", "")).ends_with("_drop") and str(_bbR3.get("flow.outcome", "")) == "drop"
		and not _bbR3.has("flow.current") and not _bbR3.has("flow.visitTask"),
		"真实树 visitTask 第 3 步 innGreet 被打断按 drop 作罢并停拍（%s / outcome=%s）" % [str(_iR4.get("state", "")), str(_bbR3.get("flow.outcome", ""))])

	# 9) 打招呼必须真有关系且对方在附近：没人/负关系跳过打招呼步，正关系写成黑板目标
	var _actorG1 := {"uid": "probe:flow:greet1", "name": "无关系", "side": "neutral", "ai": "AI居民日常Bt",
		"hp": 1.0, "maxHp": 1.0, "npcId": "15"}
	var _bbG1 := _boardOf(_actorG1)
	_bbG1["flow.current"] = "visitTask"
	_bbG1["flow.visitTask"] = {"i": 2, "gen": 0, "lastOut": "innGreet"}
	var _iG1: Dictionary = service.ChooseIntentFromTree(_actorG1,
		{"isDay": true, "isNight": false, "actionDone": false, "selfState": "innGreet", "interruptGen": 0, "roll": 0.0}, _realTree)
	Check(str(_iG1.get("action", {}).get("action", "")) != "say"
		and str(_bbG1.get("flow.outcome", "")) == "done" and not _bbG1.has("target.npc"),
		"没人/没关系时跳过打招呼步（state=%s action=%s outcome=%s）" % [
			str(_iG1.get("state", "")), str(_iG1.get("action", {})), str(_bbG1.get("flow.outcome", ""))])

	var _actorG2 := {"uid": "probe:flow:greet2", "name": "有关系", "side": "neutral", "ai": "AI居民日常Bt",
		"hp": 1.0, "maxHp": 1.0, "npcId": "15"}
	var _bbG2 := _boardOf(_actorG2)
	_bbG2["flow.current"] = "visitTask"
	_bbG2["flow.visitTask"] = {"i": 2, "gen": 0, "lastOut": "innGreet"}
	var _iG2: Dictionary = service.ChooseIntentFromTree(_actorG2,
		{"isDay": true, "isNight": false, "actionDone": false, "selfState": "innGreet", "interruptGen": 0, "roll": 0.0,
			"npcDists": {"14": 2.0}, "npcRelations": {"14": {"affection": 12.0}}}, _realTree)
	Check(str(_iG2.get("state", "")) == "innGreet"
		and str(_iG2.get("action", {}).get("action", "")) == "say"
		and str(_iG2.get("action", {}).get("line", "")) == "npc.greet"
		and bool(_iG2.get("action", {}).get("needTarget", false))
		and str(_bbG2.get("target.npc", "")) == "14",
		"身边有正关系的人才打招呼并记下目标（%s / %s）" % [str(_iG2.get("action", {})), str(_bbG2.get("target.npc", ""))])

	var _actorG3 := {"uid": "probe:flow:greet3", "name": "负关系", "side": "neutral", "ai": "AI居民日常Bt",
		"hp": 1.0, "maxHp": 1.0, "npcId": "16"}
	var _bbG3 := _boardOf(_actorG3)
	_bbG3["flow.current"] = "visitTask"
	_bbG3["flow.visitTask"] = {"i": 2, "gen": 0, "lastOut": "innGreet"}
	var _iG3: Dictionary = service.ChooseIntentFromTree(_actorG3,
		{"isDay": true, "isNight": false, "actionDone": false, "selfState": "innGreet", "interruptGen": 0, "roll": 0.0,
			"npcDists": {"14": 2.0}, "npcRelations": {"14": {"affection": -6.0}}}, _realTree)
	Check(str(_iG3.get("action", {}).get("action", "")) != "say"
		and str(_bbG3.get("flow.outcome", "")) == "done",
		"关系为负时不打招呼（action=%s）" % str(_iG3.get("action", {})))

	# 10) 吟诗必须是文人且有感而发：阿石（文雅30）不选吟诗流程；柳青衣（文雅88）在茅亭/被触动才念
	var _actorPoetNo := {"uid": "probe:poem:nopoet", "name": "采药郎", "side": "neutral", "ai": "AI居民日常Bt",
		"hp": 1.0, "maxHp": 1.0, "npcId": "15"}
	var _sawPoemForNopoet := false
	for _rIdx2 in range(100):
		var _bbN := _boardOf(_actorPoetNo)
		_bbN["flow.current"] = ""
		var _iN: Dictionary = service.ChooseIntentFromTree(_actorPoetNo,
			{"isDay": true, "isNight": false, "actionDone": false, "selfState": "", "interruptGen": 0,
				"roll": float(_rIdx2) * 0.01, "placeDists": {"pavilion": 0.0}}, _realTree)
		if str(_iN.get("state", "")) == "toPavilion":
			_sawPoemForNopoet = true
			break
	Check(not _sawPoemForNopoet, "非文人（文雅30）不会被选去走吟诗流程 poemTask")
	var _rhymeTree: Dictionary = LoadJson("res://Assets/Config/ai/AI闲聊应对Bt.json")
	var _actorPoetNo2 := {"uid": "probe:poem:nopoet2", "name": "采药郎", "side": "neutral", "ai": "AI闲聊应对Bt",
		"hp": 1.0, "maxHp": 1.0, "npcId": "15"}
	var _iNoRecite: Dictionary = service.ChooseIntentFromTree(_actorPoetNo2,
		{"isDay": true, "isNight": false, "selfState": "", "roll": 0.0, "placeDists": {"pavilion": 0.0}}, _rhymeTree)
	Check(str(_iNoRecite.get("state", "")) != "recitePoem", "非文人在茅亭也不会念诗（%s）" % str(_iNoRecite.get("state", "")))
	var _actorPoetYes := {"uid": "probe:poem:poet", "name": "说书人", "side": "neutral", "ai": "AI闲聊应对Bt",
		"hp": 1.0, "maxHp": 1.0, "npcId": "14"}
	var _iReciteAtPav: Dictionary = service.ChooseIntentFromTree(_actorPoetYes,
		{"isDay": true, "isNight": false, "selfState": "", "roll": 0.0, "placeDists": {"pavilion": 0.0}}, _rhymeTree)
	Check(str(_iReciteAtPav.get("state", "")) == "recitePoem"
		and KNOWLEDGE_MGR.Instance.TextOfType(14, 4) != "",
		"文人在茅亭有感而发可念诗（%s）" % str(_iReciteAtPav.get("state", "")))
	var _actorPoetYes2 := {"uid": "probe:poem:poet2", "name": "说书人", "side": "neutral", "ai": "AI闲聊应对Bt",
		"hp": 1.0, "maxHp": 1.0, "npcId": "14"}
	var _iNoInspire: Dictionary = service.ChooseIntentFromTree(_actorPoetYes2,
		{"isDay": true, "isNight": false, "selfState": "", "roll": 0.0, "placeDists": {}}, _rhymeTree)
	Check(str(_iNoInspire.get("state", "")) != "recitePoem",
		"文人不在景处且心情未触动时不念诗（%s）" % str(_iNoInspire.get("state", "")))
	Check(KNOWLEDGE_MGR.Instance.TextOfType(15, 4).is_empty() and KNOWLEDGE_MGR.Instance.TextOfType(16, 4).is_empty(),
		"非文人（15/16）的知识库不再掌握风物诗类别")
	KNOWLEDGE_MGR.Unbind(_ksvc)


func _StepOnInterrupt(stepNode: Dictionary) -> String:
	if str(stepNode.get("type", "")) == "action":
		return str((stepNode.get("props", {}) as Dictionary).get("onInterrupt", ""))
	if stepNode.get("children", null) is Array:
		for _sub in (stepNode.get("children", []) as Array):
			if _sub is Dictionary and str((_sub as Dictionary).get("type", "")) == "action":
				return str(((_sub as Dictionary).get("props", {}) as Dictionary).get("onInterrupt", ""))
	return ""


func _boardOf(actor: Dictionary) -> Dictionary:
	return service.Blackboard(actor)


func _bbFlowDone(actor: Dictionary) -> String:
	return str(service.Blackboard(actor).get("flow.done", ""))


func _buildErrandTree() -> Dictionary:
	return {
		"id": "probeErrandTree", "type": "behaviorTree",
		"blackboard": {"vars": [{"key": "mood.satisfied", "type": "number", "default": 0}]},
		"tree": {"root": {"id": "root", "type": "selector", "props": {}, "children": [
			{"id": "dropBranch", "type": "sequence", "props": {}, "children": [
				{"id": "dropCond", "type": "condition", "props": {"check": "eq", "left": "bb", "key": "flow.outcome", "value": "drop"}},
				{"id": "dropSetMood", "type": "action", "props": {"action": "set", "key": "mood.satisfied", "value": -1}},
				{"id": "dropResetOut", "type": "action", "props": {"action": "set", "key": "flow.outcome", "value": "handled"}},
				{"id": "dropRestAct", "type": "action", "props": {"action": "wait", "stateName": "dropSettled", "hold": 0.5}},
			]},
			{"id": "settleBranch", "type": "sequence", "props": {}, "children": [
				{"id": "doneCond", "type": "condition", "props": {"all": [
					{"check": "eq", "left": "bb", "key": "flow.done", "value": "errand"},
					{"check": "eq", "left": "bb", "key": "flow.outcome", "value": "done"}]}},
				{"id": "settleSel", "type": "scoreSelector", "props": {"mode": "weighted"}, "children": [
					_makeSettleSeq("good", 20.0, 1),
					_makeSettleSeq("bad", 5.0, -1),
				]},
			]},
			{"id": "runErrand", "type": "stepSequence", "props": {"flowKey": "errand", "interrupt": "continue"}, "children": [
				{"id": "stepGo", "type": "action", "props": {"action": "goto", "stateName": "goInn", "onInterrupt": "continue"}},
				{"id": "stepRest", "type": "action", "props": {"action": "useObject", "stateName": "restInn", "onInterrupt": "restart"}},
				{"id": "stepBye", "type": "action", "props": {"action": "say", "line": "greet", "stateName": "sayBye", "onInterrupt": "drop"}},
			]},
		]}},
	}


func _makeSettleSeq(id: String, baseScore: float, moodValue: int) -> Dictionary:
	return {"id": id, "type": "sequence", "props": {"baseScore": baseScore, "scoreWeights": {}}, "children": [
		{"id": id + "SetMood", "type": "action", "props": {"action": "set", "key": "mood.satisfied", "value": moodValue}},
		{"id": id + "SetOut", "type": "action", "props": {"action": "set", "key": "flow.outcome", "value": "handled"}},
		{"id": id + "Wait", "type": "action", "props": {"action": "wait", "stateName": "done" + id, "hold": 0.5}},
	]}


func Intent() -> Dictionary:
	var _actor := Actor()
	_actor["ai"] = "小翠Bt"
	var _reply = service.ChooseIntent(_actor, {"round": 0, "isDay": true})
	return _reply if _reply is Dictionary else {}


func Actor() -> Dictionary:
	return {
		"uid": "probe:emotion:1", "name": "npc", "side": "neutral", "ai": "",
		"hp": 1.0, "maxHp": 1.0, "personality": "default",
	}


func LoadJson(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(path))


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
