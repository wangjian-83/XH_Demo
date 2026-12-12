class_name MemoryService
extends RefCounted

# 记忆分支真实现（当前是空壳）：接口已定，行为全是占位——
# bias 恒 1.0（情绪缝线乘上去等于没乘）、remember 只进内存表（预留将来落盘，
# 不写任何存档）、snapshot 给调试快照。拔掉时由 MemoryMgr 换上 NullMemoryService，
# AI 与整体项目行为完全不变。

# actor_key -> {source -> {event_id -> {weight, count}}}（内存表；暂不落盘）
var records: Dictionary = {}


# 与其他服务同款：module.Assets() 可用即成；现在没有记忆配置可读，只校验契约。
func Setup(module: Variant) -> bool:
	records.clear()
	if module == null or not module.has_method("Assets"):
		return false
	var _assets: Variant = module.Assets()
	if _assets == null or not _assets.has_method("LoadJson"):
		return false
	return true


# 记忆偏置倍率：对某 actor 关于某来源的记忆偏置（>1 记得牢、<1 淡忘）。
# 空壳期一律 1.0：缝线乘上去等于没乘，AI 行为不变。
func Bias(_actorKey: String, _source: String) -> float:
	return 1.0


# 记录一次事件：actor_key + 事件 id + 来源 + 权重。
# 空壳期只进内存表（同事件重复发生累加权重与次数），预留将来落盘；不写任何存档。
func Remember(actorKey: String, eventId: String, source: String, weight: float = 1.0) -> void:
	if actorKey.is_empty() or eventId.is_empty():
		return
	if not records.has(actorKey):
		records[actorKey] = {}
	var _bySource: Dictionary = records[actorKey]
	if not _bySource.has(source):
		_bySource[source] = {}
	var _events: Dictionary = _bySource[source]
	var _entry: Dictionary = _events.get(eventId, {})
	if _entry.is_empty():
		_entry = {"weight": 0.0, "count": 0}
	_entry["weight"] = float(_entry.get("weight", 0.0)) + weight
	_entry["count"] = int(_entry.get("count", 0)) + 1
	_events[eventId] = _entry


# 调试快照：某 actor 的全部记忆记录（深拷贝）；没有记录给空字典。
func Snapshot(actorKey: String) -> Dictionary:
	if actorKey.is_empty() or not records.has(actorKey):
		return {}
	return (records[actorKey] as Dictionary).duplicate(true)
