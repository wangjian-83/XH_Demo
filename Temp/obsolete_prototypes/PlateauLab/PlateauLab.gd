extends Node2D

## 自己搭的小试验场 , 平原上有一段乱石砌的挡土墙断崖 , 墙里嵌着窄石阶 .
## 墙和石阶的贴图从参考图裁出来的 , 按等距斜率去斜 .
## 只读现有贴图资源 , 不改主项目的脚本 , 着色器和场景 .
## 滚轮缩放 , 右键拖动镜头 , 左键点地面小人会走过去 , ESC 退出 .
## 加 --shot 截完图就退 , --zoom 和 --focus 定初始镜头 .
## 加 walk test 参数会让小人自动走一趟楼梯并截两张图 , 加 debug hits 会把墙面命中涂成伪彩 .
## 加 dump map 参数把高度图打到控制台 .

const SHADER := preload("res://Temp/obsolete_prototypes/PlateauLab/PlateauGround.gdshader")
# 单格宽度像素.
const TILE_W := 176.0
# 单格高度像素.
const TILE_H := 88.0
# 地图横向格数.
const W := 28
# 地图纵向格数.
const H := 28
# 台面相对平地的抬高像素.
const RISE := TILE_H * 0.5
# 小人行走速度, 格每秒.
const WALK_SPEED := 6.5

# 草地地形编号.
const GRASS := 0
# 泥土地形编号.
const DIRT := 1
# 林地地形编号.
const FOREST := 2

# 地表贴图目录.
const TEX_DIR_TILES := "res://Assets/Resources/Texture/tiles/"
# 世界地形贴图目录.
const TEX_DIR_TERRAIN := "res://Assets/Resources/Texture/world/terrain/"

# 每格地形编号表.
var tiles: Array = []
# 每格台面高度表.
var elev: Array = []
# 石阶格标记表.
var stair: Dictionary = {}
# 不可行走格标记表.
var blocked: Dictionary = {}

# 演示小人节点.
var token: Node2D
# 小人当前所在格.
var tokenCell := Vector2i(11, 18)
# 待走的路径格列表.
var movePath: Array = []
# 小人是否正在移动.
var moving := false

# 是否处于截图模式.
var shotMode := OS.get_cmdline_user_args().has("--shot")
# 当前镜头缩放值.
var zoom := 0.95
# 是否正在拖动平移镜头.
var dragging := false


# 场景就绪后建图, 搭场景并处理命令行模式.
func _ready() -> void:
	BuildMap()
	BuildScene()
	if shotMode:
		# 等三帧画面稳定后再截图.
		for _i in range(3):
			await RenderingServer.frame_post_draw
		# 截图输出路径.
		var _file := "res://Temp/obsolete_prototypes/PlateauLab/shot.png"
		# 截取当前视口画面.
		var _image := get_viewport().get_texture().get_image()
		print("LAB_SHOT ", _image.save_png(_file), " ", _file)
		get_tree().quit(0)
	elif OS.get_cmdline_user_args().has("--walk-test"):
		await WalkTest()


## 自动走位验证, 从平地走到台面上, 途经梯口时在楼梯格上截一张.
func WalkTest() -> void:
	await get_tree().create_timer(0.2).timeout
	WalkTo(Vector2i(13, 13))
	# 是否已经截过楼梯中段图.
	var _midShot := false
	while moving:
		if not _midShot and stair.has(tokenCell):
			_midShot = true
			# 截图前先等三帧.
			for _i in range(3):
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://Temp/obsolete_prototypes/PlateauLab/shotWalkMid.png")
			print("LAB_WALK stair cell ", tokenCell, " lift ", CellLift(tokenCell))
		await get_tree().process_frame
	# 结束时也等三帧再截图.
	for _i in range(3):
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://Temp/obsolete_prototypes/PlateauLab/shotWalkEnd.png")
	print("LAB_WALK end cell ", tokenCell, " lift ", CellLift(tokenCell), " pos ", token.position)
	get_tree().quit(0)


# 测试小地图

## 台地轮廓, 每行记录纵坐标和左右横坐标范围.
## 两条朝镜头的边必须是整段直边, 错台会在等距投影里把
## 外格的台顶楔进里格立面中段, 打断墙带, 直边加贴图波浪才是参考图的样子.
const ROWS := [
	[7, 11, 16], [8, 10, 16], [9, 9, 16], [10, 9, 16], [11, 9, 16],
	[12, 9, 16], [13, 9, 16], [14, 9, 16], [15, 9, 16],
]


