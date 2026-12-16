extends Node

## 小地图底图配色/描边探针（11-10 大地图改版第 1 步）：
## 用 8×8 合成地形读回 mini_texture 像素，断言草/水/林/山/路/废墟/熔岩是新色，
## 水域/森林/山岩的外圈是描边色，内部是填充色；再量一次 256×512 的构建耗时。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/MinimapPaletteProbe.tscn

const FOG_LAYER := preload("res://Assets/Scripts/Adventure/FogMinimapLayer.gd")
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _mini := Control.new()
	var _miniTex := TextureRect.new()
	var _miniHero := Panel.new()
	var _bigImg := TextureRect.new()
	var _bigHero := Panel.new()
	var _bigTitle := Label.new()
	var _bigAspect := AspectRatioContainer.new()
	var _fog: Node2D = FOG_LAYER.new()
	add_child(_fog)
	_fog.Setup(_mini, _miniTex, _miniHero, _bigImg, _bigHero, _bigTitle, _bigAspect,
		Vector2(176.0, 88.0), {}, Callable())
	_fog.ConfigureFog(8, 8)
	var _tiles := SyntheticTiles()
	_fog.SetupMinimap(_tiles)
	var _material := _miniTex.material as ShaderMaterial
	Check(_material != null, "迷雾材质存在")
	var _baseTex: Texture2D = null
	var _mapSizeParam: Variant = null
	if _material != null:
		_baseTex = _material.get_shader_parameter("base_map") as Texture2D
		_mapSizeParam = _material.get_shader_parameter("map_size")
	var _image: Image = null
	if _baseTex != null:
		_image = _baseTex.get_image()
	Check(_image != null and _image.get_width() == 8, "底图尺寸 8×8")
	Check(_mapSizeParam is Vector2 and (_mapSizeParam as Vector2).is_equal_approx(Vector2(8.0, 8.0)),
		"map_size uniform 8×8")
	Check(_miniTex.texture != null and _miniTex.texture.get_width() == _miniTex.texture.get_height(),
		"TextureRect 占位纹理是 1:1（小图正方形）")
	var _viewSpanParam: Variant = null
	if _material != null:
		_viewSpanParam = _material.get_shader_parameter("viewSpan")
	Check(_viewSpanParam is Vector2 and (_viewSpanParam as Vector2).is_equal_approx(Vector2(96.0, 96.0)),
		"小地图 view_span 96×96（正方形局部）")
	var _circularParam: Variant = null
	if _material != null:
		_circularParam = _material.get_shader_parameter("circular")
	Check(_circularParam is float and absf(float(_circularParam) - 1.0) < 0.01,
		"小地图圆形遮罩 = 1.0")
	if _image == null or _image.get_width() != 8:
		Finish()
		return
	Expect(_image, 0, 0, "80a85e", "草地")
	Expect(_image, 2, 2, "6fd0ee", "内陆水内部")
	Expect(_image, 1, 1, "2a7f9e", "内陆水外圈描边")
	Expect(_image, 6, 1, "1d4f86", "海域内部")
	Expect(_image, 5, 0, "0c2c52", "海域外圈描边")
	Expect(_image, 2, 5, "e2c24a", "山脉内部（黄）")
	Expect(_image, 1, 4, "8f7418", "山脉外圈描边")
	Expect(_image, 5, 5, "2f5a2f", "森林内部（深绿）")
	Expect(_image, 4, 4, "223e22", "森林外圈描边")
	Expect(_image, 0, 7, "d6b674", "土路")
	Expect(_image, 7, 7, "787068", "废墟（保持原色）")
	Expect(_image, 0, 6, "b8452a", "熔岩（保持原色）")
	Check(_image.get_pixel(2, 5) != Color("8f7418"), "山脉内部不是描边色")

	var _big := GridTiles(256, 512)
	_fog.ConfigureFog(256, 512)
	var _t0 := Time.get_ticks_usec()
	_fog.SetupMinimap(_big)
	var _ms := float(Time.get_ticks_usec() - _t0) / 1000.0
	print("INFO minimap_256x512_ms=%.1f" % _ms)
	Check(_ms < 400.0, "256×512 构建耗时可接受（%.1f ms）" % _ms)
	# setup_minimap 每次重建都会换新材质，这里重新取一次，别读 8×8 那份旧的。
	_material = _miniTex.material as ShaderMaterial
	var _bigBase: Texture2D = null
	var _bigSize: Variant = null
	if _material != null:
		_bigBase = _material.get_shader_parameter("base_map") as Texture2D
		_bigSize = _material.get_shader_parameter("map_size")
	Check(_bigBase != null and _bigBase.get_width() == 256 and _bigBase.get_height() == 512,
		"256×512 底图灌进 base_map")
	Check(_bigSize is Vector2 and (_bigSize as Vector2).is_equal_approx(Vector2(256.0, 512.0)),
		"map_size uniform 256×512")
	var _miniView: Variant = null
	if _material != null:
		_miniView = _material.get_shader_parameter("viewSpan")
	Check(_miniView is Vector2 and (_miniView as Vector2).is_equal_approx(Vector2(96.0, 96.0)),
		"小地图局部窗口 96×96（正方形）")
	var _bigMaterial := _bigImg.material as ShaderMaterial
	var _bigView: Variant = null
	var _bigCenter: Variant = null
	if _bigMaterial != null:
		_bigView = _bigMaterial.get_shader_parameter("viewSpan")
		_bigCenter = _bigMaterial.get_shader_parameter("viewCenter")
	Check(_bigView is Vector2 and (_bigView as Vector2).is_equal_approx(Vector2(768.0, 384.0)),
		"大地图 view_span = (W+H, (W+H)/2)")
	Check(_bigCenter is Vector2 and (_bigCenter as Vector2).is_equal_approx(Vector2(384.0, 192.0)),
		"大地图 view_center 在整图中心")
	var _bigCircular: Variant = null
	if _bigMaterial != null:
		_bigCircular = _bigMaterial.get_shader_parameter("circular")
	Check(_bigCircular is float and absf(float(_bigCircular)) < 0.01, "大地图不裁圆")
	Finish()


