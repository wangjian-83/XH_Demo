class_name NullPersonalityService
extends RefCounted

# 性格库拔掉时的空实现：没有任何性格维度与分数，镜像与打分自然落空。
# 方法集与 PersonalityService 的公开口一一对齐；故意不 extends PersonalityService，
# 这样 libraries 目录整个删掉时这里照样能编译。


func AxisIds() -> Array:
	return []


func AxisDef(_axisId: int) -> Dictionary:
	return {}


func AxisName(axisId: int) -> String:
	return str(axisId)


func Scores(_npcId: int) -> Dictionary:
	return {}


func Value(_npcId: int, _axisId: int) -> float:
	return 0.0


func Snapshot(_npcId: int) -> Dictionary:
	return {}


func Clear() -> void:
	pass


func ExportState() -> Dictionary:
	return {}


func ImportState(_state: Dictionary) -> void:
	pass