# 按行表生成地形, 台地, 沿格和石阶.
func BuildMap() -> void:
	tiles = []
	elev = []
	stair = {}
	blocked = {}
	# 逐行初始化地形和高度表.
	for _y in range(H):
		# 当前行的地形编号.
		var _row: Array = []
		# 当前行的高度值.
		var _elevRow: Array = []
		# 逐格填草地和零高度.
		for _x in range(W):
			_row.append(GRASS)
			_elevRow.append(0)
		tiles.append(_row)
		elev.append(_elevRow)
	# 地表变化, 一处土坡和一处林地, 纯作层次参照.
	Blob(DIRT, Vector2i(5, 21), 2.6)
	Blob(FOREST, Vector2i(23, 7), 2.4)
	# 台地按行表落格.
	var _cells: Array = []
	# 已经属于台地的格集合.
	var _seen: Dictionary = {}
	# 逐行把台地格写进集合.
	for _band in ROWS:
		# 逐列展开这一行的台地范围.
		for _x in range(int(_band[1]), int(_band[2]) + 1):
			# 当前台地格坐标.
			var _cell := Vector2i(_x, int(_band[0]))
			_cells.append(_cell)
			_seen[_cell] = true
	# 沿格判定, 八邻里有台外格就算沿.
	var _rim: Array = []
	# 找出所有沿格.
	for _cell in _cells:
		# 当前格是否贴着台外.
		var _edge := false
		# 检查上下相邻行.
		for _ny in range(-1, 2):
			# 检查左右相邻列.
			for _nx in range(-1, 2):
				if _nx == 0 and _ny == 0:
					continue
				# 相邻格只要有一格不在台地集合里就算沿.
				if not _seen.has(_cell + Vector2i(_nx, _ny)):
					_edge = true
					break
			if _edge:
				break
		if _edge:
			_rim.append(_cell)
	# 把台地格抬高一层.
	for _cell in _cells:
		elev[_cell.y][_cell.x] = 1
	# 沿格设为不可行走.
	for _cell in _rim:
		blocked[_cell] = true
	# 石阶放在朝下最靠屏幕的一段直墙上, 做成两格宽梯口.
	var _seed := Vector2i(-1, -1)
	# 在沿格里找最靠屏幕下方的直墙格.
	for _cell in _rim:
		if not StairExposed(_cell, _seen):
			continue
		if _seed.x < 0 or _cell.x + _cell.y > _seed.x + _seed.y:
			_seed = _cell
	# 最终选出的石阶格列表.
	var _stairCells: Array = []
	if _seed.x >= 0:
		# 一格宽梯段, 贴着拐角石留出一格墙, 楼梯像嵌在墙线上的窄梯.
		var _left: Vector2i = _seed + Vector2i(-1, 0)
		_stairCells = [_left if StairExposed(_left, _seen) else _seed]
	# 把石阶格恢复可走并打上标记.
	for _cell in _stairCells:
		blocked.erase(_cell)
		stair[_cell] = true
	print("LAB stair ", _stairCells)
	if OS.get_cmdline_user_args().has("--dump-map"):
		# 调试打印用的表头.
		var _head := "LAB_MAP    "
		# 先拼出列号表头.
		for _x in range(W):
			_head += str(_x % 10)
		print(_head)
		# 逐行打印地图字符画.
		for _y in range(H):
			# 当前行的打印文本.
			var _row := "LAB_MAP %2d " % _y
			# 逐格输出楼梯, 台地或平地符号.
			for _x in range(W):
				if stair.has(Vector2i(_x, _y)):
					_row += "S"
				elif int(elev[_y][_x]) > 0:
					_row += "#"
				else:
					_row += "."
			print(_row)


## 这条朝下的面能放楼梯, 本格抬高且外侧邻格是平地, 不是林地.
func StairExposed(cell: Vector2i, seen: Dictionary) -> bool:
	if not seen.has(cell):
		return false
	# 正下方相邻格坐标.
	var _outside: Vector2i = cell + Vector2i(0, 1)
	if _outside.y >= H or seen.has(_outside):
		return false
	return int(tiles[_outside.y][_outside.x]) != FOREST