func SyntheticTiles() -> Array:
	var _tiles: Array = []
	for _y in range(8):
		var _row: Array = []
		for _x in range(8):
			_row.append(MODEL_DEFINE.GRASS)
		_tiles.append(_row)
	# 内陆湖：不贴图边 3×3
	for _y in range(1, 4):
		for _x in range(1, 4):
			_tiles[_y][_x] = MODEL_DEFINE.WATER
	# 海域：贴顶/右边的 3×3
	for _y in range(0, 3):
		for _x in range(5, 8):
			_tiles[_y][_x] = MODEL_DEFINE.WATER
	# 山脉 3×3
	for _y in range(4, 7):
		for _x in range(1, 4):
			_tiles[_y][_x] = MODEL_DEFINE.ROCK
	# 森林 3×3
	for _y in range(4, 7):
		for _x in range(4, 7):
			_tiles[_y][_x] = MODEL_DEFINE.FOREST
	_tiles[7][0] = MODEL_DEFINE.ROAD
	_tiles[6][0] = MODEL_DEFINE.LAVA
	_tiles[7][7] = MODEL_DEFINE.RUIN
	return _tiles


func GridTiles(width: int, height: int) -> Array:
	var _tiles: Array = []
	for _y in range(height):
		var _row: Array = []
		for _x in range(width):
			var _kind := (_x / 8 + _y / 8) % 7
			_row.append(MODEL_DEFINE.WATER if _kind == 3 else MODEL_DEFINE.FOREST if _kind == 5 else MODEL_DEFINE.GRASS)
		_tiles.append(_row)
	return _tiles


func Expect(image: Image, x: int, y: int, hex: String, label: String) -> void:
	var _got := image.get_pixel(x, y)
	var _want := Color(hex)
	var _ok := absf(_got.r - _want.r) <= 0.01 and absf(_got.g - _want.g) <= 0.01 and absf(_got.b - _want.b) <= 0.01
	Check(_ok, "%s (%d,%d)=%s 期望 %s" % [label, x, y, _got.to_html(false), hex])


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
