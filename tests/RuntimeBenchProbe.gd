extends Node

## A3 运行时基准探针（性能战役）：headless 不渲染，主指标 Performance.TIME_PROCESS
## （引擎自报本帧 _process 耗时）。实测 headless 帧墙钟有 ~6850us 空闲节拍下限，
## 逻辑开销低于该下限时墙钟恒等，摘系统差值会被吞掉——墙钟只作参考。
## 种子每次 boot 随机（WorldView.MapOptions），跨 run 地图内容会漂；
## 所以主实验用"单 run 级联"：同一张图上依次跑全开 → 摘 bird → 摘 fish →
## 摘 object_stream → 摘 weather → 摘 world_events，每轮 60 秒真实时钟，
## 每 60 帧一桶。轮间差值 = 该系统的每帧开销（同图同位置，干净对比）。
## 摘除法：只 remove_child，不 free；再按字段的空指针安全性决定是否置 null
## （见 NULL_SAFE_FIELDS）。产品代码零改动。
## 采样前先跑一段丢弃的 warmup（默认 25 秒）：首段 full 被进场活动（节点入场，
## 建图后残留的预热帧）抬到 1208us，后段只有 ~300us，不丢会把 bird 的差值算歪。
## 选 warmup 而不是"full 跑两遍"：只占一轮时长，且与后续轮同样落在稳定期。
## 另有 --mode=single：只跑一轮全新 boot 的全开，用于量跨图方差。
## 另有 --mode=disaster：同 run 先量无天灾基线轮，再触发台风量活跃轮，两轮差值
## = 天灾每帧开销（含被卷物件的 token 更新）；disaster_layer 无法单独摘，原因见 _detach 注释。
## 输出全部以 BENCH 开头，供驱动 grep 汇总；分桶明细在轮结束统一打印，不进帧循环。

const RUN_SECONDS := 60.0
const BUCKET_FRAMES := 60
const SETTLE_SECONDS := 3.0
## 第一次 settle 之后，正式采样之前丢弃的秒数：熬过进场活动的余温，full 首轮才贴稳定值。
const WARMUP_SECONDS := 25.0
const FLOOR_FRAMES := 300
const LOAD_DEADLINE_MS := 60000
## 单帧 _process 超过这个就是外部抢占，不是被测系统的账（正常轮 <2ms，建图峰值另算）。
const SPIKE_US := 20000.0
## 台风持续期灌一个远大于采样时长的小时数，保证活跃轮全程都有天灾在算（否则 2 游戏小时
## 折算成现实时间只有十来秒，60 秒轮里大半是静默）。
const DISASTER_TEST_HOURS := 1000.0
## remove_child 之后允许再置 null 的装配字段：视图里每一次直调都有 null / is_instance_valid
## 守卫（_process 里的 bird/fish，_tick_world_events，_area_has_liftable 的空判补丁）。
## 不放 _disaster_layer：它在视图里被直调（_is_wind_liftable，_trigger_disaster，
## DISASTER_TEST_RADIUS），且每帧成本挂在视图 _process 的 weather.RenderTick 闸门后面，
## remove_child 也停不掉，置 null 只会打一串报错。
## 不放 weather_layer：视图 pick_weather_cell(rng) 直调件，排班落天气就会撞 null；
## 改先调件自身 teardown（_torn_down 置真，render_tick 恒返 0）再 remove_child。
const NULL_SAFE_FIELDS := ["birdLayer", "fishLayer", "objectStream", "_worldEvents"]

var runSeconds := RUN_SECONDS
var warmupSeconds := WARMUP_SECONDS

