extends Node

## 临时探针：雾浓度进编辑器的整条链（面板两格 → world_events.fog → 每片雾摇值 → 推给 shader）。
## 三段取证：
##   A) 随机地图面板的「雾」那一块控件齐全，填的区间能存，存了能读回来，缺段不清控件。
##   B) 排班件给每片雾挂一个落在区间里的浓度；同一个 seed 重开摇出同一个值；别的天气不带上这一项。
##   C) 天气件不再写死 0.62：推给雾层材质的就是这个摇出来的值（× 玩家深浅 × 风淡出）。
## 用法：Godot --headless --path . res://tests/FogDensityProbe.tscn

const PANEL_SCENE := "res://Addons/RandomMapEditor/MapEditorPanel.tscn"
const EVENT_RUNTIME := preload("res://Assets/Scripts/Adventure/WorldEventRuntime.gd")
const WEATHER_LAYER := preload("res://Assets/Scripts/Adventure/WeatherLayer.gd")
const FOG_SHADER := "res://Assets/Resources/Shaders/WeatherFog.gdshader"
const MAP_W := 64
const MAP_H := 64
const TILE := Vector2(176.0, 88.0)
## 一格斜向的世界像素长度，与天气件里那条同值：雾的半径按格数乘它换算。
const CELL_DIAGONAL := 98.39
## 风循环那五段的序号，就是 weather_layer 里 FogPhase 的声明顺序。
## 件里改了顺序而这里没跟着改，c1 的段序断言会当场炸出来。
const PHASE_NAMES := ["CALM", "BLOW", "WAIT_GATHER", "GATHER", "WAIT_BLOW"]
const PHASE_CALM := 0
const PHASE_BLOW := 1
const PHASE_WAIT_GATHER := 2
const PHASE_WAIT_BLOW := 4

var passCount := 0
var fail := 0
var firstFail := ""
var finished := false


func _ready() -> void:
	var _timer := get_tree().create_timer(180.0)
	_timer.timeout.connect(Finish)
	Run.call_deferred()


func Run() -> void:
	if not await Kernel.Boot():
		Check(false, "boot", "Kernel.boot 失败")
		Finish()
		return
	await ProbePanel()
	ProbeSchedule()
	ProbeWeatherLayer()
	ProbeFogWorldAnchor()
	ProbeFogWindCycle()
	Finish()


# ------------------------------------------------------------------ A) 面板

