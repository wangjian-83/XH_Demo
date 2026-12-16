# 远端战斗实现，以后做 PVP 时用。
class_name RemoteBattleAuthority
extends "res://Assets/Scripts/Core/authority/BattleAuthority.gd"


# 当前是什么模式（本地还是远端）。
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_REMOTE
