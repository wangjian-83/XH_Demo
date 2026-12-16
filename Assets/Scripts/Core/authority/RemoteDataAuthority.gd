# 远端数据实现，以后由服务器记账时用。
class_name RemoteDataAuthority
extends "res://Assets/Scripts/Core/authority/DataAuthority.gd"


# 当前是什么模式（本地还是远端）。
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_REMOTE
