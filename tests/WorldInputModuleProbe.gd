extends Node

## 输入视图模块自测：fake host 常量与状态，证明移动模式/房间模式只认注入。
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/WorldInputModuleProbe.tscn

const WORLD_INPUT_VIEW := preload("res://Assets/Scripts/Adventure/WorldInputView.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestConstsFromHost()
	TestMoveMode()
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func Host(state: Dictionary) -> Dictionary:
	return {
		"refs": {},
		"cTile": state.get("tile", Vector2(4, 2)),
		"cMoveRange": state.get("moveRange", 5),
		"cHeroSize": Vector2(10, 10),
		"cCamStep": 1.1, "cCamMin": 0.3, "cCamMax": 0.9,
		"cPathMargin": 5, "cPathStepUs": 3500,
		"cTouchGrace": 350, "cStickThreshold": 18.0,
		"cHeroSpeedPx": 300.0, "cAroundNeighbors": [],
		"getRoomMode": func() -> Variant: return state.get("roomMode", false),
		"setRoomMode": func(value: Variant) -> void: state["roomMode"] = value,
	}


func NewModule(state: Dictionary):
	var _inputView = WORLD_INPUT_VIEW.new()
	_inputView.name = "InputProbe"
	add_child(_inputView)
	_inputView.Setup(Host(state))
	return _inputView


func TestConstsFromHost() -> void:
	var _state := {"tile": Vector2(4, 2), "moveRange": 7}
	var _m = NewModule(_state)
	Check(_m.tile == Vector2(4, 2), "格子尺寸从 host 注入")
	Check(_m.moveRange == 7, "移动范围从 host 注入")
	_m.queue_free()


func TestMoveMode() -> void:
	var _state := {"roomMode": false}
	var _m = NewModule(_state)
	_m.MoveMode = ConstDefine.MOVE_MODE_DIRECT
	Check(_m.EffectiveMoveMode() == ConstDefine.MOVE_MODE_DIRECT, "自由模式按自身状态")
	_state["roomMode"] = true
	Check(_m.EffectiveMoveMode() == ConstDefine.MOVE_MODE_CLICK, "房间模式强制点击移动")
	_m.CancelPathJob()
	Check(true, "没有寻路任务时取消安全")
	_m.queue_free()
