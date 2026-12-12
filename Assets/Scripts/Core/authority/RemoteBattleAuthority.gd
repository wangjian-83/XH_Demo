# 远端战斗执行块 , 供三期 PVP 使用 .
class_name RemoteBattleAuthority
extends "res://Assets/Scripts/Core/authority/BattleAuthority.gd"


# 当前权威模式 .
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_REMOTE
