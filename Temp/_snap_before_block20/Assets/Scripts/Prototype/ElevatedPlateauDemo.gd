extends Node2D

## A stand-alone, hand-composed 2D study for an elevated isometric grass shelf.
## Run with: godot --path . res://Assets/Scene/Prototype/ElevatedPlateauDemo.tscn

const VIEW_SIZE := Vector2(1280.0, 720.0)
const PLATEAU_CENTER := Vector2(650.0, 326.0)
const RADIUS := Vector2(455.0, 210.0)
const RISE := 78.0
const RIM_SEGMENTS := 64
const RAMP_ANGLE := PI * 0.5
const RAMP_OPEN_HALF_ANGLE := 0.125

const TEX_GRASS: Texture2D = preload("res://Assets/Resources/Texture/tiles/grassPlain.webp")
const TEX_TUFTS: Texture2D = preload("res://Assets/Resources/Texture/tiles/grassTufts.webp")
const TEX_ROAD: Texture2D = preload("res://Assets/Resources/Texture/world/terrain/dirtPath.webp")
const TEX_PINE: Texture2D = preload("res://Assets/Resources/Texture/world/props/treePineLarge.webp")
const TEX_TREE: Texture2D = preload("res://Assets/Resources/Texture/world/props/treeGreen.webp")
const FONT: Font = preload("res://Assets/Fonts/ui.ttf")

var rim: PackedVector2Array = PackedVector2Array()
var top: PackedVector2Array = PackedVector2Array()
var sideTint := Color(0.91, 0.84, 0.69, 1.0)
var topTint := Color(0.98, 1.0, 0.89, 1.0)
var roadTint := Color(0.91, 0.82, 0.64, 1.0)


func _ready() -> void:
	MakeBackdrop()
	MakeForegroundPath()
	MakeLowlandTrees()
	MakeContactShadow()
	MakeRockFace()
	MakeTopSurface()
	MakeGrassLip()
	MakeRamp()
	MakePlateauTrees()
	MakeSmallDetails()
	MakeHud()

func MakeBackdrop() -> void:
	var _ground := TextureRect.new()
	_ground.texture = TEX_GRASS
	_ground.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ground.stretch_mode = TextureRect.STRETCH_TILE
	_ground.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ground.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_ground.modulate = Color(0.78, 0.91, 0.76, 1.0)
	_ground.position = Vector2.ZERO
	_ground.size = VIEW_SIZE
	_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ground)

	rim.clear()
	top.clear()
	for _i in range(RIM_SEGMENTS):
		var _theta := TAU * float(_i) / float(RIM_SEGMENTS)
		var _p := RimPoint(_theta)
		rim.append(_p)
		top.append(_p - Vector2(0.0, RISE))


func RimPoint(theta: float) -> Vector2:
	# A softened isometric diamond: the long diagonals follow the map's ground plane.
	var _c := cos(theta)
	var _s := sin(theta)
	var _swell := 1.0 + 0.016 * sin(theta * 5.0 + 0.45) + 0.012 * sin(theta * 9.0 - 0.8)
	var _x := signf(_c) * pow(absf(_c), 0.78)
	var _y := signf(_s) * pow(absf(_s), 0.78)
	return PLATEAU_CENTER + Vector2(_x * RADIUS.x, _y * RADIUS.y) * _swell


func MakeForegroundPath() -> void:
	# A narrow, winding approach on the lower ground plane, leading into the slope.
	var _centers := [
		Vector2(675.0, 690.0), Vector2(660.0, 652.0), Vector2(641.0, 612.0),
		Vector2(654.0, 574.0), Vector2(647.0, 548.0),
	]
	var _halfWidths := [38.0, 45.0, 50.0, 55.0, 58.0]
	var _left := PackedVector2Array()
	var _right := PackedVector2Array()
	for _i in range(_centers.size()):
		_left.append(_centers[_i] + Vector2(-_halfWidths[_i], 0.0))
		_right.append(_centers[_i] + Vector2(_halfWidths[_i], 0.0))
	var _points := _left.duplicate()
	for _j in range(_right.size() - 1, -1, -1):
		_points.append(_right[_j])
	AddTexturedPolygon(_points, ScreenUvs(_points, 310.0, TEX_ROAD), TEX_ROAD, roadTint, 2)
	AddLine(_points.slice(0, _centers.size()), Color(0.34, 0.26, 0.16, 0.54), 3.0, 2)
	var _rightEdge := PackedVector2Array()
	for _i in range(_centers.size() - 1, -1, -1):
		_rightEdge.append(_right[_i])
	AddLine(_rightEdge, Color(0.34, 0.26, 0.16, 0.42), 3.0, 2)


