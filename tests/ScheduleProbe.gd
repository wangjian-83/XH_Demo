extends Node

## 一次性探针：检查世界事件排班在当前时钟下会不会推进，多久出第一场。


var view: Node = null
var frames := 0
var started := false


func _ready() -> void:
	# Kernel.boot 已移出 WorldView（10.2 搬家）：探针自己先起底座再装世界。
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > 12000:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().create_timer(0.3).timeout
	var _runtime = view.get("loader").get("_worldEvents")
	if _runtime == null:
		print("PROBE runtime null")
		get_tree().quit(1)
		return
	var _now := float(view.call("GameHours"))
	print("PROBE mode=%s now=%.2f round_end=%.2f" % [
		str(_runtime.get("_mode")), _now, float(_runtime.get("roundEnd"))])
	var _weatherPeriods: Array = _runtime.get("weatherPeriods")
	for _raw in _weatherPeriods:
		var _e: Dictionary = _raw
		print("PROBE weather %s next=%.2f (+%.2fh) dur=%.1f" % [
			str(_e["kind"]), float(_e["nextHour"]),
			float(_e["nextHour"]) - _now, float(_e["durationHours"])])
	var _periods: Array = _runtime.get("periods")
	for _raw in _periods:
		var _e: Dictionary = _raw
		print("PROBE disaster %s next=%.2f (+%.2fh)" % [
			str(_e["kind"]), float(_e["nextHour"]),
			float(_e["nextHour"]) - _now])
	var _log: VBoxContainer = view.get("hudView").get("hud").get("eventLog")
	print("PROBE log_before=%d" % _log.get_child_count())
	for _step in [1.0, 5.0, 10.0, 20.0, 30.0, 60.0, 120.0, 240.0]:
		_runtime.call("Tick", _now + _step)
		await get_tree().process_frame
		var _last := ""
		if _log.get_child_count() > 0:
			_last = (_log.get_child(_log.get_child_count() - 1) as Label).text
		print("PROBE t+%.0fh log=%d last=%s" % [_step, _log.get_child_count(), _last])
	print("PROBE done")
	get_tree().quit(0)
