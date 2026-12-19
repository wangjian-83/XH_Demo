extends Node2D
## 给大地图加地形起伏的模块 , 能做台地 , 悬崖 , 石阶和山坡 .
## 东西都放在 Modules/TerrainRelief 里 , 不依赖项目其它脚本 , 整个文件夹删掉也不会影响主项目 .
##
## 用的时候把它挂到物件层下面 , 节点位置保持 (0, 0) 就和同层的物件对齐了 .
## 先调 setup 把地图多大传进去 , 格子默认就是大地图的 176 乘 88 .
## 想和大地图地面看起来一样 , 可以调 bind ground 把地面材质的参数抄过来 .
## 高度用 set level 抬 , 石阶用 make stair 做 , 山坡用 make slope 做 , 弄完调一次 rebuild .
##
## 每格存一个整数 , 低 8 位是层级 , 0 是原来的地面 , 每层高 88 像素 .
## 高 8 位是坡道码 , 0 是平地 , 1 到 4 表示高边在哪一侧 .
##   RAMP LOW X 是 1 , 低边在正 x 方向 ; RAMP HIGH X 是 2 , 高边在正 x 方向 .
##   RAMP LOW Y 是 3 , 低边在正 y 方向 ; RAMP HIGH Y 是 4 , 高边在正 y 方向 .
## 带 RAMP STAIR 8 的是石阶 , 一格跨一层 ; 低边得朝向镜头 , 反过来的石阶在这个视角里只剩一条线 .
## 不带石阶位的是山坡 , 一道坡连着几格 , 每格爬 1 除以格数层 , 默认两格一层 .
## 坡道码第 4 到 5 位记这格在坡里排第几 , 0 是坡脚 , 第 6 到 7 位记格数减 1 .
## 坡脚外面是 level 减 1 层平地 , 坡顶外面是 level 层平地 .
## make stair 和 make slope 都会检查 , 后面改了邻格 , set level 会自动把不再成立的坡道修平 .
##
## 画的时候 , 台顶 , 朝镜头的崖壁面和崖脚投影会按远近切成若干排序条带 ,
## 每个条带一个 MeshInstance2D , 节点的 y 就是排序键 , 和物件的脚底 y 用同一把尺子 .
## 这样条带和物件一起按 y 排 , 崖壁能挡住后面的树 , 台面上的东西也能盖在崖壁上 .
## 崖沿不是笔直的格边 , 有高差的格边会按噪声左右摆 , 幅度看 warp amp ,
## 伸出去的凸角切圆 , 大小看 corner round , 内角补圆看 fillet round .
## 能不能走还是按格子算 , 只是画出来的边界带弯 .
##
## 接进主项目有两种排法 , 大地图现在用的是第一种 , 物件层按脚底 y 排完发 z index ,
## 把 relief.band nodes 也当成一项排序 , y 取节点的 position.y 就行 .
## 第二种交给 Godot 自带的 Y 排序 , 把本节点放进开了 y sort enabled 的物件层 ,
## 物件的 y 用 relief.sort y 来定 .
##
## 坐标和 WorldLogic.CellCenter 一套 , 连续格坐标 p 等于 (fx, fy) , 整数是格心 , 正负 0.5 是格边 .
## surface pos 是这个点的地表屏幕位置 , sort y 是站在这里的物件该用的排序 y .

signal rebuilt

# 地形起伏模块的着色器.
const SHADER: Shader = preload("res://Modules/TerrainRelief/TerrainRelief.gdshader")
# 崖壁贴图路径.
const WALL_TEXTURE_PATH := "res://Modules/TerrainRelief/textures/cliff_wall.png"

# 无坡道.
const RAMP_NONE := 0
# 低边在正 x 方向.
const RAMP_LOW_X := 1
# 高边在正 x 方向.
const RAMP_HIGH_X := 2
# 低边在正 y 方向.
const RAMP_LOW_Y := 3
# 高边在正 y 方向.
const RAMP_HIGH_Y := 4
# 石阶标记位.
const RAMP_STAIR := 8
# 坡道码的第 4 到 5 位 -- 山坡在整道坡里排第几格(0 等于 坡脚); 第 6 到 7 位 -- 这道坡的格数减 1
const SLOPE_INDEX_MASK := 48
# 一道山坡最多几格.
const MAX_SLOPE_STEPS := 4

# 顶点色不用来上色, 只用几个固定值告诉着色器这是哪种面(见 TerrainRelief.gdshader 开头) --
# r 等于 0 台顶 / 坡面 / 石阶面
# r 等于 0.25 崖沿窄带, b 等于 带的种类(下面三个), g 等于 0 贴着崖沿 ... 1 带的另一头
# r 等于 0.5 崖壁 / 崖脚投影带, g 等于 (t 加 1) / 2, b 等于 崖脚下是不是水
const COL_TOP := Color(0.0, 0.0, 0.0, 1.0)
# 台顶内侧深色边, 外缘带墨线.
const STRIP_RIM_INK := 0.0 # 台顶内侧的深色边, 外缘带墨线(背面, 看不见崖壁的崖沿)
# 台顶内侧深色边, 不带墨线.
const STRIP_RIM := 0.5 # 台顶内侧的深色边, 不带墨线(正面, 墨线画在草皮上)
# 悬挑草皮, 外缘一条起伏墨线.
const STRIP_LIP := 1.0 # 悬挑在崖壁上的草皮, 外缘一条起伏的墨线

# 崖壁的受光系数(和着色器里的 uniform shade x / shade y 默认值一致; 材质上改了以材质为准)
const SHADE_X := 0.84
# 纵向受光系数.
const SHADE_Y := 0.95

# 与 IsoGround.gdshader 同名的地方参数, bind ground() 时整批拷贝过来.
const GROUND_PARAMS: PackedStringArray = [
	"typeMap", "mapSize",
	"texGrassPlain", "texGrassTufts", "texGrassFlowers",
	"texDirt", "texForest", "texRock", "texWater",
	"texPathDirt", "texPathCobble", "texRuin", "texLava", "texScorch",
	"texCells", "blendRadius", "warpAmount", "brightness", "regionSeed",
]

# 坡道码 到 高边在哪一侧
const HIGH_SIDE: Array[Vector2i] = [
	Vector2i.ZERO, Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
]
# 坡道码 到 反方向的坡道码
const OPPOSITE: Array[int] = [0, 2, 1, 4, 3]

# 格子的四个角, 行优先 -- 0 T 上, 1 R 右, 2 L 左, 3 B 下(偏移是相对格心的, 单位格)
const CORNER_OFF: Array[Vector2] = [
	Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5),
]
# 格子的四条边 -- 0 上边 T 到 R, 1 右边 R 到 B, 2 下边 B 到 L, 3 左边 L 到 T
const SIDE_START: Array[int] = [0, 1, 3, 2] # 每条边的起点在哪个角上
# 每条边的终点在哪个角.
const SIDE_END: Array[int] = [1, 3, 2, 0] # 每条边的终点在哪个角上
# 从每个角出发的边.
const SIDE_AT_START: Array[int] = [0, 1, 3, 2] # 从每个角出发的边
# 到每个角结束的边.
const SIDE_AT_END: Array[int] = [3, 0, 2, 1] # 到每个角结束的边

## 一格的屏幕尺寸(大地图是 176 x 88)
var tile := Vector2(176.0, 88.0)
## 每升一层抬高的像素
var rise := 88.0
## 崖脚投影带的高度(像素)
var skirt_px := 16.0
## 崖沿摆动的幅度(格) -- 有高差的格边按噪声左右摆, 0 是笔直的格边.
## 约 0.5 时能出现跨两三格的大弯(外鼓 / 内凹将近一格)
var warp_amp := 0.55
## 伸出去的凸角切圆的大小(沿两条边各让出多少格), 0 是尖角
var corner_round := 0.55
## 内角补圆的大小(格), 0 是尖角
var fillet_round := 0.5
## 每条格边分成几段来摆动(越多崖沿越圆润, 三角形也越多)
var edge_segments := 10
## 悬挑在崖壁上的草皮高度(像素)
var lip_px := 8.0
## 坡道两侧楔形侧壁上的草皮高度(像素) -- 比 lip px 厚, 侧壁看起来像长着草的坡肩
var ramp_lip_px := 18.0
## 新建山坡默认几格爬完一层. 两格正好 -- 一格一层太陡, 坡面会挤进前后邻格, 背对镜头的坡还看不见
var slope_cells := 2
## 崖沿墨线的粗细(像素)
var outline_px := 2.6
## 台顶内侧深色边的宽度(像素)
var rim_px := 9.0
## 查某个格子的地形 id(和 IsoGround 的 type map 一样, 3 等于 水). 崖脚在水里时画浪花和深色倒影.
var terrain_at := Callable()
## 崖壁贴图; 留空则自动加载 textures/cliff wall.png
var wall_texture: Texture2D

# 地图格数尺寸.
var map_size := Vector2i.ZERO
# 本模块的着色器材质.
var relief_material: ShaderMaterial

# 单格半宽像素.
var half_w := 88.0
# 单格半高像素.
var half_h := 44.0
# 地图原点的屏幕偏移.
var origin := Vector2.ZERO

# 每格一个整数 -- 低 8 位是层级, 高 8 位是坡道码(这样转成字节流就是着色器要的贴图格式)
var _cells := PackedInt32Array()
# 所有排序条带节点的父节点.
var _bands_root: Node2D
# 送给着色器的格数据贴图.
var _data_tex: ImageTexture
# 是否需要在进入场景后补重建.
var _dirty := false
# 一次 rebuild 里的缓存 -- 格边, 角, 统一角点位移, 邻边索引
var _edge_cache := {}
# 凸角切圆长度缓存.
var _cut_cache := {}
# 凹角补圆层级缓存.
var _fillet_cache := {}
# 统一格角点位移缓存 -- 键 Vector2i(gx, gy) 对应格点 (gx - 0.5, gy - 0.5) 的世界格坐标位移 Vector2.
var _vert_disp := {}
# 延后提交的悬挑草皮队列 -- 等全图崖壁/切角/补圆都发完再统一写进 wall_bucket, 防止相邻段崖壁压盖草皮出锯齿.
var _lip_queue: Array = []
# 横向受光系数.
var _shade_x := SHADE_X
# 纵向受光系数.
var _shade_y := SHADE_Y


# 归集到同一个排序条带的顶点
class _Bucket:
	# 顶点位置缓冲.
	var verts := PackedVector2Array()
	# 顶点贴图坐标缓冲.
	var uvs := PackedVector2Array()
	# 顶点颜色缓冲.
	var cols := PackedColorArray()
	# 三角形索引缓冲.
	var idx := PackedInt32Array()


# 一条格边(两个相邻格的公共边)的崖沿线
class _Edge:
	# 边的起点格坐标.
	var p0 := Vector2.ZERO # 边的起点(格坐标)
	# 边的终点格坐标.
	var p1 := Vector2.ZERO # 边的终点
# 边的法线, 指向正侧那一格.
	var normal := Vector2.UP      # 指向正侧那一格
# 负侧的格子.
	var ca := Vector2i.ZERO       # 负侧的格子
# 正侧的格子.
	var cb := Vector2i.ZERO       # 正侧的格子
	# 两端是否至少一端有高差.
	var cliff := false # 两端有一端有高差
	# 起点端是否有高差.
	var free0 := false # p0 端有高差
	# 终点端是否有高差.
	var free1 := false # p1 端有高差
	# 起点端被凸角切圆让出的长度.
	var cut0 := 0.0 # p0 端被凸角切圆让出的长度
	# 终点端被凸角切圆让出的长度.
	var cut1 := 0.0 # p1 端被凸角切圆让出的长度
	# 起点端被凹角补块盖住的长度.
	var strip0 := 0.0 # p0 端被凹角补块盖住的长度
	# 终点端被凹角补块盖住的长度.
	var strip1 := 0.0 # p1 端被凹角补块盖住的长度
	# 噪声种子.
	var seed := 0.0 # 噪声种子
	# 崖沿摆动幅度.
	var amp := 0.0 # 摆动幅度(格)


# 节点进入场景后按需触发一次重建.
func _ready() -> void:
	_ensure_resources()
	if _dirty:
		rebuild()


#
# 初始化
#
## 按地图尺寸分配数据. tile / rise 用默认值就是大地图的规格.
func setup(size: Vector2i, tile_size := Vector2(176.0, 88.0), level_rise := 88.0) -> void:
	map_size = Vector2i(maxi(size.x, 0), maxi(size.y, 0))
	tile = tile_size
	half_w = tile.x * 0.5
	half_h = tile.y * 0.5
	rise = level_rise
	origin = Vector2(map_size.y * half_w, half_h)
	# 初始化格数据并刷新材质参数.
	_cells.resize(map_size.x * map_size.y)
	_cells.fill(0)
	_ensure_resources()
	_apply_uniforms()
	rebuild()


## 让台顶沿用大地图地面的观感 -- 把地面材质(IsoGround)的参数拷到本模块的材质上.
func bind_ground(ground_material: ShaderMaterial) -> void:
	_ensure_resources()
	if ground_material == null:
		return
	# 逐项复制地面材质参数.
	for name in GROUND_PARAMS:
		# 当前参数值.
		var value: Variant = ground_material.get_shader_parameter(name)
		if value != null:
			relief_material.set_shader_parameter(name, value)


## 直接给一张地表类型图(R 通道 等于 地形 id / 255, 和 IsoGround 的 type map 一样).
func set_type_map(tex: Texture2D, size: Vector2i) -> void:
	_ensure_resources()
	relief_material.set_shader_parameter("typeMap", tex)
	relief_material.set_shader_parameter("mapSize", Vector2(size))


