# 平台后端接口 , 只放各平台真正不同的能力 .
class_name PlatformBackend
extends RefCounted

# 平台登录结束回执 .
signal LoginFinished(result: Dictionary)


# 装配后端配置 , 基类不处理 .
func Setup(_config: Dictionary) -> void:
	pass


# 当前环境能否调原生接口 .
func IsAvailable() -> bool:
	return false


# 是否真的是原生平台 .
func IsNative() -> bool:
	return false


# 平台登录 , 返回凭据壳 .
func Login() -> Dictionary:
	return {"ok": false, "error": "platformNotImplemented"}


# 短震动 .
func VibrateShort() -> void:
	pass


# 显示或隐藏侧边栏 .
func SetSidebarHidden(_hidden: bool) -> void:
	pass
