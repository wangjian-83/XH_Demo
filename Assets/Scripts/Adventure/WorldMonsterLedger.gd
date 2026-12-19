extends RefCounted

# 怪物槽位账本。进图时登记全部怪物槽位，之后跟着仓库的增删挪信号保持同步。

# 怪物物件的类型字符串 .
const TYPE_MONSTER := "monster"
# 补刷找最近空格时的搜索半径,按切比雪夫环向外找 .
const RESPAWN_SEARCH_RADIUS := 8

@warning_ignore("shadowed_global_identifier")
# 世界逻辑脚本,用来算格子所属的块 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 与 NPC 共用活跃窗口半径。
const ACTIVE_WINDOW := WORLD_LOGIC.activeWindowBlocks

# 全部怪物槽位,键是怪物 id,值是槽位字典 .
var slots: Dictionary = {}

# 由世界装配时注入的窗口半径。
var activeWindowBlocks := ACTIVE_WINDOW
# 场景物件仓库,槽位增删挪都跟着它同步 .
var store = null
# 取当前天数的回调,没灌时按第 0 天算 .
var dayOf: Callable = Callable()
# 拆件回调,WorldView 灌的是拆物件函数,死亡消息接手时按它把物件从仓库拆掉 .
var despawn: Callable = Callable()
# 补刷回调,WorldView 灌的是生成物件函数,日切补回走生成入口 .
var spawn: Callable = Callable()
# 动态等级基准回调,返回 0 表示保持原等级,补刷时问它玩家上阵最高等级 .
var dynamicLevel: Callable = Callable()
# 动态等级浮动值,等级在基准上下浮动这么多 .
var dynamicSpread := 2
# 本图怪物等级下限和上限,0 表示不限制,动态结果也夹在这个区间里 .
var levelLo := 0
# 怪物等级上限,0 表示不限制 .
var levelHi := 0
# 块索引,键是块坐标,值是怪物 id 到 true 的字典 .
var byBlock: Dictionary = {}


# 灌入仓库和取天数以及拆件和补刷等回调,并把仓库里现有的怪全部登记成活槽 .
func Setup(store, dayOf: Callable = Callable(), despawnOf: Callable = Callable(),
		spawnOf: Callable = Callable(), levelOf: Callable = Callable(),
		levelSpread: int = 2, levelLo: int = 0, levelHi: int = 0,
		windowBlocks: int = ACTIVE_WINDOW) -> void:
	# 记下仓库和取天数回调,并把等级浮动和上下限夹到合理范围 .
	activeWindowBlocks = maxi(windowBlocks, 0)
	self.store = store
	self.dayOf = dayOf
	dynamicSpread = clampi(levelSpread, 0, 20)
	self.levelLo = maxi(0, levelLo)
	self.levelHi = maxi(self.levelLo, levelHi)
	# 记下拆件补刷和动态等级回调 .
	despawn = despawnOf
	spawn = spawnOf
	dynamicLevel = levelOf
	if self.store == null:
		return
	# 遍历仓库现有物件,把怪物全部登记成活槽
	for _raw in self.store.All():
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == TYPE_MONSTER:
			Register(_raw as Dictionary)
	if not self.store.ObjectAdded.is_connected(OnObjectAdded):
		self.store.ObjectAdded.connect(OnObjectAdded)
	if not self.store.ObjectRemoved.is_connected(OnObjectRemoved):
		self.store.ObjectRemoved.connect(OnObjectRemoved)
	if not self.store.ObjectMoved.is_connected(OnObjectMoved):
		self.store.ObjectMoved.connect(OnObjectMoved)


