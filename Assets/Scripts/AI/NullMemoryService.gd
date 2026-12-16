class_name NullMemoryService
extends RefCounted

# 记忆分支拔掉时的空实现：bias 恒 1.0（缝线乘上去等于没乘），remember 不记任何东西，
# snapshot 空——记忆分支拔掉时 AI 行为不变。方法集与 MemoryService 的公开口一一对齐。
# 故意不 extends MemoryService：模块目录整个删掉时这里照样能编译。


func Bias(_actorKey: String, _source: String) -> float:
	return 1.0


func Remember(_actorKey: String, _eventId: String, _source: String, _weight: float = 1.0) -> void:
	pass


func Snapshot(_actorKey: String) -> Dictionary:
	return {}
