class_name TerrainReliefViewerBase
extends Node2D
## 地形起伏演示/测试场景公共基类：
## 统一封装大地图同规格 Ground(IsoGround 着色器)、Objects 层、TerrainRelief 节点、
## 物件摆放与脚底 Y 排序(_resort)、角色 BFS 寻路与行走、镜头缩放平移、世界地名牌与截图辅助。
## 子类只需专注各自的地形/高地生成逻辑与专属交互，避免多演示场景复制粘贴同类代码。

const RELIEF := preload("res://Modules/TerrainRelief/TerrainRelief.gd")
const GENERATOR := preload("res://Modules/TerrainRelief/core/PlateauGenerator.gd")
const STYLE_CLS := preload("res://Modules/TerrainRelief/core/ReliefStyle.gd")
const ISO_GROUND_SHADER: Shader = preload("res://Assets/Resources/Shaders/IsoGround.gdshader")

const TILE := Vector2(176.0, 88.0)
const MAX_REACH := 3200
const WALK_SPEED := 4.0
const PAN_SPEED := 1400.0
const ZOOM_MIN := 0.20
const ZOOM_MAX := 2.0

# 地形 ID（与主项目 IsoGround.gdshader 完全一致）。
const T_GRASS := 0
const T_DIRT := 1
const T_FOREST := 2
const T_WATER := 3
const T_ROCK := 4
const T_PATH := 5
const T_COBBLE := 6
const T_STAIR := 7
const T_SLAB := 8
const T_BRIDGE := 9
const T_RUIN := 10
const T_LAVA := 11

const TERRAIN_NAMES: PackedStringArray = [
	"草地", "泥土", "树林", "水面", "岩石", "土路", "砖石路", "石阶", "石板地", "石桥", "废墟", "熔岩",
]
const BLOCKING_TERRAIN: Array[int] = [T_WATER, T_LAVA]

const TEX_ROOT := "res://Assets/Resources/Texture/"
const GROUND_TEXTURES := {
	"texGrassPlain": "tiles/grassPlain.webp",
	"texGrassTufts": "tiles/grassTufts.webp",
	"texGrassFlowers": "tiles/grassFlowers.webp",
	"texDirt": "world/terrain/dirt.webp",
	"texForest": "world/terrain/forest.webp",
	"texRock": "world/terrain/rock.webp",
	"texWater": "world/terrain/water.webp",
	"texPathDirt": "world/terrain/dirtPath.webp",
	"texPathCobble": "world/terrain/cobble.webp",
	"texRuin": "world/terrain/ruin.webp",
	"texLava": "world/terrain/lava.webp",
	"texScorch": "world/terrain/scorch.webp",
}
const PROPS := {
	"treeGreen": ["world/props/treeGreen.webp", 240.0],
	"treePineLarge": ["world/props/treePineLarge.webp", 300.0],
	"treePine": ["world/props/treePine.webp", 250.0],
	"treePink": ["world/props/treePink.webp", 230.0],
	"treeYellow": ["world/props/treeYellow.webp", 240.0],
	"treeWillow": ["world/props/treeWillow.webp", 260.0],
	"bushClump": ["world/props/bushClump.webp", 110.0],
	"rockFormation": ["world/props/rockFormation.webp", 200.0],
	"rocksA": ["world/props/rocksA.webp", 160.0],
}
const WALKER_TEXTURE := "units/battle/swordsmanMale.webp"

var viewer_map_size := Vector2i(30, 30)
var world: Node2D
var ground: ColorRect
var objects_layer: Node2D
var relief
var camera: Camera2D
var cursor_fill: Polygon2D
var cursor_line: Line2D
var debug_layer: Node2D

var terrain := PackedByteArray()
var type_image: Image
var type_tex: ImageTexture

var anchors: Array[Node2D] = []
var occupied := {}
var sort_entries: Array[Node2D] = []
var walker: Node2D
var walker_sprite: Sprite2D
var walker_pos := Vector2(14.0, 12.0)
var walker_cell := Vector2i(14, 12)
var walk_path: Array[Vector2i] = []
var reach := {}
var reach_valid := false
var hover_cell := Vector2i(-1, -1)
var panning := false
var debug_on := false
var signs: Array = []
var flash_text := ""
var flash_until := 0

var _tex_cache := {}


class ViewerDebugDraw:
	extends Node2D
	var owner_viewer: TerrainReliefViewerBase

	func _draw() -> void:
		if owner_viewer != null:
			owner_viewer.draw_debug(self)


