extends SceneTree

## 知识库冒烟（3.2 类别化）：
##   1) KnowledgeService 读真实 knowledge.json：int 类别 id / 条目 id / 类别→条目索引；
##   2) Expand 展开 {knowledge:类别id}：按说话人自己的索引取条目内容，没配说兜底句；
##   3) 门面 KnowledgeMgr：空壳占位符原样保留，挂/拔/单认当前服务；
##   4) 对白层 NpcSpeech：知识占位符按类别索引展开 + SayText 直接念现成文本并展开方位；
##   5) 念知识动作 recite：AIService 检查说话人有没有该类别（没有则失败让树落下一分支）；
##      GridBrain.TickNpcRecite 同状态只说一次、目标按身份/类别解析、找不到目标不说、可独白；
##   6) 加类别 / 条目 / 索引只改数据即生效，代码不点名。
## 真实规则表（res://Assets/Config/data），假 assets 喂服务，不依赖 Kernel。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/KnowledgeProbe.gd

const KNOWLEDGE_SERVICE := preload("res://Assets/Scripts/AI/libraries/knowledge/KnowledgeService.gd")
const KNOWLEDGE_MGR := preload("res://Assets/Scripts/AI/libraries/knowledge/KnowledgeMgr.gd")
const NULL_KNOWLEDGE := preload("res://Assets/Scripts/AI/libraries/knowledge/NullKnowledgeService.gd")
const NPC_SPEECH := preload("res://Assets/Scripts/Adventure/NpcSpeech.gd")
const NPC_BRAIN := preload("res://Assets/Scripts/Adventure/NpcBrain.gd")
const NPC_WORLD := preload("res://Assets/Scripts/Adventure/NpcWorld.gd")
const AISERVICE := preload("res://Assets/Scripts/AI/AIService.gd")
const RELATION_SERVICE := preload("res://Assets/Scripts/AI/libraries/relation/RelationService.gd")
const RELATION_MGR := preload("res://Assets/Scripts/AI/libraries/relation/RelationMgr.gd")
const AIMGR := preload("res://Assets/Scripts/AI/AIMgr.gd")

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


func _initialize() -> void:
	Run()


func Run() -> void:
	TestService()
	TestFacade()
	TestSpeech()
	TestDirection()
	TestReciteAction()
	TestDialogueScoring()
	Finish()


