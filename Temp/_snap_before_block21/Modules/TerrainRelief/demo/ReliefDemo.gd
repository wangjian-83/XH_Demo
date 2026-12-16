extends Node2D
## TerrainRelief 演示场景（独立运行，不改项目里的任何文件）。
##
## 场景里自己拼了一份和大地图同规格的地面（项目现有的 IsoGround 着色器 + 176x88 等距格），
## 上面摆了四块示例，用来看效果和遮挡关系：
##   ① 三层梯田，一条石阶从地面一直通到最上层
##   ② 四层高的悬崖，崖顶有砖石广场，一条带落脚平台的石阶贴在崖面上
##   ③ 两层的草山坡（四面的山坡 + 中间一圈平台）
##   ④ 直插进水里的崖壁（崖脚有浪花）
## 树、石头分别放在崖顶、崖前、坡上，角色能沿着石阶 / 山坡走上去，
## 物件和崖壁的遮挡关系用项目大地图现成的排序规则（按脚底 y 排序后发 z_index）来检验。
##
## 另外带一套刷子：直接在地形上刷高度、石阶、山坡、地表、物件。操作见界面左上角。
##
## 命令行（截图 / 批量检查用，参数写在 -- 后面）:
##   --shot=<png 路径>   --at=<格x,格y>   --zoom=<倍率>   --no-ui   --debug   --wait=<帧数>

const RELIEF := preload("res://Modules/TerrainRelief/TerrainRelief.gd")
const ISO_GROUND_SHADER: Shader = preload("res://Assets/Resources/Shaders/IsoGround.gdshader")

const MAP_SIZE := Vector2i(30, 30)
const TILE := Vector2(176.0, 88.0)
const SAVE_PATH := "user://terrain_relief_demo.json"
const MAX_REACH := 1500
const WALK_SPEED := 3.4          # 格 / 秒
const PAN_SPEED := 1200.0        # 屏幕、缩放前的像素 / 秒
const ZOOM_MIN := 0.25
const ZOOM_MAX := 2.0

# 地形 id 与项目 IsoGround 一致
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
# 刷子能刷的地表（Tab 轮换）
const BRUSH_TERRAIN: Array[int] = [T_GRASS, T_DIRT, T_FOREST, T_WATER, T_ROCK, T_PATH, T_COBBLE, T_STAIR, T_SLAB, T_RUIN]
# 走不上去的地表
const BLOCKING_TERRAIN: Array[int] = [T_WATER, T_LAVA]

const TEX_ROOT := "res://Assets/Resources/Texture/"
# 地面着色器的贴图参数名 -> 项目里的文件（和 WorldView.tscn 里 Ground 用的是同一批）
const GROUND_TEXTURES := {
	"tex_grass_plain": "tiles/grassPlain.webp",
	"tex_grass_tufts": "tiles/grassTufts.webp",
	"tex_grass_flowers": "tiles/grassFlowers.webp",
	"tex_dirt": "world/terrain/dirt.webp",
	"tex_forest": "world/terrain/forest.webp",
	"tex_rock": "world/terrain/rock.webp",
	"tex_water": "world/terrain/water.webp",
	"tex_path_dirt": "world/terrain/dirtPath.webp",
	"tex_path_cobble": "world/terrain/cobble.webp",
	"tex_ruin": "world/terrain/ruin.webp",
	"tex_lava": "world/terrain/lava.webp",
}
# 物件：名字 -> [项目里的立绘, 立绘高度]（高度取自项目 AdventureModelDefine.PROP_HEIGHTS）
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
const PROP_ORDER: PackedStringArray = [
	"treeGreen", "treePineLarge", "treePink", "treeYellow", "bushClump", "rockFormation", "rocksA",
]
const WALKER_TEXTURE := "units/battle/swordsmanMale.webp"

const TOOL_LOOK := 0
const TOOL_RAISE := 1
const TOOL_STAIR := 2
const TOOL_SLOPE := 3
const TOOL_TERRAIN := 4
const TOOL_PROP := 5
const TOOL_NAMES: PackedStringArray = ["观察", "抬升", "石阶", "山坡", "地表", "物件"]
const TOOL_HINTS: PackedStringArray = [
	"点地面走过去（石阶、山坡能上；崖壁走不过去）",
	"左键 抬高一层 / 右键 降低一层（可以按住拖）",
	"左键 把这格铺成石阶（两侧邻格要正好差一层）/ 右键 抹平",
	"左键 把这格铺成山坡（两侧邻格要正好差一层）/ 右键 抹平",
	"左键 刷成当前地表 / 右键 还原成草地；Tab 换地表",
	"左键 放置当前物件 / 右键 移走；Tab 换物件",
]

