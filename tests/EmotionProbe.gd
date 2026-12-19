extends SceneTree

## 情绪层冒烟：事件加减 → 黑板镜像 → 小翠Bt 按情绪分换分支 → 时间衰减。
## 用真实情绪数据/图文件（res://Assets/Config），通过假 module/assets 喂给 AIService，不依赖 Kernel。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/EmotionProbe.gd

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
	_assets.data = LoadJson("res://Assets/Config/data/emotions.json")
	for _treeId in ["小翠Bt", "城镇日常Bt"]:
		var _definition = LoadJson("res://Assets/Config/ai/%s.json" % _treeId)
		if _definition is Dictionary:
			_assets.trees[_treeId] = _definition
	var _module := FakeModule.new()
	_module.assetsRef = _assets
	Check(service.Setup(_module), "service.setup 成功（情绪数据已载入）")
	TestInitialCalm()
	TestEventToMoved()
	TestEmotionWriteRejected()
	TestDecay()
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