## 构建共用底层场景树（Ground + Objects + TerrainRelief + Walker + Camera + Debug/Cursor）。
func _build_base_scene(size: Vector2i, level_rise := 102.0) -> void:
	viewer_map_size = size
	world = Node2D.new()
	world.name = "MapRoot"
	add_child(world)

	terrain.resize(viewer_map_size.x * viewer_map_size.y)
	terrain.fill(T_GRASS)
	type_image = Image.create(viewer_map_size.x, viewer_map_size.y, false, Image.FORMAT_RGBA8)
	type_tex = ImageTexture.create_from_image(type_image)

	ground = ColorRect.new()
	ground.name = "Ground"
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ground.size = Vector2(viewer_map_size.x * TILE.x, viewer_map_size.y * TILE.y)
	var mat := ShaderMaterial.new()
	mat.shader = ISO_GROUND_SHADER
	mat.set_shader_parameter("typeMap", type_tex)
	mat.set_shader_parameter("mapSize", Vector2(viewer_map_size))
	mat.set_shader_parameter("rectSize", ground.size)
	mat.set_shader_parameter("originOffset", Vector2(viewer_map_size.y * TILE.x * 0.5, TILE.y * 0.5))
	mat.set_shader_parameter("halfW", TILE.x * 0.5)
	mat.set_shader_parameter("halfH", TILE.y * 0.5)
	mat.set_shader_parameter("texCells", 4.0)
	mat.set_shader_parameter("blendRadius", 1.45)
	mat.set_shader_parameter("warpAmount", 0.75)
	mat.set_shader_parameter("brightness", 1.0)
	mat.set_shader_parameter("regionSeed", 0.0)
	for uniform_name in GROUND_TEXTURES:
		var tex := _load_tex(String(GROUND_TEXTURES[uniform_name]))
		if tex != null:
			mat.set_shader_parameter(uniform_name, tex)
	ground.material = mat
	world.add_child(ground)

	objects_layer = Node2D.new()
	objects_layer.name = "Objects"
	world.add_child(objects_layer)

	relief = RELIEF.new()
	relief.name = "Relief"
	objects_layer.add_child(relief)
	relief.terrain_at = get_terrain
	relief.setup(viewer_map_size, TILE, level_rise)
	relief.bind_ground(ground.material)
	relief.rebuilt.connect(_on_relief_rebuilt)

	cursor_fill = Polygon2D.new()
	cursor_fill.z_index = 4050
	cursor_fill.polygon = PackedVector2Array()
	world.add_child(cursor_fill)
	cursor_line = Line2D.new()
	cursor_line.z_index = 4051
	cursor_line.width = 2.0
	cursor_line.closed = true
	cursor_line.antialiased = true
	world.add_child(cursor_line)

	var dbg := ViewerDebugDraw.new()
	dbg.name = "Debug"
	dbg.owner_viewer = self
	dbg.z_index = 4070
	dbg.visible = debug_on
	world.add_child(dbg)
	debug_layer = dbg

	walker = Node2D.new()
	walker.name = "Walker"
	walker_sprite = Sprite2D.new()
	walker_sprite.texture = _load_tex(WALKER_TEXTURE)
	walker_sprite.scale = Vector2(0.85, 0.85)
	walker.add_child(walker_sprite)
	objects_layer.add_child(walker)

	camera = Camera2D.new()
	camera.name = "Camera"
	add_child(camera)
	camera.make_current()


func _load_tex(rel_path: String) -> Texture2D:
	if _tex_cache.has(rel_path):
		return _tex_cache[rel_path]
	var path := TEX_ROOT + rel_path
	var tex: Variant = load(path)
	var out: Texture2D = tex if tex is Texture2D else RELIEF.load_texture(path)
	if out != null:
		_tex_cache[rel_path] = out
	return out


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font: Font = load("res://Assets/Fonts/ui.ttf")
	if font != null:
		label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _add_sign(text: String, cell: Vector2i, lift: float) -> void:
	var label := _make_label(text, 22, Color(1.0, 0.96, 0.80))
	label.add_theme_color_override("font_outline_color", Color(0.09, 0.07, 0.04, 0.95))
	label.add_theme_constant_override("outline_size", 7)
	label.z_index = 4080
	label.z_as_relative = false
	world.add_child(label)
	signs.append([label, Vector2(cell), lift])
	_place_sign(signs.size() - 1)


func _place_sign(index: int) -> void:
	var entry: Array = signs[index]
	var label: Label = entry[0]
	var p: Vector2 = relief.surface_pos(entry[1])
	var ms := label.get_minimum_size()
	label.position = p - Vector2(ms.x * 0.5, ms.y + float(entry[2]))


func _place_signs() -> void:
	for i in signs.size():
		_place_sign(i)