# 设置崖壁贴图并刷新材质.
func set_wall_texture(tex: Texture2D) -> void:
	wall_texture = tex
	_ensure_resources()
	relief_material.set_shader_parameter("wallTex", tex)
	if tex != null:
		relief_material.set_shader_parameter("wallTexSize", Vector2(tex.get_width(), tex.get_height()))


## 项目里导入过的资源直接 load; 没导入过(比如命令行直接跑), 或者导入时没带 mipmap,
## 就读文件自己建贴图(崖壁贴图缩小时要靠 mipmap 才不发闪).
static func load_texture(path: String) -> Texture2D:
	if FileAccess.file_exists(path + ".import"):
		# 尝试从资源系统加载贴图.
		var tex: Variant = ResourceLoader.load(path, "Texture2D")
		if tex is Texture2D and (not tex.has_method("has_mipmaps") or tex.call("has_mipmaps")):
			return tex
	# 贴图文件的绝对路径.
	var abs_path := ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(abs_path):
		push_warning("TerrainRelief: 找不到贴图 " + path)
		return null
	# 直接读文件生成图像.
	var img := Image.load_from_file(abs_path)
	if img == null:
		return null
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# 首次使用时创建材质和条带根节点.
func _ensure_resources() -> void:
	if relief_material != null:
		return
	relief_material = ShaderMaterial.new()
	relief_material.shader = SHADER
	# 材质上没有贴图时自动加载默认崖壁贴图.
	if wall_texture == null:
		wall_texture = load_texture(WALL_TEXTURE_PATH)
	if wall_texture != null:
		relief_material.set_shader_parameter("wallTex", wall_texture)
		relief_material.set_shader_parameter("wallTexSize", Vector2(wall_texture.get_width(), wall_texture.get_height()))
	# 创建排序条带根节点并打开 Y 排序.
	_bands_root = Node2D.new()
	_bands_root.name = "Bands"
	_bands_root.y_sort_enabled = true
	add_child(_bands_root)
	y_sort_enabled = true


# 把尺寸, 高度和边缘参数写入着色器.
func _apply_uniforms() -> void:
	relief_material.set_shader_parameter("halfW", half_w)
	relief_material.set_shader_parameter("halfH", half_h)
	relief_material.set_shader_parameter("rise", rise)
	relief_material.set_shader_parameter("originOffset", origin)
	relief_material.set_shader_parameter("skirtPx", skirt_px)
	relief_material.set_shader_parameter("lipPx", lip_px)
	relief_material.set_shader_parameter("outlinePx", outline_px)
	relief_material.set_shader_parameter("rimPx", rim_px)


#
# 数据读写
#
func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < map_size.x and cell.y < map_size.y


# 读取某格的层级.
func get_level(cell: Vector2i) -> int:
	if not in_bounds(cell):
		return 0
	return _cells[cell.y * map_size.x + cell.x] & 255


## 坡道码 -- 0 等于 平地; 否则低 3 位是方向(1..4), 第 3 位是石阶,
## 第 4 到 5 位是山坡在整道坡里排第几格(0 等于 坡脚), 第 6 到 7 位是这道坡的格数减 1.
func get_ramp(cell: Vector2i) -> int:
	if not in_bounds(cell):
		return 0
	return (_cells[cell.y * map_size.x + cell.x] >> 8) & 255


## 坡道格(石阶或山坡).
func is_ramp(cell: Vector2i) -> bool:
	return get_ramp(cell) & 7 != 0


## 石阶 -- 一格跨一层, 又陡又窄.
func is_stair(cell: Vector2i) -> bool:
	return get_ramp(cell) & RAMP_STAIR != 0


## 山坡 -- 不带 RAMP STAIR 的坡道, 一道坡连续几格爬一层.
func is_slope(cell: Vector2i) -> bool:
	# 当前格的坡道码.
	var code := get_ramp(cell)
	return code & 7 != 0 and code & RAMP_STAIR == 0


## 山坡在整道坡里排第几格(0 等于 坡脚, 紧挨着低的那块平地). 石阶和平地是 0.
func slope_index(cell: Vector2i) -> int:
	return (get_ramp(cell) >> 4) & 3


## 这道坡一共几格爬完一层. 石阶是 1.
func slope_steps(cell: Vector2i) -> int:
	return ((get_ramp(cell) >> 6) & 3) + 1


# 判断某格地形是不是水.
func _is_water(cell: Vector2i) -> bool:
	return terrain_at.is_valid() and int(terrain_at.call(cell)) == 3


## 这一格地表最低处的层级(坡道比 level 低一层).
func low_level(cell: Vector2i) -> int:
	return get_level(cell) - 1 if is_ramp(cell) else get_level(cell)


## 设置层级(小于 0 按 0 算). 降到 0 或没要求保留时坡道会被清掉,
## 周围因此不再成立的坡道会被自动修正. 改完要调 rebuild().
func set_level(cell: Vector2i, level: int, keep_ramp := false) -> void:
	if not in_bounds(cell):
		return
	# 限制后的层级值.
	var lv := clampi(level, 0, 255)
	# 需要保留坡道时的原坡道码.
	var rp := get_ramp(cell) if keep_ramp and lv > 0 else 0
	_cells[cell.y * map_size.x + cell.x] = lv | (rp << 8)
	_repair_around(cell)


## 抬升 / 降低若干层(负数是降低).
func raise_cell(cell: Vector2i, delta: int) -> void:
	set_level(cell, get_level(cell) + delta)


## 石阶 -- 把一格变成跨一层的台阶. 要求高边那侧的邻格是 level 层平地, 低边那侧是 level 减 1 层平地.
## 低边必须朝向镜头(RAMP LOW X / RAMP LOW Y) -- 反过来的石阶在这个投影里正好侧对镜头, 是一条线.
## 改完要调 rebuild().
func make_stair(cell: Vector2i, dir: int) -> bool:
	if not in_bounds(cell) or (dir != RAMP_LOW_X and dir != RAMP_LOW_Y):
		return false
	# 高侧的相邻格.
	var hi := cell + HIGH_SIDE[dir]
	# 低侧的相邻格.
	var lo := cell - HIGH_SIDE[dir]
	if not in_bounds(hi) or not in_bounds(lo) or is_ramp(hi) or is_ramp(lo):
		return false
	# 坡道采用的层级.
	var lv := get_level(hi)
	if get_level(lo) != lv - 1:
		return false
	_cells[cell.y * map_size.x + cell.x] = lv | ((dir | RAMP_STAIR) << 8)
	return true


## 兼容旧写法 -- stair 等于 true 是石阶; false 是从 cell 的坡脚起做一道山坡.
func make_ramp(cell: Vector2i, dir: int, stair: bool) -> bool:
	return make_stair(cell, dir) if stair else make_slope(cell, dir)


## 山坡 -- 从 low cell(坡脚, 紧挨着低的那块平地)朝 dir 方向连续 steps 格铺成一道坡,
## 从 level 减 1 层平地爬到 level 层平地, 每格爬 1 / steps 层. steps 省略时用 slope cells.
## 为什么默认两格一层 -- 一格爬一层的坡面在这个投影里会挤进前后邻格, 遮挡关系画不对;
## 背对镜头(HIGH *)的坡干脆压成一条线. 两格爬一层就没有这些问题.
## force 等于 false 时, 坡道格上已有的石阶不会被盖掉. 改完要调 rebuild().
func make_slope(low_cell: Vector2i, dir: int, steps := 0, force := false) -> bool:
	if steps <= 0:
		steps = slope_cells
	if steps > MAX_SLOPE_STEPS or not in_bounds(low_cell) or dir < RAMP_LOW_X or dir > RAMP_HIGH_Y:
		return false
	# 高程方向的单位步进.
	var side := HIGH_SIDE[dir]
	# 坡脚外侧格.
	var lo := low_cell - side
	# 坡顶外侧格.
	var top := low_cell + side * steps
	if not in_bounds(lo) or not in_bounds(top):
		return false
	# 坡顶所在层级.
	var lv := get_level(top)
	if not _foot_ok(lo, low_cell, lv) or not _top_ok(top, low_cell + side * (steps - 1), lv):
		return false
	# 检查每个坡道格是否可写.
	for k in steps:
		# 当前坡道格.
		var c := low_cell + side * k
		if not in_bounds(c) or (not force and is_stair(c)):
			return false
	# 被盖掉的格子如果原来是别的坡的一部分, 那道坡剩下的格子要修一遍(接不上就压平)
	var broken: Array[Vector2i] = []
	# 记录会受影响的已有坡道格.
	for k in steps:
		# 当前坡道格.
		var c := low_cell + side * k
		if is_ramp(c):
			# 尝试四个相邻方向.
			for n in range(1, 5):
				# 相邻格坐标.
				var nbor := c + HIGH_SIDE[n]
				if not broken.has(nbor) and in_bounds(nbor) and is_ramp(nbor):
					broken.append(nbor)
		_cells[c.y * map_size.x + c.x] = lv | ((dir | (k << 4) | ((steps - 1) << 6)) << 8)
	# 逐个修复被波及的坡道格.
	for c in broken:
		_refit_ramp(c)
	return true


## 自动找方向做坡道. 石阶 -- 这一格两侧相对的邻格正好差一层.
## 山坡 -- 这一格能当一道坡里的某一格, 坡两头正好是差一层的平地. 先试 x 方向再试 y 方向.
## 返回用掉的方向, 0 表示做不了.
func auto_ramp(cell: Vector2i, stair: bool) -> int:
	if not in_bounds(cell):
		return 0
	# 依次尝试四个坡道方向.
	for dir in range(RAMP_LOW_X, RAMP_HIGH_Y + 1):
		if stair:
			if make_stair(cell, dir):
				return dir
		else:
			# 从坡脚到坡顶逐格尝试建坡.
			for k in range(slope_cells - 1, -1, -1):
				if make_slope(cell - HIGH_SIDE[dir] * k, dir):
					return dir
	return 0


# 清除某格的坡道并压回低层.
func clear_ramp(cell: Vector2i) -> void:
	set_level(cell, low_level(cell))


# 清空整张地图并重建.
func clear() -> void:
	_cells.fill(0)
	rebuild()


## 全图最高层数(0 等于 整张图都是平地).
func max_level() -> int:
	# 当前最高层级.
	var top := 0
	# 逐个统计层级.
	for value in _cells:
		top = maxi(top, value & 255)
	return top


# 导出为可存档字典.
func to_dict() -> Dictionary:
	return {
		"size": [map_size.x, map_size.y],
		"tile": [tile.x, tile.y],
		"rise": rise,
		"cells": Marshalls.raw_to_base64(_cells.to_byte_array()),
	}


# 从字典恢复地图数据.
func from_dict(data: Dictionary) -> void:
	# 读取尺寸数组.
	var size: Array = data.get("size", [0, 0])
	# 读取格子尺寸数组.
	var tile_v: Array = data.get("tile", [176.0, 88.0])
	setup(Vector2i(int(size[0]), int(size[1])), Vector2(float(tile_v[0]), float(tile_v[1])), float(data.get("rise", 88.0)))
	# 解码保存的格子数据.
	var raw: PackedByteArray = Marshalls.base64_to_raw(String(data.get("cells", "")))
	if not raw.is_empty():
		_cells = PackedInt32Array(raw)
	_cells.resize(map_size.x * map_size.y)
	rebuild()


# 坡脚外侧那一格(lo)能不能当一道坡(坡脚格 cell, 层级 lv)的坡脚 --
# 只要两格相接边的中点处高度正好是 lv 减 1 层. 可以是平地, 也可以是另一道坡的顶格
# (外圈的坡顶正好接到内圈的坡脚, 中间不用再隔一格平台).
# 坡顶外侧那一格(hi)同理, 高度要正好是 lv 层.
func _foot_ok(lo: Vector2i, cell: Vector2i, lv: int) -> bool:
	if not in_bounds(lo):
		return false
	if not is_ramp(lo):
		return get_level(lo) == lv - 1
	# 两格之间连线的中点.
	var mid := (Vector2(lo) + Vector2(cell)) * 0.5
	return absf(surface_height(lo, mid) - float((lv - 1) * rise)) < 0.5


# 判断坡顶外侧格是否匹配层级.
func _top_ok(hi: Vector2i, cell: Vector2i, lv: int) -> bool:
	if not in_bounds(hi):
		return false
	if not is_ramp(hi):
		return get_level(hi) == lv
	# 两格之间连线的中点.
	var mid := (Vector2(hi) + Vector2(cell)) * 0.5
	return absf(surface_height(hi, mid) - float(lv * rise)) < 0.5


