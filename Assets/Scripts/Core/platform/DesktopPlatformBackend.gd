# 桌面与编辑器后端 , 登录直接给开发用凭据 .
extends "PlatformBackend.gd"


# 桌面环境始终可用 .
func IsAvailable() -> bool:
	return true


# 桌面不算原生平台 .
func IsNative() -> bool:
	return false


# 返回开发用登录凭据 .
func Login() -> Dictionary:
	return {"ok": true, "mock": true, "openid": "devOpenid", "nickname": "寻渊者"}
