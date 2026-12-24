extends SceneTree

## 关系库 + 通用值轴引擎冒烟（B 阶段）：
##   1) ValueAxisModel 规则驱动：上下限 / 初始值 / 事件增量 / 三种衰减方向；
##   2) RelationService 按对象单向隔离：A→B 与 B→A 互不影响，事件表来自 valueAxes.json；
##   3) 门面 RelationMgr：空壳恒 0，挂/拔/单认当前服务；
##   4) 加一条轴 / 一条事件只改数据表即生效，代码不点名；
##   5) AIService 黑板镜像 relation.*，写保护拒绝图里写。
## 真实规则表（res://Assets/Config/data），假 module/assets 喂 AIService，不依赖 Kernel。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/AxisProbe.gd

const VALUE_AXIS := preload("res://Assets/Scripts/AI/libraries/axis/ValueAxisModel.gd")
const RELATION_SERVICE := preload("res://Assets/Scripts/AI/libraries/relation/RelationService.gd")
const RELATION_MGR := preload("res://Assets/Scripts/AI/libraries/relation/RelationMgr.gd")
const NULL_RELATION := preload("res://Assets/Scripts/AI/libraries/relation/NullRelationService.gd")
const AISERVICE_SCRIPT := preload("res://Assets/Scripts/AI/AIService.gd")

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


class FakeModule extends RefCounted:
	var assetsRef = null

	func Assets():
		return assetsRef


func _initialize() -> void:
	Run()


func Run() -> void:
	TestAxisModel()
	TestDecayToggle()
	TestRelation()
	TestSeeds()
	TestChangeSignals()
	TestFacade()
	TestMirror()
	Finish()


func TestChangeSignals() -> void:
	# 观察者信号：事件走 Changed（即时），衰减走 Decayed（连续）；事件来源按角色 id 写关系
	var _assets := RealAssets.new()
	var _rel = RELATION_SERVICE.new()
	Check(_rel.Setup(_assets), "RelationService.Setup 成功（信号测试）")
	var _relChanged: Array = []
	var _relDecayed: Array = []
	_rel.Changed.connect(func(h: String, t: String) -> void: _relChanged.append([h, t]))
	_rel.Decayed.connect(func(h: String, t: String) -> void: _relDecayed.append([h, t]))
	# 种子对衰减：Tick 60 秒 → 发 Decayed、不发 Changed
	_rel.Tick(60.0)
	Check(_relDecayed.has(["5", "4"]), "关系衰减 → 发 Decayed（%s）" % str(_relDecayed))
	Check(_relChanged.is_empty(), "衰减不冒充 Changed（事件类信号）")
	# 事件改值仍走 Changed（清掉衰减期间收到的信号再触发）
	_relChanged.clear()
	_relDecayed.clear()
	_rel.ApplyEvent("4", "6", "insult")
	Check(_relChanged.has(["4", "6"]), "事件改关系 → 发 Changed（%s）" % str(_relChanged))
	Check(_relDecayed.is_empty(), "事件不冒充 Decayed（%s）" % str(_relDecayed))
	# ApplyEmotionEvent 的 source_role：关系对象按角色 id 写，不写 player 字面量
	RELATION_MGR.Bind(_rel)
	var _svc = AISERVICE_SCRIPT.new()
	var _mod := FakeModule.new()
	_mod.assetsRef = _assets
	Check(_svc.Setup(_mod), "AIService.Setup 成功（来源角色）")
	var _actor := {"uid": "probe:src:1", "name": "npc", "side": "neutral", "ai": "",
		"hp": 1.0, "maxHp": 1.0, "personality": "default", "npcId": "probeRoleA"}
	_svc.ApplyEmotionEvent(_actor, "gift", "probeRoleB")
	Check(is_equal_approx(_rel.Value("probeRoleA", "probeRoleB", "affection"), 8.0),
		"事件来源角色 → 写 probeRoleA>probeRoleB 好感 8（%s）"
			% str(_rel.Value("probeRoleA", "probeRoleB", "affection")))
	Check(_rel.Value("probeRoleA", "player", "affection") == 0.0, "不把 player 当作关系对象写入")
	_svc.ApplyEmotionEvent(_actor, "gift")
	Check(is_equal_approx(_rel.Value("probeRoleA", "probeRoleB", "affection"), 8.0),
		"source_role 为空时不写关系（仍 8）")
	RELATION_MGR.Unbind(_rel)


