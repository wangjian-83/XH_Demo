extends Node

## 帧节拍探针（只读诊断）：量 await process_frame 一圈的墙钟间隔，并同时读
## Performance.TIME_PROCESS（引擎自报的本帧 _process 耗时，单位秒）。
## 结论用：headless 下墙钟间隔被引擎空闲节拍钉住（~7-8ms），摘系统省多少量不出来；
## TIME_PROCESS 才是真开销，验收要用它。

const FRAMES := 300


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	print("PACE begin godot=%s" % Engine.get_version_info().get("string", "?"))
	Engine.max_fps = 0
	await get_tree().process_frame
	for _phase in ["idle", "busy"]:
		var _sumWall := 0
		var _sumProc := 0.0
		var _mxWall := 0
		var _mxProc := 0.0
		for _i in FRAMES:
			var _t0 := Time.get_ticks_usec()
			if _phase == "busy":
				Burn(200000)
			await get_tree().process_frame
			var _dt := Time.get_ticks_usec() - _t0
			var _proc := float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000000.0
			_sumWall += _dt
			_sumProc += _proc
			if _dt > _mxWall:
				_mxWall = _dt
			if _proc > _mxProc:
				_mxProc = _proc
		print("PACE %s wall_avg_us=%.1f proc_avg_us=%.1f wall_max_us=%d proc_max_us=%.1f" % [
			_phase, _sumWall / float(FRAMES), _sumProc / float(FRAMES), _mxWall, _mxProc])
	print("PACE done")
	get_tree().quit(0)


func Burn(usec: int) -> void:
	var _until := Time.get_ticks_usec() + usec
	while Time.get_ticks_usec() < _until:
		pass
