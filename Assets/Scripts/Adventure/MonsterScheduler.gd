extends RefCounted

# 可见怪统一更新器。活跃窗口里的怪按同一份有序列表统一遍历，不看字典或节点顺序。

# 每帧至少跑一只,预算是 0 也要前进,避免某只怪永远轮不到 .
const DEFAULT_BUDGET_MS := 2.0

# 有序脑子列表,WorldView 在活跃窗同步后重建 .
var brains: Array = []
# 下一只要想的是谁,用轮转指针记录 .
var cursor := 0
# 每帧思考预算，单位微秒。从这一帧开头算，超了就停，下一帧接着来。
var budgetUsec := int(DEFAULT_BUDGET_MS * 1000.0)
# 上一帧实际思考了几只怪，调试和测试用。
var lastProcessed := 0


# 设置每帧思考预算,单位是毫秒 .
func SetBudgetMs(ms: float) -> void:
	budgetUsec = maxi(int(maxf(ms, 0.0) * 1000.0), 0)


# 读取当前每帧思考预算,返回毫秒 .
func BudgetMs() -> float:
	return float(budgetUsec) / 1000.0


# 重建有序列表,列表换了游标不重置到 0,按新长度取模继续,避免每 0.5 秒同步一次就从第一只开始,前几只反复算,后面的怪一直排不上 .
func SetBrains(brains: Array) -> void:
	self.brains = brains.duplicate()
	if self.brains.is_empty():
		cursor = 0
	else:
		cursor = cursor % self.brains.size()


# 清空脑子列表,同时重置游标和上一帧计数 .
func Clear() -> void:
	brains.clear()
	cursor = 0
	lastProcessed = 0


# 返回当前脑子列表里的怪数量 .
func Size() -> int:
	return brains.size()


# 返回上一帧实际思考过的怪数量 .
func LastProcessed() -> int:
	return lastProcessed


# 一帧总入口,所有怪先走一步移动,再按预算轮转思考 .
func Tick(delta: float) -> void:
	# 先让所有怪推进本帧移动
	for _raw in brains:
		if _raw != null:
			_raw.TickMotion(delta)
	TickThinkSlice()


# 按每帧预算轮转思考,至少处理一只怪 .
func TickThinkSlice() -> void:
	# 这一帧要遍历的脑子总数。
	var _count := brains.size()
	lastProcessed = 0
	if _count <= 0:
		return
	# 记下这一帧开始时刻，用来判断预算。
	var _start := Time.get_ticks_usec()
	# 这一帧已经处理过的怪数量。
	var _processed := 0
	# 至少跑一只,预算再小也不许整帧空白,否则高负担时后面的怪永远轮不到 .
	while _processed < _count:
		# 当前要处理的列表下标
		var _index := cursor
		cursor = (cursor + 1) % _count
		# 取出这一只怪的脑子,空值也要计入轮转
		var _brain: Variant = brains[_index]
		_processed += 1
		if _brain != null:
			_brain.TickThink()
		if Time.get_ticks_usec() - _start >= budgetUsec:
			break
	lastProcessed = _processed
