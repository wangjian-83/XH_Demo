class_name MemoryService
extends RefCounted

# 记忆服务的空实现：接口已经有了，实际逻辑还没做。
# bias 固定 1.0（乘上去等于没乘），remember 只写内存表，不保存到磁盘，
# snapshot 返回调试用的快照。模块被换掉时 MemoryMgr 会用 NullMemoryService，
# 行为和现在完全一样。

# actor_key -> {source -> {event_id -> {weight, count}}}。现在只存在内存里，不存盘。
var records: Dictionary = {}


# 和其他服务一样，拿到 module.Assets() 就算初始化成功。现在没有记忆配置可读，只检查接口方法在不在。
func Setup(module: Variant) -> bool:
	records.clear()
	if module == null or not module.has_method("Assets"):
		return false
	# 取模块资源网关，没有 LoadJson 方法就初始化失败。
	var _assets: Variant = module.Assets()
	if _assets == null or not _assets.has_method("LoadJson"):
		return false
	return true


# 记忆偏置倍率：对某 actor 关于某来源的记忆偏置（>1 记得牢，<1 淡忘）。
# 现在一律返回 1.0：乘上去等于没乘，AI 行为不变。
func Bias(_actorKey: String, _source: String) -> float:
	return 1.0


# 记录一次事件：actor_key + 事件 id + 来源 + 权重。
# 现在只写内存表（同一条事件再次发生就累加权重和次数），还没做存盘，也不写存档。
func Remember(actorKey: String, eventId: String, source: String, weight: float = 1.0) -> void:
	if actorKey.is_empty() or eventId.is_empty():
		return
	if not records.has(actorKey):
		records[actorKey] = {}
	# 取该 actor 的来源表, 没有就建空表
	var _bySource: Dictionary = records[actorKey]
	if not _bySource.has(source):
		_bySource[source] = {}
	# 取该来源的事件表, 没有就建空表
	var _events: Dictionary = _bySource[source]
	# 取该事件的记录, 首次出现时新建权重和计数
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
