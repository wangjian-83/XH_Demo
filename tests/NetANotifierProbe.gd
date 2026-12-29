extends Node

## B2 网络提示探针：真 EventBus + FakeKernel，验证 NETWORK_STATE/NETWORK_ERROR → UI_TOAST
## 的文案，kind，状态去重与跳过口径。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NetANotifierProbe.tscn

const NETWORK_NOTIFIER_SCRIPT = preload("res://Assets/Scripts/Net/NetworkNotifier.gd")

var passCount := 0
var fail := 0


class FakeKernel extends Node:
	var Events: EventBus
	var Social: Variant = null
	var Account: Variant = null
	var Scene: Variant = null


class ToastSink extends RefCounted:
	var toasts: Array = []

	func OnToast(payload: Variant) -> void:
		toasts.append(payload)


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestStateFlow()
	TestErrorSkip()
	TestTerminalNotices()
	print("[NETA_NOTIFIER] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func TestTerminalNotices() -> void:
	var _scene: Dictionary = Make()
	var _bus: EventBus = _scene["Events"]
	var _toasts: Array = _scene["toasts"]
	for _pair in [
		["accountBanned", "封禁"],
		["accountDeleted", "注销"],
		["minorRestricted", "防沉迷"],
		["realnameRequired", "实名"],
		["replaced", "其他设备"],
	]:
		_toasts.clear()
		_bus.Dispatch(Topics.CHAT_SYSTEM_NOTICE, {"type": "system.kicked", "reason": _pair[0]})
		var _msg := str((_toasts[0] as Dictionary).get("text", "")) if not _toasts.is_empty() else ""
		Check(_msg.contains(_pair[1]), "notice %s 包含 %s" % [_pair[0], _pair[1]])
	FreeScene(_scene)


func TestStateFlow() -> void:
	var _scene: Dictionary = Make()
	var _bus: EventBus = _scene["Events"]
	var _toasts: Array = _scene["toasts"]
	_bus.Dispatch(Topics.NETWORK_STATE, {"state": "offline"})
	Check(_toasts.size() == 1, "offline 发一条提示")
	var _first: Dictionary = _toasts[0] if _toasts.size() > 0 and _toasts[0] is Dictionary else {}
	Check(str(_first.get("text", "")) == "网络断开，正在重连", "offline 文案")
	Check(str(_first.get("kind", "")) == "warn", "offline kind=warn")
	_bus.Dispatch(Topics.NETWORK_STATE, {"state": "offline"})
	Check(_toasts.size() == 1, "重复 offline 去重")
	_bus.Dispatch(Topics.NETWORK_STATE, {"state": "online"})
	Check(_toasts.size() == 2, "online 发一条提示")
	var _second: Dictionary = _toasts[1] if _toasts.size() > 1 and _toasts[1] is Dictionary else {}
	Check(str(_second.get("text", "")) == "网络已恢复", "online 文案")
	Check(str(_second.get("kind", "")) == "info", "online kind=info")
	_bus.Dispatch(Topics.NETWORK_STATE, {"state": "authed"})
	Check(_toasts.size() == 2, "authed 静默")
	_bus.Dispatch(Topics.NETWORK_STATE, {"state": "offline"})
	Check(_toasts.size() == 3, "再掉线发一条")
	_bus.Dispatch(Topics.NETWORK_STATE, {"state": "authed"})
	Check(_toasts.size() == 4, "掉线后直接回 authed 也提示恢复")
	var _rec: Dictionary = _toasts[3] if _toasts.size() > 3 and _toasts[3] is Dictionary else {}
	Check(str(_rec.get("text", "")) == "网络已恢复", "回 authed 恢复文案")
	FreeScene(_scene)


func TestErrorSkip() -> void:
	var _scene: Dictionary = Make()
	var _bus: EventBus = _scene["Events"]
	var _toasts: Array = _scene["toasts"]
	_bus.Dispatch(Topics.NETWORK_ERROR, {"op": "get_save", "error": "timeout", "code": 0})
	Check(_toasts.size() == 1, "timeout 发一条提示")
	var _toast: Dictionary = _toasts[0] if _toasts.size() > 0 and _toasts[0] is Dictionary else {}
	Check(str(_toast.get("text", "")) == "网络异常，正在重试", "timeout 统一文案")
	Check(str(_toast.get("kind", "")) == "warn", "timeout kind=warn")
	Check(str(_toast.get("text", "")).find("timeout") < 0, "文案不暴露原始错误码")
	_bus.Dispatch(Topics.NETWORK_ERROR, {"op": "put_save", "error": "tooLarge", "code": 413})
	Check(_toasts.size() == 1, "too_large 跳过")
	_bus.Dispatch(Topics.NETWORK_ERROR, {"op": "get_save", "error": "noSave", "code": 404})
	Check(_toasts.size() == 1, "no_save 跳过")
	_bus.Dispatch(Topics.NETWORK_ERROR, {"op": "put_save", "error": "revConflict", "code": 409})
	Check(_toasts.size() == 1, "rev_conflict 跳过")
	_bus.Dispatch(Topics.NETWORK_ERROR, {"op": "put_save", "error": "invalidToken", "code": 401})
	Check(_toasts.size() == 1, "invalid_token 跳过(存档侧管)")
	_bus.Dispatch(Topics.NETWORK_ERROR, {"op": "put_save", "error": "notAuthed", "code": 0})
	Check(_toasts.size() == 1, "not_authed 跳过")
	FreeScene(_scene)


func Make() -> Dictionary:
	var _kernel := FakeKernel.new()
	_kernel.name = "FakeKernel"
	var _events := EventBus.new()
	_events.name = "Events"
	_kernel.Events = _events
	_kernel.add_child(_events)
	add_child(_kernel)
	var _sink := ToastSink.new()
	_events.Subscribe(Topics.UI_TOAST, _sink.OnToast)
	var _notifier := NETWORK_NOTIFIER_SCRIPT.new()
	_notifier.name = "NetworkNotifier"
	_kernel.add_child(_notifier)
	_notifier.Setup(_kernel)
	return {"kernel": _kernel, "Events": _events, "notifier": _notifier, "toasts": _sink.toasts, "sink": _sink}


func FreeScene(scene: Dictionary) -> void:
	var _kernel: Node = scene["kernel"]
	remove_child(_kernel)
	_kernel.queue_free()


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
