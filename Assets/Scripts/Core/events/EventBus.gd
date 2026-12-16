# 全局事件总线 , 模块之间只经 topic 与 payload 通信 .
class_name EventBus
extends Node

# 每次派发后都会广播，想旁听的模块可以订阅。
signal Dispatched(topic: StringName, payload: Variant)

# 卡帧记录器，由 Kernel 创建。
var Perf: Variant = null

# 订阅表 , 键为 topic .
var subscriptions: Dictionary = {}
# 下一个订阅句柄 .
var nextHandle := 1


# 订阅一个 topic , 返回句柄 .
func Subscribe(topic: StringName, callback: Callable, priority: int = 0, once: bool = false, owner: Object = null) -> int:
	if not callback.is_valid():
		push_error("EventBus.Subscribe 收到无效 Callable: " + str(topic))
		return -1
	# 新分配的订阅句柄 .
	var _handle := nextHandle
	nextHandle += 1
	# 首次订阅该事件时创建订阅列表 .
	if not subscriptions.has(topic):
		subscriptions[topic] = []
	# 记录订阅句柄，回调，优先级和是否只触发一次 .
	subscriptions[topic].append({
		"handle": _handle,
		"callback": callback,
		"priority": priority,
		"once": once,
		"owner": owner,
	})
	# 按优先级从高到低排序 , 同优先级保持原顺序 .
	subscriptions[topic].sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["priority"]) > int(b["priority"])
	)
	return _handle


# 按句柄退订 .
func Unsubscribe(topic: StringName, handle: int) -> void:
	if not subscriptions.has(topic):
		return
	# 该 topic 的订阅条目 .
	var _entries: Array = subscriptions[topic]
	# 倒序遍历条目 .
	for _i in range(_entries.size() - 1, -1, -1):
		if int(_entries[_i]["handle"]) == handle:
			_entries.remove_at(_i)
	if _entries.is_empty():
		subscriptions.erase(topic)


# 退订某个对象名下的全部订阅 .
func UnsubscribeOwner(owner: Object) -> void:
	# 遍历所有 topic .
	for _topic in subscriptions.keys():
		# 当前 topic 的条目列表 .
		var _entries: Array = subscriptions[_topic]
		# 倒序遍历条目 .
		for _i in range(_entries.size() - 1, -1, -1):
			# 条目里存的 owner .
			var _stored: Variant = _entries[_i].get("owner")
			if _stored != null and not is_instance_valid(_stored):
				_entries.remove_at(_i)
				continue
			if _stored == owner:
				_entries.remove_at(_i)
		if _entries.is_empty():
			subscriptions.erase(_topic)


# 立即派发一条事件 .
func Dispatch(topic: StringName, payload: Variant = null) -> void:
	if not subscriptions.has(topic):
		Dispatched.emit(topic, payload)
		return
	# 本次派发的条目副本 .
	var _entries: Array = subscriptions[topic].duplicate()
	# 需要清理的失效条目 .
	var _stale: Array = []
	# 逐个派发订阅 .
	for _entry in _entries:
		# 已释放的 owner 只能按 Variant 读 , 只信 is_instance_valid .
		var _owner: Variant = _entry.get("owner")
		if _owner != null and not is_instance_valid(_owner):
			_stale.append(int(_entry["handle"]))
			continue
		# 订阅回调 .
		var _callback: Callable = _entry["callback"]
		if _callback.is_valid():
			if Perf != null:
				# 回调计时起点 .
				var _started := Time.get_ticks_usec()
				_callback.call(payload)
				Perf.NoteCallback(String(topic), _callback, Time.get_ticks_usec() - _started)
			else:
				_callback.call(payload)
		if bool(_entry["once"]):
			_stale.append(int(_entry["handle"]))
	# 清理失效订阅 .
	for _handle in _stale:
		Unsubscribe(topic, _handle)
	Dispatched.emit(topic, payload)


# 延后一帧派发一条事件 .
func DispatchDeferred(topic: StringName, payload: Variant = null) -> void:
	call_deferred("DispatchDeferredNow", topic, payload)


# 延后派发的实际执行体 .
func DispatchDeferredNow(topic: StringName, payload: Variant) -> void:
	Dispatch(topic, payload)


# 某个 topic 当前的订阅数 .
func SubscriptionCount(topic: StringName) -> int:
	return int(subscriptions.get(topic, []).size())


# 清空全部订阅 .
func Clear() -> void:
	subscriptions.clear()
