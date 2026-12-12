extends SceneTree

## 小翠Bt（BT 原生结构）行为探针：
##   1) 四支按 生气 > 感动 > 开心 > 平静 的优先级选；
##   2) 条件只看情绪分，不写任何状态；
##   3) 对外状态名与动作子树正确。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/MoodBtProbe.gd

const AISERVICE_SCRIPT := preload("res://Assets/Scripts/AI/AIService.gd")
const AI_DIR := "res://Assets/Config/ai"
const GRAPH := "小翠Bt"
const SUBS := ["城镇日常Bt"]

var passCount := 0
var fail := 0
var firstFail := ""
var service = null
var assets = null
var actor := {}
var ctx := {}
var lastReply: Dictionary = {}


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
	var _module := FakeModule.new()
	_module.assetsRef = assets
	Check(bool(service.setup(_module)), "service.setup 成功")
	for _id in [GRAPH] + SUBS:
		var _path := "%s/%s.json" % [AI_DIR, str(_id)]
		if not FileAccess.file_exists(_path):
			Check(false, "图文件存在：" + _path)
			Finish()
			return
		var _raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if not (_raw is Dictionary):
			Check(false, "图文件可解析：" + _path)
			Finish()
			return
		assets.trees[str(_id)] = _raw
	var _graph: Dictionary = assets.trees[GRAPH]
	var _nodeCount := CountNodes(_graph.get("tree", {}).get("root", {}))
	# 2026-11-16：四条情绪守卫分支 + 两条对话事件支线（招呼/兜底），仍是紧凑守卫骨架。
	Check(_nodeCount <= 21, "结构是紧凑的（%d 个节点：选择器 + 四条守卫分支 + 两条对话支线）" % _nodeCount)

	actor = {"uid": "moodProbe", "name": "小翠", "side": "npc", "ai": GRAPH,
		"hp": 10.0, "maxHp": 10.0}
	ctx = {
		"round": 1, "actorDist": 30.0, "homeDist": 3.0, "pointDist": 999999.0,
		"stateTime": 0.0, "hour": 12.0, "isDay": true, "isNight": false,
		"roll": 0.5, "inRain": false, "perchNear": 0.0, "mode": "airborne",
		"enemyDist": 999999.0, "npcDist": 999999.0, "npcAngryDist": 999999.0,
		"propDist": 999999.0, "dialogue": false,
	}

	Tick(0.0, 0.0, 0.0, 4)
	Expect("calm", "全 0：平静（兜底）")
	Tick(70.0, 0.0, 0.0, 4)
	Expect("angry", "怒气 70：切到生气")
	ExpectAction("wander", "怒气分支直接执行「闲逛」动作（不再套一层子树引用）")
	Tick(45.0, 0.0, 0.0, 3)
	Expect("calm", "怒气 45（低于 60）：本轮不保留旧情绪，回到平静")
	Tick(35.0, 0.0, 0.0, 3)
	Expect("calm", "怒气 35：仍是平静")
	Tick(0.0, 60.0, 0.0, 3)
	Expect("moved", "感动 60：切到感动")
	ExpectAction("follow", "感动分支直接执行「跟随」动作")
	Tick(0.0, 25.0, 0.0, 3)
	Expect("calm", "感动 25：回到平静")
	Tick(0.0, 0.0, 60.0, 3)
	Expect("happy", "开心 60：切到开心")
	ExpectAction("wander", "开心分支直接执行「闲逛」动作")
	Tick(0.0, 0.0, 20.0, 3)
	Expect("calm", "开心 20：回到平静")
	Tick(70.0, 60.0, 60.0, 3)
	Expect("angry", "三个都过线：生气优先")
	var _reply := Choose(0.0, 0.0, 0.0)
	var _action: Variant = _reply.get("action", {})
	Check(_action is Dictionary and not (_action as Dictionary).is_empty(), "平静分支能产出动作")
	Finish()


func Tick(angry: float, moved: float, happy: float, times: int) -> void:
	for _i in range(maxi(times, 1)):
		Choose(angry, moved, happy)


func Choose(angry: float, moved: float, happy: float) -> Dictionary:
	var _board: Dictionary = service.blackboard(actor)
	_board["emotion.angry"] = angry
	_board["emotion.moved"] = moved
	_board["emotion.happy"] = happy
	var _definition: Dictionary = assets.trees[GRAPH]
	var _reply: Dictionary = service.ChooseIntentFromTree(actor, ctx.duplicate(true), _definition)
	lastReply = _reply
	return _reply


func Expect(state: String, label: String) -> void:
	Check(str(lastReply.get("state", "")) == state,
		"%s（state=%s）" % [label, str(lastReply.get("state", ""))])


func ExpectAction(kind: String, label: String) -> void:
	var _raw: Variant = lastReply.get("action", {})
	var _actual := ""
	if _raw is Dictionary:
		_actual = str((_raw as Dictionary).get("action", ""))
	Check(_actual == kind, "%s（action=%s）" % [label, _actual])


func CountNodes(node: Variant) -> int:
	if not (node is Dictionary):
		return 0
	var _total := 1
	for _child in (node as Dictionary).get("children", []):
		_total += CountNodes(_child)
	return _total


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL  " + label)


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
