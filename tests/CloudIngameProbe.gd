extends Node

## 一次性探针：世界运行时点「云」，等云出生后抓一张带地图的截图，看云影在真实地形上的样子。
## 运行：Godot_v4.5.2-stable_win64_console.exe --path <项目> res://tests/CloudIngameProbe.tscn

const VIEW := Vector2i(1280, 720)
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/cloudIngameSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "cloudIngameSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		print("CLOUDGAME boot failed")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(VIEW)
	get_tree().root.add_child(_host)
	var _view := _packed.instantiate()
	_host.add_child(_view)
	var _deadline := Time.get_ticks_msec() + 60000
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if not bool(_view.get("loaded")):
		print("CLOUDGAME world not loaded")
		get_tree().quit(1)
		return

	# 直接塞排班表：无头起世界时 _now_hour 还是 0，debug_set_weather 的条目会在第一次 tick 被清掉。
	var _weather = _view.get("WeatherLayer")
	var _events = _view.get("loader").get("_worldEvents")
	var _hero: Vector2i = _view.get("heroView").get("_heroCell")
	var _eventList: Array = _events.ActiveWeather()
	_eventList.clear()
	_eventList.append({"kind": "cloud", "cell": _hero, "radius": 50, "until": 99999.0})
	_weather.call("UpdateRuntime", _hero)
	_weather.call("UpdateVisual", 0.016)
	await get_tree().create_timer(20.0).timeout
	await RenderingServer.frame_post_draw
	var _cloud: ColorRect = _weather.get("WeatherCloud")
	var _slots: PackedVector4Array = _weather.get("cloudSlots")
	var _active := 0
	for _i in _slots.size():
		if _slots[_i].z > 0.0:
			_active += 1
	var _kinds: Array = []
	for _raw in _events.ActiveWeather():
		_kinds.append(str((_raw as Dictionary).get("kind", "?")))
	print("CLOUDGAME visible=%s size=%s slots=%d events=%s effects=%s targets=%s area=%s map_root=%s" % [
		str(_cloud.visible), str(_cloud.size), _active, str(_kinds),
		str((_weather.get("weatherEffects") as Dictionary).keys()),
		str((_weather.get("weatherTargets") as Dictionary).keys()),
		str(_weather.get("cloudArea")), str((_view.get("MapRoot") as Node2D).position)])
	var _mat := _cloud.material as ShaderMaterial
	print("CLOUDGAME atlas=%s slots=%s uniforms=%s/%s/%s" % [
		str(_mat.get_shader_parameter("cloud_atlas") != null), str(_slots),
		str(_mat.get_shader_parameter("cloud0")), str(_mat.get_shader_parameter("cloud1")),
		str(_mat.get_shader_parameter("cloud2"))])
	var _hud := _view.get_node_or_null("HUD") as CanvasLayer
	if _hud != null:
		_hud.visible = false
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://cloudIngame.png")
	# 固定一朵在屏幕正中，停掉视图的云位移，只留 shader 的形变，隔 5 秒再抓一帧对比形状。
	var _centerWorld: Vector2 = (Vector2(640, 360) - (_view.get("MapRoot") as Node2D).position) / 0.5
	_slots[0] = Vector4(_centerWorld.x, _centerWorld.y, 300.0, 0.55)
	_slots[1] = Vector4.ZERO
	_slots[2] = Vector4.ZERO
	_weather.set("cloudSlots", _slots)
	_mat.set_shader_parameter("cloud0", _slots[0])
	_mat.set_shader_parameter("cloud1", Vector4.ZERO)
	_mat.set_shader_parameter("cloud2", Vector4.ZERO)
	_view.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(5.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://cloudIngame2.png")
	print("CLOUDGAME_DONE")
	get_tree().quit(0)