const HELP_TEXT := """[Q] 观察   [1] 抬升   [2] 石阶   [3] 山坡   [4] 地表   [5] 物件      [H] 收起说明
滚轮 缩放    中键拖动 / WASD / 方向键 平移    [F] 镜头回到角色    [空格] 显示格子和层级
[R] 重置成示例地形    [Ctrl+S] 保存    [Ctrl+L] 读取（user://terrain_relief_demo.json）"""

# 坡道码 -> 高边在哪一侧（和 TerrainRelief.HIGH_SIDE 一致，画调试线用）
const HIGH_SIDE: Array[Vector2i] = [
	Vector2i.ZERO, Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
]

# --tour 逐个取景的地方：[名字, 格x, 格y, 缩放]
const TOUR: Array = [
	["overview", 15, 12, 0.5],
	["terraces", 6, 5, 1.0],
	["cliff", 19, 9, 1.0],
	["hill", 10, 20, 1.0],
	["water", 4, 17, 1.0],
]

var world: Node2D
var ground: ColorRect
var objects_layer: Node2D
var relief
var camera: Camera2D
var cursor_fill: Polygon2D
var cursor_line: Line2D
var debug_layer
var help_panel: PanelContainer
var help_label: Label
var tool_label: Label
var status_label: Label

var terrain := PackedByteArray()
var type_image: Image
var type_tex: ImageTexture
var terrain_brush := T_DIRT
var prop_index := 0
var tool := TOOL_LOOK
var debug_on := false

var anchors: Array[Node2D] = []      # 物件的排序节点（position.y = 排序键），立绘是它的子节点
var occupied := {}                   # 格子 -> 物件节点
var sort_entries: Array[Node2D] = []
var walker: Node2D
var walker_sprite: Sprite2D
var walker_pos := Vector2(14.0, 12.0)   # 连续格坐标
var walker_cell := Vector2i(14, 12)
var walk_path: Array[Vector2i] = []
var reach := {}                      # 从角色所在格走得到的所有格
var reach_valid := false
var hover_cell := Vector2i(-1, -1)
var last_paint := Vector2i(-1, -1)
var panning := false
var signs: Array = []                # 世界里的地名牌 [Label, 格坐标, 抬高]
var flash_text := ""
var flash_until := 0

# 命令行参数
var shot_path := ""
var tour_prefix := ""
var shot_wait := 20
var hide_ui := false
var start_cell := Vector2i(15, 11)
var start_zoom := 0.5


class DebugDraw:
	extends Node2D
	var demo

	func _draw() -> void:
		if demo != null:
			demo.draw_debug(self)


func _ready() -> void:
	get_window().title = "TerrainRelief 地形起伏演示"
	_parse_args()
	_build_scene()
	_reset_showcase()
	_build_ui()
	_focus_cell(start_cell, start_zoom)
	if shot_path != "":
		_take_shot()
	elif tour_prefix != "":
		_take_tour()


