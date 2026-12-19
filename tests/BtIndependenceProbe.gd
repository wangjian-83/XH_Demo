extends SceneTree

## 七张 BT 图的结构与对外状态名锁（2026-11-17 状态机整套移除后重写）。
##
## 做法：直接用真实 json 建图，喂一组输入断言每张图都能出动作，能上报状态名；
## 状态机已不存在，本探针只锁 BT 自身的完整性与对白依赖的状态名全集。
##
## 另含：stateName 元属性不透传给执行器的动作字典；
##      对外状态名覆盖对白 / stateTime 依赖的全部名字。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/BtIndependenceProbe.gd

const AISERVICE_SCRIPT := preload("res://Assets/Scripts/AI/AIService.gd")
const AI_DIR := "res://Assets/Config/ai"

## BT 图 → 它必须能上报的对外状态名（= 原 FSM 的状态 id，对白与计时按这些名字走）。
## 2026-11-17：六张守卫式 BT 用 self.state 镜像复现了原 FSM 的全部阶段，状态名恢复全集。
const STATE_NAMES := {
	"monsterGuardBt": ["guard", "patrol", "chase", "engage", "return"],
	# circle 在原图里没有任何过渡指向它（只能由图外逻辑接管），不列为可达阶段。
	"birdFlightBt": ["cruise", "land", "perch", "takeoff", "flee", "rainEscape"],
	"bossControlBt": ["probe", "control", "finish"],
	"小翠Bt": ["calm", "angry", "moved", "happy"],
	"贤妻Bt": ["calm", "angry", "hiding", "peek"],
	"泼皮Bt": ["idle", "provoke", "vandalize", "night"],
	"商贩Bt": ["idle", "soothe", "night"],
}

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
	Check(bool(service.Setup(_module)), "service.setup 成功")

	var _ids: Array = STATE_NAMES.keys()
	_ids.sort()
	for _id in _ids:
		var _path := "%s/%s.json" % [AI_DIR, str(_id)]
		if not FileAccess.file_exists(_path):
			Check(false, "图文件存在：" + _path)
			continue
		var _raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if not (_raw is Dictionary):
			Check(false, "图文件可解析：" + _path)
			continue
		var _graph: Dictionary = _raw
		Check(str(_graph.get("type", "")) == "behaviorTree", "%s 是行为树" % str(_id))
		Check(not _graph.has("fsm"), "%s 没有遗留 fsm 段" % str(_id))
		assets.trees[str(_id)] = _graph

	# 引用的子图（BT 版本身也是行为树）。
	for _extra in ["城镇日常Bt", "泼皮选目标Bt", "贤妻平静Bt", "贤妻生气Bt", "monsterCombatBt"]:
		var _path := "%s/%s.json" % [AI_DIR, str(_extra)]
		if FileAccess.file_exists(_path):
			var _raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
			if _raw is Dictionary:
				assets.trees[str(_extra)] = _raw

	for _id in _ids:
		if assets.trees.has(str(_id)):
			CheckGraphCore(str(_id))

	Finish()