# 登记一只怪,已有同 id 的槽位就不动,重生复用槽位,绝不产生重复槽 .
func Register(obj: Dictionary) -> Dictionary:
	# 取出物件 id,空 id 不登记
	var _id := str(obj.get("id", ""))
	if _id.is_empty():
		return {}
	if slots.has(_id):
		return slots[_id]
	# 记下登记时物件所在格
	var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	# 拼出槽位基础数据,记录敌人和等级以及出生和当前格还有刷新信息
	var _slot := {
		"id": _id,
		"enemyId": str(obj.get("enemyId", "")),
		"level": maxi(1, int(obj.get("level", 1))),
		"name": str(obj.get("name", "")),
		"cell": _cell,
		"atCell": _cell,
		"respawnDays": maxi(0, int(obj.get("respawnDays", 0))),
		# 记下队伍数据和刷新间隔,补刷时按这些字段原样重造 .
		"team": (obj.get("team", {}) as Dictionary).duplicate(true),
		"teamId": str(obj.get("teamId", "")),
		"teamKind": str(obj.get("teamKind", "enemy")),
		"teamLeader": bool(obj.get("teamLeader", true)),
		# 队伍和目标覆盖字段必须进槽,补刷时只按槽位重造物件,漏带会让精英复活后退化成普通野怪 .
		"targetKind": str(obj.get("targetKind", "")),
		"targetId": str(obj.get("targetId", "")),
		"engageMode": str(obj.get("engageMode", "")),
		# 初始记为存活状态,死亡天先填负数占位 .
		"alive": true,
		"deathDay": -1,
	}
	slots[_id] = _slot
	IndexAdd(_id, WORLD_LOGIC.BlockOfCell(_cell))
	return _slot


# 仓库新加了一件怪,没有槽位的补一个活槽,以后新的刷怪入口都走这里 .
func OnObjectAdded(obj: Dictionary, _cell: Vector2i) -> void:
	if str(obj.get("type", "")) != TYPE_MONSTER:
		return
	# 新物件补登记槽位,已有槽位直接返回
	var _slot := Register(obj)
	if _slot.is_empty():
		return
	if not bool(_slot["alive"]):
		_slot["alive"] = true
		_slot["deathDay"] = -1
		# 复活后物件所在格,通常就是出生格
		var _newCell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
		_slot["atCell"] = _newCell
		# 复活直接加索引,死亡时已经无条件摘过,同块复活用移动会因起点等于终点跳过而漏挂 .
		IndexAdd(str(_slot["id"]), WORLD_LOGIC.BlockOfCell(_newCell))


# 仓库拆了一件怪,活槽翻成死槽并记下当天,世界侧拆怪只有死亡这一条路 .
func OnObjectRemoved(obj: Dictionary, _cell: Vector2i, _footprint: Array) -> void:
	if str(obj.get("type", "")) != TYPE_MONSTER:
		return
	# 取这件怪对应的槽位,没有就补登记
	var _slot := Register(obj)
	if _slot.is_empty():
		return
	if bool(_slot["alive"]):
		_slot["alive"] = false
		_slot["deathDay"] = Today()
	IndexRemove(str(_slot["id"]), WORLD_LOGIC.BlockOfCell(_slot["atCell"]))


# 怪物挪格,AI 接入后追逐会走这条,当前格跟着更新,出生格永远不动 .
func OnObjectMoved(obj: Dictionary, _oldCell: Vector2i, newCell: Vector2i) -> void:
	if str(obj.get("type", "")) != TYPE_MONSTER:
		return
	# 取出被挪动物的 id
	var _id := str(obj.get("id", ""))
	# 取出对应槽位,没有槽位就不处理
	var _slot: Dictionary = slots.get(_id, {})
	if not _slot.is_empty():
		# 记下移动前所在块
		var _oldBlock := WORLD_LOGIC.BlockOfCell(_slot["atCell"])
		_slot["atCell"] = newCell
		IndexMove(_id, _oldBlock, WORLD_LOGIC.BlockOfCell(newCell))


# 直接记死亡,第 4 步怪物死亡消息的接手入口,只翻状态记死亡天,不拆物件 .
func RecordDeath(id: String) -> bool:
	# 取出对应槽位,空槽位不算死亡
	var _slot: Dictionary = slots.get(id, {})
	if _slot.is_empty() or not bool(_slot["alive"]):
		return false
	_slot["alive"] = false
	_slot["deathDay"] = Today()
	return true


