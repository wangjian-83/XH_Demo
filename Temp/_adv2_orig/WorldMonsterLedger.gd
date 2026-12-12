extends RefCounted

## 怪物槽位账本（刷怪系统定案 2026-11-13 第 3/5 步）：进图登记全量怪物槽位，
## 之后挂物件仓库的增删挪信号同步；死亡只翻状态不换出生格，补刷回出生格不产生重复槽位。
## 槽位 = {id, enemy_id, level, name, cell(出生格), at_cell(当前所在格),
## respawn_days(有效频率), alive, death_day}。
## 账本归世界实例：world_view 装载时建、退树时 clear()；出图清空、再进图全部重刷。
## 只做数据，不碰 Node / 贴图；天数与补刷入口由 world_view 灌 Callable（时钟天数 / spawn_object）。

const TYPE_MONSTER := "monster"
## 补刷找最近空格的搜索半径（切比雪夫环）；半径内全满 = 顺延，不无限扫大图。
const RESPAWN_SEARCH_RADIUS := 8
## 活跃窗半径（块）：1 = 以玩家所在块为中心的 3×3。块尺寸/换算在 WorldLogic（与物件流式件共用）。
const ACTIVE_WINDOW := 1

@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

var slots: Dictionary = {}
var store = null
var dayOf: Callable = Callable()
## 拆件 Callable（world_view 灌 despawn_object）：死亡消息接手时按它把物件从仓库拆掉。
var despawn: Callable = Callable()
## 补刷 Callable（world_view 灌 spawn_object(&"monster", ...)）：日切补回走生成入口。
var spawn: Callable = Callable()
## 动态等级基准（0 = 保持原等级）：补刷时问它玩家上阵最高等级。
var dynamicLevel: Callable = Callable()
## 动态等级浮动值：等级 = 基准 ± 该值。
var dynamicSpread := 2
## 本图怪物等级上下限（0 = 不限制）：动态结果同样夹在这里。
var levelLo := 0
var levelHi := 0
## 块索引：块坐标 -> {怪物 id: true}；只含存活怪。
var byBlock: Dictionary = {}


## 灌仓库 + 取天数/拆件/补刷三个 Callable，并把仓库里现有的怪全部登记成活槽。
## 必须在 world_view.ConnectObjectStore() 之后调：之前的增删不走信号，这里全量扫一遍兜住。
func Setup(store, dayOf: Callable = Callable(), despawnOf: Callable = Callable(),
		spawnOf: Callable = Callable(), levelOf: Callable = Callable(),
		levelSpread: int = 2, levelLo: int = 0, levelHi: int = 0) -> void:
	store = store
	dayOf = dayOf
	dynamicSpread = clampi(levelSpread, 0, 20)
	levelLo = maxi(0, levelLo)
	levelHi = maxi(levelLo, levelHi)
	despawn = despawnOf
	spawn = spawnOf
	dynamicLevel = levelOf
	if store == null:
		return
	for _raw in store.all():
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == TYPE_MONSTER:
			Register(_raw as Dictionary)
	if not store.ObjectAdded.is_connected(OnObjectAdded):
		store.ObjectAdded.connect(OnObjectAdded)
	if not store.ObjectRemoved.is_connected(OnObjectRemoved):
		store.ObjectRemoved.connect(OnObjectRemoved)
	if not store.ObjectMoved.is_connected(OnObjectMoved):
		store.ObjectMoved.connect(OnObjectMoved)


## 登记一只怪：已有同 id 槽位就不动（重生复用槽位，绝不产生重复槽）；
## 出生格以登记那一刻为准定死；at_cell 跟着物件实际位置走。
func Register(obj: Dictionary) -> Dictionary:
	var _id := str(obj.get("id", ""))
	if _id.is_empty():
		return {}
	if slots.has(_id):
		return slots[_id]
	var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	var _slot := {
		"id": _id,
		"enemyId": str(obj.get("enemyId", "")),
		"level": maxi(1, int(obj.get("level", 1))),
		"name": str(obj.get("name", "")),
		"cell": _cell,
		"atCell": _cell,
		"respawnDays": maxi(0, int(obj.get("respawnDays", 0))),
		"team": (obj.get("team", {}) as Dictionary).duplicate(true),
		"teamId": str(obj.get("teamId", "")),
		"teamKind": str(obj.get("teamKind", "enemy")),
		"teamLeader": bool(obj.get("teamLeader", true)),
		# 精英/目标覆盖字段必须进槽：补刷时只按槽位重造物件，
		# 漏带 world_ai 会让精英复活后退化成普通野怪。
		"worldAi": str(obj.get("worldAi", "")),
		"targetKind": str(obj.get("targetKind", "")),
		"targetId": str(obj.get("targetId", "")),
		"engageMode": str(obj.get("engageMode", "")),
		"alive": true,
		"deathDay": -1,
	}
	slots[_id] = _slot
	IndexAdd(_id, WORLD_LOGIC.BlockOfCell(_cell))
	return _slot


