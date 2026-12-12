extends Node

## 怪物桥模块自测：fake host + fake 大脑，证明收尾按 sim 在不在分两路处置。
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/WorldMonsterModuleProbe.tscn

const WORLD_MONSTER_BRIDGE := preload("res://Assets/Scripts/Adventure/WorldMonsterBridge.gd")

var passCount := 0
var fail := 0


class BrainSpy:
	var disposed := 0

	func Dispose() -> void:
		disposed += 1


class SimSpy:
	var disposed := 0

	func DisposeMonsterAI() -> void:
		disposed += 1


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestTeardownWithoutSim()
	TestTeardownWithSim()
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func NewModule(sim: Variant):
	var _monster = WORLD_MONSTER_BRIDGE.new()
	_monster.name = "MonsterProbe"
	add_child(_monster)
	_monster.Setup({
		"refs": {},
		"get__sim": func() -> Variant: return sim,
		"set__sim": func(_value: Variant) -> void: pass,
	})
	return _monster


func TestTeardownWithoutSim() -> void:
	var _monster = NewModule(null)
	var _brain := BrainSpy.new()
	_monster.monsterBrains = {"m1": _brain}
	_monster.monsterWorld = RefCounted.new()
	_monster.Teardown()
	Check(_brain.disposed == 1, "没有 sim 时自己拆执行器（一次）")
	Check((_monster.monsterBrains as Dictionary).is_empty(), "执行器表清空")
	Check(_monster.monsterWorld == null, "世界钩子断开")
	_monster.queue_free()


func TestTeardownWithSim() -> void:
	var _sim := SimSpy.new()
	var _monster = NewModule(_sim)
	var _brain := BrainSpy.new()
	_monster.monsterBrains = {"m1": _brain}
	_monster.Teardown()
	Check(_sim.disposed == 1, "有 sim 时收尾交给 sim（一次）")
	Check(_brain.disposed == 0, "sim 在场时不重复拆执行器")
	Check(_monster.monsterWorld == null, "世界钩子同样断开")
	_monster.queue_free()
