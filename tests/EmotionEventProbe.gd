extends SceneTree

## 情绪事件源探针（2026-11-14 定案第 3 项）：gift / reunion / attacked 三事件
## → 情绪加减 → 小翠Bt 切分支（happy 支线）→ 衰减回落。
## 消费端接线（世界侧订阅 / 送礼 dispatch）在 WorldView，此处锁
## 数据 + 情绪层语义：事件表存在，阈值判定，性格系数，reunion_days 读取。
## 用真实情绪数据/图文件（res://Assets/Config），假 module/assets 喂 AIService，不依赖 Kernel。
## 另锁情绪阈值一致性（2026-11-14 追加）：小翠Bt 各情绪守卫的 bb_gt 阈值
## 必须与 emotions.json thresholds 对账（阈值改一边不改另一边 → 换不成分支）。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/EmotionEventProbe.gd

const AISERVICE_SCRIPT := preload("res://Assets/Scripts/AI/AIService.gd")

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
	var _emotions = LoadJson("res://Assets/Config/data/emotions.json")
	Check(_emotions is Dictionary and not (_emotions as Dictionary).is_empty(),
		"真 emotions.json 可读")
	_assets.data = _emotions
	for _treeId in ["小翠Bt", "城镇日常Bt"]:
		var _definition = LoadJson("res://Assets/Config/ai/%s.json" % _treeId)
		if _definition is Dictionary:
			_assets.trees[_treeId] = _definition
	var _module := FakeModule.new()
	_module.assetsRef = _assets
	Check(service.setup(_module), "service.setup 成功（情绪数据已载入）")
	TestEventTable()
	TestReunionDays()
	TestGiftToHappy()
	TestAttackedEntry()
	TestReunionMoves()
	TestDecayBack()
	TestHappyGraphData()
	TestThresholdConsistency()
	Finish()


## 事件表（真实数据）：三种新事件源的条目都在，且各有真实情绪加减。
func TestEventTable() -> void:
	var _raw = LoadJson("res://Assets/Config/data/emotions.json")
	var _table: Dictionary = (_raw as Dictionary).get("events", {}) as Dictionary
	Check(_table.has("gift"), "事件表有 gift（送礼）")
	Check(_table.has("attacked"), "事件表有 attacked（受击/目睹）")
	Check(_table.has("reunion"), "事件表有 reunion（久别重逢）")
	var _gift: Dictionary = _table.get("gift", {}) as Dictionary
	Check(float(_gift.get("happy", 0.0)) > 0.0 and float(_gift.get("moved", 0.0)) > 0.0,
		"gift 事件加 happy 与 moved")


## reunion_days 配置读取：真数据 = 3；没有情绪层时 0（不判重逢）。
func TestReunionDays() -> void:
	Check(service.EmotionReunionDays() == 3,
		"emotion_reunion_days = 3（emotions.json reunion_days）")
	var _bare = AISERVICE_SCRIPT.new()
	Check(_bare.EmotionReunionDays() == 0, "未 setup（无情绪层）→ reunion_days 0")


## gift 链：送 2 次 happy 40 不过阈值（仍 calm）；第 3 次 60 过阈值 → happy 状态跑雀跃图。
func TestGiftToHappy() -> void:
	var _actor := Actor("gift")
	service.ApplyEmotionEvent(_actor, "gift")
	service.ApplyEmotionEvent(_actor, "gift")
	var _values: Dictionary = service.EmotionValues(_actor)
	Check(is_equal_approx(float(_values.get("happy", 0.0)), 40.0),
		"送礼两次 → happy 40（实际 %s）" % str(_values.get("happy")))
	Check(service.CurrentEmotion(_actor) == "calm", "happy 40 < 阈值 50 → 仍 calm")
	var _intent: Dictionary = Intent("gift")
	Check(str(_intent.get("state", "")) == "calm", "情绪分支仍在 calm",
		str(_intent.get("state")))
	service.ApplyEmotionEvent(_actor, "gift")
	Check(is_equal_approx(float(service.EmotionValues(_actor).get("happy", 0.0)), 60.0),
		"送礼三次 → happy 60")
	Check(service.CurrentEmotion(_actor) == "happy", "当前情绪 = happy")
	_intent = Intent("gift")
	Check(str(_intent.get("state", "")) == "happy", "情绪分支切到 happy",
		str(_intent.get("state")))
	var _action: Dictionary = _intent.get("action", {})
	Check(str(_action.get("action", "")) == "wander", "happy 状态跑雀跃图（wander）",
		str(_action.get("action")))
	# 性格系数：grumpy 收礼 happy 打 0.7 折 → 4 次才 56 过线（default 3 次就过）。
	var _grumpy := Actor("grumpy")
	(_grumpy as Dictionary)["personality"] = "grumpy"
	for _i in range(4):
		service.ApplyEmotionEvent(_grumpy, "gift")
	Check(is_equal_approx(float(service.EmotionValues(_grumpy).get("happy", 0.0)), 56.0),
		"grumpy 四次收礼 happy 56（20×0.7×4，性格系数生效）")
	Check(service.CurrentEmotion(_grumpy) == "happy", "grumpy 四次也过线 → happy")