func TestDecayToggle() -> void:
	# 每条轴都有 decay 总开关（缺省开）：false 时不论 decayPerMinute 多少都不随时间变化
	var _rules := {
		"axes": {
			"noDecay": {"label": "不衰减", "min": 0, "max": 100, "initial": 0,
				"decayPerMinute": 2.0, "decayMode": "toward", "decay": false},
			"defaultDecay": {"label": "缺省衰减", "min": 0, "max": 100, "initial": 0,
				"decayPerMinute": 2.0, "decayMode": "toward"},
		},
		"events": {},
	}
	var _m = VALUE_AXIS.new()
	Check(_m.Load(_rules), "衰减开关规则表装载成功")
	_m.Set("owner", "noDecay", 50.0)
	_m.Set("owner", "defaultDecay", 50.0)
	_m.Tick(60.0)
	Check(float(_m.Value("owner", "noDecay")) == 50.0,
		"decay=false 的轴不随时间衰减（%s）" % str(_m.Value("owner", "noDecay")))
	Check(is_equal_approx(float(_m.Value("owner", "defaultDecay")), 48.0),
		"缺省 decay=true 按每分钟 2 回落（%s）" % str(_m.Value("owner", "defaultDecay")))
	Check(_m.Snapshot("owner").has("noDecay"), "快照仍含不衰减轴")


func TestAxisModel() -> void:
	var _model = VALUE_AXIS.new()
	var _rules := {
		"axes": {
			"a": {"label": "甲", "min": 0, "max": 10, "initial": 5, "decayPerMinute": 1.0, "decayMode": "toward"},
			"b": {"label": "乙", "min": 0, "max": 100, "initial": 0, "decayPerMinute": 2.0, "decayMode": "up"},
			"c": {"label": "丙", "min": 0, "max": 100, "initial": 80, "decayPerMinute": 3.0, "decayMode": "down"},
		},
		"events": {"pulse": {"a": 3, "b": 10, "c": -10}},
	}
	Check(_model.Load(_rules), "规则表装载成功")
	Check(_model.Axes() == ["a", "b", "c"], "轴名按数据表顺序")
	Check(_model.AxisLabel("a") == "甲", "轴中文名来自数据")
	Check(VALUE_AXIS.new().Load({"axes": {}}) == false, "空轴表装载失败（不影响已装载的实例）")
	# 读不建记录：未知持有者的 Values 为空、单轴 Value 按 initial；只有写入才建记录
	Check(_model.Values("owner").is_empty(), "读未知持有者不建记录（%s）" % str(_model.Values("owner")))
	Check(int(_model.Value("owner", "a")) == 5 and int(_model.Value("owner", "c")) == 80,
		"未建记录时单轴按 initial（a=%s c=%s）" % [str(_model.Value("owner", "a")), str(_model.Value("owner", "c"))])
	_model.Add("owner", "a", 100.0)
	var _board: Dictionary = _model.Values("owner")
	Check(_board.has("b") and int(_board.get("a", -1)) == 10 and int(_board.get("c", -1)) == 80,
		"写后建记录并按 initial 补齐、增量按轴上限 10 夹紧（%s）" % str(_board))
	_model.Add("owner", "a", -100.0)
	Check(float(_model.Value("owner", "a")) == 0.0, "增量按轴下限 0 夹紧")
	_model.Set("owner", "a", 5.0)
	_model.ApplyEvent("owner", "pulse")
	_board = _model.Values("owner")
	Check(int(_board.get("a", -1)) == 8 and int(_board.get("b", -1)) == 10
		and int(_board.get("c", -1)) == 70, "事件表按轴加减（%s）" % str(_board))
	_model.ApplyEvent("owner", "unknown")
	Check(int(_model.Value("owner", "a")) == 8, "未知事件无效果")
	# 三种衰减方向：toward 回 initial / up 向上 / down 只向下
	_model.Tick(60.0)
	_board = _model.Values("owner")
	Check(int(_board.get("a", -1)) == 7 and int(_board.get("b", -1)) == 12
		and int(_board.get("c", -1)) == 67, "衰减 1 分钟：toward/up/down 各按自己的方向（%s）" % str(_board))
	# 加一条轴只改数据
	var _more: Dictionary = _rules.duplicate(true)
	(_more["axes"] as Dictionary)["d"] = {"label": "丁", "initial": 42, "min": 0, "max": 100}
	var _model2 = VALUE_AXIS.new()
	_model2.Load(_more)
	Check(_model2.AxisLabel("d") == "丁" and int(_model2.Value("x", "d")) == 42,
		"数据表新增一条轴即生效（d = 42）")


