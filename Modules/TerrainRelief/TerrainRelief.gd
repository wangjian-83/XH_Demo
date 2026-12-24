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
## 画石阶时这一格不整个铺成斜面 , 中间是一条窄梯道(stair width), 两边是肩台 --
##   旁边那格和台顶一样高 , 肩台就是高台 , 梯道嵌在崖壁的缺口里 ;
##   旁边那格矮 , 肩台落回梯道脚那一层 , 梯道像贴着崖脚砌出来的露天台阶 .
##   肩台画的是平地 , 只有梯道画台阶纹 ; 梯道两边顺着崖沿的画法挂草皮 , 勾深色边 .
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

# 地形起伏模块的着色器与共享核心层(数学 / 样式 / 纯数据层, 避免与生成器重复实现).
const SHADER: Shader = preload("res://Modules/TerrainRelief/TerrainRelief.gdshader")
const MATH := preload("res://Modules/TerrainRelief/core/ReliefMath.gd")
const STYLE_CLS := preload("res://Modules/TerrainRelief/core/ReliefStyle.gd")
const DATA_CLS := preload("res://Modules/TerrainRelief/core/ReliefData.gd")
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
# 格数据第 16 位 -- 这一格的崖沿画成土坡(台面弧形顺到地面), 不画直上直下的崖壁、草皮和墨线.
const SOFT_FLAG := 1 << 16

# 顶点色不用来上色, 只用几个固定值告诉着色器这是哪种面(见 TerrainRelief.gdshader 开头) --
# r 等于 0 台顶 / 坡面 / 石阶面
# r 等于 0.125 土坡带, g 等于 坡度(0 平 ... 1 最陡), b 等于 受光系数的一半, a 等于 0 坡肩 ... 1 坡脚
# r 等于 0.25 崖沿窄带, b 等于 带的种类(下面三个), g 等于 0 贴着崖沿 ... 1 带的另一头
# r 等于 0.5 崖壁 / 崖脚投影带, g 等于 (t 加 1) / 2, b 等于 崖脚下是不是水
const COL_TOP := Color(0.0, 0.5, 0.0, 1.0)
# 土坡带顶点色的 r 分量.
const COL_BANK := 0.125
# 有机手绘崖沿(悬挑波浪草皮 + 水墨线 + 投影 / 背面轮廓边)顶点色的 r 分量.
const COL_ORGANIC_RIM := 0.75
# 有机轮廓提取的亚格细分倍率(2 表示每格 2x2 亚格, 兼顾丝滑曲线与重建速度).
const ORGANIC_SUB := 2
# 石阶格里的梯道条带 -- 着色器只在这种面上画台阶纹(顶点色 b 等于 1).
const COL_STAIR := Color(0.0, 0.5, 1.0, 1.0)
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
# 石阶格四条边的分工 , 按坡道方向码取 -- [背着镜头那侧的肩台, 朝着镜头那侧的肩台, 低边, 高边] 各是第几条边
const STAIR_SIDES: Array = [
	[], [0, 2, 1, 3], [], [3, 1, 2, 0], [],
]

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
## 崖脚自然过渡投影带的高度(像素)
var skirt_px := 28.0
## 启用有机手绘连续轮廓模式 -- 把台地提取为平滑弯曲的自然轮廓(无格子锯齿), 配手绘波浪草沿、崖脚过渡与自然缓坡口.
var organic_contours := true
## 有机轮廓边缘的噪声自然扰动幅度(标量场单位).
var organic_warp := 0.42
## 有机轮廓标量场的平滑次数(越大转角越柔顺, 2 次即可消除所有网格直角与斜边锯齿).
var organic_blur_passes := 2
## 有机模式正面悬挑草皮带的向下跨度(像素, 含大幅悬挑波浪草丛与下方投影).
var organic_lip_px := 40.0
## 有机模式背面手绘轮廓边的向外跨度(像素).
var organic_back_px := 10.0
## 有机崖壁向崖脚外张的立体岩坡幅度(格) -- 崖脚比崖顶更宽并带岩墩起伏, 彻底告别"直上直下"纸片墙.
var wall_batter := 0.38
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
## 石阶梯道占一格的多宽(0.2 ... 0.9), 两边留给肩台. 梯道边缘按噪声微微摆动.
var stair_width := 0.5
## 崖沿墨线的粗细(像素)
var outline_px := 2.6
## 台顶内侧深色边的宽度(像素)
var rim_px := 9.0
## 土坡带 -- 崖沿画成土坡的格子(set soft / grow plateau), 台面从崖沿往里这么多格处开始往下弯(坡肩),
## 顺着 S 形弧线落到崖沿往外 bank out 格的地面(坡脚). 每升一层坡脚再往外伸 0.22 格.
var bank_in := 0.30
## 坡脚伸出崖沿的距离(格).
var bank_out := 0.70
## 土坡带从坡肩到坡脚分几段(越多弧线越圆).
var bank_rows := 8
## 查某个格子的地形 id(和 IsoGround 的 type map 一样, 3 等于 水). 崖脚在水里时画浪花和深色倒影.
var terrain_at := Callable()
## 崖壁贴图; 留空则自动加载 textures/cliff wall.png
var wall_texture: Texture2D
## 上一次 grow plateau 实际用的种子(传负数时每次随机, 想复现就把它再传回去).
var plateau_seed := -1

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
# 核心纯数据实例(保存格数据/缓坡口/样式/局部包围盒标量场, 与 PlateauGenerator 共享同一真源).
var relief_data: TerrainReliefData = DATA_CLS.new()
# 当前应用的视觉样式配置.
var style: TerrainReliefStyle = STYLE_CLS.preset("moss_stone")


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
	style.rise = rise
	relief_data.style = style
	relief_data.organic_contours = organic_contours
	relief_data.setup(map_size, tile, rise)
	_cells = relief_data.cells
	_ensure_resources()
	_apply_uniforms()
	rebuild()


## 直接载入由 TerrainPlateauGenerator 生成(或存档反序列化)的纯数据对象并重建网格.
func load_data(src: TerrainReliefData) -> void:
	if src == null:
		return
	relief_data = src
	map_size = src.map_size
	tile = src.tile
	half_w = src.half_w
	half_h = src.half_h
	origin = src.origin
	organic_contours = src.organic_contours
	plateau_seed = src.seed_value
	_cells = src.cells
	apply_style(src.style, false)
	_ensure_resources()
	_apply_uniforms()
	rebuild()


## 应用一套视觉样式(支持传预设名 String 如 "moss_stone"/"canyon_ochre"/"highland_jade"/"volcanic_basalt" 或 TerrainReliefStyle).
func apply_style(style_or_id: Variant, do_rebuild := true) -> void:
	var next_style: TerrainReliefStyle
	if style_or_id is TerrainReliefStyle:
		next_style = style_or_id.duplicate_style()
	else:
		next_style = STYLE_CLS.preset(String(style_or_id))
	style = next_style
	relief_data.style = style
	rise = style.rise
	wall_batter = style.wall_batter
	skirt_px = style.skirt_px
	organic_warp = style.organic_warp
	organic_blur_passes = style.organic_blur_passes
	organic_lip_px = style.organic_lip_px
	organic_back_px = style.organic_back_px
	_ensure_resources()
	if style.wall_texture_path != "":
		var tex := load_texture(style.wall_texture_path)
		if tex != null:
			set_wall_texture(tex)
	_apply_uniforms()
	if do_rebuild and map_size.x > 0 and map_size.y > 0:
		rebuild()


## 语义分区查询(委托给共享核心 ReliefData): 返回台顶平地/缓坡通道/崖壁禁区/崖脚安全点缀区.
func classify_zones(is_blocked := Callable()) -> Dictionary:
	_sync_to_data()
	return relief_data.classify_zones(is_blocked)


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
	relief_material.set_shader_parameter("skirtStrength", style.skirt_strength)
	relief_material.set_shader_parameter("lipPx", lip_px)
	relief_material.set_shader_parameter("outlinePx", outline_px)
	relief_material.set_shader_parameter("rimPx", rim_px)
	relief_material.set_shader_parameter("wallTint", Vector3(style.wall_tint.r, style.wall_tint.g, style.wall_tint.b))
	relief_material.set_shader_parameter("inkColor", Vector3(style.ink_color.r, style.ink_color.g, style.ink_color.b))


# 把节点上可能直接被外部改过的配置同步进共享数据层 relief_data.
func _sync_to_data() -> void:
	relief_data.map_size = map_size
	relief_data.tile = tile
	relief_data.half_w = half_w
	relief_data.half_h = half_h
	relief_data.origin = origin
	relief_data.organic_contours = organic_contours
	relief_data.seed_value = plateau_seed if plateau_seed >= 0 else 0
	relief_data.cells = _cells
	style.rise = rise
	style.wall_batter = wall_batter
	style.skirt_px = skirt_px
	style.organic_warp = organic_warp
	style.organic_blur_passes = organic_blur_passes
	style.organic_lip_px = organic_lip_px
	style.organic_back_px = organic_back_px
	relief_data.style = style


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


## 这一格的崖沿是不是画成土坡 -- 台面弧形顺到地面, 没有草皮和墨线. set level 会把它清掉.
func is_soft(cell: Vector2i) -> bool:
	if not in_bounds(cell):
		return false
	return (_cells[cell.y * map_size.x + cell.x] & SOFT_FLAG) != 0


