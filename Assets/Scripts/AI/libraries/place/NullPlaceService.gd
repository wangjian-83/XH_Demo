class_name NullPlaceService
extends RefCounted

# 地点库拔掉时的空实现：Nearest 返回空字典，Near 恒假，Exists 恒假。
# 方法集与 PlaceService 的公开口一一对齐；故意不 extends PlaceService，
# 这样 libraries 目录整个删掉时这里照样能编译。


# 空壳找不到任何地点 .
func Nearest(_kind: String, _from: Vector2i) -> Dictionary:
	return {}


# 空壳里任何地点都不近 .
func Near(_kind: String, _from: Vector2i, _dist: float) -> bool:
	return false


# 空壳里任何地点都不存在 .
func Exists(_kind: String) -> bool:
	return false


# 空壳里没有任何地点距离 .
func Distances(_from: Vector2i) -> Dictionary:
	return {}


# 空壳没有索引可清，留空实现保持方法集对齐 .
func Invalidate() -> void:
	pass