# 坡道是否仍然成立. 石阶 -- 两侧邻格都是平地, 高侧 等于 level, 低侧 等于 level 减 1, 而且朝向镜头.
# 山坡 -- 整道坡从坡脚一格一格排到坡顶(同方向, 同层级, 序号连着),
# 坡脚外面接 level 减 1 层(平地, 或者另一道坡的顶格), 坡顶外面是 level 层平地.
func _ramp_ok(cell: Vector2i) -> bool:
	# 当前格的坡道码.
	var code := get_ramp(cell)
	# 坡道方向码.
	var dir := code & 7
	if dir == 0:
		return true
	if is_stair(cell) and dir != RAMP_LOW_X and dir != RAMP_LOW_Y:
		return false
	# 高程方向的单位步进.
	var side := HIGH_SIDE[dir]
	# 高侧相邻格.
	var hi := cell + side
	# 低侧相邻格.
	var lo := cell - side
	if not in_bounds(hi) or not in_bounds(lo):
		return false
	# 当前格层级.
	var lv := get_level(cell)
	# 坡道内序号.
	var k := slope_index(cell)
	# 坡道总格数.
	var steps := slope_steps(cell)
	# 去掉序号后的坡道标识.
	var head := code & ~SLOPE_INDEX_MASK # 同一道坡里除了序号都相同
	# 高侧是否衔接.
	var ok_hi: bool
	if k + 1 < steps:
		ok_hi = get_ramp(hi) == (head | ((k + 1) << 4)) and get_level(hi) == lv
	else:
		ok_hi = _top_ok(hi, cell, lv)
	# 低侧是否衔接.
	var ok_lo: bool
	if k > 0:
		ok_lo = get_ramp(lo) == (head | ((k - 1) << 4)) and get_level(lo) == lv
	else:
		ok_lo = _foot_ok(lo, cell, lv)
	return ok_hi and ok_lo


# 把一格坏掉的坡道修到和周围相符 -- 石阶按两侧平地改层级 / 方向; 山坡试着整道重铺,
# 不行就整道压平成低的那层. 返回有没有改动.
func _refit_ramp(cell: Vector2i) -> bool:
	# 当前格的坡道码.
	var code := get_ramp(cell)
	if code == 0 or _ramp_ok(cell):
		return false
	# 坡道方向码.
	var dir := code & 7
	# 高程方向的单位步进.
	var side := HIGH_SIDE[dir]
	# 当前格的数组下标.
	var i := cell.y * map_size.x + cell.x
	if not is_stair(cell):
		# 整道坡的坡脚格.
		var foot := cell - side * slope_index(cell)
		if not _relay_slope(foot, dir, slope_steps(cell)):
			# 逐个处理坡道格.
			for k in slope_steps(cell):
				# 当前坡道格.
				var c := foot + side * k
				if is_slope(c) and (get_ramp(c) & 7) == dir:
					# 当前坡道格的数组下标.
					var j := c.y * map_size.x + c.x
					_cells[j] = clampi(get_level(c) - 1, 0, 255)
		return true
	# 高侧相邻格.
	var hi := cell + side
	# 低侧相邻格.
	var lo := cell - side
	# 高侧邻格层级.
	var lv_hi := get_level(hi) if in_bounds(hi) and not is_ramp(hi) else -1
	# 低侧邻格层级.
	var lv_lo := get_level(lo) if in_bounds(lo) and not is_ramp(lo) else -1
	if lv_hi >= 0 and lv_lo >= 0:
		# 两侧层级差一层时修正石阶方向.
		if lv_hi == lv_lo + 1 and (dir == RAMP_LOW_X or dir == RAMP_LOW_Y):
			_cells[i] = lv_hi | ((dir | RAMP_STAIR) << 8)
			return true
		if lv_lo == lv_hi + 1 and (dir == RAMP_HIGH_X or dir == RAMP_HIGH_Y):
			_cells[i] = lv_lo | ((OPPOSITE[dir] | RAMP_STAIR) << 8)
			return true
		# 两侧同层就压平成普通格子.
		if lv_hi == lv_lo:
			_cells[i] = lv_hi
			return true
	_cells[i] = clampi(get_level(cell) - 1, 0, 255)
	return true


# 按坡脚, 方向, 格数把一道山坡原样重铺(层级跟着坡顶那块平地走). 两头接不上, 路上有石阶都算失败.
func _relay_slope(foot: Vector2i, dir: int, steps: int) -> bool:
	if steps <= 0 or steps > MAX_SLOPE_STEPS or dir < RAMP_LOW_X or dir > RAMP_HIGH_Y:
		return false
	# 高程方向的单位步进.
	var side := HIGH_SIDE[dir]
	# 坡脚外侧格.
	var lo := foot - side
	# 坡顶外侧格.
	var top := foot + side * steps
	if not in_bounds(lo) or not in_bounds(top):
		return false
	# 坡顶所在层级.
	var lv := get_level(top)
	if not _foot_ok(lo, foot, lv) or not _top_ok(top, foot + side * (steps - 1), lv):
		return false
	# 检查每个坡道格能否铺设.
	for k in steps:
		# 当前坡道格.
		var c := foot + side * k
		if not in_bounds(c) or is_stair(c):
			return false
	# 逐格写入新的坡道码.
	for k in steps:
		# 当前坡道格.
		var c := foot + side * k
		_cells[c.y * map_size.x + c.x] = lv | ((dir | (k << 4) | ((steps - 1) << 6)) << 8)
	return true


# 某格层级变了之后, 把它自己和周围两圈之内的坡道修到成立为止(一道坡最多四格, 邻格的坡整道一起处理).
func _repair_around(cell: Vector2i) -> void:
	# 待修复的格子列表.
	var ring: Array[Vector2i] = []
	# 遍历纵向两圈范围.
	for dy in range(-2, 3):
		# 遍历横向两圈范围.
		for dx in range(-2, 3):
			if absi(dx) + absi(dy) <= 2:
				ring.append(cell + Vector2i(dx, dy))
	# 最多迭代修复几轮.
	for _pass in range(8):
		# 本轮是否有改动.
		var changed := false
		# 逐格尝试修复坡道.
		for c in ring:
			if in_bounds(c) and _refit_ramp(c):
				changed = true
		if not changed:
			break


#
# 高度与行走
#
## 格子 cell 的表面在点 p 处的高度(世界像素). p 可以落在 cell 的边上.
func surface_height(cell: Vector2i, p: Vector2) -> float:
	# 当前格的坡道方向码.
	var rp := get_ramp(cell) & 7
	# 当前格的层级.
	var lv := get_level(cell)
	if rp == 0:
		return lv * rise
	# t -- 在这一格里沿着爬升方向走了 0..1; 整道坡一起算是 (序号 加 t) / 格数.
	# 不夹住 t -- 边上的点被摆动挪出格子时按直线外推, 和邻格的公式正好接得上.
	var t := 0.0
	# 点相对格心的偏移.
	var d := p - Vector2(cell)
	match rp:
		# 按坡道方向算出格内爬升进度.
		RAMP_LOW_X:
			t = 0.5 - d.x
		RAMP_HIGH_X:
			t = d.x + 0.5
		RAMP_LOW_Y:
			t = 0.5 - d.y
		_:
			t = d.y + 0.5
	return (lv - 1) * rise + rise * (float(slope_index(cell)) + t) / float(slope_steps(cell))


## 连续格坐标 p 处的地表高度(世界像素). 地图之外是 0.
func height_at(p: Vector2) -> float:
	# 点所在的格坐标.
	var cell := Vector2i(floori(p.x + 0.5), floori(p.y + 0.5))
	if not in_bounds(cell):
		return 0.0
	return surface_height(cell, p)


## 点 p(连续格坐标)处地表的屏幕位置. z 等于 0 时与 WorldLogic.CellCenter 的整数格结果一致.
func surface_pos(p: Vector2) -> Vector2:
	return Vector2(
		(p.x - p.y) * half_w + origin.x,
		(p.x + p.y) * half_h + half_h - height_at(p)
	)


## 不计高度时点 p 的屏幕位置(原来的地面位置).
func natural_pos(p: Vector2) -> Vector2:
	return Vector2((p.x - p.y) * half_w + origin.x, (p.x + p.y) * half_h + half_h)


## 站在点 p 上的物件该用的排序 y. 平地上的结果和"脚底 y"只差 0.25 像素,
## 所以原来按脚底 y 排序的平地物件不用改.
func sort_y(p: Vector2) -> float:
	return (p.x + p.y) * half_h + height_at(p) * 0.5 + half_h - 0.25


## 排序节点的位置 -- x 是地表屏幕 x, y 是排序键(立绘作为它的子节点, 往下挪到地表).
func anchor_pos(p: Vector2) -> Vector2:
	# 该点的地表屏幕位置.
	var sp := surface_pos(p)
	return Vector2(sp.x, sort_y(p))


## 立绘挂在排序节点下时要往下挪的量(地表屏幕 y 减 排序键).
func anchor_offset(p: Vector2) -> float:
	return surface_pos(p).y - sort_y(p)


## 能不能从 from 走到 to(四向或斜向). 接不上的高差就是崖壁, 走不过去.
func can_step(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if not in_bounds(to_cell):
		return false
	# 目标格相对起点格的偏移.
	var d := to_cell - from_cell
	if d == Vector2i.ZERO:
		return true
	if absi(d.x) + absi(d.y) == 1:
		return in_bounds(from_cell) and _edge_continuous(from_cell, to_cell)
	if absi(d.x) == 1 and absi(d.y) == 1:
		# 斜穿 -- 和项目一样, 只要有一侧的直角路径连得上就算能走
		var m1 := Vector2i(from_cell.x + d.x, from_cell.y)
		# 斜向路径的另一个直角中间点.
		var m2 := Vector2i(from_cell.x, from_cell.y + d.y)
		# 第一条直角路径是否连通.
		var ok1: bool = in_bounds(from_cell) and in_bounds(m1) \
			and _edge_continuous(from_cell, m1) and _edge_continuous(m1, to_cell)
		# 第二条直角路径是否连通.
		var ok2: bool = in_bounds(from_cell) and in_bounds(m2) \
			and _edge_continuous(from_cell, m2) and _edge_continuous(m2, to_cell)
		return ok1 or ok2
	return false


# 两个相邻格共享边两端的表面高度都相等(容差半像素), 才算连在一起.
func _edge_continuous(a: Vector2i, b: Vector2i) -> bool:
	# 两格之间的方向偏移.
	var d := b - a
	# 共享边的第一个端点.
	var c1: Vector2
	# 共享边的第二个端点.
	var c2: Vector2
	if d.x != 0:
		c1 = Vector2(a.x + d.x * 0.5, a.y - 0.5)
		c2 = Vector2(a.x + d.x * 0.5, a.y + 0.5)
	else:
		c1 = Vector2(a.x - 0.5, a.y + d.y * 0.5)
		c2 = Vector2(a.x + 0.5, a.y + d.y * 0.5)
	return absf(surface_height(a, c1) - surface_height(b, c1)) < 0.5 \
		and absf(surface_height(a, c2) - surface_height(b, c2)) < 0.5


#
# 网格构建
#
## 所有排序条带节点, 按排序键从小到大. 每个节点的 position.y 就是它的排序键.
func band_nodes() -> Array[Node2D]:
	# 收集到的条带节点列表.
	var out: Array[Node2D] = []
	if _bands_root == null:
		return out
	# 遍历条带根节点的子节点.
	for child in _bands_root.get_children():
		if child is Node2D:
			out.append(child)
	out.sort_custom(func(a: Node2D, b: Node2D) -> bool: return a.position.y < b.position.y)
	return out


## 把层级数据重新生成网格. 数据改了之后调用.
func rebuild() -> void:
	if map_size.x <= 0 or map_size.y <= 0:
		return
	if not is_inside_tree():
		_dirty = true
		if relief_material == null:
			_ensure_resources()
		return
	# 不在场景树时先记脏标记, 进入后再补建.
	_dirty = false
	_ensure_resources()
	_upload_data()
	# 清掉旧的条带节点.
	for child in _bands_root.get_children():
		_bands_root.remove_child(child)
		child.queue_free()
	# 按排序键收集顶点数据.
	var buckets: Dictionary = {}
	_edge_cache.clear()
	_cut_cache.clear()
	_fillet_cache.clear()
	_vert_disp.clear()
	_lip_queue.clear()
	_read_shades()
	# 预计算全图统一角点位移场(所有崖边/非崖边/切角/补圆共享同一角点坐标, 杜绝裂缝与穿插)
	_build_vert_disp()
	# 逐行遍历地图格.
	for cy in range(map_size.y):
		# 逐列遍历当前行.
		for cx in range(map_size.x):
			_emit_cell(Vector2i(cx, cy), buckets)
	# 凹角补块要等它周围三块高平台的崖沿都定下来, 所以放在最后
	for cy in range(map_size.y):
		# 逐列补发凹角补块.
		for cx in range(map_size.x):
			# 四个角逐个检查.
			for k in 4:
				_emit_fillet(Vector2i(cx, cy), k, buckets)
	# 统一刷入悬挑草皮, 保证盖在所有同条带崖壁之上
	for item in _lip_queue:
		_poly_ex(item[0], item[1], item[2], item[3], item[4])
	_lip_queue.clear()
	# 为每个非空条带生成网格节点.
	for key in buckets:
		# 当前条带的顶点数据.
		var bucket: _Bucket = buckets[key]
		if bucket.idx.is_empty():
			continue
		# 网格表面数据数组.
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = bucket.verts
		arrays[Mesh.ARRAY_TEX_UV] = bucket.uvs
		arrays[Mesh.ARRAY_COLOR] = bucket.cols
		arrays[Mesh.ARRAY_INDEX] = bucket.idx
		# 新建数组网格.
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		# 新建网格实例节点.
		var node := MeshInstance2D.new()
		node.name = "Band_%d" % key
		node.mesh = mesh
		node.material = relief_material
		node.position = Vector2(0.0, float(key) * 0.25)
		_bands_root.add_child(node)
	rebuilt.emit()


# 把格数据上传成着色器贴图.
func _upload_data() -> void:
	# 贴图宽度, 至少为一.
	var w := maxi(map_size.x, 1)
	# 贴图高度, 至少为一.
	var h := maxi(map_size.y, 1)
	# 由格数据生成图像.
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, _cells.to_byte_array())
	if _data_tex == null or _data_tex.get_width() != w or _data_tex.get_height() != h:
		_data_tex = ImageTexture.create_from_image(img)
		relief_material.set_shader_parameter("reliefMap", _data_tex)
	else:
		_data_tex.update(img)
	relief_material.set_shader_parameter("reliefSize", Vector2(map_size))


