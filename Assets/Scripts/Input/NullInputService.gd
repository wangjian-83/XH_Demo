# 输入模块的空执行块 , 注册与注销都收下但不发事件 .
extends RefCounted


# 空注册 .
func Register(_unit: Node, _priority: int = -1) -> void:
	pass


# 空注销 .
func Unregister(_unit: Node) -> void:
	pass


# 永远未注册 .
func IsRegistered(_unit: Node) -> bool:
	return false