# ---------------------------------------------------------------------------
# 搭场景
# ---------------------------------------------------------------------------
func _build_scene() -> void:
	world = Node2D.new()
	world.name = "MapRoot"
	add_child(world)

	# 地面：和项目大地图一样，一整块 ColorRect + IsoGround 着色器
	terrain.resize(MAP_SIZE.x * MAP_SIZE.y)
	terrain.fill(T_GRASS)
	type_image = Image.create(MAP_SIZE.x, MAP_SIZE.y, false, Image.FORMAT_RGBA8)
	type_tex = ImageTexture.create_from_image(type_image)

	ground = ColorRect.new()
	ground.name = "Ground"
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ground.size = Vector2(MAP_SIZE.x * TILE.x, MAP_SIZE.y * TILE.y)
	var mat := ShaderMaterial.new()
	mat.shader = ISO_GROUND_SHADER
	mat.set_shader_parameter("type_map", type_tex)
	mat.set_shader_parameter("map_size", Vector2(MAP_SIZE))
	mat.set_shader_parameter("rect_size", ground.size)
	mat.set_shader_parameter("origin_offset", Vector2(MAP_SIZE.y * TILE.x * 0.5, TILE.y * 0.5))
	mat.set_shader_parameter("half_w", TILE.x * 0.5)
	mat.set_shader_parameter("half_h", TILE.y * 0.5)
	mat.set_shader_parameter("tex_cells", 4.0)
	mat.set_shader_parameter("blend_radius", 1.45)
	mat.set_shader_parameter("warp_amount", 0.75)
	mat.set_shader_parameter("brightness", 1.0)
	mat.set_shader_parameter("region_seed", 0.0)
	for uniform_name in GROUND_TEXTURES:
		var tex := _load_tex(String(GROUND_TEXTURES[uniform_name]))
		if tex != null:
			mat.set_shader_parameter(uniform_name, tex)
		else:
			push_warning("地面贴图缺失: " + String(GROUND_TEXTURES[uniform_name]))
	ground.material = mat
	world.add_child(ground)

	# 物件层：起伏模块、物件、角色都放在这一层（和项目的 Objects 层对应）
	objects_layer = Node2D.new()
	objects_layer.name = "Objects"
	world.add_child(objects_layer)

	relief = RELIEF.new()
	relief.name = "Relief"
	objects_layer.add_child(relief)
	relief.terrain_at = get_terrain
	relief.setup(MAP_SIZE, TILE)
	relief.bind_ground(ground.material)
	relief.rebuilt.connect(_on_relief_rebuilt)

	# 鼠标格子的框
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

	debug_layer = DebugDraw.new()
	debug_layer.name = "Debug"
	debug_layer.demo = self
	debug_layer.z_index = 4070
	debug_layer.visible = debug_on
	world.add_child(debug_layer)

	# 角色：一个排序节点 + 一张立绘，立绘底边踩在地表上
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


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	ui.name = "UI"
	ui.layer = 10
	add_child(ui)

	help_panel = PanelContainer.new()
	help_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.06, 0.045, 0.86)
	style.set_corner_radius_all(6)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	help_panel.add_theme_stylebox_override("panel", style)
	help_panel.position = Vector2(12.0, 12.0)
	ui.add_child(help_panel)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	help_panel.add_child(box)
	var title := _make_label("地形起伏模块 · 演示", 19, Color(1.0, 0.93, 0.70))
	box.add_child(title)
	help_label = _make_label(HELP_TEXT, 14, Color(0.94, 0.92, 0.86))
	box.add_child(help_label)
	tool_label = _make_label("", 16, Color(0.80, 0.95, 0.78))
	box.add_child(tool_label)
	status_label = _make_label("", 14, Color(0.94, 0.92, 0.86))
	box.add_child(status_label)

	help_panel.visible = not hide_ui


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


# 世界里的地名牌（跟着镜头缩放）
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
	label.position = p - Vector2(ms.x * 0.5, ms.y + entry[2])


func _place_signs() -> void:
	for i in signs.size():
		_place_sign(i)


func _load_tex(rel_path: String) -> Texture2D:
	var path := TEX_ROOT + rel_path
	var tex: Variant = load(path)
	if tex is Texture2D:
		return tex
	return RELIEF.load_texture(path)


