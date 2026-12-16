extends Node2D

## 手工拼的高台等距草地小样 , 看看台面 , 崖壁和坡道在 2D 透视下怎么摆 .
## 只是拿来试效果的 , 没接进正式游戏 .

const VIEW_SIZE := Vector2(1280.0, 720.0)
# 舞台尺寸, 固定 1280 乘 720.
const PLATEAU_CENTER := Vector2(650.0, 326.0)
# 高台中心点的屏幕位置.
const RADIUS := Vector2(455.0, 210.0)
# 高台半径, 横向和纵向分别控制.
const RISE := 78.0
# 台面抬高高度像素.
const RIM_SEGMENTS := 64
# 台面轮廓分成的段数.
const RAMP_ANGLE := PI * 0.5
# 坡道所在的极角, 指向画面下方.
const RAMP_OPEN_HALF_ANGLE := 0.125

# 草地贴图.
const TEX_GRASS: Texture2D = preload("res://Assets/Resources/Texture/tiles/grassPlain.webp")
# 草丛细节贴图.
const TEX_TUFTS: Texture2D = preload("res://Assets/Resources/Texture/tiles/grassTufts.webp")
# 土路贴图, 用于前景路和崖壁纹理.
const TEX_ROAD: Texture2D = preload("res://Assets/Resources/Texture/world/terrain/dirtPath.webp")
# 松树贴图.
const TEX_PINE: Texture2D = preload("res://Assets/Resources/Texture/world/props/treePineLarge.webp")
# 阔叶树贴图.
const TEX_TREE: Texture2D = preload("res://Assets/Resources/Texture/world/props/treeGreen.webp")
# 界面字体.
const FONT: Font = preload("res://Assets/Fonts/ui.ttf")

# 高台底面轮廓采样点.
var rim: PackedVector2Array = PackedVector2Array()
# 高台顶面轮廓采样点.
var top: PackedVector2Array = PackedVector2Array()
# 崖壁立面的染色.
var sideTint := Color(0.91, 0.84, 0.69, 1.0)
# 台顶草地的染色.
var topTint := Color(0.98, 1.0, 0.89, 1.0)
# 路面贴图的染色.
var roadTint := Color(0.91, 0.82, 0.64, 1.0)


# 场景就绪后依次拼出地面, 高台和界面.
func _ready() -> void:
	MakeBackdrop()
	MakeForegroundPath()
	MakeLowlandTrees()
	# 再画高台投影, 崖壁, 台顶, 草缘和坡道.
	MakeContactShadow()
	MakeRockFace()
	MakeTopSurface()
	MakeGrassLip()
	MakeRamp()
	MakePlateauTrees()
	MakeSmallDetails()
	MakeHud()

# 生成草地底图和台面轮廓采样点.
func MakeBackdrop() -> void:
	# 铺满整个舞台的草地底图.
	var _ground := TextureRect.new()
	_ground.texture = TEX_GRASS
	_ground.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ground.stretch_mode = TextureRect.STRETCH_TILE
	_ground.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ground.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	# 给草地底图染色并铺满整个视图.
	_ground.modulate = Color(0.78, 0.91, 0.76, 1.0)
	_ground.position = Vector2.ZERO
	_ground.size = VIEW_SIZE
	_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ground)

	rim.clear()
	top.clear()
	# 沿台面轮廓采样一圈点.
	for _i in range(RIM_SEGMENTS):
		# 当前采样角.
		var _theta := TAU * float(_i) / float(RIM_SEGMENTS)
		# 当前轮廓点.
		var _p := RimPoint(_theta)
		rim.append(_p)
		top.append(_p - Vector2(0.0, RISE))


