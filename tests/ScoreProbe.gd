extends SceneTree

## 3.3 性格分 / 线性打分 / 按分选择 / 对白权重探针：
##   1) PersonalityService 读真实 personality.json：int 维度 id 与每 NPC 分数；门面挂/拔；
##   2) AIService 黑板镜像 personality.*，图里写被拒；
##   3) AILogic 线性打分与按分加权随机；
##   4) scoreSelector：条件预判淘汰、max 取最高、weighted 按 roll 稳定、动作失败回落后备；
##   5) NpcSpeech 对白候选：关系条件硬筛、性格/情绪权重打分、旧字符串仍可用。
## 真实规则表（res://Assets/Config/data），假 world/unit 喂执行器，不依赖 Kernel。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/ScoreProbe.gd

const PERSONALITY_SERVICE := preload("res://Assets/Scripts/AI/libraries/personality/PersonalityService.gd")
const PERSONALITY_MGR := preload("res://Assets/Scripts/AI/libraries/personality/PersonalityMgr.gd")
const NULL_PERSONALITY := preload("res://Assets/Scripts/AI/libraries/personality/NullPersonalityService.gd")
const KNOWLEDGE_SERVICE := preload("res://Assets/Scripts/AI/libraries/knowledge/KnowledgeService.gd")
const KNOWLEDGE_MGR := preload("res://Assets/Scripts/AI/libraries/knowledge/KnowledgeMgr.gd")
const RELATION_SERVICE := preload("res://Assets/Scripts/AI/libraries/relation/RelationService.gd")
const RELATION_MGR := preload("res://Assets/Scripts/AI/libraries/relation/RelationMgr.gd")
const AISERVICE := preload("res://Assets/Scripts/AI/AIService.gd")
const AILOGIC := preload("res://Assets/Scripts/AI/AILogic.gd")
const NPC_SPEECH := preload("res://Assets/Scripts/Adventure/NpcSpeech.gd")

var passCount := 0
var fail := 0
var firstFail := ""


class RealAssets extends RefCounted:
	func LoadJson(path: String, fallback: Variant = null) -> Variant:
		var _full := "res://Assets/Config/" + path
		if not FileAccess.file_exists(_full):
			return fallback
		var _raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(_full))
		return _raw if _raw != null else fallback


class FakeAssets extends RefCounted:
	var data: Dictionary = {}
	func LoadJson(_path: String, _fallback: Variant = null) -> Variant:
		return data


class FakeModule extends RefCounted:
	var assetsRef = null
	func Assets():
		return assetsRef


func _initialize() -> void:
	TestPersonalityService()
	TestMirror()
	TestScoringMath()
	TestScoreSelector()
	TestDialogueScoring()
	Finish()