# 以中心点为圆心刷一块地形, 边缘带锯齿.
func Blob(terrain: int, center: Vector2i, radius: float) -> void:
	# 遍历纵向偏移.
	for _dy in range(-ceili(radius), ceili(radius) + 1):
		# 遍历横向偏移.
		for _dx in range(-ceili(radius), ceili(radius) + 1):
			# 当前刷到的格坐标.
			var _cell := center + Vector2i(_dx, _dy)
			if _cell.x < 1 or _cell.y < 1 or _cell.x >= W - 1 or _cell.y >= H - 1:
				continue
			# 当前格到圆心的相对坐标.
			var _d := Vector2(_dx, _dy)
			if _d.length() > radius or _d.length() > radius - 0.8 and (_dx * 7 + _dy * 13) % 2 == 0:
				continue
			if int(tiles[_cell.y][_cell.x]) != GRASS:
				continue
			tiles[_cell.y][_cell.x] = terrain


# 场景与渲染

func BuildScene() -> void:
	# 整张等距地图的屏幕尺寸.
	var _mapSize := Vector2((W + H) * TILE_W * 0.5, (W + H) * TILE_H * 0.5)
	# 新建地面着色器材质.
	var _material := ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter("tex_grass_plain", load(TEX_DIR_TILES + "grassPlain.webp"))
	_material.set_shader_parameter("tex_grass_tufts", load(TEX_DIR_TILES + "grassTufts.webp"))
	_material.set_shader_parameter("tex_grass_flowers", load(TEX_DIR_TILES + "grassFlowers.webp"))
	_material.set_shader_parameter("tex_dirt", load(TEX_DIR_TERRAIN + "dirt.webp"))
	_material.set_shader_parameter("tex_forest", load(TEX_DIR_TERRAIN + "forest.webp"))
	_material.set_shader_parameter("tex_path_dirt", load(TEX_DIR_TERRAIN + "dirtPath.webp"))
	# 墙面和石阶材质直接裁自参考图 Assets/PlateauLab 下的 wallStrip 和 stairStrip.
	_material.set_shader_parameter("tex_wall", load("res://Temp/obsolete_prototypes/PlateauLab/wallStrip.png"))
	_material.set_shader_parameter("tex_stair", load("res://Temp/obsolete_prototypes/PlateauLab/stairStrip.png"))
	_material.set_shader_parameter("wall_tile_px", 142.0)
	# 石阶通道横向范围的初始最小值.
	var _laneMin := 1.0e9
	# 石阶通道横向范围的初始最大值.
	var _laneMax := -1.0e9
	# 遍历所有石阶格算出通道左右边界.
	for _cell in stair.keys():
		# 当前石阶格的斜向列号.
		var _c: int = _cell.x - _cell.y
		_laneMin = minf(_laneMin, float(_c - 1) * TILE_W * 0.5)
		_laneMax = maxf(_laneMax, float(_c) * TILE_W * 0.5)
	if _laneMin > _laneMax:
		_laneMin = 0.0
		_laneMax = 0.0
	_material.set_shader_parameter("stair_lane", Vector2(_laneMin, _laneMax))
	# 石阶所在的世界纵坐标.
	var _stairY := -1.0
	# 取任意一个石阶格来定位.
	for _cell in stair.keys():
		_stairY = float(_cell.y) + 0.5
		break
	_material.set_shader_parameter("stair_boundary", _stairY)
	_material.set_shader_parameter("stair_on", 0.0 if stair.is_empty() else 1.0)
	print("LAB stair lane ", _laneMin, " .. ", _laneMax, " boundary ", _stairY)
	# 调试命中显示和地表着色参数.
	if OS.get_cmdline_user_args().has("--debug-hits"):
		_material.set_shader_parameter("debug_hits", 1.0)
	_material.set_shader_parameter("tex_cells", 4.0)
	_material.set_shader_parameter("blend_radius", 1.45)
	_material.set_shader_parameter("warp_amount", 0.75)
	_material.set_shader_parameter("brightness", 1.0)

	# type map 打包规则, 红通道是地形号, 绿通道是高度位, 蓝通道是楼梯位.
	var _words := PackedInt32Array()
	_words.resize(W * H)
	# 逐行把地形, 高度和石阶打包进像素数据.
	for _y in range(H):
		# 逐列写入当前格.
		for _x in range(W):
			# 当前格是否抬高.
			var _elevated := 255.0 if int(elev[_y][_x]) > 0 else 0.0
			# 当前格是否是石阶.
			var _stair := 64.0 if stair.has(Vector2i(_x, _y)) else 0.0
			_words[_y * W + _x] = RgbaWord(Color(
				float(int(tiles[_y][_x])) / 255.0, _elevated / 255.0, _stair / 255.0, 1.0))
	# 由打包数据生成地形遮罩图.
	var _image := Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, _words.to_byte_array())
	# 由图像生成纹理.
	var _texture := ImageTexture.create_from_image(_image)
	_material.set_shader_parameter("type_map", _texture)
	_material.set_shader_parameter("map_size", Vector2(W, H))
	_material.set_shader_parameter("rect_size", _mapSize)
	_material.set_shader_parameter("origin_offset", Vector2(H * TILE_W * 0.5, TILE_H * 0.5))
	_material.set_shader_parameter("half_w", TILE_W * 0.5)
	_material.set_shader_parameter("half_h", TILE_H * 0.5)
	_material.set_shader_parameter("rise", RISE)

	# 深色背景板.
	var _backdrop := ColorRect.new()
	_backdrop.color = Color(0.10, 0.12, 0.10, 1.0)
	_backdrop.position = Vector2.ZERO
	_backdrop.size = Vector2(6000, 6000)
	_backdrop.z_index = -1
	add_child(_backdrop)

	# 铺着着色器的地面节点.
	var _ground := ColorRect.new()
	_ground.material = _material
	_ground.position = Vector2.ZERO
	_ground.size = _mapSize
	_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ground)

	# 参照树, 台面上的抬高一个 RISE, 台下的不抬.
	for _entry in [
		[Vector2i(12, 9), true], [Vector2i(15, 10), true], [Vector2i(11, 12), true],
		[Vector2i(21, 15), false], [Vector2i(7, 17), false], [Vector2i(18, 20), false],
	]:
		AddTreeMarker(_entry[0], bool(_entry[1]))
	AddToken()
	AddHint()

	# 镜头, 让台地居中.
	var _focus := CellGroundPos(Vector2i(13, 12))
	# 镜头默认缩放.
	var _zoom := 0.8
	# 解析命令行里的镜头参数.
	for _arg in OS.get_cmdline_user_args():
		# 当前命令行参数文本.
		var _text := str(_arg)
		if _text.begins_with("--zoom="):
			_zoom = maxf(0.2, float(_text.trim_prefix("--zoom=")))
		elif _text.begins_with("--focus="):
			# 解析 focus 参数里的行列坐标.
			var _parts := _text.trim_prefix("--focus=").split(",")
			if _parts.size() == 2 and _parts[0].is_valid_int() and _parts[1].is_valid_int():
				_focus = CellGroundPos(Vector2i(int(_parts[0]), int(_parts[1])))
	zoom = _zoom
	scale = Vector2(zoom, zoom)
	position = get_viewport_rect().size * 0.5 - _focus * zoom