# 按极角求台面底面轮廓上的点.
func RimPoint(theta: float) -> Vector2:
	# 柔化过的等距菱形, 长对角线顺着地图地面的走向.
	var _c := cos(theta)
	# 当前角度的正弦值.
	var _s := sin(theta)
	# 径向起伏系数, 让菱形边缘有轻微波动.
	var _swell := 1.0 + 0.016 * sin(theta * 5.0 + 0.45) + 0.012 * sin(theta * 9.0 - 0.8)
	# 柔化后的横向坐标.
	var _x := signf(_c) * pow(absf(_c), 0.78)
	# 柔化后的纵向坐标.
	var _y := signf(_s) * pow(absf(_s), 0.78)
	return PLATEAU_CENTER + Vector2(_x * RADIUS.x, _y * RADIUS.y) * _swell


# 绘制低地上的前景土路和路边描线.
func MakeForegroundPath() -> void:
	# 低地前景上一条窄而弯的引路, 一路通向坡道.
	var _centers := [
		Vector2(675.0, 690.0), Vector2(660.0, 652.0), Vector2(641.0, 612.0),
		Vector2(654.0, 574.0), Vector2(647.0, 548.0),
	]
	# 各控制点处的半宽.
	var _halfWidths := [38.0, 45.0, 50.0, 55.0, 58.0]
	# 路径左边界点.
	var _left := PackedVector2Array()
	# 路径右边界点.
	var _right := PackedVector2Array()
	# 逐点算出左右边界.
	for _i in range(_centers.size()):
		_left.append(_centers[_i] + Vector2(-_halfWidths[_i], 0.0))
		_right.append(_centers[_i] + Vector2(_halfWidths[_i], 0.0))
	# 先放左边界, 再把右边界倒序接上围成面.
	var _points := _left.duplicate()
	# 倒序追加右边界点.
	for _j in range(_right.size() - 1, -1, -1):
		_points.append(_right[_j])
	AddTexturedPolygon(_points, ScreenUvs(_points, 310.0, TEX_ROAD), TEX_ROAD, roadTint, 2)
	AddLine(_points.slice(0, _centers.size()), Color(0.34, 0.26, 0.16, 0.54), 3.0, 2)
	# 右边界描线点列.
	var _rightEdge := PackedVector2Array()
	# 从尾部向头部收集右边界点.
	for _i in range(_centers.size() - 1, -1, -1):
		_rightEdge.append(_right[_i])
	AddLine(_rightEdge, Color(0.34, 0.26, 0.16, 0.42), 3.0, 2)


# 在低地两侧摆几棵树.
func MakeLowlandTrees() -> void:
	AddTree(Vector2(92.0, 548.0), TEX_TREE, Vector2(104.0, 124.0), 3)
	AddTree(Vector2(1176.0, 574.0), TEX_PINE, Vector2(120.0, 148.0), 3)
	AddTree(Vector2(1090.0, 620.0), TEX_TREE, Vector2(92.0, 106.0), 3)


# 在台面脚下画一圈柔和投影.
func MakeContactShadow() -> void:
	# 投影多边形顶点.
	var _shadowPoints := PackedVector2Array()
	# 沿椭圆采样一圈点.
	for _i in range(64):
		# 当前采样角.
		var _a := TAU * float(_i) / 64.0
		_shadowPoints.append(PLATEAU_CENTER + Vector2(cos(_a) * 470.0, sin(_a) * 190.0 + 24.0))
	AddSolidPolygon(_shadowPoints, Color(0.16, 0.22, 0.16, 0.24), -2)