# ---------------------------------------------------------------------------
# 示例地形
# ---------------------------------------------------------------------------
func _reset_showcase() -> void:
	_clear_objects()
	relief.clear()
	terrain.fill(T_GRASS)
	walk_path.clear()

	# ---- 地表 ----
	for y in range(13, 24):
		_set_terrain(Vector2i(6, y), T_WATER, false)
	for y in range(19, 24):
		for x in range(1, 6):
			_set_terrain(Vector2i(x, y), T_WATER, false)
	for y in range(16, 25):
		for x in range(17, 27):
			if Vector2(x - 22, y - 20).length() < 3.8 and (x * 7 + y * 13) % 5 != 0:
				_set_terrain(Vector2i(x, y), T_FOREST, false)
	for y in range(5, 11):
		_set_terrain(Vector2i(12, y), T_PATH, false)
	for k in range(0, 7):
		_set_terrain(Vector2i(12 + k, 10 + k), T_PATH, false)
	for y in range(13, 20):
		_set_terrain(Vector2i(14, y), T_PATH, false)
	for y in range(4, 7):
		for x in range(18, 21):
			_set_terrain(Vector2i(x, y), T_COBBLE, false)
	_set_terrain(Vector2i(21, 4), T_RUIN, false)
	_rebuild_type_image()

	# ---- ① 三层梯田：x 越小越高，一条石阶沿 x 穿过三层 ----
	for y in range(2, 8):
		for x in range(2, 11):
			var level := 3 - floori((x - 2) / 3.0)
			relief.set_level(Vector2i(x, y), level)
	relief.make_ramp(Vector2i(5, 4), relief.RAMP_LOW_X, true)
	relief.make_ramp(Vector2i(8, 4), relief.RAMP_LOW_X, true)
	relief.make_ramp(Vector2i(11, 4), relief.RAMP_LOW_X, true)

	# ---- ② 四层高崖：崖前一条石阶，每隔一级带一个落脚平台 ----
	for y in range(3, 9):
		for x in range(16, 23):
			relief.set_level(Vector2i(x, y), 4)
	relief.set_level(Vector2i(18, 9), 3)
	relief.set_level(Vector2i(18, 11), 2)
	relief.set_level(Vector2i(18, 13), 1)
	relief.make_ramp(Vector2i(18, 8), relief.RAMP_LOW_Y, true)
	relief.make_ramp(Vector2i(18, 10), relief.RAMP_LOW_Y, true)
	relief.make_ramp(Vector2i(18, 12), relief.RAMP_LOW_Y, true)
	relief.make_ramp(Vector2i(18, 14), relief.RAMP_LOW_Y, true)

	# ---- ③ 两层草山坡：中心一层高的土台，四面山坡下来，再一圈平台，再四面山坡到地面 ----
	# 山坡每道占两格（一格半层高）：1 格平顶 + 2 格坡 + 1 格平台 + 2 格坡；四角空着，成八边形
	var hill := Vector2i(10, 20)
	for y in range(16, 25):
		for x in range(6, 15):
			if absi(x - hill.x) + absi(y - hill.y) <= 4:
				relief.set_level(Vector2i(x, y), 1)
	relief.set_level(hill, 2)
	# 内圈：从一层平台升到两层平顶（坡脚在平台上，朝中心爬升）
	relief.make_slope(hill + Vector2i(2, 0), relief.RAMP_LOW_X)
	relief.make_slope(hill + Vector2i(-2, 0), relief.RAMP_HIGH_X)
	relief.make_slope(hill + Vector2i(0, -2), relief.RAMP_HIGH_Y)
	relief.make_slope(hill + Vector2i(0, 2), relief.RAMP_LOW_Y)
	# 外圈：从地面升到一层平台（坡脚在地面，朝中心爬升）
	for y in range(hill.y - 1, hill.y + 2):
		relief.make_slope(Vector2i(hill.x + 4, y), relief.RAMP_LOW_X)
		relief.make_slope(Vector2i(hill.x - 4, y), relief.RAMP_HIGH_X)
	for x in range(hill.x - 1, hill.x + 2):
		relief.make_slope(Vector2i(x, hill.y - 4), relief.RAMP_HIGH_Y)
		relief.make_slope(Vector2i(x, hill.y + 4), relief.RAMP_LOW_Y)

	# ---- ④ 临水崖壁：两层高，东边、南边都是水 ----
	for y in range(15, 19):
		for x in range(2, 6):
			relief.set_level(Vector2i(x, y), 2)

	# ---- 物件：[名字, 格x, 格y] ----
	var props := [
		["treePineLarge", 16, 3], ["treeGreen", 17, 3], ["treePink", 20, 3], ["treePineLarge", 21, 3],
		["treeGreen", 22, 3], ["treeYellow", 22, 4], ["bushClump", 22, 5], ["treeGreen", 22, 6],
		["treePink", 22, 7], ["treeGreen", 16, 5], ["bushClump", 16, 6], ["treeYellow", 16, 7],
		["treePineLarge", 16, 8], ["treeGreen", 17, 8], ["treePink", 19, 8], ["treePineLarge", 20, 8],
		["treeGreen", 21, 8], ["treeYellow", 22, 8],
		["treeGreen", 16, 10], ["treePineLarge", 20, 10], ["treeYellow", 22, 10], ["bushClump", 15, 9],
		["rocksA", 21, 12], ["treePink", 16, 12], ["treeGreen", 22, 13],
		["treePineLarge", 2, 3], ["treeGreen", 3, 6], ["bushClump", 2, 7], ["treePink", 6, 2],
		["treeGreen", 7, 6], ["treeYellow", 9, 2], ["treeGreen", 10, 7], ["bushClump", 9, 7],
		["treePineLarge", 10, 20], ["treeGreen", 8, 20], ["treeGreen", 12, 21], ["bushClump", 8, 22],
		["rocksA", 13, 20], ["treePink", 12, 18], ["treeGreen", 13, 23], ["bushClump", 7, 20],
		["rocksA", 7, 18], ["treeYellow", 12, 23],
		["treePineLarge", 3, 16], ["treeGreen", 4, 18],
		["treeGreen", 19, 18], ["treePineLarge", 21, 20], ["treePink", 23, 19], ["treeGreen", 24, 22],
		["treeYellow", 19, 22], ["bushClump", 22, 17], ["treeGreen", 25, 20], ["treeGreen", 13, 25],
		["rocksA", 15, 17], ["bushClump", 9, 15], ["treeYellow", 2, 12], ["bushClump", 20, 14],
	]
	for entry in props:
		_add_object(Vector2i(entry[1], entry[2]), String(entry[0]), false)

	if signs.is_empty():
		_add_sign("① 三层梯田 + 石阶", Vector2i(5, 2), 290.0)
		_add_sign("② 四层高崖 + 石阶", Vector2i(19, 5), 350.0)
		_add_sign("③ 两层山坡", Vector2i(10, 19), 330.0)
		_add_sign("④ 临水崖壁", Vector2i(3, 16), 330.0)

	walker_pos = Vector2(14.0, 12.0)
	walker_cell = Vector2i(14, 12)
	relief.rebuild()
	_refresh_walker()
	_resort()
	_flash("已重置成示例地形")


