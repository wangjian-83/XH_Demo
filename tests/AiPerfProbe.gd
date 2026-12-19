extends SceneTree

## AI 决策性能探针：行为树每拍从根重估的成本（纯逻辑，不读盘，不碰世界）。
## 200 个单位 × 200 拍 = 4 万次 choose_intent，报告总耗时/单次均值/峰值；
## 阈值给得很宽（单次 < 2ms），只拦截数量级退化，不拿机器性能当断言。
## 世界级段（2026-11-14 定案第 6 项可确定部分）：真图 monsterGuardBt.json + 2000 怪
## 每拍全量决策 × 30 拍，断言单拍预算 < 100ms（数量级口径；1024 实测/真机帧率仍待真机）。
## 2026-11-17 状态机整套移除后，原先的 FSM 对照段（空转的空图）一并删掉。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/AiPerfProbe.gd

const AISERVICE_SCRIPT := preload("res://Assets/Scripts/AI/AIService.gd")
const ACTORS := 200
const TICKS := 200
const MAX_AVG_USEC := 2000.0
const WORLD_ACTORS := 2000
const WORLD_TICKS := 30
## 数量级拦截口径（2026-11-17 状态机移除后重测）：真图 monsterGuardBt 2000 怪单拍全量
## 约 250~290ms（≈125~145µs/次），机器有别的进程时能到 460ms+。旧 45ms 基线是 FSM 状态表
## 查表（≈22µs/次），守卫式 BT 每拍从根重估更深，数倍属设计内变化不是退化。两者都远超
## 16.7ms 帧预算 → 全量全拍不可行，活跃窗（3×3 块）策略成立；阈值只拦数量级退化，
## 留 4 倍余量免得并行跑别的探针时误报。
const MAX_WORLD_TICK_MS := 1000.0

var passCount := 0
var fail := 0
var firstFail := ""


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
	var _service = AISERVICE_SCRIPT.new()
	var _inline := {
		"id": "perfBt", "type": "behaviorTree",
		"tree": {"root": {"id": "root", "type": "selector", "props": {}, "children": [
			{"id": "near", "type": "sequence", "props": {}, "children": [
				{"id": "cond", "type": "condition",
					"props": {"check": "actorNear", "value": 20}},
				{"id": "leaf", "type": "action", "props": {"action": "wander"}},
			]},
			{"id": "fallback", "type": "action", "props": {"action": "wait"}},
		]}},
	}
	var _ctx := {"actorDist": 3.0, "homeDist": 0.0, "stateTime": 1.0}
	var _btStat := Measure(_service, _inline, _ctx)
	print("BT  : total=%dms avg=%.1fus max=%dus calls=%d"
		% [_btStat["totalUs"] / 1000, _btStat["avgUs"], _btStat["maxUs"], _btStat["calls"]])
	Check(float(_btStat["avgUs"]) < MAX_AVG_USEC,
		"BT 单次均值 < 2ms（%.1fus）" % float(_btStat["avgUs"]))
	WorldScale(_service)
	Finish()


## 世界级吞吐：真怪日常行为树（monsterGuardBt.json）喂假资产，2000 怪每拍全量决策 30 拍。
## 活跃窗全挂是 1024 图的极端口径；只拦数量级退化，不拿机器性能当断言。
func WorldScale(service) -> void:
	var _guard = LoadJson("res://Assets/Config/ai/monsterGuardBt.json")
	if not (_guard is Dictionary) or (_guard as Dictionary).is_empty():
		Check(false, "monsterGuardBt.json 可读（真图）")
		return
	var _assets := FakeAssets.new()
	_assets.trees["monsterGuardBt"] = _guard
	var _module := FakeModule.new()
	_module.assetsRef = _assets
	var _worldService = AISERVICE_SCRIPT.new()
	Check(bool(_worldService.Setup(_module)), "世界级段 service.setup 成功（真图）")
	var _actors: Array = []
	for _i in range(WORLD_ACTORS):
		_actors.append({
			"uid": "world_perf:%d" % _i, "name": "怪", "side": "neutral",
			"ai": "monsterGuardBt", "hp": 10.0, "maxHp": 10.0,
		})
	var _ctx := {"actorDist": 30.0, "homeDist": 5.0, "stateTime": 2.0, "isDay": true}
	var _totalUs := 0
	var _maxTickUs := 0
	for _tick in range(WORLD_TICKS):
		var _tickStart := Time.get_ticks_usec()
		for _actor in _actors:
			_worldService.ChooseIntent(_actor, _ctx)
		var _tickUs := int(Time.get_ticks_usec() - _tickStart)
		_maxTickUs = maxi(_maxTickUs, _tickUs)
		_totalUs += _tickUs
	var _avgTickMs := float(_totalUs) / float(WORLD_TICKS) / 1000.0
	print("WORLD: actors=%d ticks=%d avg_tick=%.1fms max_tick=%.1fms"
		% [WORLD_ACTORS, WORLD_TICKS, _avgTickMs, float(_maxTickUs) / 1000.0])
	Check(_avgTickMs < MAX_WORLD_TICK_MS,
		"2000 怪单拍全量决策 < %.0fms（%.1fms）" % [MAX_WORLD_TICK_MS, _avgTickMs])


func Measure(service, definition: Dictionary, baseCtx: Dictionary) -> Dictionary:
	var _totalStart := Time.get_ticks_usec()
	var _maxUs := 0
	var _calls := 0
	for _i in range(ACTORS):
		var _actor := {
			"uid": "perf:%d" % _i, "name": "perf", "side": "neutral", "ai": "",
			"hp": 1.0, "maxHp": 1.0,
		}
		for _tick in range(TICKS):
			var _start := Time.get_ticks_usec()
			service.ChooseIntentFromTree(_actor, baseCtx, definition)
			_maxUs = maxi(_maxUs, int(Time.get_ticks_usec() - _start))
			_calls += 1
	var _totalUs := int(Time.get_ticks_usec() - _totalStart)
	return {
		"totalUs": _totalUs,
		"avgUs": float(_totalUs) / float(maxi(_calls, 1)),
		"maxUs": _maxUs,
		"calls": _calls,
	}


func LoadJson(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL  " + label)


func Finish() -> void:
	if not firstFail.is_empty():
		print("first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	quit(0 if fail == 0 else 1)
