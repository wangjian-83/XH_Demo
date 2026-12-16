extends Node2D

## 独立试验模块：平原 + 一级断崖（乱石砌挡土墙）+ 嵌墙石阶。
## 墙面/石阶材质裁自用户参考图（wallStrip.png / stairStrip.png，按等距斜率去斜）。
## 本模块只读引用现有贴图资源，不依赖、不修改主项目的任何脚本/着色器/场景。
## 运行：Godot_v4.5.2-stable_win64.exe --path . res://Assets/PlateauLab/PlateauLab.tscn
## 交互：滚轮缩放、按住拖动平移、点击地面让小人走过去、ESC 退出。
## 调试参数（-- 之后）：--shot 截图退出；--zoom=、--focus=x,y 定镜头；
##   --walk-test 自动走位验证并截图；--dump-map 打印高度图；--debug-hits 墙面命中伪彩。

const SHADER := preload("res://Assets/PlateauLab/PlateauGround.gdshader")
const TILE_W := 176.0
const TILE_H := 88.0
const W := 28
const H := 28
const RISE := TILE_H * 0.5
const WALK_SPEED := 6.5

const GRASS := 0
const DIRT := 1
const FOREST := 2

const TEX_DIR_TILES := "res://Assets/Resources/Texture/tiles/"
const TEX_DIR_TERRAIN := "res://Assets/Resources/Texture/world/terrain/"

var tiles: Array = []
var elev: Array = []
var stair: Dictionary = {}
var blocked: Dictionary = {}

var token: Node2D
var tokenCell := Vector2i(11, 18)
var movePath: Array = []
var moving := false

var shotMode := OS.get_cmdline_user_args().has("--shot")
var zoom := 0.95
var dragging := false


func _ready() -> void:
	BuildMap()
	BuildScene()
	if shotMode:
		for _i in range(3):
			await RenderingServer.frame_post_draw
		var _file := "res://Assets/PlateauLab/shot.png"
		var _image := get_viewport().get_texture().get_image()
		print("LAB_SHOT ", _image.save_png(_file), " ", _file)
		get_tree().quit(0)
	elif OS.get_cmdline_user_args().has("--walk-test"):
		await WalkTest()


## 自动走位验证：从平地走到台面上（必经梯口），途中有一步留在楼梯格上截一张。
func WalkTest() -> void:
	await get_tree().create_timer(0.2).timeout
	WalkTo(Vector2i(13, 13))
	var _midShot := false
	while moving:
		if not _midShot and stair.has(tokenCell):
			_midShot = true
			for _i in range(3):
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://Assets/PlateauLab/shotWalkMid.png")
			print("LAB_WALK stair cell ", tokenCell, " lift ", CellLift(tokenCell))
		await get_tree().process_frame
	for _i in range(3):
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://Assets/PlateauLab/shotWalkEnd.png")
	print("LAB_WALK end cell ", tokenCell, " lift ", CellLift(tokenCell), " pos ", token.position)
	get_tree().quit(0)


# ------------------------------------------------------------------ 测试小地图

## 台地轮廓：每行 [y, x0, x1]。
## 两条朝镜头的边（+x / +y）必须是整段直边：错台会在等距投影里把
## 外格的台顶楔进里格立面中段，墙带被草楔打断；直边 + 贴图波浪才是参考图的样子。
const ROWS := [
	[7, 11, 16], [8, 10, 16], [9, 9, 16], [10, 9, 16], [11, 9, 16],
	[12, 9, 16], [13, 9, 16], [14, 9, 16], [15, 9, 16],
]