# 把颜色打包成一个 32 位有符号整数.
func RgbaWord(color: Color) -> int:
	# 提取红色通道分量.
	var _r := int(clampf(color.r * 255.0, 0.0, 255.0))
	# 提取绿色通道分量.
	var _g := int(clampf(color.g * 255.0, 0.0, 255.0))
	# 提取蓝色通道分量.
	var _b := int(clampf(color.b * 255.0, 0.0, 255.0))
	# 提取透明度分量.
	var _a := int(clampf(color.a * 255.0, 0.0, 255.0))
	# 按通道顺序拼成像素字.
	var _word := _r | (_g << 8) | (_b << 16) | (_a << 24)
	if _word >= 0x80000000:
		_word -= 0x100000000
	return _word


# 把格坐标换算成地面屏幕坐标.
func CellGroundPos(cell: Vector2i) -> Vector2:
	return Vector2(
		(cell.x - cell.y) * TILE_W * 0.5 + H * TILE_W * 0.5,
		(cell.x + cell.y) * TILE_H * 0.5 + TILE_H * 0.5)


## 这格在画面上的落脚点, 台面和石阶按高度抬高, 平地不抬.
func CellLift(cell: Vector2i) -> float:
	if cell.x < 0 or cell.y < 0 or cell.y >= H or cell.x >= W:
		return 0.0
	if stair.has(cell):
		return RISE * 0.5
	return RISE if int(elev[cell.y][cell.x]) > 0 else 0.0