# 死亡消息接手,怪物死亡主题的处理体,WorldView 订阅后转发到这里,消息体含 id 等字段,这里记死亡天并经拆件回调从仓库拆掉物件 .
func HandleDeath(data: Dictionary) -> bool:
	# 取出死亡消息里的怪 id
	var _id := str(data.get("id", ""))
	if _id.is_empty() or not RecordDeath(_id):
		return false
	# 取死亡怪对应的槽位
	var _slot: Dictionary = slots.get(_id, {})
	# 拆件按当前所在格来,补刷可能落到最近空格,物件不一定在出生格上 .
	var _cell: Vector2i = _slot.get("atCell", _slot.get("cell", Vector2i(-1, -1)))
	if despawn.is_valid() and _cell.x >= 0:
		despawn.call(_cell)
	return true


# 取当前天数,没灌天数回调时返回 0 .
func Today() -> int:
	if dayOf.is_valid():
		return maxi(0, int(dayOf.call()))
	return 0


# 把怪物 id 加进它所在块的索引桶 .
func IndexAdd(id: String, block: Vector2i) -> void:
	# 取出目标块现有的索引桶,没有就新建
	var _bucket: Dictionary = byBlock.get(block, {})
	_bucket[id] = true
	byBlock[block] = _bucket


# 把怪物 id 从它所在块的索引桶里移除,桶空了就删掉这个桶 .
func IndexRemove(id: String, block: Vector2i) -> void:
	# 取出目标块现有的索引桶
	var _bucket: Dictionary = byBlock.get(block, {})
	if not _bucket.has(id):
		return
	_bucket.erase(id)
	if _bucket.is_empty():
		byBlock.erase(block)
	else:
		byBlock[block] = _bucket


# 块坐标变了才把怪物 id 从旧块挪到新块,同块直接跳过 .
func IndexMove(id: String, fromBlock: Vector2i, toBlock: Vector2i) -> void:
	if fromBlock == toBlock:
		return
	IndexRemove(id, fromBlock)
	IndexAdd(id, toBlock)


# 按怪物 id 取槽位,没有时返回空字典 .
func Slot(id: String) -> Dictionary:
	return slots.get(id, {})


# 返回全部槽位表 .
func Slots() -> Dictionary:
	return slots


# 返回槽位总数 .
func Total() -> int:
	return slots.size()


# 返回存活怪数量 .
func AliveCount() -> int:
	# 累加存活槽位数量
	var _count := 0
	# 逐个槽位检查存活标记
	for _id in slots:
		if bool((slots[_id] as Dictionary).get("alive", false)):
			_count += 1
	return _count


# 返回死亡怪数量 .
func DeadCount() -> int:
	return Total() - AliveCount()


# 返回怪物当前所属的块坐标,没槽位或已死亡时返回哨兵坐标 .
func BlockOf(id: String) -> Vector2i:
	# 取出对应槽位
	var _slot: Dictionary = slots.get(id, {})
	if _slot.is_empty() or not bool(_slot.get("alive", false)):
		return Vector2i(-99, -99)
	return WORLD_LOGIC.BlockOfCell(_slot["atCell"])


# 按玩家所在格取活跃窗内的存活怪 id 列表,窗口是中心块加减 1 的 3x3 区域 .
func ActiveWindowIds(centerCell: Vector2i) -> Array:
	# 先算玩家所在格属于哪个块
	var _center := WORLD_LOGIC.BlockOfCell(centerCell)
	# 收集活跃窗内的怪物 id
	var _out: Array = []
	# 纵向扫过窗口内的块偏移
	for _dy in range(-activeWindowBlocks, activeWindowBlocks + 1):
		# 横向扫过窗口内的块偏移
		for _dx in range(-activeWindowBlocks, activeWindowBlocks + 1):
			# 取出这个块里的怪物索引桶
			var _bucket: Dictionary = byBlock.get(_center + Vector2i(_dx, _dy), {})
			# 把桶里的怪物 id 全部收进来
			for _id in _bucket:
				_out.append(_id)
	_out.sort()
	return _out


