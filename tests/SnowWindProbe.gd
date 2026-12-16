extends Node

## 一次性探针：给 weather_snow.gdshader 的"风"拍证据（11-02 口径：风只轻微吹动雪）。
## 独立 SubViewport 里只放一片雪，不挂世界，免得天气运行时每拍把风值清回 0。
## 输出 wind=0/1/2 三张截图 + 三组量化：
##  1) 形态各向异性：雪片不该被风扯成横条，风 2 与风 0 的横纵亮对比例必须接近；
##  2) 横向漂移：列亮度曲线一维相关找平移，按实测间隔折算成 px/s，风大才微增；
##  3) 下坠速度：行亮度曲线对水平平移不变，只随垂直运动变化，同样用相关找平移。
##     行剖面近似以雪格为周期（约 15 px），相关的真峰会在 ±周期附近重影：位移 3.4 px
##     既能对上 +3.4 也能对上 -12。所以纵向只在半个周期内搜，并允许双向，
##     取"最小位移"的那个峰——0.15 秒内雪只落几像素，大位移一定是重影。
## 所有量都按实测 dt 归一，因为 frame_post_draw 的耗时不可控，名义等待不成立。
## 需要真实窗口（GL），headless 拿不到画面。

const VIEW := Vector2i(640, 360)
const WIND_STEPS := [0.0, 1.0, 2.0]
const WAIT_SEC := 0.15
const SAMPLES := 3
const DRIFT_FRAMES := 24
const SHIFT_MIN := 0
const SHIFT_MAX := 90
const DRIFT_STEP_MAX := 6
const FALL_SEARCH := 7

var vp: SubViewport
var rect: ColorRect


func _ready() -> void:
	Build()
	await RenderingServer.frame_post_draw
	var _report := []
	for _wind in WIND_STEPS:
		_report.append(await Measure(float(_wind)))
	for _row in _report:
		print("PROBE wind=%.1f dt=%.3f shape(H/V)=%.3f drift=%.0fpx/s fall=%.0fpx/s" % [
			float(_row["wind"]), float(_row["dt"]), float(_row["shape"]),
			float(_row["drift"]), float(_row["fall"])])
	var _shape0: float = _report[0]["shape"]
	var _shape2: float = _report[2]["shape"]
	var _drift0: float = _report[0]["drift"]
	var _drift2: float = _report[2]["drift"]
	var _fall0: float = _report[0]["fall"]
	var _fall2: float = _report[2]["fall"]
	# 形态：风 2 与风 0 的横纵比例必须接近（不许被拉成横条）。
	print("PROBE %s shape    %.3f -> %.3f (须接近，禁用横条)" % [
		"PASS" if absf(_shape2 - _shape0) <= _shape0 * 0.20 + 0.05 else "FAIL", _shape0, _shape2])
	# 横漂：风 2 要比风 0 明显更快，但仍慢于下坠（"吹偏"，不是横刮）。
	# 风 0 的 2 px/s 是量化底噪，所以给 +4 的下限。
	print("PROBE %s drift_x  %.0f -> %.0f px/s (须大于0，且仍慢于下坠)" % [
		"PASS" if _drift2 > _drift0 + 4.0 and _drift2 < _fall0 * 0.9 else "FAIL", _drift0, _drift2])
	# 下坠：风不许改变下坠速度（旧版乘了 1+wind*0.35）。
	print("PROBE %s fall_y   %.0f -> %.0f px/s (须不变)" % [
		"PASS" if _fall2 <= _fall0 * 1.15 and _fall2 >= _fall0 * 0.85 else "FAIL", _fall0, _fall2])
	# 定性判据：横漂仍小于下坠，画面上是"斜一点"而不是横飞。
	print("PROBE %s ratio    drift/fall = %.2f (风2)" % [
		"PASS" if _drift2 / maxf(_fall2, 1.0) < 0.9 else "FAIL", _drift2 / maxf(_fall2, 1.0)])
	await AnchorCheck()
	get_tree().quit(0)