## 级联顺序：weather 放后面——render_step 闸门管着 disaster 画面与台风可视化，
## 先摘它会连坐零掉后续轮的天灾视觉开销；world_events 最后。
const CASCADE := [
	{"key": "full", "field": ""},
	{"key": "bird", "field": "birdLayer"},
	{"key": "fish", "field": "fishLayer"},
	{"key": "objectStream", "field": "objectStream"},
	{"key": "weather", "field": "WeatherLayer"},
	{"key": "worldEvents", "field": "_worldEvents"},
]


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _mode := "cascade"
	for _arg in OS.get_cmdline_user_args():
		var _text := str(_arg)
		if _text.begins_with("--mode="):
			_mode = _text.trim_prefix("--mode=").strip_edges()
		elif _text.begins_with("--seconds="):
			runSeconds = maxf(5.0, float(_text.trim_prefix("--seconds=")))
		elif _text.begins_with("--warmup="):
			warmupSeconds = maxf(0.0, float(_text.trim_prefix("--warmup=")))
	if _mode != "cascade" and _mode != "single" and _mode != "disaster":
		print("BENCH usage: [-- --mode=cascade|single|disaster] [--seconds=N] [--warmup=N]，未知 mode=%s" % _mode)
		get_tree().quit(2)
		return

	# 不限帧，不省电：避免 sleep 污染采样。
	# 注意：headless 下帧墙钟有引擎空闲节拍下限（空场景实测 ~6850us/帧），
	# 逻辑开销低于该下限时墙钟差值恒为 0，所以主指标取 Performance.TIME_PROCESS。
	Engine.max_fps = 0
	OS.low_processor_usage_mode = false
	print("BENCH begin mode=%s godot=%s" % [_mode, Engine.get_version_info().get("string", "?")])
	# 必须 await：漏了它的话底噪采样会与下面的 boot/建图并发跑，
	# 建图的整帧卡顿（实测 491ms）会混进"零业务底噪"，run10 就是这么报出 proc_avg=321ms 的。
	await MeasureFloor()

	# 独占存档槽 bench_slot，复位成默认数据再 boot（别的探针用 world_slot，互不干扰）。
	Kernel.Saves.SlotId = "benchSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	var _bootOk: bool = await Kernel.Boot()
	if not _bootOk:
		print("BENCH FAIL: Kernel.boot 失败")
		get_tree().quit(1)
		return

	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	if _packed == null:
		print("BENCH FAIL: 世界场景不可加载")
		get_tree().quit(1)
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view: Node = _packed.instantiate()
	_host.add_child(_view)
	var _deadline := Time.get_ticks_msec() + LOAD_DEADLINE_MS
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if not bool(_view.get("loaded")):
		print("BENCH FAIL: 世界加载超时")
		get_tree().quit(1)
		return

	var _map: Dictionary = _view.get("loader").get("map")
	print("BENCH map seed=%d objects=%d tiles=%dx%d" % [
		int(_map.get("seed", -1)),
		(_map.get("objects", []) as Array).size(),
		int(_map.get("width", 0)), int(_map.get("height", 0))])
	if int(_map.get("seed", -1)) < 0 or (_map.get("objects", []) as Array).is_empty():
		# 依赖脚本（map_generator 等）Parse Error 时世界会是空壳：快速失败，
		# 让驱动端当"编译还没通"重试，而不是空跑 6 轮 6 分钟。
		print("BENCH FAIL: 世界为空 seed=-1（大概率依赖脚本 Parse Error，见上）")
		get_tree().quit(2)
		return
	await get_tree().create_timer(SETTLE_SECONDS).timeout
	# 级联/单轮都在同一个稳定期开测：先丢弃 warmup，别拿被进场活动抬高的首轮当基线。
	await Warmup()

	if _mode == "disaster":
		# disaster_layer 没有自己的 _process，成本由视图 _process 直调；摘不掉也置不得 null。
		# 替代测量：同一张图先量静默基线，再触发一场长持续台风量活跃轮，差值即天灾每帧开销。
		# 若地图自带的 world_events 排班在基线期就落了灾，基线会被污染——只告警，不篡改世界。
		var _pre: Array = _view.get("_env").call("Disasters")
		if not _pre.is_empty():
			print("BENCH disaster warn: 基线前已有 %d 场天灾（排班抢先），基线可能被污染" % _pre.size())
		var _idle: Dictionary = await BenchRound("disasterIdle")
		var _mid: Array = _view.get("_env").call("Disasters")
		if not _mid.is_empty():
			print("BENCH disaster warn: 基线期间排班落了 %d 场天灾，基线均值不可信" % _mid.size())
		var _triggered := TriggerTyphoon(_view)
		if not _triggered:
			print("BENCH FAIL: 台风触发失败，disaster 档只得到基线")
			get_tree().quit(3)
			return
		await get_tree().create_timer(SETTLE_SECONDS).timeout
		var _active: Dictionary = await BenchRound("DisasterTyphoon")
		var _idleUs := float(_idle.get("procUs", 0.0))
		var _activeUs := float(_active.get("procUs", 0.0))
		print("BENCH disaster delta_us=%.1f idle_us=%.1f typhoon_us=%.1f（活跃轮含被卷物件 token 更新）" % [
			_activeUs - _idleUs, _idleUs, _activeUs])
		print("BENCH done mode=%s" % _mode)
		get_tree().quit(0)
		return

	var _steps: Array = CASCADE if _mode == "cascade" else [CASCADE[0]]
	for _step in _steps:
		var _field := str(_step["field"])
		var _key := str(_step["key"])
		if _field != "":
			Detach(_view, _field, _key)
			await get_tree().process_frame
			await get_tree().process_frame
		await get_tree().create_timer(SETTLE_SECONDS).timeout
		await BenchRound(_key)

	print("BENCH done mode=%s" % _mode)
	get_tree().quit(0)