func _clear_signs() -> void:
	for s in signs:
		if is_instance_valid(s[0]):
			s[0].queue_free()
	signs.clear()


func _set_terrain(cell: Vector2i, t: int, flush := true) -> void:
	if not relief.in_bounds(cell):
		return
	terrain[cell.y * viewer_map_size.x + cell.x] = t
	if flush:
		type_image.set_pixel(cell.x, cell.y, Color8(t, 0, 0, 255))
		type_tex.update(type_image)


func _rebuild_type_image() -> void:
	var bytes := PackedByteArray()
	bytes.resize(viewer_map_size.x * viewer_map_size.y * 4)
	for i in terrain.size():
		bytes[i * 4] = terrain[i]
		bytes[i * 4 + 3] = 255
	type_image = Image.create_from_data(viewer_map_size.x, viewer_map_size.y, false, Image.FORMAT_RGBA8, bytes)
	type_tex.update(type_image)


func get_terrain(cell: Vector2i) -> int:
	if not relief.in_bounds(cell):
		return T_GRASS
	return terrain[cell.y * viewer_map_size.x + cell.x]


#
# 物件与 Y 排序
#
func _add_object(cell: Vector2i, prop_name: String, resort := true) -> Node2D:
	if occupied.has(cell) or not relief.in_bounds(cell):
		return null
	var info: Array = PROPS.get(prop_name, [])
	if info.is_empty():
		return null
	var tex := _load_tex(String(info[0]))
	if tex == null:
		return null
	var height := float(info[1])
	var anchor := Node2D.new()
	anchor.name = "Prop"
	anchor.set_meta("prop", prop_name)
	anchor.set_meta("cell", cell)
	var sprite := Sprite2D.new()
	sprite.texture = tex
	sprite.scale = Vector2.ONE * (height / float(tex.get_height()))
	anchor.add_child(sprite)
	anchor.set_meta("lift", 6.0 if height >= 180.0 else 2.0)
	objects_layer.add_child(anchor)
	anchors.append(anchor)
	occupied[cell] = anchor
	_place_anchor(anchor, Vector2(cell))
	if resort:
		_resort()
	return anchor


func _remove_object(cell: Vector2i) -> bool:
	if not occupied.has(cell):
		return false
	var anchor: Node2D = occupied[cell]
	occupied.erase(cell)
	anchors.erase(anchor)
	anchor.queue_free()
	_resort()
	return true


func _clear_objects() -> void:
	for anchor in anchors:
		if is_instance_valid(anchor):
			anchor.queue_free()
	anchors.clear()
	occupied.clear()


func _place_anchor(anchor: Node2D, p: Vector2) -> void:
	anchor.position = relief.anchor_pos(p)
	var sprite: Sprite2D = anchor.get_child(0)
	sprite.position = Vector2(0.0, relief.anchor_offset(p) - sprite.texture.get_height() * sprite.scale.y * 0.5
		- float(anchor.get_meta("lift")))


func _place_objects() -> void:
	for anchor in anchors:
		if is_instance_valid(anchor):
			_place_anchor(anchor, Vector2(anchor.get_meta("cell")))


func _compare_entries(a: Node2D, b: Node2D) -> bool:
	if not is_equal_approx(a.position.y, b.position.y):
		return a.position.y < b.position.y
	if not is_equal_approx(a.position.x, b.position.x):
		return a.position.x > b.position.x
	return a.get_instance_id() < b.get_instance_id()


func _resort() -> void:
	sort_entries.clear()
	for band in relief.band_nodes():
		sort_entries.append(band)
	for anchor in anchors:
		if is_instance_valid(anchor):
			sort_entries.append(anchor)
	if walker != null:
		sort_entries.append(walker)
	sort_entries.sort_custom(_compare_entries)
	for i in sort_entries.size():
		sort_entries[i].z_index = mini(i + 2, 4096)


func _on_relief_rebuilt() -> void:
	reach_valid = false
	if walker != null:
		_place_objects()
		_refresh_walker()
		_resort()
		_place_signs()
		if debug_layer != null:
			debug_layer.queue_redraw()


#
# 角色与 BFS 寻路
#
func _refresh_walker() -> void:
	var cell := Vector2i(roundi(walker_pos.x), roundi(walker_pos.y))
	if cell != walker_cell:
		walker_cell = cell
		reach_valid = false
	walker.position = relief.anchor_pos(walker_pos)
	if walker_sprite.texture != null:
		walker_sprite.position = Vector2(0.0, relief.anchor_offset(walker_pos)
			- walker_sprite.texture.get_height() * walker_sprite.scale.y * 0.5)