## 把一格的崖沿设成 / 取消土坡. 只对这一格高出去的那几条边起作用, 坡道旁边照旧画直墙. 改完要调 rebuild().
func set_soft(cell: Vector2i, on: bool) -> void:
	if not in_bounds(cell):
		return
	# 这一格在数据里的下标.
	var i := cell.y * map_size.x + cell.x
	_cells[i] = (_cells[i] | SOFT_FLAG) if on else (_cells[i] & ~SOFT_FLAG)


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


#
# 程序生成
#

## 在平地上垫高一层不规则台地 , 轮廓按种子随机生成 -- 两三个大瓣 , 中等起伏 , 再啃出几道窄湾 , 伸出几根窄条 ,
## 像风蚀出来的台地 ; 周围另外撒几块小台地 .
## radius 是平均半径(格 , 按屏幕上横竖等宽算 , 3 到 8 格像样) ; level 是台顶抬到第几层 ;
## layers 是一共叠几层台(最底下那层矮几级就往上叠几级 , 一层层往里缩 , 每层轮廓另算 , 最多叠到 level 层) ;
## seed 小于 0 时每次随机 , 用过的种子记在 plateau seed 里 .
## 每一层只落在正好矮一层的平地上 , 别的高度的格子和坡道格都不碰 . 返回这次抬起来的格子(含小台地) . 改完要调 rebuild .
## soft 为真(默认)时这些格子的崖沿画成土坡 -- 台面弧形顺到地面 ; 为假就是原来的直崖壁 .
func grow_plateau(centre: Vector2i, radius: float, level := 1, seed_v := -1, satellites := 2, layers := 1,
		soft := true) -> Array[Vector2i]:
	# 抬起来的格子.
	var out: Array[Vector2i] = []
	if not in_bounds(centre) or radius < 0.6:
		return out
	# 本次的随机数发生器.
	var rng := RandomNumberGenerator.new()
	# 实际用的种子.
	plateau_seed = seed_v
	if seed_v < 0:
		rng.randomize()
		plateau_seed = int(rng.seed)
	else:
		rng.seed = seed_v
	# 最底下那层的层级.
	var base := maxi(level, 1) - clampi(layers, 1, maxi(level, 1)) + 1
	# 当前这一层的中心(连续格坐标)和平均半径.
	var mid := Vector2(centre)
	var rad := radius
	for k in maxi(level, 1) - base + 1:
		# 这一层抬到第几层.
		var lv := base + k
		# 这一层轮廓的波瓣和窄湾 , 窄条.
		var lobes: Array = []
		var cuts: Array = []
		_blob_shape(rng, lobes, cuts)
		# 这一层新抬起来的格子.
		var grown := _fill_blob(mid, rad, lv, plateau_seed, lobes, cuts)
		_trim_blob(grown, lv, soft)
		for c in grown:
			set_soft(c, soft)
		out.append_array(grown)
		if k == 0:
			# 周围的小台地.
			for i in maxi(satellites, 0):
				_grow_satellite(mid, rad, base, plateau_seed, rng, grown, out, soft)
		if k == level - base or rad < 1.4:
			break
		# 上面一层的中心挪一挪 , 范围缩一圈.
		var shift := rad * 0.18
		mid += Vector2(rng.randf_range(-shift, shift), rng.randf_range(-shift, shift))
		rad *= rng.randf_range(0.55, 0.72)
	return out


# 随机抽一套轮廓参数 -- lobes 是 [角频率, 振幅比例, 相位] , cuts 是 [角度, 半宽(弧度), 深度比例](负的往里啃 , 正的往外伸).
static func _blob_shape(rng: RandomNumberGenerator, lobes: Array, cuts: Array) -> void:
	# 从大瓣到细纹 , 角频率和基准振幅.
	for spec in [[2, 0.26], [3, 0.20], [5, 0.11], [7, 0.07], [11, 0.04]]:
		lobes.append([spec[0], spec[1] * rng.randf_range(0.5, 1.0), rng.randf_range(0.0, TAU)])
	# 两到四道窄湾.
	for i in rng.randi_range(2, 4):
		cuts.append([rng.randf_range(0.0, TAU), rng.randf_range(0.12, 0.24), -rng.randf_range(0.16, 0.36)])
	# 一到三根窄条.
	for i in rng.randi_range(1, 3):
		cuts.append([rng.randf_range(0.0, TAU), rng.randf_range(0.10, 0.17), rng.randf_range(0.22, 0.42)])


# 台地轮廓在 theta 方向上伸到多远 -- 大瓣是正弦叠加 , 窄湾和窄条是几个高斯鼓包.
static func _blob_radius(theta: float, radius: float, lobes: Array, cuts: Array) -> float:
	# 振幅比例的累加.
	var k := 1.0
	for l in lobes:
		k += l[1] * sin(theta * float(l[0]) + l[2])
	for c in cuts:
		# 这个鼓包离 theta 多远(取最短的角差).
		var d := absf(wrapf(theta - c[0], -PI, PI))
		k += c[2] * exp(-d * d / (c[1] * c[1]))
	return radius * maxf(k, 0.35)


# 把一块台地落在正好矮一层的平地上 -- 换到屏幕上横竖等宽的坐标里量半径 , 轮廓按 _blob radius ,
# 每格再加一点随机的出入让边缘发毛 . 返回新抬起来的格子.
func _fill_blob(mid: Vector2, radius: float, level: int, seed_v: int, lobes: Array, cuts: Array) -> Array[Vector2i]:
	# 新抬起来的格子.
	var out: Array[Vector2i] = []
	# 搜索范围 -- 最粗的鼓包也够得着.
	var reach := ceili(radius * 2.6) + 2
	# 每格的随机出入(格).
	var grain := clampf(radius * 0.035, 0.04, 0.14)
	for y in range(floori(mid.y) - reach, floori(mid.y) + reach + 1):
		for x in range(floori(mid.x) - reach, floori(mid.x) + reach + 1):
			# 当前格.
			var c := Vector2i(x, y)
			if not in_bounds(c) or is_ramp(c) or get_level(c) != level - 1:
				continue
			# 换到屏幕上横竖等宽的坐标.
			var dx := float(x) - mid.x
			var dy := float(y) - mid.y
			var sx := dx - dy
			var sy := (dx + dy) * 0.5
			# 离中心的距离.
			var r := sqrt(sx * sx + sy * sy)
			if r > radius * 2.4:
				continue
			# 这个方向上轮廓的位置.
			var limit := _blob_radius(atan2(sy, sx), radius, lobes, cuts)
			limit += (_hash01(float(x) * 1.7 + float(seed_v % 97) * 0.37, float(y) * 2.3) * 2.0 - 1.0) * grain
			if r <= limit:
				set_level(c, level)
				out.append(c)
	return out


# 收拾一块刚抬起来的台地 -- 孤零零的单格抹平(方方正正的单块最假) , 四周都被围住的单格凹坑补上.
func _trim_blob(grown: Array[Vector2i], level: int, soft := true) -> void:
	# 这块台地的格子集合.
	var body := {}
	for c in grown:
		body[c] = true
	# 要抹平的孤格.
	var lone: Array[Vector2i] = []
	for c in grown:
		# 四邻里有几格属于这块台地.
		var n := 0
		for d in 4:
			if body.has(c + HIGH_SIDE[d + 1]):
				n += 1
		if n == 0:
			lone.append(c)
	for c in lone:
		set_level(c, level - 1)
		body.erase(c)
		grown.erase(c)
	# 四邻都在台地里的空格.
	var pits: Array[Vector2i] = []
	for c in grown:
		for d in 4:
			# 这一侧的邻格.
			var q: Vector2i = c + HIGH_SIDE[d + 1]
			if pits.has(q) or get_level(q) != level - 1 or is_ramp(q):
				continue
			# 围着它的四格里属于台地的数量.
			var n := 0
			for e in 4:
				if body.has(q + HIGH_SIDE[e + 1]):
					n += 1
			if n == 4:
				pits.append(q)
	for q in pits:
		set_level(q, level)
		set_soft(q, soft)
		body[q] = true
		grown.append(q)


# 在大台地旁边撒一块小台地 , 贴得太近的格子不要 , 免得粘成一块.
func _grow_satellite(mid: Vector2, radius: float, level: int, seed_v: int, rng: RandomNumberGenerator,
		main_cells: Array[Vector2i], out: Array[Vector2i], soft := true) -> void:
	# 大台地的格子集合.
	var body := {}
	for c in main_cells:
		body[c] = true
	# 小台地自己的轮廓.
	var lobes: Array = []
	var cuts: Array = []
	_blob_shape(rng, lobes, cuts)
	# 小台地的中心 -- 在屏幕上横竖等宽的坐标里隔着一圈取个方向和距离 , 再换回格坐标.
	var ang := rng.randf_range(0.0, TAU)
	var dist := radius * rng.randf_range(1.25, 1.6)
	var sx := cos(ang) * dist
	var sy := sin(ang) * dist
	var pos := mid + Vector2(sx * 0.5 + sy, sy - sx * 0.5)
	# 小台地的平均半径.
	var rad := maxf(radius * rng.randf_range(0.14, 0.26), 0.8)
	# 候选格子.
	var grown := _fill_blob(pos, rad, level, seed_v + 31, lobes, cuts)
	# 和大台地挨着的格子(去重).
	var near := {}
	for c in grown:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if body.has(c + Vector2i(dx, dy)):
					near[c] = true
	# 粘得太近 , 剩不下两格就整块不要.
	var keep := grown.size() - near.size()
	# 留下来的格子.
	var kept: Array[Vector2i] = []
	for c in grown:
		if keep >= 2 and not near.has(c):
			kept.append(c)
		else:
			set_level(c, level - 1)
	if kept.is_empty():
		return
	_trim_blob(kept, level, soft)
	for c in kept:
		set_soft(c, soft)
	out.append_array(kept)


