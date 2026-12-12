# 安卓安装包后端 , 没有第三方凭据时由登录页走自有账号体系 .
extends "PlatformBackend.gd"


# 仅原生 Android 环境可用 .
func IsAvailable() -> bool:
	return OS.has_feature("android")


# 可用即视为原生 .
func IsNative() -> bool:
	return IsAvailable()


# 安卓包不提供第三方凭据 .
func Login() -> Dictionary:
	return {"ok": false, "error": "credentialLoginRequired"}