func _set_terrain(cell: Vector2i, t: int, flush := true) -> void:
	if not relief.in_bounds(cell):
		return
	terrain[cell.y * MAP_SIZE.x + cell.x] = t
	if flush:
		type_image.set_pixel(cell.x, cell.y, Color8(t, 0, 0, 255))
		type_tex.update(type_image)


func _rebuild_type_image() -> void:
	var bytes := PackedByteArray()
	bytes.resize(MAP_SIZE.x * MAP_SIZE.y * 4)
	for i in terrain.size():
		bytes[i * 4] = terrain[i]
		bytes[i * 4 + 3] = 255
	type_image = Image.create_from_data(MAP_SIZE.x, MAP_SIZE.y, false, Image.FORMAT_RGBA8, bytes)
	type_tex.update(type_image)


func get_terrain(cell: Vector2i) -> int:
	if not relief.in_bounds(cell):
		return T_GRASS
	return terrain[cell.y * MAP_SIZE.x + cell.x]


# ---------------------------------------------------------------------------
# 物件与排序（做法与项目 WorldObjectView.ResortSprites 相同：按脚底 y 排序后发 z_index）
# ---------------------------------------------------------------------------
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


# 排序节点的 y 是排序键；立绘是它的子节点，往下挪到地表的位置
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


# 把起伏条带和物件、角色放进同一个序列排序，再按名次发 z_index。
# 接入大地图时只需要把 relief.band_nodes() 也加进 ResortSprites 的排序列表。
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


# ---------------------------------------------------------------------------
# 角色
# ---------------------------------------------------------------------------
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


# 能不能从 cur 走到 n。高差靠 relief.can_step 判断；斜穿时不许贴着物件拐过去。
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


# ---------------------------------------------------------------------------
# 输入
# ---------------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_on_key(event)
	elif event is InputEventMouseButton:
		_on_mouse_button(event)
	elif event is InputEventMouseMotion:
		_on_mouse_motion(event)


func _on_key(event: InputEventKey) -> void:
	var code: int = event.keycode
	if code == 0:
		code = event.physical_keycode
	if event.ctrl_pressed and code == KEY_S:
		_save()
		return
	if event.ctrl_pressed and code == KEY_L:
		_load()
		return
	if event.ctrl_pressed:
		return
	match code:
		KEY_Q:
			_set_tool(TOOL_LOOK)
		KEY_1:
			_set_tool(TOOL_RAISE)
		KEY_2:
			_set_tool(TOOL_STAIR)
		KEY_3:
			_set_tool(TOOL_SLOPE)
		KEY_4:
			_set_tool(TOOL_TERRAIN)
		KEY_5:
			_set_tool(TOOL_PROP)
		KEY_TAB:
			_cycle_brush()
		KEY_SPACE:
			debug_on = not debug_on
			debug_layer.visible = debug_on
			debug_layer.queue_redraw()
		KEY_R:
			_reset_showcase()
			_update_cursor()
		KEY_F:
			_focus_cell(walker_cell, camera.zoom.x)
		KEY_H:
			help_panel.visible = not help_panel.visible
			help_label.visible = help_panel.visible


