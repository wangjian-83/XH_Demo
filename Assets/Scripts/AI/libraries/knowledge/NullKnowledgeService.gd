class_name NullKnowledgeService
extends RefCounted

# 知识库拔掉时的空实现：谁都不掌握任何条目，占位符原样保留（对白照旧显示）。
# 方法集与 KnowledgeService 的公开口一一对齐；故意不 extends KnowledgeService，
# 这样 libraries 目录整个删掉时这里照样能编译。


func ItemDef(_itemId: int) -> Dictionary:
	return {}


func ItemText(_itemId: int) -> String:
	return ""


func CandidatesOf(_npcId: int, _typeId: int) -> Array:
	return []


func TextOfType(_npcId: int, _typeId: int) -> String:
	return ""


func PickText(_npcId: int, _typeId: int, _scoreValues: Dictionary = {}) -> String:
	return ""


func UnknownLine() -> String:
	return ""


func Expand(_npcId: int, text: String) -> String:
	return text


func HasToken(_text: String) -> bool:
	return false


func ExportState() -> Dictionary:
	return {}


func ImportState(_state: Dictionary) -> void:
	pass
