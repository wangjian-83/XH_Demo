extends Node

## 一次性探针：量「风值爬升期」的雪横漂，对照「风值稳住后」的横漂。
## 旧版 shader 写的是 TIME×wind：11-05 修复前实测（TIME=60s，风 0→1.5 用 3.8 秒）
##   爬升期 163px/s，稳住 9.7px/s，停风 -168px/s —— TIME 越跑越大，换风就是整片横扫。
## 修复后横漂改为 ∫wind dt（wind_time，由本探针按同样速率积分）：爬升期应≈稳值的一半，
## 停风期应≈稳值的一半且仍为正（只减速，不反向）。
## 运行：Godot_v4.5.2-stable_win64_console.exe --path <项目> res://tests/SnowWindRampProbe.tscn

const VIEW := Vector2i(640, 360)
const IDLE_SEC := 60.0
const WIND_MAX := 1.5
const WIND_RATE := 0.4
const SAMPLE_SEC := 0.04

var vp: SubViewport
var rect: ColorRect
var mat: ShaderMaterial


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	Build()
	await RenderingServer.frame_post_draw
	print("RAMP warming TIME to %.0fs ..." % IDLE_SEC)
	var _waitUntil := Time.get_ticks_msec() + int(IDLE_SEC * 1000.0)
	while Time.get_ticks_msec() < _waitUntil:
		await get_tree().create_timer(5.0).timeout
	await RenderingServer.frame_post_draw
	mat.set_shader_parameter("wind", 0.0)
	await RenderingServer.frame_post_draw

	var _ramp := await MeasureRamp(0.0, WIND_MAX)
	print("RAMP up   drift=%.1fpx/s  (wind 0 -> %.1f over %.1fs)" % [
		_ramp, WIND_MAX, (WIND_MAX - 0.0) / WIND_RATE])
	var _steady := await MeasureSteady(WIND_MAX, 1.2)
	print("RAMP steady drift=%.1fpx/s (wind=%.1f)" % [_steady, WIND_MAX])
	var _down := await MeasureRamp(WIND_MAX, 0.0)
	print("RAMP down drift=%.1fpx/s (wind %.1f -> 0)" % [_down, WIND_MAX])
	print("RAMP ratio  up/steady = %.1fx" % [_ramp / maxf(_steady, 0.1)])
	print("RAMP_DONE")
	get_tree().quit(0)


func MeasureRamp(from: float, to: float) -> float:
	mat.set_shader_parameter("wind", from)
	mat.set_shader_parameter("wind_time", 0.0)
	await RenderingServer.frame_post_draw
	var _wind := from
	var _phase := 0.0
	var _sum := 0.0
	var _dtSum := 0.0
	var _last := Time.get_ticks_msec()
	var _lastSample := _last
	var _prev: PackedFloat32Array = Cols(vp.get_texture().get_image())
	while absf(_wind - to) > 0.001:
		await get_tree().process_frame
		var _now := Time.get_ticks_msec()
		var _dt := maxf(float(_now - _last) / 1000.0, 0.001)
		_last = _now
		_wind = move_toward(_wind, to, WIND_RATE * _dt)
		_phase += _wind * _dt
		mat.set_shader_parameter("wind", _wind)
		mat.set_shader_parameter("wind_time", _phase)
		if _now - _lastSample >= int(SAMPLE_SEC * 1000.0):
			await RenderingServer.frame_post_draw
			var _shot := Time.get_ticks_msec()
			var _cur: PackedFloat32Array = Cols(vp.get_texture().get_image())
			_sum += Peak(_prev, _cur, 120, true)
			_dtSum += maxf(float(_shot - _lastSample) / 1000.0, 0.001)
			_lastSample = _shot
			_prev = _cur
	return _sum / maxf(_dtSum, 0.001)


func MeasureSteady(wind: float, seconds: float) -> float:
	mat.set_shader_parameter("wind", wind)
	mat.set_shader_parameter("wind_time", 0.0)
	await get_tree().create_timer(0.3).timeout
	var _phase := 0.0
	var _sum := 0.0
	var _dtSum := 0.0
	var _prev: PackedFloat32Array = Cols(vp.get_texture().get_image())
	var _last := Time.get_ticks_msec()
	var _until := _last + int(seconds * 1000.0)
	while Time.get_ticks_msec() < _until:
		await get_tree().create_timer(0.25).timeout
		_phase += wind * 0.25
		mat.set_shader_parameter("wind_time", _phase)
		await RenderingServer.frame_post_draw
		var _now := Time.get_ticks_msec()
		var _cur: PackedFloat32Array = Cols(vp.get_texture().get_image())
		_sum += Peak(_prev, _cur, 60, true)
		_dtSum += maxf(float(_now - _last) / 1000.0, 0.001)
		_last = _now
		_prev = _cur
	return _sum / maxf(_dtSum, 0.001)


func Build() -> void:
	vp = SubViewport.new()
	vp.size = VIEW
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var _bg := ColorRect.new()
	_bg.size = Vector2(VIEW)
	_bg.color = Color(0.05, 0.07, 0.12, 1.0)
	vp.add_child(_bg)
	rect = ColorRect.new()
	rect.size = Vector2(VIEW)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat = ShaderMaterial.new()
	mat.shader = load("res://Assets/Resources/Shaders/WeatherSnow.gdshader")
	mat.set_shader_parameter("intensity", 1.0)
	mat.set_shader_parameter("area_on", 1.0)
	mat.set_shader_parameter("area_radius", 99999.0)
	mat.set_shader_parameter("rect_px", Vector2(VIEW))
	mat.set_shader_parameter("wind_dir", -1.0)
	mat.set_shader_parameter("wind", 0.0)
	rect.material = mat
	vp.add_child(rect)


func Cols(img: Image) -> PackedFloat32Array:
	var _w := img.get_width()
	var _ht := img.get_height()
	var _data = img.GetData()
	var _cols := PackedFloat32Array()
	_cols.resize(_w)
	for _y in _ht:
		var _base := _y * _w
		for _x in _w:
			_cols[_x] += float(_data[(_base + _x) * 4 + 1])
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