## 面板那一块：控件在不在，默认值，区间填反对调，存→读→存守恒，旧图缺段不动控件。
func ProbePanel() -> void:
	var _host := Control.new()
	_host.size = Vector2(560.0, 900.0)
	add_child(_host)
	var _panel := (load(PANEL_SCENE) as PackedScene).instantiate()
	_host.add_child(_panel)
	# 面板 _ready 会读 current.json 指向的那张图回灌控件，给它几帧。
	for _i in 12:
		await get_tree().process_frame

	var _missing := 0
	for _nodeName in ["FogDensityMin", "FogDensityMax"]:
		if _panel.get_node_or_null("%" + str(_nodeName)) == null:
			_missing += 1
			print("PROBE missing " + str(_nodeName))
	for _decor in ["FogBlock", "FogTitle", "FogNote", "FogDensityRow"]:
		if _panel.get_node_or_null("Layout/Scroll/Box/FogBlock/" + str(_decor)) == null \
				and _panel.get_node_or_null("Layout/Scroll/Box/" + str(_decor)) == null:
			_missing += 1
			print("PROBE missing decor " + str(_decor))
	Check(_missing == 0, "p1ControlsPresent", "缺 %d 个控件" % _missing)

	var _minSpin: SpinBox = _panel.get_node("%FogDensityMin")
	var _maxSpin: SpinBox = _panel.get_node("%FogDensityMax")
	Check(_minSpin.value == 50.0 and _maxSpin.value == 80.0, "p2DefaultWidgets",
		"面板默认两格应为 50 / 80，实际 %s / %s" % [str(_minSpin.value), str(_maxSpin.value)])
	var _defaults: Dictionary = _panel.call("CollectFog")
	Check(absf(float(_defaults.get("densityMin", 0.0)) - 0.5) < 0.001 \
			and absf(float(_defaults.get("densityMax", 0.0)) - 0.8) < 0.001,
		"p3DefaultSaved", "存盘应为 0.5 / 0.8，实际 %s" % Flat(_defaults))
	var _we: Dictionary = _panel.call("CollectWorldEvents")
	Check(_we.get("fog", {}) is Dictionary and not (_we.get("fog", {}) as Dictionary).is_empty(),
		"p4FogInWorldEvents", "world_events 里没有 fog 这一段")

	# 改成 30~90：存盘要跟着走，读回来控件也要跟着走，再存一次必须一模一样。
	_minSpin.value = 30.0
	_maxSpin.value = 90.0
	var _edited: Dictionary = _panel.call("CollectFog")
	Check(absf(float(_edited.get("densityMin", 0.0)) - 0.3) < 0.001 \
			and absf(float(_edited.get("densityMax", 0.0)) - 0.9) < 0.001,
		"p5EditedSaved", "改 30~90 后存盘 %s" % Flat(_edited))
	_panel.call("ApplyFog", _edited)
	Check(_minSpin.value == 30.0 and _maxSpin.value == 90.0, "p6WidgetsReflected",
		"控件没跟着回读的值走：%s / %s" % [str(_minSpin.value), str(_maxSpin.value)])
	var _again: Dictionary = _panel.call("CollectFog")
	Check(Flat(_again) == Flat(_edited), "p7RoundTrip",
		"存→读→存 变了\n     存 %s\n     读 %s" % [Flat(_edited), Flat(_again)])

	# 两格填反：下限填 70，上限填 20，写盘要自己对调成 0.2 / 0.7。
	_minSpin.value = 70.0
	_maxSpin.value = 20.0
	var _swapped: Dictionary = _panel.call("CollectFog")
	Check(absf(float(_swapped.get("densityMin", 0.0)) - 0.2) < 0.001 \
			and absf(float(_swapped.get("densityMax", 0.0)) - 0.7) < 0.001,
		"p8SwapOnSave", "填反没对调：%s" % Flat(_swapped))

	# 缺段（改动之前存的图）不许把控件清空：保持面板当前这组显示值。
	_panel.call("ApplyFog", {})
	var _untouched: Dictionary = _panel.call("CollectFog")
	Check(Flat(_untouched) == Flat(_swapped), "p9EmptyKeepsWidgets",
		"没配 fog 段时把控件也改了：%s" % Flat(_untouched))
	_host.queue_free()
	await get_tree().process_frame


# ------------------------------------------------------------------ B) 排班摇值