## attacked 入口语义（事件 → 情绪加减正确；受击玩法本身待拍板，见交付报告）。
func TestAttackedEntry() -> void:
	var _actor := Actor("attacked")
	service.ApplyEmotionEvent(_actor, "attacked")
	var _values: Dictionary = service.EmotionValues(_actor)
	Check(is_equal_approx(float(_values.get("fear", 0.0)), 20.0),
		"attacked → fear +20（实际 %s）" % str(_values.get("fear")))
	Check(is_equal_approx(float(_values.get("angry", 0.0)), 15.0),
		"attacked → angry +15（实际 %s）" % str(_values.get("angry")))


## reunion 链：一次重逢 moved 30 不过线；两次 60 切感动（跟 talk 事件叠加同理）。
func TestReunionMoves() -> void:
	var _actor := Actor("reunion")
	service.ApplyEmotionEvent(_actor, "reunion")
	Check(is_equal_approx(float(service.EmotionValues(_actor).get("moved", 0.0)), 30.0),
		"重逢一次 → moved 30")
	Check(service.CurrentEmotion(_actor) == "calm", "moved 30 < 阈值 → calm")
	service.ApplyEmotionEvent(_actor, "reunion")
	Check(service.CurrentEmotion(_actor) == "moved", "重逢两次 → moved 状态")
	var _intent: Dictionary = Intent("reunion")
	Check(str(_intent.get("state", "")) == "moved", "情绪分支切到 moved",
		str(_intent.get("state")))


## 衰减回落：30 分钟全归零，情绪分支回 calm（happy 支线也能退场）。
func TestDecayBack() -> void:
	service.TickEmotions(1800.0)
	var _actor := Actor("reunion")
	Check(service.CurrentEmotion(_actor) == "calm", "30 分钟衰减后回 calm")
	var _intent: Dictionary = Intent("reunion")
	Check(str(_intent.get("state", "")) == "calm", "情绪分支切回 calm",
		str(_intent.get("state")))


## 图数据（真实文件）：小翠Bt 的 happy 支线守卫读 emotion.happy，动作是 wander。
func TestHappyGraphData() -> void:
	var _mood = LoadJson("res://Assets/Config/ai/小翠Bt.json")
	Check(str((_mood as Dictionary).get("type", "")) == "behaviorTree", "小翠Bt 是行为树")
	var _happyGuard := FindNode(RootOf(_mood), "brHappyGuard")
	Check(not _happyGuard.is_empty(), "小翠Bt 有 happy 支线守卫")
	Check(str((_happyGuard.get("props", {}) as Dictionary).get("key", "")) == "emotion.happy",
		"happy 守卫读 emotion.happy")
	var _happyBody := FindNode(RootOf(_mood), "brHappyBody")
	Check(str((_happyBody.get("props", {}) as Dictionary).get("action", "")) == "wander",
		"happy 支线动作 = wander")