## 每张图：跑一串输入，确认能出动作，能上报状态名，且状态名不泄漏进动作参数。
func CheckGraphCore(graphId: String) -> void:
	var _definition: Dictionary = assets.trees[graphId]
	var _actor := {"uid": "indep:%s" % graphId, "name": "p", "side": "enemy",
		"ai": graphId, "hp": 10.0, "maxHp": 10.0, "skills": [], "cooldowns": {}}
	if IsBattleGraph(graphId):
		_actor["skills"] = [{"id": 9}, {"id": 8}, {"id": 1}]
	var _board: Dictionary = service.Blackboard(_actor)
	# 棋战图：cast 要解析技能表，挂在 ctx.data 上（真实运行时由 data 服务提供）。
	var _skillTable: SkillTable = BuildSkillTable()
	var _frames := InputFrames(graphId)
	var _seenStates := {}
	var _leaked := false
	var _produced := 0
	var _stateTime := 0.0
	var _lastState := ""
	for _frame in _frames:
		var _ctx := CtxOf(_frame)
		# 情绪值 / 昼夜等结构种子写进两边共享的黑板（情绪层在真实运行时写同一个位置）。
		for _key in ["emotion.angry", "emotion.moved", "emotion.happy"]:
			if _frame.has(_key):
				_board[_key] = float(_frame[_key])
		# 与执行器同口径：状态名变化那一刻 stateTime 归零，否则按拍累加（这里拍长 1 秒）。
		_ctx["stateTime"] = _stateTime
		# 当前对外状态名只读镜像（BT 的守卫分支据此复现阶段过渡）。
		_ctx["selfState"] = _lastState
		if IsBattleGraph(graphId):
			_ctx["data"] = _skillTable
		var _reply: Dictionary = service.ChooseIntentFromTree(_actor, _ctx, _definition)
		if _reply.is_empty():
			_stateTime += 1.0
			continue
		_produced += 1
		var _state := str(_reply.get("state", ""))
		if not _state.is_empty():
			_seenStates[_state] = true
		var _action: Variant = _reply.get("action", {})
		if _action is Dictionary and (_action as Dictionary).has("stateName"):
			_leaked = true
		if _state != _lastState:
			_stateTime = 0.0
			_lastState = _state
		else:
			_stateTime += 1.0
	Check(_produced > 0, "%s 能产出动作（%d 拍）" % [graphId, _produced])
	Check(not _leaked, "%s 的 stateName 没有泄漏进执行器动作参数" % graphId)
	var _expected: Array = STATE_NAMES[graphId]
	var _missing: Array = []
	for _name in _expected:
		if not _seenStates.has(str(_name)):
			_missing.append(str(_name))
	Check(_missing.is_empty(), "%s 对外状态名覆盖原 FSM 全部状态（缺：%s）"
		% [graphId, " / ".join(_missing)])


## 每张图的输入脚本：要能走到它的每个阶段，否则“状态名覆盖”断言会假红。
func InputFrames(graphId: String) -> Array:
	var _frames: Array = []
	match graphId:
		"monsterGuardBt":
			# 待机(2 秒)→闲逛→追踪→交战→回家→闲逛：覆盖 guard/patrol/chase/engage/return。
			# 回家看的是「追逐起点 → 目标」的 chaseDist（monsterCombatBt 的 chaseFar），不是 actorDist。
			for _step in [[30.0, 0.5, 8], [30.0, 0.5, 20], [5.0, 0.5, 20],
					[1.0, 0.5, 20], [30.0, 3.0, 25], [30.0, 0.5, 20]]:
				for _i in range(int(_step[2])):
					_frames.append({"actorDist": float(_step[0]), "chaseDist": float(_step[0]),
						"homeDist": float(_step[1])})
		"birdFlightBt":
			# 可达阶段：巡飞 / 避雨飞离 / 降落 / 栖息 / 起飞 / 惊飞。
			for _step in [["cruise", 20], ["rain", 20], ["land", 20],
					["perch", 20], ["takeoff", 20], ["flee", 20], ["cruise", 20]]:
				for _i in range(int(_step[1])):
					_frames.append({"phase": str(_step[0])})
		"bossControlBt":
			for _r in range(1, 11):
				for _i in range(6):
					_frames.append({"round": _r})
		"小翠Bt":
			# 涨到过线切走，再降回低线切回：四个阶段都要真的经过。
			for _step in [["calm", 0.0, 0.0, 0.0], ["angry", 70.0, 0.0, 0.0],
					["angry", 35.0, 0.0, 0.0], ["moved", 0.0, 60.0, 0.0],
					["moved", 0.0, 25.0, 0.0], ["happy", 0.0, 0.0, 60.0],
					["happy", 0.0, 0.0, 25.0], ["calm", 0.0, 0.0, 0.0]]:
				for _i in range(20):
					_frames.append({"emotion.angry": float(_step[1]),
						"emotion.moved": float(_step[2]), "emotion.happy": float(_step[3])})
		"贤妻Bt":
			# 平静 → 生气(70) → 躲藏(85，躲满 30 秒)→ 探头(仍高，站 3 秒)→ 生气 → 平静(30)
			for _step in [[0.0, 40], [70.0, 40], [85.0, 40], [85.0, 5], [30.0, 20]]:
				for _i in range(int(_step[1])):
					_frames.append({"emotion.angry": float(_step[0])})
		"泼皮Bt":
			# 白天有人在附近(6 格内)→挑衅；没人但有物件→破坏；夜里→回家；天亮→闲逛
			for _step in [[true, 5.0, 30.0, 30], [true, 5.0, 30.0, 30],
					[true, 20.0, 2.0, 30], [false, 20.0, 30.0, 30], [true, 20.0, 30.0, 30]]:
				for _i in range(int(_step[3])):
					_frames.append({"isDay": bool(_step[0]), "npcDist": float(_step[1]),
						"propDist": float(_step[2])})
		"商贩Bt":
			for _step in [[true, 20.0, 30], [true, 5.0, 30], [false, 20.0, 30], [true, 20.0, 30]]:
				for _i in range(int(_step[2])):
					_frames.append({"isDay": bool(_step[0]), "npcAngryDist": float(_step[1])})
	if _frames.is_empty():
		_frames.append({})
	return _frames