## 每片雾一个浓度：摇出来的值必须落在面板区间里；同 seed 重开必须一模一样。
func ProbeSchedule() -> void:
	var _rolled := FogDensityOf(777, {
		ConstDefine.FIELD_FOG_DENSITY_MIN: 0.3,
		ConstDefine.FIELD_FOG_DENSITY_MAX: 0.9,
	})
	Check(_rolled >= 0.3 and _rolled <= 0.9, "s1DensityInRange",
		"区间 0.3~0.9 摇出 %.3f" % _rolled)
	var _sameSeed := FogDensityOf(777, {
		ConstDefine.FIELD_FOG_DENSITY_MIN: 0.3,
		ConstDefine.FIELD_FOG_DENSITY_MAX: 0.9,
	})
	Check(is_equal_approx(_rolled, _sameSeed), "s2SeedReproducible",
		"同 seed 两次摇出 %.3f / %.3f" % [_rolled, _sameSeed])

	# 另一个种子应当摇到别的值（同区间，不同 seed）。
	var _otherSeed := FogDensityOf(4242, {
		ConstDefine.FIELD_FOG_DENSITY_MIN: 0.3,
		ConstDefine.FIELD_FOG_DENSITY_MAX: 0.9,
	})
	Check(_otherSeed >= 0.3 and _otherSeed <= 0.9, "s3OtherSeedInRange",
		"seed 4242 摇出 %.3f" % _otherSeed)

	# 面板没这一段（改动之前存的图）：走与面板默认一致的那组 0.5~0.8。
	var _fallback := FogDensityOf(9001, {})
	Check(_fallback >= 0.5 and _fallback <= 0.8, "s4DefaultRangeWhenMissing",
		"缺 fog 段应落 0.5~0.8，实际 %.3f" % _fallback)

	# 区间存反（旧数据或手改 JSON）：摇值仍要落在小~大之间，不许摇出负的。
	var _reversed := FogDensityOf(555, {
		ConstDefine.FIELD_FOG_DENSITY_MIN: 0.9,
		ConstDefine.FIELD_FOG_DENSITY_MAX: 0.3,
	})
	Check(_reversed >= 0.3 and _reversed <= 0.9, "s5ReversedSection",
		"区间存反应自动对调，实际 %.3f" % _reversed)

	# 别的天气不带上这一项：雪场里不该有 density 键，雾才有。
	var _events := MakeEvents(31, {})
	_events.DebugSetWeather("snow", Vector2i(12, 12))
	var _patches: Array = _events.ActiveWeather()
	var _snow := _patches[0] as Dictionary
	Check(not _snow.has("density"), "s6OtherKindsUnaffected",
		"雪场被带上了浓度：%s" % Flat(_snow))
	# 两片雾先后落地的浓度各摇一次（后一片覆盖前一片，但都必须各自在区间里）。
	var _events2 := MakeEvents(63, {
		ConstDefine.FIELD_FOG_DENSITY_MIN: 0.4,
		ConstDefine.FIELD_FOG_DENSITY_MAX: 0.6,
	})
	_events2.DebugSetWeather("fog", Vector2i(20, 20))
	var _first := float((_events2.ActiveWeather()[0] as Dictionary)["density"])
	_events2.DebugSetWeather("fog", Vector2i(30, 30))
	var _second := float((_events2.ActiveWeather()[0] as Dictionary)["density"])
	Check(_first >= 0.4 and _first <= 0.6 and _second >= 0.4 and _second <= 0.6,
		"s7EachPatchRolls", "两片雾 %.3f / %.3f" % [_first, _second])


# ------------------------------------------------------------------ C) 天气件真链路

## 天气件推给雾层材质的值：等于这片雾摇出来的浓度（玩家在雾心=深浅满档，无风=淡出满档）。
func ProbeWeatherLayer() -> void:
	var _section := {
		ConstDefine.FIELD_FOG_DENSITY_MIN: 0.25,
		ConstDefine.FIELD_FOG_DENSITY_MAX: 0.95,
	}
	var _events := MakeEvents(2024, _section)
	var _cell := Vector2i(30, 30)
	_events.DebugSetWeather("fog", _cell)
	var _rolled := float((_events.ActiveWeather()[0] as Dictionary)["density"])

	var _weather := WEATHER_LAYER.new()
	add_child(_weather)
	var _made := MakeLayers(_weather)
	_weather.BindWorldEvents(_events)
	_weather.ConfigureMap(Vector2(MAP_W * TILE.x, MAP_H * TILE.y), MAP_W, MAP_H, {})
	_weather.UpdateRuntime(_cell)
	for _i in 20:
		_weather.UpdateVisual(0.2)
	var _fogRect := _weather.get("WeatherFog") as ColorRect
	var _fogMat := _fogRect.material as ShaderMaterial
	var _pushed := float(_fogMat.get_shader_parameter("density"))
	Check(_rolled >= 0.25 and _rolled <= 0.95, "w1RolledInRange",
		"区间 0.25~0.95 摇出 %.3f" % _rolled)
	Check(absf(_pushed - _rolled) < 0.002, "w2PushesRolledDensity",
		"摇出 %.3f，推给材质 %.3f" % [_rolled, _pushed])

	# 玩家走出这片雾（半径 8 格，人挪到 (2,2) 早已在外）：雾层要整层关掉，不是留个残值。
	_events.DebugSetWeather("fog", _cell, 8)
	_weather.UpdateRuntime(Vector2i(2, 2))
	for _i in 40:
		_weather.UpdateVisual(0.2)
	Check(not _fogRect.visible, "w3OutsideRangeOff", "雾心 (30,30) 半径 8 格，玩家在 (2,2) 还在画雾")
	for _node in _made:
		_node.queue_free()
	_weather.queue_free()
	# _events 是 RefCounted, 离开作用域自动释放, 不能手动 queue_free.