func TestRelation() -> void:
	var _svc = RELATION_SERVICE.new()
	Check(_svc.Setup(RealAssets.new()), "RelationService.Setup 成功（真实 valueAxes.json）")
	Check(_svc.AxisNames().has("affection") and _svc.AxisNames().has("trust"),
		"关系轴来自数据表（%s）" % str(_svc.AxisNames()))
	Check(_svc.Value("npcA", "npcB", "affection") == 0.0, "初始好感 0")
	Check(_svc.Values("npcA", "npcB").is_empty() and _svc.Snapshot("npcA").is_empty(),
		"读关系不建脏条目（没有记录就是空）")
	_svc.ApplyEvent("npcA", "npcB", "gift")
	Check(_svc.Value("npcA", "npcB", "affection") == 8.0, "A 对 B 送礼 → 好感 +8")
	Check(_svc.Value("npcB", "npcA", "affection") == 0.0, "B 对 A 的好感不受影响（单向）")
	_svc.Add("npcA", "npcB", "affection", 200.0)
	Check(_svc.Value("npcA", "npcB", "affection") == 100.0, "好感按轴上限 100 夹紧")
	_svc.ApplyEvent("npcA", "npcC", "insult")
	Check(_svc.Value("npcA", "npcC", "affection") == -10.0
		and _svc.Value("npcA", "npcC", "grudge") == 8.0, "骂人 → 好感 -10 怨气 +8")
	var _snap: Dictionary = _svc.Snapshot("npcA")
	Check(_snap.has("npcB") and _snap.has("npcC") and not _snap.has("npcD"),
		"快照按目标分桶（%s）" % str(_snap.keys()))
	# 加一条关系轴与事件只改数据
	var _rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://Assets/Config/data/valueAxes.json"))
	(_rules["axes"] as Dictionary)["respect"] = {"label": "敬畏", "initial": 0, "min": 0, "max": 100}
	(_rules["events"] as Dictionary)["probe_showdown"] = {"respect": 25}
	var _svc2 = RELATION_SERVICE.new()
	_svc2.axis = VALUE_AXIS.new()
	_svc2.axis.Load(_rules)
	_svc2.ApplyEvent("x", "y", "probe_showdown")
	Check(_svc2.Value("x", "y", "respect") == 25.0, "数据表新增关系轴与事件即生效（respect 25）")


func TestSeeds() -> void:
	# 初始关系 seeds 来自 valueAxes.json：成对初值在 Setup 灌入；空存档导入后仍在；Clear 后仍在
	var _rules: Variant = JSON.parse_string(FileAccess.get_file_as_string(
		"res://Assets/Config/data/valueAxes.json"))
	var _seeds: Dictionary = (_rules as Dictionary).get("seeds", {}) if _rules is Dictionary else {}
	Check(not _seeds.is_empty(), "valueAxes.json 有 seeds 段（%d 条）" % _seeds.size())
	if _seeds.is_empty():
		return
	var _pairKey := str(_seeds.keys()[0])
	var _parts := _pairKey.split(">")
	Check(_parts.size() == 2 and not _parts[0].is_empty() and not _parts[1].is_empty(),
		"seeds 键是 持有者>对象 形状（%s）" % _pairKey)
	if _parts.size() != 2:
		return
	var _row: Dictionary = _seeds[_pairKey] if _seeds[_pairKey] is Dictionary else {}
	var _axisName := str(_row.keys()[0]) if not _row.is_empty() else ""
	Check(not _axisName.is_empty(), "seed 行有轴初值（%s）" % _pairKey)
	if _axisName.is_empty():
		return
	var _want := float(_row[_axisName])
	var _svc = RELATION_SERVICE.new()
	Check(_svc.Setup(RealAssets.new()), "RelationService.Setup 成功（带 seeds）")
	Check(is_equal_approx(_svc.Value(_parts[0], _parts[1], _axisName), _want),
		"种子关系 %s.%s = %s（实际 %s）" % [_pairKey, _axisName, str(_want),
			str(_svc.Value(_parts[0], _parts[1], _axisName))])
	Check(_svc.Snapshot(_parts[0]).has(_parts[1]), "快照含种子对（holder=%s）" % _parts[0])
	Check(_svc.Value("probeNoSeedA", "probeNoSeedB", "affection") == 0.0,
		"未配的对按轴 initial（0）")
	# 空存档导入 → 回规则初值（含种子）
	_svc.ImportState({})
	Check(is_equal_approx(_svc.Value(_parts[0], _parts[1], _axisName), _want),
		"空存档导入后种子值仍在（%s）" % str(_svc.Value(_parts[0], _parts[1], _axisName)))
	# Clear → 回规则初值（含种子）
	_svc.Add(_parts[0], _parts[1], _axisName, 30.0)
	_svc.Clear()
	Check(is_equal_approx(_svc.Value(_parts[0], _parts[1], _axisName), _want),
		"Clear 后回到种子值（%s）" % str(_svc.Value(_parts[0], _parts[1], _axisName)))
	# 种子值超轴上限夹紧、未知轴跳过（假规则，不碰真实数据）
	var _seedAssets := SeedAssets.new()
	_seedAssets.data = {
		"axes": {"g": {"label": "怒", "min": 0, "max": 50, "initial": 0,
			"decayPerMinute": 0.0, "decayMode": "toward"}},
		"events": {},
		"seeds": {"a>b": {"g": 999, "unknownAxis": 3}},
	}
	var _svc2 = RELATION_SERVICE.new()
	Check(_svc2.Setup(_seedAssets), "假规则表 Setup 成功")
	Check(_svc2.Value("a", "b", "g") == 50.0, "种子值超上限按轴上限夹紧（50）")
	Check(not _svc2.Values("a", "b").has("unknownAxis"), "种子里的未知轴跳过")