func TestService() -> void:
	var _svc = KNOWLEDGE_SERVICE.new()
	Check(_svc.Setup(RealAssets.new()), "KnowledgeService.Setup 成功（真实 knowledge.json）")
	Check(_svc.types.size() == 4 and _svc.ItemDef(1).size() > 0 and _svc.ItemDef(6).size() > 0 and _svc.ItemDef(7).size() > 0,
		"知识类别与条目来自数据表（%d 类）" % _svc.types.size())
	Check(_svc.types.get(1, {}).get("name") == "本地传闻" and _svc.types.get(3, {}).get("name") == "常识",
		"类别中文名来自数据")
	Check(str(_svc.ItemDef(1).get("name", "")) == "客栈在哪", "条目中文名来自数据")
	Check(_svc.ItemText(1).contains("客栈"), "条目内容来自数据")
	Check(int(_svc.ItemDef(1).get("typeId", 0)) == 1 and int(_svc.ItemDef(3).get("typeId", 0)) == 2, "条目类别是 int id")
	Check(_svc.UnknownLine() == "这个我可说不上来。", "未知兜底句来自数据（%s）" % _svc.UnknownLine())
	# 每个 NPC 的类别→条目索引（同类别可按自己的索引选不同条目）
	Check(_svc.CandidatesOf(5, 1)[0] == 1 and _svc.CandidatesOf(6, 1)[0] == 5,
		"柳氏与商贩的本地传闻候选首位各不同（%s / %s）" % [str(_svc.CandidatesOf(5, 1)), str(_svc.CandidatesOf(6, 1))])
	Check(_svc.CandidatesOf(6, 2)[0] == 3, "商贩的人物类别首选柳氏其人")
	Check(_svc.CandidatesOf(8, 3) == [6] and _svc.CandidatesOf(8, 1).is_empty(), "沈药师会常识但不会本地传闻")
	Check(_svc.CandidatesOf(999, 1).is_empty() and _svc.TextOfType(999, 1) == "", "未知 NPC 什么都不掌握")
	Check(_svc.CandidatesOf(6, 1) == [5, 1] and _svc.CandidatesOf(6, 2) == [3, 4],
		"商贩同类别保留多条候选且保序（%s / %s）" % [str(_svc.CandidatesOf(6, 1)), str(_svc.CandidatesOf(6, 2))])
	# 展开占位符：按类别查说话人自己的索引
	var _token := "客栈在哪？{knowledge:1}"
	var _known: String = _svc.Expand(5, _token)
	Check(_known == "客栈在哪？" + _svc.ItemText(1),
		"柳氏的本地传闻展开成自己选的客栈内容（%s）" % _known)
	var _known6: String = _svc.Expand(6, "客官照顾生意。{knowledge:1}")
	Check(_known6 == "客官照顾生意。" + _svc.ItemText(5),
		"商贩的本地传闻展开成庙里的传闻（%s）" % _known6)
	var _wife: String = _svc.Expand(6, "柳家嫂子。{knowledge:2}")
	Check(_wife == "柳家嫂子。" + _svc.ItemText(3),
		"商贩的人物类别展开成柳氏其人（%s）" % _wife)
	var _unknown: String = _svc.Expand(8, _token)
	Check(_unknown == "客栈在哪？" + _svc.UnknownLine(),
		"没配该类别时说兜底句（%s）" % _unknown)
	# 多占位符
	var _multi: String = _svc.Expand(1,
		"{knowledge:1} / {knowledge:2}")
	Check(_multi == _svc.ItemText(1) + " / " + _svc.ItemText(4),
		"多占位符逐个替换（%s）" % _multi)
	# 未知类别 / 旧字符串 id / 非数字都按没掌握处理
	var _missing: String = _svc.Expand(1, "{knowledge:999}")
	Check(_missing == _svc.UnknownLine(), "未知类别 id 按没掌握处理")
	Check(_svc.Expand(1, "{knowledge:innLocation}") == _svc.UnknownLine(),
		"旧的字符串条目 id 不再是合法占位符")
	Check(_svc.Expand(1, "今天天气不错") == "今天天气不错", "无占位符原样返回")
	Check(_svc.HasToken("{knowledge:1}") and not _svc.HasToken("普通台词"), "HasToken 判定正确")
	# 加类别 / 条目 / 索引只改数据即生效
	var _more := FakeAssets.new()
	_more.data = {
		"types": [{"id": 1, "name": "本地传闻"}, {"id": 4, "name": "夕阳诗"}],
		"knowledge": [
			{"id": 1, "typeId": 1, "name": "客栈在哪", "text": "客栈在东边。"},
			{"id": 7, "typeId": 4, "name": "夕阳其一", "text": "落日熔金。", "weights": {"personality.1": 1.0}},
			{"id": 8, "typeId": 4, "name": "夕阳其二", "text": "晚霞满天。", "weights": {"personality.2": 1.0}},
		],
		"knowers": [
			{"id": 99, "items": [{"typeId": 4, "itemIds": [7, 8]}]},
			{"id": 100, "items": [{"typeId": 4, "itemIds": [8]}]},
		],
		"unknownLine": "不知道。",
	}
	var _moreSvc = KNOWLEDGE_SERVICE.new()
	Check(_moreSvc.Setup(_more), "自定义类别/条目规则表 Setup 成功")
	Check(_moreSvc.types.size() == 2 and _moreSvc.types.get(4, {}).get("name") == "夕阳诗", "新增类别即生效")
	Check(_moreSvc.Expand(99, "{knowledge:4}") == "落日熔金。"
		and _moreSvc.Expand(100, "{knowledge:4}") == "晚霞满天。",
		"同类别不同 NPC 索引说不同条目")
	Check(_moreSvc.Expand(99, "{knowledge:4}") == "落日熔金。",
		"多候选时台词占位符默认取第一条")
	Check(_moreSvc.PickText(99, 4, {"personality.1": 10.0, "personality.2": 0.0}) == "落日熔金。"
		and _moreSvc.PickText(99, 4, {"personality.1": 0.0, "personality.2": 10.0}) == "晚霞满天。",
		"念知识多候选按权重与当前分值线性打分挑")
	Check(_moreSvc.Expand(99, "{knowledge:1}") == "不知道。",
		"没配类别时使用数据里的 unknownLine")
	# 非法 / 空数据 Setup 失败
	Check(not KNOWLEDGE_SERVICE.new().Setup(null), "无 assets 时 Setup 失败")
	var _bad := FakeAssets.new()
	_bad.data = {"types": [], "knowledge": [], "knowers": []}
	Check(not KNOWLEDGE_SERVICE.new().Setup(_bad), "缺类别/条目 Setup 失败")
	# 现有 npcSpeech.json 三处知识占位符都改成类别 id，按各说话人自己的索引都能说出内容、不落兜底句
	var _speechRaw: Variant = JSON.parse_string(FileAccess.get_file_as_string(
		"res://Assets/Config/data/npcSpeech.json"))
	var _speechOk := _speechRaw is Dictionary
	var _speechHits := 0
	if _speechRaw is Dictionary:
		for _owner in ["5", "6"]:
			var _block: Dictionary = (_speechRaw as Dictionary).get(_owner, {})
			var _expanded := _collectKnowledgeLines(_block)
			for _lineRaw in _expanded:
				var _line := str(_lineRaw)
				var _result: String = _svc.Expand(int(_owner), _line)
				_speechHits += 1
				if _result.contains("{knowledge:") or _result == _svc.UnknownLine():
					_speechOk = false
	Check(_speechOk and _speechHits == 3,
		"真实 npcSpeech.json 的 3 处知识占位符都能按说话人索引展开（%d 处）" % _speechHits)