func _is_blocked(cell: Vector2i) -> bool:
	if not relief.in_bounds(cell) or occupied.has(cell):
		return true
	return BLOCKING_TERRAIN.has(get_terrain(cell))


func _neighbors(c: Vector2i) -> Array[Vector2i]:
	return [
		c + Vector2i(1, 0), c + Vector2i(-1, 0), c + Vector2i(0, 1), c + Vector2i(0, -1),
		c + Vector2i(1, 1), c + Vector2i(1, -1), c + Vector2i(-1, 1), c + Vector2i(-1, -1),
	]


func _step_ok(cur: Vector2i, n: Vector2i) -> bool:
	if _is_blocked(cur) or not relief.can_step(cur, n):
		return false
	var d := n - cur
	if d.x != 0 and d.y != 0:
		var m1 := Vector2i(cur.x + d.x, cur.y)
		var m2 := Vector2i(cur.x, cur.y + d.y)
		var ok1: bool = (not _is_blocked(m1)) and relief.can_step(cur, m1) and relief.can_step(m1, n)
		var ok2: bool = (not _is_blocked(m2)) and relief.can_step(cur, m2) and relief.can_step(m2, n)
		return ok1 or ok2
	return true


func _ensure_reach() -> void:
	if reach_valid:
		return
	reach = {walker_cell: true}
	var queue: Array[Vector2i] = [walker_cell]
	var head := 0
	while head < queue.size() and reach.size() < MAX_REACH:
		var cur := queue[head]
		head += 1
		for n in _neighbors(cur):
			if reach.has(n) or _is_blocked(n):
				continue
			if _step_ok(cur, n):
				reach[n] = true
				queue.append(n)
	reach_valid = true


