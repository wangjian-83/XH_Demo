extends Node

## world_snapshot 模块自测：fake host + fake store 验证装载门，读取，事件写盘与结束局行为。
## 跑法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/WorldSnapshotModuleProbe.tscn

const WORLD_SNAPSHOT := preload("res://Assets/Scripts/Adventure/WorldSnapshot.gd")

var passCount := 0
var fail := 0


class FakeStore:
	var data: Dictionary = {}
	var saved: Array = []
	var cleared := 0

	func Load() -> Dictionary:
		return data

	func Save(payload: Dictionary) -> bool:
		saved.append(payload)
		data = payload
		return true

	func Clear() -> bool:
		cleared += 1
		data = {}
		return true


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestDisabledWithoutProbeFlag()
	TestTakeAndRestore()
	TestEventWrites()
	TestApplyAiLibraries()
	TestEndRunSkipsExitWrite()
	TestNotLoadedNoWrite()
	TestCloseDedupesExitWrite()
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func Host(opts := {}) -> Dictionary:
	return {
		"roomMode": func() -> bool: return bool(opts.get("room", false)),
		"isLoaded": func() -> bool: return bool(opts.get("loaded", true)),
		"map": func() -> Dictionary: return opts.get("map", {"tiles": [], "objects": []}),
		"mapSize": func() -> Vector2i: return Vector2i(8, 8),
		"heroCell": func() -> Vector2i: return Vector2i(3, 4),
		"objectStore": func(): return null,
		"objectStream": func(): return null,
		"fogLayer": func(): return null,
		"clock": func(): return null,
		"disasterLayer": func(): return null,
		"accountUid": func() -> int: return 7,
		"takePendingMapPath": func() -> String: return "",
		"restorePendingMapPath": func(_path: String) -> void: pass,
	}


func NewModule(store, probeEnabled := true):
	var _module = WORLD_SNAPSHOT.new()
	_module.name = "SnapshotProbeModule"
	add_child(_module)
	_module.Setup(Host(), store, probeEnabled)
	return _module


func TestDisabledWithoutProbeFlag() -> void:
	var _store := FakeStore.new()
	var _module = NewModule(_store, false)
	Check(_module.Take().is_empty(), "测试场景默认停用：take 返回空")
	_module.Activate()
	_module.call("OnAppHide")
	Check(_store.saved.is_empty(), "停用时切后台不写盘")
	_module.Teardown()
	Check(_store.saved.is_empty(), "停用时 teardown 不写盘")
	_module.queue_free()


func TestTakeAndRestore() -> void:
	var _store := FakeStore.new()
	_store.data = {"v": 1, "uid": 7, "templateSig": WORLD_SNAPSHOT.TemplateSignature(),
		"map": {"tiles": [], "objects": []}}
	var _module = NewModule(_store)
	Check(not _module.Take().is_empty(), "同账号快照可读回")
	Check(_module.IsRestored(), "读回后标记为已恢复")
	var _other := FakeStore.new()
	_other.data = {"v": 1, "uid": 8, "map": {"tiles": []}}
	var _moduleOther = NewModule(_other)
	Check(_moduleOther.Take().is_empty(), "异账号快照作废")
	Check(_other.cleared == 1, "异账号快照被清掉")
	Check(_other.data.is_empty(), "清除后存储为空")
	# 模板保存后签名变化: 旧跑局快照作废并清掉, 让世界按新模板重新生成.
	var _stale := FakeStore.new()
	_stale.data = {"v": 1, "uid": 7, "templateSig": "old-template",
		"map": {"tiles": [], "objects": []}}
	var _moduleStale = NewModule(_stale)
	Check(_moduleStale.Take().is_empty(), "模板变化后旧快照作废")
	Check(_stale.cleared == 1, "模板变化的旧快照被清掉")
	Check(not _moduleStale.IsRestored(), "模板变化的旧快照不标记恢复")
	_module.queue_free()
	_moduleOther.queue_free()
	_moduleStale.queue_free()


func TestEventWrites() -> void:
	var _store := FakeStore.new()
	var _module = NewModule(_store)
	Check(_module.Take().is_empty(), "空存储 take 返回空")
	_module.Activate()
	Check(_store.saved.is_empty(), "激活不写盘（游戏中不落盘）")
	Check(_module.get_node_or_null("RunSnapshotTimer") == null, "不再建周期存档计时器")
	_module.call("OnAppHide")
	Check(_store.saved.size() == 1, "切后台写一次盘")
	var _first: Dictionary = _store.saved[0]
	Check(int(_first.get("v", 0)) == 1, "写出的版本号 v=1")
	Check((_first.get("hero", []) as Array) == [3, 4], "写出的主角格 (3,4)")
	Check(int(_first.get("fogW", 0)) == 8 and int(_first.get("fogH", 0)) == 8, "写出的雾尺寸 8×8")
	_module.Teardown()
	Check(_store.saved.size() == 2, "退树再补写一次")
	_module.queue_free()


func TestApplyAiLibraries() -> void:
	# 读档恢复：Apply 把快照里的 aiLibraries 状态原样交给宿主回调（1 个参数）
	var _store := FakeStore.new()
	var _host := Host()
	var _got: Array = []
	_host["restoreAiLibraries"] = func(state: Variant) -> void: _got.append(state)
	var _module = WORLD_SNAPSHOT.new()
	_module.name = "SnapshotProbeAiLibraries"
	add_child(_module)
	_module.Setup(_host, _store, true)
	var _state := {"relation": {"values": {"a>b": {"grudge": 5.0}}}}
	_module.Apply({"aiLibraries": _state})
	Check(_got.size() == 1, "Apply 调 restoreAiLibraries 一次")
	Check(_got.size() == 1 and _got[0] is Dictionary and (_got[0] as Dictionary).has("relation"),
		"restoreAiLibraries 收到快照里的 aiLibraries 参数")
	_module.queue_free()


func TestEndRunSkipsExitWrite() -> void:
	var _store := FakeStore.new()
	var _module = NewModule(_store)
	_module.EndRun()
	Check(_store.cleared == 1, "结束局清掉快照")
	_module.Teardown()
	Check(_store.saved.is_empty(), "结束局后退树不再写盘")
	_module.queue_free()


func TestNotLoadedNoWrite() -> void:
	var _store := FakeStore.new()
	var _module = WORLD_SNAPSHOT.new()
	_module.name = "SnapshotProbeNotLoaded"
	add_child(_module)
	_module.Setup(Host({"loaded": false}), _store, true)
	_module.Activate()
	_module.call("OnAppHide")
	_module.Teardown()
	Check(_store.saved.is_empty(), "未装载完成不写盘")
	_module.queue_free()


func TestCloseDedupesExitWrite() -> void:
	var _store := FakeStore.new()
	var _module = NewModule(_store)
	_module.Activate()
	_module.call("_notification", NOTIFICATION_WM_CLOSE_REQUEST)
	Check(_store.saved.size() == 1, "关窗时写一次盘")
	_module.Teardown()
	Check(_store.saved.size() == 1, "关窗后的退树不重复写盘")
	_module.queue_free()