func MakeLowlandTrees() -> void:
	AddTree(Vector2(92.0, 548.0), TEX_TREE, Vector2(104.0, 124.0), 3)
	AddTree(Vector2(1176.0, 574.0), TEX_PINE, Vector2(120.0, 148.0), 3)
	AddTree(Vector2(1090.0, 620.0), TEX_TREE, Vector2(92.0, 106.0), 3)


func MakeContactShadow() -> void:
	var _shadowPoints := PackedVector2Array()
	for _i in range(64):
		var _a := TAU * float(_i) / 64.0
		_shadowPoints.append(PLATEAU_CENTER + Vector2(cos(_a) * 470.0, sin(_a) * 190.0 + 24.0))
	AddSolidPolygon(_shadowPoints, Color(0.16, 0.22, 0.16, 0.24), -2)


func MakeRockFace() -> void:
	# Each visible front segment is a separate textured quad. Its upper edge rises;
	# the center opening tapers gently into the walkable ramp instead of ending as a cut wall.
	var _cumulative := 0.0
	@warning_ignore("integer_division")
	for _i in range(RIM_SEGMENTS / 2):
		var _theta0 := TAU * float(_i) / float(RIM_SEGMENTS)
		var _theta1 := TAU * float(_i + 1) / float(RIM_SEGMENTS)
		var _lowerA := rim[_i]
		var _lowerB := rim[_i + 1]
		var _upperA := top[_i]
		var _upperB := top[_i + 1]
		var _arcMid := (_theta0 + _theta1) * 0.5
		var _distanceFromRamp := absf(_arcMid - RAMP_ANGLE)
		if _distanceFromRamp < RAMP_OPEN_HALF_ANGLE * 0.66:
			_cumulative += _lowerA.distance_to(_lowerB)
			continue
		var _openingFade := smoothstep(RAMP_OPEN_HALF_ANGLE * 0.66, 0.29, _distanceFromRamp)
		_upperA = _lowerA.lerp(_upperA, _openingFade)
		_upperB = _lowerB.lerp(_upperB, _openingFade)
		var _segmentLen := _lowerA.distance_to(_lowerB)
		var _points := PackedVector2Array([_upperA, _upperB, _lowerB, _lowerA])
		var _u0 := _cumulative / 300.0 * float(TEX_ROAD.get_width())
		var _u1 := (_cumulative + _segmentLen) / 300.0 * float(TEX_ROAD.get_width())
		var _v := RISE / 210.0 * float(TEX_ROAD.get_height())
		var _uvs := PackedVector2Array([Vector2(_u0, 0.0), Vector2(_u1, 0.0), Vector2(_u1, _v), Vector2(_u0, _v)])
		AddTexturedPolygon(_points, _uvs, TEX_ROAD, sideTint, 1)
		# A broken, darker seam under the turf makes the grass cap sit on the earthen face.
		if _openingFade > 0.48:
			AddLine(PackedVector2Array([_upperA + Vector2(0.0, 7.0), _upperB + Vector2(0.0, 7.0)]),
				Color(0.24, 0.29, 0.19, 0.48), 5.0, 3)
		_cumulative += _segmentLen


func MakeTopSurface() -> void:
	var _uvs := PackedVector2Array()
	for _p in top:
		_uvs.append(Vector2(_p.x / 360.0 * float(TEX_GRASS.get_width()),
			_p.y / 360.0 * float(TEX_GRASS.get_height())))
	AddTexturedPolygon(top, _uvs, TEX_GRASS, topTint, 5)


func MakeGrassLip() -> void:
	for _run in range(2):
		var _points := PackedVector2Array()
		var _first := 0 if _run == 0 else 20
		var _last := 12 if _run == 0 else 32
		for _index in range(_first, _last + 1):
			_points.append(top[_index])
		if _points.size() >= 2:
			AddLine(_points, Color(0.34, 0.43, 0.24, 0.85), 7.0, 6)
			AddLine(_points, Color(0.73, 0.78, 0.49, 0.9), 2.2, 7)


