extends Node

## 一次性探针：真实等待 35 秒，检查左下角事件框是否出现第一场事件。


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
	var _runtime = view.get("loader").get("_worldEvents")
	var _log: VBoxContainer = view.get("hudView").get("hud").get("eventLog")
	await get_tree().create_timer(0.5).timeout
	var _now := float(_runtime.get("nowHour"))
	var _offsets: Array = []
	for _raw in _runtime.get("weatherPeriods"):
		_offsets.append("W:%s +%.2fh" % [str((_raw as Dictionary)["kind"]),
			float((_raw as Dictionary)["nextHour"]) - _now])
	for _raw in _runtime.get("periods"):
		_offsets.append("D:%s +%.2fh" % [str((_raw as Dictionary)["kind"]),
			float((_raw as Dictionary)["nextHour"]) - _now])
	print("PROBE offsets %s" % ", ".join(_offsets))
	print("PROBE t0 log=%d now=%.2f" % [_log.get_child_count(), _now])
	for _step in [10, 20, 30, 40]:
		await get_tree().create_timer(10.0).timeout
		var _now2 := float(_runtime.get("nowHour"))
		var _last := ""
		if _log.get_child_count() > 0:
			_last = (_log.get_child(_log.get_child_count() - 1) as Label).text
		print("PROBE real=%ds log=%d now=%.2f last=%s" % [
			_step, _log.get_child_count(), _now2, _last])
	# headless 下没有视口纹理（get_texture 本身就是 null）：存图只在有窗口时做，
	# 功能断言不依赖它。
	if DisplayServer.get_name() != "headless":
		var _image := get_viewport().get_texture().get_image()
		if _image != null:
			_image.save_png("res://tests/warmupShot.png")
			print("PROBE saved res://tests/warmupShot.png")
	print("PROBE done")
	get_tree().quit(0)