func TestPersonalityService() -> void:
	var _svc = PERSONALITY_SERVICE.new()
	Check(_svc.Setup(RealAssets.new()), "PersonalityService.Setup 成功（真实 personality.json）")
	Check(_svc.AxisIds() == [1, 2, 3], "性格维度 id 来自数据表（%s）" % str(_svc.AxisIds()))
	Check(_svc.AxisName(1) == "文雅" and _svc.AxisName(3) == "胆大",
		"性格维度中文名来自数据（%s / %s）" % [_svc.AxisName(1), _svc.AxisName(3)])
	Check(is_equal_approx(_svc.Value(4, 1), 10.0) and is_equal_approx(_svc.Value(4, 3), 90.0),
		"NPC 4 的性格分（文雅 %.0f / 胆大 %.0f）" % [_svc.Value(4, 1), _svc.Value(4, 3)])
	var _s4: Dictionary = _svc.Scores(4)
	Check(_s4.size() == 3 and is_equal_approx(float(_s4.get(2, 0.0)), 85.0),
		"Scores 按维度 id 返回全部维度（%s）" % str(_s4))
	Check(is_equal_approx(_svc.Value(999, 1), 0.0) and _svc.Scores(999).size() == 3,
		"未配 NPC 各维度补 0")
	# 自定义数据：新维度 / 新 NPC 分数只改数据即生效
	var _custom := FakeAssets.new()
	_custom.data = {
		"axes": [{"id": 1, "name": "文雅"}, {"id": 5, "name": "好奇"}],
		"scores": [{"id": 88, "items": [{"axisId": 5, "value": 77}]}],
	}
	var _svc2 = PERSONALITY_SERVICE.new()
	Check(_svc2.Setup(_custom), "自定义性格表 Setup 成功")
	Check(_svc2.AxisIds() == [1, 5] and _svc2.AxisName(5) == "好奇", "新增性格维度即生效")
	Check(is_equal_approx(_svc2.Value(88, 5), 77.0) and is_equal_approx(_svc2.Value(88, 1), 0.0),
		"NPC 分数按维度 int id 读取、缺维度为 0")
	Check(not PERSONALITY_SERVICE.new().Setup(null), "无 assets 时 Setup 失败")
	var _bad := FakeAssets.new()
	_bad.data = {"axes": []}
	Check(not PERSONALITY_SERVICE.new().Setup(_bad), "缺维度 Setup 失败")
	# 门面空壳 / 挂 / 拔
	Check(not PERSONALITY_MGR.IsLive(), "性格门面初始未挂")
	Check(PERSONALITY_MGR.Instance is NULL_PERSONALITY, "性格门面初始是空壳")
	Check(PERSONALITY_MGR.Instance.Scores(4).is_empty() and PERSONALITY_MGR.Instance.Value(4, 1) == 0.0,
		"空壳没有性格分")
	PERSONALITY_MGR.Bind(_svc)
	Check(PERSONALITY_MGR.IsLive() and is_equal_approx(PERSONALITY_MGR.Instance.Value(4, 1), 10.0),
		"Bind 后性格分可读")
	PERSONALITY_MGR.Unbind(_svc)
	Check(not PERSONALITY_MGR.IsLive() and PERSONALITY_MGR.Instance is NULL_PERSONALITY, "Unbind 回空壳")
	PERSONALITY_MGR.Bind(_svc)


func TestMirror() -> void:
	var _ai = AISERVICE.new()
	var _actor := {"uid": "probe:score:4", "name": "泼皮", "side": "neutral", "ai": "",
		"hp": 1.0, "maxHp": 1.0, "personality": "rogue", "npcId": "4"}
	var _ctx: Dictionary = _ai.ContextWithBb(_actor, {})
	var _bb: Dictionary = _ctx.get("bb", {})
	Check(is_equal_approx(float(_bb.get("personality.1", -1.0)), 10.0)
		and is_equal_approx(float(_bb.get("personality.3", -1.0)), 90.0),
		"ContextWithBb 镜像 personality.<轴id>（%s）" % str(_bb.get("personality.1")))
	var _reject: Dictionary = _ai.WriteBlackboard("set", {"key": "personality.1", "value": 99}, _ctx)
	Check(not bool(_reject.get("success", true))
		and is_equal_approx(float(_bb.get("personality.1", -1.0)), 10.0),
		"图里写 personality.* 被拒，镜像不变")
	# 拔库后不再镜像并清掉旧键
	var _svc = PERSONALITY_SERVICE.new()
	_svc.Setup(RealAssets.new())
	PERSONALITY_MGR.Unbind(PERSONALITY_MGR.Instance)
	var _ctx2: Dictionary = _ai.ContextWithBb(_actor, {})
	var _bb2: Dictionary = _ctx2.get("bb", {})
	Check(not _bb2.has("personality.1"), "拔性格库后黑板不残留 personality.*")
	PERSONALITY_MGR.Bind(_svc)


func TestScoringMath() -> void:
	var _values := AILOGIC.ScoreValuesOf({"happy": 40.0, "angry": 20.0},
		{1: 60.0, 2: 30.0})
	Check(is_equal_approx(float(_values.get("emotion.happy", 0.0)), 40.0)
		and is_equal_approx(float(_values.get("personality.1", 0.0)), 60.0),
		"ScoreValuesOf 合并 emotion.* 与 personality.*")
	var _score := AILOGIC.LinearScore(2.0,
		{"personality.1": 0.5, "emotion.angry": -0.2, "emotion.happy": 0.0}, _values)
	Check(is_equal_approx(_score, 2.0 + 60.0 * 0.5 - 20.0 * 0.2),
		"线性打分 = 基础分 + Σ(分值×系数)（%s）" % str(_score))
	Check(AILOGIC.BestScoreIndex([1.0, 9.0, 9.0, -2.0]) == 1, "同分取靠前的最高分下标")
	Check(AILOGIC.WeightedScoreIndex([1.0, 3.0, 0.0], 0.0) == 0
		and AILOGIC.WeightedScoreIndex([1.0, 3.0, 0.0], 0.9) == 1,
		"按分加权随机按 roll 落点")
	Check(AILOGIC.WeightedScoreIndex([-5.0, -2.0], 0.9) == 1
		and AILOGIC.WeightedScoreIndex([-2.0, -5.0], 0.9) == 0,
		"全为非正分退回最高分")