# ------------------------------------------------------------------ D) 雾贴世界，不贴屏幕

## 雾层收到的范围与换算数必须是世界像素：雾心=雾场格心，半径=格数×一格斜长，
## 羽化按世界像素传（不再乘镜头缩放），originScreen 跟着相机挪。
func ProbeFogWorldAnchor() -> void:
	var _events := MakeEvents(808, {
		ConstDefine.FIELD_FOG_DENSITY_MIN: 0.7,
		ConstDefine.FIELD_FOG_DENSITY_MAX: 0.7,
	})
	var _cell := Vector2i(20, 25)
	_events.DebugSetWeather("fog", _cell, 30)
	var _weather := WEATHER_LAYER.new()
	add_child(_weather)
	var _nodes := MakeLayers(_weather)
	var _mapRoot := _nodes[5] as Node2D
	_weather.BindWorldEvents(_events)
	_weather.ConfigureMap(Vector2(MAP_W * TILE.x, MAP_H * TILE.y), MAP_W, MAP_H, {})
	_mapRoot.position = Vector2(321.0, -77.0)
	_weather.UpdateRuntime(_cell)
	for _i in 10:
		_weather.UpdateVisual(0.2)
	var _material := (_weather.get("WeatherFog") as ColorRect).material as ShaderMaterial
	var _wantCenter := WorldLogic.CellCenter(_cell, MAP_H, TILE)
	var _gotCenter: Vector2 = _material.get_shader_parameter("worldCenter")
	var _gotRadius := float(_material.get_shader_parameter("worldRadius"))
	var _gotSoft := float(_material.get_shader_parameter("worldSoft"))
	var _gotOrigin: Vector2 = _material.get_shader_parameter("originScreen")
	var _gotZoom := float(_material.get_shader_parameter("worldZoom"))
	Check(_gotCenter == _wantCenter, "a1WorldCenter",
		"雾心应为世界像素 %s，实际 %s" % [str(_wantCenter), str(_gotCenter)])
	Check(absf(_gotRadius - 30.0 * CELL_DIAGONAL) < 0.01, "a2RadiusNotZoomed",
		"半径应为世界像素 %.1f，实际 %.1f（等于乘过缩放就说明还在钉屏幕）"
		% [30.0 * CELL_DIAGONAL, _gotRadius])
	Check(absf(_gotSoft - maxf(_gotRadius * 0.22, 90.0)) < 0.01, "a3WorldSoft",
		"羽化边宽 %.1f 对不上 %.1f" % [_gotSoft, maxf(_gotRadius * 0.22, 90.0)])
	Check(_gotOrigin == Vector2(321.0, -77.0) and absf(_gotZoom - 0.5) < 0.0001,
		"a4CameraPushed", "origin=%s zoom=%.3f" % [str(_gotOrigin), _gotZoom])
	# 镜头挪一格：下一个渲染拍要重推 origin，花纹才跟着地形走而不是跟屏幕滑。
	_mapRoot.position = Vector2(500.0, -120.0)
	_weather.UpdateRuntime(_cell)
	for _i in 3:
		_weather.UpdateVisual(0.2)
	_gotOrigin = _material.get_shader_parameter("originScreen")
	Check(_gotOrigin == Vector2(500.0, -120.0), "a5OriginTracksCamera",
		"镜头挪了但 origin 没重推：%s" % str(_gotOrigin))
	for _node in _nodes:
		_node.queue_free()
	_weather.queue_free()
	# _events 是 RefCounted, 离开作用域自动释放, 不能手动 queue_free.


# ------------------------------------------------------------------ E) 起风后雾分段循环