## 世界锚定：把屏幕原点右移 120，雪格应整体左移同样的 120（同一帧内没有别的运动）。
func AnchorCheck() -> void:
	var _mat := rect.material as ShaderMaterial
	_mat.set_shader_parameter("wind", 0.0)
	_mat.set_shader_parameter("wind_time", 0.0)
	_mat.set_shader_parameter("map_screen_origin", Vector2.ZERO)
	await RenderingServer.frame_post_draw
	var _a: PackedFloat32Array = Profile(vp.get_texture().get_image())[0]
	_mat.set_shader_parameter("map_screen_origin", Vector2(120.0, 0.0))
	await RenderingServer.frame_post_draw
	var _b: PackedFloat32Array = Profile(vp.get_texture().get_image())[0]
	var _shift := Peak(_a, _b, 160, true)
	print("PROBE %s anchor shift=%.1fpx（原点右移 120，雪格应左移 120）" % [
		"PASS" if absf(_shift + 120.0) <= 5.0 else "FAIL", _shift])


## 两个量各自的基线要分开选，否则一维相关都会被周期重影骗：
##   横向雪格周期约 27 像素，风=2 时 0.15 秒能漂 14 像素，越过半个周期，
##   相关会把位移读成"周期减位移"（实测偏高约一倍）。所以横向逐帧累加：
##   每帧只动 1 到 2 像素，永远在半周期内，再把亚像素位移和 dt 各自求和后相除。
##   纵向每帧只落 0.3 到 0.6 像素，噪声占比太高，所以留 0.15 秒的长基线。
func Measure(wind: float) -> Dictionary:
	var _shot := await Shot(wind)
	_shot.save_png("user://snow_wind_%d.png" % int(wind))
	var _shape := ShapeRatio(_shot)
	var _shiftSum := 0.0
	var _driftDt := 0.0
	var _mat := rect.material as ShaderMaterial
	# 横向位移改成 ∫wind dt（shader 的 wind_time），探针按 wind 恒定的速率自己积：
	# 每帧只推进 wind×dt，和稳风时旧的 TIME×wind 速度一致。
	_mat.set_shader_parameter("wind_time", 0.0)
	await RenderingServer.frame_post_draw
	var _phase := 0.0
	var _prev: PackedFloat32Array = Profile(vp.get_texture().get_image())[0]
	var _tPrev := Time.get_ticks_msec()
	for _i in range(DRIFT_FRAMES):
		await get_tree().process_frame
		var _tNow := Time.get_ticks_msec()
		var _dt := maxf(float(_tNow - _tPrev) / 1000.0, 0.001)
		_tPrev = _tNow
		_phase += float(wind) * _dt
		_mat.set_shader_parameter("wind_time", _phase)
		await RenderingServer.frame_post_draw
		var _cur: PackedFloat32Array = Profile(vp.get_texture().get_image())[0]
		_shiftSum += Peak(_prev, _cur, DRIFT_STEP_MAX, true)
		_driftDt += _dt
		_prev = _cur
	var _fallSum := 0.0
	var _fallDt := 0.0
	for _i in range(SAMPLES):
		var _tA := Time.get_ticks_msec()
		var _profA: Array = Profile(vp.get_texture().get_image())
		await get_tree().create_timer(WAIT_SEC).timeout
		await RenderingServer.frame_post_draw
		var _dt := maxf(float(Time.get_ticks_msec() - _tA) / 1000.0, 0.01)
		var _profB: Array = Profile(vp.get_texture().get_image())
		_fallSum += absf(Peak(_profA[1], _profB[1], FALL_SEARCH, true)) / _dt
		_fallDt += _dt
	return {
		"wind": wind,
		"shape": _shape,
		"drift": _shiftSum / maxf(_driftDt, 0.001),
		"fall": _fallSum / float(SAMPLES),
		"dt": _fallDt / float(SAMPLES),
	}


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
	var _mat := ShaderMaterial.new()
	_mat.shader = load("res://Assets/Resources/Shaders/WeatherSnow.gdshader")
	_mat.set_shader_parameter("intensity", 1.0)
	_mat.set_shader_parameter("area_on", 1.0)
	_mat.set_shader_parameter("area_radius", 99999.0)
	_mat.set_shader_parameter("rect_px", Vector2(VIEW))
	_mat.set_shader_parameter("wind_dir", -1.0)
	rect.material = _mat
	vp.add_child(rect)