# 每天扫一遍死掉的槽位，到期的整批补回，不为单个怪建 Timer。
func RespawnDue(day: int) -> int:
	if not spawn.is_valid():
		return 0
	# 记录本次补刷成功的数量
	var _spawned := 0
	# 逐个槽位检查是否到期
	for _id in slots:
		# 取出当前槽位
		var _slot: Dictionary = slots[_id]
		if bool(_slot["alive"]):
			continue
		# 取出刷新间隔天数,0 或负数表示不补刷
		var _freq := int(_slot.get("respawnDays", 0))
		if _freq <= 0 or day - int(_slot.get("deathDay", -1)) < _freq:
			continue
		if TryRespawn(_slot):
			_spawned += 1
	return _spawned


# 补回一只怪,按槽位数据重造物件,沿用同 id 和敌人以及等级和名字和频率,出生格优先 .
func TryRespawn(slot: Dictionary) -> bool:
	# 出生格,补刷优先落在这里
	var _birth: Vector2i = slot["cell"]
	# 先沿用槽位原等级
	var _level := int(slot["level"])
	if dynamicLevel.is_valid():
		# 向动态等级回调取玩家上阵最高等级
		var _base := int(dynamicLevel.call())
		if _base > 0:
			# 只受图级怪物等级区间约束,不用槽位自身等级当边界 .
			var _lo := levelLo if levelLo > 0 else 1
			# 上限没设时当作很大,方便夹取
			var _hi := levelHi if levelHi > 0 else 65535
			_level = clampi(_base + randi_range(-dynamicSpread, dynamicSpread), _lo, maxi(_lo, _hi))
			slot["level"] = _level
	# 拼出重造物件要带的数据,沿用槽位里的敌人和队伍以及 AI 等字段
	var _data := {
		"id": str(slot["id"]),
		"enemyId": str(slot["enemyId"]),
		"level": _level,
		"name": str(slot["name"]),
		"respawnDays": int(slot["respawnDays"]),
		# 带上队伍数据和成员配置,保持精英和阵营信息不丢 .
		"team": slot.get("team", {}),
		"teamId": str(slot.get("teamId", "")),
		"teamKind": str(slot.get("teamKind", "enemy")),
		"teamLeader": bool(slot.get("teamLeader", true)),
		"targetKind": str(slot.get("targetKind", "")),
		"targetId": str(slot.get("targetId", "")),
		"engageMode": str(slot.get("engageMode", "")),
	}
	# 候选落点先放出生格
	var _candidates: Array = [_birth]
	_candidates.append_array(NearestEmptyCells(_birth))
	# 从出生格开始逐个试,越靠前优先级越高
	for _rawCell in _candidates:
		# 当前要尝试的落点格
		var _cell: Vector2i = _rawCell
		if bool(spawn.call(_cell, _data)):
			return true
	return false


# 出生格被占时给出落点候选,按切比雪夫环由近到远,跳过被占格与占地格 .
func NearestEmptyCells(center: Vector2i) -> Array:
	# 收集空着的候选落点
	var _out: Array = []
	# 切比雪夫环半径由近到远逐圈找
	for _r in range(1, RESPAWN_SEARCH_RADIUS + 1):
		# 扫这一圈的纵向偏移
		for _dy in range(-_r, _r + 1):
			# 扫这一圈的横向偏移
			for _dx in range(-_r, _r + 1):
				if maxi(absi(_dx), absi(_dy)) != _r:
					continue
				# 算出当前偏移对应的格子
				var _cell := center + Vector2i(_dx, _dy)
				if store.Has(_cell) or store.HasFootprint(_cell):
					continue
				_out.append(_cell)
	return _out


# 出图时拆除,断开仓库信号并清空槽位和块索引 .
func Clear() -> void:
	if store != null:
		if store.ObjectAdded.is_connected(OnObjectAdded):
			store.ObjectAdded.disconnect(OnObjectAdded)
		if store.ObjectRemoved.is_connected(OnObjectRemoved):
			store.ObjectRemoved.disconnect(OnObjectRemoved)
		if store.ObjectMoved.is_connected(OnObjectMoved):
			store.ObjectMoved.disconnect(OnObjectMoved)
	# 清空引用和回调,避免下次进图还连着旧仓库 .
	store = null
	dayOf = Callable()
	despawn = Callable()
	spawn = Callable()
	dynamicLevel = Callable()
	slots.clear()
	byBlock.clear()