## 仓库加了一件怪：没槽的补活槽（未来的刷怪入口）；死槽复活 = 补刷回场，
## 翻回存活、清死亡天，并把当前格更新为实际落点（可能是出生格旁的最近空格）。
func OnObjectAdded(obj: Dictionary, _cell: Vector2i) -> void:
	if str(obj.get("type", "")) != TYPE_MONSTER:
		return
	var _slot := Register(obj)
	if _slot.is_empty():
		return
	if not bool(_slot["alive"]):
		_slot["alive"] = true
		_slot["deathDay"] = -1
		var _newCell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
		_slot["atCell"] = _newCell
		# 复活直接加索引：死亡时已无条件摘过，同块复活用 move 会因 from==to 跳过而漏挂。
		IndexAdd(str(_slot["id"]), WORLD_LOGIC.BlockOfCell(_newCell))


## 仓库拆了一件怪：活槽翻死槽、记当天（世界侧拆怪只有死亡这一条路）。
## 索引摘除无条件执行：死亡消息路径下槽已先翻死（handle_death 先记账后拆件），
## 信号回来时不能因为"已是死槽"就跳过摘索引，否则索引里留鬼影。
## 没登记过的怪被拆（理论不可达）也补一条死槽，守住"总量只减不增"的口径。
func OnObjectRemoved(obj: Dictionary, _cell: Vector2i, _footprint: Array) -> void:
	if str(obj.get("type", "")) != TYPE_MONSTER:
		return
	var _slot := Register(obj)
	if _slot.is_empty():
		return
	if bool(_slot["alive"]):
		_slot["alive"] = false
		_slot["deathDay"] = Today()
	IndexRemove(str(_slot["id"]), WORLD_LOGIC.BlockOfCell(_slot["atCell"]))


## 怪物挪格（AI 接入后追逐会走这条）：当前格跟着更新，出生格永不动；跨块就重挂。
func OnObjectMoved(obj: Dictionary, _oldCell: Vector2i, newCell: Vector2i) -> void:
	if str(obj.get("type", "")) != TYPE_MONSTER:
		return
	var _id := str(obj.get("id", ""))
	var _slot: Dictionary = slots.get(_id, {})
	if not _slot.is_empty():
		var _oldBlock := WORLD_LOGIC.BlockOfCell(_slot["atCell"])
		_slot["atCell"] = newCell
		IndexMove(_id, _oldBlock, WORLD_LOGIC.BlockOfCell(newCell))


## 直接记死亡（第 4 步"怪物死亡"消息的接手入口）：只翻状态记死亡天，不拆物件；
## 物件由接手方走 world_view.despawn_object 拆，仓库信号回来时槽已是死槽，不会二次记。
func RecordDeath(id: String) -> bool:
	var _slot: Dictionary = slots.get(id, {})
	if _slot.is_empty() or not bool(_slot["alive"]):
		return false
	_slot["alive"] = false
	_slot["deathDay"] = Today()
	return true


## 死亡消息接手（Topics.MONSTER_DIED 的处理体，world_view 订阅后转发到这里）：
## payload = {id, ...}——记死亡天 + 经 despawn Callable 从仓库拆件（despawn_object 口径）。
## 幂等：槽不存在 / 已死（别处拆过、重复消息）直接拒，不会二次拆。
func HandleDeath(data: Dictionary) -> bool:
	var _id := str(data.get("id", ""))
	if _id.is_empty() or not RecordDeath(_id):
		return false
	var _slot: Dictionary = slots.get(_id, {})
	# 拆件按"当前所在格"来：补刷可能落最近空格，物件不一定在出生格上。
	var _cell: Vector2i = _slot.get("atCell", _slot.get("cell", Vector2i(-1, -1)))
	if despawn.is_valid() and _cell.x >= 0:
		despawn.call(_cell)
	return true


func Today() -> int:
	if dayOf.is_valid():
		return maxi(0, int(dayOf.call()))
	return 0


func IndexAdd(id: String, block: Vector2i) -> void:
	var _bucket: Dictionary = byBlock.get(block, {})
	_bucket[id] = true
	byBlock[block] = _bucket


func IndexRemove(id: String, block: Vector2i) -> void:
	var _bucket: Dictionary = byBlock.get(block, {})
	if not _bucket.has(id):
		return
	_bucket.erase(id)
	if _bucket.is_empty():
		byBlock.erase(block)
	else:
		byBlock[block] = _bucket


func IndexMove(id: String, fromBlock: Vector2i, toBlock: Vector2i) -> void:
	if fromBlock == toBlock:
		return
	IndexRemove(id, fromBlock)
	IndexAdd(id, toBlock)


func Slot(id: String) -> Dictionary:
	return slots.get(id, {})


func Slots() -> Dictionary:
	return slots


func Total() -> int:
	return slots.size()


func AliveCount() -> int:
	var _count := 0
	for _id in slots:
		if bool((slots[_id] as Dictionary).get("alive", false)):
			_count += 1
	return _count


func DeadCount() -> int:
	return Total() - AliveCount()


