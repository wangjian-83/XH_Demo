extends Node

## 一次性探针：昼夜时长改短后，小时换算，天气时长和时钟走速是否一致。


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
	await get_tree().process_frame
	var _clock = view.get("loader").get("_clock")
	var _hourSeconds := float(_clock.HourSeconds())
	print("PROBE day_min=%.1f night_min=%.1f hour_seconds=%.2f night_hour=%.2f" % [
		_clock.dayMinutes, _clock.nightMinutes, _hourSeconds, _clock.nightHour])
	var _runtime = view.get("loader").get("_worldEvents")
	print("PROBE runtime_hour=%.2f five_minutes=%.3f game_hours" % [
		float(_runtime.call("SecondsPerGameHour")),
		float(_runtime.call("MinutesToHours", 5))])
	var _hours0 := float(view.call("GameHours"))
	await get_tree().create_timer(3.0).timeout
	var _hours1 := float(view.call("GameHours"))
	print("PROBE clock_delta=%.3f game_hours in 3s (expect ~0.200)" % (_hours1 - _hours0))
	var _map: Dictionary = view.get("loader").get("map")
	var _hero: Vector2i = view.get("heroView").get("_heroCell")
	var _w := int(view.get("loader").get("_mapW"))
	var _h := int(view.get("loader").get("_mapH"))
	var _specs: Dictionary = view.get("loader").get("objectStream")._specs()
	var _target := Vector2i(-1, -1)
	for _i in range(8000):
		var _c := Vector2i(randi_range(0, _w - 1), randi_range(0, _h - 1))
		if Vector2(_c - _hero).length() < 20.0:
			continue
		if WorldLogic.TerrainAt(_map, _c) != AdventureModelDefine.FOREST:
			continue
		if (_specs.get(_c, []) as Array).is_empty():
			continue
		_target = _c
		break
	if _target.x >= 0:
		view.get("_env").call("TriggerDisasterAt", &"typhoon", _target, 3)
	await get_tree().process_frame
	var _disasters: Array = view.get("_env").call("Disasters")
	if _disasters.is_empty():
		print("PROBE no typhoon")
	else:
		var _d: Dictionary = _disasters.back()
		var _hoursLeft := float(_d["untilHour"]) - float(view.call("GameHours"))
		print("PROBE typhoon_hours=%.2f real_seconds=%.1f" % [
			_hoursLeft, _hoursLeft * _hourSeconds])
	var _cell: Vector2i = view.get("_env").call("PickWeatherCell", RandomNumberGenerator.new())
	var _hour := float(view.call("GameHours"))
	_runtime.call("SpawnWeather", "lightRain", _cell, 30, 6.0, _hour)
	var _weather: Array = _runtime.ActiveWeather()
	var _until := -1.0
	for _raw in _weather:
		if str((_raw as Dictionary)["kind"]) == "lightRain":
			_until = float((_raw as Dictionary)["until"])
	print("PROBE weather_hours=%.2f real_seconds=%.1f" % [
		_until - _hour, (_until - _hour) * _hourSeconds])
	print("PROBE done")
	get_tree().quit(0)
