class_name NullMemoryService
extends RefCounted

# 记忆分支拔掉时的空执行块：bias 恒 1.0（缝线乘上去等于没乘）、remember 不记任何东西、
# snapshot 空——记忆分支拔掉时 AI 行为不变。方法集与 MemoryService 的公开口一一对齐。
# 故意不 extends MemoryService：模块目录整个删掉时这里照样能编译。


# 调用点：AI/ai_service.gd apply_emotion_event（恒 1.0 = 情绪冲量不偏置）
func Bias(_actorKey: String, _source: String) -> float:
	return 1.0


# 调用点：AI/ai_service.gd apply_emotion_event（空实现 = 不记任何东西、不写存档）
func Remember(_actorKey: String, _eventId: String, _source: String, _weight: float = 1.0) -> void:
	pass


# 调用点：暂无（跨模块承诺面：调试/预览读取记忆快照）
func Snapshot(_actorKey: String) -> Dictionary:
	return {}
