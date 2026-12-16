# 抖音平台后端 , 把网页后端包一层 .
extends "PlatformBackend.gd"

# 被包装的网页后端 .
var web: RefCounted = null


# 创建并初始化网页后端。
func Setup(config: Dictionary) -> void:
	# Web 平台后端脚本 .
	var _script := load("res://Assets/Scripts/Core/platform/WebPlatformBackend.gd")
	if _script != null:
		web = _script.new()
		if web.has_method("Setup"):
			web.call("Setup", config)


# 网页后端可用即视为可用 .
func IsAvailable() -> bool:
	if web == null:
		return false
	return bool(web.call("IsAvailable"))


# 可用即视为原生 .
func IsNative() -> bool:
	return IsAvailable()


# 走网页后端登录 .
func Login() -> Dictionary:
	if web == null:
		return {"ok": false, "error": "ttUnavailable"}
	# Web 登录结果 .
	var _result: Variant = await web.call("Login")
	return _result if _result is Dictionary else {"ok": false, "error": "ttUnavailable"}


# 短震动 .
func VibrateShort() -> void:
	if web != null and web.has_method("VibrateShort"):
		web.call("VibrateShort")


# 显示或隐藏侧边栏 .
func SetSidebarHidden(hidden: bool) -> void:
	if web != null and web.has_method("SetSidebarHidden"):
		web.call("SetSidebarHidden", hidden)