# 在指定格画一棵由多边形拼成的参照树.
func AddTreeMarker(cell: Vector2i, high: bool) -> void:
	# 树所在格的屏幕位置.
	var _pos := CellGroundPos(cell)
	if high:
		_pos.y -= RISE
	# 树的容器节点.
	var _holder := Node2D.new()
	_holder.position = _pos
	# 树根阴影多边形.
	var _shadow := Polygon2D.new()
	# 阴影椭圆顶点.
	var _ellipse := PackedVector2Array()
	# 沿椭圆采样一圈点.
	for _i in range(16):
		# 当前采样角.
		var _a := TAU * float(_i) / 16.0
		_ellipse.append(Vector2(cos(_a) * 26.0, sin(_a) * 10.0))
	_shadow.polygon = _ellipse
	_shadow.color = Color(0.0, 0.0, 0.0, 0.16)
	_holder.add_child(_shadow)
	# 树干多边形.
	var _trunk := Polygon2D.new()
	_trunk.polygon = PackedVector2Array([
		Vector2(-4, 0), Vector2(4, 0), Vector2(3, -30), Vector2(-3, -30)])
	_trunk.color = Color(0.35, 0.24, 0.16)
	_holder.add_child(_trunk)
	# 树冠多边形.
	var _canopy := Polygon2D.new()
	_canopy.polygon = PackedVector2Array([
		Vector2(0, -96), Vector2(26, -38), Vector2(-26, -38)])
	_canopy.color = Color(0.23, 0.43, 0.23)
	_holder.add_child(_canopy)
	add_child(_holder)


# 小人, 用于演示上下台

func AddToken() -> void:
	token = Node2D.new()
	# 小人脚下阴影多边形.
	var _shadow := Polygon2D.new()
	# 阴影椭圆顶点.
	var _ellipse := PackedVector2Array()
	# 沿椭圆采样一圈点.
	for _i in range(16):
		# 当前采样角.
		var _a := TAU * float(_i) / 16.0
		_ellipse.append(Vector2(cos(_a) * 15.0, sin(_a) * 7.0))
	_shadow.polygon = _ellipse
	_shadow.color = Color(0.0, 0.0, 0.0, 0.25)
	token.add_child(_shadow)
	# 小人身体多边形.
	var _body := Polygon2D.new()
	# 身体圆形顶点.
	var _circle := PackedVector2Array()
	# 沿圆周采样一圈点.
	for _i in range(18):
		# 当前采样角.
		var _a := TAU * float(_i) / 18.0
		_circle.append(Vector2(cos(_a) * 11.0, -18.0 + sin(_a) * 11.0))
	_body.polygon = _circle
	_body.color = Color(0.90, 0.86, 0.72)
	token.add_child(_body)
	# 小人描边环.
	var _ring := Polygon2D.new()
	# 描边环顶点.
	var _ringPts := PackedVector2Array()
	# 沿圆周采样一圈点.
	for _i in range(18):
		# 当前采样角.
		var _a := TAU * float(_i) / 18.0
		_ringPts.append(Vector2(cos(_a) * 11.0, -18.0 + sin(_a) * 11.0))
	# 描边环用深色叠在身体外侧, 稍微错开一点位置.
	_ring.polygon = _ringPts
	_ring.color = Color(0.22, 0.30, 0.20)
	_ring.position = Vector2(1.5, 1.5)
	token.add_child(_ring)
	token.move_child(_ring, 0)
	add_child(token)
	tokenCell = Vector2i(11, 18)
	token.position = CellGroundPos(tokenCell) - Vector2(0, CellLift(tokenCell))


# 在左上角显示操作提示文字.
func AddHint() -> void:
	# 界面画布层.
	var _layer := CanvasLayer.new()
	add_child(_layer)
	# 提示标签节点.
	var _label := Label.new()
	_label.text = "PlateauLab 试验模块 · 滚轮缩放 · 拖动平移 · 点击行走 · ESC 退出"
	_label.position = Vector2(12, 10)
	_label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.9))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_label.add_theme_constant_override("outline_size", 4)
	_layer.add_child(_label)


# 输入, 镜头控制与点击行走

func _unhandled_input(event: InputEvent) -> void:
	if shotMode:
		return
	if event is InputEventMouseButton:
		# 当前鼠标按键事件.
		var _button := event as InputEventMouseButton
		if _button.button_index == MOUSE_BUTTON_WHEEL_UP and _button.pressed:
			ZoomAt(1.1, _button.position)
		elif _button.button_index == MOUSE_BUTTON_WHEEL_DOWN and _button.pressed:
			ZoomAt(1.0 / 1.1, _button.position)
		# 右键按下开始拖动, 左键点击则寻路走过去.
		elif _button.button_index == MOUSE_BUTTON_RIGHT:
			dragging = _button.pressed
		elif _button.button_index == MOUSE_BUTTON_LEFT and _button.pressed:
			WalkTo(PickCell(get_local_mouse_position()))
	elif event is InputEventMouseMotion and dragging:
		position += (event as InputEventMouseMotion).relative
	elif event is InputEventKey:
		# 当前按键事件.
		var _key := event as InputEventKey
		if _key.pressed and _key.keycode == KEY_ESCAPE:
			get_tree().quit(0)