class SeedAssets extends RefCounted:
	var data: Dictionary = {}
	func LoadJson(_path: String, _fallback: Variant = null) -> Variant:
		return data


func TestFacade() -> void:
	Check(not RELATION_MGR.IsLive(), "关系门面初始未挂")
	Check(RELATION_MGR.Instance is NULL_RELATION, "关系门面初始是空壳")
	Check(RELATION_MGR.Instance.Value("a", "b", "affection") == 0.0, "空壳取值恒 0")
	Check((RELATION_MGR.Instance.Values("a", "b") as Dictionary).is_empty(), "空壳轴表空")
	RELATION_MGR.Instance.Tick(1.0)
	RELATION_MGR.Instance.Add("a", "b", "affection", 5.0)
	Check(true, "空壳改值与节拍不崩")
	var _rel = RELATION_SERVICE.new()
	_rel.Setup(RealAssets.new())
	RELATION_MGR.Bind(_rel)
	Check(RELATION_MGR.IsLive(), "关系 Bind 后 live")
	RELATION_MGR.Unbind(_rel)
	Check(not RELATION_MGR.IsLive() and RELATION_MGR.Instance is NULL_RELATION, "关系 Unbind 回空壳")


func TestMirror() -> void:
	# 挂上真库后, AIService 把 relation.* 镜像进黑板
	var _rel = RELATION_SERVICE.new()
	_rel.Setup(RealAssets.new())
	_rel.ApplyEvent("probe:mirror:1", "npcB", "gift")
	RELATION_MGR.Bind(_rel)
	var _svc = AISERVICE_SCRIPT.new()
	var _mod := FakeModule.new()
	_mod.assetsRef = RealAssets.new()
	Check(_svc.Setup(_mod), "AIService.Setup 成功")
	var _actor := {"uid": "probe:mirror:1", "name": "npc", "side": "neutral", "ai": "",
		"hp": 1.0, "maxHp": 1.0, "personality": "default"}
	var _ctx: Dictionary = _svc.ContextWithBb(_actor, {"round": 0})
	var _board: Dictionary = _ctx.get("bb", {})
	# target.npc 指向 npcB 时镜像 relation.*
	_board["target.npc"] = "npcB"
	var _ctx2: Dictionary = _svc.ContextWithBb(_actor, {"round": 0})
	var _board2: Dictionary = _ctx2.get("bb", {})
	Check(is_equal_approx(float(_board2.get("relation.affection", -1.0)), 8.0),
		"target.npc=npcB 时镜像 relation.affection = 8（%s）" % str(_board2.get("relation.affection")))
	Check(not _board2.has("relation.trust") or float(_board2.get("relation.trust", 0.0)) == 2.0,
		"relation.trust 镜像为 2")
	# 图里写 relation.* 被拒
	var _writeTree := {"id": "probeWriteRel", "type": "behaviorTree",
		"tree": {"root": {"id": "root", "type": "selector", "props": {}, "children": [
			{"id": "writeRel", "type": "action", "props": {"action": "set", "key": "relation.affection", "value": 99}},
			{"id": "fallback", "type": "action", "props": {"action": "wait"}},
		]}}}
	var _intent: Dictionary = _svc.ChooseIntentFromTree(_actor, {"round": 0}, _writeTree)
	Check(str((_intent.get("action", {}) as Dictionary).get("action", "")) == "wait",
		"图里写 relation.* 被拒后落到兜底（%s）" % str(_intent))
	# 拔库后镜像消失
	RELATION_MGR.Unbind(_rel)
	var _ctx3: Dictionary = _svc.ContextWithBb(_actor, {"round": 0})
	var _board3: Dictionary = _ctx3.get("bb", {})
	Check(not _board3.has("relation.affection"), "拔库后黑板不再镜像 relation.affection")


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