# 逐段绘制正面的崖壁立面.
func MakeRockFace() -> void:
	# 正面每个可见分段是一块独立贴图四边形, 上沿逐级抬高.
	# 中央开口平缓收进可行走的坡道, 而不是以一道断墙收尾.
	var _cumulative := 0.0
	@warning_ignore("integer_division")
	# 只遍历朝向镜头的前半圈.
	for _i in range(RIM_SEGMENTS / 2):
		# 当前段的起始角.
		var _theta0 := TAU * float(_i) / float(RIM_SEGMENTS)
		# 当前段的结束角.
		var _theta1 := TAU * float(_i + 1) / float(RIM_SEGMENTS)
		# 段底边起点.
		var _lowerA := rim[_i]
		# 段底边终点.
		var _lowerB := rim[_i + 1]
		# 段顶边起点.
		var _upperA := top[_i]
		# 段顶边终点.
		var _upperB := top[_i + 1]
		# 段中点对应的极角.
		var _arcMid := (_theta0 + _theta1) * 0.5
		# 段中点与坡道的角距离.
		var _distanceFromRamp := absf(_arcMid - RAMP_ANGLE)
		if _distanceFromRamp < RAMP_OPEN_HALF_ANGLE * 0.66:
			_cumulative += _lowerA.distance_to(_lowerB)
			continue
		# 靠近坡道时让崖壁高度平滑收低.
		var _openingFade := smoothstep(RAMP_OPEN_HALF_ANGLE * 0.66, 0.29, _distanceFromRamp)
		_upperA = _lowerA.lerp(_upperA, _openingFade)
		_upperB = _lowerB.lerp(_upperB, _openingFade)
		# 当前段的底边长度.
		var _segmentLen := _lowerA.distance_to(_lowerB)
		# 当前段的四个顶点.
		var _points := PackedVector2Array([_upperA, _upperB, _lowerB, _lowerA])
		# 贴图横向起点坐标.
		var _u0 := _cumulative / 300.0 * float(TEX_ROAD.get_width())
		# 贴图横向终点坐标.
		var _u1 := (_cumulative + _segmentLen) / 300.0 * float(TEX_ROAD.get_width())
		# 贴图纵向高度坐标.
		var _v := RISE / 210.0 * float(TEX_ROAD.get_height())
		# 段四角的贴图坐标.
		var _uvs := PackedVector2Array([Vector2(_u0, 0.0), Vector2(_u1, 0.0), Vector2(_u1, _v), Vector2(_u0, _v)])
		AddTexturedPolygon(_points, _uvs, TEX_ROAD, sideTint, 1)
		# 草皮下压一道断续的深色缝隙, 让草盖看起来立在地表立面上.
		if _openingFade > 0.48:
			AddLine(PackedVector2Array([_upperA + Vector2(0.0, 7.0), _upperB + Vector2(0.0, 7.0)]),
				Color(0.24, 0.29, 0.19, 0.48), 5.0, 3)
		_cumulative += _segmentLen


# 绘制台顶草地面.
func MakeTopSurface() -> void:
	# 台顶四角贴图坐标.
	var _uvs := PackedVector2Array()
	# 按台顶轮廓点计算贴图坐标.
	for _p in top:
		_uvs.append(Vector2(_p.x / 360.0 * float(TEX_GRASS.get_width()),
			_p.y / 360.0 * float(TEX_GRASS.get_height())))
	AddTexturedPolygon(top, _uvs, TEX_GRASS, topTint, 5)


# 在台顶前缘画两段草皮唇线.
func MakeGrassLip() -> void:
	# 两段草皮线分别画左右两侧.
	for _run in range(2):
		# 当前段的折线点.
		var _points := PackedVector2Array()
		# 当前段起始下标.
		var _first := 0 if _run == 0 else 20
		# 当前段结束下标.
		var _last := 12 if _run == 0 else 32
		# 收集当前段的轮廓点.
		for _index in range(_first, _last + 1):
			_points.append(top[_index])
		if _points.size() >= 2:
			AddLine(_points, Color(0.34, 0.43, 0.24, 0.85), 7.0, 6)
			AddLine(_points, Color(0.73, 0.78, 0.49, 0.9), 2.2, 7)