func BuildMap() -> void:
	tiles = []
	elev = []
	stair = {}
	blocked = {}
	for _y in range(H):
		var _row: Array = []
		var _elevRow: Array = []
		for _x in range(W):
			_row.append(GRASS)
			_elevRow.append(0)
		tiles.append(_row)
		elev.append(_elevRow)
	# 地表变化：一处土坡、一处林地，纯为层次参照。
	Blob(DIRT, Vector2i(5, 21), 2.6)
	Blob(FOREST, Vector2i(23, 7), 2.4)
	# 台地：按行表落格。
	var _cells: Array = []
	var _seen: Dictionary = {}
	for _band in ROWS:
		for _x in range(int(_band[1]), int(_band[2]) + 1):
			var _cell := Vector2i(_x, int(_band[0]))
			_cells.append(_cell)
			_seen[_cell] = true
	# 沿格：八邻有台外格即沿。
	var _rim: Array = []
	for _cell in _cells:
		var _edge := false
		for _ny in range(-1, 2):
			for _nx in range(-1, 2):
				if _nx == 0 and _ny == 0:
					continue
				if not _seen.has(_cell + Vector2i(_nx, _ny)):
					_edge = true
					break
			if _edge:
				break
		if _edge:
			_rim.append(_cell)
	for _cell in _cells:
		elev[_cell.y][_cell.x] = 1
	for _cell in _rim:
		blocked[_cell] = true
	# 石阶：朝 +_y、最靠屏幕下方的一段直墙，做成两格宽梯口。
	var _seed := Vector2i(-1, -1)
	for _cell in _rim:
		if not StairExposed(_cell, _seen):
			continue
		if _seed.x < 0 or _cell.x + _cell.y > _seed.x + _seed.y:
			_seed = _cell
	var _stairCells: Array = []
	if _seed.x >= 0:
		# 一格宽梯段：贴着拐角石留出一格墙，楼梯像嵌在墙线上的窄梯。
		var _left: Vector2i = _seed + Vector2i(-1, 0)
		_stairCells = [_left if StairExposed(_left, _seen) else _seed]
	for _cell in _stairCells:
		blocked.erase(_cell)
		stair[_cell] = true
	print("LAB stair ", _stairCells)
	if OS.get_cmdline_user_args().has("--dump-map"):
		var _head := "LAB_MAP    "
		for _x in range(W):
			_head += str(_x % 10)
		print(_head)
		for _y in range(H):
			var _row := "LAB_MAP %2d " % _y
			for _x in range(W):
				if stair.has(Vector2i(_x, _y)):
					_row += "S"
				elif int(elev[_y][_x]) > 0:
					_row += "#"
				else:
					_row += "."
			print(_row)


## 这条 +y 面能放楼梯：本格抬高、+y 外邻是平地（且不是林地）。
func StairExposed(cell: Vector2i, seen: Dictionary) -> bool:
	if not seen.has(cell):
		return false
	var _outside: Vector2i = cell + Vector2i(0, 1)
	if _outside.y >= H or seen.has(_outside):
		return false
	return int(tiles[_outside.y][_outside.x]) != FOREST


func Blob(terrain: int, center: Vector2i, radius: float) -> void:
	for _dy in range(-ceili(radius), ceili(radius) + 1):
		for _dx in range(-ceili(radius), ceili(radius) + 1):
			var _cell := center + Vector2i(_dx, _dy)
			if _cell.x < 1 or _cell.y < 1 or _cell.x >= W - 1 or _cell.y >= H - 1:
				continue
			var _d := Vector2(_dx, _dy)
			if _d.length() > radius or _d.length() > radius - 0.8 and (_dx * 7 + _dy * 13) % 2 == 0:
				continue
			if int(tiles[_cell.y][_cell.x]) != GRASS:
				continue
			tiles[_cell.y][_cell.x] = terrain


# ------------------------------------------------------------------ 场景与渲染