## 情绪阈值一致性（2026-11-14 追加）：小翠Bt 的情绪守卫对账 emotions.json thresholds
## —— 每条 bb_gt 的 value 必须 == thresholds[X]，否则改了一边不改另一边就换不成分支。
func TestThresholdConsistency() -> void:
	var _raw = LoadJson("res://Assets/Config/data/emotions.json")
	var _thresholds: Dictionary = (_raw as Dictionary).get("thresholds", {}) as Dictionary
	var _mood = LoadJson("res://Assets/Config/ai/小翠Bt.json")
	var _transitions: Array = EmotionGuards(RootOf(_mood))
	Check(not _transitions.is_empty() and not _thresholds.is_empty(),
		"阈值对账素材：emotions.json thresholds 与 小翠Bt 情绪守卫都非空")
	# 情绪名单里的每个名字都要配阈值（漏配的过不了线，情绪分支永远切不过去）。
	var _names: Array = (_raw as Dictionary).get("emotions", []) as Array
	var _missingThreshold: Array = []
	for _emotionName in _names:
		if not _thresholds.has(str(_emotionName)):
			_missingThreshold.append(str(_emotionName))
	Check(_missingThreshold.is_empty(),
		"thresholds 覆盖 emotions 名单（%d 个情绪全有阈值）" % _names.size())
	for _entry in _transitions:
		if not (_entry is Dictionary):
			continue
		var _transition := _entry as Dictionary
		var _when := (_transition.get("props", {}) as Dictionary)
		var _check := str(_when.get("check", ""))
		var _key := str(_when.get("key", ""))
		var _tid := str(_transition.get("id", ""))
		if not _key.begins_with("emotion."):
			continue
		var _emotion := _key.substr(8)
		var _value := Num(_when.get("value", null), NAN)
		var _threshold := Num(_thresholds.get(_emotion, null), NAN)
		if _check == "bbGt":
			Check(_thresholds.has(_emotion) and not is_nan(_value) and is_equal_approx(_value, _threshold),
				"进入阈值一致: %s emotion.%s 进 %s == thresholds %s" % [_tid, _emotion, Show(_value), Show(_threshold)],
				"%s 的 value=%s 与 thresholds.%s=%s 不等" % [_tid, Show(_value), _emotion, Show(_threshold)])


## 取图的根节点（定义文件把 root 收在 tree.root 里）。
func RootOf(graph: Variant) -> Dictionary:
	if not (graph is Dictionary):
		return {}
	var _tree: Dictionary = (graph as Dictionary).get("tree", {}) as Dictionary
	return _tree.get("root", {}) as Dictionary


## 收集图里所有读 emotion.* 的条件节点（深度优先，含子树内层）。
func EmotionGuards(node: Variant, out: Array = []) -> Array:
	if not (node is Dictionary):
		return out
	var _dict := node as Dictionary
	if str(_dict.get("type", "")) == "condition":
		var _props: Dictionary = _dict.get("props", {}) as Dictionary
		if str(_props.get("key", "")).begins_with("emotion."):
			out.append(_dict)
	var _kids: Array = _dict.get("children", [])
	for _child in _kids:
		EmotionGuards(_child, out)
	return out


## 按 id 找节点（深度优先）。
func FindNode(node: Variant, nodeId: String) -> Dictionary:
	if not (node is Dictionary):
		return {}
	var _dict := node as Dictionary
	if str(_dict.get("id", "")) == nodeId:
		return _dict
	var _kids: Array = _dict.get("children", [])
	for _child in _kids:
		var _found := FindNode(_child, nodeId)
		if not _found.is_empty():
			return _found
	return {}


func Num(value: Variant, fallback: float) -> float:
	if value is int or value is float:
		return float(value)
	if value is String:
		return (value as String).to_float()
	return fallback


func Show(value: float) -> String:
	return "缺失" if is_nan(value) else str(value)


func Intent(key: String) -> Dictionary:
	var _actor := Actor(key)
	_actor["ai"] = "小翠Bt"
	var _reply = service.ChooseIntent(_actor, {"round": 0, "isDay": true})
	return _reply if _reply is Dictionary else {}


## 每个测试场景一块独立情绪板：uid 按 key 区分（黑板 / 行为树进度都按 uid 记账）。
func Actor(key: String) -> Dictionary:
	return {
		"uid": "probe:emotion_event:%s" % key, "name": "npc", "side": "neutral", "ai": "",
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