func _collectKnowledgeLines(node: Variant) -> Array:
	var _out: Array = []
	if node is String:
		if str(node).contains("{knowledge:"):
			_out.append(str(node))
	elif node is Array:
		for _item in (node as Array):
			_out.append_array(_collectKnowledgeLines(_item))
	elif node is Dictionary:
		for _value in (node as Dictionary).values():
			_out.append_array(_collectKnowledgeLines(_value))
	return _out


func TestFacade() -> void:
	Check(not KNOWLEDGE_MGR.IsLive(), "知识门面初始未挂")
	Check(KNOWLEDGE_MGR.Instance is NULL_KNOWLEDGE, "知识门面初始是空壳")
	Check(KNOWLEDGE_MGR.Instance.TextOfType(1, 1) == ""
		and KNOWLEDGE_MGR.Instance.CandidatesOf(1, 1).is_empty(), "空壳谁都不掌握")
	var _token := "问：{knowledge:1}"
	Check(KNOWLEDGE_MGR.Instance.Expand(5, _token) == _token, "空壳占位符原样保留")
	var _svc = KNOWLEDGE_SERVICE.new()
	_svc.Setup(RealAssets.new())
	KNOWLEDGE_MGR.Bind(_svc)
	Check(KNOWLEDGE_MGR.IsLive(), "Bind 后 live")
	Check(KNOWLEDGE_MGR.Instance.TextOfType(5, 1) != "", "Bind 后类别索引可取到内容")
	KNOWLEDGE_MGR.Unbind(_svc)
	Check(not KNOWLEDGE_MGR.IsLive() and KNOWLEDGE_MGR.Instance is NULL_KNOWLEDGE, "Unbind 回空壳")


