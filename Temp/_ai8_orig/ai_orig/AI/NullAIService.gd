class_name NullAIService
extends RefCounted

# ai 模块没装载时的空执行块：不读树、不给建议，战斗核心回落到自己的走位/出手逻辑，
# 鸟拿到空结果后按契约退回巡飞。方法集与 AIService 的公开口一一对齐。
# 故意不 extends AIService：模块目录整个删掉时这里照样能编译。


# 调用点：暂无（跨模块承诺面：给编辑器 / 测试列出手上有哪些图）
func ListTrees() -> Array:
	return []


# 调用点：暂无（跨模块承诺面：按 id 取一份图定义）
func LoadTree(_treeId: String) -> Dictionary:
	return {}


# 调用点：暂无（跨模块承诺面：热更或换盘后清掉图缓存）
func ClearCache() -> void:
	pass


# 调用点：Battle/core/grid_battle.gd（空字典 = 这棵树没出招）
func ChooseAction(_actor: Dictionary, _context: Dictionary) -> Dictionary:
	return {}


# 调用点：暂无（跨模块承诺面：编辑器预览直接跑内存里的图）
func ChooseActionFromTree(_actor: Dictionary, _context: Dictionary, _definition: Dictionary) -> Dictionary:
	return {}


# 调用点：Adventure/bird_brain.gd、monster_brain.gd（空字典 = 执行器原地待着）
func ChooseIntent(_actor: Dictionary, _ctx: Dictionary) -> Dictionary:
	return {}


# 调用点：暂无（跨模块承诺面：编辑器预览/测试直接跑内存里的图）
func ChooseIntentFromTree(_actor: Dictionary, _ctx: Dictionary, _definition: Dictionary) -> Dictionary:
	return {}


# 调用点：Adventure/world_view.gd（世界逻辑拍；空执行块不衰减任何东西）
func TickEmotions(_deltaSeconds: float) -> void:
	pass


# 对话事件契约空实现（2026-11-16）：AI 模块没装时事件无处落地，统一返回空/不写。
# 方法集与 AIService 对齐，调用方不必按模块是否装载分支。
func DeliverEvent(_targetActor: Dictionary, _eventId: String, _source: Variant = null,
		_target: Variant = null, _expectsResponse: bool = true,
		_ttlSeconds: float = 0.0) -> bool:
	return false


# 空块没有待处理事件 .
func PendingEventId(_actor: Dictionary) -> String:
	return ""


# 空块没有事件来源 .
func PendingEventSource(_actor: Dictionary) -> String:
	return ""


# 空块不消费事件 .
func ConsumeEvent(_actor: Dictionary) -> void:
	pass


# 空块不处理过期 .
func ExpireEvents(_nowSeconds: float) -> void:
	pass


# 调用点：暂无（跨模块承诺面：世界事件 → 情绪层；source 与 AIService 缝线口对齐）
func ApplyEmotionEvent(_actor: Dictionary, _eventId: String, _source: String = "player") -> void:
	pass


# 调用点：暂无（跨模块承诺面：调试/预览读取情绪值）
func EmotionValues(_actor: Dictionary) -> Dictionary:
	return {}


# 调用点：暂无（跨模块承诺面：调试/预览读取当前情绪名）
func CurrentEmotion(_actor: Dictionary) -> String:
	return "calm"


# 调用点：Adventure/world_view.gd（对话开始判久别重逢；空执行块 0 = 不判）
func EmotionReunionDays() -> int:
	return 0
