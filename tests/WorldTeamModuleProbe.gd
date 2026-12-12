extends Node

## 队伍视图模块自测：fake host 读写状态、fake 队员控制器，证明切人与跟随清理只走注入。
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/WorldTeamModuleProbe.tscn

const WORLD_TEAM_VIEW := preload("res://Assets/Scripts/Adventure/WorldTeamView.gd")

var passCount := 0
var fail := 0


class ControlSpy:
	var aborted := 0

	func Abort() -> void:
		aborted += 1


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestHostState()
	TestTeardownFollowers()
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
	# 第 5 步：主控 id 归模块自己持有，host 里故意放一份假值，模块不应读它。
	return {
		"get__controlled_id": func() -> Variant: return "hostFake",
		"set__controlled_id": func(value: Variant) -> void: state["controlledId"] = value,
	}


func NewModule(state: Dictionary):
	var _team = WORLD_TEAM_VIEW.new()
	_team.name = "TeamProbe"
	add_child(_team)
	_team.Setup(Host(state))
	return _team


func TestHostState() -> void:
	var _state := {}
	var _team = NewModule(_state)
	Check(_team.ControlledId == "", "主控 id 初始为空，不读 host 假值")
	_team.ControlledId = "heroB"
	Check(_state.is_empty(), "写主控 id 不回 host")
	_team.MemberCells = {"heroA": Vector2i(1, 2)}
	Check((_team.MemberCells as Dictionary).has("heroA"), "队员格由模块自己持有")
	_team.queue_free()


func TestTeardownFollowers() -> void:
	var _state := {"controlledId": "", "MemberCells": {}}
	var _team = NewModule(_state)
	var _spy := ControlSpy.new()
	_team.followerUnits = {"heroA": {"control": _spy}}
	_team.followerTokens = {"heroA": RefCounted.new()}
	_team.followerGround = Vector2i(3, 4)
	_team.Teardown()
	Check(_spy.aborted == 1, "teardown 中止跟随队员（一次）")
	Check(_team.followerUnits.is_empty(), "teardown 清空跟随表")
	Check(_team.followerTokens.is_empty(), "teardown 清空跟随 token 表")
	Check(_team.followerGround == null, "teardown 清空编队格")
	_team.queue_free()