# 清空整张地图并重建.
func clear() -> void:
	_cells.fill(0)
	relief_data.clear()
	_cells = relief_data.cells
	rebuild()


## 在平地与高地之间开一道自然过渡的缓坡口 -- 两侧崖壁会从完整崖高平滑收矮到 0 融入平地, 中间是可平滑走上去的缓坡.
## low pt 是坡脚中心(连续格坐标), high pt 是坡顶中心, width 是可走坡道宽度(格), taper 是两侧崖壁渐隐收矮的过渡宽(格).
## 改完要调 rebuild().
func add_pass(low_pt: Vector2, high_pt: Vector2, width := 2.6, taper := 1.8, level := 1) -> void:
	relief_data.add_pass(low_pt, high_pt, width, taper, level)


## 清空所有自然缓坡过渡口. 改完要调 rebuild().
func clear_passes() -> void:
	relief_data.clear_passes()


## 当前所有自然缓坡过渡口(只读副本).
func passes() -> Array[Dictionary]:
	return relief_data.passes.duplicate(true)


## 全图最高层数(0 等于 整张图都是平地).
func max_level() -> int:
	# 当前最高层级.
	var top := 0
	# 逐个统计层级.
	for value in _cells:
		top = maxi(top, value & 255)
	return top


# 导出为可存档字典(委托给共享 ReliefData, 支持稀疏序列化与样式/缓坡口保存).
func to_dict() -> Dictionary:
	_sync_to_data()
	return relief_data.to_dict()


# 从字典恢复地图数据(委托给共享 ReliefData).
func from_dict(d: Dictionary) -> void:
	var loaded := DATA_CLS.new()
	loaded.from_dict(d)
	load_data(loaded)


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


# 石阶的横向(垂直于爬升方向, 指向镜头那一侧) -- 格单位. 石阶只有 LOW X / LOW Y 两种朝向.
static func _stair_across(dir: int) -> Vector2:
	return Vector2(0.0, 1.0) if dir == RAMP_LOW_X else Vector2(1.0, 0.0)


# 梯道离格心 u(沿爬升方向, 负 0.5 是低边 ... 0.5 是高边)处的半宽(格), 沿途按噪声微微摆动.
func _stair_half(c: Vector2i, u: float) -> float:
	var base := clampf(stair_width, 0.2, 0.9) * 0.5
	var wob := _noise1(u * 1.7 + _hash01(float(c.x) * 3.1, float(c.y) * 5.7) * 37.0, 4.0, 9.0)
	return clampf(base * (1.0 + 0.16 * wob), 0.06, 0.46)


# 石阶某一侧肩台的高度(像素) -- 取旁边那格在公共边中点处的高度, 夹在梯道脚和台顶之间.
# sgn 等于 负 1 是背着镜头那一侧, 1 是朝着镜头那一侧.
func _shoulder_level(c: Vector2i, sgn: int) -> float:
	var n := Vector2i(Vector2(c) + _stair_across(get_ramp(c) & 7) * float(sgn))
	var mid := (Vector2(c) + Vector2(n)) * 0.5
	var lv := get_level(c)
	return clampf(surface_height(n, mid), float(lv - 1) * rise, float(lv) * rise)


# 画出来时格子 cell 在点 p 处的高度(世界像素) -- 石阶格里梯道是斜面, 两侧肩台是平的; 其它格就是 surface height.
# 只管看起来站在哪儿(画网格, 物件的位置和排序), 能不能走还是按 surface height 算.
func _draw_height(cell: Vector2i, p: Vector2) -> float:
	if not is_stair(cell):
		return surface_height(cell, p)
	# 坡道方向码.
	var dir := get_ramp(cell) & 7
	# 点相对格心的偏移.
	var d := p - Vector2(cell)
	# 横向坐标 -- 正的一侧朝着镜头.
	var v := d.dot(_stair_across(dir))
	if absf(v) <= _stair_half(cell, d.dot(Vector2(HIGH_SIDE[dir]))):
		return surface_height(cell, p)
	return _shoulder_level(cell, 1 if v > 0.0 else -1)


## 连续格坐标 p 处画出来的地表高度(世界像素). 地图之外是 0.
func height_at(p: Vector2) -> float:
	if organic_contours and relief_data.cached_max_level > 0:
		return relief_data.height_at(p)
	# 点所在的格坐标.
	var cell := Vector2i(floori(p.x + 0.5), floori(p.y + 0.5))
	if not in_bounds(cell):
		return 0.0
	return _draw_height(cell, p)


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
	if organic_contours and relief_data.cached_max_level > 0:
		return relief_data.can_step(from_cell, to_cell)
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
	if organic_contours:
		_rebuild_organic(buckets)
	else:
		relief_data.invalidate_fields()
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
# 噪声与曲线(委托给共享数学库 ReliefMath, 杜绝代码冗余)
#
static func _hash01(a: float, b: float) -> float:
	return MATH.hash01(a, b)


static func _noise1(t: float, seed_a: float, seed_b: float) -> float:
	return MATH.noise1(t, seed_a, seed_b)


static func _bezier(a: Vector2, ctrl: Vector2, b: Vector2, t: float) -> Vector2:
	return MATH.bezier(a, ctrl, b, t)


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
#   - 触及石阶: 零位移(石阶格是方正的格子, 梯道两头正好落在直的格边上, 两侧肩台的宽度也不会被挤掉)
#   - 触及山坡: 幅度收到 0.6 倍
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
				var h := _draw_height(cc, pos)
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
			# 触及石阶的角点不位移
			if any_stair:
				_vert_disp[gv] = Vector2.ZERO
				continue
			# 紧贴山坡的角点参与有机位移, 幅度收紧
			var soft := 0.6 if any_slope else 1.0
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
	e.free0 = absf(_draw_height(e.ca, e.p0) - _draw_height(e.cb, e.p0)) > 0.5
	e.free1 = absf(_draw_height(e.ca, e.p1) - _draw_height(e.cb, e.p1)) > 0.5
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
			if zc - _draw_height(c + Vector2i(sx, 0), k_pos) > 0.5 \
					and zc - _draw_height(c + Vector2i(0, sy), k_pos) > 0.5:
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


# 二维值噪声(委托给共享数学库 ReliefMath).
static func _noise2(x: float, y: float, seed_a: float) -> float:
	return MATH.noise2(x, y, seed_a)


# 查一条同向相邻格边是不是同向连续的崖边 -- 用于 C1 连续三次 Hermite 样条切线.
func _neighbor_cliff_pos(horizontal: bool, a: int, b: int, gv_shared: Vector2i, ref_normal: Vector2) -> Variant:
	if a < -1 or b < -1 or a > map_size.x + 1 or b > map_size.y + 1:
		return null
	var ne := _get_edge(horizontal, a, b)
	if not ne.cliff:
		return null
	# 检查两边的崖壁朝向是否一致(避免 90 度折角处样条过冲)
	var p_sh := _vert_to_pos(gv_shared)
	var dh := _draw_height(ne.ca, p_sh) - _draw_height(ne.cb, p_sh)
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
	# 碰到石阶格的边走直线 -- 梯道两头落在直的格边上, 肩台的宽度也不会被鼓包挤掉
	if is_stair(e.ca) or is_stair(e.cb):
		return v0.lerp(v1, s)
	var horizontal := absf(e.p1.x - e.p0.x) > 0.5
	# 当前边的崖壁法线(从高指向低)
	var dh_mid := _draw_height(e.ca, e.p0.lerp(e.p1, 0.5)) - _draw_height(e.cb, e.p0.lerp(e.p1, 0.5))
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
# col 是顶点色, 默认是普通台顶; 石阶格里的梯道传 COL STAIR.
func _emit_flat(buckets: Dictionary, key: int, pts: PackedVector2Array, qs: PackedVector2Array,
		zs: PackedFloat32Array, col := COL_TOP) -> void:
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
	cols.fill(col)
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
		# 当前边的朝外法线.
		var outward := e.normal if c == e.ca else -e.normal
		# 这条边画不画土坡.
		var soft := _soft_side(c, side)
		# 土坡崖沿 -- 台顶往里收到坡肩的起点, 从坡肩往外都交给坡带画(坡带压在台顶边上一点, 不留缝).
		# 两头挨着土坡凹角(内角)的话, 坡肩绕过内角是斜着切过去的, 这一头的收进量在补圆长度内收到 0(收到角点上).
		var ins := (bank_in + 0.03) if soft else 0.0
		var taper0 := _soft_fillet_at(c, SIDE_START[side]) if soft else 0.0
		var taper1 := _soft_fillet_at(c, SIDE_END[side]) if soft else 0.0
		# 逐个参数生成轮廓点.
		for sp in params:
			if skip_first:
				skip_first = false
				continue
			# 转换到边自身走向的参数.
			var s := _trav_to_s(side, sp)
			# 这一点收进去的比例.
			var w := 1.0
			if taper0 > 0.0:
				w = minf(w, clampf(sp / taper0, 0.0, 1.0))
			if taper1 > 0.0:
				w = minf(w, clampf((1.0 - sp) / taper1, 0.0, 1.0))
			pts.append(_edge_point(e, s) - outward * ins * w)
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
			# 弧线下一条边(从终点角出发的那条)画不画土坡.
			var soft_next := _soft_side(c, SIDE_AT_START[k_end])
			# 土坡切角 -- 弧线同样往里收到坡肩: 法线从本边的法线匀速转到下一条边的法线(和坡带用的是同一组),
			# 台顶的边才和坡带的坡肩行对得上. 一头挨着不画土坡的直墙时, 从那一头收到土坡这边为止.
			var bn := PackedVector2Array()
			var amt := PackedFloat32Array()
			if soft or soft_next:
				var e_next := _side_edge(c, SIDE_AT_START[k_end])
				bn = _arc_normals(outward, e_next.normal if c == e_next.ca else -e_next.normal, arc_pts.size())
				for i in arc_pts.size():
					var ta := 1.0 - float(i) / float(maxi(arc_pts.size() - 1, 1))
					amt.append((bank_in + 0.03) * clampf((ta if soft else 0.0) + (1.0 - ta if soft_next else 0.0), 0.0, 1.0))
			# 跳过弧线起点, 避免重复.
			for i in range(1, arc_pts.size()):
				pts.append(arc_pts[i] - bn[i] * amt[i] if bn.size() > 0 else arc_pts[i])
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


