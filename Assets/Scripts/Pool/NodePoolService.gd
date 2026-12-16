# 通用节点池 , 常驻下限 + 空闲超时回收 .
class_name NodePoolService
extends RefCounted

# 默认常驻下限 .
const DEFAULT_RESIDENT := 10
# 默认空闲回收秒数 .
const DEFAULT_TTL := 300.0
# 默认池上限 .
const DEFAULT_LIMIT := 4096
# 空闲标记：停放中的 token 原地留在原父层，只隐藏不搬树；层序枚举按这个 meta 跳过 .
const POOL_IDLE_META := &"poolIdle"
# 原地停放开关（默认开）。关掉退回旧行为（每次归还搬去 Kernel），只用于 A/B 对照与应急回滚 .
static var InPlacePark := true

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
	# 是否首次登记该池 .
	var _first := not pools.has(key)
	factories[key] = factory
	self.resident[key] = resident
	self.ttl[key] = ttl
	limits[key] = limit
	if not _first:
		return
	pools[key] = []
	active[key] = 0
	# 预热指定数量节点 .
	for _i in range(prewarm):
		# 新建节点 .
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
	# 该池空闲列表 .
	var _pool: Array = pools.get(key, [])
	# 取出的节点 .
	var _node: Node = null
	while _node == null and not _pool.is_empty():
		_node = _pool.pop_back()
	if _node == null:
		_node = (factories[key] as Callable).call()
	if _node == null:
		return null
	idleSince.erase(_node.get_instance_id())
	active[key] = int(active.get(key, 0)) + 1
	# 停放时原地隐藏，不搬树；取用时若已在目标父层就直接复用，只有父层不同才搬一次 .
	# 换图/跨层复用才会走到搬树分支，正常镜头移动不再产生 EXIT/ENTER_TREE 风暴。
	if _node.get_parent() != parent:
		if _node.get_parent() != null:
			_node.get_parent().remove_child(_node)
		if parent != null:
			parent.add_child(_node)
	# 清除空闲标记 , 恢复显示和节点处理 .
	if _node.has_meta(POOL_IDLE_META):
		_node.remove_meta(POOL_IDLE_META)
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
	# 未知池的节点直接释放 .
	if not factories.has(key):
		node.set_meta("poolKey", key)
		node.queue_free()
		active[key] = maxi(int(active.get(key, 0)) - 1, 0)
		return
	# 正常归还 : 执行回收回调并放入空闲池 .
	if node.has_method("OnPoolRelease"):
		node.call("OnPoolRelease")
	active[key] = maxi(int(active.get(key, 0)) - 1, 0)
	Park(key, node)
	# 池上限 .
	var _limit := int(limits.get(key, DEFAULT_LIMIT))
	# 该池空闲列表 .
	var _pool: Array = pools.get(key, [])
	if _limit > 0 and _pool.size() > _limit:
		Trim(key, _pool.size() - _limit)


# 定时清扫：先保证常驻 - 在场个空闲节点 , 其余空闲超过 ttl 秒的直接销毁 .
func Sweep(now: float = -1.0) -> int:
	if now < 0.0:
		now = Time.get_unix_time_from_system()
	# 已释放节点数 .
	var _freed := 0
	# 遍历全部池 .
	for _key in pools.keys():
		# 当前池空闲列表 .
		var _pool: Array = pools[_key]
		# 需保留的常驻数 .
		var _keep := maxi(int(resident.get(_key, DEFAULT_RESIDENT)) - int(active.get(_key, 0)), 0)
		# 空闲回收秒数 .
		var _ttl := float(ttl.get(_key, DEFAULT_TTL))
		# 当前扫描下标 .
		var _i := 0
		while _i < _pool.size() and _pool.size() > _keep:
			# 列表原始项 .
			var _raw: Variant = _pool[_i]
			if not (_raw is Node) or not is_instance_valid(_raw):
				_pool.remove_at(_i)
				continue
			# 有效节点 .
			var _node := _raw as Node
			# 空闲起始时间 .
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
	# 遍历全部池 .
	for _key in pools.keys():
		# 释放池内节点 .
		for _node in pools[_key]:
			if is_instance_valid(_node):
				_node.queue_free()
		pools[_key].clear()
	# 清空所有登记表 .
	pools.clear()
	factories.clear()
	idleSince.clear()
	resident.clear()
	ttl.clear()
	limits.clear()
	active.clear()