func BuildScene() -> void:
	var _mapSize := Vector2((W + H) * TILE_W * 0.5, (W + H) * TILE_H * 0.5)
	var _material := ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("tex_grass_plain", load(TEX_DIR_TILES + "grassPlain.webp"))
	_material.set_shader_parameter("tex_grass_tufts", load(TEX_DIR_TILES + "grassTufts.webp"))
	_material.set_shader_parameter("tex_grass_flowers", load(TEX_DIR_TILES + "grassFlowers.webp"))
	_material.set_shader_parameter("tex_dirt", load(TEX_DIR_TERRAIN + "dirt.webp"))
	_material.set_shader_parameter("tex_forest", load(TEX_DIR_TERRAIN + "forest.webp"))
	_material.set_shader_parameter("tex_path_dirt", load(TEX_DIR_TERRAIN + "dirtPath.webp"))
	# 墙面 / 石阶材质：直接裁自用户参考图（Assets/PlateauLab/*.png）。
	_material.set_shader_parameter("tex_wall", load("res://Assets/PlateauLab/wallStrip.png"))
	_material.set_shader_parameter("tex_stair", load("res://Assets/PlateauLab/stairStrip.png"))
	_material.set_shader_parameter("wall_tile_px", 142.0)
	var _laneMin := 1.0e9
	var _laneMax := -1.0e9
	for _cell in stair.keys():
		var _c: int = _cell.x - _cell.y
		_laneMin = minf(_laneMin, float(_c - 1) * TILE_W * 0.5)
		_laneMax = maxf(_laneMax, float(_c) * TILE_W * 0.5)
	if _laneMin > _laneMax:
		_laneMin = 0.0
		_laneMax = 0.0
	_material.set_shader_parameter("stair_lane", Vector2(_laneMin, _laneMax))
	var _stairY := -1.0
	for _cell in stair.keys():
		_stairY = float(_cell.y) + 0.5
		break
	_material.set_shader_parameter("stair_boundary", _stairY)
	_material.set_shader_parameter("stair_on", 0.0 if stair.is_empty() else 1.0)
	print("LAB stair lane ", _laneMin, " .. ", _laneMax, " boundary ", _stairY)
	if OS.get_cmdline_user_args().has("--debug-hits"):
		_material.set_shader_parameter("debug_hits", 1.0)
	_material.set_shader_parameter("tex_cells", 4.0)
	_material.set_shader_parameter("blend_radius", 1.45)
	_material.set_shader_parameter("warp_amount", 0.75)
	_material.set_shader_parameter("brightness", 1.0)

	# type_map：R=地形号、G=高度位（255=台面）、B=楼梯位（64）。
	var _words := PackedInt32Array()
	_words.resize(W * H)
	for _y in range(H):
		for _x in range(W):
			var _elevated := 255.0 if int(elev[_y][_x]) > 0 else 0.0
			var _stair := 64.0 if stair.has(Vector2i(_x, _y)) else 0.0
			_words[_y * W + _x] = RgbaWord(Color(
				float(int(tiles[_y][_x])) / 255.0, _elevated / 255.0, _stair / 255.0, 1.0))
	var _image := Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, _words.to_byte_array())
	var _texture := ImageTexture.create_from_image(_image)
	_material.set_shader_parameter("type_map", _texture)
	_material.set_shader_parameter("map_size", Vector2(W, H))
	_material.set_shader_parameter("rect_size", _mapSize)
	_material.set_shader_parameter("origin_offset", Vector2(H * TILE_W * 0.5, TILE_H * 0.5))
	_material.set_shader_parameter("half_w", TILE_W * 0.5)
	_material.set_shader_parameter("half_h", TILE_H * 0.5)
	_material.set_shader_parameter("rise", RISE)

	var _backdrop := ColorRect.new()
	_backdrop.color = Color(0.10, 0.12, 0.10, 1.0)
	_backdrop.position = Vector2.ZERO
	_backdrop.size = Vector2(6000, 6000)
	_backdrop.z_index = -1
	add_child(_backdrop)

	var _ground := ColorRect.new()
	_ground.material = _material
	_ground.position = Vector2.ZERO
	_ground.size = _mapSize
	_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ground)

	# 参照树：台面上的抬 rise，台下的不抬。
	for _entry in [
		[Vector2i(12, 9), true], [Vector2i(15, 10), true], [Vector2i(11, 12), true],
		[Vector2i(21, 15), false], [Vector2i(7, 17), false], [Vector2i(18, 20), false],
	]:
		AddTreeMarker(_entry[0], bool(_entry[1]))
	AddToken()
	AddHint()

	# 镜头：台地居中。
	var _focus := CellGroundPos(Vector2i(13, 12))
	var _zoom := 0.8
	for _arg in OS.get_cmdline_user_args():
		var _text := str(_arg)
		if _text.begins_with("--zoom="):
			_zoom = maxf(0.2, float(_text.trim_prefix("--zoom=")))
		elif _text.begins_with("--focus="):
			var _parts := _text.trim_prefix("--focus=").split(",")
			if _parts.size() == 2 and _parts[0].is_valid_int() and _parts[1].is_valid_int():
				_focus = CellGroundPos(Vector2i(int(_parts[0]), int(_parts[1])))
	zoom = _zoom
	scale = Vector2(zoom, zoom)
	position = get_viewport_rect().size * 0.5 - _focus * zoom