# 屏幕位置 -- 世界 x 的原点在地图左边缘(origin.x), y 的原点与 CellCenter 一致.
func _screen(fx: float, fy: float, z: float) -> Vector2:
	return Vector2((fx - fy) * half_w + origin.x, (fx + fy) * half_h + half_h - z)


# 屏幕像素偏移换算回格坐标偏移 -- 让草皮/深色边条的外行 UV 跟着屏幕偏移走, 纹理不沿边线拉伸成竖条.
func _scr_to_grid(v: Vector2) -> Vector2:
	return Vector2(0.5 * (v.x / half_w + v.y / half_h), 0.5 * (v.y / half_h - v.x / half_w))


# 把屏幕纵坐标换算成条带排序键.
func _key(y: float) -> int:
	return roundi(y * 4.0)


# 取或新建指定排序键的条带.
func _bucket(buckets: Dictionary, key: int) -> _Bucket:
	# 已有条带或空.
	var bucket: _Bucket = buckets.get(key)
	if bucket == null:
		bucket = _Bucket.new()
		buckets[key] = bucket
	return bucket


# 往条带里加一个凸多边形(顶点按顺序绕一圈), 每个顶点带自己的 UV 和顶点色, 从 0 号顶点扇形三角化.
func _poly_ex(bucket: _Bucket, band_y: float, pts: PackedVector2Array, uvs: PackedVector2Array,
		cols: PackedColorArray) -> void:
	# 当前条带的顶点起始下标.
	var base := bucket.verts.size()
	# 逐个写入顶点, 贴图坐标和颜色.
	for k in pts.size():
		bucket.verts.append(pts[k] - Vector2(0.0, band_y))
		bucket.uvs.append(uvs[k])
		bucket.cols.append(cols[k])
	# 从零号顶点扇形三角化.
	for k in range(1, pts.size() - 1):
		bucket.idx.append(base)
		bucket.idx.append(base + k)
		bucket.idx.append(base + k + 1)


#
# 噪声
#
static func _hash01(a: float, b: float) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233 + 0.37) * 43758.5453, 1.0)


# 一维值噪声 -- t 每隔 1 换一个随机值, 中间平滑过渡; 结果在 1 ... 1
static func _noise1(t: float, seed_a: float, seed_b: float) -> float:
	# 当前位置的整数部分.
	var i := floori(t)
	# 当前位置的小数部分.
	var f := t - float(i)
	# 平滑插值系数.
	var u := f * f * (3.0 - 2.0 * f)
	# 起点随机值.
	var v0 := _hash01(float(i) + seed_a, seed_b)
	# 终点随机值.
	var v1 := _hash01(float(i + 1) + seed_a, seed_b)
	return lerpf(v0, v1, u) * 2.0 - 1.0


# 二次贝塞尔曲线取点.
static func _bezier(a: Vector2, ctrl: Vector2, b: Vector2, t: float) -> Vector2:
	# 曲线参数的反值.
	var m := 1.0 - t
	return a * (m * m) + ctrl * (2.0 * m * t) + b * (t * t)


# 沿格空间方向 out 水平挪 1 格, 相对一条沿 d 方向走的崖沿, 屏幕竖向让开多少像素.
# 崖沿正好顺着视线时是 0.
func _vertical_per_cell(d: Vector2, out: Vector2) -> float:
	# 崖沿方向在屏幕横轴上的投影量.
	var w := d.x - d.y
	# 屏幕竖向换算系数.
	var k: float
	if absf(w) > 0.15:
		k = absf((out.x + out.y) - (out.x - out.y) * (d.x + d.y) / w)
	else:
		k = absf(out.x + out.y)
	return half_h * k


# 崖壁的受光系数 -- 法线朝 加x 的面最暗, 朝 加y 的面次之, 朝侧面, 朝后的面按 1 算(基本看不见).
# 拐角处的弧线在两个朝向之间过渡.
func _shade_for(n: Vector2) -> float:
	# 法线横向正向分量.
	var px := maxf(n.x, 0.0)
	# 法线纵向正向分量.
	var py := maxf(n.y, 0.0)
	# 朝前程度.
	var front := clampf(px + py, 0.0, 1.0)
	if front <= 0.0:
		return 1.0
	return lerpf(1.0, lerpf(_shade_y, _shade_x, px / (px + py)), front)


# 读取着色器当前受光系数.
func _read_shades() -> void:
	# 材质上的横向受光系数.
	var sx: Variant = relief_material.get_shader_parameter("shadeX")
	# 材质上的纵向受光系数.
	var sy: Variant = relief_material.get_shader_parameter("shadeY")
	_shade_x = SHADE_X if sx == null else float(sx)
	_shade_y = SHADE_Y if sy == null else float(sy)


#
# 崖沿线, 角
#
# 格子 cell 的第 k 个角(行优先 -- 0 T 上, 1 R 右, 2 L 左, 3 B 下)的格坐标.
func _corner_pos(c: Vector2i, k: int) -> Vector2:
	return Vector2(c) + CORNER_OFF[k]


# 格边上的点 pos 落在格子 cell 的哪个角上.
func _corner_index(cell: Vector2i, pos: Vector2) -> int:
	# 点相对格心的偏移.
	var d := pos - Vector2(cell)
	return (1 if d.x > 0.0 else 0) + (2 if d.y > 0.0 else 0)


# 格子 cell 第 side 条边的崖沿线(0 上边 T 到 R, 1 右边 R 到 B, 2 下边 B 到 L, 3 左边 L 到 T).
func _side_edge(c: Vector2i, side: int) -> _Edge:
	# 选出的格边对象.
	var e: _Edge
	match side:
		0:
			e = _get_edge(true, c.x, c.y)          # 自己和 (x, y 减 1)
		# 按边号取对应的相邻边.
		1:
			e = _get_edge(false, c.x + 1, c.y)     # 自己和 (x 加 1, y)
		2:
			e = _get_edge(true, c.x, c.y + 1)      # 自己和 (x, y 加 1)
		_:
			e = _get_edge(false, c.x, c.y)         # 自己和 (x 减 1, y)
	return e


# 沿着格子的边绕一圈时的边参数 -- 前两条边是正着走的, 后两条是倒着走的.
func _trav_to_s(side: int, sp: float) -> float:
	return sp if side < 2 else 1.0 - sp


# 格角点对应的全局格点索引 -- (x - 0.5, y - 0.5) 对应 Vector2i(x, y).
static func _pos_to_vert(pos: Vector2) -> Vector2i:
	return Vector2i(roundi(pos.x + 0.5), roundi(pos.y + 0.5))


# 全局格点索引转未位移格坐标.
static func _vert_to_pos(gv: Vector2i) -> Vector2:
	return Vector2(float(gv.x) - 0.5, float(gv.y) - 0.5)


# 取格边两个端点的全局格点索引.
static func _edge_verts(e: _Edge) -> Array[Vector2i]:
	return [_pos_to_vert(e.p0), _pos_to_vert(e.p1)]


# 取全局格点位移后的世界格坐标 -- 全图崖边/非崖边/切角/补圆共用同一个点, 彻底消除裂缝与穿插.
func _vert_pos(gv: Vector2i) -> Vector2:
	return _vert_to_pos(gv) + _vert_disp.get(gv, Vector2.ZERO)


# 预计算全图统一角点位移场 -- 按四邻格高差形态分类:
#   - 全平/无高差: 零位移
#   - 触及石阶: 零位移(石阶方正且与崖边无缝衔接)
#   - 触及山坡: 仅允许沿坡等高线方向微小摆动, 坡向交汇与多高程角全部锁定
#   - 纯平地崖点: 大尺度多格低频弧线摆动 + 凸角内收成自然岬角 + 凹角微外推成柔和湾口,
#     并做邻边防折叠钳制, 保证每格台顶星形三角化绝不自交.
func _build_vert_disp() -> void:
	_vert_disp.clear()
	if warp_amp <= 0.001:
		return
	# 四角相对格点 (ix, iy) 的四格偏移: 0=左上, 1=右上, 2=右下, 3=左下
	const CELL_OFF: Array[Vector2i] = [
		Vector2i(-1, -1), Vector2i(0, -1), Vector2i(0, 0), Vector2i(-1, 0)
	]
	# 指向四格中心的单位对角方向
	const TO_CELL: Array[Vector2] = [
		Vector2(-0.70710678, -0.70710678),
		Vector2(0.70710678, -0.70710678),
		Vector2(0.70710678, 0.70710678),
		Vector2(-0.70710678, 0.70710678)
	]
	# 每个格点邻接的四条边: [horizontal, a, b, idx_a, idx_b, normal_from_a_to_b]
	const VERT_EDGES: Array = [
		[true, -1, 0, 0, 3, Vector2(0.0, 1.0)],
		[true, 0, 0, 1, 2, Vector2(0.0, 1.0)],
		[false, 0, -1, 0, 1, Vector2(1.0, 0.0)],
		[false, 0, 0, 3, 2, Vector2(1.0, 0.0)],
	]
	var w_x := map_size.x
	var w_y := map_size.y
	# 第一遍: 按局部地形形态生成初始位移.
	for iy in range(w_y + 1):
		for ix in range(w_x + 1):
			var gv := Vector2i(ix, iy)
			var pos := _vert_to_pos(gv)
			var cells: Array[Vector2i] = []
			var hs := PackedFloat32Array()
			var any_stair := false
			var any_slope := false
			var h_min := 1e9
			var h_max := -1e9
			for oi in 4:
				var cc := Vector2i(ix + CELL_OFF[oi].x, iy + CELL_OFF[oi].y)
				cells.append(cc)
				var h := surface_height(cc, pos)
				hs.append(h)
				h_min = minf(h_min, h)
				h_max = maxf(h_max, h)
				if is_stair(cc):
					any_stair = true
				elif is_ramp(cc):
					any_slope = true
			# 内部连续平地/坡面无高差 -- 锁定
			if h_max - h_min <= 0.5:
				_vert_disp[gv] = Vector2.ZERO
				continue
			# 紧贴石阶/山坡的角点也参与有机位移(幅度收紧), 台阶与坡面边缘不再方方正正
			var soft := 1.0
			if any_stair:
				soft = 0.5
			elif any_slope:
				soft = 0.6
			# 收集四条邻边中高指向低的外法线
			var n_sum := Vector2.ZERO
			for ve in VERT_EDGES:
				var ia: int = ve[3]
				var ib: int = ve[4]
				var dh := hs[ia] - hs[ib]
				if absf(dh) > 0.5:
					var n_dir: Vector2 = ve[5] if dh > 0.0 else -ve[5]
					n_sum += n_dir
			# 对角鞍点(两高两矮对角分布) -- 锁定防止交叉
			var hi_cnt := 0
			var hi_idx := -1
			var lo_cnt := 0
			var lo_idx := -1
			var distinct: Array[int] = []
			for oi in 4:
				var lv_c := get_level(cells[oi])
				if not distinct.has(lv_c):
					distinct.append(lv_c)
				if hs[oi] >= h_max - 0.5:
					hi_cnt += 1
					hi_idx = oi
				if hs[oi] <= h_min + 0.5:
					lo_cnt += 1
					lo_idx = oi
			if hi_cnt == 2 and (hs[0] >= h_max - 0.5) == (hs[2] >= h_max - 0.5):
				_vert_disp[gv] = Vector2.ZERO
				continue
			# 三层及以上多级交汇 -- 锁定避免阶梯错层
			if distinct.size() >= 3:
				_vert_disp[gv] = Vector2.ZERO
				continue
			# 宏弧(跨 4~5 格大弯) + 中频自然岩瓣 + 切向错格
			var macro := _noise2(float(ix) * 0.20 + 3.1, float(iy) * 0.20 + 7.7, 1.0)
			var mid := _noise2(float(ix) * 0.46 + 11.3, float(iy) * 0.46 + 2.9, 5.0)
			var slide := _noise2(float(ix) * 0.24 + 19.4, float(iy) * 0.24 + 13.7, 13.0)
			var disp := Vector2.ZERO
			if hi_cnt == 1:
				# 1 高 3 矮(凸岬角) -- 朝高格中心内收成圆润自然岬角, 同时带有机不对称扰动
				var pull := 0.23 * (0.80 + 0.35 * (macro * 0.5 + 0.5))
				var asym := Vector2(mid, slide) * (warp_amp * 0.11)
				disp = TO_CELL[hi_idx] * pull + asym
			elif lo_cnt == 1:
				# 3 高 1 矮(凹湾口) -- 朝矮格微推柔化内直角, 严格受控避免补圆翻转
				var push := 0.14 * clampf(fillet_round, 0.0, 1.0) * (0.85 + 0.30 * (macro * 0.5 + 0.5))
				var asym := Vector2(mid, slide) * (warp_amp * 0.08)
				disp = TO_CELL[lo_idx] * push + asym
			elif n_sum.length_squared() > 0.01:
				# 2 高 2 矮直崖段 -- 沿外法线做跨格大弧摆动 + 切向柔和错位
				var n_out := n_sum.normalized()
				var t_dir := Vector2(-n_out.y, n_out.x)
				var n_shift := (macro * 0.62 + mid * 0.22) * warp_amp
				var t_shift := slide * 0.28 * warp_amp
				disp = n_out * n_shift + t_dir * t_shift
			# 紧贴石阶/山坡的角点收幅
			disp *= soft
			# 地图边界外缘不越界
			if ix == 0 and disp.x < 0.0:
				disp.x = 0.0
			elif ix == w_x and disp.x > 0.0:
				disp.x = 0.0
			if iy == 0 and disp.y < 0.0:
				disp.y = 0.0
			elif iy == w_y and disp.y > 0.0:
				disp.y = 0.0
			# 星形安全钳制: 任意格点位移 <= 0.36 格, 四邻格顶面扇形三角化永不翻转
			disp.x = clampf(disp.x, -0.36, 0.36)
			disp.y = clampf(disp.y, -0.36, 0.36)
			_vert_disp[gv] = disp
	# 第二遍: 邻边防折叠松弛 -- 确保相邻格点在边方向上至少保持 0.34 格跨度.
	for _pass in 2:
		for iy in range(w_y + 1):
			for ix in range(w_x):
				var g0 := Vector2i(ix, iy)
				var g1 := Vector2i(ix + 1, iy)
				var x0: float = float(g0.x) - 0.5 + _vert_disp[g0].x
				var x1: float = float(g1.x) - 0.5 + _vert_disp[g1].x
				if x1 - x0 < 0.34:
					var mid_x := (x0 + x1) * 0.5
					_vert_disp[g0].x = clampf(mid_x - 0.17 - (float(g0.x) - 0.5), -0.36, 0.36)
					_vert_disp[g1].x = clampf(mid_x + 0.17 - (float(g1.x) - 0.5), -0.36, 0.36)
		for iy in range(w_y):
			for ix in range(w_x + 1):
				var g0 := Vector2i(ix, iy)
				var g1 := Vector2i(ix, iy + 1)
				var y0: float = float(g0.y) - 0.5 + _vert_disp[g0].y
				var y1: float = float(g1.y) - 0.5 + _vert_disp[g1].y
				if y1 - y0 < 0.34:
					var mid_y := (y0 + y1) * 0.5
					_vert_disp[g0].y = clampf(mid_y - 0.17 - (float(g0.y) - 0.5), -0.36, 0.36)
					_vert_disp[g1].y = clampf(mid_y + 0.17 - (float(g1.y) - 0.5), -0.36, 0.36)