func TestScoreSelector() -> void:
	var _ai = AISERVICE.new()
	var _mod := FakeModule.new()
	_mod.assetsRef = RealAssets.new()
	Check(_ai.Setup(_mod), "AIService.Setup 成功（按分选择）")
	# 进攻型 actor 4：文雅 10 / 外向 85 / 胆大 90；不得知的类型 1 用于 recite 失败回落
	var _actor := {"uid": "probe:scoreTree:4", "name": "泼皮", "side": "neutral", "ai": "",
		"hp": 1.0, "maxHp": 1.0, "personality": "rogue", "npcId": "4"}
	# 1) 硬条件先筛：候选 A 条件不成立 → 不参与比较；B 分低于 C → 选 C
	var _tree1 := {"id": "probeScore1", "type": "behaviorTree", "tree": {"root": {
		"id": "root", "type": "scoreSelector", "props": {"mode": "max"}, "children": [
			_makeCandidate("candA", {"check": "gte", "left": "bb", "key": "personality.1", "value": 50}, 999.0, {}),
			_makeCandidate("candB", {}, 0.0, {"personality.3": 1.0}),
			_makeCandidate("candC", {}, 95.0, {}),
		]}}}
	var _intent1: Dictionary = _ai.ChooseIntentFromTree(_actor, {"roll": 0.0}, _tree1)
	Check(str(_intent1.get("state", "")) == "candC",
		"scoreSelector：条件不成立候选被淘汰，max 取最高分（%s）" % str(_intent1))
	# 2) 权重让升高：B 的 personality.3 权重从 1 改 2 → 180 > 95
	var _tree2 := {"id": "probeScore2", "type": "behaviorTree", "tree": {"root": {
		"id": "root", "type": "scoreSelector", "props": {"mode": "max"}, "children": [
			_makeCandidate("candB", {}, 0.0, {"personality.3": 2.0}),
			_makeCandidate("candC", {}, 95.0, {}),
		]}}}
	var _intent2: Dictionary = _ai.ChooseIntentFromTree(_actor, {}, _tree2)
	Check(str(_intent2.get("state", "")) == "candB",
		"scoreSelector：性格权重参与打分并反超（%s）" % str(_intent2))
	# 3) 加权随机用 ctx.roll 落点稳定
	var _tree3 := {"id": "probeScore3", "type": "behaviorTree", "tree": {"root": {
		"id": "root", "type": "scoreSelector", "props": {"mode": "weighted"}, "children": [
			_makeCandidate("candB", {}, 0.0, {"personality.3": 1.0}),
			_makeCandidate("candC", {}, 0.0, {"personality.1": 1.0}),
		]}}}
	# actor 4：B 90 / C 10，roll=0 抽 B，roll=0.95 抽 C
	var _intent3a: Dictionary = _ai.ChooseIntentFromTree(_actor, {"roll": 0.0}, _tree3)
	var _intent3b: Dictionary = _ai.ChooseIntentFromTree(_actor, {"roll": 0.95}, _tree3)
	Check(str(_intent3a.get("state", "")) == "candB" and str(_intent3b.get("state", "")) == "candC",
		"scoreSelector：weighted 按分数与 roll 抽分支（%s / %s）"
			% [str(_intent3a.get("state", "")), str(_intent3b.get("state", ""))])
	# 4) 最高分候选用 recite 但该 NPC 不会该类型 → 失败后继续次高分候选
	var _ksvc = KNOWLEDGE_SERVICE.new()
	_ksvc.Setup(RealAssets.new())
	KNOWLEDGE_MGR.Bind(_ksvc)
	var _tree4 := {"id": "probeScore4", "type": "behaviorTree", "tree": {"root": {
		"id": "root", "type": "scoreSelector", "props": {"mode": "max"}, "children": [
			_makeCandidate("tryRecite", {}, 100.0, {}, {"action": "recite", "category": 1}),
			_makeCandidate("fallback", {}, 1.0, {}),
		]}}}
	var _intent4: Dictionary = _ai.ChooseIntentFromTree(_actor, {}, _tree4)
	Check(str(_intent4.get("state", "")) == "fallback",
		"scoreSelector：选中候选执行失败后按分数顺序回落后备（%s）" % str(_intent4))
	KNOWLEDGE_MGR.Unbind(_ksvc)