# 取池统计 .
func Stats() -> Dictionary:
	# 统计结果 .
	var _result := {}
	# 遍历全部池 .
	for _key in pools.keys():
		_result[str(_key)] = {
			"idle": (pools[_key] as Array).size(),
			"active": int(active.get(_key, 0)),
			"resident": int(resident.get(_key, DEFAULT_RESIDENT)),
		}
	return _result


# 把节点收进空闲池 .
# 关键：停放 = 原地隐藏 + 打 idle 标记，不搬树。旧实现每次归还都 remove_child 再挂到 Kernel，
# 镜头每移一格收挂一批 token 时会产生每秒数千次 EXIT/ENTER_TREE（卡帧记录里表现为绘制后 100ms+ 停顿）。
# 只有"新建但还没挂过任何父层"的池预热节点，才需要一个兜底宿主（挂 Kernel 下防被场景释放）。
func Park(key: StringName, node: Node) -> void:
	if node is CanvasItem:
		(node as CanvasItem).hide()
	node.process_mode = Node.PROCESS_MODE_DISABLED
	node.set_meta(POOL_IDLE_META, true)
	idleSince[node.get_instance_id()] = Time.get_unix_time_from_system()
	# 该池空闲列表 .
	var _pool: Array = pools.get(key)
	if _pool == null:
		_pool = []
		pools[key] = _pool
	_pool.append(node)
	# 旧行为（InPlacePark 关闭时）：搬去 Kernel 防场景释放；代价是逐帧搬树造成卡帧 .
	if not InPlacePark:
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		# 主场景树 .
		var _tree := Engine.get_main_loop() as SceneTree
		if _tree == null:
			return
		# 底座节点 .
		var _kernel: Node = _tree.root.get_node_or_null("Kernel")
		if _kernel != null:
			_kernel.add_child(node)
		return
	if node.get_parent() != null:
		return
	# 主场景树 .
	var _tree2 := Engine.get_main_loop() as SceneTree
	if _tree2 == null:
		return
	# 底座节点 .
	var _kernel2: Node = _tree2.root.get_node_or_null("Kernel")
	if _kernel2 != null:
		_kernel2.add_child(node)


# 把全部停放节点搬进指定宿主,换世界/拆层时用：token 留在旧场景里会随场景释放，
# 但只在这一低频时机搬一次树，不参与逐帧收挂 .
func ReparentIdle(host: Node) -> void:
	if host == null or not is_instance_valid(host):
		return
	# 遍历全部池 .
	for _key in pools.keys():
		# 遍历池内节点 .
		for _raw in pools[_key]:
			if not (_raw is Node) or not is_instance_valid(_raw):
				continue
			# 有效节点 .
			var _node := _raw as Node
			if _node.get_parent() == host:
				continue
			if _node.get_parent() != null:
				_node.get_parent().remove_child(_node)
			host.add_child(_node)


# 按上限裁掉空闲节点 .
func Trim(key: StringName, count: int) -> void:
	# 该池空闲列表 .
	var _pool: Array = pools.get(key, [])
	# 已裁掉数量 .
	var _removed := 0
	while _removed < count and not _pool.is_empty():
		# 弹出的节点 .
		var _node: Variant = _pool.pop_front()
		if _node is Node and is_instance_valid(_node):
			idleSince.erase((_node as Node).get_instance_id())
			(_node as Node).queue_free()
		_removed += 1


# 层枚举兜底用：一个节点是不是池停放中的（原地隐藏，不该参与层序/扫描） .
static func IsIdle(node: Node) -> bool:
	return node != null and node.has_meta(POOL_IDLE_META)
