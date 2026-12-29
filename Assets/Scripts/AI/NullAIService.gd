class_name NullAIService
extends RefCounted

# ai 模块没装载时的空实现：不读行为树，不给建议，战斗退回自己的走位和出手逻辑，鸟拿到空结果就回去巡飞。方法和 AIService 的公开方法一一对应。
# 故意不 extends AIService：整个模块目录删掉时这里照样能编译。


func ListTrees() -> Array:
	return []


func LoadTree(_treeId: String) -> Dictionary:
	return {}


func BattleFallbackAi() -> String:
	return ""


func ClearCache() -> void:
	pass


func ChooseAction(_actor: Dictionary, _context: Dictionary) -> Dictionary:
	return {}


func ChooseActionFromTree(_actor: Dictionary, _context: Dictionary, _definition: Dictionary) -> Dictionary:
	return {}


func ChooseIntent(_actor: Dictionary, _ctx: Dictionary) -> Dictionary:
	return {}


func ChooseIntentFromTree(_actor: Dictionary, _ctx: Dictionary, _definition: Dictionary) -> Dictionary:
	return {}


func TickEmotions(_deltaSeconds: float) -> void:
	pass


# 对话事件的空实现。AI 模块没装时事件没人处理，统一返回空或 false。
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


func ApplyEmotionEvent(_actor: Dictionary, _eventId: String, _sourceRole: String = "") -> void:
	pass


func EmotionValues(_actor: Dictionary) -> Dictionary:
	return {}


func PersonalityValues(_actor: Dictionary) -> Dictionary:
	return {}


func CurrentEmotion(_actor: Dictionary) -> String:
	return "calm"


func EmotionReunionDays() -> int:
	return 0