## 引擎底噪：boot 之前场上只有本探针。wall 是引擎空闲节拍下限（~6850us，与逻辑无关），
## proc 是引擎自报的本帧 _process 耗时，才是零业务的真底噪。
## 先空转 1 秒丢掉启动期（引擎首批帧含着色器/资源预热，直接采样会把底噪抬到几百毫秒）。
func MeasureFloor() -> void:
	var _warmUntil := Time.get_ticks_usec() + 1000000
	while Time.get_ticks_usec() < _warmUntil:
		await get_tree().process_frame
	var _sumWall := 0
	var _maxWall := 0
	var _sumProc := 0.0
	var _maxProc := 0.0
	for _i in FLOOR_FRAMES:
		var _t0 := Time.get_ticks_usec()
		await get_tree().process_frame
		var _dt := Time.get_ticks_usec() - _t0
		var _proc := float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000000.0
		_sumWall += _dt
		if _dt > _maxWall:
			_maxWall = _dt
		_sumProc += _proc
		if _proc > _maxProc:
			_maxProc = _proc
	print("BENCH floor frames=%d wall_avg_us=%.1f wall_max_us=%d proc_avg_us=%.1f proc_max_us=%.1f" % [
		FLOOR_FRAMES, _sumWall / float(FLOOR_FRAMES), _maxWall, _sumProc / float(FLOOR_FRAMES), _maxProc])


## 丢弃的 warmup：settle 之后进场活动还有余温（节点入场，建图残留的预热帧，首用的
## 寻路/贴图），实测首轮 full 1208us 而后段只要 ~300us，不丢会把 bird 的差值算成负的。
## 这里只等帧不采样，不计入任何 BENCH round；--warmup=N 可调，0 关掉。
func Warmup() -> void:
	var _start := Time.get_ticks_usec()
	var _deadline := _start + int(warmupSeconds * 1000000.0)
	var _frames := 0
	while Time.get_ticks_usec() < _deadline:
		await get_tree().process_frame
		_frames += 1
	print("BENCH warmup seconds=%.1f frames=%d" % [warmupSeconds, _frames])


## 摘除法：只 remove_child，不 free。离树的节点不再 _process，每帧开销同样归零，
## 但实例仍有效——别的件（如 disaster_layer 缓存的 _object_stream）直调不会撞
## "previously freed"，跨件回叫不会污染后续轮的采样。探针活 6 分钟，留着不占什么。
## 置 null 只对 NULL_SAFE_FIELDS 里的字段做：先 remove_child 再置，视图里的调用点都有
## null / is_instance_valid 守卫。object_stream 也置 null（_area_has_liftable 的空判补丁
## 落地后即可跑；补齐前若排班恰好走到台风挑格会报 specs on Nil，属已知窗口）。
## weather_layer 不置 null：视图 pick_weather_cell 直调它且无守卫，改先调件自身 teardown，
## 再 remove_child（实例留着，字段也不清）。
## object_stream 档的测量边界：disaster_layer 在 setup 时缓存了 object_stream 引用，
## 摘件只把 view 字段置 null，它仍会直调 specs()/cell_tokens()/acquire/release；
## 所以该档测到的是"视图侧少掉的那部分"，不是 object_stream 的全部成本。不为此改产品代码。
func Detach(view: Node, field: String, key: String) -> void:
	var _target := view.get(field) as Node
	if _target == null or not is_instance_valid(_target):
		print("BENCH detach key=%s MISS field=%s" % [key, field])
		return
	var _teardown := false
	if field == "WeatherLayer":
		# 天气件自带摘件闸门：teardown 后 render_tick 恒返 0，各天气更新早退，且实例仍可被
		# 视图 pick_weather_cell 直调（不会撞 null）。
		_target.call("Teardown")
		_teardown = true
	var _parent := _target.get_parent()
	var _removed := false
	if _parent != null:
		_parent.remove_child(_target)
		_removed = true
	var _nulled := false
	if NULL_SAFE_FIELDS.has(field):
		view.set(field, null)
		_nulled = view.get(field) == null
	print("BENCH detach key=%s field=%s removed=%s nulled=%s teardown=%s" % [
		key, field, _removed, _nulled, _teardown])


