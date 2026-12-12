extends Node

## 卡帧记录器的自测（临时件，测完可删）。
## 先空跑 70 帧让"平时"读数稳住，再故意造一帧：脚本段烧 200 毫秒 + 一个 130 毫秒的事件回调，
## 要求记录器把这一帧判成"明显"，并且报出是哪一段、哪个事件——归属错了就是记录器坏。
## 跑法（必须带窗口，headless 不出帧）：Godot --path . -w res://tests/_hitch_watch_probe.tscn

const WARM_FRAMES := 70
const SETTLE_FRAMES := 40
const SLOW_BUS_US := 130000
const SLOW_SECTION_US := 200000
const FAST_TOPIC := &"probe.fast"
const SLOW_TOPIC := &"probe.slow"

var frames := 0
var passed := 0
var failed := 0
var done := false


func _ready() -> void:
	get_tree().create_timer(30.0).timeout.connect(Finish)
	if not await Kernel.Boot():
		print("HITCHPROBE boot_failed")
		get_tree().quit(1)
		return
	var _perf: Variant = Kernel.Perf
	Check(_perf != null, "Kernel.Perf 已挂上")
	Check(String(_perf.call("LogPath")) != "", "日志文件路径已给出")
	var _first: Dictionary = _perf.call("LastSpike")
	Check(_first.is_empty(), "空跑前没有尖峰")
	Kernel.Events.Subscribe(FAST_TOPIC, OnFast)
	Kernel.Events.Subscribe(SLOW_TOPIC, OnSlow)


func _process(_delta: float) -> void:
	if done:
		return
	frames += 1
	if frames == WARM_FRAMES:
		MakeSpike()
	elif frames == WARM_FRAMES + SETTLE_FRAMES:
		Verify()


func MakeSpike() -> void:
	var _perf: Variant = Kernel.Perf
	var _holder := Node.new()
	_holder.name = "BatchHolder"
	add_child(_holder)
	for _i in range(30):
		var _child := Node.new()
		_child.name = "BatchChild%d" % _i
		_holder.add_child(_child)
	_perf.call("Lap", "测试景物段")
	Burn(SLOW_SECTION_US)
	Kernel.Events.Dispatch(FAST_TOPIC, null)
	Kernel.Events.Dispatch(SLOW_TOPIC, null)
	_perf.call("Lap", "测试尾段")


func OnFast(_payload: Variant) -> void:
	pass


func OnSlow(_payload: Variant) -> void:
	Burn(SLOW_BUS_US)


func Verify() -> void:
	var _perf: Variant = Kernel.Perf
	var _spike: Dictionary = _perf.call("LastSpike")
	Check(not _spike.is_empty(), "尖峰被抓到")
	if _spike.is_empty():
		Report()
		return
	Check(str(_spike.get("level", "")) == "明显", "判成明显卡一下（实际=%s）" % str(_spike.get("level", "")))
	var _cycle: float = float(_spike.get("cycle", 0.0))
	var _script: float = float(_spike.get("script", 0.0))
	var _draw: float = float(_spike.get("draw", 0.0))
	Check(_cycle >= 150.0, "整帧用时 >=150 毫秒（实测 %.1f）" % _cycle)
	Check(_script >= 300.0, "尖峰归到脚本段（脚本 %.1f 绘制 %.1f）" % [_script, _draw])
	Check(_script > _draw, "脚本段比绘制段大（不是把 CPU 挤兑记成 GPU）")
	Check(int(_spike.get("drawnDelta", 0)) == 1, "画帧增量是 1（不是绝对帧号）")
	Check(float(_spike.get("sched", 99.0)) < 10.0, "调度段没被误当成脚本段（调度 %.1f）" % float(_spike.get("sched", 0.0)))
	var _sections: Dictionary = _spike.get("sections", {})
	var _sectionMs: float = float(_sections.get("测试景物段", 0.0))
	Check(_sectionMs >= 180.0, "分段打点认得出是哪一块（测试景物段 %.1f 毫秒）" % _sectionMs)
	var _callbacks: Dictionary = _spike.get("callbacks", {})
	var _slowKey := ""
	var _fastKey := ""
	for _key in _callbacks.keys():
		var _text := str(_key)
		if _text.contains("probe.slow"):
			_slowKey = _text
		if _text.contains("probe.fast"):
			_fastKey = _text
	Check(_slowKey != "", "事件回调归属到 topic（%s）" % _slowKey)
	if _slowKey != "":
		Check(float(_callbacks[_slowKey]) >= 120.0, "回调耗时量得准（%.1f 毫秒）" % float(_callbacks[_slowKey]))
	Check(_fastKey == "", "0.2 毫秒以下的回调不记（没混进 %s）" % FAST_TOPIC)
	var _added := int(_spike.get("nodesAdded", 0))
	Check(_added >= 30, "帧内新增节点数得出来（%d 个）" % _added)
	Check(str(_spike.get("addedSample", "")) != "", "点名到节点类型与父节点（%s）" % str(_spike.get("addedSample", "")))
	Report()


func Report() -> void:
	print("HITCHPROBE pass=%d fail=%d frames=%d" % [passed, failed, frames])
	print("HITCHPROBE summary %s" % str(Kernel.Perf.call("Summary")))
	Finish()


func Check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
		print("HITCHPROBE PASS %s" % what)
	else:
		failed += 1
		print("HITCHPROBE FAIL %s" % what)


func Finish() -> void:
	if done:
		return
	done = true
	get_tree().quit(0 if failed == 0 else 1)


func Burn(usec: int) -> void:
	var _t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - _t0 < usec:
		pass