func RgbaWord(color: Color) -> int:
	var _r := int(clampf(color.r * 255.0, 0.0, 255.0))
	var _g := int(clampf(color.g * 255.0, 0.0, 255.0))
	var _b := int(clampf(color.b * 255.0, 0.0, 255.0))
	var _a := int(clampf(color.a * 255.0, 0.0, 255.0))
	var _word := _r | (_g << 8) | (_b << 16) | (_a << 24)
	if _word >= 0x80000000:
		_word -= 0x100000000
	return _word


func CellGroundPos(cell: Vector2i) -> Vector2:
	return Vector2(
		(cell.x - cell.y) * TILE_W * 0.5 + H * TILE_W * 0.5,
		(cell.x + cell.y) * TILE_H * 0.5 + TILE_H * 0.5)


## 这格在画面上的落脚点：台面/石阶按高度抬，平地不抬。
func CellLift(cell: Vector2i) -> float:
	if cell.x < 0 or cell.y < 0 or cell.y >= H or cell.x >= W:
		return 0.0
	if stair.has(cell):
		return RISE * 0.5
	return RISE if int(elev[cell.y][cell.x]) > 0 else 0.0


func AddTreeMarker(cell: Vector2i, high: bool) -> void:
	var _pos := CellGroundPos(cell)
	if high:
		_pos.y -= RISE
	var _holder := Node2D.new()
	_holder.position = _pos
	var _shadow := Polygon2D.new()
	var _ellipse := PackedVector2Array()
	for _i in range(16):
		var _a := TAU * float(_i) / 16.0
		_ellipse.append(Vector2(cos(_a) * 26.0, sin(_a) * 10.0))
	_shadow.polygon = _ellipse
	_shadow.color = Color(0.0, 0.0, 0.0, 0.16)
	_holder.add_child(_shadow)
	var _trunk := Polygon2D.new()
	_trunk.polygon = PackedVector2Array([
		Vector2(-4, 0), Vector2(4, 0), Vector2(3, -30), Vector2(-3, -30)])
	_trunk.color = Color(0.35, 0.24, 0.16)
	_holder.add_child(_trunk)
	var _canopy := Polygon2D.new()
	_canopy.polygon = PackedVector2Array([
		Vector2(0, -96), Vector2(26, -38), Vector2(-26, -38)])
	_canopy.color = Color(0.23, 0.43, 0.23)
	_holder.add_child(_canopy)
	add_child(_holder)


# ------------------------------------------------------------------ 小人（演示上下台）

func AddToken() -> void:
	token = Node2D.new()
	var _shadow := Polygon2D.new()
	var _ellipse := PackedVector2Array()
	for _i in range(16):
		var _a := TAU * float(_i) / 16.0
		_ellipse.append(Vector2(cos(_a) * 15.0, sin(_a) * 7.0))
	_shadow.polygon = _ellipse
	_shadow.color = Color(0.0, 0.0, 0.0, 0.25)
	token.add_child(_shadow)
	var _body := Polygon2D.new()
	var _circle := PackedVector2Array()
	for _i in range(18):
		var _a := TAU * float(_i) / 18.0
		_circle.append(Vector2(cos(_a) * 11.0, -18.0 + sin(_a) * 11.0))
	_body.polygon = _circle
	_body.color = Color(0.90, 0.86, 0.72)
	token.add_child(_body)
	var _ring := Polygon2D.new()
	var _ringPts := PackedVector2Array()
	for _i in range(18):
		var _a := TAU * float(_i) / 18.0
		_ringPts.append(Vector2(cos(_a) * 11.0, -18.0 + sin(_a) * 11.0))
	_ring.polygon = _ringPts
	_ring.color = Color(0.22, 0.30, 0.20)
	_ring.position = Vector2(1.5, 1.5)
	token.add_child(_ring)
	token.move_child(_ring, 0)
	add_child(token)
	tokenCell = Vector2i(11, 18)
	token.position = CellGroundPos(tokenCell) - Vector2(0, CellLift(tokenCell))


func AddHint() -> void:
	var _layer := CanvasLayer.new()
	add_child(_layer)
	var _label := Label.new()
	_label.text = "PlateauLab 试验模块 · 滚轮缩放 · 拖动平移 · 点击行走 · ESC 退出"
	_label.position = Vector2(12, 10)
	_label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.9))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_label.add_theme_constant_override("outline_size", 4)
	_layer.add_child(_label)