## 触发一场长持续台风（走视图落灾壳，产品代码零改动）。落点用视图排班挑格，
## 保证 7×7 里有可卷的东西；半径沿用 DISASTER_TEST_RADIUS=3（与 _typhoon_shot 同款）。
## duration 灌 1000 游戏小时，保证 60 秒活跃轮全程有灾害在算。
func TriggerTyphoon(view: Node) -> bool:
	var _rng := RandomNumberGenerator.new()
	_rng.randomize()
	var _center: Vector2i = view.get("_env").call("PickDisasterCell", _rng, "typhoon")
	if _center.x < 0:
		_center = view.call("HeroCellNow")
	view.get("_env").call("TriggerDisasterAt", &"typhoon", _center, 3, DISASTER_TEST_HOURS)
	var _list: Array = view.get("_env").call("Disasters")
	var _items := 0
	if not _list.is_empty():
		var _disaster: Dictionary = _list[0]
		_items = (_disaster.get("items", []) as Array).size()
	print("BENCH disaster trigger kind=typhoon cell=%s radius=3 items=%d duration_h=%.0f" % [
		str(_center), _items, DISASTER_TEST_HOURS])
	if _items == 0:
		print("BENCH disaster warn: 台风没卷起任何物件，活跃轮只反映风柱/排班开销")
	return not _list.is_empty()


## 一轮 60 秒真实时钟采样，每 60 帧一桶。
## 主指标 proc_us = Performance.TIME_PROCESS（引擎自报本帧 _process 耗时）：
## headless 墙钟间隔被引擎空闲节拍钉在 ~6850us（空场景实测），摘系统的差值会被节拍吞掉，
## 只有 proc_us 能反映真实逻辑开销。wall_us 保留作参考（真实时钟下倒推 fps 用）。
## 单帧 proc > SPIKE_US 计为外部抢占（并行干活/杀毒/别的探针），剔除该帧并单独计数：
## 不剔会把整轮均值抬几个数量级（run9 object_stream 轮实测被 397ms 单帧毁掉）。
## 返回本轮的汇总值，供 disaster 档算基线/活跃差值；级联档直接丢弃。
func BenchRound(key: String) -> Dictionary:
	var _start := Time.get_ticks_usec()
	var _deadline := _start + int(runSeconds * 1000000.0)
	var _frames := 0
	var _spikes := 0
	var _sumWall := 0
	var _maxWall := 0
	var _sumProc := 0.0
	var _maxProc := 0.0
	var _bFrames := 0
	var _bProc := 0.0
	var _bProcMax := 0.0
	var _bucketProcAvgs: Array[float] = []
	while Time.get_ticks_usec() < _deadline:
		var _t0 := Time.get_ticks_usec()
		await get_tree().process_frame
		var _dt := Time.get_ticks_usec() - _t0
		var _proc := float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000000.0
		_frames += 1
		_sumWall += _dt
		if _dt > _maxWall:
			_maxWall = _dt
		if _proc > SPIKE_US:
			_spikes += 1
			continue
		_sumProc += _proc
		if _proc > _maxProc:
			_maxProc = _proc
		_bFrames += 1
		_bProc += _proc
		if _proc > _bProcMax:
			_bProcMax = _proc
		if _bFrames >= BUCKET_FRAMES:
			_bucketProcAvgs.append(_bProc / float(_bFrames))
			_bFrames = 0
			_bProc = 0.0
			_bProcMax = 0.0
	if _bFrames > 0:
		_bucketProcAvgs.append(_bProc / float(_bFrames))
	var _clean := maxi(_frames - _spikes, 1)
	var _wallS := (Time.get_ticks_usec() - _start) / 1000000.0
	for _i in _bucketProcAvgs.size():
		print("BENCH b key=%s i=%d proc_us=%.1f" % [key, _i, _bucketProcAvgs[_i]])

	var _avgProc := _sumProc / float(_clean)
	var _avgWall := _sumWall / float(maxi(_frames, 1))
	var _sortedAvgs := _bucketProcAvgs.duplicate()
	_sortedAvgs.sort()
	var _medianUs: float = float(_sortedAvgs[_sortedAvgs.size() / 2]) if not _sortedAvgs.is_empty() else 0.0
	var _p95Us: float = float(_sortedAvgs[mini(_sortedAvgs.size() - 1, int(_sortedAvgs.size() * 0.95))]) if not _sortedAvgs.is_empty() else 0.0
	var _worstBucket := 0.0
	var _bestBucket := -1.0
	for _ba in _bucketProcAvgs:
		_worstBucket = maxf(_worstBucket, _ba)
		if _bestBucket < 0.0 or _ba < _bestBucket:
			_bestBucket = _ba
	print("BENCH round key=%s frames=%d spikes=%d wall_s=%.2f fps=%.0f proc_us=%.1f proc_max_us=%.1f wall_us=%.1f wall_max_us=%d p50_bucket=%.1f p95_bucket=%.1f worst_bucket=%.1f best_bucket=%.1f" % [
		key, _frames, _spikes, _wallS, _frames / maxf(_wallS, 0.001), _avgProc, _maxProc, _avgWall, _maxWall,
		_medianUs, _p95Us, _worstBucket, _bestBucket])
	return {"procUs": _avgProc, "p50Bucket": _medianUs, "frames": _frames, "spikes": _spikes}
