class_name NullRelationService
extends RefCounted

# 关系库拔掉时的空实现：任何取值都是 0，改值与事件空转，快照空。
# 方法集与 RelationService 的公开口一一对齐；故意不 extends RelationService，
# 这样 libraries 目录整个删掉时这里照样能编译。


func Values(_holder: String, _target: String) -> Dictionary:
	return {}


func Value(_holder: String, _target: String, _axisName: String) -> float:
	return 0.0


func Add(_holder: String, _target: String, _axisName: String, _delta: float) -> void:
	pass


func ApplyEvent(_holder: String, _target: String, _eventId: String) -> void:
	pass


func Tick(_deltaSeconds: float) -> void:
	pass


func Snapshot(_holder: String) -> Dictionary:
	return {}


func AxisNames() -> Array:
	return []


func Clear() -> void:
	pass


func ExportState() -> Dictionary:
	return {}


func ImportState(_state: Dictionary) -> void:
	pass
