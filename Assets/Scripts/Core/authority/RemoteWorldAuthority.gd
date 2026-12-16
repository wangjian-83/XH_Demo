# 远端世界实现，以后世界计算搬到服务器时用。
class_name RemoteWorldAuthority
extends "res://Assets/Scripts/Core/authority/WorldAuthority.gd"


# 当前是什么模式（本地还是远端）。
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_REMOTE