func TestSpeech() -> void:
	var _units := {
		"npc_5": {"row": {"id": 5}, "obj": {"id": "npc_5", "name": "柳氏", "variant": "5"}},
		"npc_6": {"row": {"id": 6}, "obj": {"id": "npc_6", "name": "商贩", "variant": "6"}},
		"npc_8": {"row": {"id": 8}, "obj": {"id": "npc_8", "name": "沈药师", "variant": "8"}},
	}
	var _data := {"lines": {
		"probe.know": {"text": ["客栈在哪？{knowledge:1}"], "seconds": 3.0},
		"probe.wife": {"text": ["柳家嫂子。{knowledge:2}"], "seconds": 3.0},
	}}
	var _said: Array = []
	var _say := func(_npcId: String, text: String, _sec: float, _tone: String,
			_speaker: String, _target: String, _targetId: String) -> void:
		_said.append(text)
	var _speech = NPC_SPEECH.new()
	_speech.Setup(_units, _data, _say, Callable(), Callable(),
		func(_npcId: String, kind: String) -> String:
			return "在东边，大概 20 步远" if kind == "inn" else "在南边，大概 30 步远")
	# 拔库：占位符原样显示
	_speech.SayLine("npc_5", "probe.know", "")
	Check(str(_said.back()) == "客栈在哪？{knowledge:1}",
		"拔库时占位符原样显示（%s）" % str(_said.back()))
	# 挂库：按各自类别索引取内容，内容里的方位占位符再按地图展开
	var _svc = KNOWLEDGE_SERVICE.new()
	_svc.Setup(RealAssets.new())
	KNOWLEDGE_MGR.Bind(_svc)
	_speech.SayLine("npc_5", "probe.know", "")
	Check(str(_said.back()) == "客栈在哪？客栈在东边，大概 20 步远，门口挂着幌子。",
		"柳氏说出自己索引的客栈内容并展开方位（%s）" % str(_said.back()))
	_speech.SayLine("npc_6", "probe.know", "")
	Check(str(_said.back()) == "客栈在哪？庙在南边，大概 30 步远，听说供的那尊像夜里会发光。",
		"商贩同一类别说另一条（庙里的传闻，%s）" % str(_said.back()))
	_speech.SayLine("npc_6", "probe.wife", "")
	Check(str(_said.back()).begins_with("柳家嫂子。柳家娘子"),
		"商贩人物类别说出柳氏其人（%s）" % str(_said.back()))
	_speech.SayLine("npc_8", "probe.know", "")
	Check(str(_said.back()) == "客栈在哪？" + _svc.UnknownLine(),
		"沈药师没配本地传闻说兜底句（%s）" % str(_said.back()))
	# SayText：念知识动作直接说一段文本，也走方位展开与同一条气泡链路
	_said.clear()
	var _meta: Dictionary = _speech.SayText("npc_5", "客栈{place:inn}，门口挂着幌子。", "")
	Check(not _said.is_empty() and str(_said.back()) == "客栈在东边，大概 20 步远，门口挂着幌子。",
		"SayText 展开知识里的方位占位符（%s）" % str(_said.back() if not _said.is_empty() else ""))
	Check(float(_meta.get("seconds", 0.0)) > 0.0, "SayText 回传气泡时长")
	KNOWLEDGE_MGR.Unbind(_svc)


func TestDirection() -> void:
	var _logic = preload("res://Assets/Scripts/Adventure/DirectionLogic.gd")
	var _from := Vector2i(100, 100)
	Check(_logic.DirectionOf(_from, Vector2i(120, 100)) == "东边", "正东 → 东边")
	Check(_logic.DirectionOf(_from, Vector2i(80, 100)) == "西边", "正西 → 西边")
	Check(_logic.DirectionOf(_from, Vector2i(100, 120)) == "南边", "正南（y 增大）→ 南边")
	Check(_logic.DirectionOf(_from, Vector2i(100, 80)) == "北边", "正北（y 减小）→ 北边")
	Check(_logic.DirectionOf(_from, Vector2i(120, 120)) == "东南边", "右下 → 东南边")
	Check(_logic.DirectionOf(_from, Vector2i(80, 120)) == "西南边", "左下 → 西南边")
	Check(_logic.DirectionOf(_from, Vector2i(120, 80)) == "东北边", "右上 → 东北边")
	Check(_logic.DirectionOf(_from, Vector2i(80, 80)) == "西北边", "左上 → 西北边")
	Check(_logic.DirectionOf(_from, _from) == "这儿", "同格 → 这儿")
	Check(_logic.DirectionOf(_from, Vector2i(102, 101)) == "附近", "很近 → 附近")
	var _desc: String = _logic.Describe(_from, Vector2i(100, 140))
	Check(_desc == "在南边，大概 40 步远", "Describe 拼出方位与步数（%s）" % _desc)