func MakeRamp() -> void:
	# The earth path climbs out of the foreground, crosses the opened cliff, and settles
	# onto the raised grass. Uneven shoulders soften both ends of the cut.
	var _centers := [
		Vector2(675.0, 690.0), Vector2(661.0, 634.0), Vector2(642.0, 579.0),
		Vector2(654.0, 531.0), Vector2(647.0, 486.0), Vector2(650.0, 432.0),
	]
	var _halfWidths := [38.0, 45.0, 54.0, 64.0, 56.0, 39.0]
	var _left := PackedVector2Array()
	var _right := PackedVector2Array()
	for _i in range(_centers.size()):
		_left.append(_centers[_i] + Vector2(-_halfWidths[_i], 0.0))
		_right.append(_centers[_i] + Vector2(_halfWidths[_i], 0.0))
	var _points := _left.duplicate()
	for _j in range(_right.size() - 1, -1, -1):
		_points.append(_right[_j])
	AddTexturedPolygon(_points, ScreenUvs(_points, 300.0, TEX_ROAD), TEX_ROAD, roadTint, 8)
	var _leftEdge := _left.duplicate()
	var _rightEdge := PackedVector2Array()
	for _j in range(_right.size() - 1, -1, -1):
		_rightEdge.append(_right[_j])
	AddLine(_leftEdge, Color(0.44, 0.35, 0.21, 0.72), 4.0, 9)
	AddLine(_rightEdge, Color(0.44, 0.35, 0.21, 0.66), 4.0, 9)
	# Short side cuts read as a low, rounded shoulder rather than a rectangular doorway.
	AddRampShoulder(_left[3], _left[4], _left[5], true)
	AddRampShoulder(_right[3], _right[4], _right[5], false)


func AddRampShoulder(a: Vector2, b: Vector2, c: Vector2, leftSide: bool) -> void:
	var _offset := Vector2(-12.0 if leftSide else 12.0, -6.0)
	var _points := PackedVector2Array([a, b + _offset, c + _offset, c])
	var _uvs := ScreenUvs(_points, 230.0, TEX_ROAD)
	AddTexturedPolygon(_points, _uvs, TEX_ROAD, sideTint, 7)


func MakePlateauTrees() -> void:
	# Trees are placed behind the clear approach so the height difference is easy to read.
	AddTree(Vector2(390.0, 247.0), TEX_TREE, Vector2(135.0, 157.0), 10)
	AddTree(Vector2(525.0, 196.0), TEX_PINE, Vector2(138.0, 172.0), 10)
	AddTree(Vector2(690.0, 174.0), TEX_TREE, Vector2(148.0, 176.0), 10)
	AddTree(Vector2(844.0, 213.0), TEX_PINE, Vector2(146.0, 182.0), 10)
	AddTree(Vector2(956.0, 277.0), TEX_TREE, Vector2(136.0, 162.0), 10)
	AddTree(Vector2(468.0, 345.0), TEX_PINE, Vector2(126.0, 154.0), 10)
	AddTree(Vector2(820.0, 344.0), TEX_TREE, Vector2(124.0, 150.0), 10)


func MakeSmallDetails() -> void:
	# A few low shrubs and stones, kept small so the cliff face remains the focal point.
	for _spec in [
		[Vector2(313.0, 348.0), Color(0.32, 0.48, 0.25, 1.0)],
		[Vector2(1007.0, 360.0), Color(0.35, 0.49, 0.27, 1.0)],
		[Vector2(370.0, 400.0), Color(0.52, 0.60, 0.31, 1.0)],
		[Vector2(937.0, 406.0), Color(0.51, 0.58, 0.30, 1.0)],
	]:
		AddShrub(_spec[0], _spec[1])


func AddTree(base: Vector2, texture: Texture2D, size: Vector2, layer: int) -> void:
	var _sprite := Sprite2D.new()
	_sprite.texture = texture
	_sprite.centered = true
	_sprite.position = base
	_sprite.offset = Vector2(0.0, -size.y * 0.5)
	_sprite.scale = Vector2(size.x / texture.get_width(), size.y / texture.get_height())
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.z_index = layer
	add_child(_sprite)
	var _shadow := MakeEllipse(base + Vector2(0.0, 2.0), Vector2(size.x * 0.27, 8.0), Color(0.13, 0.20, 0.13, 0.21), layer - 1)
	_shadow.z_index = layer - 1
	move_child(_shadow, get_child_count() - 1)
	move_child(_sprite, get_child_count() - 1)


func AddShrub(center: Vector2, color: Color) -> void:
	var _shrub := MakeEllipse(center, Vector2(21.0, 8.0), Color(0.16, 0.25, 0.15, 0.17), 11)
	var _leaves := MakeEllipse(center + Vector2(0.0, -7.0), Vector2(20.0, 11.0), color, 12)
	for _i in range(7):
		var _angle := TAU * float(_i) / 7.0
		var _pebble := MakeEllipse(center + Vector2(cos(_angle) * 16.0, sin(_angle) * 7.0 - 7.0),
			Vector2(8.0, 6.0), color.lightened(0.08), 12)
		_pebble.z_index = 12
	_shrub.z_index = 11
	_leaves.z_index = 12