# 这一格这一侧的崖沿画不画土坡 -- 本格标了土坡, 对面是矮一格的普通平地(坡道旁边照旧画直墙).
func _soft_side(c: Vector2i, side: int) -> bool:
	if not is_soft(c) or is_ramp(c):
		return false
	var e := _side_edge(c, side)
	if not e.cliff:
		return false
	var low := e.cb if c == e.ca else e.ca
	return not is_ramp(low) and get_level(c) > get_level(low)


# 这一格在这个角上的切圆弧线画不画土坡 -- 本格标了土坡, 角两边的邻格都是矮的普通平地.
func _soft_corner(c: Vector2i, k: int) -> bool:
	if not is_soft(c) or is_ramp(c) or _corner_cut(c, k) <= 0.0:
		return false
	var e_in := _side_edge(c, SIDE_AT_END[k])
	var e_out := _side_edge(c, SIDE_AT_START[k])
	return not is_ramp(e_in.cb if c == e_in.ca else e_in.ca) \
		and not is_ramp(e_out.cb if c == e_out.ca else e_out.ca)


# 本格第 k 个角斜对着的那一格(矮的那格)在这个角上补了一块土坡圆角时, 返回补圆长度, 否则 0.
# 挨着这种内角的土坡崖沿, 台顶在补圆长度内收到角点上(坡肩绕过内角是斜着切过去的).
func _soft_fillet_at(c: Vector2i, k: int) -> float:
	if not is_soft(c) or is_ramp(c):
		return 0.0
	# 斜对着的那一格和它上面相对的角.
	var d := c + Vector2i(1 if CORNER_OFF[k].x > 0.0 else -1, 1 if CORNER_OFF[k].y > 0.0 else -1)
	if not in_bounds(d) or is_ramp(d):
		return 0.0
	# 那一格上正对着本格的角.
	var dk := (k + 2) % 4
	if _fillet_level(d, dk) != get_level(c):
		return 0.0
	# 内角周围另外两块高平台是不是都画土坡.
	var off: Vector2 = CORNER_OFF[dk]
	if not (is_soft(d + Vector2i(1 if off.x > 0.0 else -1, 0)) and is_soft(d + Vector2i(0, 1 if off.y > 0.0 else -1))):
		return 0.0
	return fillet_round


# 土坡带的条带键 -- 排在崖脚那一格台顶之后(坡的下半截在屏幕上会压到矮一格的台面),
# 再按高差分级: 矮的那层坡总排在上面那层坡之后(叠起来的台地, 下层的前坡更靠近镜头).
func _band_key(sigma_low: float, z_foot: float, drop: int) -> int:
	return _key(half_h * sigma_low + z_foot * 0.5 + half_h - 0.5) + 2 - mini(clampi(drop, 1, 6) - 1, 1)


