extends Node

## 一次性探针：风从 0 变到 1.5 时，雨幕的列相位有没有整体滑动。
## 期望：风只改变雨丝自己的倾角，列相位不动（修好后 shift 应接近 0）。
## 运行：Godot_v4.5.2-stable_win64_console.exe --path <项目> res://tests/RainWindProbe.tscn

const VIEW := Vector2i(640, 360)

var vp: SubViewport
var rect: ColorRect
var mat: ShaderMaterial


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	Build()
	await RenderingServer.frame_post_draw
	await get_tree().create_timer(0.5).timeout
	mat.set_shader_parameter("wind", 0.0)
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	var _a: PackedFloat32Array = Cols(vp.get_texture().get_image())
	Save("user://rainWind0.png")
	mat.set_shader_parameter("wind", 1.5)
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	var _b: PackedFloat32Array = Cols(vp.get_texture().get_image())
	Save("user://rainWind1.png")
	# 原始列剖面是 4px 周期的细线，相关会出大位移别名；先模糊掉细线再看整体相位。
	var _sa := Smooth(_a, 8)
	var _sb := Smooth(_b, 8)
	var _shift := Peak(_sa, _sb, 60, true)
	print("RAINPROBE shift=%.1fpx（平滑后；修好后应接近 0，真正的整体滑移会到上百）" % _shift)
	print("RAINPROBE_DONE")
	get_tree().quit(0)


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
	var _black := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	_black.fill(Color.BLACK)
	var _blackTex := ImageTexture.create_from_image(_black)
	rect = ColorRect.new()
	rect.size = Vector2(VIEW)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat = ShaderMaterial.new()
	mat.shader = load("res://Assets/Resources/Shaders/WeatherRain.gdshader")
	mat.set_shader_parameter("intensity", 1.0)
	mat.set_shader_parameter("density", 160.0)
	mat.set_shader_parameter("fall_speed", 0.0)
	mat.set_shader_parameter("slant", 0.14)
	mat.set_shader_parameter("wind", 0.0)
	mat.set_shader_parameter("wind_dir", -1.0)
	mat.set_shader_parameter("rect_px", Vector2(VIEW))
	mat.set_shader_parameter("area_on", 1.0)
	mat.set_shader_parameter("area_radius", 99999.0)
	mat.set_shader_parameter("map_screen_origin", Vector2.ZERO)
	mat.set_shader_parameter("explored_map", _blackTex)
	mat.set_shader_parameter("prop_mask", _blackTex)
	rect.material = mat
	vp.add_child(rect)


func Save(name: String) -> void:
	vp.get_texture().get_image().save_png(name)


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


func Smooth(a: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	var _out := PackedFloat32Array()
	_out.resize(a.size())
	for _i in a.size():
		var _sum := 0.0
		var _count := 0
		for _j in range(maxi(_i - radius, 0), mini(_i + radius + 1, a.size())):
			_sum += a[_j]
			_count += 1
		_out[_i] = _sum / float(maxi(_count, 1))
	return _out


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
