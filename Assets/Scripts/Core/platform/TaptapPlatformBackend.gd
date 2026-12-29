# TapTap 平台后端 , 当前为占位骨架 , 待接入对应 SDK 时替换 .
extends "PlatformBackend.gd"


# 占位实现 , 未接入 TapTap SDK 前不可用 .
func IsAvailable() -> bool:
	return false


# 占位实现 , 非原生平台 .
func IsNative() -> bool:
	return false


# 占位实现 , 待接入 TapTap SDK 登录时替换 .
func Login() -> Dictionary:
	return {"ok": false, "error": "platformNotImplemented"}
