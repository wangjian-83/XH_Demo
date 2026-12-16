extends Node

## Performance.TIME_PROCESS 语义标定（A3 主指标前置验证）。
## 现象：runtime_bench_probe 的 floor 段（场上只有探针，零业务）报 proc_avg=321ms，
## 而同期帧墙钟只有 16.7ms——proc 比 wall 大 19 倍，物理上不可能。
## 本探针用受控空转标定：_process 里精确烧 0 / 1000 / 3000us，
## 看 TIME_PROCESS 是否逐帧反映该燃烧量（是则口径正确，floor 异常另有原因）。

const PHASES := [0, 1000, 3000]
const FRAMES := 120

var spinUs := 0


func _ready() -> void:
	call_deferred("Run")


func _process(_delta: float) -> void:
	if spinUs <= 0:
		return
	var _t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - _t0 < spinUs:
		pass


func Run() -> void:
	Engine.max_fps = 0
	OS.low_processor_usage_mode = false
	# 先丢 1 秒启动期（引擎首批帧含着色器/资源预热）。
	var _warm := Time.get_ticks_usec() + 1000000
	while Time.get_ticks_usec() < _warm:
		await get_tree().process_frame
	print("PROBE floor_ref max_fps=%d" % Engine.max_fps)

	for _spin in PHASES:
		spinUs = int(_spin)
		await get_tree().process_frame
		var _sumWall := 0
		var _maxWall := 0
		var _sumProc := 0.0
		var _maxProc := 0.0
		var _sumPhys := 0.0
		var _sumFps := 0.0
		for _i in FRAMES:
			var _t0 := Time.get_ticks_usec()
			await get_tree().process_frame
			var _dt := Time.get_ticks_usec() - _t0
			var _proc := float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000000.0
			var _phys := float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000000.0
			# TIME_FPS 在 Godot 4 是 1 秒窗累计帧数，非瞬时帧率；仍记录作交叉核对。
			var _fps := float(Performance.get_monitor(Performance.TIME_FPS))
			_sumWall += _dt
			if _dt > _maxWall:
				_maxWall = _dt
			_sumProc += _proc
			if _proc > _maxProc:
				_maxProc = _proc
			_sumPhys += _phys
			_sumFps += _fps
		print("PROBE spin_us=%d wall_avg=%.0f wall_max=%d proc_avg=%.0f proc_max=%.0f phys_avg=%.0f fps_mon=%.1f" % [
			spinUs, _sumWall / float(FRAMES), _maxWall, _sumProc / float(FRAMES),
			_maxProc, _sumPhys / float(FRAMES), _sumFps / float(FRAMES)])
	spinUs = 0
	print("PROBE done")
	get_tree().quit(0)
