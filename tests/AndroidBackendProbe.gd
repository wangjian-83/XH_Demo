extends Node

const REGISTRY = preload("res://Assets/Scripts/Core/platform/PlatformBackendRegistry.gd")
const BRIDGE = preload("res://Assets/Scripts/Core/platform/PlatformBridge.gd")

var passCount := 0
var fail := 0

func _ready() -> void:
	call_deferred("Run")

func Run() -> void:
	var _backend: Variant = REGISTRY.Create("android")
	Check(_backend != null, "安卓后端可实例化")
	Check(_backend.IsNative() == false, "桌面环境安卓不算原生")
	var _r: Dictionary = await _backend.Login()
	Check(not bool(_r.get("ok", true)) and str(_r.get("error", "")) == "credentialLoginRequired", "安卓登录返回账号登录要求，不假成功")
	var _bridge: Variant = BRIDGE.new()
	_bridge.Setup({"platform": {"backend": "android", "mockLogin": false}})
	var _br: Dictionary = await _bridge.Login()
	Check(not bool(_br.get("ok", true)), "平台桥安卓不假成功")
	print("[ANDROID] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)

func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