func CtxOf(frame: Dictionary) -> Dictionary:
	var _ctx := {
		"round": 1, "actorDist": 30.0, "homeDist": 3.0, "pointDist": 999999.0,
		"stateTime": 0.0, "hour": 12.0, "isDay": true, "isNight": false,
		"roll": 0.5, "inRain": false, "perchNear": 0.0, "mode": "airborne",
		"enemyDist": 999999.0, "npcDist": 999999.0, "npcAngryDist": 999999.0,
		"propDist": 999999.0, "dialogue": false,
		"enemies": [{"uid": "foe", "hp": 100.0, "maxHp": 100.0}],
		"allies": [{"uid": "me", "hp": 100.0, "maxHp": 100.0}],
	}
	# 鸟的阶段用 phase 关键字表达成执行器真实会喂的 ctx（同一组开关）。
	if frame.has("phase"):
		var _phase := str(frame["phase"])
		_ctx["inRain"] = _phase == "rain"
		_ctx["perchNear"] = 2.0 if _phase == "land" else 0.0
		_ctx["mode"] = "perched" if _phase == "perch" else "airborne"
		_ctx["enemyDist"] = 5.0 if _phase == "flee" else 999999.0
	for _key in frame.keys():
		if str(_key) == "phase":
			continue
		_ctx[_key] = frame[_key]
	if _ctx.has("isDay"):
		_ctx["isNight"] = not bool(_ctx["isDay"])
	# stateTime 逐拍推进由执行器负责；这里固定 0 让“阶段推进”能被走到，
	# 状态名覆盖断言靠的是输入序列本身把各阶段走一遍。
	return _ctx


func IsBattleGraph(graphId: String) -> bool:
	var _row: Dictionary = assets.trees.get(graphId, {})
	return str(_row.get("unit", "")).to_lower() == "battle"


## 技能表最小实现：ai_service 只调 ctx.data.Skill(id) 与 has_method("Skill")。
class SkillTable extends RefCounted:
	var rows: Dictionary = {}

	func Skill(skillId: String) -> Dictionary:
		return (rows.get(str(skillId).strip_edges(), {}) as Dictionary).duplicate(true)


func BuildSkillTable() -> SkillTable:
	var _table := SkillTable.new()
	var _path := "res://Assets/Config/data/skills.json"
	if not FileAccess.file_exists(_path):
		return _table
	var _rows: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
	if _rows is Array:
		for _row in _rows:
			if _row is Dictionary:
				# JSON 里整数 id 会解析成浮点：按 ConstDefine.IdText 的规则归一成 "9"。
				_table.rows[ConstDefine.IdText((_row as Dictionary).get("id", ""))] = _row
	return _table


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
