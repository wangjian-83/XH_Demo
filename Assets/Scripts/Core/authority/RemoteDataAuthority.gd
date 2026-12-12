# 远端数据执行块 , 供二期服务器记账 .
class_name RemoteDataAuthority
extends "res://Assets/Scripts/Core/authority/DataAuthority.gd"


# 当前权威模式 .
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_REMOTE