## 风来了雾不再是一次吹散就完事：吹散 → 等一段 → 重聚 → 等一段 → 再吹散。
## 读数走 _fog_phase 与材质里的 density，节拍用固定 0.1 秒一拍推，不等真实时间。
## PHASE_NAMES 的顺序就是 weather_layer 里 FogPhase 的声明顺序，对不上会在这里炸出来。
func ProbeFogWindCycle() -> void:
	var _events := MakeEvents(9090, {
		ConstDefine.FIELD_FOG_DENSITY_MIN: 0.8,
		ConstDefine.FIELD_FOG_DENSITY_MAX: 0.8,
	})
	var _cell := Vector2i(18, 18)
	_events.DebugSetWeather("fog", _cell, 40)
	var _weather := WEATHER_LAYER.new()
	add_child(_weather)
	var _nodes := MakeLayers(_weather)
	_weather.BindWorldEvents(_events)
	_weather.ConfigureMap(Vector2(MAP_W * TILE.x, MAP_H * TILE.y), MAP_W, MAP_H, {})
	# 先在没风下把雾聚满，拿到满档读数。
	_weather.UpdateRuntime(_cell)
	for _i in 20:
		_weather.UpdateVisual(0.2)
	var _material := (_weather.get("WeatherFog") as ColorRect).material as ShaderMaterial
	var _full := float(_material.get_shader_parameter("density"))
	Check(absf(_full - 0.8) < 0.002, "c0CalmFull", "没风时满档读到 %.3f，应 0.800" % _full)

	# 起风：微风钉在玩家脚下（风与雾可以同时在场），0.1 秒一拍推 400 拍 ≈ 现实 40 秒。
	_events.DebugSetWeather("lightWind", _cell)
	var _step := 0.1
	var _seen: Array = []
	var _blows := 0
	var _lastPhase := -1
	var _clearRuns: Array = []
	var _gatherRuns: Array = []
	var _runPhase := -1
	var _runTime := 0.0
	var _clearWorst := 0.0
	var _gatheredWorst := 1.0
	for _i in 400:
		_weather.UpdateRuntime(_cell)
		_weather.UpdateVisual(_step)
		var _phase := int(_weather.get("fogPhase"))
		if _phase != _lastPhase:
			# 换段了：把刚走完那一段的时长结帐，只留第一段来量"等一等"有多久。
			if _runPhase == PHASE_WAIT_GATHER:
				_clearRuns.append(_runTime)
			elif _runPhase == PHASE_WAIT_BLOW:
				_gatherRuns.append(_runTime)
			if _phase == PHASE_BLOW:
				_blows += 1
			if _phase >= 0 and _phase < PHASE_NAMES.size():
				_seen.append(str(PHASE_NAMES[_phase]))
			else:
				_seen.append("未知段 %d" % _phase)
			_lastPhase = _phase
			_runPhase = _phase
			_runTime = 0.0
		_runTime += _step
		var _pushed := float(_material.get_shader_parameter("density"))
		if _phase == PHASE_WAIT_GATHER:
			_clearWorst = maxf(_clearWorst, _pushed)
		elif _phase == PHASE_WAIT_BLOW:
			_gatheredWorst = minf(_gatheredWorst, _pushed)
	print("PROBE cycle sequence %s" % str(_seen))
	print("PROBE cycle clear_runs=%s gather_runs=%s clear_worst=%.3f gathered_worst=%.3f"
		% [Nums(_clearRuns), Nums(_gatherRuns), _clearWorst, _gatheredWorst])
	var _expect: Array = ["BLOW", "WAIT_GATHER", "GATHER", "WAIT_BLOW", "BLOW"]
	var _head := _seen.slice(0, _expect.size())
	Check(_head == _expect, "c1CycleSequence", "前几段 %s，应 %s" % [str(_head), str(_expect)])
	Check(_blows >= 2, "c2BlowedAgain", "40 秒里只吹散了 %d 次" % _blows)
	Check(_clearWorst < 0.02, "c3StaysClearWhileWaiting",
		"散着等重聚那一段还有 %.3f 的浓度" % _clearWorst)
	Check(_gatheredWorst > 0.79, "c4RegatheredToFull",
		"聚满等再吹散那一段读数掉到 %.3f（满档 %.3f）" % [_gatheredWorst, _full])

	# 两段"等一等"各摇 5~10 游戏分钟：按当前昼夜长度折回游戏分钟应该落在这个区间。
	# 只量第一段，后面几轮是同一个区间重摇，混在一起算不出该是多少。
	var _hourSeconds := float(ClockMgr.Instance.HourSeconds())
	var _firstClear := -1.0 if _clearRuns.is_empty() else float(_clearRuns[0])
	var _firstGather := -1.0 if _gatherRuns.is_empty() else float(_gatherRuns[0])
	var _clearMinutes := _firstClear * 60.0 / _hourSeconds
	var _gatherMinutes := _firstGather * 60.0 / _hourSeconds
	print("PROBE clock hour_seconds=%.2f → 等重聚第一段 %.1f 游戏分 / 等再吹散第一段 %.1f 游戏分"
		% [_hourSeconds, _clearMinutes, _gatherMinutes])
	Check(_clearMinutes >= 4.4 and _clearMinutes <= 10.8, "c5WaitIs5To10GameMinutes",
		"散着等重聚第一段 %.2f 现实秒 = %.1f 游戏分（1 游戏小时 = %.2f 现实秒）"
		% [_firstClear, _clearMinutes, _hourSeconds])
	Check(_gatherMinutes >= 4.4 and _gatherMinutes <= 10.8, "c6SecondWaitToo",
		"聚满等再吹散第一段 %.2f 现实秒 = %.1f 游戏分" % [_firstGather, _gatherMinutes])

	# 风散了：退回没风那一档，慢慢聚满并停在那儿，不再抽循环。
	_events.DebugSetWeather("fog", _cell, 40)
	for _i in 120:
		_weather.UpdateRuntime(_cell)
		_weather.UpdateVisual(_step)
	Check(int(_weather.get("fogPhase")) == PHASE_CALM, "c7WindOffCalm",
		"风撤了还没退回没风档：%s" % str(PHASE_NAMES[int(_weather.get("fogPhase"))]))
	Check(absf(float(_material.get_shader_parameter("density")) - _full) < 0.02,
		"c8WindOffSettlesFull", "12 秒后浓度只回到 %.3f（满档 %.3f）"
		% [float(_material.get_shader_parameter("density")), _full])
	for _node in _nodes:
		_node.queue_free()
	_weather.queue_free()
	# _events 是 RefCounted, 离开作用域自动释放, 不能手动 queue_free.