# 以指定屏幕点为锚点缩放镜头.
func ZoomAt(factor: float, anchor: Vector2) -> void:
	# 缩放前锚点在场景里的局部坐标.
	var _before := (anchor - position) / scale.x
	scale = Vector2(scale.x * factor, scale.y * factor)
	zoom = scale.x
	position = anchor - _before * scale.x


## 点选换算, 先按台顶整体上移 RISE 回推, 命中台面上的可走格就用它.
## 再按半格回推找楼梯格, 都不中按平地反推, 让墙带像素落到墙脚平地.
func PickCell(local: Vector2) -> Vector2i:
	# 先按台面高度回推命中的格.
	var _full := CellAtLocal(local + Vector2(0.0, RISE))
	if _full.x >= 0 and CellLift(_full) > 0.0 and Walkable(_full):
		return _full
	# 再按半个台高回推找楼梯格.
	var _half := CellAtLocal(local + Vector2(0.0, RISE * 0.5))
	if _half.x >= 0 and stair.has(_half):
		return _half
	return CellAtLocal(local)


# 把局部坐标反算成等距格坐标.
func CellAtLocal(local: Vector2) -> Vector2i:
	# 去掉原点偏移后的局部坐标.
	var _u := local - Vector2(H * TILE_W * 0.5, TILE_H * 0.5)
	# 反算当前格横坐标.
	var _fx := floori((_u.x / (TILE_W * 0.5) + _u.y / (TILE_H * 0.5)) * 0.5 + 0.5)
	# 反算当前格纵坐标.
	var _fy := floori((_u.y / (TILE_H * 0.5) - _u.x / (TILE_W * 0.5)) * 0.5 + 0.5)
	# 得到的格坐标.
	var _cell := Vector2i(_fx, _fy)
	if _cell.x < 0 or _cell.y < 0 or _cell.x >= W or _cell.y >= H:
		return Vector2i(-1, -1)
	return _cell


# 判断某格是否可以行走.
func Walkable(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= W or cell.y >= H:
		return false
	return not blocked.has(cell)


# 让小人寻路走到目标格.
func WalkTo(target: Vector2i) -> void:
	if target.x < 0 or not Walkable(target) or moving:
		return
	# 用广度优先搜索求路径.
	var _path := Bfs(tokenCell, target)
	if _path.size() < 2:
		return
	movePath = _path.slice(1)
	moving = true
	Advance()


# 依次执行待走路径.
func Advance() -> void:
	while not movePath.is_empty():
		# 取出下一个要走的格.
		var _next: Vector2i = movePath.pop_front()
		if not Walkable(_next):
			continue
		# 下一格的落脚抬高量.
		var _toLift := CellLift(_next)
		tokenCell = _next
		# 新建移动补间动画.
		var _tween := create_tween()
		# 移动起点位置.
		var _start := token.position
		# 移动终点位置.
		var _end := CellGroundPos(_next) - Vector2(0, _toLift)
		_tween.tween_method(func(v: float) -> void:
			token.position = _start.lerp(_end, v),
			0.0, 1.0, 1.0 / WALK_SPEED)
		await _tween.finished
	moving = false


# 用广度优先搜索求两格之间的最短路径.
func Bfs(from: Vector2i, to: Vector2i) -> Array:
	# 待访问队列.
	var _queue: Array = [from]
	# 记录每个格的前驱格.
	var _parent: Dictionary = {from: from}
	# 当前队列头下标.
	var _head := 0
	while _head < _queue.size():
		# 当前取出的格.
		var _cell: Vector2i = _queue[_head]
		_head += 1
		if _cell == to:
			break
		# 依次尝试四个方向.
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			# 当前方向上的相邻格.
			var _next: Vector2i = _cell + _dir
			if _parent.has(_next) or not Walkable(_next):
				continue
			_parent[_next] = _cell
			_queue.append(_next)
	if not _parent.has(to):
		return []
	# 从终点回溯出的路径.
	var _path: Array = []
	# 当前回溯到的格.
	var _cursor := to
	while _cursor != from:
		_path.append(_cursor)
		_cursor = _parent[_cursor]
	_path.append(from)
	_path.reverse()
	return _path
