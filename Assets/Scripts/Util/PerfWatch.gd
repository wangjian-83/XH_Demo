extends Node

# 卡帧记录器（临时诊断件）。把每一帧的墙钟切成四段，尖峰帧落盘并在控制台报一行。
# 引擎真实次序（2026-11-03 实测定：SceneTree 的两个信号都在节点回调之前发）：
# 	上一帧画完 -> physics_frame -> process_frame -> 各节点 _process -> frame_pre_draw -> frame_post_draw
# 所以四段口径（全用墙钟，不依赖引擎自报——实机里 Performance.TIME_PROCESS 是冻住的）：
# 	调度段 = 上一帧画完 -> physics_frame（输入、唤醒、引擎杂务）
# 	物理段 = physics_frame -> process_frame（所有 _physics_process）
# 	脚本段 = process_frame -> 开始画（所有 _process，世界视图的分段打点计在这里）
# 	绘制段 = 开始画 -> 画完（含呈现等待；垂直同步开着时正常帧的大头就在这一段）
# 判定：本帧用时 >= 3x 滚动中位数 且 >= 50 毫秒 记一次尖峰；>= 150 毫秒 另标"明显"；
# 	25~50 毫秒只累计"抖动"计数、不落行。空场景基线实测：一帧 16.66（60 赫兹锁死），调度 2.3 绘制 14.3。
# 关闭：命令行加 --perf-off；或把 ENABLE 改成 false。测完整个件可摘，摘掉后调用点全为空转。

const ENABLE := true
# 中位数采样窗口帧数 .
const SAMPLE_WINDOW := 240
# 尖峰判定倍率 .
const HITCH_RATIO := 3.0
# 尖峰最小毫秒数 .
const HITCH_MIN_MS := 50.0
# 明显卡顿毫秒阈值 .
const BIG_MS := 150.0
# 抖动最小毫秒数 .
const JITTER_MIN_MS := 25.0
# 尖峰最大记录条数 .
const MAX_SPIKES := 400
# 抖动最大记录条数 .
const MAX_JITTER_ROWS := 40
# 卡顿前后保留帧数 .
const CONTEXT_FRAMES := 4
# 回调记账最小微秒数 .
const CALLBACK_LOG_MIN_US := 200
# 新增节点采样数 .
const SAMPLE_NODES := 6

# 是否已启用 .
var enabled := false
# 当前帧号 .
var frame := 0
# 尖峰计数 .
var spikeCount := 0
# 抖动计数 .
var jitterCount := 0
# 上一帧画完时刻 .
var tPrevPost := 0
# 物理拍时刻 .
var tPhys := 0
# 进程拍时刻 .
var tProc := 0
# 开始画时刻 .
var tPre := 0
# 上一帧绘制数 .
var drawnPrev := 0
# 延迟调用落地时刻 .
var tDeferred := 0
# 本帧新增节点数 .
var nodesAdded := 0
# 本帧移除节点数 .
var nodesRemoved := 0
# 新增节点类型采样 .
var addedSample: Array[String] = []
# 记录器启动时刻 .
var started := 0
# 帧耗时窗口 .
var cycles: Array[float] = []
# 分段耗时表 .
var sections: Dictionary = {}
# 回调耗时表 .
var callbacks: Dictionary = {}
# 当前打点标签 .
var lapLabel := ""
# 当前打点时刻 .
var lapAt := 0
# 卡顿前后上下文 .
var context: Array[String] = []
# 上一帧计数器 .
var countersPrev: Dictionary = {}
# 最近一次尖峰 .
var lastSpike: Dictionary = {}
# 日志文件 .
var file: FileAccess = null
# 日志路径 .
var path := ""
# 是否把每条卡顿行打到控制台（默认关：编辑器调试器转发 print 会把下一帧推后） .
var printRows := false
# 上次落盘时刻（微秒） .
var lastFlushUsec := 0


# 给自测探针读的三句：日志落在哪、最近一次尖峰的归属、已经过了多少帧。
func LogPath() -> String:
	return path


# 取最近一次尖峰 .
func LastSpike() -> Dictionary:
	return lastSpike