func TestReciteAction() -> void:
	var _svc = KNOWLEDGE_SERVICE.new()
	_svc.Setup(RealAssets.new())
	KNOWLEDGE_MGR.Bind(_svc)
	# 1) AIService：有该类别才透传，没有则动作失败可让选择器落下一分支
	var _ai = AISERVICE.new()
	var _actor6 := {"uid": "probe:6", "name": "商贩", "side": "neutral", "ai": "",
		"hp": 1.0, "maxHp": 1.0, "personality": "default", "npcId": "6"}
	var _actor8 := {"uid": "probe:8", "name": "沈药师", "side": "neutral", "ai": "",
		"hp": 1.0, "maxHp": 1.0, "personality": "default", "npcId": "8"}
	var _res6: Dictionary = _ai.RunActionNode({"action": "recite", "category": 1}, _actor6, {})
	Check(bool(_res6.get("success", false)) and str((_res6.get("action", {}) as Dictionary).get("action", "")) == "recite",
		"recite：商贩会本地传闻 → 动作成功并透传")
	var _res8: Dictionary = _ai.RunActionNode({"action": "recite", "category": 1}, _actor8, {})
	Check(not bool(_res8.get("success", false)), "recite：没配该类别 → 动作失败")
	# 空白 target 从黑板 target.npc 补齐（和 3.1 动作一致）
	var _resBb: Dictionary = _ai.RunActionNode({"action": "recite", "category": 1}, _actor6,
		{"bb": {"target.npc": "npc9"}})
	Check(str((_resBb.get("action", {}) as Dictionary).get("target", "")) == "npc9",
		"recite：黑板目标补进 target（%s）" % str((_resBb.get("action", {}) as Dictionary).get("target", "")))
	# BT：会类别走 recite 分支，不会落到下一分支
	var _tree := {"id": "probeReciteTree", "type": "behaviorTree", "tree": {"root": {
		"id": "root", "type": "selector", "children": [
			{"id": "knownBranch", "type": "sequence", "children": [
				{"id": "knownRecite", "type": "action", "props": {"action": "recite", "category": 1}},
			]},
			{"id": "fallbackBranch", "type": "action", "props": {"action": "wait", "stateName": "fallback"}},
		]}}}
	var _intent6: Dictionary = _ai.ChooseIntentFromTree(_actor6, {}, _tree)
	Check(str((_intent6.get("action", {}) as Dictionary).get("action", "")) == "recite",
		"BT：会类别 → 选到 recite（%s）" % str(_intent6))
	var _intent8: Dictionary = _ai.ChooseIntentFromTree(_actor8, {}, _tree)
	Check(str((_intent8.get("action", {}) as Dictionary).get("action", "")) == "wait"
		and str(_intent8.get("state", "")) == "fallback",
		"BT：不会类别 → 落到下一分支（%s）" % str(_intent8))

	# 2) GridBrain.TickNpcRecite：说一次、同状态不重复、按扫描解析目标
	var _said: Array = []
	var _faced: Array = []
	var _scan: Array = []
	var _world = NPC_WORLD.new()
	_world.rng = RandomNumberGenerator.new()
	_world.KnowledgeText = func(npcId: int, typeId: int, scoreValues: Dictionary) -> String:
		return KNOWLEDGE_MGR.Instance.PickText(npcId, typeId, scoreValues)
	_world.SayText = func(speakerId: String, text: String, targetId: String) -> Dictionary:
		_said.append({"speaker": speakerId, "text": text, "target": targetId})
		return {"seconds": 2.5}
	_world.SetFacing = func(_unit: Dictionary, direction: int) -> void:
		_faced.append(direction)
	_world.NpcScan = func(_cell: Vector2i, _radius: float) -> Array:
		return _scan
	_world.HoldDialogue = func(_npcId: String, _seconds: float, _sourceId: String) -> void:
		pass
	var _brain = NPC_BRAIN.new()
	_brain.Setup(_world)
	var _unit := MakeUnit("npc6", "6", Vector2i(50, 50))
	_unit["aiAction"] = {"action": "recite", "category": 1}
	_brain.TickNpcRecite(_unit)
	Check(_said.size() == 1 and str(_said[0].get("speaker", "")) == "npc6"
		and str(_said[0].get("text", "")) == _svc.ItemText(5) and str(_said[0].get("target", "")) == "",
		"recite 执行：商贩无目标独白念本地传闻（%s）" % str(_said))
	Check(bool(_unit.get("sayFired", false)), "recite 执行：同状态标记 sayFired")
	_brain.TickNpcRecite(_unit)
	Check(_said.size() == 1, "recite 执行：同状态重复拍不重复说")
	# 不会类别的 NPC 不出声
	var _silent := MakeUnit("npc8", "8", Vector2i(50, 50))
	_silent["aiAction"] = {"action": "recite", "category": 1}
	_brain.TickNpcRecite(_silent)
	Check(_said.size() == 1 and not bool(_silent.get("sayFired", false)), "recite 执行：没该类别不出声")
	# 有目标：按 targetTags 找最近匹配并转身
	_scan.clear()
	_scan.append_array([
		{"id": "npc6", "cell": Vector2i(50, 50), "dist": 0.0, "angry": false, "variant": "6", "kind": "npc", "tags": ["npc"]},
		{"id": "npc9", "cell": Vector2i(52, 50), "dist": 2.0, "angry": false, "variant": "9", "kind": "npc", "tags": ["npc"]},
	])
	var _targeted := MakeUnit("npc6", "6", Vector2i(50, 50))
	_targeted["aiAction"] = {"action": "recite", "category": 1, "targetTags": ["npc"], "dist": 8}
	_said.clear()
	_faced.clear()
	_brain.TickNpcRecite(_targeted)
	Check(_said.size() == 1 and str(_said[0].get("target", "")) == "npc9",
		"recite 执行：targetTags 解析到最近目标（%s）" % str(_said))
	Check(not _faced.is_empty(), "recite 执行：有目标时面向目标")
	# 写了目标但附近没匹配：转为独白念出，保证流程能往下走
	_scan.clear()
	_scan.append({"id": "npc6", "cell": Vector2i(50, 50), "dist": 0.0, "angry": false, "variant": "6", "kind": "npc", "tags": ["npc"]})
	var _missing := MakeUnit("npc6", "6", Vector2i(50, 50))
	_missing["aiAction"] = {"action": "recite", "category": 1, "target": "999", "dist": 8}
	_said.clear()
	_brain.TickNpcRecite(_missing)
	Check(_said.size() == 1 and str(_said[0].get("target", "")) == "" and bool(_missing.get("sayFired", false)),
		"recite 执行：指定目标没找到时独白兜底念出")
	# hold：进入状态的最短持续时间由通用 Enter 读取
	var _hold := MakeUnit("npc6d", "6", Vector2i(50, 50))
	_brain.Enter(_hold, "reciteHold", {"action": "recite", "category": 1, "hold": 2.5})
	Check(is_equal_approx(float(_hold.get("aiHold", 0.0)), 2.5),
		"recite：hold 参数进入 aiHold（%s）" % str(_hold.get("aiHold", 0.0)))
	KNOWLEDGE_MGR.Unbind(_svc)


