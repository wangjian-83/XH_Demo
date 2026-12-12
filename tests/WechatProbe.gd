extends Node

const BRIDGE_SCRIPT = preload("res://Assets/Scripts/Core/platform/PlatformBridge.gd")
const WECHAT_PLATFORM = preload("res://Assets/Scripts/Core/platform/WechatPlatformBackend.gd")
const WECHAT_AD = preload("res://Assets/Scripts/Core/platform/WechatAdBackend.gd")

var passCount := 0
var fail := 0

func _ready() -> void:
	call_deferred("Run")

func Run() -> void:
	var _p: Variant = WECHAT_PLATFORM.new()
	Check(_p != null, "微信平台后端可实例化")
	Check(_p.IsAvailable() == false, "桌面环境微信不可用")
	var _a: Variant = WECHAT_AD.new()
	Check(_a != null, "微信广告后端可实例化")
	Check(_a.IsAvailable() == false, "桌面环境微信广告不可用")
	var _bridge: Variant = BRIDGE_SCRIPT.new()
	_bridge.Setup({"platform": {"backend": "wechat", "mockLogin": false}})
	Check(str(_bridge.PlatformName()) == "wechat", "平台桥切微信")
	var _r: Dictionary = await _bridge.Login()
	Check(not bool(_r.get("ok", true)), "微信登录桌面不假成功")
	print("[WECHAT] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)

func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
