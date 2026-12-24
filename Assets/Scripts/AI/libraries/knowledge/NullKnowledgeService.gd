class_name NullKnowledgeService
extends RefCounted

# 知识库拔掉时的空实现：谁都不掌握任何条目，占位符原样保留（对白照旧显示）。
# 方法集与 KnowledgeService 的公开口一一对齐；故意不 extends KnowledgeService，
# 这样 libraries 目录整个删掉时这里照样能编译。


func TypeIds() -> Array:
	return []


func TypeDef(_typeId: int) -> Dictionary:
	return {}


func TypeName(typeId: int) -> String:
	return str(typeId)


func ItemIdsOfType(_typeId: int) -> Array:
	return []


func ItemIds() -> Array:
	return []


func ItemDef(_itemId: int) -> Dictionary:
	return {}


func ItemLabel(itemId: int) -> String:
	return str(itemId)


func ItemText(_itemId: int) -> String:
	return ""


func ItemTypeId(_itemId: int) -> int:
	return 0


func CandidatesOf(_npcId: int, _typeId: int) -> Array:
	return []


func ItemOfType(_npcId: int, _typeId: int) -> int:
	return 0


func KnowsType(_npcId: int, _typeId: int) -> bool:
	return false


func TextOfType(_npcId: int, _typeId: int) -> String:
	return ""


func PickText(_npcId: int, _typeId: int, _scoreValues: Dictionary = {}) -> String:
	return ""


func KnownOf(_npcId: int) -> Dictionary:
	return {}


func UnknownLine() -> String:
	return ""


func Expand(_npcId: int, text: String) -> String:
	return text


func HasToken(_text: String) -> bool:
	return false


func Snapshot(_npcId: int) -> Dictionary:
	return {}


func Clear() -> void:
	pass


func ExportState() -> Dictionary:
	return {}


func ImportState(_state: Dictionary) -> void:
	pass