func _find_path(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if from_cell == to_cell:
		return path
	var prev := {from_cell: from_cell}
	var queue: Array[Vector2i] = [from_cell]
	var head := 0
	while head < queue.size() and prev.size() < MAX_REACH:
		var cur := queue[head]
		head += 1
		for n in _neighbors(cur):
			if prev.has(n):
				continue
			if n != to_cell and _is_blocked(n):
				continue
			if not _step_ok(cur, n):
				continue
			prev[n] = cur
			if n == to_cell:
				head = queue.size()
				break
			queue.append(n)
	if not prev.has(to_cell):
		return path
	var c := to_cell
	while c != from_cell:
		path.append(c)
		c = prev[c]
	path.reverse()
	return path


func _order_walk(cell: Vector2i) -> void:
	if _is_blocked(cell) and cell != walker_cell:
		_flash("那一格上有东西 / 是水，走不过去")
		return
	var path := _find_path(walker_cell, cell)
	if path.is_empty() and cell != walker_cell:
		_flash("走不过去：中间隔着崖壁")
		return
	walk_path = path


func _update_walk(delta: float) -> void:
	if walk_path.is_empty():
		return
	var step := WALK_SPEED * delta
	while step > 0.0 and not walk_path.is_empty():
		var target := Vector2(walk_path[0])
		var to_go := target - walker_pos
		var dist := to_go.length()
		if dist <= step:
			walker_pos = target
			walk_path.remove_at(0)
			step -= dist
		else:
			walker_pos += to_go / dist * step
			step = 0.0
	_refresh_walker()
	_resort()


#
# 镜头、鼠标格拾取与通用调试层
#
func _zoom_by(factor: float) -> void:
	var mouse := get_global_mouse_position()
	var offset := mouse - camera.position
	var old_zoom := camera.zoom.x
	var z := clampf(old_zoom * factor, ZOOM_MIN, ZOOM_MAX)
	camera.zoom = Vector2(z, z)
	camera.position = mouse - offset * (old_zoom / z)


func _focus_cell(cell: Vector2i, zoom: float) -> void:
	camera.zoom = Vector2(zoom, zoom)
	camera.position = relief.surface_pos(Vector2(cell))


func _pan_camera_step(delta: float) -> void:
	var dir := Vector2.ZERO
	if not Input.is_key_pressed(KEY_CTRL) and not Input.is_key_pressed(KEY_META):
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			dir.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			dir.x += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			dir.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			dir.y += 1.0
	if dir != Vector2.ZERO:
		camera.position += dir.normalized() * PAN_SPEED * delta / camera.zoom.x


## 从屏幕世界坐标拾取等距格（按高层优先反推，避免点高台时误中背后低格）。
func _world_to_cell(world_pos: Vector2) -> Vector2i:
	var hw: float = relief.half_w
	var hh: float = relief.half_h
	var org: Vector2 = relief.origin
	var max_lv: int = relief.max_level()
	for lv in range(max_lv, -1, -1):
		var z := float(lv) * float(relief.rise)
		var dx := (world_pos.x - org.x) / hw
		var dy := (world_pos.y + z - hh) / hh
		var fx := 0.5 * (dx + dy)
		var fy := 0.5 * (dy - dx)
		var c := Vector2i(floori(fx + 0.5), floori(fy + 0.5))
		if not relief.in_bounds(c):
			continue
		if lv == 0 or relief.height_at(Vector2(fx, fy)) >= z - float(relief.rise) * 0.65:
			return c
	return Vector2i(-1, -1)


func _flash(text: String) -> void:
	flash_text = text
	flash_until = Time.get_ticks_msec() + 2600


## 子类可覆写的调试绘制（默认画出格线、层级号与自然缓坡口方向箭头）。
func draw_debug(canvas: Node2D) -> void:
	var font := ThemeDB.fallback_font
	var show_text := camera.zoom.x >= 0.35
	for y in viewer_map_size.y:
		for x in viewer_map_size.x:
			var c := Vector2i(x, y)
			var lv: int = relief.get_level(c)
			var color := Color(1.0, 1.0, 1.0, 0.14) if lv == 0 else Color(1.0, 0.85, 0.30, 0.65)
			var pts := PackedVector2Array([
				relief.surface_pos(Vector2(x - 0.5, y - 0.5)),
				relief.surface_pos(Vector2(x + 0.5, y - 0.5)),
				relief.surface_pos(Vector2(x + 0.5, y + 0.5)),
				relief.surface_pos(Vector2(x - 0.5, y + 0.5)),
				relief.surface_pos(Vector2(x - 0.5, y - 0.5)),
			])
			canvas.draw_polyline(pts, color, 1.0)
			if lv > 0 and show_text:
				canvas.draw_string(font, relief.surface_pos(Vector2(x, y)) + Vector2(-6.0, 5.0), str(lv),
					HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color(0.1, 0.08, 0.04, 1.0))
	for ps in relief.passes():
		var a: Vector2 = relief.surface_pos(Vector2(ps.low))
		var b: Vector2 = relief.surface_pos(Vector2(ps.high))
		canvas.draw_line(a, b, Color(0.2, 0.95, 0.45, 0.95), 3.5)
		canvas.draw_circle(b, 6.0, Color(0.2, 0.95, 0.45, 0.95))


## 共用：按语义分区自动在缓坡通道铺泥土路、在崖脚安全带点缀石块灌木、在台顶安全区栽树。
func _decorate_from_zones(rng: RandomNumberGenerator, is_blocked: Callable,
		max_foot_props := 20, max_top_props := 32) -> Dictionary:
	var zones: Dictionary = relief.classify_zones(is_blocked)
	var pass_cells: Array[Vector2i] = zones.pass_cells
	for c in pass_cells:
		_set_terrain(c, T_DIRT, false)

	var foot_cells: Array[Vector2i] = zones.cliff_foot_cells.duplicate()
	_shuffle_cells(foot_cells, rng)
	var foot_placed: Array[Vector2i] = []
	for c in foot_cells:
		if foot_placed.size() >= max_foot_props:
			break
		if _near_any(c, foot_placed, 2.4) or _near_pass_mouth(c, 2.5):
			continue
		var prop_k := "rocksA" if rng.randf() < 0.48 else "bushClump"
		_add_object(c, prop_k, false)
		foot_placed.append(c)

	var top_cells: Array[Vector2i] = zones.top_cells.duplicate()
	_shuffle_cells(top_cells, rng)
	var top_placed: Array[Vector2i] = []
	var tree_pool := ["treeGreen", "treePineLarge", "treePink", "treeYellow", "bushClump"]
	for c in top_cells:
		if top_placed.size() >= max_top_props:
			break
		if _near_any(c, top_placed, 2.6) or _near_pass_mouth(c, 2.5):
			continue
		_add_object(c, tree_pool[rng.randi_range(0, tree_pool.size() - 1)], false)
		top_placed.append(c)
	return zones


static func _shuffle_cells(list: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := list[i]
		list[i] = list[j]
		list[j] = tmp


func _near_pass_mouth(c: Vector2i, radius: float) -> bool:
	var p := Vector2(c)
	for ps in relief.passes():
		if p.distance_to(Vector2(ps.low)) < radius or p.distance_to(Vector2(ps.high)) < radius:
			return true
	return false


static func _near_any(c: Vector2i, list: Array[Vector2i], min_dist: float) -> bool:
	for p in list:
		if p.distance_to(c) < min_dist:
			return true
	return false