# 绘制穿过崖口的土坡道路.
func MakeRamp() -> void:
	# 土路从前景向上爬, 穿过打开的崖口, 落到抬起的草地上.
	# 不规则的坡肩柔化开口两端.
	var _centers := [
		Vector2(675.0, 690.0), Vector2(661.0, 634.0), Vector2(642.0, 579.0),
		Vector2(654.0, 531.0), Vector2(647.0, 486.0), Vector2(650.0, 432.0),
	]
	# 坡道各控制点处的半宽.
	var _halfWidths := [38.0, 45.0, 54.0, 64.0, 56.0, 39.0]
	# 坡道左边界点.
	var _left := PackedVector2Array()
	# 坡道右边界点.
	var _right := PackedVector2Array()
	# 逐点算出坡道左右边界.
	for _i in range(_centers.size()):
		_left.append(_centers[_i] + Vector2(-_halfWidths[_i], 0.0))
		_right.append(_centers[_i] + Vector2(_halfWidths[_i], 0.0))
	# 围成坡道路面多边形.
	var _points := _left.duplicate()
	# 倒序追加右边界点.
	for _j in range(_right.size() - 1, -1, -1):
		_points.append(_right[_j])
	AddTexturedPolygon(_points, ScreenUvs(_points, 300.0, TEX_ROAD), TEX_ROAD, roadTint, 8)
	# 左边界描线.
	var _leftEdge := _left.duplicate()
	# 右边界描线点列.
	var _rightEdge := PackedVector2Array()
	# 倒序收集右边界点.
	for _j in range(_right.size() - 1, -1, -1):
		_rightEdge.append(_right[_j])
	AddLine(_leftEdge, Color(0.44, 0.35, 0.21, 0.72), 4.0, 9)
	AddLine(_rightEdge, Color(0.44, 0.35, 0.21, 0.66), 4.0, 9)
	# 短小的侧切面看起来像低矮圆润的坡肩, 而不是方正的门口.
	AddRampShoulder(_left[3], _left[4], _left[5], true)
	AddRampShoulder(_right[3], _right[4], _right[5], false)


# 在坡道一侧补一块圆润的坡肩.
func AddRampShoulder(a: Vector2, b: Vector2, c: Vector2, leftSide: bool) -> void:
	# 坡肩相对外的偏移量.
	var _offset := Vector2(-12.0 if leftSide else 12.0, -6.0)
	# 坡肩多边形顶点.
	var _points := PackedVector2Array([a, b + _offset, c + _offset, c])
	# 坡肩的贴图坐标.
	var _uvs := ScreenUvs(_points, 230.0, TEX_ROAD)
	AddTexturedPolygon(_points, _uvs, TEX_ROAD, sideTint, 7)


# 在台顶和台后布置树木.
func MakePlateauTrees() -> void:
	# 树摆在通道后方, 让高差一眼能看出来.
	AddTree(Vector2(390.0, 247.0), TEX_TREE, Vector2(135.0, 157.0), 10)
	AddTree(Vector2(525.0, 196.0), TEX_PINE, Vector2(138.0, 172.0), 10)
	AddTree(Vector2(690.0, 174.0), TEX_TREE, Vector2(148.0, 176.0), 10)
	AddTree(Vector2(844.0, 213.0), TEX_PINE, Vector2(146.0, 182.0), 10)
	AddTree(Vector2(956.0, 277.0), TEX_TREE, Vector2(136.0, 162.0), 10)
	AddTree(Vector2(468.0, 345.0), TEX_PINE, Vector2(126.0, 154.0), 10)
	AddTree(Vector2(820.0, 344.0), TEX_TREE, Vector2(124.0, 150.0), 10)


# 点缀少量灌木和石块.
func MakeSmallDetails() -> void:
	# 几丛低矮灌木和石块, 刻意做得小, 让崖壁仍是画面焦点.
	for _spec in [
		[Vector2(313.0, 348.0), Color(0.32, 0.48, 0.25, 1.0)],
		[Vector2(1007.0, 360.0), Color(0.35, 0.49, 0.27, 1.0)],
		[Vector2(370.0, 400.0), Color(0.52, 0.60, 0.31, 1.0)],
		[Vector2(937.0, 406.0), Color(0.51, 0.58, 0.30, 1.0)],
	]:
		AddShrub(_spec[0], _spec[1])