# 取或新建一条格边.
func _get_edge(horizontal: bool, a: int, b: int) -> _Edge:
	# 边缓存键.
	var cache_key := Vector3i(1 if horizontal else 0, a, b)
	if _edge_cache.has(cache_key):
		# 缓存里的格边.
		var cached: _Edge = _edge_cache[cache_key]
		return cached
	# 新建格边对象.
	var e := _Edge.new()
	if horizontal:
		# 沿 x 的边 -- 固定 fy 等于 b 减 0.5, 减 侧是 (a, b 1), 加 侧是 (a, b)
		e.p0 = Vector2(a - 0.5, b - 0.5)
		e.p1 = Vector2(a + 0.5, b - 0.5)
		e.normal = Vector2(0.0, 1.0)
		e.ca = Vector2i(a, b - 1)
		e.cb = Vector2i(a, b)
	else:
		# 沿 y 的边 -- 固定 fx 等于 a 减 0.5, 减 侧是 (a 1, b), 加 侧是 (a, b)
		e.p0 = Vector2(a - 0.5, b - 0.5)
		e.p1 = Vector2(a - 0.5, b + 0.5)
		e.normal = Vector2(1.0, 0.0)
		e.ca = Vector2i(a - 1, b)
		e.cb = Vector2i(a, b)
	# 按格子坐标生成噪声种子和摆动幅度.
	e.seed = _hash01(a * 1.31 + (7.0 if horizontal else 0.0), b * 2.17) * 64.0
	e.amp = warp_amp * (0.45 + 0.55 * _hash01(a * 3.7 + 1.0, b * 5.3 + (11.0 if horizontal else 0.0)))
	e.free0 = absf(surface_height(e.ca, e.p0) - surface_height(e.cb, e.p0)) > 0.5
	e.free1 = absf(surface_height(e.ca, e.p1) - surface_height(e.cb, e.p1)) > 0.5
	e.cliff = e.free0 or e.free1
	if e.cliff:
		# 有高差的两端 -- 高的一格可能把伸出去的角切圆了, 矮的一格的角上可能补了圆
		e.cut0 = maxf(_corner_cut(e.ca, _corner_index(e.ca, e.p0)), _corner_cut(e.cb, _corner_index(e.cb, e.p0)))
		e.cut1 = maxf(_corner_cut(e.ca, _corner_index(e.ca, e.p1)), _corner_cut(e.cb, _corner_index(e.cb, e.p1)))
		e.strip0 = maxf(_fillet_len(e.ca, e.p0), _fillet_len(e.cb, e.p0))
		e.strip1 = maxf(_fillet_len(e.ca, e.p1), _fillet_len(e.cb, e.p1))
	_edge_cache[cache_key] = e
	return e


# 凸角切圆 -- 这一格在这个角上比两条边对面的邻格都高, 就把伸出去的角切圆.
# 返回切掉的边长(格), 0 表示不切. 坡道(石阶, 山坡)及其对角邻格保持方正衔接.
func _corner_cut(c: Vector2i, k: int) -> float:
	# 切圆缓存键.
	var cache_key := Vector3i(c.x, c.y, k)
	if _cut_cache.has(cache_key):
		# 缓存里的切圆长度.
		var out: float = _cut_cache[cache_key]
		return out
	# 结果切圆长度.
	var value := 0.0
	if get_level(c) > 0 and not is_ramp(c):
		# 当前角的偏移向量.
		var off: Vector2 = CORNER_OFF[k]
		# 当前角的世界坐标.
		var k_pos := _corner_pos(c, k)
		# 横向外侧方向.
		var sx := 1 if off.x > 0.0 else -1
		# 纵向外侧方向.
		var sy := 1 if off.y > 0.0 else -1
		# 对角邻格是坡道或石阶时不切圆, 避免侵入阶梯/山坡边缘
		if not is_ramp(c + Vector2i(sx, sy)):
			# 当前角的高度.
			var zc := surface_height(c, k_pos)
			if zc - surface_height(c + Vector2i(sx, 0), k_pos) > 0.5 \
					and zc - surface_height(c + Vector2i(0, sy), k_pos) > 0.5:
				value = corner_round * (0.86 + 0.14 * _hash01(c.x * 4.7 + k, c.y * 6.1 + k * 3.0))
	_cut_cache[cache_key] = value
	return value


# 凹角补圆 -- 这个角周围另外三格是同一层的平地, 都比本格高, 就在本格的这个角上补一小块那一层,
# 把内角抹圆. 返回补块的层级, 0 表示补不了.
func _fillet_level(c: Vector2i, k: int) -> int:
	# 补圆缓存键.
	var cache_key := Vector3i(c.x, c.y, k)
	if _fillet_cache.has(cache_key):
		# 缓存里的补圆层级.
		var out: int = _fillet_cache[cache_key]
		return out
	# 结果补圆层级.
	var value := 0
	if not is_ramp(c):
		# 当前角的偏移向量.
		var off: Vector2 = CORNER_OFF[k]
		# 当前角的世界坐标.
		var k_pos := _corner_pos(c, k)
		# 横向外侧方向.
		var sx := 1 if off.x > 0.0 else -1
		# 纵向外侧方向.
		var sy := 1 if off.y > 0.0 else -1
		# 横向邻格.
		var n1 := c + Vector2i(sx, 0)
		# 纵向邻格.
		var n2 := c + Vector2i(0, sy)
		# 斜向邻格.
		var nd := c + Vector2i(sx, sy)
		# 横向邻格的层级.
		var lv := get_level(n1)
		if lv > 0 and not is_ramp(n1) and not is_ramp(n2) and not is_ramp(nd) \
				and get_level(n2) == lv and get_level(nd) == lv \
				and lv * rise - surface_height(c, k_pos) > 0.5:
			value = lv
	_fillet_cache[cache_key] = value
	return value


# 格边的 pos 端如果被凹角补块盖住了, 返回盖住的长度.
func _fillet_len(c: Vector2i, pos: Vector2) -> float:
	return fillet_round if _fillet_level(c, _corner_index(c, pos)) > 0 else 0.0


# 二维值噪声 -- x, y 每隔 1 换一组随机值, 中间平滑过渡; 结果在 1 ... 1
static func _noise2(x: float, y: float, seed_a: float) -> float:
	# 横坐标整数部分.
	var ix := floori(x)
	# 纵坐标整数部分.
	var iy := floori(y)
	# 横坐标小数部分.
	var fx := x - float(ix)
	# 纵坐标小数部分.
	var fy := y - float(iy)
	# 横向平滑系数.
	var ux := fx * fx * (3.0 - 2.0 * fx)
	# 纵向平滑系数.
	var uy := fy * fy * (3.0 - 2.0 * fy)
	# 角点零零的随机值.
	var v00 := _hash01(float(ix) + seed_a, float(iy) + seed_a * 1.7)
	# 角点一零的随机值.
	var v10 := _hash01(float(ix + 1) + seed_a, float(iy) + seed_a * 1.7)
	# 角点零一的随机值.
	var v01 := _hash01(float(ix) + seed_a, float(iy + 1) + seed_a * 1.7)
	# 角点一一的随机值.
	var v11 := _hash01(float(ix + 1) + seed_a, float(iy + 1) + seed_a * 1.7)
	return lerpf(lerpf(v00, v10, ux), lerpf(v01, v11, ux), uy) * 2.0 - 1.0


# 查一条同向相邻格边是不是同向连续的崖边 -- 用于 C1 连续三次 Hermite 样条切线.
func _neighbor_cliff_pos(horizontal: bool, a: int, b: int, gv_shared: Vector2i, ref_normal: Vector2) -> Variant:
	if a < -1 or b < -1 or a > map_size.x + 1 or b > map_size.y + 1:
		return null
	var ne := _get_edge(horizontal, a, b)
	if not ne.cliff:
		return null
	# 检查两边的崖壁朝向是否一致(避免 90 度折角处样条过冲)
	var p_sh := _vert_to_pos(gv_shared)
	var dh := surface_height(ne.ca, p_sh) - surface_height(ne.cb, p_sh)
	if absf(dh) <= 0.5:
		return null
	var n_ne := ne.normal if dh > 0.0 else -ne.normal
	if n_ne.dot(ref_normal) < 0.5:
		return null
	return _vert_pos(gv_shared)


# 崖沿线上参数 s(0 ... 1)处的位置 -- 统一以两端角点 _vert_pos 为端点:
#   - 非崖边: 两端角点直连(相邻格完全重合, 零裂缝)
#   - 崖边: C1 连续三次 Hermite 样条串接同向相邻崖边, 形成跨格流畅自然大弧线
func _edge_point(e: _Edge, s: float) -> Vector2:
	var vs := _edge_verts(e)
	var v0 := _vert_pos(vs[0])
	var v1 := _vert_pos(vs[1])
	if not e.cliff or warp_amp <= 0.0:
		return v0.lerp(v1, s)
	var horizontal := absf(e.p1.x - e.p0.x) > 0.5
	# 当前边的崖壁法线(从高指向低)
	var dh_mid := surface_height(e.ca, e.p0.lerp(e.p1, 0.5)) - surface_height(e.cb, e.p0.lerp(e.p1, 0.5))
	var ref_n := e.normal if dh_mid >= 0.0 else -e.normal
	# 向两侧寻找同向延续的崖边角点, 构建 Catmull-Rom 切线
	var step := Vector2i(1, 0) if horizontal else Vector2i(0, 1)
	var prev_v: Variant = _neighbor_cliff_pos(horizontal, vs[0].x - step.x, vs[0].y - step.y, vs[0] - step, ref_n)
	var next_v: Variant = _neighbor_cliff_pos(horizontal, vs[1].x, vs[1].y, vs[1] + step, ref_n)
	var p_prev: Vector2 = prev_v if prev_v != null else (v0 * 2.0 - v1)
	var p_next: Vector2 = next_v if next_v != null else (v1 * 2.0 - v0)
	var m0 := (v1 - p_prev) * 0.42
	var m1 := (p_next - v0) * 0.42
	var s2 := s * s
	var s3 := s2 * s
	var pt := v0 * (2.0 * s3 - 3.0 * s2 + 1.0) \
		+ m0 * (s3 - 2.0 * s2 + s) \
		+ v1 * (-2.0 * s3 + 3.0 * s2) \
		+ m1 * (s3 - s2)
	# 基础曲线先钳到 ±0.34, 再叠加中段鼓肚(两端取值与切线都为 0, 和邻格/切角弧线无缝相接), 总偏移仍限 ±0.46
	var q := e.p0.lerp(e.p1, s)
	var dev := pt - q
	dev = Vector2(clampf(dev.x, -0.34, 0.34), clampf(dev.y, -0.34, 0.34))
	# 中段鼓肚窗口 sin^2
	var wnd := sin(PI * s)
	wnd *= wnd
	if wnd > 0.0001:
		# 大尺度自然弧瓣 + 小尺度岩沿起伏, 沿朝外法线鼓出/凹进
		var lobe := _noise1(s * 1.55 + e.seed, 2.0, 7.0)
		var ripple := _noise1(s * 4.10 + e.seed * 0.5, 11.0, 3.0)
		dev += ref_n * (warp_amp * (0.24 * lobe + 0.06 * ripple) * wnd)
	return q + Vector2(clampf(dev.x, -0.46, 0.46), clampf(dev.y, -0.46, 0.46))