# 一条转角弧线上各点的朝外法线 -- 从 n0 沿最短方向匀速转到 n1, 各 count 个点.
# 弧线两头和相接的直边坡带用同一个法线, 坡带的端点行才会重合(转角处不留楔形缝).
func _arc_normals(n0: Vector2, n1: Vector2, count: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var a0 := n0.angle()
	var diff := wrapf(n1.angle() - a0, -PI, PI)
	for i in count:
		out.append(Vector2.from_angle(a0 + diff * float(i) / float(maxi(count - 1, 1))))
	return out


# 土坡带的受光系数 -- 和山坡同一套光(光从屏幕左上来): 朝 减x 的坡迎光最亮, 朝 减y 的次之,
# 朝 加x 的坡背光最暗, 朝 加y 的坡次之. 中间按法线分量连续过渡, 转角处不会跳变.
func _bank_shade(n: Vector2) -> float:
	return 1.0 - 0.12 * n.x - 0.05 * n.y


# 沿一条崖沿折线发土坡带 -- 台面从崖沿往里 bank in 格处开始往下弯(坡肩), 顺着 S 形弧线落到
# 崖沿往外 bank out 格的地面(坡脚), 不挂草皮也不勾墨线.
# 背对镜头的那一段只画到视线掠过坡面的地方: 再往外坡面被台顶自己挡住, 背面的轮廓就是这道圆肩.
func _emit_soft_band(buckets: Dictionary, key: int, p: PackedVector2Array, q: PackedVector2Array,
		zt: PackedFloat32Array, lows: Array[Vector2i], nrm: PackedVector2Array) -> void:
	# 采样点数量.
	var n := p.size()
	if n < 2 or zt[0] - _draw_height(lows[0], p[0]) <= 0.5:
		return
	# 目标条带.
	var bucket := _bucket(buckets, key)
	# 条带基准纵坐标.
	var band := float(key) * 0.25
	# 每个采样点各行的屏幕位置 / 贴图坐标 / 顶点色 / 弧线进度.
	var row_pos: Array = []
	var row_uv: Array = []
	var row_col: Array = []
	var row_tau: Array = []
	for i in n:
		# 这一点的崖脚高度和高差.
		var zb := _draw_height(lows[i], p[i])
		var h := zt[i] - zb
		# 坡面横向总宽 -- 越高坡脚伸得越远.
		var w := bank_in + bank_out + 0.22 * clampf(h / rise - 1.0, 0.0, 3.0)
		# 视线掠过坡面的位置(0 坡肩 … 1 坡脚): 背对镜头时坡面比视线还陡, 就被台顶挡住了.
		var tau_max := 1.0
		var nd := nrm[i].x + nrm[i].y
		if nd < -0.02:
			var cc := (rise / -nd) * w / (6.0 * h)
			if cc < 0.25:
				tau_max = 0.5 - sqrt(0.25 - cc)
		# 露土的程度 -- 只剩一道圆肩可见的采样点(背对镜头)不露土, 那里只看得到台面弯下去的圆角.
		var fm := clampf((tau_max - 0.22) / 0.40, 0.0, 1.0)
		# 这一点的受光系数.
		var shade := _bank_shade(nrm[i])
		var pos_i := PackedVector2Array()
		var uv_i := PackedVector2Array()
		var col_i := PackedColorArray()
		var tau_i := PackedFloat32Array()
		for k in bank_rows + 1:
			# 这一行在弧线上的位置(0 坡肩 … 1 坡脚); 被台顶挡住的采样点各行只铺到视线掠过坡面的地方
			# (只看 tau max, 相邻两条折线共用的那一列各行才对得齐, 接缝处不留楔形缝).
			var tau := float(k) / float(bank_rows)
			if tau_max < 1.0:
				tau *= tau_max
			# 顺着弧线落到这一行时离崖沿多远(负的朝台里); 坡肩那一行压到台顶收边下面一点, 不留缝.
			var h_off := -(bank_in + 0.06) + (w + 0.06) * tau
			# 落了多深 -- S 形弧线, 坡肩和坡脚两头都是圆的.
			var dep := tau * tau * (3.0 - 2.0 * tau)
			var pp := p[i] + nrm[i] * h_off
			pos_i.append(_screen(pp.x, pp.y, zt[i] - h * dep))
			uv_i.append(q[i] + nrm[i] * h_off)
			col_i.append(Color(COL_BANK, 4.0 * tau * (1.0 - tau) * fm, shade * 0.5, tau))
			tau_i.append(tau)
		row_pos.append(pos_i)
		row_uv.append(uv_i)
		row_col.append(col_i)
		row_tau.append(tau_i)
	# 逐格发四边形, 两头都收到视线边上的是退化面, 不发.
	for i in n - 1:
		for k in bank_rows:
			if is_equal_approx(row_tau[i][k], row_tau[i][k + 1]) \
					and is_equal_approx(row_tau[i + 1][k], row_tau[i + 1][k + 1]):
				continue
			_poly_ex(bucket, band,
				PackedVector2Array([row_pos[i][k], row_pos[i + 1][k], row_pos[i + 1][k + 1], row_pos[i][k + 1]]),
				PackedVector2Array([row_uv[i][k], row_uv[i + 1][k], row_uv[i + 1][k + 1], row_uv[i][k + 1]]),
				PackedColorArray([row_col[i][k], row_col[i + 1][k], row_col[i + 1][k + 1], row_col[i][k + 1]]))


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
		zt.append(_draw_height(c, pt))
	if _soft_side(c, side):
		# 土坡 -- 台面弧形顺到地面的那一圈坡.
		_emit_soft_band(buckets, _band_key(float(low.x + low.y), _draw_height(low, p[0]), get_level(c) - get_level(low)),
			p, packed[1], zt, lows, packed[2])
		return
	_emit_wall(buckets, c, lows, float(low.x + low.y), p, packed[1], zt, packed[2], packed[3],
		top_key, false, STRIP_RIM, true, false)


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
		zt.append(_draw_height(c, pt))
	if _soft_side(c, side):
		# 土坡的背面只画坡肩 -- 台面弯下去直到视线掠过去, 轮廓就是这道圆肩, 没有描边.
		_emit_soft_band(buckets, top_key, p, packed[1], zt, lows, packed[2])
		return
	_emit_wall(buckets, c, lows, float(low.x + low.y), p, packed[1], zt, packed[2], packed[3],
		top_key, true, STRIP_RIM_INK, false, false)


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
	# 草皮厚度 -- 坡道侧壁厚一些.
	var base_lip := lip_px
	if is_ramp(c):
		base_lip = maxf(lip_px, ramp_lip_px)
	# 深色边端部偏移(正面朝台内, 背面朝台外).
	var rim_off := Vector2.ZERO
	if rim_px > 0.01:
		rim_off = (-perp if seg_front else perp) * rim_px
	# 草皮端部偏移.
	var lip_off := perp * base_lip if seg_front and base_lip > 0.5 else Vector2.ZERO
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
	# 这块的崖沿是不是土坡.
	var soft := _soft_corner(c, k)

	if not back and not soft:
		# 把弧线分成前后两半补台面.
		for part in 2:
			# 当前半边对应的较矮格.
			var low := low_a if part == 0 else low_b
			# 补块多边形位置点.
			var fp := PackedVector2Array([k_p])
			# 补块多边形格坐标点.
			var fq := PackedVector2Array([k_pos])
			# 补块多边形高度点.
			var fz := PackedFloat32Array([_draw_height(low, k_pos)])
			# 当前半边的起始采样下标.
			var first := 0 if part == 0 else half
			# 当前半边的结束采样下标.
			var last := half if part == 0 else count - 1
			# 逐个收集弧线上的顶点.
			for i in range(first, last + 1):
				fp.append(pts[i])
				fq.append(qs[i])
				fz.append(_draw_height(low, pts[i]))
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
	if soft:
		# 土坡切角 -- 背面的角只画坡肩(进台顶条带), 前角和左右两个角是坡面朝镜头转过去的部分.
		# 弧线上各点的法线从进入边的法线匀速转到离开边的法线, 两头和两条直边坡带的端点行重合, 接缝处不留缝.
		var bn := _arc_normals(e_in.normal if c == e_in.ca else -e_in.normal,
			e_out.normal if c == e_out.ca else -e_out.normal, count)
		if back:
			_emit_soft_band(buckets, top_key, pts, qs, zt, lows, bn)
		else:
			_emit_soft_band(buckets, _band_key(float(c.x + c.y) + 1.0,
				minf(_draw_height(low_a, pts[0]), _draw_height(low_b, pts[count - 1])),
				get_level(c) - mini(get_level(low_a), get_level(low_b))), pts, qs, zt, lows, bn)
		return
	_emit_wall(buckets, c, lows, sigma_low, pts, qs, zt, nrm, sh,
		top_key, back, STRIP_RIM_INK if back else STRIP_RIM, false, false, weld0, weld1)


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

	# 是否是背面的角.
	var back := k == 3
	# 周围两块高平台是不是都画土坡 -- 是的话补块的弧线也画成土坡.
	var off: Vector2 = CORNER_OFF[k]
	var soft := is_soft(c + Vector2i(1 if off.x > 0.0 else -1, 0)) and is_soft(c + Vector2i(0, 1 if off.y > 0.0 else -1))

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
	# 弧线点数量.
	var count := arc_p.size()
	# 当前格的斜向排序坐标.
	var sigma := float(c.x + c.y)
	# 当前格低处高度.
	var z_low := surface_height(c, k_pos)
	# 补块顶面高度.
	var z_high := lv * rise
	# 排在这一排崖壁之后, 这一格上的物件之前
	var key := _key(half_h * sigma + z_low * 0.5 + half_h - 0.375)
	if soft:
		# 土坡凹角 -- 不补台面. 弧线上各点的法线从 A 边的朝外法线匀速转到 B 边的, 两头和两条直边坡带的端点行重合.
		# 朝着镜头的那几个角(上角、左右角)由坡带整个盖住; 背对镜头的下角坡面藏在自己的圆肩后面, 露出后面的地面,
		# 三块高台的台顶各自收到坡肩、在这个角上收成尖(见 _emit_top), 所以这里什么都不用画.
		if not back:
			# 弧线各点对应的较矮格.
			var lows: Array[Vector2i] = []
			# 弧线各点的高度.
			var zt := PackedFloat32Array()
			for i in count:
				lows.append(c)
				zt.append(z_high)
			_emit_soft_band(buckets, _band_key(sigma, z_low, lv - get_level(c)), arc_p, arc_q, zt, lows,
				_arc_normals(-(e_a.normal if c == e_a.ca else -e_a.normal),
					-(e_b.normal if c == e_b.ca else -e_b.normal), count))
		return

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
	for i in arc_p.size():
		pts.append(arc_p[i])
		qs.append(arc_q[i])
	along = _edge_params(e_b, 1.0 - flen, 0.0)
	# 逆序补上结束边上的沿途顶点.
	for i in range(along.size() - 1, -1, -1):
		if along[i] <= 1.0 - flen + 0.001 or along[i] >= 0.999:
			continue
		pts.append(_edge_point(e_b, _trav_to_s(side_b, along[i])))
		qs.append(e_b.p0.lerp(e_b.p1, _trav_to_s(side_b, along[i])))

	# 补块各顶点高度列表.
	var zs := PackedFloat32Array()
	zs.resize(pts.size())
	zs.fill(z_high)
	_emit_flat(buckets, key, pts, qs, zs)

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
	_emit_wall(buckets, c, lows, sigma, arc_p, arc_q, zt, nrm, sh,
		key, back, STRIP_RIM_INK if back else STRIP_RIM, false, false)


# 沿一条崖沿折线发 --
# 崖壁 加 崖脚投影 加 悬挑的草皮(进崖壁条带, 草皮画在崖壁之后),
# 台顶内侧的深色边(进台顶条带, 画在台顶之后).
# 比崖脚还矮的段不发; rim only 只发深色边.
# apron -- 崖沿往台内缩的时候, 崖脚和矮一格的直边之间会露缝, 补一条矮那一层的台面.
# stone -- 这面墙是石阶的梯道侧壁, 不挂草皮也不勾深色边.
# weld0/weld1 -- 折线首/尾顶点的草皮与深色边偏移覆盖值([lip, rim]), 供切角弧线与边折线端点对齐.
# zb fix -- 各采样点的崖脚高度, 留空就取较矮那格在这个点的高度.
# key fix -- 指定崖壁条带的排序键, 小于 0 就按崖脚最低处算.
func _emit_wall(buckets: Dictionary, owner: Vector2i, lows: Array[Vector2i], sigma_low: float,
		p: PackedVector2Array, q: PackedVector2Array, zt: PackedFloat32Array,
		nrm: PackedVector2Array, sh: PackedFloat32Array,
		top_key: int, rim_only: bool, rim_mode: float, apron: bool, stone: bool,
		weld0: Array = [], weld1: Array = [],
		zb_fix: PackedFloat32Array = PackedFloat32Array(), key_fix: int = -1) -> void:
	# 采样点数量.
	var n := p.size()
	if n < 2:
		return
	# 是否直接给了崖脚高度.
	var foot_fixed := zb_fix.size() == n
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
		var b := zb_fix[i] if foot_fixed else _draw_height(lows[i], p[i])
		zb.append(b)
		water = water or _is_water(lows[i])
		if zt[i] - b > 0.0:
			zb_min = b if not has else minf(zb_min, b)
			has = true
	if not has:
		return
	# 是否不挂草皮(石阶的梯道侧壁).
	var stair := stone
	# 草皮厚度 -- 坡道侧壁厚一些. 厚度写进顶点色的 alpha( 乘 64)带给着色器
	var base_lip := lip_px
	if not stair and is_ramp(owner):
		base_lip = maxf(lip_px, ramp_lip_px)
	# 崖壁条带.
	var wall_bucket: _Bucket = null
	# 崖壁条带基准纵坐标.
	var wall_band := 0.0
	if not rim_only:
		# 条带键 -- 取崖脚最低处, 保证崖脚前面那一格上的物件一定排在本面之后
		var wall_key := key_fix if key_fix >= 0 else _key(half_h * sigma_low + zb_min * 0.5 + half_h - 0.75)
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

	# 整条折线每个顶点的共享草皮偏移(斜接并限幅) + 深色边共享偏移(逐顶点斜接, 相邻段共用同一内角点, 杜绝竖缝)
	var v_lip_off := PackedVector2Array()
	var v_rim_off := PackedVector2Array()
	v_lip_off.resize(n)
	v_rim_off.resize(n)
	for i in n:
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
			v_lip_off[i] = off
		# 深色边偏移(正/背面共用同一套逐顶点斜接, 方向: 正面朝台内, 背面朝台外)
		var rim_base := rim_px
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
			# 台顶内侧的深色边(逐顶点共享斜接偏移)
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
				var sq0 := _draw_height(lows[i], q0)
				# 终点处的补片高度.
				var sq1 := _draw_height(lows[i + 1], q1)
				_emit_flat(buckets, _fill_key(sigma_low, minf(b0, b1)),
				PackedVector2Array([q0, q1, p1, p0]), PackedVector2Array([q0, q1, q1, q0]),
					PackedFloat32Array([sq0, sq1, b1, b0]))


# 石阶某一侧肩台的条带键 -- 和台顶一样高的肩台就是台顶(嵌在台顶里的缺口), 排在台顶的条带里;
# 比台顶矮的按崖脚补片那样排, 在梯道侧壁之前.
func _shoulder_key(c: Vector2i, z_sh: float) -> int:
	# 当前格层级.
	var lv := get_level(c)
	# 本格的斜向排序坐标.
	var sigma := float(c.x + c.y)
	if z_sh > float(lv) * rise - 0.5:
		return _key(half_h * sigma + float(lv) * rise * 0.5 + half_h - 0.5)
	return _fill_key(sigma, z_sh)


# 石阶格四条格边上的崖沿折线 -- 梯道两头的格边分两段, 各归自己这一侧的肩台; 横向的格边整条归一侧.
# 石阶格的角点不位移, 格边是直线, 每段取两头两个点就够.
func _stair_runs(c: Vector2i) -> Array:
	var out: Array = []
	# 坡道方向码 / 爬升方向 / 横向.
	var dir := get_ramp(c) & 7
	var side := Vector2(HIGH_SIDE[dir])
	var across := _stair_across(dir)
	for side_i in 4:
		var e := _side_edge(c, side_i)
		if not e.cliff:
			continue
		# 本格在这条边上的朝外法线, 对面的格子.
		var outward := e.normal if c == e.ca else -e.normal
		var low := e.cb if c == e.ca else e.ca
		# 对面那格.
		var lows: Array[Vector2i] = [low, low]
		# 这条边两头(按边自己的走向)的横向坐标 -- 横向的格边两头一样, 梯道两头的格边一头 负 0.5 一头 0.5.
		var v0 := (e.p0 - Vector2(c)).dot(across)
		var v1 := (e.p1 - Vector2(c)).dot(across)
		# 这条边可用的一段(两头让开对面格子的凹角补块), 换算到边自己的走向.
		var s_a := _trav_to_s(side_i, e.strip0 if side_i < 2 else e.strip1)
		var s_b := _trav_to_s(side_i, 1.0 - (e.strip1 if side_i < 2 else e.strip0))
		for sgn in 2:
			# 背着镜头那一侧是 负 1, 朝着镜头那一侧是 1.
			var v_sign := -1.0 if sgn == 0 else 1.0
			var s0 := minf(s_a, s_b)
			var s1 := maxf(s_a, s_b)
			if absf(v1 - v0) > 0.5:
				# 这一段从格边(横向 0.5)到梯道边.
				var s_in := (v_sign * _stair_half(c, (e.p0 - Vector2(c)).dot(side)) - v0) / (v1 - v0)
				var s_out := (v_sign * 0.5 - v0) / (v1 - v0)
				s0 = maxf(s0, minf(s_in, s_out))
				s1 = minf(s1, maxf(s_in, s_out))
			if s1 - s0 < 0.01:
				continue
			# 肩台高度.
			var z_sh := _shoulder_level(c, int(v_sign))
			var p := PackedVector2Array([_edge_point(e, s0), _edge_point(e, s1)])
			out.append({
				"p": p,
				"q": PackedVector2Array([e.p0.lerp(e.p1, s0), e.p0.lerp(e.p1, s1)]),
				"zt": PackedFloat32Array([z_sh, z_sh]),
				"zb": PackedFloat32Array([_draw_height(low, p[0]), _draw_height(low, p[1])]),
				"nrm": PackedVector2Array([outward, outward]),
				"sh": PackedFloat32Array([_shade_for(outward), _shade_for(outward)]),
				"key": _shoulder_key(c, z_sh),
				"rim": outward.x + outward.y <= 0.02,
				"stone": false,
				"apron": true,
				"lows": lows,
				"sigma": float(low.x + low.y),
				"wkey": -1,
			})
	return out


# 一条崖沿折线首(end 等于 0)或尾(等于 1)那一端的屏幕单位外法线, 取法和 _emit_wall 里的段法线一致.
func _line_end_perp(ln: Dictionary, end: int) -> Vector2:
	# 折线的位置和顶面高度.
	var p: PackedVector2Array = ln.p
	var zt: PackedFloat32Array = ln.zt
	# 相邻一段的两个采样点下标.
	var i0 := p.size() - 2 if end == 1 else 0
	var i1 := p.size() - 1 if end == 1 else 1
	# 这一段在屏幕上的方向.
	var es := _screen(p[i1].x, p[i1].y, zt[i1]) - _screen(p[i0].x, p[i0].y, zt[i0])
	var perp := Vector2(0.0, 1.0)
	if es.length() > 0.5:
		perp = Vector2(-es.y / es.length(), es.x / es.length())
		# 这一点的朝外方向.
		var o: Vector2 = ln.nrm[i1]
		var out_scr := Vector2((o.x - o.y) * half_w, (o.x + o.y) * half_h)
		if perp.dot(out_scr) < 0.0:
			perp = -perp
	if not ln.rim and perp.y < 0.15:
		perp = Vector2(perp.x, 0.15).normalized()
	return perp


# 两条崖沿折线在一个点相接时, 两边端点共用的草皮 / 深色边偏移 -- 返回 [a 那头的, b 那头的], 各是 [草皮偏移, 深色边偏移].
# perp 是各自这一端的屏幕单位外法线, front 是不是正面. 斜接的算法和 _emit_wall 里逐顶点的一样.
func _joint_weld(perp_a: Vector2, front_a: bool, perp_b: Vector2, front_b: bool) -> Array:
	# 深色边的方向 -- 正面朝台内, 背面朝台外.
	var da := -perp_a if front_a else perp_a
	var db := -perp_b if front_b else perp_b
	var r_avg := (da + db).normalized()
	if r_avg.length_squared() < 0.01:
		r_avg = db
	var rim_a := Vector2.ZERO
	var rim_b := Vector2.ZERO
	if rim_px > 0.01:
		rim_a = r_avg * minf(rim_px / maxf(r_avg.dot(da), 0.78), rim_px * 1.25)
		rim_b = r_avg * minf(rim_px / maxf(r_avg.dot(db), 0.78), rim_px * 1.25)
	# 草皮 -- 只有两面都是正面才接得上, 只有一面是正面就按单侧算.
	var lip_a := perp_a * lip_px if front_a else Vector2.ZERO
	var lip_b := perp_b * lip_px if front_b else Vector2.ZERO
	if front_a and front_b:
		var n_avg := (perp_a + perp_b).normalized()
		if n_avg.length_squared() < 0.01:
			n_avg = perp_b
		lip_a = n_avg * minf(lip_px / maxf(n_avg.dot(perp_b), 0.78), lip_px * 1.25)
		lip_b = lip_a
	return [[lip_a, rim_a], [lip_b, rim_b]]


# 石阶格 -- 中间一条窄梯道, 两边是肩台.
# 肩台比梯道高的那一侧, 梯道嵌在高台的缺口里, 梯道边上是一面凹进去的崖壁;
# 肩台矮的那一侧, 梯道像贴着崖脚砌出来的台阶, 朝着镜头的那面侧壁露出来.
# flight key 是梯道的条带键, 和原来整格斜面用同一个.
func _emit_stair(c: Vector2i, buckets: Dictionary, flight_key: int) -> void:
	# 当前格层级 / 坡道方向码 / 爬升方向(指向高边) / 横向(朝着镜头那一侧).
	var lv := get_level(c)
	var dir := get_ramp(c) & 7
	var side := Vector2(HIGH_SIDE[dir])
	var across := _stair_across(dir)
	# 梯道脚和台顶的高度.
	var z_low := float(lv - 1) * rise
	var z_top := float(lv) * rise
	# 梯道沿爬升方向分几段.
	var segs := 8
	# 梯道两侧边缘的采样点 -- 0 背着镜头那一侧, 1 朝着镜头那一侧.
	var edge: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
	# 各采样点的梯道高度.
	var zs := PackedFloat32Array()
	for i in segs + 1:
		# 沿爬升方向离格心的偏移, 负 0.5 是低边.
		var u := -0.5 + float(i) / float(segs)
		# 梯道中线上的点.
		var base := Vector2(c) + side * u
		# 这里的半宽.
		var hw := _stair_half(c, u)
		edge[0].append(base - across * hw)
		edge[1].append(base + across * hw)
		zs.append(surface_height(c, base))
	# 梯道 -- 每段拆成两个三角形, 边缘摆得再厉害也不会翻.
	for i in segs:
		_emit_flat(buckets, flight_key,
			PackedVector2Array([edge[0][i], edge[0][i + 1], edge[1][i]]),
			PackedVector2Array([edge[0][i], edge[0][i + 1], edge[1][i]]),
			PackedFloat32Array([zs[i], zs[i + 1], zs[i]]), COL_STAIR)
		_emit_flat(buckets, flight_key,
			PackedVector2Array([edge[1][i], edge[0][i + 1], edge[1][i + 1]]),
			PackedVector2Array([edge[1][i], edge[0][i + 1], edge[1][i + 1]]),
			PackedFloat32Array([zs[i], zs[i + 1], zs[i + 1]]), COL_STAIR)
	# 本格要发的崖沿折线 -- 梯道两侧的崖壁, 加四条格边上的那几段.
	var lines: Array = _stair_runs(c)
	# 梯道侧壁脚下的格子就是本格, 每个采样点一个.
	var own_lows: Array[Vector2i] = []
	own_lows.resize(segs + 1)
	own_lows.fill(c)
	for sgn in 2:
		# 背着镜头那一侧是 负 1, 朝着镜头那一侧是 1.
		var v_sign := -1.0 if sgn == 0 else 1.0
		# 肩台高度和它的条带键.
		var z_sh := _shoulder_level(c, int(v_sign))
		var key := _shoulder_key(c, z_sh)
		# 肩台 -- 梯道边缘到横向格边之间的条带.
		for i in segs:
			# 外缘上和梯道采样点顺着爬升方向正对着的两个点(外缘就是石阶格的横向格边).
			var a0 := Vector2(c) + side * (edge[sgn][i] - Vector2(c)).dot(side) + across * (v_sign * 0.5)
			var a1 := Vector2(c) + side * (edge[sgn][i + 1] - Vector2(c)).dot(side) + across * (v_sign * 0.5)
			var quad := PackedVector2Array([edge[sgn][i], edge[sgn][i + 1], a1, a0])
			_emit_flat(buckets, key, quad, quad, PackedFloat32Array([z_sh, z_sh, z_sh, z_sh]))
		# 梯道这条边的折线, 位置和格坐标一样(石阶格的角点不位移).
		var poly: PackedVector2Array = edge[sgn]
		# 各点的法线和受光系数.
		var nrm := PackedVector2Array()
		var sh := PackedFloat32Array()
		if z_sh > z_low + 0.5:
			# 缺口 -- 肩台比梯道高, 从肩台看下去是一面崖壁. 崖壁排在梯道的条带里, 梯道之后画, 崖脚投影才落得到梯道上.
			var out := -across * v_sign
			var zt := PackedFloat32Array()
			for i in poly.size():
				nrm.append(out)
				sh.append(_shade_for(out))
				zt.append(z_sh)
			lines.append({
				"p": poly, "q": poly, "zt": zt, "zb": zs, "nrm": nrm, "sh": sh,
				"key": key, "rim": out.x + out.y <= 0.02, "stone": false, "apron": false,
				"lows": own_lows, "sigma": float(c.x + c.y), "wkey": flight_key,
			})
			nrm = PackedVector2Array()
			sh = PackedFloat32Array()
		if z_sh < z_top - 0.5 and v_sign > 0.0:
			# 露出来的梯道侧壁 -- 梯道比肩台高. 朝着镜头的这一面看得见, 背着镜头那一面的看不见, 不发.
			var out := across
			var zb := PackedFloat32Array()
			zb.resize(poly.size())
			zb.fill(z_sh)
			for i in poly.size():
				nrm.append(out)
				sh.append(_shade_for(out))
			lines.append({
				"p": poly, "q": poly, "zt": zs, "zb": zb, "nrm": nrm, "sh": sh,
				"key": flight_key, "rim": false, "stone": true, "apron": false,
				"lows": own_lows, "sigma": float(c.x + c.y), "wkey": -1,
			})
	# 首尾落在同一个点的两条折线接着发 -- 草皮和深色边共用一个斜接偏移, 拐角上不留缺口.
	var welds: Array = []
	for i in lines.size():
		welds.append([[], []])
	for a in lines.size():
		if lines[a].stone:
			continue
		for ea in 2:
			if welds[a][ea].size() >= 2:
				continue
			for b in range(a + 1, lines.size()):
				if lines[b].stone:
					continue
				for eb in 2:
					if welds[b][eb].size() >= 2 or welds[a][ea].size() >= 2:
						continue
					# 两条折线在这一端的端点.
					var pa: PackedVector2Array = lines[a].p
					var pb: PackedVector2Array = lines[b].p
					var pt_a := pa[pa.size() - 1 if ea == 1 else 0]
					var pt_b := pb[pb.size() - 1 if eb == 1 else 0]
					if pt_a.distance_to(pt_b) > 0.001:
						continue
					var weld := _joint_weld(_line_end_perp(lines[a], ea), not lines[a].rim,
						_line_end_perp(lines[b], eb), not lines[b].rim)
					welds[a][ea] = weld[0]
					welds[b][eb] = weld[1]
	for i in lines.size():
		var ln: Dictionary = lines[i]
		_emit_wall(buckets, c, ln.lows, ln.sigma, ln.p, ln.q, ln.zt, ln.nrm, ln.sh,
			ln.key, ln.rim, STRIP_RIM_INK if ln.rim else STRIP_RIM, ln.apron, ln.stone,
			welds[i][0], welds[i][1], ln.zb, ln.wkey)


# 一格的台顶 加 朝镜头的两个崖壁面 加 背面的轮廓 加 切圆的角. 石阶格另有一套画法.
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
	if is_stair(c):
		_emit_stair(c, buckets, top_key)
		return
	_emit_top(c, buckets, top_key)
	_emit_front_wall(c, 1, buckets, top_key)
	_emit_front_wall(c, 2, buckets, top_key)
	_emit_back_rim(c, 0, buckets, top_key)
	_emit_back_rim(c, 3, buckets, top_key)
	# 四个角逐个补切角.
	for k in 4:
		_emit_corner(c, k, buckets, top_key)


#
# 有机手绘连续轮廓渲染(标量场/Marching Squares/高度/缓坡全部复用 core/ReliefData 与 core/ReliefMath, 零重复)
#

# 有机模式重建入口 -- 同步数据层局部包围盒标量场, 提取每层顶面多边形与连续轮廓环并生成渲染网格.
func _rebuild_organic(buckets: Dictionary) -> void:
	_sync_to_data()
	relief_data.rebuild_fields(true)
	if relief_data.cached_max_level <= 0:
		return
	for lv in range(1, relief_data.cached_max_level + 1):
		var geoms := relief_data.extract_layer_geometry(lv, true)
		for g in geoms:
			for poly in g.polys:
				_emit_organic_top_poly(buckets, lv, poly)
			for entry in g.loops:
				_emit_organic_contour_loop(buckets, lv, entry[0], bool(entry[1]))


# 有机崖壁按朝向连续受光(光从屏幕左上来: 朝左下更暖亮, 朝右下更深暗, 拐弯平滑过渡).
func _organic_wall_shade(n: Vector2) -> float:
	var scr_x := n.x - n.y
	return clampf(0.95 - 0.14 * clampf(scr_x, -1.0, 1.0), 0.78, 1.10)


# 发射一块有机台顶亚格多边形(平顶用中性色, 缓坡上自动附带柔和方向光影与微土色过渡).
func _emit_organic_top_poly(buckets: Dictionary, lv: int, pts: PackedVector2Array) -> void:
	var n := pts.size()
	if n < 3:
		return
	var avg_p := Vector2.ZERO
	var avg_z := 0.0
	var scr_pts := PackedVector2Array()
	var cols := PackedColorArray()
	var eps := 0.22
	for p in pts:
		var z := relief_data.layer_top_z(p, lv)
		avg_p += p
		avg_z += z
		scr_pts.append(_screen(p.x, p.y, z))
		var f_here := relief_data.pass_height_factor(p, lv)
		if f_here < 0.995:
			var gx := (relief_data.pass_height_factor(p + Vector2(eps, 0.0), lv)
				- relief_data.pass_height_factor(p - Vector2(eps, 0.0), lv)) / (2.0 * eps)
			var gy := (relief_data.pass_height_factor(p + Vector2(0.0, eps), lv)
				- relief_data.pass_height_factor(p - Vector2(0.0, eps), lv)) / (2.0 * eps)
			var g_len := Vector2(gx, gy).length()
			var down := Vector2(-gx, -gy) / maxf(g_len, 0.001)
			var shade := 1.0 - 0.12 * down.x - 0.06 * down.y
			var steep := clampf(g_len * 1.45, 0.0, 1.0)
			var slope_g := clampf(0.5 + (shade - 1.0) * 1.35 * steep, 0.0, 1.0)
			var path_a := clampf(1.0 - 0.28 * steep * (4.0 * f_here * (1.0 - f_here)), 0.65, 1.0)
			cols.append(Color(0.0, slope_g, 0.0, path_a))
		else:
			cols.append(COL_TOP)
	avg_p /= float(n)
	avg_z /= float(n)
	var top_key := _key((avg_p.x + avg_p.y) * half_h + avg_z * 0.5 + half_h - 0.5)
	_poly_ex(_bucket(buckets, top_key), float(top_key) * 0.25, scr_pts, pts, cols)


# 沿着一条连续轮廓环发射: 3D 外张立体岩壁 + 崖脚自然过渡带 + 全周无缝衔接的悬挑波浪草沿/背面水墨边.
func _emit_organic_contour_loop(buckets: Dictionary, lv: int, pts: PackedVector2Array, closed: bool) -> void:
	var n := pts.size()
	var seg_count := n if closed else n - 1
	if seg_count <= 0:
		return

	var v_nrm := MATH.loop_vertex_normals(pts, closed)
	var v_zt := PackedFloat32Array()
	var v_zb := PackedFloat32Array()
	var v_h := PackedFloat32Array()
	var v_front_w := PackedFloat32Array()
	var v_dir_out := PackedVector2Array()
	var v_in_px := PackedFloat32Array()
	var v_out_px := PackedFloat32Array()
	var v_scr_top := PackedVector2Array()
	var v_scr_mid := PackedVector2Array()
	var v_scr_bot := PackedVector2Array()
	var v_foot_p := PackedVector2Array()
	var v_shade := PackedFloat32Array()

	v_zt.resize(n)
	v_zb.resize(n)
	v_h.resize(n)
	v_front_w.resize(n)
	v_dir_out.resize(n)
	v_in_px.resize(n)
	v_out_px.resize(n)
	v_scr_top.resize(n)
	v_scr_mid.resize(n)
	v_scr_bot.resize(n)
	v_foot_p.resize(n)
	v_shade.resize(n)

	for i in n:
		var vn := v_nrm[i]
		var p := pts[i]
		var zt := relief_data.layer_top_z(p, lv)
		var zb := relief_data.layer_bot_z(p, lv)
		var h := maxf(zt - zb, 0.0)
		v_zt[i] = zt
		v_zb[i] = zb
		v_h[i] = h
		v_scr_top[i] = _screen(p.x, p.y, zt)
		var h_ratio := clampf(h / maxf(rise, 1.0), 0.0, 2.2)
		var buttress := 0.72 + 0.56 * (MATH.noise2(p.x * 1.35 + 4.7, p.y * 1.35 + 9.2, 41.0) * 0.5 + 0.5)
		var bat := wall_batter * h_ratio * buttress
		var p_mid := p + vn * (bat * 0.36)
		var p_foot := p + vn * bat
		v_foot_p[i] = p_foot
		v_scr_mid[i] = _screen(p_mid.x, p_mid.y, lerpf(zb, zt, 0.52))
		v_scr_bot[i] = _screen(p_foot.x, p_foot.y, zb)
		v_shade[i] = _organic_wall_shade(vn)
		var n_scr := Vector2((vn.x - vn.y) * half_w, (vn.x + vn.y) * half_h)
		n_scr = n_scr.normalized() if n_scr.length_squared() > 1e-6 else Vector2(0.0, 1.0)
		var fw := smoothstep(0.0, 0.42, clampf(n_scr.y, 0.0, 1.0))
		v_front_w[i] = fw
		v_dir_out[i] = n_scr.lerp(Vector2(0.0, 1.0), 0.72 * fw).normalized()
		v_in_px[i] = lerpf(8.5, 4.5, fw)
		var h_scale := smoothstep(3.0, 34.0, h)
		v_out_px[i] = lerpf(organic_back_px, organic_lip_px, fw) * (0.20 + 0.80 * h_scale)

	for i in seg_count:
		var j := (i + 1) % n
		var h0 := v_h[i]
		var h1 := v_h[j]
		if h0 < 1.5 and h1 < 1.5:
			continue
		var p0 := pts[i]
		var p1 := pts[j]
		var d := p1 - p0
		var dl := d.length()
		var ns := Vector2(d.y / dl, -d.x / dl) if dl > 1e-5 else Vector2(0.0, 1.0)
		var t_scr := v_scr_top[j] - v_scr_top[i]
		var d_scr := ((v_scr_bot[i] - v_scr_top[i]) + (v_scr_bot[j] - v_scr_top[j])) * 0.5
		var seg_front := (t_scr.x * d_scr.y - t_scr.y * d_scr.x) < -2.0 and (ns.x + ns.y) > -0.28
		var wall_key := 0

		if seg_front:
			var sigma_seg := maxf(v_foot_p[i].x + v_foot_p[i].y, v_foot_p[j].x + v_foot_p[j].y)
			var zb_seg := minf(v_zb[i], v_zb[j])
			wall_key = _key(sigma_seg * half_h + zb_seg * 0.5 + half_h - 0.45)
			var wall_band := float(wall_key) * 0.25
			var w_bucket := _bucket(buckets, wall_key)
			var mid_out := (v_foot_p[i] + v_foot_p[j]) * 0.5 + ns * 0.35
			var low_cell := Vector2i(floori(mid_out.x + 0.5), floori(mid_out.y + 0.5))
			var water_f := 1.0 if _is_water(low_cell) else 0.0
			var lip_a0 := clampf(v_out_px[i] * 0.42 / 64.0, 0.0, 1.0)
			var lip_a1 := clampf(v_out_px[j] * 0.42 / 64.0, 0.0, 1.0)
			var uv0 := Vector2(v_shade[i], h0 / 2048.0)
			var uv1 := Vector2(v_shade[j], h1 / 2048.0)
			var g_mid := (0.52 + 1.0) * 0.5
			_poly_ex(w_bucket, wall_band,
				PackedVector2Array([v_scr_top[i], v_scr_top[j], v_scr_mid[j], v_scr_mid[i]]),
				PackedVector2Array([uv0, uv1, uv1, uv0]),
				PackedColorArray([
					Color(0.5, 1.0, water_f, lip_a0), Color(0.5, 1.0, water_f, lip_a1),
					Color(0.5, g_mid, water_f, lip_a1), Color(0.5, g_mid, water_f, lip_a0),
				]))
			_poly_ex(w_bucket, wall_band,
				PackedVector2Array([v_scr_mid[i], v_scr_mid[j], v_scr_bot[j], v_scr_bot[i]]),
				PackedVector2Array([uv0, uv1, uv1, uv0]),
				PackedColorArray([
					Color(0.5, g_mid, water_f, lip_a0), Color(0.5, g_mid, water_f, lip_a1),
					Color(0.5, 0.5, water_f, lip_a1), Color(0.5, 0.5, water_f, lip_a0),
				]))
			if skirt_px > 0.5:
				var sk0 := skirt_px * smoothstep(8.0, 36.0, h0)
				var sk1 := skirt_px * smoothstep(8.0, 36.0, h1)
				if sk0 > 0.5 or sk1 > 0.5:
					_poly_ex(w_bucket, wall_band,
						PackedVector2Array([
							v_scr_bot[i], v_scr_bot[j],
							v_scr_bot[j] + Vector2(0.0, sk1), v_scr_bot[i] + Vector2(0.0, sk0),
						]),
						PackedVector2Array([uv0, uv1, uv1, uv0]),
						PackedColorArray([
							Color(0.5, 0.5, water_f, lip_a0), Color(0.5, 0.5, water_f, lip_a1),
							Color(0.5, 0.0, water_f, lip_a1), Color(0.5, 0.0, water_f, lip_a0),
						]))

		var mid_p := (p0 + p1) * 0.5
		var mid_z := (v_zt[i] + v_zt[j]) * 0.5
		var lip_key := wall_key + 1 if seg_front else _key((mid_p.x + mid_p.y) * half_h + mid_z * 0.5 + half_h - 0.375)
		var lip_band := float(lip_key) * 0.25
		var l_bucket := _bucket(buckets, lip_key)
		var in0 := v_scr_top[i] - v_dir_out[i] * v_in_px[i]
		var in1 := v_scr_top[j] - v_dir_out[j] * v_in_px[j]
		var ou0 := v_scr_top[i] + v_dir_out[i] * v_out_px[i]
		var ou1 := v_scr_top[j] + v_dir_out[j] * v_out_px[j]
		var q_in0 := p0 - v_nrm[i] * 0.16
		var q_in1 := p1 - v_nrm[j] * 0.16
		var q_ou0 := p0 + v_nrm[i] * 0.02
		var q_ou1 := p1 + v_nrm[j] * 0.02
		var hn0 := clampf(h0 / 128.0, 0.0, 1.0)
		var hn1 := clampf(h1 / 128.0, 0.0, 1.0)
		_lip_queue.append([
			l_bucket, lip_band,
			PackedVector2Array([in0, in1, ou1, ou0]),
			PackedVector2Array([q_in0, q_in1, q_ou1, q_ou0]),
			PackedColorArray([
				Color(COL_ORGANIC_RIM, 0.0, v_front_w[i], hn0),
				Color(COL_ORGANIC_RIM, 0.0, v_front_w[j], hn1),
				Color(COL_ORGANIC_RIM, 1.0, v_front_w[j], hn1),
				Color(COL_ORGANIC_RIM, 1.0, v_front_w[i], hn0),
			]),
		])