func _makeCandidate(id: String, condition: Dictionary, baseScore: float, weights: Dictionary,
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


func TestDialogueScoring() -> void:
	# 绑定真实关系库取 4>6 grudge 种子 10
	var _rel = RELATION_SERVICE.new()
	Check(_rel.Setup(RealAssets.new()), "关系服务 Setup 成功（对白关系筛）")
	RELATION_MGR.Bind(_rel)
	# 性格库已在 TestPersonalityService 末尾绑定：NPC4 文雅 10 / 外向 85 / 胆大 90
	var _units := {
		"npc4": {"obj": {"id": "npc4", "name": "泼皮", "variant": "4"}, "row": {"id": 4}},
		"npc6": {"obj": {"id": "npc6", "name": "王二", "variant": "6"}, "row": {"id": 6}},
	}
	var _data := {"lines": {
		"lineWeight": {"text": [
			"普通句",
			{"text": "开心句", "weights": {"emotion.happy": 2.0}},
			{"text": "文雅句", "weights": {"personality.1": 10.0}},
		], "seconds": 3.0},
		"lineRelPass": {"text": [
			{"text": "关系近句", "baseScore": 100.0,
				"relation": {"axis": "grudge", "compare": "gte", "value": 5}},
			{"text": "兜底句", "baseScore": 1.0},
		], "seconds": 3.0},
		"lineRelFail": {"text": [
			{"text": "关系近句", "baseScore": 100.0,
				"relation": {"axis": "grudge", "compare": "gte", "value": 99}},
			{"text": "兜底句", "baseScore": 1.0},
		], "seconds": 3.0},
		"vendor.retort": {"text": ["旧句一", "旧句二"], "seconds": 3.0},
	}}
	var _said: Array = []
	var _emotions := {"happy": 60.0}
	var _speech = NPC_SPEECH.new()
	_speech.Setup(_units, _data,
		func(_speaker: String, text: String, _sec: float, _tone: String,
				_sn: String, _tn: String, _tid: String) -> void:
			_said.append(text),
		Callable(), Callable(), Callable(),
		func(_npcId: String) -> Dictionary:
			return _emotions)
	# 情绪权重 60*2=120 > 文雅 10*10=100 → 开心句
	_speech.SayLine("npc4", "lineWeight", "")
	Check(str(_said.back()) == "开心句",
		"对白候选按情绪权重算分取最高（%s）" % str(_said.back()))
	# 情绪降为 0 → 文雅句胜出
	_emotions["happy"] = 0.0
	_speech.SayLine("npc4", "lineWeight", "")
	Check(str(_said.back()) == "文雅句",
		"对白候选按性格权重算分取最高（%s）" % str(_said.back()))
	# 关系门槛：4>6 grudge=10，gte 5 通过
	_speech.SayLine("npc4", "lineRelPass", "npc6")
	Check(str(_said.back()) == "关系近句",
		"对白候选关系条件通过时参与打分（%s）" % str(_said.back()))
	# gte 99 不通过 → 淘汰，落兜底句
	_speech.SayLine("npc4", "lineRelFail", "npc6")
	Check(str(_said.back()) == "兜底句",
		"对白候选关系条件不满足被淘汰（%s）" % str(_said.back()))
	# 旧字符串候选仍可用
	_speech.SayLine("npc4", "vendor.retort", "")
	Check(str(_said.back()) in ["旧句一", "旧句二"],
		"旧字符串候选仍能随机选出一句（%s）" % str(_said.back()))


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
