# 通用节点池 , 常驻下限 + 空闲超时回收 .
class_name NodePoolService
extends RefCounted

# 默认常驻下限 .
const DEFAULT_RESIDENT := 10
# 默认空闲回收秒数 .
const DEFAULT_TTL := 300.0
# 默认池上限 .
const DEFAULT_LIMIT := 4096

# 池工厂表 .
var factories: Dictionary = {}
# 空闲节点表 .
var pools: Dictionary = {}
# 空闲起始时间表 .
var idleSince: Dictionary = {}
# 常驻下限表 .
var resident: Dictionary = {}
# 空闲回收秒数表 .
var ttl: Dictionary = {}
# 池上限表 .
var limits: Dictionary = {}
# 在场计数表 .
var active: Dictionary = {}


# 登记一个池工厂 .
func RegisterFactory(key: StringName, factory: Callable, prewarm: int = 0,
		resident: int = DEFAULT_RESIDENT, ttl: float = DEFAULT_TTL,
		limit: int = DEFAULT_LIMIT) -> void:
	var _first := not pools.has(key)
	factories[key] = factory
	self.resident[key] = resident
	self.ttl[key] = ttl
	limits[key] = limit
	if not _first:
		return
	pools[key] = []
	active[key] = 0
	for _i in range(prewarm):
		var _node: Node = factory.call()
		if _node != null:
			_node.set_meta("poolKey", key)
			Park(key, _node)


# 按场景登记池工厂 .
func RegisterScene(key: StringName, scene: PackedScene, prewarm: int = 0,
		resident: int = DEFAULT_RESIDENT, ttl: float = DEFAULT_TTL,
		limit: int = DEFAULT_LIMIT) -> void:
	RegisterFactory(key, func() -> Node: return scene.instantiate(), prewarm, resident, ttl, limit)


# 从池取一个节点 .
func Acquire(key: StringName, parent: Node) -> Node:
	if not factories.has(key):
		push_error("对象池未注册: " + str(key))
		return null
	var _pool: Array = pools.get(key, [])
	var _node: Node = null
	while _node == null and not _pool.is_empty():
		_node = _pool.pop_back()
	if _node == null:
		_node = (factories[key] as Callable).call()
	if _node == null:
		return null
	idleSince.erase(_node.get_instance_id())
	active[key] = int(active.get(key, 0)) + 1
	if _node.get_parent() != null:
		_node.get_parent().remove_child(_node)
	parent.add_child(_node)
	_node.set_meta("poolKey", key)
	if _node is CanvasItem:
		(_node as CanvasItem).show()
	_node.process_mode = Node.PROCESS_MODE_INHERIT
	if _node.has_method("OnPoolAcquire"):
		_node.call("OnPoolAcquire")
	return _node


# 归还一个节点 .
func Release(key: StringName, node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if not factories.has(key):
		node.set_meta("poolKey", key)
		node.queue_free()
		active[key] = maxi(int(active.get(key, 0)) - 1, 0)
		return
	if node.has_method("OnPoolRelease"):
		node.call("OnPoolRelease")
	active[key] = maxi(int(active.get(key, 0)) - 1, 0)
	Park(key, node)
	var _limit := int(limits.get(key, DEFAULT_LIMIT))
	var _pool: Array = pools.get(key, [])
	if _limit > 0 and _pool.size() > _limit:
		Trim(key, _pool.size() - _limit)


# 定时清扫：先保证常驻 - 在场个空闲节点 , 其余空闲超过 ttl 秒的直接销毁 .
func Sweep(now: float = -1.0) -> int:
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	var _freed := 0
	for _key in pools.keys():
		var _pool: Array = pools[_key]
		var _keep := maxi(int(resident.get(_key, DEFAULT_RESIDENT)) - int(active.get(_key, 0)), 0)
		var _ttl := float(ttl.get(_key, DEFAULT_TTL))
		var _i := 0
		while _i < _pool.size() and _pool.size() > _keep:
			var _raw: Variant = _pool[_i]
			if not (_raw is Node) or not is_instance_valid(_raw):
				_pool.remove_at(_i)
				continue
			var _node := _raw as Node
			var _started := float(idleSince.get(_node.get_instance_id(), now))
			if now - _started < _ttl:
				_i += 1
				continue
			idleSince.erase(_node.get_instance_id())
			_pool.remove_at(_i)
			_node.queue_free()
			_freed += 1
	return _freed


# 清空全部池 .
func Clear() -> void:
	for _key in pools.keys():
		for _node in pools[_key]:
			if is_instance_valid(_node):
				_node.queue_free()
		pools[_key].clear()
	pools.clear()
	factories.clear()
	idleSince.clear()
	resident.clear()
	ttl.clear()
	limits.clear()
	active.clear()


# 取池统计 .
func Stats() -> Dictionary:
	var _result := {}
	for _key in pools.keys():
		_result[str(_key)] = {
			"idle": (pools[_key] as Array).size(),
			"active": int(active.get(_key, 0)),
			"resident": int(resident.get(_key, DEFAULT_RESIDENT)),
		}
	return _result


# 把节点收进空闲池 .
func Park(key: StringName, node: Node) -> void:
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	if node is CanvasItem:
		(node as CanvasItem).hide()
	node.process_mode = Node.PROCESS_MODE_DISABLED
	idleSince[node.get_instance_id()] = Time.get_unix_time_from_system()
	var _pool: Array = pools.get(key)
	if _pool == null:
		_pool = []
		pools[key] = _pool
	_pool.append(node)
	# 池节点必须有宿主 , 挂到 Kernel 下 , 避免被场景切换释放 .
	var _tree := Engine.get_main_loop() as SceneTree
	if _tree == null:
		return
	var _kernel: Node = _tree.root.get_node_or_null("Kernel")
	if _kernel != null and node.get_parent() == null:
		_kernel.add_child(node)


# 按上限裁掉空闲节点 .
func Trim(key: StringName, count: int) -> void:
	var _pool: Array = pools.get(key, [])
	var _removed := 0
	while _removed < count and not _pool.is_empty():
		var _node: Variant = _pool.pop_front()
		if _node is Node and is_instance_valid(_node):
			idleSince.erase((_node as Node).get_instance_id())
			(_node as Node).queue_free()
		_removed += 1