func _set_tool(value: int) -> void:
	tool = value
	last_paint = Vector2i(-1, -1)
	_update_tool_label()
	_update_cursor()


func _cycle_brush() -> void:
	if tool == TOOL_TERRAIN:
		var i := BRUSH_TERRAIN.find(terrain_brush)
		terrain_brush = BRUSH_TERRAIN[(i + 1) % BRUSH_TERRAIN.size()]
		_flash("地表刷：%s" % TERRAIN_NAMES[terrain_brush])
	elif tool == TOOL_PROP:
		prop_index = (prop_index + 1) % PROP_ORDER.size()
		_flash("物件：%s" % PROP_ORDER[prop_index])
	else:
		_set_tool((tool + 1) % TOOL_NAMES.size())
	_update_tool_label()


func _on_mouse_button(event: InputEvent) -> void:
	if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
		_zoom_by(1.12)
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
		_zoom_by(1.0 / 1.12)
	elif event.button_index == MOUSE_BUTTON_MIDDLE:
		panning = event.pressed
	elif event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			if tool == TOOL_LOOK:
				if event.button_index == MOUSE_BUTTON_LEFT:
					_order_walk(hover_cell)
			else:
				_apply_tool(hover_cell, event.button_index == MOUSE_BUTTON_RIGHT)
				last_paint = hover_cell
		else:
			last_paint = Vector2i(-1, -1)


func _on_mouse_motion(event: InputEvent) -> void:
	if panning:
		camera.position -= event.relative / camera.zoom.x
	elif tool != TOOL_LOOK and hover_cell != last_paint:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_apply_tool(hover_cell, false)
			last_paint = hover_cell
		elif Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			_apply_tool(hover_cell, true)
			last_paint = hover_cell


func _apply_tool(cell: Vector2i, right: bool) -> void:
	if not relief.in_bounds(cell):
		return
	match tool:
		TOOL_RAISE:
			relief.raise_cell(cell, -1 if right else 1)
			relief.rebuild()
		TOOL_STAIR, TOOL_SLOPE:
			if right:
				relief.clear_ramp(cell)
			elif relief.auto_ramp(cell, tool == TOOL_STAIR) == 0:
				_flash("做不了：这格两侧相对的邻格要正好差一层（例如一边 2 层、一边 1 层）")
			relief.rebuild()
		TOOL_TERRAIN:
			_set_terrain(cell, T_GRASS if right else terrain_brush)
			reach_valid = false
		TOOL_PROP:
			if right:
				_remove_object(cell)
			else:
				_add_object(cell, PROP_ORDER[prop_index])


func _zoom_by(factor: float) -> void:
	var centre := get_viewport_rect().size * 0.5
	var mouse := get_global_mouse_position()
	var offset := mouse - camera.position
	var old_zoom := camera.zoom.x
	var z := clampf(old_zoom * factor, ZOOM_MIN, ZOOM_MAX)
	camera.zoom = Vector2(z, z)
	# 缩放后让镜头对着同一个世界点，鼠标底下那一点不动
	camera.position = mouse - offset * (old_zoom / z)


func _focus_cell(cell: Vector2i, zoom: float) -> void:
	camera.zoom = Vector2(zoom, zoom)
	camera.position = relief.surface_pos(Vector2(cell))


func _process(delta: float) -> void:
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
	_update_walk(delta)
	_update_hover()


# ---------------------------------------------------------------------------
# 鼠标拾取 / 光标 / 状态栏
# ---------------------------------------------------------------------------
# 沿视线（从高处往低处）找第一个表面：先按最高层算落点，落点所在格的表面够高就算点到它。
func _pick_cell(world_pos: Vector2) -> Vector2i:
	var u := world_pos - Vector2(relief.origin.x, relief.half_h)
	var a: float = u.x / relief.half_w            # fx - fy
	var b0: float = u.y / relief.half_h           # z = 0 时的 fx + fy
	var z: float = float(relief.max_level()) * relief.rise
	while z >= -1.0:
		var b: float = b0 + z / relief.half_h
		var fx := (a + b) * 0.5
		var fy := (b - a) * 0.5
		var cell := Vector2i(floori(fx + 0.5), floori(fy + 0.5))
		if relief.in_bounds(cell) and relief.surface_height(cell, Vector2(fx, fy)) >= z - 0.5:
			return cell
		z -= relief.rise * 0.25
	return Vector2i(floori((a + b0) * 0.5 + 0.5), floori((b0 - a) * 0.5 + 0.5))