func MakeUnit(objId: String, variant: String, cell: Vector2i) -> Dictionary:
	return {
		"obj": {"id": objId, "name": "probe", "variant": variant, "type": "npc"},
		"row": {"id": variant},
		"cell": cell,
		"aiAction": {},
		"aiState": "",
		"aiKind": "",
		"sayFired": false,
		"socialUntil": 0.0,
		"socialPartner": "",
		"socialRole": "",
	}


func TestDialogueScoring() -> void:
	var _rel = RELATION_SERVICE.new()
	Check(_rel.Setup(RealAssets.new()), "对白打分：关系服务 Setup 成功")
	RELATION_MGR.Bind(_rel)
	var _ai = AISERVICE.new()
	_ai.LoadPersonalityRules(JSON.parse_string(FileAccess.get_file_as_string(
		"res://Assets/Config/data/personality.json")))
	AIMGR.Bind(_ai)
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
	}}
	var _said: Array = []
	var _emotions := {"happy": 60.0}
	var _speech = NPC_SPEECH.new()
	_speech.Setup(_units, _data,
		func(_speaker: String, text: String, _sec: float, _tone: String,
				_sn: String, _tn: String, _tid: String) -> void:
			_said.append(text),
		Callable(), Callable(), Callable(),
		func(_npcId: String) -> Dictionary: return _emotions)
	_speech.SayLine("npc4", "lineWeight", "")
	Check(str(_said.back()) == "开心句", "对白按情绪权重算分取最高（%s）" % str(_said.back()))
	_emotions["happy"] = 0.0
	_speech.SayLine("npc4", "lineWeight", "")
	Check(str(_said.back()) == "文雅句", "对白按性格权重算分取最高（%s）" % str(_said.back()))
	_speech.SayLine("npc4", "lineRelPass", "npc6")
	Check(str(_said.back()) == "关系近句", "对白关系条件通过参与打分（%s）" % str(_said.back()))
	_speech.SayLine("npc4", "lineRelFail", "npc6")
	Check(str(_said.back()) == "兜底句", "对白关系条件不满足被淘汰（%s）" % str(_said.back()))
	AIMGR.Unbind(_ai)
	RELATION_MGR.Unbind(_rel)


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