# Godot 就绪回调：接帧信号并开日志 .
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for _arg in OS.get_cmdline_user_args():
		if str(_arg) == "--perf-off":
			print("PERF 记录器已由 --perf-off 关闭")
			return
		if str(_arg) == "--perf-print":
			printRows = true
	if DisplayServer.get_name() == "headless":
		print("PERF 记录器在无头模式不启用（不出帧，量不到东西）")
		return
	if not ENABLE:
		return
	enabled = true
	started = Time.get_ticks_usec()
	OpenFile()
	var _tree := get_tree()
	_tree.connect("physics_frame", OnPhysicsFrame)
	_tree.connect("process_frame", OnProcessFrame)
	_tree.connect("node_added", OnNodeAdded)
	_tree.connect("node_removed", OnNodeRemoved)
	RenderingServer.connect("frame_pre_draw", OnFramePreDraw)
	RenderingServer.connect("frame_post_draw", OnFramePostDraw)
	print("PERF 记录器开 f=0 log=%s 调试器=%s 打印=%s" % [
		path, str(EngineDebugger.is_active()), str(printRows)])


# 打开本次运行的日志文件 .
func OpenFile() -> void:
	var _dir := OS.get_user_data_dir().path_join("perf")
	DirAccess.make_dir_recursive_absolute(_dir)
	var _stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-")
	path = _dir.path_join("hitch_%s.csv" % _stamp)
	file = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		enabled = false
		print("PERF 打不开日志文件，记录器不启用: %s" % path)
		return
	file.store_line("sinceStartMs,frame,level,cycleMs,medianMs,schedMs,physMs,scriptMs,drawMs,drawnDelta,jitterTotal,sections,callbacks,nodes,objs,resources,drawcalls,videoMb,textureMb,staticMb,nodesAdded,nodesRemoved,addedSample")
	file.flush()
	lastFlushUsec = Time.get_ticks_usec()


# 分段打点：给"上一段"结账、开"下一段"。调用点只写一行，中途 return 也不会漏结账。
func Lap(label: String) -> void:
	if not enabled:
		return
	var _now := Time.get_ticks_usec()
	if lapLabel != "":
		var _cost := float(_now - lapAt) / 1000.0
		sections[lapLabel] = float(sections.get(lapLabel, 0.0)) + _cost
	lapLabel = label
	lapAt = _now


# 事件回调记账（由消息总线在派发点调用）。低于 0.2 毫秒的不值得取名，直接丢。
func NoteCallback(topic: String, callback: Callable, usec: int) -> void:
	if not enabled or usec < CALLBACK_LOG_MIN_US:
		return
	var _cost := float(usec) / 1000.0
	var _key := "%s<-%s" % [topic, TargetText(callback)]
	callbacks[_key] = float(callbacks.get(_key, 0.0)) + _cost


# 分帧任务记账：尖峰行里能看出这一帧跑了哪个随机任务的哪一步。
func NoteJob(tag: String, usec: int) -> void:
	if not enabled:
		return
	var _key := "任务:" + tag
	sections[_key] = float(sections.get(_key, 0.0)) + float(usec) / 1000.0


# 外部节点自己量好的一段：只记账，不挪分段游标（给每帧节点用，免得和视图的分段打架）。
func NoteSpan(label: String, usec: int) -> void:
	if not enabled:
		return
	sections[label] = float(sections.get(label, 0.0)) + float(usec) / 1000.0


# 回调落在哪个对象上。owner 可能是 Node，也可能是 RefCounted（战斗服务、数据服务）；
# 只有 Node 才取节点名，其余用类名，绝不把 RefCounted 塞进 Node 变量。
func TargetText(callback: Callable) -> String:
	var _method := callback.get_method()
	var _owner: Variant = callback.get_object()
	if _owner == null or not is_instance_valid(_owner):
		return String(_method)
	if _owner is Node:
		return "%s.%s" % [String((_owner as Node).name), String(_method)]
	return "%s.%s" % [ObjectLabel(_owner), String(_method)]


