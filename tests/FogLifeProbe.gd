extends Node

## 临时测量探针（不断言，只报数）：一片雾到底活多久，走穿要多久，有风时满档占多少时间。
## 用法：Godot --headless --path . res://tests/FogLifeProbe.tscn

const EVENT_RUNTIME := preload("res://Assets/Scripts/Adventure/WorldEventRuntime.gd")
const WEATHER_LAYER := preload("res://Assets/Scripts/Adventure/WeatherLayer.gd")
const FOG_SHADER := "res://Assets/Resources/Shaders/WeatherFog.gdshader"
const MAP_INDEX := ConstDefine.MAP_INDEX_PATH
const MAP_DOC := preload("res://Assets/Scripts/Adventure/MapDocument.gd")
const CELL_DIAGONAL := 98.39
const CAMERA_ZOOM := 0.5
const MAP_W := 256
const MAP_H := 256
const TILE := Vector2(176.0, 88.0)
const STEP := 1.0 / 60.0


func _ready() -> void:
	var _timer := get_tree().create_timer(180.0)
	_timer.timeout.connect(Done)
	Run.call_deferred()


func Run() -> void:
	if not await Kernel.Boot():
		print("MEASURE boot 失败")
		Done()
		return
	var _hourSeconds := float(ClockMgr.Instance.HourSeconds())
	var _config: Dictionary = EVENT_RUNTIME.LoadConfig()
	var _events: WorldEventRuntime = EVENT_RUNTIME.new()
	_events.call("Setup", _config, Callable(self, "Pick"), Callable(self, "Pick"),
		Callable(self, "Noop"))
	var _periods: Array = _events.get("weatherPeriods")
	var _fog: Dictionary = {}
	for _raw in _periods:
		if str((_raw as Dictionary)["kind"]) == "fog":
			_fog = _raw
	if _fog.is_empty():
		print("MEASURE 这张图没排到雾：mode=%s pool=%s" % [str(_config.get("mode")),
			str((_config.get("randomParams", {}) as Dictionary).get("weatherPool", []))])
	else:
		var _radiusPx := float(_fog["radius"]) * CELL_DIAGONAL
		print("MEASURE mode=%s seed=%s hour_seconds=%.2f" % [str(_config.get("mode")),
			str(_config.get("seed")), _hourSeconds])
		print("MEASURE 雾这档：间隔 %.2f 游戏小时（%.1f 现实秒）· 摇出持续 %.1f（雾读作现实分钟）· 半径 %.0f 格 = %.0f 世界像素"
			% [float(_fog["intervalHours"]), float(_fog["intervalHours"]) * _hourSeconds,
				float(_fog["durationHours"]), float(_fog["radius"]), _radiusPx])
		# 落一片真雾，读它自己算出来的到期点，看真活多久。
		_events.call("DebugSetWeather", "fog", Vector2i(16, 16), int(_fog["radius"]),
			float(_fog["durationHours"]))
		var _spawned: Dictionary = (_events.call("ActiveWeather") as Array)[0]
		var _liveSeconds := (float(_spawned["until"]) - float(_events.get("NowHour"))) * _hourSeconds
		# 角色跑速 = 角色速度点 × 换算系数 × 地图倍率, 与 WorldLoader.RefreshHeroSpeedPx 同口径.
		var _points := 0.0
		if MetaMgr.IsLive():
			var _id := str(MetaMgr.Instance.CaptainId())
			if not _id.is_empty():
				_points = float(MetaMgr.Instance.HeroSpeedPoints(_id))
		# 没挂养成服务时按剑客基准 20 点兜底.
		if _points <= 0.0:
			_points = 20.0
		var _doc := MAP_DOC.new()
		var _speedScale := 1.0
		if _doc.Open(MAP_INDEX):
			_speedScale = float(_doc.Tuning().get(ConstDefine.FIELD_HERO_SPEED, 1.0))
		var _heroSpeed := _points * ConstDefine.WORLD_PX_PER_SPEED * _speedScale
		var _worldSpeed := _heroSpeed / CAMERA_ZOOM
		print("MEASURE 一片雾从生到灭 = %.1f 现实秒（%.2f 现实分钟）" % [_liveSeconds, _liveSeconds / 60.0])
		print("MEASURE 走穿这片雾：直径 %.0f 世界像素 ÷ 移速 %.0f 世界像素每秒（面板 %s 屏像素/秒 ÷ 缩放 %.2f）= %.1f 秒；从雾心走到边上 %.1f 秒"
			% [_radiusPx * 2.0, _worldSpeed, str(_heroSpeed), CAMERA_ZOOM,
				_radiusPx * 2.0 / _worldSpeed, _radiusPx / _worldSpeed])
	# _events 是 RefCounted, 离开作用域自动释放, 不能手动 free.
	MeasureCycle(_hourSeconds)
	Done()


