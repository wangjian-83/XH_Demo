extends Node

## 战斗结算世界怪探针（刷怪定案第 9 步闭环）：直接驱动真实 BattleService.prepare_result
## （战斗核心用假 runtime 顶上：这里验的是结算钩子，不是战斗模拟）。三个口径：
##  1) 胜利 + world_monster_id → 发 BATTLE_FINISHED(victory) 且发 MONSTER_DIED（带 id）；
##  2) 败退 + world_monster_id → 只发 BATTLE_FINISHED，不发 MONSTER_DIED（怪留在原地）；
##  3) 胜利但没有 world_monster_id（对话触发器/营地战斗）→ 不发 MONSTER_DIED。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/BattleSettlementProbe.tscn

const BATTLE_SERVICE_SCRIPT := preload("res://Assets/Scripts/Battle/BattleService.gd")
const TOPICS := preload("res://Assets/Scripts/Core/events/Topics.gd")

var passCount := 0
var fail := 0
var deaths: Array = []
var finishes: Array = []


class FakeRuntime extends RefCounted:
	var Winner := "blue"
	var reason := "redDead"
	func GetResult() -> Dictionary:
		return {"winner": Winner, "rounds": 3, "reason": reason, "log": []}
	func GetState() -> Dictionary:
		return {"units": [{"uid": "world:monster7", "worldMemberId": "monster7",
			"side": "red", "hp": 0.0}]}
	func ItemsUsed() -> Dictionary:
		return {}


class FakeData extends RefCounted:
	func GrantLoot(_key: String, _count: int) -> Array:
		return []
	func AddCurrency(_key: String, _value: int) -> void:
		pass
	func AddStat(_key: String, _value: int) -> void:
		pass


class StubModule extends Node:
	func Events() -> Variant:
		return Kernel.Events
	func Svc(_key: StringName) -> Variant:
		return null


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return
	Kernel.Events.Subscribe(TOPICS.MONSTER_DIED, CaptureDeath, 0, false, self)
	Kernel.Events.Subscribe(TOPICS.BATTLE_FINISHED, CaptureFinish, 0, false, self)
	# 开战预热（perf 11-14 定位的 147ms 尖峰修复）：boot 后战斗核脚本与战术界面场景应在缓存里。
	Check(ResourceLoader.has_cached("res://Assets/Scripts/Battle/core/GridBattle.gd"),
		"战斗核脚本已预热进缓存")
	Check(ResourceLoader.has_cached("res://Assets/Resources/UI/Battle/TacticsView.tscn"),
		"战术界面场景已预热进缓存")

	# 1) 胜利 + world_monster_id → 统一结局 victory，发 MONSTER_DIED。
	var _winService = MakeService({"worldMonsterId": "monster7",
		"title": "遭遇「白泽」", "level": 2, "loot": "battleCommon", "lootCount": 1,
		"source": "worldMonster"}, "blue", "redDead")
	var _winResult: Dictionary = await _winService.PrepareResult()
	Check(str(_winResult.get("outcome", "")) == "victory", "胜利口径：outcome = victory")
	Check(bool(_winResult.get("victory", false)), "胜利口径：victory = true")
	Check(str(_winResult.get("reason", "")) == "redDead", "胜利口径：reason 透传")
	Check(finishes.size() == 1 and bool((finishes[0] as Dictionary).get("victory", false)),
		"胜利口径：BATTLE_FINISHED 带 victory")
	Check(deaths.size() == 1, "胜利口径：发 MONSTER_DIED（%d 条）" % deaths.size())
	if deaths.size() == 1:
		Check(str((deaths[0] as Dictionary).get("id", "")) == "monster7",
			"MONSTER_DIED payload.id = 世界怪 id")
		Check(str((deaths[0] as Dictionary).get("source", "")) == "worldBattle",
			"MONSTER_DIED payload.source = world_battle")

	# 2) 败退 + world_monster_id → outcome = defeat，不发 MONSTER_DIED，怪留在原地。
	var _loseService = MakeService({"worldMonsterId": "monster8",
		"title": "遭遇", "level": 1, "source": "worldMonster"}, "red", "blueDead")
	var _loseResult: Dictionary = await _loseService.PrepareResult()
	Check(str(_loseResult.get("outcome", "")) == "defeat", "败退口径：outcome = defeat")
	Check(not bool(_loseResult.get("victory", true)), "败退口径：victory = false")
	Check(deaths.size() == 1, "败退口径：不发 MONSTER_DIED")

	# 3) 胜利但没有 world_monster_id（对话触发器/营地）→ 不发 MONSTER_DIED。
	var _plainService = MakeService({"title": "测试战斗", "level": 1,
		"loot": "battleCommon", "lootCount": 1, "source": "dialogue"}, "blue", "redDead")
	var _plainResult: Dictionary = await _plainService.PrepareResult()
	Check(str(_plainResult.get("outcome", "")) == "victory", "非世界遭遇：胜利照常")
	Check(deaths.size() == 1, "非世界遭遇：不发 MONSTER_DIED")

	# 4) 超时（打满回合）：即使蓝方血量占优，核心 winner=blue，也必须归"超时"——
	#    不算胜利，不发奖励，不判世界怪死亡。这就是"必须输/必须打满回合"契约的关键口径。
	var _timeoutService = MakeService({"worldMonsterId": "monster9",
		"title": "遭遇", "level": 1, "source": "worldMonster"}, "blue", "timeout")
	var _timeoutResult: Dictionary = await _timeoutService.PrepareResult()
	Check(str(_timeoutResult.get("outcome", "")) == "timeout", "超时口径：outcome = timeout")
	Check(not bool(_timeoutResult.get("victory", true)), "超时口径：victory = false（蓝方血多也不算赢）")
	Check((_timeoutResult.get("rewards", ["x"]) as Array).is_empty(), "超时口径：不发奖励")
	Check(deaths.size() == 1, "超时口径：不判世界怪死亡")

	Finish()


## 真实 BattleService，仅换掉战斗核心（假 runtime）与数据层；结算是真代码路径。
func MakeService(request: Dictionary, winner: String, reason: String):
	var _service = BATTLE_SERVICE_SCRIPT.new()
	_service.set("ModuleRef", StubModule.new())
	_service.set("data", FakeData.new())
	_service.set("request", request)
	var _fake := FakeRuntime.new()
	_fake.Winner = winner
	_fake.reason = reason
	_service.set("Runtime", _fake)
	return _service


func CaptureDeath(payload: Variant) -> void:
	if payload is Dictionary:
		deaths.append(payload)


func CaptureFinish(payload: Variant) -> void:
	if payload is Dictionary:
		finishes.append(payload)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
