extends Node

## 一次性探针：真实时钟驱动下的世界事件（不手动 tick），验证排班会自己触发。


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
	await get_tree().create_timer(0.5).timeout
	var _runtime = view.get("loader").get("_worldEvents")
	var _log: VBoxContainer = view.get("hudView").get("hud").get("eventLog")
	var _now0 := float(_runtime.get("nowHour"))
	await get_tree().create_timer(2.0).timeout
	var _now1 := float(_runtime.get("nowHour"))
	print("PROBE now0=%.3f now1=%.3f delta=%.3f log=%d" % [
		_now0, _now1, _now1 - _now0, _log.get_child_count()])
	# 把第一条天气和第一条天灾的排班拨到 1 秒后，看真实时钟 tick 会不会自己触发。
	var _weatherPeriods: Array = _runtime.get("weatherPeriods")
	var _periods: Array = _runtime.get("periods")
	if not _weatherPeriods.is_empty():
		(_weatherPeriods[0] as Dictionary)["nextHour"] = _now1 + 0.02
	if not _periods.is_empty():
		(_periods[0] as Dictionary)["nextHour"] = _now1 + 0.04
	var _before := _log.get_child_count()
	await get_tree().create_timer(3.0).timeout
	print("PROBE fired=%d log=%d" % [_log.get_child_count() - _before, _log.get_child_count()])
	for _i in range(maxi(_log.get_child_count() - 3, 0), _log.get_child_count()):
		print("PROBE line=%s" % (_log.get_child(_i) as Label).text)
	print("PROBE done")
	get_tree().quit(0)