# 新建一棵树并配上根部投影.
func AddTree(base: Vector2, texture: Texture2D, size: Vector2, layer: int) -> void:
	# 树冠精灵节点.
	var _sprite := Sprite2D.new()
	_sprite.texture = texture
	_sprite.centered = true
	_sprite.position = base
	_sprite.offset = Vector2(0.0, -size.y * 0.5)
	_sprite.scale = Vector2(size.x / texture.get_width(), size.y / texture.get_height())
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.z_index = layer
	add_child(_sprite)
	# 树脚下的椭圆投影.
	var _shadow := MakeEllipse(base + Vector2(0.0, 2.0), Vector2(size.x * 0.27, 8.0), Color(0.13, 0.20, 0.13, 0.21), layer - 1)
	_shadow.z_index = layer - 1
	move_child(_shadow, get_child_count() - 1)
	move_child(_sprite, get_child_count() - 1)


# 新建一丛灌木, 由暗影, 枝叶和几片叶团组成.
func AddShrub(center: Vector2, color: Color) -> void:
	# 灌木根部阴影.
	var _shrub := MakeEllipse(center, Vector2(21.0, 8.0), Color(0.16, 0.25, 0.15, 0.17), 11)
	# 灌木主体叶丛.
	var _leaves := MakeEllipse(center + Vector2(0.0, -7.0), Vector2(20.0, 11.0), color, 12)
	# 沿一圈摆七片叶团.
	for _i in range(7):
		# 当前叶团的角度.
		var _angle := TAU * float(_i) / 7.0
		# 单片叶团.
		var _pebble := MakeEllipse(center + Vector2(cos(_angle) * 16.0, sin(_angle) * 7.0 - 7.0),
			Vector2(8.0, 6.0), color.lightened(0.08), 12)
		_pebble.z_index = 12
	_shrub.z_index = 11
	_leaves.z_index = 12


# 生成一个实心椭圆多边形.
func MakeEllipse(center: Vector2, radii: Vector2, color: Color, layer: int) -> Polygon2D:
	# 椭圆轮廓点.
	var _points := PackedVector2Array()
	# 沿圆周取二十个点.
	for _i in range(20):
		# 当前采样角.
		var _a := TAU * float(_i) / 20.0
		_points.append(center + Vector2(cos(_a) * radii.x, sin(_a) * radii.y))
	# 新建椭圆多边形节点.
	var _poly := Polygon2D.new()
	_poly.polygon = _points
	_poly.color = color
	_poly.z_index = layer
	add_child(_poly)
	return _poly


# 生成指定颜色的实心多边形.
func AddSolidPolygon(points: PackedVector2Array, color: Color, layer: int) -> Polygon2D:
	# 新建多边形节点.
	var _poly := Polygon2D.new()
	_poly.polygon = points
	_poly.color = color
	_poly.z_index = layer
	add_child(_poly)
	return _poly


# 生成带贴图和颜色染色的多边形.
func AddTexturedPolygon(points: PackedVector2Array, uvs: PackedVector2Array, texture: Texture2D,
		tint: Color, layer: int) -> Polygon2D:
	# 新建贴图多边形节点.
	var _polygon := Polygon2D.new()
	_polygon.polygon = points
	_polygon.uv = uvs
	_polygon.texture = texture
	_polygon.color = tint
	# 开启平铺与线性过滤, 设好层级后挂进场景.
	_polygon.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_polygon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_polygon.z_index = layer
	add_child(_polygon)
	return _polygon


# 生成一条带圆端点的折线.
func AddLine(points: PackedVector2Array, color: Color, width: float, layer: int) -> void:
	if points.size() < 2:
		return
	# 新建折线节点.
	var _line := Line2D.new()
	_line.points = points
	_line.default_color = color
	_line.width = width
	_line.antialiased = true
	# 线端和拐角都用圆角.
	_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_line.z_index = layer
	add_child(_line)