func Shot(wind: float) -> Image:
	var _mat := rect.material as ShaderMaterial
	_mat.set_shader_parameter("wind", wind)
	# 让 shader 里的 TIME 走到与风值匹配的位置：多等几帧。
	for _i in range(3):
		await RenderingServer.frame_post_draw
	return vp.get_texture().get_image()


## 横向相邻亮对 / 纵向相邻亮对：雪片是圆的时两数接近，被风拉成横条后横向远多于纵向。
func ShapeRatio(img: Image) -> float:
	var _data := Green(img)
	var _w := img.get_width()
	var _ht := img.get_height()
	var _h := 0
	var _v := 0
	for _y in range(_ht):
		var _base := _y * _w
		for _x in range(_w - 1):
			if _data[_base + _x] > 90:
				if _data[_base + _x + 1] > 90:
					_h += 1
				if _y + 1 < _ht and _data[_base + _w + _x] > 90:
					_v += 1
	return float(_h) / float(maxi(_v, 1))


func Green(img: Image) -> PackedByteArray:
	var _raw = img.GetData()
	var _out := PackedByteArray()
	var _w := img.get_width()
	var _ht := img.get_height()
	_out.resize(_w * _ht)
	for _i in range(_w * _ht):
		_out[_i] = _raw[_i * 4 + 1]
	return _out


## 列亮度曲线 + 行亮度曲线，给相关函数用。
func Profile(img: Image) -> Array:
	var _data := Green(img)
	var _w := img.get_width()
	var _ht := img.get_height()
	var _cols := PackedFloat32Array()
	_cols.resize(_w)
	var _rows := PackedFloat32Array()
	_rows.resize(_ht)
	for _y in range(_ht):
		var _base := _y * _w
		var _rs := 0.0
		for _x in range(_w):
			var _g := float(_data[_base + _x])
			_cols[_x] += _g
			_rs += _g
		_rows[_y] = _rs
	return [_cols, _rows]


## 找让 b 最像 "a 平移 s" 的 s：正态化成比例后做绝对差，比绝对亮度更稳。
## max_shift 给横向/纵向各自的相关窗。signed=true 时同时试 a 前移和 a 后移，
## 因为雪落下会让 b 的行剖面等于 a 的数行之前（也就是 a 整体向小 y 平移）。
## 纵向雪格周期只有十余像素，超出半周期的峰都是重影，所以窗要窄。
## 先在整数位移上找峰，再对峰两侧代价做抛物线插值拿到亚像素位移——
## 3 到 5 像素的基线上，1 像素量化就差 20% 到 30%，非插值不可。
func Peak(a: PackedFloat32Array, b: PackedFloat32Array, maxShift := SHIFT_MAX, signed := false) -> float:
	var _n := mini(a.size(), b.size())
	var _best := 0
	var _bestCost := INF
	var _limit := mini(maxShift, _n - 1)
	# 按位移绝对值从小到大试，等代价时先到的赢：周期重影的峰都在大位移上，
	# 这样才选得到"半个周期以内"的那个真峰。
	var _dirs: Array[int] = [1]
	if signed:
		_dirs.append(-1)
	for _mag in range(SHIFT_MIN, _limit + 1):
		for _dir in _dirs:
			if _mag == 0 and _dir < 0:
				continue
			var _shift: int = _mag * _dir
			var _cost := Cost(a, b, _shift)
			if _cost < _bestCost - 1e-9:
				_bestCost = _cost
				_best = _shift
	var _left := Cost(a, b, _best - 1) if absi(_best - 1) <= _limit else _bestCost
	var _right := Cost(a, b, _best + 1) if absi(_best + 1) <= _limit else _bestCost
	var _denom := _left - 2.0 * _bestCost + _right
	if _denom <= 1e-9:
		return float(_best)
	var _sub := 0.5 * (_left - _right) / _denom
	return float(_best) + clampf(_sub, -0.5, 0.5)


func Cost(a: PackedFloat32Array, b: PackedFloat32Array, shift: int) -> float:
	var _n := mini(a.size(), b.size())
	var _cost := 0.0
	var _count := 0
	for _i in range(_n - absi(shift)):
		_cost += absf(a[_i + maxi(shift, 0)] - b[_i + maxi(-shift, 0)])
		_count += 1
	return _cost / float(maxi(_count, 1))