# 非 Node 的 owner：GDScript 类的 get_class() 只会给 RefCounted，从脚本资源名取更具体。
func ObjectLabel(owner: Variant) -> String:
	var _script: Variant = owner.get_script() if owner is Object else null
	if _script is Script:
		var _path := (_script as Script).resource_path
		if not _path.is_empty():
			return _path.get_file().get_basename()
	return String(owner.get_class()) if owner is Object else "?"


# 物理拍时间戳 .
func OnPhysicsFrame() -> void:
	tPhys = Time.get_ticks_usec()


# 进程拍时间戳 .
func OnProcessFrame() -> void:
	tProc = Time.get_ticks_usec()


# 开始画 , 结掉上一段 .
func OnFramePreDraw() -> void:
	tPre = Time.get_ticks_usec()
	# 分段到"开始画"就结账：不结的话最后一个分段会把绘制段的时间也吃进去，
	# 33ms 的 GPU 挨卡会被误读成脚本慢。
	CloseLap(tPre)


# 每帧新增/移除的节点：只记个数和前几个的类型与挂在哪，用来点名"帧间一下子建了一大片"。
func OnNodeAdded(node: Node) -> void:
	if not enabled:
		return
	nodesAdded += 1
	if addedSample.size() >= SAMPLE_NODES:
		return
	var _parent: Node = node.get_parent()
	var _where: String = "?" if _parent == null else ShortPath(_parent)
	addedSample.append("%s@%s" % [String(node.get_class()), _where])


# 父节点的短路径：只留最后三级，够指认是谁在造节点，又不会把日志撑爆。
func ShortPath(node: Node) -> String:
	var _parts := String(node.get_path()).split("/", false)
	var _take := mini(3, _parts.size())
	var _kept: Array[String] = []
	for _i in range(_parts.size() - _take, _parts.size()):
		_kept.append(str(_parts[_i]))
	return "/".join(_kept)


# 记一次节点移除 .
func OnNodeRemoved(_node: Node) -> void:
	if not enabled:
		return
	nodesRemoved += 1


# 帧末结算与落行 .
func OnFramePostDraw() -> void:
	if not enabled:
		return
	var _now := Time.get_ticks_usec()
	if tPrevPost == 0:
		tPrevPost = _now
		drawnPrev = Engine.get_frames_drawn()
		return
	var _cycle := float(_now - tPrevPost) / 1000.0
	var _sched := Span(tPrevPost, tPhys)
	if _sched > 20.0 and tDeferred >= tPrevPost and tDeferred <= tPhys:
		# 帧间这一刀：上一帧画完 -> 延迟调用队列开始 / 队列开始 -> 物理拍。
		# 两半分别大，指向完全不同的原因（前者=引擎/系统在等，后者=延迟调用在干）。
		sections["帧间:队列前"] = Span(tPrevPost, tDeferred)
		sections["帧间:队列后"] = Span(tDeferred, tPhys)
	var _physics := Span(tPhys, tProc)
	var _script := Span(tProc, tPre)
	var _draw := Span(tPre, _now)
	tPrevPost = _now
	frame += 1
	CloseLap(_now)
	cycles.append(_cycle)
	if cycles.size() > SAMPLE_WINDOW:
		cycles.pop_front()
	var _median := Median()
	var _drawn := Engine.get_frames_drawn()
	var _drawnDelta := _drawn - drawnPrev
	drawnPrev = _drawn
	var _counters := ReadCounters()
	_counters["added"] = nodesAdded
	_counters["removed"] = nodesRemoved
	_counters["sample"] = String(";".join(addedSample)).replace(",", "|")
	nodesAdded = 0
	nodesRemoved = 0
	addedSample.clear()
	var _level := LevelOf(_cycle, _median)
	if _level == "抖动":
		jitterCount += 1
		if jitterCount <= MAX_JITTER_ROWS:
			WriteRow(_level, _cycle, _median, _sched, _physics, _script, _draw, _drawnDelta, _counters)
	elif _level != "":
		spikeCount += 1
		WriteRow(_level, _cycle, _median, _sched, _physics, _script, _draw, _drawnDelta, _counters)
	PushContext(_cycle, _sched, _physics, _script, _draw, _level)
	if spikeCount == MAX_SPIKES:
		print("PERF 尖峰记录已达 %d 条上限，记录器停写（其他统计照常）" % MAX_SPIKES)
	if printRows and _level == "明显":
		print(ContextLine(frame - 1))
	# 落盘按 2 秒一拍：每条卡顿行都 flush 会在尖峰帧后把下一帧的起点推后（记录器自己造卡顿） .
	if file != null and _now - lastFlushUsec >= 2000000:
		file.flush()
		lastFlushUsec = _now
	sections.clear()
	callbacks.clear()
	call_deferred("OnDeferredMark")