func _update_hover() -> void:
	var cell := _pick_cell(get_global_mouse_position())
	if cell != hover_cell:
		hover_cell = cell
		_update_cursor()
	_update_status()


func _update_cursor() -> void:
	if hide_ui or not relief.in_bounds(hover_cell):
		cursor_fill.polygon = PackedVector2Array()
		cursor_line.points = PackedVector2Array()
		return
	var c := hover_cell
	var pts := PackedVector2Array([
		relief.surface_pos(Vector2(c.x - 0.5, c.y - 0.5)),
		relief.surface_pos(Vector2(c.x + 0.5, c.y - 0.5)),
		relief.surface_pos(Vector2(c.x + 0.5, c.y + 0.5)),
		relief.surface_pos(Vector2(c.x - 0.5, c.y + 0.5)),
	])
	cursor_fill.polygon = pts
	cursor_line.points = pts
	var color := Color(1.0, 0.95, 0.55, 0.9)
	var fill := Color(1.0, 0.95, 0.55, 0.16)
	if tool == TOOL_LOOK:
		_ensure_reach()
		if reach.has(c) or c == walker_cell:
			color = Color(0.55, 1.0, 0.60, 0.95)
			fill = Color(0.55, 1.0, 0.60, 0.16)
		else:
			color = Color(1.0, 0.45, 0.40, 0.95)
			fill = Color(1.0, 0.45, 0.40, 0.14)
	cursor_line.default_color = color
	cursor_fill.color = fill


func _update_tool_label() -> void:
	var text := "[%d] %s：%s" % [tool, TOOL_NAMES[tool], TOOL_HINTS[tool]]
	if tool == TOOL_TERRAIN:
		text += "    当前地表：%s" % TERRAIN_NAMES[terrain_brush]
	elif tool == TOOL_PROP:
		text += "    当前物件：%s" % PROP_ORDER[prop_index]
	tool_label.text = text


func _update_status() -> void:
	var now := Time.get_ticks_msec()
	var text := ""
	if flash_text != "" and now < flash_until:
		text = flash_text + "\n"
	elif flash_text != "":
		flash_text = ""
	if relief.in_bounds(hover_cell):
		var c := hover_cell
		var lv: int = relief.get_level(c)
		var rp: int = relief.get_ramp(c) & 7
		var shape := "平地"
		if rp != 0:
			shape = "石阶" if relief.is_stair(c) else "山坡"
		var z: float = relief.height_at(Vector2(c))
		_ensure_reach()
		var walkable := "能走到" if reach.has(c) or c == walker_cell else "走不到"
		text += "悬停格 (%d, %d)   第 %d 层 %s   高 %.0f   地表：%s   %s" % [
			c.x, c.y, lv, shape, z, TERRAIN_NAMES[get_terrain(c)], walkable]
		var anchor: Node2D = occupied.get(c)
		if anchor != null:
			text += "   物件：%s" % String(anchor.get_meta("prop"))
	else:
		text += "鼠标移到地图上可以查看格子信息"
	status_label.text = text


func _flash(message: String) -> void:
	flash_text = message
	flash_until = Time.get_ticks_msec() + 2600


# ---------------------------------------------------------------------------
# 调试叠加层
# ---------------------------------------------------------------------------
func draw_debug(canvas: Node2D) -> void:
	var font := ThemeDB.fallback_font
	var show_text := camera.zoom.x >= 0.4
	for y in MAP_SIZE.y:
		for x in MAP_SIZE.x:
			var c := Vector2i(x, y)
			var lv: int = relief.get_level(c)
			var code: int = relief.get_ramp(c)
			var rp := code & 7
			var color := Color(1.0, 1.0, 1.0, 0.16)
			if lv > 0:
				color = Color(1.0, 0.82, 0.25, 0.85) if rp == 0 else Color(0.45, 0.90, 1.0, 0.9)
			var pts := PackedVector2Array([
				relief.surface_pos(Vector2(x - 0.5, y - 0.5)),
				relief.surface_pos(Vector2(x + 0.5, y - 0.5)),
				relief.surface_pos(Vector2(x + 0.5, y + 0.5)),
				relief.surface_pos(Vector2(x - 0.5, y + 0.5)),
				relief.surface_pos(Vector2(x - 0.5, y - 0.5)),
			])
			canvas.draw_polyline(pts, color, 1.0)
			if rp != 0:
				# 坡向线：从低边中点指向高边中点
				var side := HIGH_SIDE[rp]
				var low := Vector2(c) - Vector2(side) * 0.45
				var high := Vector2(c) + Vector2(side) * 0.45
				canvas.draw_line(relief.surface_pos(low), relief.surface_pos(high), Color(0.2, 0.1, 0.0, 0.9), 2.0)
			if lv > 0 and show_text:
				var tag := str(lv)
				if rp != 0:
					tag += "阶" if (code & relief.RAMP_STAIR) != 0 else "坡"
				canvas.draw_string(font, relief.surface_pos(Vector2(x, y)) + Vector2(-8.0, 5.0), tag,
					HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color(0.1, 0.08, 0.04, 1.0))


