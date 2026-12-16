# 分帧预算阀 , 把一次重活拆到多帧里跑 .
extends Node

# 单帧可花预算 , 微秒 .
const SLICE_US := 4000
# 慢单元告警阈值 , 微秒 .
const SLOW_UNIT_US := 8000
# 单元默认最晚帧数 .
const DEFAULT_DEADLINE_FRAMES := 2

# 性能看门狗，由 Kernel 创建。
var Perf: Variant = null

# 待跑队列 .
var queue: Array[Dictionary] = []
# 当前帧号 .
var frame := 0
# 本帧已花微秒 .
var spentUs := 0
# 已跑单元数 .
var runs := 0
# 已排队次数 .
var deferred := 0
# 超期单元数 .
var overruns := 0


# 问预算：能当场跑就当场跑 , 跑不下就排队 .
func TryRun(tag: String, run: Callable, deadlineFrames: int = DEFAULT_DEADLINE_FRAMES) -> bool:
	if not Enqueueable(run):
		return true
	if spentUs < SLICE_US:
		RunJob({"tag": tag, "run": run, "due": frame})
		return true
	deferred += 1
	queue.append({"tag": tag, "run": run, "due": frame + maxi(deadlineFrames, 1)})
	return false


# 队列里还剩几件 .
func Pending() -> int:
	return queue.size()


# 取一次运行统计 .
func Stats() -> Dictionary:
	return {"runs": runs, "deferred": deferred, "overruns": overruns, "pending": queue.size()}


# 立刻把队列跑完，只给测试用。
func FlushNow() -> void:
	while not queue.is_empty():
		RunJob(TakeNext())


# Godot 每帧回调：重置预算并继续跑队列 .
func _process(_delta: float) -> void:
	frame += 1
	spentUs = 0
	if Perf == null:
		while not queue.is_empty() and spentUs < SLICE_US:
			RunJob(TakeNext())
		return
	# 帧耗时计时起点 .
	var _started := Time.get_ticks_usec()
	while not queue.is_empty() and spentUs < SLICE_US:
		RunJob(TakeNext())
	Perf.call("NoteSpan", "分帧阀", Time.get_ticks_usec() - _started)


# 到期的最先出队 , 其余先进先出 .
func TakeNext() -> Dictionary:
	# 选中任务下标 .
	var _pick := 0
	# 找最接近截止的任务 .
	for _i in range(1, queue.size()):
		if int(queue[_i]["due"]) < int(queue[_pick]["due"]):
			_pick = _i
	# 选中的任务 .
	var _job: Dictionary = queue[_pick]
	queue.remove_at(_pick)
	return _job


# 执行一个单元并记账 .
func RunJob(job: Dictionary) -> void:
	# 任务回调 .
	var _run: Callable = job["run"]
	if not Enqueueable(_run):
		return
	# 任务标签 .
	var _tag := str(job["tag"])
	# 任务执行起点 .
	var _started := Time.get_ticks_usec()
	_run.call()
	# 本次任务耗时微秒 .
	var _cost := Time.get_ticks_usec() - _started
	# 累计本帧耗时并记录执行统计 .
	spentUs += _cost
	runs += 1
	if frame > int(job["due"]):
		overruns += 1
		print("JOB 超期 tag=%s 晚了 %d 帧" % [_tag, frame - int(job["due"])])
	if _cost >= SLOW_UNIT_US:
		print("JOB 慢单元 tag=%s 用时=%.1fms" % [_tag, float(_cost) / 1000.0])
	if Perf != null:
		Perf.NoteJob(_tag, _cost)


# 单元绑定的对象还活着才算可跑 .
func Enqueueable(run: Callable) -> bool:
	if not run.is_valid():
		return false
	# 回调绑定的目标对象 .
	var _target: Variant = run.get_object()
	if _target != null and not is_instance_valid(_target):
		return false
	return true
