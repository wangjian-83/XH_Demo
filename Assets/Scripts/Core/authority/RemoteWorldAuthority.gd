# 远端世界执行块 , 供二期计算搬服务器 .
class_name RemoteWorldAuthority
extends "res://Assets/Scripts/Core/authority/WorldAuthority.gd"


# 当前权威模式 .
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_REMOTE
