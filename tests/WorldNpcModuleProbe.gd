extends Node

## NPC 视图模块自测：fake host + fake 气泡/大脑，证明收尾只清模块自己的东西。
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/WorldNpcModuleProbe.tscn

const WORLD_NPC_VIEW := preload("res://Assets/Scripts/Adventure/WorldNpcView.gd")

var passCount := 0
var fail := 0


class SpeechSpy:
	var cleared := 0

	func Clear() -> void:
		cleared += 1


class SimSpy:
	var disposed := 0

	func DisposeNpcAI() -> void:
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
	var _npc = WORLD_NPC_VIEW.new()
	_npc.name = "NpcProbe"
	add_child(_npc)
	_npc.Setup({
		"refs": {},
		"get__sim": func() -> Variant: return sim,
		"set__sim": func(_value: Variant) -> void: pass,
	})
	return _npc


func TestTeardownWithoutSim() -> void:
	var _npc = NewModule(null)
	_npc.npcBrain = RefCounted.new()
	var _speech := SpeechSpy.new()
	_npc.npcSpeech = _speech
	_npc.Teardown()
	Check(_npc.npcBrain == null, "没有 sim 时 teardown 清空大脑")
	Check(_speech.cleared == 1, "teardown 清空气泡（一次）")
	Check(_npc.npcSpeech == null, "气泡句柄置空")
	_npc.queue_free()


func TestTeardownWithSim() -> void:
	var _sim := SimSpy.new()
	var _npc = NewModule(_sim)
	_npc.Teardown()
	Check(_sim.disposed == 1, "有 sim 时 AI 收尾交给 sim（一次）")
	Check(_npc.npcSpeech == null, "有 sim 时气泡同样置空")
	_npc.queue_free()