# ---------------------------------------------------------------------------
# 存 / 读
# ---------------------------------------------------------------------------
func _save() -> void:
	var objects := []
	for anchor in anchors:
		if is_instance_valid(anchor):
			var cell: Vector2i = anchor.get_meta("cell")
			objects.append([cell.x, cell.y, String(anchor.get_meta("prop"))])
	var data := {
		"size": [MAP_SIZE.x, MAP_SIZE.y],
		"relief": relief.to_dict(),
		"terrain": Marshalls.raw_to_base64(terrain),
		"walker": [walker_pos.x, walker_pos.y],
		"objects": objects,
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		_flash("保存失败：" + error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(data))
	file.close()
	_flash("已保存到 " + SAVE_PATH)


func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		_flash("还没有存档：" + SAVE_PATH)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not parsed is Dictionary:
		_flash("存档读不出来")
		return
	var data: Dictionary = parsed
	var size: Array = data.get("size", [])
	if size.size() != 2 or int(size[0]) != MAP_SIZE.x or int(size[1]) != MAP_SIZE.y:
		_flash("存档的地图尺寸和当前演示不一致")
		return
	walk_path.clear()
	relief.from_dict(data.get("relief", {}))
	var raw: PackedByteArray = Marshalls.base64_to_raw(String(data.get("terrain", "")))
	if raw.size() == terrain.size():
		terrain = raw.duplicate()
		_rebuild_type_image()
	_clear_objects()
	var objects: Array = data.get("objects", [])
	for entry in objects:
		_add_object(Vector2i(int(entry[0]), int(entry[1])), String(entry[2]), false)
	var wp: Array = data.get("walker", [14.0, 12.0])
	walker_pos = Vector2(float(wp[0]), float(wp[1]))
	reach_valid = false
	relief.rebuild()
	_refresh_walker()
	_resort()
	_update_cursor()
	_flash("已读取 " + SAVE_PATH)


# ---------------------------------------------------------------------------
# 命令行截图
# ---------------------------------------------------------------------------
func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			shot_path = arg.trim_prefix("--shot=")
		elif arg.begins_with("--tour="):
			tour_prefix = arg.trim_prefix("--tour=")
		elif arg.begins_with("--at="):
			var parts := arg.trim_prefix("--at=").split(",")
			if parts.size() == 2:
				start_cell = Vector2i(int(parts[0]), int(parts[1]))
		elif arg.begins_with("--zoom="):
			start_zoom = float(arg.trim_prefix("--zoom="))
		elif arg == "--no-ui":
			hide_ui = true
		elif arg == "--debug":
			debug_on = true
		elif arg.begins_with("--wait="):
			shot_wait = maxi(2, int(arg.trim_prefix("--wait=")))


func _take_shot() -> void:
	for i in shot_wait:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png(shot_path)
	print("TerrainRelief demo: 截图 %s -> %s" % [shot_path, error_string(err)])
	for band in relief.band_nodes():
		var mesh: ArrayMesh = band.mesh
		var surfaces := mesh.get_surface_count()
		var count := 0
		if surfaces > 0:
			count = mesh.surface_get_array_len(0)
		print("  条带 y=%.2f 顶点 %d" % [band.position.y, count])
	get_tree().quit()


# 一次把几个地方各拍一张：--tour=<路径前缀>，输出 <前缀>_<名字>.png
func _take_tour() -> void:
	await get_tree().process_frame
	for view in TOUR:
		_focus_cell(Vector2i(int(view[1]), int(view[2])), float(view[3]))
		for i in shot_wait:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := "%s_%s.png" % [tour_prefix, String(view[0])]
		var err := get_viewport().get_texture().get_image().save_png(path)
		print("TerrainRelief demo: 截图 %s -> %s" % [path, error_string(err)])
	get_tree().quit()
