extends Node

## 输入路由单测：顺位、未覆写落空、通道隔离、inactive 跳过、注销、释放剔除、动作翻译。

const INPUT_SERVICE_SCRIPT := preload("res://Assets/Scripts/Input/InputService.gd")
const INPUT_MODEL := preload("res://Assets/Scripts/Input/InputModel.gd")
const INPUT_MGR_SCRIPT := preload("res://Assets/Scripts/Input/InputMgr.gd")
const FAKE_UNIT_SCRIPT := preload("res://tests/InputFakeUnit.gd")

var passCount := 0
var fail := 0
var service = null
var low = null
var high = null


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	service = INPUT_SERVICE_SCRIPT.new()
	service.name = "InputService"
	add_child(service)
	var _bus := EventBus.new()
	add_child(_bus)
	service.Setup(_bus)
	INPUT_MGR_SCRIPT.Bind(service)

	Check(INPUT_MGR_SCRIPT.IsLive(), "InputMgr 已绑上实现块")

	TestActionMap()
	TestPriorityAndFallback()
	TestStageIsolation()
	TestInactiveSkip()
	TestUnregister()
	TestFreedPrune()

	INPUT_MGR_SCRIPT.Unbind(service)
	Finish()


func TestActionMap() -> void:
	Check(INPUT_MODEL.ActionOf(Key(KEY_M)) == INPUT_MODEL.ACTION_MAP, "M 翻译成 map")
	Check(INPUT_MODEL.ActionOf(Key(KEY_ESCAPE)) == INPUT_MODEL.ACTION_CANCEL, "Esc 翻译成 cancel")
	Check(INPUT_MODEL.ActionOf(Key(KEY_SPACE)) == INPUT_MODEL.ACTION_CONFIRM, "空格翻译成 confirm")
	Check(INPUT_MODEL.ActionOf(Key(KEY_M, false)) == &"", "松键不翻译")
	var _echo := Key(KEY_M)
	_echo.echo = true
	Check(INPUT_MODEL.ActionOf(_echo) == &"", "echo 不翻译")
	Check(INPUT_MODEL.ActionOf(InputEventMouseMotion.new()) == &"", "鼠标不走进键盘翻译")


func TestPriorityAndFallback() -> void:
	low = FAKE_UNIT_SCRIPT.new()
	low.tag = "low"
	low.priority = 10
	low.actions = {INPUT_MODEL.ACTION_MAP: true, INPUT_MODEL.ACTION_INTERACT: true}
	high = FAKE_UNIT_SCRIPT.new()
	high.tag = "high"
	high.priority = 20
	high.actions = {INPUT_MODEL.ACTION_MAP: true}
	service.Register(low)
	service.Register(high)

	service.DispatchEvent(Key(KEY_M), INPUT_MODEL.STAGE_UNHANDLED)
	Check(high.calls == ["map"], "顺位高的先收 map")
	Check(low.calls.is_empty(), "高顺位收下后低顺位不再收")

	service.DispatchEvent(Key(KEY_E), INPUT_MODEL.STAGE_UNHANDLED)
	Check(high.calls == ["map", "interact"], "高顺位也收到 interact 但没覆写")
	Check(low.calls == ["interact"], "IB 默认落空后低顺位收 interact")


func TestStageIsolation() -> void:
	var _pre := FAKE_UNIT_SCRIPT.new()
	_pre.tag = "pre"
	_pre.priority = 100
	_pre.stage = INPUT_MODEL.STAGE_PRE_GUI
	_pre.actions = {INPUT_MODEL.ACTION_MAP: true}
	service.Register(_pre)

	service.DispatchEvent(Key(KEY_M), INPUT_MODEL.STAGE_UNHANDLED)
	Check(_pre.calls.is_empty(), "GUI 后通道不收 pre 单元")

	service.DispatchEvent(Key(KEY_M), INPUT_MODEL.STAGE_PRE_GUI)
	Check(_pre.calls == ["map"], "pre 通道收到 pre 单元")
	service.Unregister(_pre)


func TestInactiveSkip() -> void:
	high.active = false
	high.calls.clear()
	low.calls.clear()
	service.DispatchEvent(Key(KEY_M), INPUT_MODEL.STAGE_UNHANDLED)
	Check(high.calls.is_empty(), "inactive 的高顺位不收")
	Check(low.calls == ["map"], "跳过 inactive 后低顺位收")
	high.active = true


func TestUnregister() -> void:
	service.Unregister(high)
	high.calls.clear()
	low.calls.clear()
	service.DispatchEvent(Key(KEY_M), INPUT_MODEL.STAGE_UNHANDLED)
	Check(high.calls.is_empty(), "注销后不再收")
	Check(low.calls == ["map"], "注销高顺位后低顺位继续收")


func TestFreedPrune() -> void:
	var _temp := FAKE_UNIT_SCRIPT.new()
	_temp.priority = 200
	_temp.actions = {INPUT_MODEL.ACTION_MAP: true}
	service.Register(_temp)
	_temp.free()
	low.calls.clear()
	service.DispatchEvent(Key(KEY_M), INPUT_MODEL.STAGE_UNHANDLED)
	Check(low.calls == ["map"], "释放的单元下次派发被剔除，低顺位照收")


func Key(code: int, pressed := true) -> InputEventKey:
	var _event := InputEventKey.new()
	_event.physical_keycode = code
	_event.keycode = code
	_event.pressed = pressed
	return _event


func Check(ok: bool, text: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + text)
	else:
		fail += 1
		print("  FAIL " + text)


func Finish() -> void:
	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
