extends Node

## 风对雾，云的影响量测：雾浓度淡出/恢复曲线 + 云生成间隔。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/WindFogProbe.tscn


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/windFogProbeSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "windFogProbeSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		print("WFP boot failed")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view := _packed.instantiate()
	_host.add_child(_view)
	var _deadline := Time.get_ticks_msec() + 60000
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if not bool(_view.get("loaded")):
		print("WFP world not loaded")
		get_tree().quit(1)
		return

	var _fog: ColorRect = _view.get("WeatherFog")
	var _fogMaterial := _fog.material as ShaderMaterial

	_view.get("_env").call("SetWeather", &"fog")
	await get_tree().create_timer(0.4).timeout
	print("WFP fog density initial = %.3f" % float(_fogMaterial.get_shader_parameter("density")))

	_view.get("_env").call("ToggleWind")
	for _step in [0.3, 0.6, 1.0, 1.5, 2.5]:
		await get_tree().create_timer(_step).timeout
		print("WFP wind_on  density = %.3f" % float(_fogMaterial.get_shader_parameter("density")))

	_view.get("_env").call("ToggleWind")
	for _step in [1.0, 2.0, 3.0, 4.0]:
		await get_tree().create_timer(_step).timeout
		print("WFP wind_off density = %.3f" % float(_fogMaterial.get_shader_parameter("density")))

	var _cloud: ColorRect = _view.get("WeatherCloud")
	_cloud.visible = true
	# 云生成逻辑搬进了天气件（10.2）：探针改从视图拿 weather_layer 引用再戳它。
	var _weather = _view.get("WeatherLayer")
	for _i in 6:
		_weather.set("cloudSpawnTimer", 0.0)
		_weather.call("UpdateClouds", 0.016)
		print("WFP cloud spawn interval = %.2f" % float(_weather.get("cloudSpawnTimer")))

	print("WFP_DONE")
	get_tree().quit(0)
