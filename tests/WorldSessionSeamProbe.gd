extends Node

const WORLD_HERO_SCRIPT = preload("res://Assets/Scripts/Adventure/WorldHeroView.gd")
const LOCAL_AUTH_SCRIPT = preload("res://Assets/Scripts/Core/authority/LocalWorldAuthority.gd")
const WORLD_SESSION_SCRIPT = preload("res://Assets/Scripts/Core/authority/WorldSession.gd")
const LOCAL_SESSION_SCRIPT = preload("res://Assets/Scripts/Core/authority/LocalWorldSession.gd")

var passed: int = 0
var failed: int = 0

class FakeSim:
	extends RefCounted
	signal EventsOut(events: Array)
	signal StateChanged(state: Dictionary)
	var appliedCmds: Array = []
	var ticked: int = 0
	var tornDown: int = 0
	var setupCalled: bool = false
	var worldAttached: bool = false
	func Setup(_c: Variant, _p: Variant) -> void: setupCalled = true
	func AttachWorld(_m: Variant, _w: Variant, _h: Variant) -> void: worldAttached = true
	func SetInteractShapes(_s: Variant) -> void: pass
	func ApplyCommand(cmd: Variant) -> Dictionary:
		appliedCmds.append(cmd)
		return {"ok": true, "cmd": cmd}
	func GetState() -> Dictionary: return {"rev": 1}
	func Tick(_dt: Variant) -> Array:
		ticked += 1
		return [{"kind": "tick"}]
	func Teardown() -> void: tornDown += 1

func _ready() -> void:
	call_deferred("Run")

func Run() -> void:
	TestHeroActorsTable()
	TestLocalWorldAuthorityBinding()
	TestLocalWorldSessionLifecycle()
	print("[WORLD_SESSION_SEAM] RESULT pass=%d fail=%d" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)

func Check(_cond: bool, _label: String) -> void:
	if _cond:
		passed += 1
	else:
		failed += 1
		print("[WORLD_SESSION_SEAM] FAIL %s" % _label)

func TestHeroActorsTable() -> void:
	var _view = WORLD_HERO_SCRIPT.new()
	var _localId: String = "zz_local"
	_view.leaderId = _localId
	_view.SyncLocalActor()
	Check(_view.actors.has(_localId) and _view.actors[_localId].get("isLocal", false) == true, "hero: local synced")
	_view.RegisterActor("remote_1", {"name": "路人"})
	Check(_view.actors.has("remote_1") and _view.actors["remote_1"].get("isLocal", false) == false, "hero: remote registered")
	var _ids: Variant = _view.ActorIds()
	Check(_ids.size() == 2 and _ids[0] == "remote_1" and _ids[1] == _localId, "hero: actor ids sorted")
	_view.UnregisterActor("remote_1")
	Check(_view.actors.has(_localId) and not _view.actors.has("remote_1"), "hero: local survives")
	_view.Teardown()
	Check(_view.actors.is_empty(), "hero: teardown clears actors")
	_view.queue_free()

func TestLocalWorldAuthorityBinding() -> void:
	var _auth = LOCAL_AUTH_SCRIPT.new()
	var _cmd: Dictionary = {"kind": "move"}
	Check(str(_auth.ApplyCommand(_cmd)).contains("notImplemented"), "auth: unbound notImplemented")
	var _fake: FakeSim = FakeSim.new()
	_auth.Bind(_fake)
	Check(_auth.ApplyCommand(_cmd).get("ok", false) == true and _fake.appliedCmds.size() == 1, "auth: apply delegated")
	Check(_auth.GetState().get("rev", 0) == 1, "auth: state delegated")
	Check(_auth.Tick(0.1) == [{"kind": "tick"}] and _fake.ticked == 1, "auth: tick delegated")
	var _seen: Array = []
	_auth.EventsOut.connect(func(_ev: Array) -> void: _seen.append(_ev))
	_auth.StateChanged.connect(func(_st: Dictionary) -> void: _seen.append(_st))
	_fake.EventsOut.emit([{"kind": "ev"}])
	_fake.StateChanged.emit({"rev": 2})
	Check(_seen.size() == 2, "auth: signals forwarded")
	_auth.Unbind()
	Check(str(_auth.ApplyCommand(_cmd)).contains("notImplemented"), "auth: unbind restores notImplemented")

func TestLocalWorldSessionLifecycle() -> void:
	var _base = WORLD_SESSION_SCRIPT.new()
	Check(not _base.has_method("Sim"), "session: base does not expose Sim()")
	Check(str(_base.Enter({})).contains("notImplemented"), "session: base Enter")
	Check(str(_base.SwitchPlane("plane_2")).contains("notImplemented"), "session: base SwitchPlane")
	var _local = LOCAL_SESSION_SCRIPT.new()
	Check(_local.has_method("Sim"), "session: local exposes Sim()")
	Check(str(_local.Enter({})).contains("simMissing"), "session: missing sim")
	var _fake: FakeSim = FakeSim.new()
	var _entered: Array = []
	var _left: Array = []
	_local.Entered.connect(func(_a: Variant = null, _b: Variant = null) -> void: _entered.append(_a))
	_local.Left.connect(func(_reason: Variant = null) -> void: _left.append(_reason))
	var _opts: Dictionary = {"sim": _fake, "config": {}, "ports": {}, "map": {}, "mapW": 8, "mapH": 8}
	Check(_local.Enter(_opts).get("ok", false) == true, "session: Enter ok")
	Check(_local.IsActive() == true and _entered.size() == 1, "session: active + Entered")
	Check(_local.ApplyCommand({"kind": "move"}).get("ok", false) == true and _fake.appliedCmds.size() == 1, "session: apply forwarded")
	Check(_local.Tick(0.1) == [{"kind": "tick"}] and _fake.ticked == 1, "session: tick forwarded")
	Check(str(_local.SwitchPlane("plane_2")).contains("notImplemented"), "session: SwitchPlane notImplemented")
	_local.Leave("exit")
	Check(_fake.tornDown == 1 and _left == ["exit"] and _local.IsActive() == false, "session: leave + Left + inactive")