## 建一个排班件，钉一片雾在 (16,16)，读它摇到的浓度，再把件拆掉。
func FogDensityOf(seed: int, fogSection: Dictionary) -> float:
	var _events := MakeEvents(seed, fogSection)
	_events.DebugSetWeather("fog", Vector2i(16, 16))
	var _patch: Dictionary = _events.ActiveWeather()[0]
	var _value := float(_patch["density"])
	# _events 是 RefCounted, 离开作用域自动释放, 不能手动 queue_free.
	return _value


## 起一个只配了 fog 段的排班件：fixed 档 + 空时间轴，不碰时钟，摇值只吃 seed。
func MakeEvents(seed: int, fogSection: Dictionary) -> WorldEventRuntime:
	var _config: Dictionary = {"mode": "fixed", "seed": seed}
	if not fogSection.is_empty():
		_config[ConstDefine.FIELD_FOG] = fogSection
	var _events: WorldEventRuntime = EVENT_RUNTIME.new()
	_events.call("Setup", _config, Callable(self, "ProbePickCell"),
			Callable(self, "ProbePickCell"), Callable(self, "ProbeNoop"))
	return _events


func ProbePickCell(_rng: RandomNumberGenerator) -> Vector2i:
	return Vector2i(16, 16)


func ProbeNoop(_a: Variant = null, _b: Variant = null) -> void:
	pass


## 天气件 setup 要的 stand-in 节点：五层 Rect 全挂真雾 shader，读出来的参数才是真值。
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
		_mapRoot, _mapClip, _objects, Callable(self, "ProbeAlpha"), 0.5, TILE)
	return _nodes


func ProbeAlpha(_texture: Texture2D) -> Image:
	return null


func Nums(values: Array) -> String:
	var _out := ""
	for _value in values:
		_out += "%.2f " % float(_value)
	return _out


func Flat(data: Dictionary) -> String:
	var _keys: Array = data.keys()
	_keys.sort()
	var _out := ""
	for _key in _keys:
		_out += "%s=%s " % [str(_key), str(data[_key])]
	return _out


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("PROBE %s FAIL%s" % [label, "" if detail.is_empty() else ": " + detail])


func Finish() -> void:
	if finished:
		return
	finished = true
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
