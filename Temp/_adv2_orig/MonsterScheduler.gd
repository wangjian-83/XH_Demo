extends RefCounted

## 可见怪统一更新器（2026-11-15 主管定案）：
##   1) 活跃窗里的怪按同一份有序列表统一遍历，不看字典/节点顺序；
##   2) 移动每帧全跑（迈步插值不能降频），决策按时间预算分帧轮转；
##   3) 游标只前进，本轮没轮到的下一帧接着算，谁也不饿死。
##
## 这个件不懂怪、不懂世界：只认 tick_motion(delta) / tick_think() 两个方法，
## 单元探针可以用假脑子直接替换。时间预算从 aiSettings 灌（默认 2ms）；
## 单次寻路的节点预算在 world_view 的寻路门面里兜，二者配合把一帧的峰值压住。

## 每帧至少跑一只（预算是 0 也要前进），避免某只怪永远轮不到。
const DEFAULT_BUDGET_MS := 2.0

## 有序脑子列表（world_view 在活跃窗同步后重建）。
var brains: Array = []
## 下一只要想的是谁（轮转指针）。
var cursor := 0
## 每帧思考预算（微秒）：从本轮开头算，超了就停，下一帧接着来。
var budgetUsec := int(DEFAULT_BUDGET_MS * 1000.0)
## 上一帧实际想了几只（探针/调试用）。
var lastProcessed := 0


## 设置每帧思考预算（毫秒；0 = 每帧只跑一只，最小正整数）。
func SetBudgetMs(ms: float) -> void:
	budgetUsec = maxi(int(maxf(ms, 0.0) * 1000.0), 0)


func BudgetMs() -> float:
	return float(budgetUsec) / 1000.0


## 重建有序列表：列表换了游标不重置到 0，按新长度取模继续，避免每 0.5 秒同步一次
## 就总是从第一只开始（前几只反复算、后面饿）。
func SetBrains(brains: Array) -> void:
	brains = brains.duplicate()
	if brains.is_empty():
		cursor = 0
	else:
		cursor = cursor % brains.Size()


func Clear() -> void:
	brains.Clear()
	cursor = 0
	lastProcessed = 0


func Size() -> int:
	return brains.Size()


func LastProcessed() -> int:
	return lastProcessed


## 一帧总入口：所有怪先迈这一步，再按预算轮转思考。
func Tick(delta: float) -> void:
	for _raw in brains:
		if _raw != null:
			_raw.TickMotion(delta)
	TickThinkSlice()


func TickThinkSlice() -> void:
	var _count := brains.Size()
	lastProcessed = 0
	if _count <= 0:
		return
	var _start := Time.get_ticks_usec()
	var _processed := 0
	# 至少跑一只：预算再小也不许整帧空白，否则高负担时后面的怪永远轮不到。
	while _processed < _count:
		var _index := cursor
		cursor = (cursor + 1) % _count
		var _brain: Variant = brains[_index]
		_processed += 1
		if _brain != null:
			_brain.TickThink()
		if Time.get_ticks_usec() - _start >= budgetUsec:
			break
	lastProcessed = _processed