# 沿着一条边走时取哪些采样点 -- 两端各留出 cut, 中间是固定的等分点.
func _edge_params(e: _Edge, cut_start: float, cut_end: float) -> PackedFloat32Array:
	# 采样参数列表.
	var out := PackedFloat32Array([cut_start])
	# 崖边的分段数.
	var count := edge_segments if e.cliff else 1
	# 末端的截断位置.
	var hi := 1.0 - cut_end
	if hi <= cut_start + 0.001:
		return out
	# 逐个生成内部等分点.
	for k in count + 1:
		# 当前等分参数.
		var sp := float(k) / float(count)
		if sp > cut_start + 0.001 and sp < hi - 0.001:
			out.append(sp)
	out.append(hi)
	return out


# 格角点在统一位移场里的位置 -- 直接返回全局角点坐标, 与相邻两条边端点完全重合.
func _corner_point(c: Vector2i, k: int) -> Vector2:
	return _vert_pos(_pos_to_vert(_corner_pos(c, k)))


# 凸角切圆的弧线 -- 从到这个角结束的边上(离角 cut 远的地方)拐到从这个角出发的边上.
# 返回 [位置, 格坐标], 各 5 个点 -- 起点, 3 个弧线上的点, 终点.
# 控制点用位移后的角点, 弧线和两头的曲线段平滑相接.
func _corner_arc(c: Vector2i, k: int) -> Array:
	# 这个角的切圆长度.
	var cut_len := _corner_cut(c, k)
	# 进入该角的边.
	var side_in: int = SIDE_AT_END[k]
	# 离开该角的边.
	var side_out: int = SIDE_AT_START[k]
	# 进入该角的格边对象.
	var e_in := _side_edge(c, side_in)
	# 离开该角的格边对象.
	var e_out := _side_edge(c, side_out)
	# 进入边上的弧线起点参数.
	var s_a := _trav_to_s(side_in, 1.0 - cut_len)
	# 离开边上的弧线终点参数.
	var s_b := _trav_to_s(side_out, cut_len)
	# 弧线起点位置.
	var a_p := _edge_point(e_in, s_a)
	# 弧线终点位置.
	var b_p := _edge_point(e_out, s_b)
	# 弧线起点格坐标.
	var a_q := e_in.p0.lerp(e_in.p1, s_a)
	# 弧线终点格坐标.
	var b_q := e_out.p0.lerp(e_out.p1, s_b)
	# 位移后的角点位置.
	var k_p := _corner_point(c, k)
	# 角点的理论坐标.
	var k_pos := _corner_pos(c, k)
	# 弧线位置点列表.
	var pts := PackedVector2Array([a_p])
	# 弧线格坐标点列表.
	var qs := PackedVector2Array([a_q])
	# 沿曲线取三个内部采样点.
	for t: float in [0.25, 0.5, 0.75]:
		pts.append(_bezier(a_p, k_p, b_p, t))
		qs.append(_bezier(a_q, k_pos, b_q, t))
	pts.append(b_p)
	qs.append(b_q)
	return [pts, qs]