# 把屏幕坐标按平铺尺寸换算成贴图坐标.
func ScreenUvs(points: PackedVector2Array, tileSize: float, texture: Texture2D) -> PackedVector2Array:
	# 结果坐标数组.
	var _uvs := PackedVector2Array()
	# 逐点换算贴图坐标.
	for _p in points:
		_uvs.append(_p / tileSize * Vector2(texture.get_width(), texture.get_height()))
	return _uvs


# 生成屏幕左上角和右下角的说明面板.
func MakeHud() -> void:
	# 顶部界面画布层.
	var _overlay := CanvasLayer.new()
	add_child(_overlay)
	# 左上角说明面板底板.
	var _panel := ColorRect.new()
	_panel.color = Color(0.085, 0.12, 0.105, 0.89)
	_panel.position = Vector2(24.0, 22.0)
	_panel.size = Vector2(356.0, 94.0)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.material = RoundedPanelMaterial()
	_overlay.add_child(_panel)
	AddLabel(_overlay, "高台草地 · 2D 透视原型", Vector2(44.0, 32.0), 25, Color(0.95, 0.93, 0.77))
	AddLabel(_overlay, "抬高台面　·　岩土立面　·　自然坡口", Vector2(45.0, 72.0), 15, Color(0.71, 0.82, 0.68))

	# 右下角补充说明面板底板.
	var _measure := ColorRect.new()
	_measure.color = Color(0.085, 0.12, 0.105, 0.87)
	_measure.position = Vector2(914.0, 590.0)
	_measure.size = Vector2(334.0, 98.0)
	_measure.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_measure.material = RoundedPanelMaterial()
	_overlay.add_child(_measure)
	AddLabel(_overlay, "入口沿地势缓升至台顶", Vector2(935.0, 601.0), 20, Color(0.95, 0.92, 0.77))
	AddLabel(_overlay, "前沿留出坡道　 ·　 高差 78 px", Vector2(935.0, 640.0), 15, Color(0.72, 0.81, 0.67))

# 生成圆角面板材质.
func RoundedPanelMaterial() -> ShaderMaterial:
	# 新建着色器.
	var _shader := Shader.new()
	# 圆角遮罩着色器源码, 按到圆角矩形的距离算透明度.
	_shader.code = """
	shader_type canvas_item;
	void fragment() {
		vec2 p = UV * 2.0 - 1.0;
		float radius = 0.13;
		vec2 q = abs(p) - vec2(1.0 - radius);
		float d = length(max(q, vec2(0.0))) - radius;
		float alpha = 1.0 - smoothstep(-0.015, 0.015, d);
		COLOR = vec4(COLOR.rgb, COLOR.a * alpha);
	}
	"""
	# 新建材质并装着色器.
	var _material := ShaderMaterial.new()
	_material.shader = _shader
	return _material


# 新建一个带阴影的说明文字标签.
func AddLabel(parent: Node, value: String, at: Vector2, size: int, color: Color) -> void:
	# 新建标签节点.
	var _label := Label.new()
	_label.text = value
	_label.position = at
	_label.size = Vector2(620.0, 42.0)
	_label.add_theme_font_override("font", FONT)
	_label.add_theme_font_size_override("font_size", size)
	# 设置字体, 字号, 文字颜色和阴影参数.
	_label.add_theme_color_override("font_color", color)
	_label.add_theme_color_override("font_shadow_color", Color(0.04, 0.07, 0.05, 0.48))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_label)


# 在界面层画一条折线.
func MakeHudLine(parent: Node, points: PackedVector2Array, color: Color, width: float) -> Line2D:
	# 新建折线节点.
	var _line := Line2D.new()
	_line.points = points
	_line.default_color = color
	_line.width = width
	_line.antialiased = true
	parent.add_child(_line)
	return _line
