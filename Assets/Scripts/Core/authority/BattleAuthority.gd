# 战斗权威插座 , 视图只认开始、取状态与结束信号 .
class_name BattleAuthority
extends RefCounted

# 权威协议常量 .
const PROTOCOL := preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")

# 战斗结束回执 .
signal Finished(result: Dictionary)

# 战斗状态 .
var state: Dictionary = {}


# 开始一场战斗 , 基类不做实现 .
func Start(_request: Dictionary) -> Dictionary:
	return {"ok": false, "error": "notImplemented"}


# 取当前战斗状态 .
func GetState() -> Dictionary:
	return state


# 当前权威模式 .
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_LOCAL
