extends Node

## E1 探针：权威插座形状 + 状态/命令/事件协议常量 + feature_flags 本地/远程开关。
## 只验形状，不验玩法（计算搬运归 E2/E4）；写好不跑。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetEAuthorityProbe.tscn

const AUTHORITY_MODEL_SCRIPT = preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")
const WORLD_AUTHORITY_SCRIPT = preload("res://Assets/Scripts/Core/authority/WorldAuthority.gd")
const LOCAL_WORLD_AUTHORITY_SCRIPT = preload("res://Assets/Scripts/Core/authority/LocalWorldAuthority.gd")
const REMOTE_WORLD_AUTHORITY_SCRIPT = preload("res://Assets/Scripts/Core/authority/RemoteWorldAuthority.gd")

const LEGACY_FLAG_KEYS: Array = ["chatEnabled", "rankEnabled", "mailEnabled", "achievementOnline"]

var passCount := 0
var fail := 0


class FakeAuthority extends "res://Assets/Scripts/Core/authority/WorldAuthority.gd":
	func ApplyCommand(cmd: Dictionary) -> Dictionary:
		StateChanged.emit({"hero": {"echo": cmd}})
		return {"ok": true}

	func Tick(_dt: float) -> Array:
		var _events: Array = [{"kind": "stateChanged"}]
		EventsOut.emit(_events)
		return _events


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestProtocolConstants()
	TestBaseShape()
	TestLocalShape()
	TestRemoteShape()
	TestModeFromFlags()
	TestFeatureFlags()
	TestSignalShape()
	print("[NETE_AUTHORITY] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func TestProtocolConstants() -> void:
	Check(AUTHORITY_MODEL_SCRIPT.AUTH_LOCAL == "local", "AUTH_LOCAL = local")
	Check(AUTHORITY_MODEL_SCRIPT.AUTH_REMOTE == "remote", "AUTH_REMOTE = remote")
	Check(AUTHORITY_MODEL_SCRIPT.CMD_MOVE == "move" and AUTHORITY_MODEL_SCRIPT.CMD_INTERACT == "interact" and AUTHORITY_MODEL_SCRIPT.CMD_USE_SKILL == "useSkill" and AUTHORITY_MODEL_SCRIPT.CMD_TICK == "tick", "命令 kinds 齐全")
	Check(AUTHORITY_MODEL_SCRIPT.EVENT_STATE_CHANGED == "stateChanged" and AUTHORITY_MODEL_SCRIPT.EVENT_OBJECT_ADDED == "objectAdded" and AUTHORITY_MODEL_SCRIPT.EVENT_OBJECT_REMOVED == "objectRemoved", "事件 kinds 齐全")
	Check(AUTHORITY_MODEL_SCRIPT.STATE_HERO == "hero" and AUTHORITY_MODEL_SCRIPT.STATE_OBJECTS == "objects" and AUTHORITY_MODEL_SCRIPT.STATE_CLOCK == "clock" and AUTHORITY_MODEL_SCRIPT.STATE_FOG == "fog", "状态键齐全")


func TestBaseShape() -> void:
	var _authority = WORLD_AUTHORITY_SCRIPT.new()
	Check(str(_authority.AuthorityMode()) == AUTHORITY_MODEL_SCRIPT.AUTH_LOCAL, "基类默认 local")
	Check(_authority.has_signal("EventsOut") and _authority.has_signal("StateChanged"), "基类信号 events_out/state_changed 齐全")
	var _applied: Dictionary = _authority.ApplyCommand({"kind": AUTHORITY_MODEL_SCRIPT.CMD_MOVE})
	Check(not bool(_applied.get("ok", true)) and str(_applied.get("error", "")) == "notImplemented", "基类 apply_command not_implemented")
	Check((_authority.GetState() as Dictionary).is_empty(), "基类 get_state 空")
	Check((_authority.Tick(0.016) as Array).is_empty(), "基类 tick 空")


func TestLocalShape() -> void:
	var _local = LOCAL_WORLD_AUTHORITY_SCRIPT.new()
	Check(is_instance_of(_local, WORLD_AUTHORITY_SCRIPT), "本地块继承权威基类")
	Check(str(_local.AuthorityMode()) == AUTHORITY_MODEL_SCRIPT.AUTH_LOCAL, "本地块 authority_mode=local")
	Check(_local.has_signal("EventsOut") and _local.has_signal("StateChanged"), "本地块保留同名信号")
	var _applied: Dictionary = _local.ApplyCommand({"kind": AUTHORITY_MODEL_SCRIPT.CMD_INTERACT})
	Check(not bool(_applied.get("ok", true)) and str(_applied.get("error", "")) == "notImplemented", "本地块 apply_command not_implemented")
	Check((_local.GetState() as Dictionary).is_empty(), "本地块 get_state 空")
	Check((_local.Tick(0.016) as Array).is_empty(), "本地块 tick 空")


func TestRemoteShape() -> void:
	var _remote = REMOTE_WORLD_AUTHORITY_SCRIPT.new()
	Check(is_instance_of(_remote, WORLD_AUTHORITY_SCRIPT), "远端块继承权威基类")
	Check(str(_remote.AuthorityMode()) == AUTHORITY_MODEL_SCRIPT.AUTH_REMOTE, "远端块 authority_mode=remote")
	Check(_remote.has_signal("EventsOut") and _remote.has_signal("StateChanged"), "远端块保留同名信号")
	var _applied: Dictionary = _remote.ApplyCommand({"kind": AUTHORITY_MODEL_SCRIPT.CMD_USE_SKILL})
	Check(not bool(_applied.get("ok", true)) and str(_applied.get("error", "")) == "notImplemented", "远端块 apply_command not_implemented")
	Check((_remote.GetState() as Dictionary).is_empty(), "远端块 get_state 空")
	Check((_remote.Tick(0.016) as Array).is_empty(), "远端块 tick 空")


func TestModeFromFlags() -> void:
	Check(str(AUTHORITY_MODEL_SCRIPT.ModeFromFlags({"worldAuthority": "remote"}, "worldAuthority")) == AUTHORITY_MODEL_SCRIPT.AUTH_REMOTE, "mode_from_flags 读到 remote")
	Check(str(AUTHORITY_MODEL_SCRIPT.ModeFromFlags({"worldAuthority": "local"}, "worldAuthority")) == AUTHORITY_MODEL_SCRIPT.AUTH_LOCAL, "mode_from_flags 读到 local")
	Check(str(AUTHORITY_MODEL_SCRIPT.ModeFromFlags({}, "worldAuthority")) == AUTHORITY_MODEL_SCRIPT.AUTH_LOCAL, "缺键默认 local")
	Check(str(AUTHORITY_MODEL_SCRIPT.ModeFromFlags({"worldAuthority": "cloud"}, "worldAuthority")) == AUTHORITY_MODEL_SCRIPT.AUTH_LOCAL, "非法值回 local")
	Check(str(AUTHORITY_MODEL_SCRIPT.ModeFromFlags({"worldAuthority": ""}, "worldAuthority")) == AUTHORITY_MODEL_SCRIPT.AUTH_LOCAL, "空串回 local")
	Check(str(AUTHORITY_MODEL_SCRIPT.ModeFromFlags({"battleAuthority": "remote"}, "worldAuthority")) == AUTHORITY_MODEL_SCRIPT.AUTH_LOCAL, "只认指定 key，别键 remote 不影响")


func TestFeatureFlags() -> void:
	var _flags: Variant = Kernel.Assets.LoadJson("data/featureFlags.json", {})
	Check(_flags is Dictionary, "feature_flags.json 经 gateway 读到 Dictionary")
	if not (_flags is Dictionary):
		return
	var _flagsDict := _flags as Dictionary
	for _key in ["worldAuthority", "battleAuthority"]:
		Check(_flagsDict.has(_key), "feature_flags 含 " + str(_key))
		Check(str(_flagsDict.get(_key, "")) == "local", str(_key) + " = local")
		Check(str(AUTHORITY_MODEL_SCRIPT.ModeFromFlags(_flagsDict, _key)) == "local", str(_key) + " 经 mode_from_flags = local")
	for _key in LEGACY_FLAG_KEYS:
		Check(_flagsDict.has(_key), "旧键仍在 " + str(_key))
		# 一期开公屏聊天, 其余旧功能开关仍关 .
		var _expect: bool = str(_key) == "chatEnabled"
		Check(bool(_flagsDict.get(_key, not _expect)) == _expect, "旧键 " + str(_key) + (" 为 true" if _expect else " 仍为 false"))


func TestSignalShape() -> void:
	var _fake = FakeAuthority.new()
	var _outEvents: Array = []
	var _outStates: Array = []
	_fake.EventsOut.connect(func(events: Array) -> void: _outEvents.append(events))
	_fake.StateChanged.connect(func(state: Dictionary) -> void: _outStates.append(state))
	var _applied: Dictionary = _fake.ApplyCommand({"kind": "move"})
	Check(bool(_applied.get("ok", false)), "FakeAuthority apply_command ok=true")
	Check(_outStates.size() == 1 and _outStates[0] is Dictionary, "state_changed 订阅收到 1 次")
	var _ticked: Array = _fake.Tick(0.016)
	Check(_ticked.size() == 1, "FakeAuthority tick 返回 1 条事件")
	Check(_outEvents.size() == 1, "events_out 订阅收到 1 次")
	if _outEvents.size() == 1:
		Check((_outEvents[0] as Array).size() == 1, "events_out 载荷是事件数组")


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