# ------------------------------------------------------------------ 输入：镜头与点击行走

func _unhandled_input(event: InputEvent) -> void:
	if shotMode:
		return
	if event is InputEventMouseButton:
		var _button := event as InputEventMouseButton
		if _button.button_index == MOUSE_BUTTON_WHEEL_UP and _button.pressed:
			ZoomAt(1.1, _button.position)
		elif _button.button_index == MOUSE_BUTTON_WHEEL_DOWN and _button.pressed:
			ZoomAt(1.0 / 1.1, _button.position)
		elif _button.button_index == MOUSE_BUTTON_RIGHT:
			dragging = _button.pressed
		elif _button.button_index == MOUSE_BUTTON_LEFT and _button.pressed:
			WalkTo(PickCell(get_local_mouse_position()))
	elif event is InputEventMouseMotion and dragging:
		position += (event as InputEventMouseMotion).relative
	elif event is InputEventKey:
		var _key := event as InputEventKey
		if _key.pressed and _key.keycode == KEY_ESCAPE:
			get_tree().quit(0)


func ZoomAt(factor: float, anchor: Vector2) -> void:
	var _before := (anchor - position) / scale.x
	scale = Vector2(scale.x * factor, scale.y * factor)
	zoom = scale.x
	position = anchor - _before * scale.x


## 点选换算：先按"台顶整体上移 rise"回推，命中台面上的可走格就用它；
## 再按半格回推认楼梯格；都不中按平地反推（墙带像素落到墙脚平地）。
func PickCell(local: Vector2) -> Vector2i:
	var _full := CellAtLocal(local + Vector2(0.0, RISE))
	if _full.x >= 0 and CellLift(_full) > 0.0 and Walkable(_full):
		return _full
	var _half := CellAtLocal(local + Vector2(0.0, RISE * 0.5))
	if _half.x >= 0 and stair.has(_half):
		return _half
	return CellAtLocal(local)


func CellAtLocal(local: Vector2) -> Vector2i:
	var _u := local - Vector2(H * TILE_W * 0.5, TILE_H * 0.5)
	var _fx := floori((_u.x / (TILE_W * 0.5) + _u.y / (TILE_H * 0.5)) * 0.5 + 0.5)
	var _fy := floori((_u.y / (TILE_H * 0.5) - _u.x / (TILE_W * 0.5)) * 0.5 + 0.5)
	var _cell := Vector2i(_fx, _fy)
	if _cell.x < 0 or _cell.y < 0 or _cell.x >= W or _cell.y >= H:
		return Vector2i(-1, -1)
	return _cell


func Walkable(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= W or cell.y >= H:
		return false
	return not blocked.has(cell)


func WalkTo(target: Vector2i) -> void:
	if target.x < 0 or not Walkable(target) or moving:
		return
	var _path := Bfs(tokenCell, target)
	if _path.size() < 2:
		return
	movePath = _path.slice(1)
	moving = true
	Advance()


func Advance() -> void:
	while not movePath.is_empty():
		var _next: Vector2i = movePath.pop_front()
		if not Walkable(_next):
			continue
		var _toLift := CellLift(_next)
		tokenCell = _next
		var _tween := create_tween()
		var _start := token.position
		var _end := CellGroundPos(_next) - Vector2(0, _toLift)
		_tween.tween_method(func(v: float) -> void:
			token.position = _start.lerp(_end, v),
			0.0, 1.0, 1.0 / WALK_SPEED)
		await _tween.finished
	moving = false


func Bfs(from: Vector2i, to: Vector2i) -> Array:
	var _queue: Array = [from]
	var _parent: Dictionary = {from: from}
	var _head := 0
	while _head < _queue.size():
		var _cell: Vector2i = _queue[_head]
		_head += 1
		if _cell == to:
			break
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var _next: Vector2i = _cell + _dir
			if _parent.has(_next) or not Walkable(_next):
				continue
			_parent[_next] = _cell
			_queue.append(_next)
	if not _parent.has(to):
		return []
	var _path: Array = []
	var _cursor := to
	while _cursor != from:
		_path.append(_cursor)
		_cursor = _parent[_cursor]
	_path.append(from)
	_path.reverse()
	return _path