## 风吹循环实测：满档，半淡，全空各占多少；一轮多长；顺便报一下重聚要几秒。
func MeasureCycle(hourSeconds: float) -> void:
	var _events: WorldEventRuntime = EVENT_RUNTIME.new()
	_events.call("Setup", {"mode": "fixed", "seed": 12345,
		ConstDefine.FIELD_FOG: {
			ConstDefine.FIELD_FOG_DENSITY_MIN: 0.8,
			ConstDefine.FIELD_FOG_DENSITY_MAX: 0.8,
		}}, Callable(self, "Pick"), Callable(self, "Pick"), Callable(self, "Noop"))
	var _cell := Vector2i(18, 18)
	_events.DebugSetWeather("fog", _cell, 40, 9999.0)
	_events.DebugSetWeather("lightWind", _cell, 40, 9999.0)
	var _weather := WEATHER_LAYER.new()
	add_child(_weather)
	var _nodes := MakeLayers(_weather)
	_weather.BindWorldEvents(_events)
	_weather.ConfigureMap(Vector2(MAP_W * TILE.x, MAP_H * TILE.y), MAP_W, MAP_H, {})
	_weather.UpdateRuntime(_cell)
	for _i in 20:
		_weather.UpdateVisual(0.2)
	var _material := (_weather.get("WeatherFog") as ColorRect).material as ShaderMaterial
	var _full := float(_material.get_shader_parameter("density"))
	# 起风，跑 120 现实秒。
	_events.DebugSetWeather("lightWind", _cell, 40, 9999.0)
	var _clearTime := 0.0
	var _midTime := 0.0
	var _fullTime := 0.0
	var _blowStarts := 0
	var _lastPhase := -1
	var _gatherSeconds := -1.0
	var _gatherClock := 0.0
	var _inGather := false
	for _i in int(120.0 / STEP):
		_weather.UpdateRuntime(_cell)
		_weather.UpdateVisual(STEP)
		var _phase := int(_weather.get("fogPhase"))
		var _pushed := float(_material.get_shader_parameter("density"))
		if _pushed >= _full * 0.9:
			_fullTime += STEP
		elif _pushed <= _full * 0.05:
			_clearTime += STEP
		else:
			_midTime += STEP
		if _phase == 1 and _lastPhase != 1:
			_blowStarts += 1
		if _phase == 3 and not _inGather:
			_inGather = true
			_gatherClock = 0.0
		if _phase == 3:
			_gatherClock += STEP
		elif _inGather:
			_inGather = false
			if _gatherSeconds < 0.0:
				_gatherSeconds = _gatherClock
		_lastPhase = _phase
	var _cycle := 120.0 / maxf(float(_blowStarts - 1), 1.0)
	print("MEASURE 有风 120 现实秒里：满档 %.1f 秒（%.0f%%）· 半淡 %.1f 秒（%.0f%%）· 全空 %.1f 秒（%.0f%%）"
		% [_fullTime, _fullTime / 120.0 * 100.0, _midTime, _midTime / 120.0 * 100.0,
			_clearTime, _clearTime / 120.0 * 100.0])
	print("MEASURE 一轮（散→等→聚→等→再散）约 %.1f 秒；第一次重聚走满 %.2f 秒；1 游戏小时 = %.2f 现实秒"
		% [_cycle, _gatherSeconds, hourSeconds])
	for _node in _nodes:
		_node.free()
	_weather.free()
	# _events 是 RefCounted, 离开作用域自动释放, 不能手动 free.


func Pick(_rng: RandomNumberGenerator) -> Vector2i:
	return Vector2i(18, 18)


func Noop(_a: Variant = null, _b: Variant = null) -> void:
	pass


## 天气件 setup 要的 stand-in 节点，和 _fog_density_probe 那份同一套路子。
func MakeLayers(weather: Node) -> Array:
	var _shader := load(FOG_SHADER)
	var _nodes: Array = []
	var _layers: Array = []
	for _i in 5:
		var _layer := ColorRect.new()
		_layer.size = Vector2(1280.0, 720.0)
		var _material := ShaderMaterial.new()
		_material.shader = _shader
		_layer.material = _material
		_layers.append(_layer)
		_nodes.append(_layer)
	var _mapRoot := Node2D.new()
	var _mapClip := Control.new()
	var _objects := Node2D.new()
	add_child(_mapRoot)
	add_child(_mapClip)
	add_child(_objects)
	_nodes.append(_mapRoot)
	_nodes.append(_mapClip)
	_nodes.append(_objects)
	weather.call("Setup", _layers[0], _layers[1], _layers[2], _layers[3], _layers[4],
		_mapRoot, _mapClip, _objects, Callable(self, "Alpha"), CAMERA_ZOOM, TILE)
	return _nodes


func Alpha(_texture: Texture2D) -> Image:
	return null


func Done() -> void:
	print("MEASURE_DONE")
	get_tree().quit(0)
