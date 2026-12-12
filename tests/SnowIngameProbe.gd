extends Node

## 一次性探针：在世界运行时里放一片雪 + 一档风，读回雪 shader 实际拿到的 wind/wind_time，
## 确认世界侧的风程增速等于平滑风值（起风/停风只改速度，不会借 TIME 放大成横扫）。
## 直接往排班件的 active_weather() 里塞条目：debug_set_weather 在无头起世界时 _now_hour 还是 0，
## 条目会在第一次 tick 被当成过期清掉（探针环境问题，不是产品行为）。
## 运行：Godot_v4.5.2-stable_win64_console.exe --path <项目> res://tests/SnowIngameProbe.tscn

const VIEW := Vector2i(1280, 720)
## 屏上漂移的采样窗口：避开左侧测试列、顶栏、底栏和小地图。
const CROP := Rect2i(200, 80, 800, 520)

var host: Control
var view: Control
var snow: ColorRect
var mat: ShaderMaterial
var weather


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/snowIngameSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "snowIngameSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		print("SNOWP boot failed")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	host = Control.new()
	host.size = Vector2(VIEW)
	get_tree().root.add_child(host)
	view = _packed.instantiate()
	host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 60000
	while not bool(view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if not bool(view.get("loaded")):
		print("SNOWP world not loaded")
		get_tree().quit(1)
		return
	print("SNOWP viewport = %s view = %s" % [
		str(view.get_viewport().get_visible_rect().size), str(view.size)])

	snow = view.get("WeatherSnow")
	mat = snow.material as ShaderMaterial
	weather = view.get("WeatherLayer")
	var _events = view.get("loader").get("_worldEvents")
	var _hero: Vector2i = view.get("heroView").get("_heroCell")
	var _eventList: Array = _events.ActiveWeather()
	_eventList.clear()
	_eventList.append({"kind": "snow", "cell": _hero, "radius": 60, "until": 99999.0})
	_eventList.append({"kind": "lightWind", "cell": _hero, "radius": 60, "until": 99999.0})
	weather.call("UpdateRuntime", _hero)
	weather.call("UpdateVisual", 0.016)

	SetWorldVisible(false)
	await RenderingServer.frame_post_draw
	await get_tree().create_timer(1.0).timeout
	PrintState("RAMP")
	var _rampRate := await WindTimeRate(0.4)
	print("SNOWP ramp d(wind_time)/dt=%.2f/s（应≈当前 wind）" % _rampRate)

	await get_tree().create_timer(2.6).timeout
	PrintState("STEADY")
	var _steadyRate := await WindTimeRate(0.4)
	print("SNOWP steady d(wind_time)/dt=%.2f/s（wind=1.5 时应≈1.5，风程不再借 TIME 放大）" % _steadyRate)
	print("SNOWP snow origin=%s map_root=%s" % [
		str(mat.get_shader_parameter("map_screen_origin")),
		str((view.get("MapRoot") as Node2D).position)])
	var _drift := await ScreenDrift(3.0)
	print("SNOWP screen drift=%.1fpx/s（wind=1.5、系数 0.016 → 约 30.7px/s）" % _drift)
	var _img := get_viewport().get_texture().get_image()
	_img.save_png("user://snowIngameSteady.png")
	print("SNOWP_DONE")
	get_tree().quit(0)


## 屏上横漂：裁掉 HUD 区域，列亮度曲线找平移，3 秒基线足够大、能压过雪摆噪声。
func ScreenDrift(seconds: float) -> float:
	var _prev := Cols(get_viewport().get_texture().get_image())
	var _t0 := Time.get_ticks_msec()
	await get_tree().create_timer(seconds).timeout
	await RenderingServer.frame_post_draw
	var _cur := Cols(get_viewport().get_texture().get_image())
	var _dt := maxf(float(Time.get_ticks_msec() - _t0) / 1000.0, 0.001)
	return Peak(_prev, _cur, 150, true) / _dt


func Cols(img: Image) -> PackedFloat32Array:
	var _data = img.GetData()
	var _cols := PackedFloat32Array()
	_cols.resize(CROP.size.x)
	for _y in range(CROP.position.y, CROP.position.y + CROP.size.y):
		var _base := _y * img.get_width()
		for _x in range(CROP.position.x, CROP.position.x + CROP.size.x):
			_cols[_x - CROP.position.x] += float(_data[(_base + _x) * 4 + 1])
	return _cols


func Peak(a: PackedFloat32Array, b: PackedFloat32Array, limit: int, signed: bool) -> float:
	var _n := mini(a.size(), b.size())
	var _best := 0
	var _bestCost := INF
	var _limitEff := mini(limit, _n - 1)
	var _dirs: Array[int] = [1]
	if signed:
		_dirs.append(-1)
	for _mag in range(0, _limitEff + 1):
		for _dir in _dirs:
			if _mag == 0 and _dir < 0:
				continue
			var _shift: int = _mag * _dir
			var _cost := Cost(a, b, _shift)
			if _cost < _bestCost - 1e-9:
				_bestCost = _cost
				_best = _shift
	var _left := Cost(a, b, _best - 1) if absi(_best - 1) <= _limitEff else _bestCost
	var _right := Cost(a, b, _best + 1) if absi(_best + 1) <= _limitEff else _bestCost
	var _denom := _left - 2.0 * _bestCost + _right
	if _denom <= 1e-9:
		return float(_best)
	return float(_best) + clampf(0.5 * (_left - _right) / _denom, -0.5, 0.5)


func Cost(a: PackedFloat32Array, b: PackedFloat32Array, shift: int) -> float:
	var _n := mini(a.size(), b.size())
	var _cost := 0.0
	var _count := 0
	for _i in range(_n - absi(shift)):
		_cost += absf(a[_i + maxi(shift, 0)] - b[_i + maxi(-shift, 0)])
		_count += 1
	return _cost / float(maxi(_count, 1))


## 雪在屏上的位移 = wind_time × 0.010 屏宽（shader 侧已由 _snow_wind_probe 量过），
## 世界侧只要确认 wind_time 的增速等于当前平滑风值即可：起风/停风只改速度，不回绕、不跳。
func WindTimeRate(seconds: float) -> float:
	var _a := float(mat.get_shader_parameter("wind_time"))
	var _t0 := Time.get_ticks_msec()
	await get_tree().create_timer(seconds).timeout
	var _b := float(mat.get_shader_parameter("wind_time"))
	var _dt := maxf(float(Time.get_ticks_msec() - _t0) / 1000.0, 0.001)
	if _b < _a:
		print("SNOWP WARN wind_time 回退了：%.3f -> %.3f" % [_a, _b])
	return (_b - _a) / _dt


func PrintState(tag: String) -> void:
	print("SNOWP %s snow_vis=%s area=%s wind=%.3f wind_time=%.3f" % [
		tag, str(snow.visible), str(mat.get_shader_parameter("area_on")),
		float(mat.get_shader_parameter("wind")),
		float(mat.get_shader_parameter("wind_time"))])


func SetWorldVisible(on: bool) -> void:
	for _path in ["MapClip", "HUD"]:
		var _node := view.get_node_or_null(_path)
		if _node is CanvasLayer:
			(_node as CanvasLayer).visible = on
		elif _node is CanvasItem:
			(_node as CanvasItem).visible = on

