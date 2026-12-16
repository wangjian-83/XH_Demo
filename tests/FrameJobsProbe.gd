extends Node

## 分帧预算阀自测（临时件，跑完可删）。
## 要验四件事：预算内当场跑，超出预算排队，下一帧自动排空，绑定对象释放后的任务作废且不炸。

const BURN_US := 3000
const TASKS := 3

class Victim extends Node:
	var hits := 0

	func Hit() -> void:
		hits += 1

var ran := 0
var passed := 0
var failed := 0
var done := false


func _ready() -> void:
	get_tree().create_timer(20.0).timeout.connect(Finish)
	if not await Kernel.Boot():
		print("JOBPROBE boot_failed")
		get_tree().quit(1)
		return
	var _jobs: Variant = Kernel.Jobs
	Check(_jobs != null, "Kernel.Jobs 已挂上")
	await get_tree().process_frame
	Check(int(_jobs.call("Pending")) == 0, "开局队列为空")
	var _inline := 0
	var _queued := 0
	for _i in range(TASKS):
		var _ranInline := bool(_jobs.call("TryRun", "测试任务%d" % _i, Task.bind(_i), 1))
		if _ranInline:
			_inline += 1
		else:
			_queued += 1
	Check(_inline >= 1, "预算内当场跑（%d 件）" % _inline)
	Check(_queued >= 1, "超出预算的排队（%d 件）" % _queued)
	Check(int(_jobs.call("Pending")) == _queued, "队列长度对得上（%d）" % int(_jobs.call("Pending")))
	# 先把这一帧的预算吃满，保证下面这条作废任务一定进队列而不是当场跑掉。
	_jobs.call("TryRun", "吃预算", BurnTask.bind(5000), 1)
	var _expected := int(_jobs.call("Pending"))
	var _runsBefore := int((_jobs.call("Stats") as Dictionary).get("runs", 0))
	var _victim := Victim.new()
	add_child(_victim)
	_jobs.call("TryRun", "测试作废", Callable(_victim, "Hit"), 1)
	Check(int(_jobs.call("Pending")) == _expected + 1, "作废任务进了队列（%d）" % int(_jobs.call("Pending")))
	remove_child(_victim)
	_victim.free()
	_jobs.call("FlushNow")
	var _runsAfter := int((_jobs.call("Stats") as Dictionary).get("runs", 0))
	Check(int(_jobs.call("Pending")) == 0, "flush 之后队列空")
	Check(_runsAfter - _runsBefore == _expected, "释放过的对象任务被丢掉（多跑了 %d 件）" % (_runsAfter - _runsBefore - _expected))
	Check(ran == TASKS, "所有任务都跑了（%d/%d）" % [ran, TASKS])
	var _stats: Dictionary = _jobs.call("Stats")
	Check(int(_stats.get("overruns", -1)) == 0, "限期任务没超期")
	Report()


func Task(index: int) -> void:
	Burn(BURN_US)
	ran += 1
	print("JOBPROBE run task=%d" % index)


func BurnTask(usec: int) -> void:
	Burn(usec)


func Report() -> void:
	print("JOBPROBE pass=%d fail=%d" % [passed, failed])
	Finish()


func Check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
		print("JOBPROBE PASS %s" % what)
	else:
		failed += 1
		print("JOBPROBE FAIL %s" % what)


func Finish() -> void:
	if done:
		return
	done = true
	get_tree().quit(0 if failed == 0 else 1)


func Burn(usec: int) -> void:
	var _t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - _t0 < usec:
		pass