## 怪物 id 当前所属块坐标；不在索引（死槽 / 未知 id）返回 (-99,-99)。
func BlockOf(id: String) -> Vector2i:
	var _slot: Dictionary = slots.get(id, {})
	if _slot.is_empty() or not bool(_slot.get("alive", false)):
		return Vector2i(-99, -99)
	return WORLD_LOGIC.BlockOfCell(_slot["atCell"])


## 玩家所在格 → 3×3 活跃窗（中心块 ± 1）内的存活怪 id 列表。
## 将来 AI/战斗的"附近有谁"下标；2000+ 怪全量扫也才毫秒级，这里只保证归属与窗口口径正确。
func ActiveWindowIds(centerCell: Vector2i) -> Array:
	var _center := WORLD_LOGIC.BlockOfCell(centerCell)
	var _out: Array = []
	for _dy in range(-ACTIVE_WINDOW, ACTIVE_WINDOW + 1):
		for _dx in range(-ACTIVE_WINDOW, ACTIVE_WINDOW + 1):
			var _bucket: Dictionary = byBlock.get(_center + Vector2i(_dx, _dy), {})
			for _id in _bucket:
				_out.append(_id)
	_out.sort()
	return _out


## 日切补刷（定案第 5 步）：每天扫一遍死槽，到期的整批补回，不为单怪建 Timer。
## 到期 = 今天 - 死亡天 >= 有效频率（频率 0 = 不补，永不进扫描）。
## 落点：优先出生格；被占找最近空格（切比雪夫环，跳过被占/占地格）；半径内全满 →
## 槽保持死态顺延到明天。走灌进来的 spawn Callable（world_view.spawn_object 口径），
## 复活由仓库 object_added 信号落账。返回本次补回的只数。
func RespawnDue(day: int) -> int:
	if not spawn.is_valid():
		return 0
	var _spawned := 0
	for _id in slots:
		var _slot: Dictionary = slots[_id]
		if bool(_slot["alive"]):
			continue
		var _freq := int(_slot.get("respawnDays", 0))
		if _freq <= 0 or day - int(_slot.get("deathDay", -1)) < _freq:
			continue
		if TryRespawn(_slot):
			_spawned += 1
	return _spawned


## 补回一只：按槽位数据重造物件（同 id/敌人/等级/名字/频率），出生格优先。
func TryRespawn(Slot: Dictionary) -> bool:
	var _birth: Vector2i = Slot["cell"]
	var _level := int(Slot["level"])
	if dynamicLevel.is_valid():
		var _base := int(dynamicLevel.call())
		if _base > 0:
			# 只受图级怪物等级区间约束，不用槽位自身等级当边界。
			var _lo := levelLo if levelLo > 0 else 1
			var _hi := levelHi if levelHi > 0 else 65535
			_level = clampi(_base + randi_range(-dynamicSpread, dynamicSpread), _lo, maxi(_lo, _hi))
			Slot["level"] = _level
	var _data := {
		"id": str(Slot["id"]),
		"enemyId": str(Slot["enemyId"]),
		"level": _level,
		"name": str(Slot["name"]),
		"respawnDays": int(Slot["respawnDays"]),
		"team": Slot.get("team", {}),
		"teamId": str(Slot.get("teamId", "")),
		"teamKind": str(Slot.get("teamKind", "enemy")),
		"teamLeader": bool(Slot.get("teamLeader", true)),
		"worldAi": str(Slot.get("worldAi", "")),
		"targetKind": str(Slot.get("targetKind", "")),
		"targetId": str(Slot.get("targetId", "")),
		"engageMode": str(Slot.get("engageMode", "")),
	}
	var _candidates: Array = [_birth]
	_candidates.append_array(NearestEmptyCells(_birth))
	for _rawCell in _candidates:
		var _cell: Vector2i = _rawCell
		if bool(spawn.call(_cell, _data)):
			return true
	return false


## 出生格被占时的落点候选：切比雪夫环由近到远，跳过被占格与占地格。
func NearestEmptyCells(center: Vector2i) -> Array:
	var _out: Array = []
	for _r in range(1, RESPAWN_SEARCH_RADIUS + 1):
		for _dy in range(-_r, _r + 1):
			for _dx in range(-_r, _r + 1):
				if maxi(absi(_dx), absi(_dy)) != _r:
					continue
				var _cell := center + Vector2i(_dx, _dy)
				if store.has(_cell) or store.HasFootprint(_cell):
					continue
				_out.append(_cell)
	return _out


## 出图拆除：断仓库信号、清槽；世界实例销毁本身也会带走账本引用。
func Clear() -> void:
	if store != null:
		if store.ObjectAdded.is_connected(OnObjectAdded):
			store.ObjectAdded.disconnect(OnObjectAdded)
		if store.ObjectRemoved.is_connected(OnObjectRemoved):
			store.ObjectRemoved.disconnect(OnObjectRemoved)
		if store.ObjectMoved.is_connected(OnObjectMoved):
			store.ObjectMoved.disconnect(OnObjectMoved)
	store = null
	dayOf = Callable()
	despawn = Callable()
	spawn = Callable()
	dynamicLevel = Callable()
	slots.Clear()
	byBlock.Clear()