# 延迟调用落地的时间戳：call_deferred 排在消息队列里，下一帧开头执行。
# 它落在"上一帧画完"之后多远，就说明帧间空转里有多少是队列开始前的等待。
func OnDeferredMark() -> void:
	tDeferred = Time.get_ticks_usec()


# 按帧耗时判定卡顿等级 .
func LevelOf(cycle: float, median: float) -> String:
	if frame < SAMPLE_WINDOW and frame < 60:
		return ""
	if cycle >= BIG_MS:
		return "明显"
	if median > 0.0 and cycle >= median * HITCH_RATIO and cycle >= HITCH_MIN_MS:
		return "尖峰"
	if cycle >= JITTER_MIN_MS:
		return "抖动"
	return ""


# 结掉当前打点段 .
func CloseLap(now: int) -> void:
	if lapLabel == "":
		return
	var _cost := float(now - lapAt) / 1000.0
	sections[lapLabel] = float(sections.get(lapLabel, 0.0)) + _cost
	lapLabel = ""


# 两个时刻的毫秒差 .
func Span(from: int, to: int) -> float:
	if from == 0 or to == 0 or to < from:
		return -1.0
	return float(to - from) / 1000.0


# 窗口帧耗时中位数 .
func Median() -> float:
	var _size := cycles.size()
	if _size == 0:
		return 0.0
	var _sorted := cycles.duplicate()
	_sorted.sort()
	if _size % 2 == 1:
		return float(_sorted[int(_size / 2)])
	return (float(_sorted[int(_size / 2) - 1]) + float(_sorted[int(_size / 2)])) / 2.0