func MakeEllipse(center: Vector2, radii: Vector2, color: Color, layer: int) -> Polygon2D:
	var _points := PackedVector2Array()
	for _i in range(20):
		var _a := TAU * float(_i) / 20.0
		_points.append(center + Vector2(cos(_a) * radii.x, sin(_a) * radii.y))
	var _poly := Polygon2D.new()
	_poly.polygon = _points
	_poly.color = color
	_poly.z_index = layer
	add_child(_poly)
	return _poly


func AddSolidPolygon(points: PackedVector2Array, color: Color, layer: int) -> Polygon2D:
	var _poly := Polygon2D.new()
	_poly.polygon = points
	_poly.color = color
	_poly.z_index = layer
	add_child(_poly)
	return _poly


func AddTexturedPolygon(points: PackedVector2Array, uvs: PackedVector2Array, texture: Texture2D,
		tint: Color, layer: int) -> Polygon2D:
	var _polygon := Polygon2D.new()
	_polygon.polygon = points
	_polygon.uv = uvs
	_polygon.texture = texture
	_polygon.color = tint
	_polygon.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_polygon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_polygon.z_index = layer
	add_child(_polygon)
	return _polygon


func AddLine(points: PackedVector2Array, color: Color, width: float, layer: int) -> void:
	if points.size() < 2:
		return
	var _line := Line2D.new()
	_line.points = points
	_line.default_color = color
	_line.width = width
	_line.antialiased = true
	_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	_line.joint_mode = Line2D.LINE_JOINT_ROUND
	_line.z_index = layer
	add_child(_line)


func ScreenUvs(points: PackedVector2Array, tileSize: float, texture: Texture2D) -> PackedVector2Array:
	var _uvs := PackedVector2Array()
	for _p in points:
		_uvs.append(_p / tileSize * Vector2(texture.get_width(), texture.get_height()))
	return _uvs


func MakeHud() -> void:
	var _overlay := CanvasLayer.new()
	add_child(_overlay)
	var _panel := ColorRect.new()
	_panel.color = Color(0.085, 0.12, 0.105, 0.89)
	_panel.position = Vector2(24.0, 22.0)
	_panel.size = Vector2(356.0, 94.0)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.material = RoundedPanelMaterial()
	_overlay.add_child(_panel)
	AddLabel(_overlay, "高台草地 · 2D 透视原型", Vector2(44.0, 32.0), 25, Color(0.95, 0.93, 0.77))
	AddLabel(_overlay, "抬高台面　·　岩土立面　·　自然坡口", Vector2(45.0, 72.0), 15, Color(0.71, 0.82, 0.68))

	var _measure := ColorRect.new()
	_measure.color = Color(0.085, 0.12, 0.105, 0.87)
	_measure.position = Vector2(914.0, 590.0)
	_measure.size = Vector2(334.0, 98.0)
	_measure.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_measure.material = RoundedPanelMaterial()
	_overlay.add_child(_measure)
	AddLabel(_overlay, "入口沿地势缓升至台顶", Vector2(935.0, 601.0), 20, Color(0.95, 0.92, 0.77))
	AddLabel(_overlay, "前沿留出坡道　 ·　 高差 78 px", Vector2(935.0, 640.0), 15, Color(0.72, 0.81, 0.67))

func RoundedPanelMaterial() -> ShaderMaterial:
	var _shader := Shader.new()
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
	var _material := ShaderMaterial.new()
	_material.shader = _shader
	return _material


func AddLabel(parent: Node, value: String, at: Vector2, size: int, color: Color) -> void:
	var _label := Label.new()
	_label.text = value
	_label.position = at
	_label.size = Vector2(620.0, 42.0)
	_label.add_theme_font_override("font", FONT)
	_label.add_theme_font_size_override("font_size", size)
	_label.add_theme_color_override("font_color", color)
	_label.add_theme_color_override("font_shadow_color", Color(0.04, 0.07, 0.05, 0.48))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_label)


func MakeHudLine(parent: Node, points: PackedVector2Array, color: Color, width: float) -> Line2D:
	var _line := Line2D.new()
	_line.points = points
	_line.default_color = color
	_line.width = width
	_line.antialiased = true
	parent.add_child(_line)
	return _line
