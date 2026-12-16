# 本地世界执行块 , 状态与事件由本机运算 .
class_name LocalWorldAuthority
extends "res://Assets/Scripts/Core/authority/WorldAuthority.gd"


# 当前是什么模式（本地还是远端）。
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_LOCAL
