# 池模块的空执行块 , 不建池、不缓存、拿不到节点 .
class_name NullPoolService
extends RefCounted


# 空注册 .
func RegisterFactory(_key: StringName, _factory: Callable, _prewarm: int = 0,
		_resident: int = 0, _ttl: float = 0.0, _limit: int = 0) -> void:
	pass


# 空场景注册 .
func RegisterScene(_key: StringName, _scene: PackedScene, _prewarm: int = 0,
		_resident: int = 10, _ttl: float = 300.0, _limit: int = 4096) -> void:
	pass


# 永远取不到节点 .
func Acquire(_key: StringName, _parent: Node) -> Node:
	return null


# 空归还 .
func Release(_key: StringName, _node: Node) -> void:
	pass


# 空块没有池可清 , 回收数恒为 0 .
func Sweep(_now: float = -1.0) -> int:
	return 0


# 空块没有池可清 .
func Clear() -> void:
	pass


# 空块没有池 , 给空统计 .
func Stats() -> Dictionary:
	return {}