# 折线上各点朝外的法线 -- 垂直于折线, 背离 inside 这一点.
func _line_normals(pts: PackedVector2Array, inside: Vector2) -> PackedVector2Array:
	# 折线顶点数量.
	var n := pts.size()
	# 结果法线列表.
	var out := PackedVector2Array()
	# 逐个顶点求法线.
	for i in n:
		# 当前点的切线方向.
		var tang := (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		# 切线的垂直法线.
		var nrm := Vector2(-tang.y, tang.x)
		if nrm.dot(pts[i] - inside) < 0.0:
			nrm = -nrm
		out.append(nrm)
	return out


# 崖脚和格边之间补的那一小块台面 -- 排在同一排的崖壁和它们的投影带之前, 后面的东西之后
func _fill_key(sigma_low: float, z: float) -> int:
	return _key(half_h * sigma_low + z * 0.5 + half_h - 1.0)


#
# 发几何
#
# 一块台面 -- 顶点按顺序绕一圈, 0 号顶点要能看见其余所有顶点(从它扇形三角化).
func _emit_flat(buckets: Dictionary, key: int, pts: PackedVector2Array, qs: PackedVector2Array,
		zs: PackedFloat32Array) -> void:
	if pts.size() < 3:
		return
	# 目标排序条带.
	var bucket := _bucket(buckets, key)
	# 条带基准纵坐标.
	var band := float(key) * 0.25
	# 转换后的顶点位置.
	var verts := PackedVector2Array()
	# 逐个顶点换算屏幕位置.
	for i in pts.size():
		verts.append(_screen(pts[i].x, pts[i].y, zs[i]) - Vector2(0.0, band))
	# 顶点颜色列表.
	var cols := PackedColorArray()
	cols.resize(pts.size())
	cols.fill(COL_TOP)
	# 当前条带的顶点起始下标.
	var base := bucket.verts.size()
	bucket.verts.append_array(verts)
	bucket.uvs.append_array(qs)
	bucket.cols.append_array(cols)
	# 从零号顶点扇形三角化.
	for i in range(1, pts.size() - 1):
		bucket.idx.append(base)
		bucket.idx.append(base + i)
		bucket.idx.append(base + i + 1)


# 一格的台顶 -- 四条边(本格高的那一侧带摆动)加 切圆的角, 从格心扇形三角化.
# UV 用没摆动的格坐标, 着色器照旧按格子取数据; 高度按摆动后的位置算.
# 一格的台顶 -- 四条边 加 切圆的角, 从格心扇形三角化.
# UV 用没摆动的格坐标, 着色器照旧按格子取数据; 高度按摆动后的位置算.
# 边弯不弯只看这条格边本身有没有高差(e.cliff), 不看本格是高是矮 --
# 高的一格和矮的一格共用同一条曲线, 崖壁正好落在两块台面的交界上, 谁也不会盖住谁, 也不会露缝.
func _emit_top(c: Vector2i, buckets: Dictionary, top_key: int) -> void:
	# 台顶轮廓点列表.
	var pts := PackedVector2Array()
	# 台顶轮廓格坐标列表.
	var qs := PackedVector2Array()
	# 是否跳过下一条边的首个点.
	var skip_first := false
	# 依次处理四条边.
	for side in 4:
		# 当前边的对象.
		var e := _side_edge(c, side)
		# 只按本格自己的凸角切圆截断, 不借用邻格切圆, 避免矮格缺角
		var cut_start := _corner_cut(c, SIDE_START[side])
		var cut_end := _corner_cut(c, SIDE_END[side])
		# 当前边的采样参数.
		var params := _edge_params(e, cut_start, cut_end)
		# 逐个参数生成轮廓点.
		for sp in params:
			if skip_first:
				skip_first = false
				continue
			# 转换到边自身走向的参数.
			var s := _trav_to_s(side, sp)
			pts.append(_edge_point(e, s))
			qs.append(e.p0.lerp(e.p1, s))
		# 当前边的终点角编号.
		var k_end: int = SIDE_END[side]
		if _corner_cut(c, k_end) > 0.0:
			# 终点角的切圆弧线.
			var arc := _corner_arc(c, k_end)
			# 弧线位置点.
			var arc_pts: PackedVector2Array = arc[0]
			# 弧线格坐标点.
			var arc_qs: PackedVector2Array = arc[1]
			# 跳过弧线起点, 避免重复.
			for i in range(1, arc_pts.size()):
				pts.append(arc_pts[i])
				qs.append(arc_qs[i])
		# 下一条边的起点(有弧线时是弧线的终点)就是这一圈当前所在的点, 不重复加
		skip_first = true
	if pts.size() > 2 and pts[pts.size() - 1].is_equal_approx(pts[0]):
		pts.remove_at(pts.size() - 1)
		qs.remove_at(qs.size() - 1)
	# 轮廓点数量.
	var n := pts.size()
	if n < 3:
		return
	# 格心位置.
	var centre := Vector2(c)
	# 以格心为扇心的位置列表(末尾补回起点, 让 _emit_flat 闭合最后一条边).
	var poly_pts := PackedVector2Array([centre])
	# 以格心为扇心的格坐标列表.
	var poly_qs := PackedVector2Array([centre])
	# 各顶点高度列表.
	var zs := PackedFloat32Array([surface_height(c, centre)])
	# 逐个加入轮廓顶点.
	for i in n:
		poly_pts.append(pts[i])
		poly_qs.append(qs[i])
		zs.append(surface_height(c, pts[i]))
	poly_pts.append(pts[0])
	poly_qs.append(qs[0])
	zs.append(zs[1])
	_emit_flat(buckets, top_key, poly_pts, poly_qs, zs)


# 一条格边的采样, 只取真正属于这一段崖沿的部分(两头留出切圆, 凹角补圆) --
# [位置, 格坐标, 法线, 受光系数]
func _edge_samples(c: Vector2i, side: int, outward: Vector2) -> Array:
	# 当前边的对象.
	var e := _side_edge(c, side)
	# 起点端的切圆长度.
	var cut_start := _corner_cut(c, SIDE_START[side])
	# 终点端的切圆长度.
	var cut_end := _corner_cut(c, SIDE_END[side])
	if side < 2:
		cut_start = maxf(cut_start, e.strip0)
		cut_end = maxf(cut_end, e.strip1)
	else:
		cut_start = maxf(cut_start, e.strip1)
		cut_end = maxf(cut_end, e.strip0)
	# 当前边的采样参数.
	var params := _edge_params(e, cut_start, cut_end)
	# 采样点位置列表.
	var p := PackedVector2Array()
	# 采样点格坐标列表.
	var q := PackedVector2Array()
	# 采样点法线列表.
	var nrm := PackedVector2Array()
	# 采样点受光系数列表.
	var sh := PackedFloat32Array()
	# 逐个采样参数生成数据.
	for sp in params:
		# 转换到边自身走向的参数.
		var s := _trav_to_s(side, sp)
		p.append(_edge_point(e, s))
		q.append(e.p0.lerp(e.p1, s))
		nrm.append(outward)
		sh.append(_shade_for(outward))
	return [p, q, nrm, sh]


# 朝镜头的崖壁 -- 第 1 条边(加x 面)和第 2 条边(加y 面), 本格比对面高才发.
func _emit_front_wall(c: Vector2i, side: int, buckets: Dictionary, top_key: int) -> void:
	# 当前边的对象.
	var e := _side_edge(c, side)
	if not e.cliff:
		return
	# 当前格的朝外法线.
	var outward := e.normal if c == e.ca else -e.normal
	# 对面的较矮一格.
	var low := e.cb if c == e.ca else e.ca
	# 当前边的采样数据.
	var packed := _edge_samples(c, side, outward)
	# 采样点位置列表.
	var p: PackedVector2Array = packed[0]
	# 每个采样点对应的较矮格.
	var lows: Array[Vector2i] = []
	# 每个采样点的顶面高度.
	var zt := PackedFloat32Array()
	# 逐个采样点收集高度.
	for pt in p:
		lows.append(low)
		zt.append(surface_height(c, pt))
	_emit_wall(buckets, c, lows, float(low.x + low.y), p, packed[1], zt, packed[2], packed[3],
		top_key, false, STRIP_RIM, true)


# 背面的崖沿 -- 崖壁看不见, 只在台顶沿崖沿发一条带墨线的深色边, 把轮廓勾出来.
func _emit_back_rim(c: Vector2i, side: int, buckets: Dictionary, top_key: int) -> void:
	# 当前边的对象.
	var e := _side_edge(c, side)
	if not e.cliff:
		return
	# 当前格的朝外法线.
	var outward := e.normal if c == e.ca else -e.normal
	# 对面的较矮一格.
	var low := e.cb if c == e.ca else e.ca
	# 当前边的采样数据.
	var packed := _edge_samples(c, side, outward)
	# 采样点位置列表.
	var p: PackedVector2Array = packed[0]
	# 每个采样点对应的较矮格.
	var lows: Array[Vector2i] = []
	# 每个采样点的顶面高度.
	var zt := PackedFloat32Array()
	# 逐个采样点收集高度.
	for pt in p:
		lows.append(low)
		zt.append(surface_height(c, pt))
	_emit_wall(buckets, c, lows, float(low.x + low.y), p, packed[1], zt, packed[2], packed[3],
		top_key, true, STRIP_RIM_INK, false)


# 某格边折线靠近 anchor 那一端的端点草皮/深色边偏移 -- 与 _emit_wall 里端点的单侧偏移公式一致,
# 供切角弧线首尾焊接, 使两条折线在切点处共用同一个偏移向量.
func _edge_end_welds(c: Vector2i, side: int, anchor: Vector2) -> Array:
	# 该边对象.
	var e := _side_edge(c, side)
	# 朝外法线.
	var outward := e.normal if c == e.ca else -e.normal
	# 该边折线的采样数据.
	var packed := _edge_samples(c, side, outward)
	# 采样点位置列表.
	var p: PackedVector2Array = packed[0]
	if p.size() < 2:
		return []
	# 靠近 anchor 的一端是折线末端还是首端.
	var at_end := p[p.size() - 1].distance_to(anchor) < p[0].distance_to(anchor)
	# 相邻一段的两个采样点下标.
	var i0 := p.size() - 2 if at_end else 0
	var i1 := p.size() - 1 if at_end else 1
	# 两个采样点的屏幕位置.
	var ea := _screen(p[i0].x, p[i0].y, surface_height(c, p[i0]))
	var eb := _screen(p[i1].x, p[i1].y, surface_height(c, p[i1]))
	# 段方向与屏幕单位法线(对齐朝外方向).
	var es := eb - ea
	var es_len := es.length()
	var perp := Vector2(0.0, 1.0)
	if es_len > 0.5:
		perp = Vector2(-es.y / es_len, es.x / es_len)
		var out_scr := Vector2((outward.x - outward.y) * half_w, (outward.x + outward.y) * half_h)
		if perp.dot(out_scr) < 0.0:
			perp = -perp
	# 该边是背面崖沿还是正面崖壁(和 _emit_cell 的分工一致).
	var rim_only := side == 0 or side == 3
	# 该段是否算正面(和 _emit_wall 的 seg_front 判断一致).
	var seg_front := (not rim_only) and (outward.x + outward.y > 0.02)
	if seg_front and perp.y < 0.15:
		perp = Vector2(perp.x, 0.15).normalized()
	# 端点位置的收窄系数.
	var q_pt := p[i1] if at_end else p[i0]
	var stair_here := is_stair(c)
	var taper := 1.0 if stair_here else _stair_taper(q_pt)
	# 深色边端部偏移.
	var rim_off := Vector2.ZERO
	var rim_base := rim_px * (0.45 + 0.55 * taper)
	if not stair_here and rim_base > 0.01:
		var rim_dir := perp if not seg_front else -perp
		rim_off = rim_dir * rim_base
	# 草皮端部偏移.
	var lip_off := Vector2.ZERO
	var base_lip := lip_px
	if not stair_here and is_ramp(c):
		base_lip = maxf(lip_px, ramp_lip_px)
	if seg_front and not stair_here and base_lip > 0.5:
		lip_off = perp * base_lip * taper
	return [lip_off, rim_off]


# 切圆的角 -- 弧线下面的崖壁(前角和左右两个角), 后角只勾一条深色边.
# 角上切掉的那一小块如果下面不是原地面, 补成崖脚那一层(两层不同就沿斜线分两半).
func _emit_corner(c: Vector2i, k: int, buckets: Dictionary, top_key: int) -> void:
	if _corner_cut(c, k) <= 0.0:
		return
	# 终点角的切圆弧线.
	var arc := _corner_arc(c, k)
	# 弧线位置点列表.
	var pts: PackedVector2Array = arc[0]
	# 弧线格坐标点列表.
	var qs: PackedVector2Array = arc[1]
	# 弧线点数量.
	var count := pts.size()
	# 中点下标.
	var half := count >> 1
	# 角的理论坐标.
	var k_pos := _corner_pos(c, k)
	# 补块的扇形中心用位移后的角点, 和弧线两端在同一个位移场里, 才不会盖到旁边的台面上
	var k_p := _corner_point(c, k)
	# 进入该角的格边.
	var e_in := _side_edge(c, SIDE_AT_END[k])
	# 离开该角的格边.
	var e_out := _side_edge(c, SIDE_AT_START[k])
	# 进入边对面的较矮格.
	var low_a := e_in.cb if c == e_in.ca else e_in.ca
	# 离开边对面的较矮格.
	var low_b := e_out.cb if c == e_out.ca else e_out.ca
	# 是否是背面的角.
	var back := k == 0

	if not back:
		# 把弧线分成前后两半补台面.
		for part in 2:
			# 当前半边对应的较矮格.
			var low := low_a if part == 0 else low_b
			# 补块多边形位置点.
			var fp := PackedVector2Array([k_p])
			# 补块多边形格坐标点.
			var fq := PackedVector2Array([k_pos])
			# 补块多边形高度点.
			var fz := PackedFloat32Array([surface_height(low, k_pos)])
			# 当前半边的起始采样下标.
			var first := 0 if part == 0 else half
			# 当前半边的结束采样下标.
			var last := half if part == 0 else count - 1
			# 逐个收集弧线上的顶点.
			for i in range(first, last + 1):
				fp.append(pts[i])
				fq.append(qs[i])
				fz.append(surface_height(low, pts[i]))
			# 原地面(0 层)自己就在那儿铺着, 不用补
			var z_top := 0.0
			# 统计补块的最高高度.
			for z in fz:
				z_top = maxf(z_top, z)
			if z_top > 0.5:
				_emit_flat(buckets, _fill_key(float(low.x + low.y), fz[0]), fp, fq, fz)

	# 弧线上每个点对应的较矮格.
	var lows: Array[Vector2i] = []
	# 弧线上每个点的顶面高度.
	var zt := PackedFloat32Array()
	# 逐个顶点收集高度.
	for i in count:
		lows.append(low_a if i < half else low_b)
		zt.append(surface_height(c, pts[i]))
	# 弧线各点的法线.
	var nrm := _line_normals(pts, Vector2(c))
	# 弧线各点的受光系数.
	var sh := PackedFloat32Array()
	# 逐个顶点计算受光.
	for i in count:
		sh.append(_shade_for(nrm[i]))
	# 崖脚所在的格 -- 前角在本格前面的两格, 左右两个角和本格同一排
	var sigma_low := float(c.x + c.y) + (1.0 if k == 3 else 0.0)
	# 弧线两端与相邻边折线的端点焊接(取同一偏移), 跨折线不留缝
	var weld0: Array = _edge_end_welds(c, SIDE_AT_END[k], pts[0])
	var weld1: Array = _edge_end_welds(c, SIDE_AT_START[k], pts[count - 1])
	_emit_wall(buckets, c, lows, sigma_low, pts, qs, zt, nrm, sh,
		top_key, back, STRIP_RIM_INK if back else STRIP_RIM, false, weld0, weld1)


# 凹角补圆 -- 在本格(矮的那个)的角上补一小块高层平台, 弧线朝格心鼓出去, 把三块高平台的内角抹圆.
# 本格的上角正对镜头, 要画崖壁; 下角背对镜头, 只勾一条带墨线的边.
func _emit_fillet(c: Vector2i, k: int, buckets: Dictionary) -> void:
	# 当前角的补圆层级.
	var lv := _fillet_level(c, k)
	if lv <= 0:
		return
	# 角的理论坐标.
	var k_pos := _corner_pos(c, k)
	# 从这个角出发的边.
	var side_a: int = SIDE_AT_START[k] # 从这个角出发的边
	# 到这个角结束的边.
	var side_b: int = SIDE_AT_END[k] # 到这个角结束的边
	# 出发边对象.
	var e_a := _side_edge(c, side_a)
	# 结束边对象.
	var e_b := _side_edge(c, side_b)
	# 补圆长度.
	var flen := fillet_round
	# 出发边上的弧线起点参数.
	var s_a := _trav_to_s(side_a, flen)
	# 结束边上的弧线终点参数.
	var s_b := _trav_to_s(side_b, 1.0 - flen)
	# 弧线起点位置.
	var a_p := _edge_point(e_a, s_a)
	# 弧线终点位置.
	var b_p := _edge_point(e_b, s_b)
	# 弧线起点格坐标.
	var a_q := e_a.p0.lerp(e_a.p1, s_a)
	# 弧线终点格坐标.
	var b_q := e_b.p0.lerp(e_b.p1, s_b)
	# 补块的角点走统一角点坐标, 弧线中点锁定在 k_p 到格心 c 的安全内侧, 位移再大也绝不翻转自交
	var k_p := _corner_point(c, k)
	# 弧线中点目标位置(介于 k_p 与本格中心之间).
	var mid_target := k_p.lerp(Vector2(c), clampf(flen * 0.92, 0.25, 0.72))
	# 弧线控制点位置(让二次贝塞尔中点恰好落在 mid_target).
	var ctrl_p := mid_target * 2.0 - (a_p + b_p) * 0.5
	# 弧线控制点格坐标.
	var ctrl_q := a_q + b_q - k_pos

	# 补块的台面 -- K 到 沿 A 边到 A 到 弧线 到 B 到 沿 B 边回到 K
	var pts := PackedVector2Array([k_p])
	# 补块轮廓的格坐标列表.
	var qs := PackedVector2Array([k_pos])
	# 出发边上的沿途参数(从 k 出发走 flen).
	var along := _edge_params(e_a, 0.0, flen)
	# 逐个参数生成轮廓顶点.
	for i in along:
		if i <= 0.001 or i >= flen - 0.001:
			continue
		pts.append(_edge_point(e_a, _trav_to_s(side_a, i)))
		qs.append(e_a.p0.lerp(e_a.p1, _trav_to_s(side_a, i)))
	# 弧线位置点列表.
	var arc_p := PackedVector2Array([a_p])
	# 弧线格坐标点列表.
	var arc_q := PackedVector2Array([a_q])
	# 沿弧线取三个内部采样点.
	for t: float in [0.25, 0.5, 0.75]:
		arc_p.append(_bezier(a_p, ctrl_p, b_p, t))
		arc_q.append(_bezier(a_q, ctrl_q, b_q, t))
	arc_p.append(b_p)
	arc_q.append(b_q)
	pts.append_array(arc_p)
	qs.append_array(arc_q)
	along = _edge_params(e_b, 1.0 - flen, 0.0)
	# 逆序补上结束边上的沿途顶点.
	for i in range(along.size() - 1, -1, -1):
		if along[i] <= 1.0 - flen + 0.001 or along[i] >= 0.999:
			continue
		pts.append(_edge_point(e_b, _trav_to_s(side_b, along[i])))
		qs.append(e_b.p0.lerp(e_b.p1, _trav_to_s(side_b, along[i])))

	# 当前格的斜向排序坐标.
	var sigma := float(c.x + c.y)
	# 当前格低处高度.
	var z_low := surface_height(c, k_pos)
	# 补块顶面高度.
	var z_high := lv * rise
	# 排在这一排崖壁之后, 这一格上的物件之前
	var key := _key(half_h * sigma + z_low * 0.5 + half_h - 0.375)
	# 补块各顶点高度列表.
	var zs := PackedFloat32Array()
	zs.resize(pts.size())
	zs.fill(z_high)
	_emit_flat(buckets, key, pts, qs, zs)

	# 弧线点数量.
	var count := arc_p.size()
	# 弧线各点对应的较矮格.
	var lows: Array[Vector2i] = []
	# 弧线各点的高度.
	var zt := PackedFloat32Array()
	# 弧线各点的受光系数.
	var sh := PackedFloat32Array()
	# 弧线各点的法线.
	var nrm := _line_normals(arc_p, k_pos)
	# 逐个顶点计算受光.
	for i in count:
		lows.append(c)
		zt.append(z_high)
		sh.append(_shade_for(nrm[i]))
	# 是否是背面的角.
	var back := k == 3
	_emit_wall(buckets, c, lows, sigma, arc_p, arc_q, zt, nrm, sh,
		key, back, STRIP_RIM_INK if back else STRIP_RIM, false)


# 查某格坐标离最近石阶格的距离(用于崖沿草皮在石阶转角处平滑收窄).
func _stair_taper(pos: Vector2) -> float:
	var cx := roundi(pos.x)
	var cy := roundi(pos.y)
	var best := 10.0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var cc := Vector2i(cx + dx, cy + dy)
			if is_stair(cc):
				# 到石阶格矩形边界的切比雪夫外距
				var ex := maxf(absf(pos.x - float(cc.x)) - 0.5, 0.0)
				var ey := maxf(absf(pos.y - float(cc.y)) - 0.5, 0.0)
				best = minf(best, maxf(ex, ey))
	if best >= 0.38:
		return 1.0
	return smoothstep(0.0, 0.38, best)


# 沿一条崖沿折线发 --
# 崖壁 加 崖脚投影 加 悬挑的草皮(进崖壁条带, 草皮画在崖壁之后),
# 台顶内侧的深色边(进台顶条带, 画在台顶之后).
# 比崖脚还矮的段不发; rim only 只发深色边.
# apron -- 崖沿往台内缩的时候, 崖脚和矮一格的直边之间会露缝, 补一条矮那一层的台面.
# weld0/weld1 -- 折线首/尾顶点的草皮与深色边偏移覆盖值([lip, rim]), 供切角弧线与边折线端点对齐.
func _emit_wall(buckets: Dictionary, owner: Vector2i, lows: Array[Vector2i], sigma_low: float,
		p: PackedVector2Array, q: PackedVector2Array, zt: PackedFloat32Array,
		nrm: PackedVector2Array, sh: PackedFloat32Array,
		top_key: int, rim_only: bool, rim_mode: float, apron: bool,
		weld0: Array = [], weld1: Array = []) -> void:
	# 采样点数量.
	var n := p.size()
	if n < 2:
		return
	# 各采样点的崖脚高度.
	var zb := PackedFloat32Array()
	# 崖脚是否在水里.
	var water := false
	# 最低崖脚高度.
	var zb_min := 0.0
	# 是否找到有效高差段.
	var has := false
	# 逐个采样点计算.
	for i in n:
		# 当前采样点的崖脚高度.
		var b := surface_height(lows[i], p[i])
		zb.append(b)
		water = water or _is_water(lows[i])
		if zt[i] - b > 0.0:
			zb_min = b if not has else minf(zb_min, b)
			has = true
	if not has:
		return
	# 所属格是否是石阶.
	var stair := is_stair(owner)
	# 草皮厚度 -- 坡道侧壁厚一些; 石阶不挂草皮. 厚度写进顶点色的 alpha( 乘 64)带给着色器
	var base_lip := lip_px
	if not stair and is_ramp(owner):
		base_lip = maxf(lip_px, ramp_lip_px)
	# 崖壁条带.
	var wall_bucket: _Bucket = null
	# 崖壁条带基准纵坐标.
	var wall_band := 0.0
	if not rim_only:
		# 条带键 -- 取崖脚最低处, 保证崖脚前面那一格上的物件一定排在本面之后
		var wall_key := _key(half_h * sigma_low + zb_min * 0.5 + half_h - 0.75)
		wall_bucket = _bucket(buckets, wall_key)
		wall_band = float(wall_key) * 0.25
	# 台顶条带.
	var top_bucket: _Bucket = null
	# 台顶条带基准纵坐标.
	var top_band := 0.0
	if not stair:
		top_bucket = _bucket(buckets, top_key)
		top_band = float(top_key) * 0.25
	# 崖脚下是否是水的数值.
	var wcol := 1.0 if water else 0.0
	# 顶点色的 g 等于 (t 加 1) / 2 -- 崖沿 1, 崖脚 0.5, 投影带底 0
	var c_top := Color(0.5, 1.0, wcol, base_lip / 64.0)
	# 崖脚顶点颜色.
	var c_foot := Color(0.5, 0.5, wcol, base_lip / 64.0)
	# 投影底顶点颜色.
	var c_deep := Color(0.5, 0.0, wcol, base_lip / 64.0)
	# 草皮起点顶点颜色.
	var lip_col0 := Color(0.25, 0.0, STRIP_LIP, base_lip / 64.0)
	# 草皮终点顶点颜色.
	var lip_col1 := Color(0.25, 1.0, STRIP_LIP, base_lip / 64.0)

	# 预计算整条折线每段的屏幕端点、朝向和正面标记, 以便共享顶点等厚斜接草皮(杜绝拐角尖刺/缺口)
	var seg_valid := PackedByteArray()
	var seg_front := PackedByteArray()
	var seg_a := PackedFloat32Array()
	var seg_b := PackedFloat32Array()
	var seg_n_scr := PackedVector2Array()
	var seg_e0 := PackedVector2Array()
	var seg_e1 := PackedVector2Array()
	seg_valid.resize(n - 1)
	seg_front.resize(n - 1)
	seg_a.resize(n - 1)
	seg_b.resize(n - 1)
	seg_n_scr.resize(n - 1)
	seg_e0.resize(n - 1)
	seg_e1.resize(n - 1)
	for i in n - 1:
		var h0 := zt[i] - zb[i]
		var h1 := zt[i + 1] - zb[i + 1]
		if h0 <= 0.0 and h1 <= 0.0:
			seg_valid[i] = 0
			continue
		seg_valid[i] = 1
		var a0 := 0.0 if h0 > 0.0 else h0 / (h0 - h1)
		var a1 := 1.0 if h1 > 0.0 else h0 / (h0 - h1)
		seg_a[i] = a0
		seg_b[i] = a1
		var p0 := p[i].lerp(p[i + 1], a0)
		var p1 := p[i].lerp(p[i + 1], a1)
		var t0 := lerpf(zt[i], zt[i + 1], a0)
		var t1 := lerpf(zt[i], zt[i + 1], a1)
		var e0 := _screen(p0.x, p0.y, t0)
		var e1 := _screen(p1.x, p1.y, t1)
		seg_e0[i] = e0
		seg_e1[i] = e1
		var out := (nrm[i] + nrm[i + 1]).normalized()
		seg_front[i] = 1 if (not rim_only and out.x + out.y > 0.02) else 0
		# 屏幕空间垂直于当前段的单位外法线 -- 长度恒为 1, 绝不会像格空间除法那样在陡侧壁暴涨成尖刺
		var es := e1 - e0
		var es_len := es.length()
		var perp := Vector2(0.0, 1.0)
		if es_len > 0.5:
			perp = Vector2(-es.y / es_len, es.x / es_len)
			var out_scr := Vector2((out.x - out.y) * half_w, (out.x + out.y) * half_h)
			if perp.dot(out_scr) < 0.0:
				perp = -perp
		if seg_front[i] == 1 and perp.y < 0.15:
			perp = Vector2(perp.x, 0.15).normalized()
		seg_n_scr[i] = perp

	# 整条折线每个顶点的共享草皮偏移(斜接并限幅) + 深色边共享偏移(逐顶点斜接, 相邻段共用同一内角点, 杜绝竖缝) + 贴近石阶处的平滑收窄系数
	var v_lip_off := PackedVector2Array()
	var v_rim_off := PackedVector2Array()
	var v_taper := PackedFloat32Array()
	v_lip_off.resize(n)
	v_rim_off.resize(n)
	v_taper.resize(n)
	for i in n:
		v_taper[i] = 1.0 if stair else _stair_taper(q[i])
		# 草皮偏移
		if stair or base_lip <= 0.5:
			v_lip_off[i] = Vector2.ZERO
		else:
			var has_prev := i > 0 and seg_valid[i - 1] == 1 and seg_front[i - 1] == 1
			var has_next := i < n - 1 and seg_valid[i] == 1 and seg_front[i] == 1
			var off := Vector2.ZERO
			if has_prev and has_next:
				var n_avg := (seg_n_scr[i - 1] + seg_n_scr[i]).normalized()
				if n_avg.length_squared() < 0.01:
					n_avg = seg_n_scr[i]
				var denom := maxf(n_avg.dot(seg_n_scr[i]), 0.78)
				off = n_avg * minf(base_lip / denom, base_lip * 1.25)
			elif has_prev:
				off = seg_n_scr[i - 1] * base_lip
			elif has_next:
				off = seg_n_scr[i] * base_lip
			v_lip_off[i] = off * v_taper[i]
		# 深色边偏移(正/背面共用同一套逐顶点斜接, 方向: 正面朝台内, 背面朝台外)
		var rim_base := rim_px * (0.45 + 0.55 * v_taper[i])
		if stair or rim_base <= 0.01:
			v_rim_off[i] = Vector2.ZERO
		else:
			var rim_prev := i > 0 and seg_valid[i - 1] == 1
			var rim_next := i < n - 1 and seg_valid[i] == 1
			var d_prev := (seg_n_scr[i - 1] if seg_front[i - 1] == 0 else -seg_n_scr[i - 1]) if rim_prev else Vector2.ZERO
			var d_next := (seg_n_scr[i] if seg_front[i] == 0 else -seg_n_scr[i]) if rim_next else Vector2.ZERO
			var roff := Vector2.ZERO
			if rim_prev and rim_next:
				var r_avg := (d_prev + d_next).normalized()
				if r_avg.length_squared() < 0.01:
					r_avg = d_next
				var r_denom := maxf(r_avg.dot(d_next), 0.78)
				roff = r_avg * minf(rim_base / r_denom, rim_px * 1.25)
			elif rim_prev:
				roff = d_prev * rim_base
			elif rim_next:
				roff = d_next * rim_base
			v_rim_off[i] = roff

	# 两端焊接: 覆盖首/尾顶点的草皮与深色边偏移, 和相邻折线的端点取同一向量, 跨折线不留缝
	if weld0.size() >= 2:
		v_lip_off[0] = weld0[0]
		v_rim_off[0] = weld0[1]
	if weld1.size() >= 2:
		v_lip_off[n - 1] = weld1[0]
		v_rim_off[n - 1] = weld1[1]

	# 逐段处理折线.
	for i in n - 1:
		if seg_valid[i] == 0:
			continue
		var a0 := seg_a[i]
		var a1 := seg_b[i]
		var p0 := p[i].lerp(p[i + 1], a0)
		var p1 := p[i].lerp(p[i + 1], a1)
		var q0 := q[i].lerp(q[i + 1], a0)
		var q1 := q[i].lerp(q[i + 1], a1)
		var t0 := lerpf(zt[i], zt[i + 1], a0)
		var t1 := lerpf(zt[i], zt[i + 1], a1)
		var b0 := lerpf(zb[i], zb[i + 1], a0)
		var b1 := lerpf(zb[i], zb[i + 1], a1)
		var out := (nrm[i] + nrm[i + 1]).normalized()
		var e0 := seg_e0[i]
		var e1 := seg_e1[i]
		var seg_back := seg_front[i] == 0
		if not stair:
			# 台顶内侧的深色边(逐顶点共享斜接偏移, 并在石阶转角平滑收窄)
			var rim0 := v_rim_off[i] * (1.0 - a0)
			var rim1 := v_rim_off[i + 1] * a1
			var g0 := e0 + rim0
			var g1 := e1 + rim1
			# 外行 UV 跟着屏幕偏移走(换回格坐标): 正面沿偏移进台内, 背面反向进台内, 纹理自然延续且不串到水色
			var rim_flip := -1.0 if seg_back else 1.0
			var rim_q0 := q0 + _scr_to_grid(rim0 * rim_flip)
			var rim_q1 := q1 + _scr_to_grid(rim1 * rim_flip)
			# 深色边使用的模式.
			var mode: float = rim_mode if not seg_back else STRIP_RIM_INK
			_poly_ex(top_bucket, top_band, PackedVector2Array([e0, e1, g1, g0]),
				PackedVector2Array([q0, q1, rim_q1, rim_q0]),
				PackedColorArray([Color(0.25, 0.0, mode, 1.0), Color(0.25, 0.0, mode, 1.0),
					Color(0.25, 1.0, mode, 1.0), Color(0.25, 1.0, mode, 1.0)]))
		if seg_back:
			continue
		# 崖壁
		var uv0 := Vector2(lerpf(sh[i], sh[i + 1], a0), maxf(t0 - b0, 0.0) / 2048.0)
		# 终点贴图坐标.
		var uv1 := Vector2(lerpf(sh[i], sh[i + 1], a1), maxf(t1 - b1, 0.0) / 2048.0)
		# 崖壁起点屏幕位置.
		var w0 := _screen(p0.x, p0.y, t0)
		# 崖壁终点屏幕位置.
		var w1 := _screen(p1.x, p1.y, t1)
		# 崖脚起点屏幕位置.
		var f0 := _screen(p0.x, p0.y, b0)
		# 崖脚终点屏幕位置.
		var f1 := _screen(p1.x, p1.y, b1)
		_poly_ex(wall_bucket, wall_band, PackedVector2Array([w0, w1, f1, f0]),
			PackedVector2Array([uv0, uv1, uv1, uv0]),
			PackedColorArray([c_top, c_top, c_foot, c_foot]))
		# 崖脚投影
		_poly_ex(wall_bucket, wall_band,
			PackedVector2Array([f0, f1, f1 + Vector2(0.0, skirt_px), f0 + Vector2(0.0, skirt_px)]),
			PackedVector2Array([uv0, uv1, uv1, uv0]),
			PackedColorArray([c_foot, c_foot, c_deep, c_deep]))
		# 悬挑在崖壁上方的草皮 -- 共享顶点偏移, 整条崖壁/拐角连成无刺丝带
		if not stair and base_lip > 0.5:
			var off0 := v_lip_off[i] * (1.0 - a0)
			var off1 := v_lip_off[i + 1] * a1
			if off0.length() > 0.5 or off1.length() > 0.5:
				var lip_pts := PackedVector2Array([e0, e1, e1 + off1, e0 + off0])
				# 外行 UV 跟着草皮偏移走(换回格坐标), 草皮纹理自然延续
				var lip_uvs := PackedVector2Array([q0, q1, q1 + _scr_to_grid(off1), q0 + _scr_to_grid(off0)])
				_lip_queue.append([wall_bucket, wall_band, lip_pts, lip_uvs,
					PackedColorArray([lip_col0, lip_col0, lip_col1, lip_col1])])
		# 崖脚补片
		if apron:
			# 起点相对格坐标的内缩量.
			var in0 := (p0 - q0).dot(out)
			# 终点相对格坐标的内缩量.
			var in1 := (p1 - q1).dot(out)
			if (in0 < -0.005 or in1 < -0.005) and (b0 > 0.5 or b1 > 0.5):
				# 起点处的补片高度.
				var sq0 := surface_height(lows[i], q0)
				# 终点处的补片高度.
				var sq1 := surface_height(lows[i + 1], q1)
				_emit_flat(buckets, _fill_key(sigma_low, minf(b0, b1)),
					PackedVector2Array([q0, q1, p1, p0]), PackedVector2Array([q0, q1, q1, q0]),
					PackedFloat32Array([sq0, sq1, b1, b0]))


# 一格的台顶 加 朝镜头的两个崖壁面 加 背面的轮廓 加 切圆的角.
func _emit_cell(c: Vector2i, buckets: Dictionary) -> void:
	# 当前格层级.
	var lv := get_level(c)
	if lv <= 0:
		return
	# 当前格完整坡道码与方向码.
	var raw_rp := get_ramp(c)
	var rp := raw_rp & 7
	# 当前格的斜向排序坐标.
	var sigma := float(c.x + c.y)
	# 坡道/多段山坡按本格最低高程归入条带(多段坡按格序号 k/n 递增), 既在相邻矮台崖壁之后, 又在站立物件之前
	var level_key := float(lv)
	if rp != 0:
		var steps := float(((raw_rp >> 6) & 3) + 1)
		var step_idx := 0.0 if (raw_rp & RAMP_STAIR) != 0 else float((raw_rp >> 4) & 3)
		level_key = float(lv - 1) + step_idx / steps
	# 当前格的台顶条带键.
	var top_key := _key(half_h * sigma + level_key * rise * 0.5 + half_h - 0.5)
	_emit_top(c, buckets, top_key)
	_emit_front_wall(c, 1, buckets, top_key)
	_emit_front_wall(c, 2, buckets, top_key)
	_emit_back_rim(c, 0, buckets, top_key)
	_emit_back_rim(c, 3, buckets, top_key)
	# 四个角逐个补切角.
	for k in 4:
		_emit_corner(c, k, buckets, top_key)