# 读引擎计数器 .
func ReadCounters() -> Dictionary:
	var _out: Dictionary = {}
	_out["nodes"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_out["objs"] = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	_out["resources"] = int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
	_out["drawcalls"] = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_out["videoMb"] = float(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576.0
	_out["textureMb"] = float(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / 1048576.0
	_out["staticMb"] = float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0
	return _out


# 分段耗时排序 .
func SortedSections() -> Array:
	var _out: Array = []
	for _key in sections.keys():
		_out.append([str(_key), float(sections[_key])])
	_out.sort_custom(func(a: Array, b: Array) -> bool:
		return float(a[1]) > float(b[1])
	)
	return _out


# 回调耗时排序 .
func SortedCallbacks() -> Array:
	var _out: Array = []
	for _key in callbacks.keys():
		_out.append([str(_key), float(callbacks[_key])])
	_out.sort_custom(func(a: Array, b: Array) -> bool:
		return float(a[1]) > float(b[1])
	)
	return _out


# 拼耗时文本 .
func TextOf(pairs: Array, limit: int) -> String:
	var _parts: Array[String] = []
	var _take := mini(limit, pairs.size())
	for _i in range(_take):
		var _pair: Array = pairs[_i]
		_parts.append("%s=%.2f" % [str(_pair[0]), float(_pair[1])])
	if _parts.is_empty():
		return "-"
	return ";".join(_parts)


# 写一行卡顿记录 .
func WriteRow(level: String, cycle: float, median: float, sched: float, physics: float,
		script: float, draw: float, drawnDelta: int, counters: Dictionary) -> void:
	if file == null or spikeCount > MAX_SPIKES:
		return
	var _inside := 0.0
	for _key in sections.keys():
		_inside += float(sections[_key])
	var _extra := script - _inside
	if _extra > 0.5:
		sections["视图外其余"] = _extra
	lastSpike = {
		"level": level, "cycle": cycle, "sched": sched, "physics": physics,
		"script": script, "draw": draw, "drawnDelta": drawnDelta,
		"sections": sections.duplicate(), "callbacks": callbacks.duplicate(),
		"nodesAdded": int(counters.get("added", 0)),
		"addedSample": str(counters.get("sample", "")),
	}
	var _elapsed := float(Time.get_ticks_usec() - started) / 1000.0
	var _fields: Array[String] = []
	_fields.append(String.num(_elapsed, 1))
	_fields.append(str(frame - 1))
	_fields.append(level)
	_fields.append(String.num(cycle, 2))
	_fields.append(String.num(median, 2))
	_fields.append(String.num(sched, 2))
	_fields.append(String.num(physics, 2))
	_fields.append(String.num(script, 2))
	_fields.append(String.num(draw, 2))
	_fields.append(str(drawnDelta))
	_fields.append(str(jitterCount))
	_fields.append(TextOf(SortedSections(), 8))
	_fields.append(TextOf(SortedCallbacks(), 5))
	_fields.append(TextOfCounters(counters, "nodes"))
	_fields.append(TextOfCounters(counters, "objs"))
	_fields.append(TextOfCounters(counters, "resources"))
	_fields.append(TextOfCounters(counters, "drawcalls"))
	_fields.append(FloatCounter(counters, "videoMb"))
	_fields.append(FloatCounter(counters, "textureMb"))
	_fields.append(String.num(float(counters["staticMb"]), 2))
	_fields.append(str(int(counters.get("added", 0))))
	_fields.append(str(int(counters.get("removed", 0))))
	_fields.append(str(counters.get("sample", "")))
	file.store_line(",".join(_fields))
	if printRows:
		var _missed := "" if drawnDelta > 0 else " 这一帧没画出来"
		print("HITCH[%s] f=%d 用时=%.1fms(平时%.1f) 调度=%.1f 物理=%.1f 脚本=%.1f 绘制=%.1f%s | %s | 节点+%d/-%d %s" % [
			level, frame - 1, cycle, median, sched, physics, script, draw, _missed,
			TextOf(SortedSections(), 4),
			int(counters.get("added", 0)), int(counters.get("removed", 0)), str(counters.get("sample", "")),
		])
		if not callbacks.is_empty():
			print("HITCH 事件 %s" % TextOf(SortedCallbacks(), 4))
	countersPrev = counters


# 计数带差值文本 .
func TextOfCounters(counters: Dictionary, key: String) -> String:
	var _now: int = int(counters[key])
	var _prev: int = int(countersPrev.get(key, _now))
	var _delta := _now - _prev
	if _delta == 0:
		return str(_now)
	return "%d(%+d)" % [_now, _delta]


# 显存类读数带上一帧差值：一张纹理上传会让它跳一下，比绝对值好认。
func FloatCounter(counters: Dictionary, key: String) -> String:
	var _now := float(counters.get(key, 0.0))
	var _prev := float(countersPrev.get(key, _now))
	var _delta := _now - _prev
	if absf(_delta) < 0.001:
		return String.num(_now, 3)
	return "%.3f(%+.3f)" % [_now, _delta]


# 记录一帧上下文 .
func PushContext(cycle: float, sched: float, physics: float, script: float, draw: float, level: String) -> void:
	var _label := level if level != "" else "平"
	context.append("f%d=%.2f[%s:调%.2f/物%.2f/脚%.2f/绘%.2f]" % [
		frame - 1, cycle, _label, sched, physics, script, draw,
	])
	while context.size() > CONTEXT_FRAMES:
		context.pop_front()


# 拼上下文行 .
func ContextLine(at: int) -> String:
	return "HITCH 前后几帧(第%d帧附近) %s" % [at, " ".join(context)]


# 取汇总文本 .
func Summary() -> String:
	var _median := Median()
	var _worst := 0.0
	for _c in cycles:
		_worst = maxf(_worst, float(_c))
	return "PERF 统计 帧=%d 平时=%.2fms 窗口最差=%.2fms 尖峰=%d 抖动=%d log=%s" % [
		frame, _median, _worst, spikeCount, jitterCount, path,
	]


# Godot 通知回调：退出时收尾 .
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		Close()


# 刷新并关闭日志 .
func Close() -> void:
	if file != null:
		print(Summary())
		file.flush()
		file = null
