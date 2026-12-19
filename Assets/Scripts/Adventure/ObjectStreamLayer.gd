extends Node2D

# 物件流式层,负责采集物件规格,按可视范围铺开和收起棋子,维护格子与棋子的取还,注册对象池,并处理地震碎石散落和台风垃圾落地结算 .

@warning_ignore("shadowed_global_identifier")
# 冒险模型常量表,提供建筑缩放和占格相关定义 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
# 世界逻辑工具,提供坐标换算,边界判定和地形判断 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
@warning_ignore("shadowed_global_identifier")
# 交互形状表,提供物件交互点,占格形状和山石立绘配置 .
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")

# 物件 token 池参数,包括常驻数量和空闲存活时间 .
const POOL_RESIDENT := 10
# 池中空闲 token 的存活时间,单位秒 .
const POOL_TTL := 300.0
# 换窗差集的单帧消化预算,单位微秒 . 跨区域时一次要挂收几百个 token,单帧干完要 50 到 140ms,会明显卡顿 .
const STREAM_SLICE_US := 3000
# 懒树阈值,地图面积超过这个格数才把森林树立绘推迟到进视野时再建 .
const LAZY_TREE_AREA := 65536
# 懒树开局热身数量,每个树池键先备这么多 token,在首次注册的常驻预热之外再补一批 .
const TREE_POOL_PREWARM := 12
# 装载分片时长,单位微秒 . 每片让出一帧刷新进度条 .
const LOAD_SLICE_US := 8000
# 树和灌木的摆动幅度比例,决定风摆幅度 .
const WIND_SWAY_RATIO := 0.06
# 树风摆 shader,共享材质只收档位,风向和范围,逐树差异由 shader 按地图坐标散列 .
const WIND_SHADER := preload("res://Assets/Resources/Shaders/WeatherWind.gdshader")
# 全局风包络的淡入淡出基准速度,单位每秒 . 旧实现满档为 0.4 每秒,包络换算后按满档倍率折算 .
const WIND_FADE_RATE := 0.4
# 微风慢档和中风快档的混合权重过渡速度,单位每秒 . 与旧实现每秒变化 2.0 同节奏 .
const WIND_FAST_FADE_RATE := 2.0
# 立绘本身画歪了的回正,只动少数几档 .
const ART_TILT_FIX := {
	"treeAutumn": [-20.0, 0.13],
}
# 森林树外观表,按格哈希轮换,与伐木产出池解耦,产出走木材几率池 .
const FOREST_TREES := [
	{"key": "treePine", "height": 240.0, "width": 220.0},
	{"key": "treeAutumn", "height": 240.0, "width": 220.0},
	{"key": "treeGreen", "height": 215.0},
	{"key": "treeYellow", "height": 210.0},
	# 后面是大型松树,小型松树,粉树和柳树的外观项 .
	{"key": "treePineLarge", "height": 260.0},
	{"key": "treePineSmall", "height": 180.0},
	{"key": "treePink", "height": 220.0},
	{"key": "treeWillow", "height": 230.0},
]
# 礁石浪花,按比例在 2 倍尺寸上烘一遍,缩放显示时边缘自然发虚 .
const REEF_RING_SCALE := 2
# 纹理四周留白,单位纹理像素,让浪花不会贴到贴图边上被裁掉 .
const REEF_RING_PAD := 10
# 地震碎石总量上限,反复地震只复用旧的,不无限堆叠 .
const QUAKE_DEBRIS_CAP := 14
# 增量重排的兜底阈值,一次跨格变动超过这么多格就退回视图整层重排,少量进出才走缓存插拔 .
const ORDER_SPAN_LIMIT := 640
# 层序键写在节点上的 meta,用于和缓存比对 .
const ORDER_KEY_META := &"streamOrder"
# 建筑占地采样网格,与视图 alpha 缩略图同尺寸,采样坐标不用来回换算 .
const FOOTPRINT_MASK := 96
# 地面接触带厚度,单位格高,只认立绘最底下这一条贴地带 .
const FOOTPRINT_BAND_TILES := 0.75
# 哪一列算有地面的列,底轮廓离全图最低点超过这个格数就是悬空屋檐或草穗,不算 .
const FOOTPRINT_GROUND_TOL_TILES := 1.75
# 底轮廓往上连续多厚才算实心底,细丝,薄檐和垂下来的草穗不算地面 .
const FOOTPRINT_MIN_RUN_TILES := 0.45
# 一格菱形里贴地带占多少才算占地 .
const FOOTPRINT_COVER := 0.22
# 占地采样范围,单位格,房子在格里的最大半宽和进深都不会超过这个数 .
const FOOTPRINT_SCAN_RADIUS := 8
# 占地采样的网格密度,每格菱形按这个密度取点 .
const FOOTPRINT_SAMPLE_GRID := 9

# 装载进度信号,视图接到 setLoading(ratio, label) 后刷新进度条 .
signal BuildProgress(ratio: float, label: String)

# 场景引用与依赖,统由 Setup 参数传入,不反向查找视图 .
var ObjectsLayer: Node2D = null
# 类型分组容器,Objects 下按类型建 grp 加类型名的子容器,token 挂进自己的类型组 .
var groups: Dictionary = {}
# 迷雾层,查询格子是否已探索 .
var FogLayer = null
# 对象池管理器,负责 token 的取用和归还 .
var poolManager = null
# 单格宽度,单位像素 .
var tileW := 176.0
# 单格高度,单位像素 .
var tileH := 88.0
# 单格尺寸,宽高合并成的向量 .
var tile := Vector2(176.0, 88.0)
# 当前镜头缩放比例 .
var CameraZoom := 0.50
# 视野外扩的格数边距 .
var viewMargin := 8
# 物件立绘高度表,键为物件变体 .
var propHeights: Dictionary = {}
# 立绘缺失已经被警告过的路径,只在第一次缺的时候报,避免每格刷屏 .
var missingArtWarned: Dictionary = {}
# 数据表里手填的立绘尺寸,world key 对应 Vector2(宽, 高) .
var artSizes: Dictionary = {}
# 数据表里手填的立绘下移,world key 对应像素偏移 .
var artOffsets: Dictionary = {}
# 雷击后的压暗色调 .
var scorchedTint := Color(0.40, 0.38, 0.36)
# 英雄立绘尺寸 .
var HeroSize := Vector2(150, 176)
# 英雄立绘缩放比例 .
var heroArtScale := 0.8
# 树风摆,由天气件发风消息驱动,带风域圆和档位倍率,与镜头和角色无关 .
var windMaterial: ShaderMaterial = null
# 当前生效的风域,每项含 center, radius, soft, amplitude,使用 map root 像素坐标 .
var windZones: Array = []
# 两档强度,由天气消息随档位一起下发 .
var windAmpLight := 1.5
# 强风档的摆动强度 .
var windAmpStrong := 3.0
# 上次写进 shader 的 MapRoot 画布原点,镜头移动时同步,保证逐树相位不漂 .
var windMapOrigin := Vector2.INF
# 全局包络值,范围 0 到 1,只在起风和停风时淡变,稳态不写材质 .
var windEnv := 0.0
# 风包络的目标值 .
var windEnvTarget := 0.0
# 包络每秒变化量,按满档倍率折算,保持旧实现起风和停风的时长 .
var windEnvRate := WIND_FADE_RATE
# 快档风摆的当前权重 .
var windFast := 0.0
# 快档风摆的目标权重 .
var windFastTarget := 0.0
# 风消息订阅句柄 .
var windSub := -1
# 贴图和图标装载,原 Kernel.Assets.LoadTexture 和 load icon .
var textureLoader: Callable
# 图标加载器 .
var iconLoader: Callable
# 视图注入的共享函数,包括柔边落影,贴图适配,透明采样,棋子压暗和重排 .
var softShadowTexture: Callable
# 贴图适配函数 .
var fitTexture: Callable
# 透明采样函数 .
var AlphaAt: Callable
# 应用棋子透明度的函数 .
var applyTokenAlpha: Callable
# 视图整层重排函数 .
var resort: Callable

# 地图数据,每次装载由 ConfigureMap 传入 .
var map: Dictionary = {}
# 地图宽度,单位格 .
var MapW := 64
# 地图高度,单位格 .
var MapH := 64
# 地图根节点 .
var MapRoot: Node2D = null
# 地图裁剪节点 .
var MapClip: Control = null
# 格子对应的原始物件数据,视图持有所有权,灾害增删,格子信息和鸟落点都会读 .
var ObjectsByCell: Dictionary = {}
# 格子对应的封路偏移数组,视图持有所有权,寻路和灾害清道在读写 .
var gridFootprints: Dictionary = {}
# 手动交互设定全局表,有手动障碍的物件类型以手画格为准 .
var interactShapes: Dictionary = {}
# 数据表里选的立绘覆盖,键对应立绘路径,没选的物件继续走默认路径 .
var artOverrides: Dictionary = {}
# 物件仓库,两张登记由它持有,这里只按引用读写 .
var store = null
# 采集节点表,提供草药和伐木点定义 .
var gatherNodes = null
# 本格物件对应的那份立绘规格,拆件时只摘自己那份,不误伤同格的树 .
var objectSpecs: Dictionary = {}
# 格子对应的台风垃圾条目,视图持有所有权,灾害写入,本层进视野时复现 .
var debris: Dictionary = {}
# 格子对应的雷击压暗标记,视图持有所有权,灾害写入,本层挂 token 时读取 .
var scorched: Dictionary = {}

# 以下成员与 WorldView 原名一一对应,搬来未改,数据归本层所有 .
var cellTokens: Dictionary = {}
# 格子对应的规格数组索引 .
var specs: Dictionary = {}
# 占地格对应锚点格数组的覆盖索引,footprint 的每一格都能找回压着它的物件锚点 .
var coverAnchors: Dictionary = {}
# 本次装载是否走懒树,面积大于 LAZY TREE AREA 时开启 .
var lazyTrees := false
# 懒树已建过 spec 的格子,只建一次 .
var treeDone: Dictionary = {}
# 当前已铺开的流式格子集合 .
var streamCells: Dictionary = {}
# 当前流式铺开的可视矩形 .
var streamRect := Rect2i(0, 0, 0, 0)
# 换窗差集的分帧消化队列,含 release, acquire, released 三个数组 .
var streamJob: Dictionary = {}
# 增量重排缓存,参与层序的节点按视图 ResortSprites 同一把键排成节点表和键表两份平行数组,并记录是否已建立 .
var orderNodes: Array = []
# 层序缓存对应的节点键表 .
var orderKeys: Array = []
# 层序缓存是否已建立 .
var orderReady := false
# 已注册到对象池的键集合 .
var poolKeys: Dictionary = {}
# 装载期纹理路径登记,进度文案用模板 N 种 .
var texturePaths: Dictionary = {}
# 建筑和山石透明覆盖采样缓存,贴图实例 id 对应偏移数组 .
var buildingFootprints: Dictionary = {}
# 山石立绘覆盖格子的偏移缓存 .
var massFootprints: Dictionary = {}
# 礁石浪花缓存,贴图实例 id 对应烘好的浪花纹理 .
var reefRings: Dictionary = {}


# 依赖显式传入,原 WorldView 的 onready 引用和常量改由调用方传参,objectsLayerNode 是物件 token 父层, fogLayerNode 是迷雾层, poolManagerNode 是对象池, tileW/tileH/tile 是单格尺寸, cameraZoom/viewMargin 是镜头缩放和视野边距, propHeights 是物件立绘高度表, scorchedTint 是雷击压暗色, heroSize/heroArtScale 是英雄立绘基准, textureLoader 和 iconLoader 是贴图和图标加载器, softShadowTexture, fitTexture, alphaAt, applyTokenAlpha 和 resort 是视图共享的落影,贴图适配,透明采样,压暗和重排函数 .
func Setup(objectsLayerNode: Node2D, fogLayerNode, poolManagerNode,
		tileW: float, tileH: float, tile: Vector2, cameraZoom: float, viewMargin: int,
		propHeights: Dictionary, scorchedTint: Color, heroSize: Vector2, heroArtScale: float,
		textureLoader: Callable, iconLoader: Callable,
		softShadowTexture: Callable, fitTexture: Callable, alphaAt: Callable,
		applyTokenAlpha: Callable, resort: Callable) -> void:
	# 保存物件层,迷雾层和对象池引用 .
	ObjectsLayer = objectsLayerNode
	FogLayer = fogLayerNode
	poolManager = poolManagerNode
	self.tileW = tileW
	self.tileH = tileH
	self.tile = tile
	# 保存格尺寸,镜头缩放和视野边距 .
	self.CameraZoom = cameraZoom
	self.viewMargin = viewMargin
	self.propHeights = propHeights
	self.scorchedTint = scorchedTint
	self.HeroSize = heroSize
	self.heroArtScale = heroArtScale
	# 树/灌木共享同一张风摆材质,档位,风向,范围走普通 uniform,逐树差异由 shader 按地图坐标散列.
	windMaterial = ShaderMaterial.new()
	windMaterial.shader = WIND_SHADER
	windMaterial.set_shader_parameter("wind", 0.0)
	windMaterial.set_shader_parameter("windFast", 0.0)
	windMaterial.set_shader_parameter("windAmpLight", windAmpLight)
	windMaterial.set_shader_parameter("windAmpStrong", windAmpStrong)
	# 首次订阅风消息,重复 Setup 时不重复订阅 .
	if windSub < 0:
		windSub = Kernel.Events.Subscribe(Topics.WEATHER_WIND, OnWindMessage, 0, false, self)
	self.textureLoader = textureLoader
	self.iconLoader = iconLoader
	self.softShadowTexture = softShadowTexture
	# 保存视图共享的贴图适配,透明采样和重排函数 .
	self.fitTexture = fitTexture
	self.AlphaAt = alphaAt
	self.applyTokenAlpha = applyTokenAlpha
	self.resort = resort


# 节点就绪回调 .
func _ready() -> void:
	# 风摆只在过渡期需要每帧写材质;稳态由 shader 自己按 TIME 摆,本节点不参与.
	set_process(false)


# 天气消息（Topics.WEATHER_WIND）。数据格式见 topics.gd。
func OnWindMessage(payload: Variant = null) -> void:
	# 把天气消息的数据统一成字典。
	var _message: Dictionary = payload if payload is Dictionary else {}
	# 本消息里的有效风域列表 .
	var _zones: Array = []
	# 所有风域里的最大振幅 .
	var _peakAmplitude := 0.0
	# 遍历消息里的风域 .
	for _raw in _message.get("zones", []):
		if _raw is Dictionary:
			# 当前风域数据 .
			var _zone: Dictionary = _raw
			_zones.append(_zone)
			_peakAmplitude = maxf(_peakAmplitude, float(_zone.get("amplitude", 0.0)))
	windZones = _zones
	windAmpLight = float(_message.get("light_amp", windAmpLight))
	windAmpStrong = float(_message.get("strong_amp", windAmpStrong))
	SyncWindMapOrigin()
	windFastTarget = 1.0 if bool(_message.get("moderate", false)) else 0.0
	if _zones.is_empty():
		# 风停,包络落回 0,树自己把最后这段摆完就静止(相位不回零,不会抽一下).
		windEnvTarget = 0.0
	else:
		windEnvTarget = 1.0
		# 包络换算后按满档倍率折算,满档 0.4 每秒的旧节奏在微风和大风两档都保持不变 .
		if _peakAmplitude > 0.0:
			windEnvRate = WIND_FADE_RATE / _peakAmplitude
	if windMaterial != null:
		windMaterial.set_shader_parameter("windDir", float(_message.get("dir", -1.0)))
		windMaterial.set_shader_parameter("windAmpLight", windAmpLight)
		windMaterial.set_shader_parameter("windAmpStrong", windAmpStrong)
	# 起风/换档,立刻把范围内的树挂上共享材质;停风先让包络收完,收干净再摘材质(见 process).
	if not _zones.is_empty():
		RefreshTreeWind()
	set_process(true)


# 包络/快档的过渡,只在起风,停风,换档这几秒跑 .
func _process(delta: float) -> void:
	if windMaterial == null:
		set_process(false)
		return
	windEnv = move_toward(windEnv, windEnvTarget, delta * windEnvRate)
	windFast = move_toward(windFast, windFastTarget, delta * WIND_FAST_FADE_RATE)
	windMaterial.set_shader_parameter("wind", windEnv)
	windMaterial.set_shader_parameter("windFast", windFast)
	if is_equal_approx(windEnv, windEnvTarget) and is_equal_approx(windFast, windFastTarget):
		# 风停收干净了,把在视野里的树风强归零,下一场风从零起步.
		if windEnv <= 0.0 and windZones.is_empty():
			RefreshTreeWind()
		set_process(false)


# 风消息到了,按范围边界给视野内的树挂/摘共享风摆材质;不做逐树强度衰减 .
func RefreshTreeWind() -> void:
	# 遍历当前已挂棋子的格子 .
	for _rawCell in cellTokens.keys():
		# 当前格子 .
		var _cell: Vector2i = _rawCell
		# 这一格是否落在风域里 .
		var _inWind := IsCellInWind(_cell)
		# 逐个更新这格棋子的风摆材质 .
		for _rawToken in cellTokens[_cell]:
			# 当前棋子节点 .
			var _token := _rawToken as Control
			if _token == null or not is_instance_valid(_token):
				continue
			if float(_token.get_meta("windSway", 0.0)) <= 0.0:
				continue
			# 取棋子的立绘子节点 .
			var _sprite := _token.get_node_or_null("Sprite") as TextureRect
			if _sprite != null:
				_sprite.material = windMaterial if _inWind else null


# 树心是否落在任一风域圆内;只做范围判断,不按距离衰减 .
func IsCellInWind(cell: Vector2i) -> bool:
	if windZones.is_empty() or cell.x < 0 or cell.y < 0:
		return false
	# 这一格中心的世界坐标 .
	var _pos := WORLD_LOGIC.CellCenter(cell, MapH, tile)
	# 逐个风域判断 .
	for _raw in windZones:
		# 当前风域数据 .
		var _zone: Dictionary = _raw
		# 风域半径 .
		var _radius := float(_zone.get("radius", 0.0))
		if _radius <= 0.0:
			continue
		# 风域圆心 .
		var _center: Vector2 = _zone.get("center", Vector2.ZERO)
		if _pos.distance_to(_center) < _radius:
			return true
	return false


# 世界滚轮缩放,可视格矩形按新缩放重算(调用方随后 update streaming) .
func SetCameraZoom(zoom: float) -> void:
	CameraZoom = zoom


# 全局交互设定(入口点/手动障碍) .
func SetInteractShapes(shapes: Dictionary) -> void:
	interactShapes = shapes


# 设置物件立绘尺寸表 .
func SetArtSizes(sizes: Dictionary) -> void:
	artSizes = sizes


# 设置物件立绘偏移表 .
func SetArtOffsets(offsets: Dictionary) -> void:
	artOffsets = offsets


# 设置物件立绘覆盖表 .
func SetArtOverrides(overrides: Dictionary) -> void:
	artOverrides = overrides


# 设置采集节点表 .
func SetGatherNodes(store) -> void:
	gatherNodes = store


# 每次装载新地图时调用,对应原 WorldView 装载流程里 map 和宽高赋值之后,地图数据与共享登记按引用传入 .
func ConfigureMap(mapData: Dictionary, mapW: int, mapH: int,
		mapRootNode: Node2D, mapClipNode: Control,
		objectsByCell: Dictionary, gridFootprints: Dictionary,
		debris: Dictionary, scorched: Dictionary, store = null) -> void:
	map = mapData
	self.MapW = mapW
	self.MapH = mapH
	lazyTrees = mapW * mapH > LAZY_TREE_AREA
	# 覆盖索引是按图的登记,换图先清;随后 BuildObjectsStaged 逐件重填 .
	coverAnchors.clear()
	MapRoot = mapRootNode
	MapClip = mapClipNode
	self.ObjectsByCell = objectsByCell
	self.gridFootprints = gridFootprints
	self.store = store
	self.debris = debris
	self.scorched = scorched
	# 换图先归零,上一张图的风域不能漏到新图;天气件的下一条风消息会重新灌.
	windZones.clear()
	windEnv = 0.0
	windEnvTarget = 0.0
	windFast = 0.0
	windFastTarget = 0.0
	if windMaterial != null:
		windMaterial.set_shader_parameter("wind", 0.0)
		windMaterial.set_shader_parameter("windFast", 0.0)
	set_process(false)


# 摘件,交还全部 token,清空自有登记与缓存 .
func Teardown() -> void:
	ReleaseAllTokens()
	cellTokens.clear()
	specs.clear()
	coverAnchors.clear()
	treeDone.clear()
	# 清掉懒树标记和流式铺开状态 .
	lazyTrees = false
	streamCells.clear()
	streamRect = Rect2i(0, 0, 0, 0)
	streamJob = {}
	OrderClear()
	# 清空对象池键,缓存表和地图引用 .
	poolKeys.clear()
	texturePaths.clear()
	buildingFootprints.clear()
	massFootprints.clear()
	reefRings.clear()
	map = {}
	MapRoot = null
	MapClip = null
	ObjectsByCell = {}
	# 清空仓库与灾害共享登记 .
	gridFootprints = {}
	store = null
	objectSpecs.clear()
	debris = {}
	scorched = {}
	# 退订风消息并重置风摆状态 .
	if windSub >= 0:
		Kernel.Events.Unsubscribe(Topics.WEATHER_WIND, windSub)
		windSub = -1
	windZones.clear()
	windEnv = 0.0
	windEnvTarget = 0.0
	windFast = 0.0
	windFastTarget = 0.0
	set_process(false)


# 只读访问口。视图里的灾害，鸟，鱼窝和测试都从这里拿引用；格对应立绘规格数组（原 specs 的引用）。
func Specs() -> Dictionary:
	return specs


# 格对应 token 数组(活引用,原 cellTokens) .
func CellTokens() -> Dictionary:
	return cellTokens


# 当前铺开的格子集(活引用,原 streamCells) .
func StreamCells() -> Dictionary:
	return streamCells


# 当前可视格矩形(原 streamRect) .
func StreamRect() -> Rect2i:
	return streamRect


# 占地格对应锚点格数组（活引用，测试和揭雾流程会读）。
func CoverAnchors() -> Dictionary:
	return coverAnchors


# 树格判定,本层懒建,鸟落点和台风选点共用同一份,避免各处哈希算出不同结果,条件为地形 FOREST 且树哈希取模100小于65 .
static func ForestTreeHash(mapData: Dictionary, cell: Vector2i) -> int:
	return WORLD_LOGIC.ForestTreeHash(mapData, cell)


# 树格落脚点(立绘底边中心),与 AcquireCell 写 token.position 的位置规则一致 .
static func TreePerchPos(cell: Vector2i, mapH: int, tile: Vector2) -> Vector2:
	return WORLD_LOGIC.ObjectPos(cell, Vector2.ZERO, "tree", mapH, tile)


# 这一格当前有没有树,树哈希命中,且懒树"还没建过"或"建过后 spec 仍在"(台风卷走的不算) .
func HasTreeAt(cell: Vector2i) -> bool:
	if ForestTreeHash(map, cell) < 0:
		return false
	if not lazyTrees:
		return SpecsHaveTree(cell)
	if not treeDone.has(cell):
		return true
	return SpecsHaveTree(cell)


# 这一片(center 加减 radius 的方块)有没有树,台风选点用,懒树格按哈希判,不看 spec 建没建 .
func AreaHasTree(center: Vector2i, radius: int) -> bool:
	# 在半径内逐行扫描 .
	for _dy in range(-radius, radius + 1):
		# 在半径内逐列扫描 .
		for _dx in range(-radius, radius + 1):
			# 当前扫描的格子 .
			var _cell := center + Vector2i(_dx, _dy)
			if WORLD_LOGIC.InBounds(_cell, MapW, MapH) and HasTreeAt(_cell):
				return true
	return false


# 采掉一格森林树,移除树 spec,记建过(重进视野不复活),同格剩下的其它 spec 照常重挂 .
func RemoveTreeAt(cell: Vector2i) -> bool:
	if not HasTreeAt(cell):
		return false
	treeDone[cell] = true
	# 这一格现有的规格列表 .
	var _specs: Array = specs.get(cell, [])
	# 除树以外保留下来的规格 .
	var _kept: Array = []
	# 遍历规格,剔除树规格 .
	for _raw in _specs:
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "tree":
			continue
		_kept.append(_raw)
	# 树规格删掉后重挂这一格剩下的物件 .
	if _kept.is_empty():
		specs.erase(cell)
	else:
		specs[cell] = _kept
	ReleaseCell(cell)
	AcquireCell(cell)
	return true


# 把 center 加减 radius 方块里的树 spec 当场建好,台风选点按树哈希挑中,起卷却只读 specs, 不先确保懒树格就会"挑中却卷不起东西" .
func EnsureTreesInRect(center: Vector2i, radius: int) -> void:
	if not lazyTrees:
		return
	# 在半径内逐行扫描 .
	for _dy in range(-radius, radius + 1):
		# 在半径内逐列扫描 .
		for _dx in range(-radius, radius + 1):
			# 当前扫描的格子 .
			var _cell := center + Vector2i(_dx, _dy)
			if WORLD_LOGIC.InBounds(_cell, MapW, MapH) and ForestTreeHash(map, _cell) >= 0:
				EnsureTreeSpec(_cell)


# 这一格的 spec 里有没有树(树 spec 只会由整图预建或懒建产生) .
func SpecsHaveTree(cell: Vector2i) -> bool:
	# 遍历这一格的规格查找树 .
	for _raw in specs.get(cell, []):
		if str((_raw as Dictionary).get("type", "")) == "tree":
			return true
	return false


# 构建物件分片流程,分片登记地形物件和树木,并上报装载进度 .
func BuildObjectsStaged() -> void:
	ReleaseAllTokens()
	if store == null:
		ObjectsByCell.clear()
	cellTokens.clear()
	specs.clear()
	coverAnchors.clear()
	# 清空流式铺开状态,岩格标记和占地缓存 .
	treeDone.clear()
	streamCells.clear()
	streamRect = Rect2i(0, 0, 0, 0)
	streamJob = {}
	OrderClear()
	FogLayer.ClearRockCells()
	texturePaths.clear()
	if store == null:
		gridFootprints.clear()
	# 取全部地图物件,仓库存在时从仓库读 .
	var _objects: Array = store.All() if store != null else map.get("objects", [])
	# 装载进度总步数 .
	var _total := MapH + _objects.size()
	# 已经完成的装载步数 .
	var _done := 0
	# 本片装载的时间上限 .
	var _deadline := Time.get_ticks_usec() + LOAD_SLICE_US
	if lazyTrees:
		# 大图懒树,整图树行循环跳过(树 spec 进视野时现建),进度按行数记账;map object 仍全量登记.
		_done = MapH
		WarmTreeTemplates()
	else:
		# 逐行登记整图森林树 .
		for _y in range(MapH):
			CollectTreeRow(_y)
			_done += 1
			if Time.get_ticks_usec() >= _deadline:
				BuildProgress.emit(0.84 + 0.10 * float(_done) / float(maxi(_total, 1)),
					"登记树木 %d/%d · 模板 %d 种" % [_y + 1, MapH, texturePaths.size()])
				await get_tree().process_frame
				_deadline = Time.get_ticks_usec() + LOAD_SLICE_US
	# 逐个登记地图物件 .
	for _i in range(_objects.size()):
		if _objects[_i] is Dictionary:
			CollectMapObject(_objects[_i])
		_done += 1
		if Time.get_ticks_usec() >= _deadline:
			BuildProgress.emit(0.84 + 0.10 * float(_done) / float(maxi(_total, 1)),
				"登记物件 %d/%d · 模板 %d 种" % [_i + 1, _objects.size(), texturePaths.size()])
			await get_tree().process_frame
			_deadline = Time.get_ticks_usec() + LOAD_SLICE_US


# 登记指定行的森林树规格 .
func CollectTreeRow(y: int) -> void:
	# 逐列检查这一行 .
	for _x in range(MapW):
		# 当前格子 .
		var _cell := Vector2i(_x, y)
		# 取这一格的树哈希 .
		var _treeHash := ForestTreeHash(map, _cell)
		if _treeHash >= 0:
			AddSpec(_cell, TreeSpec(_treeHash))


# 登记一个地图物件,建规格和占地并清理同格树 .
func CollectMapObject(obj: Dictionary) -> void:
	# NPC 改用角色 token(WorldView 的 NpcUnit)走统一寻路,物件层不再画它.
	if str(obj.get("type", "")) == "npc":
		return
	# 物件所在格子 .
	var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	if _cell.x < 0:
		return
	if store == null:
		# 测试夹具直接灌字典时保持旧路径;正式路径由仓库在装载/新增时登记.
		ObjectsByCell[_cell] = obj
	# 根据物件数据生成规格 .
	var _spec := ObjectSpec(obj)
	AddSpec(_cell, _spec)
	objectSpecs[_cell] = _spec
	if str(obj.get("type", "")) == "prop" and ADVENTURE_MODEL_DEFINE.ROCK_FOOTPRINT_PROPS.has(str(obj.get("variant", ""))):
		FogLayer.MarkRockCell(_cell, str(obj.get("variant", "")))
	# 计算物件占地偏移 .
	var _footprint := ObjectFootprint(obj, _spec)
	if not _footprint.is_empty():
		if store != null:
			store.SetFootprint(_cell, _footprint)
		else:
			gridFootprints[_cell] = _footprint
		RegisterCoverage(_cell, _footprint)
		# 建筑/山石占地格上不长森林树,树是先按地表铺的,物件后登记,
		# 同格的树会盖在立绘上(用户,城里树把房子遮掉).
		for _rawOff in _footprint:
			DropTreeSpecsAt(_cell + (_rawOff as Vector2i))


# 摘掉这一格的森林树 spec 并记懒树已完成,防止进视野时按地表哈希重建 .
func DropTreeSpecsAt(cell: Vector2i) -> void:
	treeDone[cell] = true
	# 这一格现有的规格列表 .
	var _specs: Array = specs.get(cell, [])
	if _specs.is_empty():
		return
	# 除树以外保留下来的规格 .
	var _kept: Array = []
	# 遍历规格,剔除树规格 .
	for _raw in _specs:
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "tree":
			continue
		_kept.append(_raw)
	if _kept.is_empty():
		specs.erase(cell)
	elif _kept.size() != _specs.size():
		specs[cell] = _kept


# 仓库增件,建规格,算占地,铺开范围内就挂 token(雾只决定可见,见 StreamAcquire) .
func OnObjectAdded(obj: Dictionary, cell: Vector2i) -> void:
	CollectMapObject(obj)
	if not streamCells.has(cell):
		return
	if AcquireCell(cell):
		FlushOrder()


# 仓库挪件(NPC 散步),只挪这件自己的 spec 和 token,不碰同格的树/其它物件 .
func OnObjectMoved(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> void:
	# 取旧格上这件物件的规格 .
	var _spec: Variant = objectSpecs.get(oldCell)
	if not (_spec is Dictionary):
		OnObjectRemoved(obj, oldCell, [])
		OnObjectAdded(obj, newCell)
		return
	# 规格字典 .
	var _specDict: Dictionary = _spec
	# 旧格的规格列表 .
	var _oldSpecs: Array = specs.get(oldCell, [])
	# 这件物件在旧格规格列表里的下标 .
	var _specIndex := -1
	# 在旧格规格列表里查找这件物件 .
	for _i in range(_oldSpecs.size()):
		if is_same(_oldSpecs[_i], _specDict):
			_specIndex = _i
			break
	# 这件物件原来的棋子 .
	var _token: Control = null
	# 旧格的棋子列表 .
	var _oldTokens: Array = cellTokens.get(oldCell, [])
	if _specIndex >= 0:
		_oldSpecs.remove_at(_specIndex)
		if _specIndex < _oldTokens.size():
			_token = _oldTokens[_specIndex] as Control
			_oldTokens.remove_at(_specIndex)
	# 旧格规格和棋子清空后从旧格登记里删掉 .
	if _oldSpecs.is_empty():
		specs.erase(oldCell)
	if _oldTokens.is_empty():
		cellTokens.erase(oldCell)
	objectSpecs.erase(oldCell)
	AddSpec(newCell, _specDict)
	objectSpecs[newCell] = _specDict
	# 有旧棋子时,新格在窗内就挪过去,否则还池 .
	if _token != null and is_instance_valid(_token):
		if streamCells.has(newCell):
			_token.position = WORLD_LOGIC.ObjectPos(newCell, _token.size,
				str(_specDict.get("type", "")), MapH, tile)
			_token.visible = AnchorExposed(newCell)
			# 新格已有的棋子列表 .
			var _newTokens: Array = cellTokens.get(newCell, [])
			_newTokens.append(_token)
			cellTokens[newCell] = _newTokens
			applyTokenAlpha.call(_token)
		else:
			ReleaseToken(_token)
	elif streamCells.has(newCell):
		# 旧格在窗外没有 token,新格在窗内时补挂这一格(新格没人,通常只有树).
		AcquireCell(newCell)
	# 覆盖索引按锚点平移到新格.
	UnregisterCoverage(oldCell)
	# 重新计算这件物件在新格的占地 .
	var _footprint := ObjectFootprint(obj, _specDict)
	if not _footprint.is_empty():
		RegisterCoverage(newCell, _footprint)
	# 不为每步整层重排 z,和 NPC 每步不重排同一规则,怪物移动只改位置与层序缓存,
	# 下一次 ResortSprites(英雄换格/流式/镜头)统一校准.整层重排会连带遮挡采样,
	# 26 只怪一起走时单帧实测 62到180ms(2026 11 15).
	# 只有 token 离开视野(还池)才把缓存标记失效,下一次 resort 重建,避免池节点复用后
	# 拿着旧层序写到别的 token 上.
	if _token != null and not streamCells.has(newCell):
		orderReady = false


# 仓库拆件,只摘这件自己的规格,同格的树等其它规格保留 .
func OnObjectRemoved(obj: Dictionary, cell: Vector2i, _footprint: Array) -> void:
	# 取这一格要拆的物件规格 .
	var _spec: Variant = objectSpecs.get(cell)
	if _spec != null:
		# 除这件物件以外保留的规格 .
		var _kept: Array = []
		# 遍历这一格规格,剔除目标物件 .
		for _raw in specs.get(cell, []):
			if _raw is Dictionary and is_same(_raw, _spec):
				continue
			_kept.append(_raw)
		if _kept.is_empty():
			specs.erase(cell)
		else:
			specs[cell] = _kept
		objectSpecs.erase(cell)
	# 反登记覆盖索引,清理雷击标记并重挂这一格 .
	UnregisterCoverage(cell)
	if str(obj.get("type", "")) == "prop":
		FogLayer.UnmarkRockCell(cell)
	ReleaseCell(cell)
	if streamCells.has(cell) and (specs.has(cell) or debris.has(cell)):
		AcquireCell(cell)
		FlushOrder()


# 覆盖索引反登记,把这一锚点从它占的每一格里摘掉,空数组一并删 .
func UnregisterCoverage(anchor: Vector2i) -> void:
	# 遍历这个锚点占的每个格子 .
	for _rawCell in AnchorCells(anchor):
		# 当前占地格 .
		var _cell: Vector2i = _rawCell
		# 这一格已有的锚点列表 .
		var _anchors: Array = coverAnchors.get(_cell, [])
		if _anchors.is_empty():
			continue
		_anchors.erase(anchor)
		if _anchors.is_empty():
			coverAnchors.erase(_cell)


# 覆盖索引登记,footprint 的每一格(含锚点格自己)都记下"被哪个锚点压着" .
func RegisterCoverage(anchor: Vector2i, footprint: Array) -> void:
	CoverAdd(anchor, anchor)
	# 遍历占地偏移,把锚点登记到每格 .
	for _rawOff in footprint:
		# 当前占地偏移 .
		var _off: Vector2i = _rawOff
		if _off == Vector2i.ZERO:
			continue
		# 偏移后的格子 .
		var _cell := anchor + _off
		if not WORLD_LOGIC.InBounds(_cell, MapW, MapH):
			continue
		CoverAdd(_cell, anchor)


# 把锚点记到某一格的覆盖索引里 .
func CoverAdd(cell: Vector2i, anchor: Vector2i) -> void:
	# 这一格已有的锚点列表 .
	var _anchors: Array = coverAnchors.get(cell, [])
	if _anchors.is_empty():
		coverAnchors[cell] = [anchor]
		return
	if not _anchors.has(anchor):
		_anchors.append(anchor)


# 一个锚点对象占的格子,锚点格 加 footprint(树/1 格物件只有锚点自己) .
func AnchorCells(anchor: Vector2i) -> Array:
	# 锚点格自己先算上 .
	var _cells: Array = [anchor]
	# 取锚点对象的占地偏移 .
	var _offsets: Array = store.FootprintAt(anchor) if store != null else gridFootprints.get(anchor, [])
	# 把占地偏移逐个换算成格子 .
	for _rawOff in _offsets:
		# 当前占地偏移 .
		var _off: Vector2i = _rawOff
		if _off == Vector2i.ZERO:
			continue
		# 偏移后的格子 .
		var _cell := anchor + _off
		if WORLD_LOGIC.InBounds(_cell, MapW, MapH):
			_cells.append(_cell)
	return _cells


# 锚点对象的立绘该不该显示,锚点格已探索,或它占地范围内任一格已探索 .
func AnchorExposed(anchor: Vector2i) -> bool:
	if FogLayer.IsExplored(anchor):
		return true
	# 树与 1 格物件没有 footprint,锚点格没揭就是没揭,不用再扫占地格.
	var _hasFootprint: bool = store.HasFootprint(anchor) if store != null else gridFootprints.has(anchor)
	if not _hasFootprint:
		return false
	# 遍历锚点占的每一格查探索状态 .
	for _rawCell in AnchorCells(anchor):
		# 当前占地格 .
		var _cell: Vector2i = _rawCell
		if FogLayer.IsExplored(_cell):
			return true
	return false


# 往某一格追加一份规格 .
func AddSpec(cell: Vector2i, spec: Dictionary) -> void:
	if not specs.has(cell):
		specs[cell] = []
	(specs[cell] as Array).append(spec)


# 立绘本身画歪了的回正,见 ART TILT FIX,把角度和轴心塞进 spec,由 ApplyToken 统一执行 .
func ApplyArtTilt(spec: Dictionary, variant: String) -> void:
	# 查这个变体有没有立绘回正配置 .
	var _tilt: Variant = ART_TILT_FIX.get(variant, null)
	if _tilt is Array:
		spec["artRotation"] = deg_to_rad(float((_tilt as Array)[0]))
		spec["artPivotX"] = float((_tilt as Array)[1])


# 生成森林树的立绘规格 .
func TreeSpec(hashValue: int) -> Dictionary:
	# 外观按格哈希轮换(与产出池解耦);尺寸沿用原伐木资源行的立绘尺寸,不做随机抖动.
	var _def: Dictionary = FOREST_TREES[posmod(hashValue, FOREST_TREES.size())]
	# 树的贴图键 .
	var _key := str(_def.get("key", "treePine"))
	# 树的立绘路径 .
	var _path := "art/world/props/%s.webp" % _key
	# 加载树的立绘贴图 .
	var _texture: Texture2D = textureLoader.call(_path)
	texturePaths[_path] = true
	# 树的目标高度 .
	var _height := float(_def.get("height", 220.0))
	# 树的目标宽度,未填时按贴图比例算 .
	var _width := float(_def.get("width", 0.0))
	if _width <= 0.0 and _texture != null and _texture.get_height() > 0:
		_width = _height * float(_texture.get_width()) / float(_texture.get_height())
	if _width <= 0.0:
		_width = _height
	# 树的最终尺寸 .
	var _size := Vector2(_width, _height)
	# 和物件同一条可见底边规则,树图底部若留透明行,也跟着下移,别浮在格子上.
	var _drawnRect: Rect2 = fitTexture.call(_size, _texture, Vector2.ZERO)
	# 按立绘底部透明边计算的下移量 .
	var _artShift := Vector2(0.0, INTERACT_SHAPES.VisibleBottomRatio(_texture) * _drawnRect.size.y)
	_drawnRect.position += _artShift
	# 组装树的立绘规格 .
	var _spec := {
		"key": StringName("tree:" + _key),
		"type": "tree",
		"path": _path,
		"texture": _texture,
		"drawn": _drawnRect,
		"artShift": _artShift,
		# 补上尺寸,落影,风摆和徽标字段 .
		"size": _size,
		"nearest": false,
		"shadow": Vector2(minf(_width * 0.5, 120.0), maxf(10.0, _height * 0.09)),
		"ringTexture": null,
		"badge": {},
		"sway": _height * WIND_SWAY_RATIO,
	}
	ApplyArtTilt(_spec, _path.get_file().get_basename())
	return _spec


# 懒树,这格是森林树格但树 spec 还没建时,现场建一份写进 specs(进视野/揭雾路径共用) .
func EnsureTreeSpec(cell: Vector2i) -> void:
	if not lazyTrees or treeDone.has(cell):
		return
	# 被建筑或山石占地压着的格不长树,同 DropTreeSpecsAt 的规则 .
	if coverAnchors.has(cell):
		treeDone[cell] = true
		return
	# 取这一格的树哈希 .
	var _treeHash := ForestTreeHash(map, cell)
	if _treeHash < 0:
		return
	treeDone[cell] = true
	AddSpec(cell, TreeSpec(_treeHash))


# 懒树开局热身,外观表里的树贴图先读进缓存,对应池 key 先注册,再各备一批 token .
func WarmTreeTemplates() -> void:
	# 取对象池管理器 .
	var _pool = Pool()
	# 遍历森林树外观表 .
	for _raw in FOREST_TREES:
		# 当前树的外观配置 .
		var _def: Dictionary = _raw
		# 树的贴图键 .
		var _key := str(_def.get("key", "treePine"))
		# 树的立绘路径 .
		var _path := "art/world/props/%s.webp" % _key
		textureLoader.call(_path)
		texturePaths[_path] = true
		# 对象池里注册的树键 .
		var _poolKey := StringName("tree:" + _key)
		EnsurePoolKey(_poolKey)
		if _pool == null or ObjectsLayer == null:
			continue
		# 一次性取够再还,首次注册只预热 POOL RESIDENT 个,这里补到 TREE POOL PREWARM.
		var _warm: Array = []
		# 先多取一批 token 做预热 .
		for _i in range(TREE_POOL_PREWARM):
			# 取一个树棋子 .
			var _token := _pool.Acquire(_poolKey, GroupFor(_poolKey)) as Control
			if _token == null:
				break
			_warm.append(_token)
		# 预热完把棋子全部还回池里 .
		for _rawToken in _warm:
			_pool.Release(_poolKey, _rawToken as Control)


# 生成一个地图物件的立绘规格 .
func ObjectSpec(obj: Dictionary) -> Dictionary:
	# 物件类型 .
	var _objectType := str(obj.get("type", ""))
	# 立绘尺寸和下移按这一份键查,和 art sizes 与 art offsets 同一规则 .
	var _artKey := ""
	# 先建物件规格的默认字段 .
	var _spec := {
		"key": StringName(_objectType),
		"type": _objectType,
		"path": "",
		"texture": null,
		"drawn": Rect2(),
		"artShift": Vector2.ZERO,
		# 默认尺寸,落影,浪花环和徽标字段 .
		"size": Vector2(52, 52),
		"nearest": false,
		"shadow": Vector2.ZERO,
		"ringTexture": null,
		"badge": {},
	}
	match _objectType:
		"town":
			# 城镇归属方 .
			var _owner := str(obj.get("owner", ""))
			# 蓝城和金城各读各的行(town blue 和 town gold),只配了一行 town 时回退共用 .
			var _townKey := INTERACT_SHAPES.TownKeyForOwner(_owner)
			_artKey = _townKey
			# 取的城镇立绘路径 .
			var _townPath := str(artOverrides.get(_townKey, ""))
			if _townPath.is_empty():
				_townPath = str(artOverrides.get("town", ""))
			if _townPath.is_empty():
				_townPath = "art/world/towns/townBlue.webp" if _owner == "blue" else "art/world/towns/townGold.webp"
			# 加载城镇立绘贴图 .
			var _townTexture: Texture2D = textureLoader.call(_townPath)
			texturePaths[_townPath] = true
			# 数据表手填的城镇立绘尺寸 .
			var _townExplicit: Variant = artSizes.get(_townKey)
			if not (_townExplicit is Vector2):
				_townExplicit = artSizes.get("town")
			# 建筑立绘统一缩放系数 .
			var _townScale := ADVENTURE_MODEL_DEFINE.BUILDING_ART_SCALE
			# 城镇默认高度 .
			var _townHeight := 380.0 * _townScale
			# 城镇默认宽度 .
			var _townWidth := 525.0 * _townScale
			if _townExplicit is Vector2 and (_townExplicit as Vector2).x > 0.0 and (_townExplicit as Vector2).y > 0.0:
				_townWidth = (_townExplicit as Vector2).x
				_townHeight = (_townExplicit as Vector2).y
			else:
				# 没有手填尺寸时按贴图比例算宽度,并限制最大宽度 .
				if _townTexture != null and _townTexture.get_height() > 0:
					_townWidth = _townHeight * float(_townTexture.get_width()) / float(_townTexture.get_height())
				if _townWidth > 560.0 * _townScale:
					_townWidth = 560.0 * _townScale
					if _townTexture != null and _townTexture.get_width() > 0:
						_townHeight = _townWidth * float(_townTexture.get_height()) / float(_townTexture.get_width())
			# 把城镇的键,路径,贴图,尺寸和落影写回规格 .
			_spec["key"] = StringName("town:" + ("blue" if _owner == "blue" else "gold"))
			_spec["path"] = _townPath
			_spec["texture"] = _townTexture
			_spec["size"] = Vector2(_townWidth, _townHeight)
			_spec["shadow"] = Vector2(minf(_townWidth * 0.55, 280.0), maxf(16.0, _townHeight * 0.10))
		"monster":
			# 按敌人编号取立绘路径 .
			var _unitPath := EnemySprite(str(obj.get("enemyId", "")))
			if _unitPath.is_empty():
				# 用坐标算出的稳定哈希,用于兜底立绘二选一 .
				var _h := absi(int(obj.get("x", 0)) * 31 + int(obj.get("y", 0)) * 17)
				_unitPath = "art/units/baize.webp" if _h % 2 == 0 else "art/units/shanxiao.webp"
			# 加载怪物立绘贴图 .
			var _unitTexture: Texture2D = textureLoader.call(_unitPath)
			_spec["key"] = StringName("monster:" + _unitPath.get_file().get_basename())
			_spec["path"] = _unitPath
			_spec["texture"] = _unitTexture
			texturePaths[_unitPath] = true
			# 按占格比例算出怪物显示尺寸 .
			var _monsterSize := MonsterWorldSize(_unitTexture, _unitPath)
			_spec["size"] = _monsterSize
			_spec["nearest"] = true
			_spec["shadow"] = Vector2(minf(_monsterSize.x * 0.5, 120.0), maxf(14.0, _monsterSize.y * 0.08))
		"npc":
			# 立绘由生成器从 NPC 表抄进物件(portrait 字段);老图没带就落回第一张单位图.
			var _npcPath := str(obj.get("portrait", ""))
			if _npcPath.is_empty():
				_npcPath = "art/units/00050.webp"
			# 加载 NPC 立绘贴图 .
			var _npcTexture: Texture2D = textureLoader.call(_npcPath)
			_spec["key"] = StringName("npc:" + _npcPath.get_file().get_basename())
			_spec["path"] = _npcPath
			_spec["texture"] = _npcTexture
			texturePaths[_npcPath] = true
			# 身高档与主角同档,npc 是"人",不按怪物那张 enemies 表缩放.
			var _npcHeight := (HeroSize.y - 22.0) * heroArtScale
			# NPC 宽度,默认和高度相同 .
			var _npcWidth := _npcHeight
			if _npcTexture != null and _npcTexture.get_height() > 0:
				_npcWidth = _npcHeight * float(_npcTexture.get_width()) / float(_npcTexture.get_height())
			_spec["size"] = Vector2(_npcWidth, _npcHeight)
			_spec["nearest"] = true
			_spec["shadow"] = Vector2(_npcWidth * 0.4, maxf(12.0, _npcHeight * 0.06))
		"mine":
			# 矿洞立绘路径 .
			var _minePath := str(artOverrides.get("mine", ""))
			if _minePath.is_empty():
				_minePath = "art/world/towns/mine.webp"
			# 加载矿洞立绘贴图 .
			var _mineTexture: Texture2D = textureLoader.call(_minePath)
			texturePaths[_minePath] = true
			# 数据表手填的矿洞立绘尺寸 .
			var _mineExplicit: Variant = artSizes.get("mine")
			_artKey = "mine"
			# 建筑立绘统一缩放系数 .
			var _mineScale := ADVENTURE_MODEL_DEFINE.BUILDING_ART_SCALE
			# 矿洞默认高度 .
			var _mineHeight := 260.0 * _mineScale
			# 矿洞默认宽度 .
			var _mineWidth := 351.0 * _mineScale
			if _mineExplicit is Vector2 and (_mineExplicit as Vector2).x > 0.0 and (_mineExplicit as Vector2).y > 0.0:
				_mineWidth = (_mineExplicit as Vector2).x
				_mineHeight = (_mineExplicit as Vector2).y
			elif _mineTexture != null and _mineTexture.get_height() > 0:
				_mineWidth = _mineHeight * float(_mineTexture.get_width()) / float(_mineTexture.get_height())
			# 把矿洞的路径,贴图,尺寸和落影写回规格 .
			_spec["path"] = _minePath
			_spec["texture"] = _mineTexture
			_spec["size"] = Vector2(_mineWidth, _mineHeight)
			_spec["shadow"] = Vector2(minf(_mineWidth * 0.55, 190.0), maxf(14.0, _mineHeight * 0.10))
			# 矿洞资源对应的徽标图标 .
			var _mineIcon := ResourceIcon(str(obj.get("resource", "")))
			_spec["key"] = StringName("mine:" + _mineIcon)
			_spec["badge"] = {"icon": _mineIcon, "size": Vector2(30, 30), "at": Vector2(_mineWidth * 0.5 - 15.0, 0.0)}
		"resource":
			# 资源名 .
			var _resource := str(obj.get("resource", ""))
			# 采集节点的默认编号 .
			var _gatherId := ""
			if gatherNodes != null:
				if _resource == "herb":
					_gatherId = gatherNodes.DefaultId("herb")
				elif _resource == "sawmill":
					_gatherId = gatherNodes.DefaultId("wood")
			# 查资源对应的采集节点定义 .
			var _gatherDef: Dictionary = gatherNodes.Node(_gatherId) if gatherNodes != null and not _gatherId.is_empty() else {}
			if not _gatherDef.is_empty():
				# 采集物立绘路径 .
				var _path := str(_gatherDef.get("sprite", ""))
				# 加载采集物立绘贴图 .
				var _texture: Texture2D = textureLoader.call(_path)
				texturePaths[_path] = true
				# 采集物立绘尺寸 .
				var _size := Vector2(float(_gatherDef.get("artWidth", 120.0)), float(_gatherDef.get("artHeight", 120.0)))
				if _texture != null and _texture.get_height() > 0 and (float(_gatherDef.get("artWidth", 0.0)) <= 0.0 or float(_gatherDef.get("artHeight", 0.0)) <= 0.0):
					_size.x = _size.y * float(_texture.get_width()) / float(_texture.get_height())
				# 采集物绘制矩形 .
				var _drawn: Rect2 = fitTexture.call(_size, _texture, Vector2.ZERO)
				# 采集物立绘偏移 .
				var _artShift := Vector2(float(_gatherDef.get("artOffsetX", 0.0)), float(_gatherDef.get("artOffsetY", 0.0)))
				_spec["key"] = StringName("gather:" + _gatherId)
				_spec["path"] = _path
				_spec["texture"] = _texture
				_spec["size"] = _size
				_spec["drawn"] = _drawn
				_spec["artShift"] = _artShift
				_spec["shadow"] = Vector2(minf(_size.x * 0.45, 90.0), maxf(8.0, _size.y * 0.08))
			else:
				# 资源对应的徽标图标 .
				var _resIcon := ResourceIcon(_resource)
				_spec["key"] = StringName("badge:" + _resIcon)
				_spec["size"] = Vector2(64, 64)
				_spec["badge"] = {"icon": _resIcon, "size": Vector2(48, 48), "at": Vector2(8, 8)}
		"chest":
			_spec["key"] = &"badge:treasure-map"
			_spec["size"] = Vector2(58, 58)
			_spec["badge"] = {"icon": "treasure-map", "size": Vector2(42, 42), "at": Vector2(8, 8)}
		"mountain", "rock":
			# 四档山石的默认立绘,显示尺寸和落影都在交互形状表的山石配置里,
			# 编辑器画布预览与运行时出规格共用同一份,手画的红格才对得上画面 .
			# 场景物体表里换了图或填了立绘尺寸,这里跟着走 .
			var _massVariant := str(obj.get("variant", "big" if _objectType == "mountain" else "one"))
			# 山石在交互形状表里的配置键 .
			var _massKeyStr := INTERACT_SHAPES.MassKey(_objectType, _massVariant)
			_artKey = _massKeyStr
			# 山石配置项 .
			var _massEntry: Dictionary = INTERACT_SHAPES.MassArt(_massKeyStr)
			# 山石立绘路径 .
			var _massPath := str(artOverrides.get(_massKeyStr, ""))
			if _massPath.is_empty():
				_massPath = str(_massEntry.get("art", ""))
			# 加载山石立绘贴图 .
			var _massTexture: Texture2D = textureLoader.call(_massPath)
			texturePaths[_massPath] = true
			# 山石默认尺寸 .
			var _massSize: Vector2 = _massEntry.get("size", Vector2(120, 120))
			# 山石默认落影尺寸 .
			var _massShadow: Vector2 = _massEntry.get("shadow", Vector2(60, 16))
			# 数据表手填的山石尺寸 .
			var _massExplicit: Variant = artSizes.get(_massKeyStr)
			if _massExplicit is Vector2 and (_massExplicit as Vector2).x > 0.0 \
					and (_massExplicit as Vector2).y > 0.0:
				# 落影按倍数跟着走,改尺寸不会把影子留在原比例.
				_massShadow = _massShadow * Vector2(
					(_massExplicit as Vector2).x / _massSize.x,
					(_massExplicit as Vector2).y / _massSize.y)
				_massSize = _massExplicit
			# 把山石的键,路径,贴图,尺寸和落影写回规格 .
			_spec["key"] = StringName(_massKeyStr)
			_spec["path"] = _massPath
			_spec["texture"] = _massTexture
			_spec["size"] = _massSize
			_spec["shadow"] = _massShadow
		"prop":
			# 物件变体名 .
			var _propVariant := str(obj.get("variant", ""))
			_artKey = "prop:%s" % _propVariant
			# 物件立绘覆盖路径 .
			var _propPath := str(artOverrides.get("prop:%s" % _propVariant, ""))
			if _propPath.is_empty():
				_propPath = "art/world/props/%s.webp" % _propVariant
			# 加载物件立绘贴图 .
			var _propTexture: Texture2D = textureLoader.call(_propPath)
			texturePaths[_propPath] = true
			# 建筑类物件才吃统一缩放系数 .
			var _propScale := (ADVENTURE_MODEL_DEFINE.BUILDING_ART_SCALE
				if ADVENTURE_MODEL_DEFINE.BUILDING_ART_PROPS.has(_propVariant) else 1.0)
			# 物件目标高度 .
			var _targetHeight := float(propHeights.get(_propVariant, 180.0)) * _propScale
			# 物件目标宽度,默认和高度相同 .
			var _targetWidth := _targetHeight
			# 数据表手填的物件尺寸 .
			var _propExplicit: Variant = artSizes.get("prop:%s" % _propVariant)
			if _propExplicit is Vector2 and (_propExplicit as Vector2).x > 0.0 and (_propExplicit as Vector2).y > 0.0:
				_targetWidth = (_propExplicit as Vector2).x
				_targetHeight = (_propExplicit as Vector2).y
			else:
				if _propTexture != null and _propTexture.get_height() > 0:
					_targetWidth = _targetHeight * float(_propTexture.get_width()) / float(_propTexture.get_height())
				# 宽度上限跟着系数走,否则放大到一半就被上限顶回去,等于白放.
				var _widthCap := 430.0 * _propScale
				if _targetWidth > _widthCap:
					_targetWidth = _widthCap
					if _propTexture != null and _propTexture.get_width() > 0:
						_targetHeight = _targetWidth * float(_propTexture.get_height()) / float(_propTexture.get_width())
			# 是否是礁石 .
			var _isReef := bool(obj.get("reef", false))
			_spec["key"] = StringName("prop:%s:%s" % [_propVariant, "reef" if _isReef else "land"])
			_spec["path"] = _propPath
			_spec["texture"] = _propTexture
			_spec["size"] = Vector2(_targetWidth, _targetHeight)
			if _isReef:
				_spec["ringTexture"] = ReefRingTexture(_propTexture)
			else:
				_spec["shadow"] = Vector2(minf(_targetWidth * 0.6, 190.0), maxf(12.0, _targetHeight * 0.10))
			# 只有树和灌木跟风摆;房子,石头,牌坊这些不动产不跟着动.
			if _propVariant.begins_with("tree") or _propVariant in ["bushClump", "bushCluster", "shrubs"]:
				_spec["sway"] = _targetHeight * WIND_SWAY_RATIO
			# 少数树种的立绘天生是斜的,按树干落地点回正一点(见 ART TILT FIX).
			ApplyArtTilt(_spec, _propVariant)
		"cave":
			# 洞（副本FB）入口: 外观可以是任何图, 立绘/尺寸/偏移由数据编辑器「副本」表决定
			var _caveVariant := str(obj.get("variant", ""))
			_artKey = "cave:%s" % _caveVariant
			# 副本表里选的立绘优先, 没选退回默认路径
			var _cavePath := str(artOverrides.get(_artKey, ""))
			if _cavePath.is_empty():
				_cavePath = INTERACT_SHAPES.DefaultArt(_artKey)
			# 加载洞立绘贴图
			var _caveTexture: Texture2D = textureLoader.call(_cavePath)
			texturePaths[_cavePath] = true
			# 与数据编辑器交互画布同一套默认尺寸和缩放系数
			var _caveScale := ADVENTURE_MODEL_DEFINE.BUILDING_ART_SCALE
			var _caveHeight := 260.0 * _caveScale
			var _caveWidth := _caveHeight
			# 数据表手填的立绘尺寸
			var _caveExplicit: Variant = artSizes.get(_artKey)
			if _caveExplicit is Vector2 and (_caveExplicit as Vector2).x > 0.0 \
					and (_caveExplicit as Vector2).y > 0.0:
				_caveWidth = (_caveExplicit as Vector2).x
				_caveHeight = (_caveExplicit as Vector2).y
			else:
				if _caveTexture != null and _caveTexture.get_height() > 0:
					_caveWidth = _caveHeight * float(_caveTexture.get_width()) / float(_caveTexture.get_height())
				var _caveWidthCap := 430.0 * _caveScale
				if _caveWidth > _caveWidthCap:
					_caveWidth = _caveWidthCap
					if _caveTexture != null and _caveTexture.get_width() > 0:
						_caveHeight = _caveWidth * float(_caveTexture.get_height()) / float(_caveTexture.get_width())
			_spec["key"] = StringName("cave:%s" % _caveVariant)
			_spec["path"] = _cavePath
			_spec["texture"] = _caveTexture
			_spec["size"] = Vector2(_caveWidth, _caveHeight)
			_spec["shadow"] = Vector2(minf(_caveWidth * 0.6, 190.0), maxf(12.0, _caveHeight * 0.10))
		_:
			_spec["key"] = &"badge:compass"
			_spec["badge"] = {"icon": "compass", "size": Vector2(38, 38), "at": Vector2(7, 7)}
	# 立绘文件缺失不静默,留一个可见占位徽标(有障碍的物件必须看得见),并只警告一次方便补图.
	# 全类型统一兜底--建筑/城/矿/山石新换图挂了都走这里,不依赖任何单件白名单.
	if _spec["texture"] == null and not str(_spec.get("path", "")).is_empty() \
			and (_spec.get("badge", {}) as Dictionary).is_empty():
		# 缺失立绘的路径 .
		var _missingPath := str(_spec["path"])
		if not missingArtWarned.has(_missingPath):
			missingArtWarned[_missingPath] = true
			push_warning("物件立绘缺失：%s" % _missingPath)
		# 规格尺寸,用于摆占位徽标 .
		var _specSize: Vector2 = _spec["size"]
		_spec["path"] = ""
		_spec["badge"] = {"icon": "compass", "size": Vector2(40, 40),
			"at": Vector2(maxf(0.0, _specSize.x * 0.5 - 20.0), maxf(0.0, _specSize.y - 44.0))}
	_spec["drawn"] = fitTexture.call(_spec["size"], _spec["texture"], Vector2.ZERO)
	# 可见底边对齐,贴图底下那几行全透明不算画面,按框底边锚会把立绘顶得浮在格子上方.
	# 这里把绘制矩形和 Sprite 一起下移"透明底边"那截,看得见的底边才压在格心;
	# 编辑器画布用同一份 InteractShapes.VisibleBottomRatio,手画的占格两边都对得上.
	_spec["artShift"] = Vector2.ZERO
	if _spec["texture"] != null and _spec["drawn"].size.y > 0.0:
		# 底部透明边换算成绘制矩形的像素高度 .
		var _padY: float = INTERACT_SHAPES.VisibleBottomRatio(_spec["texture"]) * float(_spec["drawn"].size.y)
		_spec["artShift"] = Vector2(0.0, _padY)
		if not _artKey.is_empty():
			# 表里手填的"立绘偏移 X/Y",只有填了值的那一行才多挪,别的物件位移仍是 0.
			_spec["artShift"] += artOffsets.get(_artKey, Vector2.ZERO)
		_spec["drawn"] = Rect2(_spec["drawn"].position + _spec["artShift"], _spec["drawn"].size)
	# 可选的浪花环纹理 .
	var _ringTexture: Variant = _spec.get("ringTexture")
	if _ringTexture != null and _spec["drawn"].size.x > 0.0:
		# 贴图原始尺寸 .
		var _texSize: Vector2 = _spec["texture"].get_size()
		# 贴图像素到绘制矩形的缩放比例 .
		var _unit: float = _spec["drawn"].size.x / _texSize.x
		# 浪花四周留白向量 .
		var _pad := Vector2(REEF_RING_PAD, REEF_RING_PAD)
		_spec["ringRect"] = Rect2(_spec["drawn"].position - _pad * _unit, (_texSize + _pad * 2.0) * _unit)
	return _spec


# 物件立绘在 map root 像素空间的矩形(底边贴锚点格中心,按实际显示尺寸) .
func ArtRectOf(obj: Dictionary) -> Rect2:
	# 物件所在格子 .
	var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	if _cell.x < 0 or _cell.y < 0:
		return Rect2()
	# 根据物件数据生成规格 .
	var _spec := ObjectSpec(obj)
	# 立绘绘制矩形 .
	var _drawn: Rect2 = _spec.get("drawn", Rect2())
	if _drawn.size.x <= 0.0 or _drawn.size.y <= 0.0:
		return Rect2()
	# 物件在画布上的落脚位置 .
	var _pos := WORLD_LOGIC.ObjectPos(_cell, _spec.get("size", Vector2.ZERO),
		str(_spec.get("type", "")), MapH, tile)
	return Rect2(_pos + _drawn.position, _drawn.size)


# 森林树的立绘矩形,交互气泡挂在树冠顶上用(森林树没有仓库物件,按树格取 spec) .
func ForestTreeArtRect(cell: Vector2i) -> Rect2:
	# 在该格规格里查找树 .
	for _raw in specs.get(cell, []):
		if not (_raw is Dictionary):
			continue
		# 当前规格 .
		var _spec: Dictionary = _raw
		if str(_spec.get("type", "")) != "tree":
			continue
		# 树的绘制矩形 .
		var _drawn: Rect2 = _spec.get("drawn", Rect2())
		if _drawn.size.x <= 0.0 or _drawn.size.y <= 0.0:
			return Rect2()
		# 树在画布上的落脚位置 .
		var _pos := WORLD_LOGIC.ObjectPos(cell, _spec.get("size", Vector2.ZERO),
			"tree", MapH, tile)
		return Rect2(_pos + _drawn.position, _drawn.size)
	return Rect2()


# 立绘在 token 里的格心锚点,drawn 已按"可见底边"下移过,锚点要减回那截透明边, 否则占地采样会跟着整张图一起往下偏 .
func ArtAnchorLocal(drawn: Rect2, texture: Texture2D) -> Vector2:
	# 立绘底部透明边的高度 .
	var _pad := INTERACT_SHAPES.VisibleBottomRatio(texture) * drawn.size.y
	return Vector2(drawn.position.x + drawn.size.x * 0.5,
		drawn.position.y + drawn.size.y - _pad)


# 计算物件占用的格偏移列表 .
func ObjectFootprint(obj: Dictionary, spec: Dictionary) -> Array:
	# 物件类型 .
	var _type := str(obj.get("type", ""))
	# 编辑器里手画过障碍的物件,占地就是手画的那几格(空数组为不额外封,锚点仍按旧规则);
	# 只设了交互点,没画障碍的,继续走原来的自动占地.
	# 注意,立绘采样要等贴图就绪, 装载期拿不到纹理会算出空占地导致穿房, 所以建筑也先用手画格.
	if not interactShapes.is_empty():
		# 物件在交互形状表里的键 .
		var _key := INTERACT_SHAPES.KeyOf(obj)
		# 该物件的手动交互形状 .
		var _shape := INTERACT_SHAPES.ShapeOf(interactShapes, _key)
		if INTERACT_SHAPES.HasBlocked(_shape):
			return INTERACT_SHAPES.BlockedOf(_shape)
	# 物件变体名 .
	var _variant := str(obj.get("variant", ""))
	# "建筑"只认数据,建筑表里的行都算(新加变体自动生效),
	# 表里没有时退回旧白名单,测试夹具/无表环境行为不变.
	var _isBuilding := _type == "town" or _type == "cave" or (_type == "prop" \
		and (INTERACT_SHAPES.IsBuildingKey(interactShapes, INTERACT_SHAPES.KeyOf(obj))
			or ADVENTURE_MODEL_DEFINE.BUILDING_PROPS.has(_variant)))
	# 山体/大石,整张立绘都是障碍;只封锚点格的话,人能走到山体画面上(看起来像穿过山).
	if _type == "mountain" or _type == "rock":
		return MassFootprint(spec)
	# 矿洞,立绘盖住的格全封,但锚点格是门洞前的空地(门洞画在上一排),不封.
	# 只封锚点正好反了,门口空地变红走不上去,矿洞山体画面却能穿过去.
	if _type == "mine":
		return MineFootprint(spec)
	# 瞭望塔和房子走同一套贴地带采样,原来手写左一格和上一格,放大后与画面对不上,
	# 画面上真站得住的塔基没封,人能从塔台里走进去,没画东西的那格反倒白封一格 .
	var _isTower := _type == "prop" and _variant == "watchtower"
	if not _isBuilding and not _isTower:
		return []
	# 立绘贴图 .
	var _texture: Texture2D = spec.get("texture")
	if _texture == null:
		return []
	# 用贴图实例编号做占地缓存键 .
	var _key := _texture.get_instance_id()
	if buildingFootprints.has(_key):
		return buildingFootprints[_key]
	# 立绘绘制矩形 .
	var _drawn: Rect2 = spec.get("drawn", Rect2())
	# 由贴地带采样算出的占地偏移 .
	var _offsets := ContactFootprint(_texture, _drawn)
	# 房子和城镇主楼的锚点格(自己脚下那格)强制封,立绘底边留透明边时,那一格可能
	# 刚好低于覆盖率线。整格都没墨的不封，那是画出来的空地（透明就能走）。
	var _anchorLocal := ArtAnchorLocal(_drawn, _texture)
	if _isBuilding and not _offsets.has(Vector2i.ZERO) and CellHasInk(_texture, _drawn, _anchorLocal, 0, 0):
		_offsets.append(Vector2i.ZERO)
	# 瞭望塔的锚点格与门缝格就是那道门,永远留成可走.
	if _isTower:
		_offsets.erase(Vector2i.ZERO)
		_offsets.erase(ADVENTURE_MODEL_DEFINE.WATCHTOWER_PASSAGE)
	buildingFootprints[_key] = _offsets
	return _offsets


# 建筑占地等于立绘落地那条接触带盖住的格子。立绘是 2.5D 透视图，屋顶，屋檐和墙身都画在落地点的上方，直接按屏幕像素算占地会把房子外侧的空地圈进来。
func ContactFootprint(texture: Texture2D, drawn: Rect2) -> Array:
	if drawn.size.x <= 0.0 or drawn.size.y <= 0.0:
		return [Vector2i.ZERO]
	# 读取贴图图像 .
	var _image := texture.get_image()
	if _image == null or _image.is_empty():
		return [Vector2i.ZERO]
	# 读取贴图图像时有的贴图类型会返回内部引用,别原地 resize 把贴图改了 .
	_image = _image.duplicate()
	if _image.is_compressed():
		_image.decompress()
	# 与视图遮挡采样同一张 96x96 缩略图,分辨率够定占地边界,又不用把大图常驻.
	_image.resize(FOOTPRINT_MASK, FOOTPRINT_MASK, Image.INTERPOLATE_BILINEAR)
	if _image.get_format() != Image.FORMAT_RGBA8:
		_image.convert(Image.FORMAT_RGBA8)
	# 缩略图的像素数据 .
	var _data := _image.get_data()
	# 逐列落地线,ground 表示最底不透明像素的 y, run 表示它往上连续多厚(缩略图坐标) .
	var _ground := PackedInt32Array()
	_ground.resize(FOOTPRINT_MASK)
	_ground.fill(-1)
	# 每列从底部往上连续不透明的厚度 .
	var _run := PackedInt32Array()
	_run.resize(FOOTPRINT_MASK)
	_run.fill(0)
	# 全图最低的底部行号 .
	var _lowest := -1
	# 逐列统计底部轮廓 .
	for _x in range(FOOTPRINT_MASK):
		# 从缩略图底部往上找的扫描行 .
		var _y := FOOTPRINT_MASK - 1
		while _y >= 0 and _data[(_y * FOOTPRINT_MASK + _x) * 4 + 3] <= 127:
			_y -= 1
		if _y < 0:
			continue
		# 当前列最低的不透明行 .
		var _bottom := _y
		while _y >= 0 and _data[(_y * FOOTPRINT_MASK + _x) * 4 + 3] > 127:
			_y -= 1
		_ground[_x] = _bottom
		_run[_x] = _bottom - _y
		_lowest = maxi(_lowest, _bottom)
	if _lowest < 0:
		return [Vector2i.ZERO]
	# 绘制高度换算到缩略图高度的比例 .
	var _scaleY := float(FOOTPRINT_MASK) / drawn.size.y
	# 贴地带厚度,换算成缩略图行数 .
	var _band := FOOTPRINT_BAND_TILES * tileH * _scaleY
	# 允许的底部高度偏差,换算成缩略图行数 .
	var _tolerance := FOOTPRINT_GROUND_TOL_TILES * tileH * _scaleY
	# 实心底部的最小厚度,换算成缩略图行数 .
	var _minRun := FOOTPRINT_MIN_RUN_TILES * tileH * _scaleY
	# 格心锚点在绘制矩形里的位置 .
	var _anchorLocal := ArtAnchorLocal(drawn, texture)
	# 命中占地的格子偏移 .
	var _offsets: Array = []
	# 在采样半径内逐行试格 .
	for _dy in range(-FOOTPRINT_SCAN_RADIUS, FOOTPRINT_SCAN_RADIUS + 1):
		# 在采样半径内逐列试格 .
		for _dx in range(-FOOTPRINT_SCAN_RADIUS, FOOTPRINT_SCAN_RADIUS + 1):
			# 落在立绘不透明处的采样点数 .
			var _hits := 0
			# 落在格子菱形内的采样点总数 .
			var _total := 0
			# 按采样网格逐行取点 .
			for _iy in range(FOOTPRINT_SAMPLE_GRID):
				# 按采样网格逐列取点 .
				for _ix in range(FOOTPRINT_SAMPLE_GRID):
					# 采样点在格子横向上的位置,范围负1 到 1 .
					var _ox := -1.0 + 2.0 * (float(_ix) + 0.5) / float(FOOTPRINT_SAMPLE_GRID)
					# 采样点在格子纵向上的位置,范围负1 到 1 .
					var _oy := -1.0 + 2.0 * (float(_iy) + 0.5) / float(FOOTPRINT_SAMPLE_GRID)
					if absf(_ox) + absf(_oy) > 1.0:
						continue
					_total += 1
					# 采样点在绘制矩形坐标系里的位置 .
					var _local := _anchorLocal + Vector2(
						float(_dx - _dy) * tileW * 0.5 + _ox * tileW * 0.5,
						float(_dx + _dy) * tileH * 0.5 + _oy * tileH * 0.5)
					# 采样点换算到缩略图的横向坐标 .
					var _fx := (_local.x - drawn.position.x) / drawn.size.x * float(FOOTPRINT_MASK)
					# 采样点换算到缩略图的纵向坐标 .
					var _fy := (_local.y - drawn.position.y) / drawn.size.y * float(FOOTPRINT_MASK)
					# 缩略图横向下标 .
					var _tx := int(_fx)
					# 缩略图纵向下标 .
					var _ty := int(_fy)
					if _tx < 0 or _ty < 0 or _tx >= FOOTPRINT_MASK or _ty >= FOOTPRINT_MASK:
						continue
					# 当前列底部行号 .
					var _baseY := _ground[_tx]
					if _baseY < 0 or _baseY < _lowest - int(_tolerance):
						continue
					if _run[_tx] < int(_minRun):
						continue
					# 采样点必须落在底部接触带内才计为命中 .
					if _fy < float(_baseY) - _band or _fy > float(_baseY) + 1.0:
						continue
					if _data[(_ty * FOOTPRINT_MASK + _tx) * 4 + 3] > 127:
						_hits += 1
			if _total > 0 and float(_hits) / float(_total) >= FOOTPRINT_COVER:
				_offsets.append(Vector2i(_dx, _dy))
	return _offsets


# 这一格菱形里有没有一点不透明像素(不限高度),整格透明的就是画出来的空地 .
func CellHasInk(texture: Texture2D, drawn: Rect2, anchorLocal: Vector2, dx: int, dy: int) -> bool:
	# 读取贴图图像 .
	var _image := texture.get_image()
	if _image == null or _image.is_empty():
		return false
	_image = _image.duplicate()
	if _image.is_compressed():
		_image.decompress()
	_image.resize(FOOTPRINT_MASK, FOOTPRINT_MASK, Image.INTERPOLATE_BILINEAR)
	if _image.get_format() != Image.FORMAT_RGBA8:
		_image.convert(Image.FORMAT_RGBA8)
	# 缩略图的像素数据 .
	var _data := _image.get_data()
	# 按采样网格逐行取点 .
	for _iy in range(FOOTPRINT_SAMPLE_GRID):
		# 按采样网格逐列取点 .
		for _ix in range(FOOTPRINT_SAMPLE_GRID):
			# 采样点在格子横向上的位置,范围负1 到 1 .
			var _ox := -1.0 + 2.0 * (float(_ix) + 0.5) / float(FOOTPRINT_SAMPLE_GRID)
			# 采样点在格子纵向上的位置,范围负1 到 1 .
			var _oy := -1.0 + 2.0 * (float(_iy) + 0.5) / float(FOOTPRINT_SAMPLE_GRID)
			if absf(_ox) + absf(_oy) > 1.0:
				continue
			# 采样点在绘制矩形坐标系里的位置 .
			var _local := anchorLocal + Vector2(
				float(dx - dy) * tileW * 0.5 + _ox * tileW * 0.5,
				float(dx + dy) * tileH * 0.5 + _oy * tileH * 0.5)
			# 采样点换算到缩略图的横向坐标并取整 .
			var _tx := int((_local.x - drawn.position.x) / drawn.size.x * float(FOOTPRINT_MASK))
			# 采样点换算到缩略图的纵向坐标并取整 .
			var _ty := int((_local.y - drawn.position.y) / drawn.size.y * float(FOOTPRINT_MASK))
			if _tx < 0 or _ty < 0 or _tx >= FOOTPRINT_MASK or _ty >= FOOTPRINT_MASK:
				continue
			if _data[(_ty * FOOTPRINT_MASK + _tx) * 4 + 3] > 127:
				return true
	return false


# 山/石立绘盖住的格子,整张图按格子菱形做 alpha 覆盖率采样 .
func MassFootprint(spec: Dictionary) -> Array:
	# 山石立绘贴图 .
	var _texture: Texture2D = spec.get("texture")
	if _texture == null:
		return [Vector2i.ZERO]
	# 山石绘制矩形 .
	var _drawn: Rect2 = spec.get("drawn", Rect2())
	# 用贴图实例编号做占地缓存键 .
	var _key := _texture.get_instance_id()
	if massFootprints.has(_key):
		return massFootprints[_key]
	# 山石占地偏移,锚点格默认占上 .
	var _offsets: Array = [Vector2i.ZERO]
	# 格心锚点在绘制矩形里的位置 .
	var _anchorLocal := ArtAnchorLocal(_drawn, _texture)
	# 格心落在立绘里才算山,红格贴着立绘本身,不往外留缓冲(用户要求"人要紧贴山体").
	var _probes: Array = [Vector2(0.0, 0.0), Vector2(0.23, 0.0), Vector2(-0.23, 0.0), Vector2(0.0, 0.23), Vector2(0.0, -0.23)]
	# 逐行试山石周围的格子 .
	for _dy in range(-4, 2):
		# 逐列试山石周围的格子 .
		for _dx in range(-4, 2):
			if _dx == 0 and _dy == 0:
				continue
			# 透明采样命中的采样点数量。
			var _hits := 0
			# 格心采样点是否命中。
			var _centerHit := false
			# 逐个采样点检查透明度。
			for _probeIndex in _probes.size():
				# 当前采样点在格子里的偏移比例。
				var _probe: Vector2 = _probes[_probeIndex]
				# 采样点在绘制矩形坐标系里的位置。
				var _local := _anchorLocal + Vector2(float(_dx - _dy) * tileW * 0.5, float(_dx + _dy) * tileH * 0.5)
				_local += Vector2(_probe.x * tileW * 0.5, _probe.y * tileH * 0.5)
				if AlphaAt.call(_texture, _drawn, _local) > 0.5:
					_hits += 1
					if _probeIndex == 0:
						# 格心采样点命中，并且至少三个采样点命中，才算山石占这一格。
						_centerHit = true
			if _centerHit and _hits >= 3:
				_offsets.append(Vector2i(_dx, _dy))
	massFootprints[_key] = _offsets
	return _offsets


# 矿洞占格,锚点格(矿洞本体/门洞)必须封死,山体立绘盖住的格也封 .
func MineFootprint(spec: Dictionary) -> Array:
	# 先取山石覆盖的格子 .
	var _offsets: Array = MassFootprint(spec)
	if _offsets.is_empty():
		return [Vector2i.ZERO]
	return _offsets


# 确保对象池已注册这个键 .
func EnsurePoolKey(key: StringName) -> void:
	if poolKeys.has(key):
		return
	poolKeys[key] = true
	# 取对象池管理器 .
	var _pool = Pool()
	if _pool != null:
		# prewarm为0,不在注册时一次性新建一批 token(旧行为会把整批新节点塞进同一帧并挂到 Kernel 下).
		# 改为首次 Acquire 时懒建,创建量摊到实际挂载的帧里,由 TickStreamJob 的微秒预算兜住.
		# 树仍走 WarmTreeTemplates 显式预热(Acquire到Release 落到正确类型组).
		_pool.RegisterFactory(key, MakePooledToken, 0, POOL_RESIDENT, POOL_TTL)


# 取对象池管理器 .
func Pool():
	return poolManager


# 创建对象池使用的棋子节点 .
func MakePooledToken() -> Node:
	# 新建棋子控制节点 .
	var _token := Control.new()
	_token.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 新建底部落影节点 .
	var _shadow := TextureRect.new()
	_shadow.name = "Shadow"
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow.z_as_relative = false
	_shadow.z_index = 0
	_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shadow.stretch_mode = TextureRect.STRETCH_SCALE
	_shadow.texture = softShadowTexture.call()
	_token.add_child(_shadow)
	# 新建立绘图节点 .
	var _sprite := TextureRect.new()
	_sprite.name = "Sprite"
	_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_token.add_child(_sprite)
	return _token


# 把规格应用到棋子节点上 .
func ApplyToken(token: Control, spec: Dictionary, cell := Vector2i(-1, -1)) -> void:
	# 棋子尺寸 .
	var _size: Vector2 = spec.get("size", Vector2(52, 52))
	token.size = _size
	# 池里复用的 token 可能带着上一件的高亮/灾害颜色,挂新物件时先回到纯白,
	# 迷雾淡入和遮挡只改 alpha,由视图遮挡更新处理,不会碰 RGB .
	token.modulate = Color(1.0, 1.0, 1.0, token.modulate.a)
	# 取棋子的落影子节点 .
	var _shadow := token.get_node_or_null("Shadow") as TextureRect
	if _shadow != null:
		# 落影尺寸 .
		var _shadowSize: Vector2 = spec.get("shadow", Vector2.ZERO)
		_shadow.visible = _shadowSize != Vector2.ZERO
		if _shadow.visible:
			_shadow.size = _shadowSize
			_shadow.position = Vector2((_size.x - _shadowSize.x) * 0.5, _size.y - _shadowSize.y - 2.0)
	# 取棋子的浪花环子节点 .
	var _ring := token.get_node_or_null("Ring") as TextureRect
	# 浪花环纹理 .
	var _ringTexture: Texture2D = spec.get("ringTexture")
	if _ring == null and _ringTexture != null:
		_ring = TextureRect.new()
		_ring.name = "Ring"
		_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_ring.stretch_mode = TextureRect.STRETCH_SCALE
		token.add_child(_ring)
		token.move_child(_ring, 1)
	# 根据规格决定浪花环是否显示 .
	if _ring != null:
		_ring.visible = _ringTexture != null
		if _ring.visible:
			# 浪花环的绘制矩形 .
			var _ringRect: Rect2 = spec.get("ringRect", Rect2(Vector2.ZERO, _size))
			_ring.texture = _ringTexture
			_ring.position = _ringRect.position
			_ring.size = _ringRect.size
	# 取棋子的立绘子节点 .
	var _sprite := token.get_node_or_null("Sprite") as TextureRect
	if _sprite != null:
		# 立绘路径 .
		var _spritePath := str(spec.get("path", ""))
		_sprite.visible = not _spritePath.is_empty()
		if _sprite.visible:
			_sprite.size = _size
			# 只有立绘要偏移,token 的框和影子还留在格心,落影正好压在看得见的底边上.
			_sprite.position = spec.get("artShift", Vector2.ZERO)
			_sprite.texture = spec.get("texture")
			# 立绘回正,绕树干落地点转.转 0 时必须把轴心复位,否则池里复用会带着上一棵的轴心.
			var _artRotation := float(spec.get("artRotation", 0.0))
			_sprite.rotation = _artRotation
			if is_zero_approx(_artRotation):
				_sprite.pivot_offset = Vector2.ZERO
			else:
				_sprite.pivot_offset = Vector2(_size.x * float(spec.get("artPivotX", 0.5)), _size.y)
			_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if bool(spec.get("nearest", false)) else CanvasItem.TEXTURE_FILTER_LINEAR
			# 风摆幅度 .
			var _sway := float(spec.get("sway", 0.0))
			# 树/灌木共享同一份风摆材质,范围,档位,逐树相位差异都在 shader 内处理.
			if _sway > 0.0:
				token.set_meta("windSway", _sway)
			else:
				token.remove_meta("windSway")
			# 是否给这个棋子挂风摆材质 .
			var _useWind := _sway > 0.0 and windMaterial != null and IsCellInWind(cell)
			if _useWind:
				_sprite.material = windMaterial
			else:
				_sprite.material = null
	# 徽标配置 .
	var _badgeDef: Dictionary = spec.get("badge", {})
	# 取棋子的徽标子节点 .
	var _badge := token.get_node_or_null("Badge") as Panel
	if _badge == null and not _badgeDef.is_empty():
		_badge = Panel.new()
		_badge.name = "Badge"
		_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# 新建徽标底框样式 .
		var _style := StyleBoxFlat.new()
		_style.bg_color = Color(0.07, 0.08, 0.10, 0.9)
		_style.border_color = Color(0.85, 0.72, 0.45, 0.95)
		_style.set_border_width_all(2)
		_badge.add_theme_stylebox_override("panel", _style)
		# 新建徽标图标节点 .
		var _newIcon := TextureRect.new()
		_newIcon.name = "Icon"
		_newIcon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_newIcon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_newIcon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_badge.add_child(_newIcon)
		token.add_child(_badge)
	# 根据徽标配置决定徽标是否显示 .
	if _badge != null:
		_badge.visible = not _badgeDef.is_empty()
		if _badge.visible:
			# 徽标尺寸 .
			var _badgeSize: Vector2 = _badgeDef.get("size", Vector2(30, 30))
			_badge.size = _badgeSize
			_badge.position = _badgeDef.get("at", Vector2.ZERO)
			# 取徽标底框样式 .
			var _style := _badge.get_theme_stylebox("panel") as StyleBoxFlat
			if _style != null:
				_style.set_corner_radius_all(int(_badgeSize.x * 0.5))
			# 取徽标图标子节点 .
			var _icon := _badge.get_node_or_null("Icon") as TextureRect
			if _icon != null:
				_icon.position = _badgeSize * 0.18
				_icon.size = _badgeSize * 0.64
				_icon.texture = iconLoader.call(str(_badgeDef.get("icon", "compass")))
	# 规格里的贴图 .
	var _texture: Texture2D = spec.get("texture")
	if _texture != null:
		token.set_meta("tex", _texture)
		token.set_meta("drawnRect", spec.get("drawn", fitTexture.call(_size, _texture, Vector2.ZERO)))
	else:
		if token.has_meta("tex"):
			token.remove_meta("tex")
		if token.has_meta("drawnRect"):
			token.remove_meta("drawnRect")


# 当前还有没有要处理的换窗差集。测试或视图会等它跑完再断言。
func IsStreaming() -> bool:
	return not streamJob.is_empty()


# 镜头移动时同步 MapRoot 画布原点,shader 用它把画布坐标还原成稳定的地图内坐标 .
func SyncWindMapOrigin() -> void:
	if windMaterial == null or MapRoot == null:
		return
	# 取 MapRoot 画布原点的屏幕坐标 .
	var _origin := MapRoot.get_global_transform_with_canvas().origin
	if _origin == windMapOrigin:
		return
	windMapOrigin = _origin
	windMaterial.set_shader_parameter("mapOrigin", _origin)


# 按当前镜头刷新流式铺开范围 .
func UpdateStreaming(force := false) -> void:
	if map.is_empty() or MapRoot == null or MapClip == null:
		return
	SyncWindMapOrigin()
	# 当前镜头能看到并外扩边距后的格子矩形 .
	var _rect := WORLD_LOGIC.VisibleCellRect(
		MapRoot.position, MapClip.size, MapW, MapH, tile, CameraZoom, viewMargin)
	if _rect != streamRect:
		# 目标矩形变了,按"当前已铺开 vs 新矩形"重算差集,交给分帧消化.
		BuildStreamJob(_rect)
	elif streamJob.is_empty():
		if not force:
			return
		# 强制刷新但矩形没变（装载，揭雾，灾害结算后）：整块矩形把缺的格补一遍。重复调用不会重复补。
		BuildStreamJob(_rect)
	TickStreamJob()


# 算换窗差集,要收的格(已铺开但不在新矩形里)加 要挂的格(在新矩形里但还没铺开) .
func BuildStreamJob(rect: Rect2i) -> void:
	# 要收起的格子队列 .
	var _releaseQueue: Array = []
	# 找出已经铺开但不在新矩形里的格子 .
	for _rawCell in streamCells.keys():
		if not rect.has_point(_rawCell):
			_releaseQueue.append(_rawCell)
	# 要挂起的格子队列 .
	var _acquireQueue: Array = []
	# 逐行扫描新矩形 .
	for _y in range(rect.position.y, rect.position.y + rect.size.y):
		# 逐列扫描新矩形 .
		for _x in range(rect.position.x, rect.position.x + rect.size.x):
			# 当前扫描到的格子 .
			var _cell := Vector2i(_x, _y)
			if not streamCells.has(_cell):
				_acquireQueue.append(_cell)
	# 新矩形的中心格,用于按远近排序 .
	var _center := rect.position + rect.size / 2
	# 按环距分桶代替全量 sort custom,几千格排序是换窗尖峰的大头;
	# 桶键倒序入栈，pop_back 先取近处，保持"屏幕中心先铺好"的原意。
	var _buckets: Dictionary = {}
	# 按到中心的环距给待挂格子分桶 .
	for _rawCell in _acquireQueue:
		# 当前待挂格子 .
		var _cell: Vector2i = _rawCell
		# 当前格到中心的环距 .
		var _ring := maxi(absi(_cell.x - _center.x), absi(_cell.y - _center.y))
		if not _buckets.has(_ring):
			_buckets[_ring] = []
		(_buckets[_ring] as Array).append(_cell)
	# 取全部环距档位 .
	var _rings: Array = _buckets.keys()
	_rings.sort()
	_rings.reverse()
	# 按近到远排好的待挂队列 .
	var _ordered: Array = []
	# 从远处的环距开始填入队列,这样从队尾取的时候先取近处 .
	for _ring in _rings:
		_ordered.append_array(_buckets[_ring])
	_acquireQueue = _ordered
	streamRect = rect
	streamJob = {"release": _releaseQueue, "acquire": _acquireQueue, "released": []}


# 按预算推进一笔差集,先收(格子摘登记,token 回池,兜底收孤儿锚点),再挂(近处先挂) .
func TickStreamJob() -> void:
	if streamJob.is_empty():
		return
	# 取性能统计对象,用于记录耗时 .
	var _perf: Variant = Kernel.Perf
	# 本帧开始处理的时间戳 .
	var _started := Time.get_ticks_usec()
	# 本帧处理的时间上限 .
	var _deadline := _started + STREAM_SLICE_US
	# 这一帧已经还给池子的棋子列表。
	var _released: Array = streamJob["released"]
	# 待收起的格子队列 .
	var _releaseQueue: Array = streamJob["release"]
	while not _releaseQueue.is_empty() and Time.get_ticks_usec() < _deadline:
		# 取出一个待收起的格子 .
		var _cell: Vector2i = _releaseQueue.pop_back()
		streamCells.erase(_cell)
		# 该格当前挂着的棋子 .
		var _tokens: Array = cellTokens.get(_cell, [])
		if not _tokens.is_empty():
			# 把这格棋子记进已还池列表 .
			for _raw in _tokens:
				_released.append(_raw)
			ReleaseCell(_cell)
		ReleaseOrphanAnchors(_cell, _released)
	# 待挂起的格子队列 .
	var _acquireQueue: Array = streamJob["acquire"]
	# 本帧是否有格子新挂上棋子 .
	var _changed := false
	while not _acquireQueue.is_empty() and Time.get_ticks_usec() < _deadline:
		# 取出一个待挂起的格子 .
		var _cell: Vector2i = _acquireQueue.pop_back()
		if StreamAcquire(_cell):
			_changed = true
	if _perf != null:
		_perf.call("NoteSpan", "流式收挂", Time.get_ticks_usec() - _started)
	if not _releaseQueue.is_empty() or not _acquireQueue.is_empty():
		return
	streamJob = {}
	if _changed or not _released.is_empty():
		# 记录层序收尾开始时间 .
		var _orderT := Time.get_ticks_usec()
		OrderApply([], ORDER_SPAN_LIMIT + 1)
		if _perf != null:
			_perf.call("NoteSpan", "流式序", Time.get_ticks_usec() - _orderT)


# 收掉"只靠这一格撑着"的锚点 token,锚点自己不在可视矩形里,且占地范围内也没有, 别的格里还有"本格已探索或锚点已探索"的格,就该还池 .
func ReleaseOrphanAnchors(cell: Vector2i, released: Array) -> void:
	# 压着这一格的锚点列表 .
	var _anchors: Array = coverAnchors.get(cell, [])
	# 逐个检查锚点是否还需要保留 .
	for _raw in _anchors:
		# 当前锚点格 .
		var _anchor: Vector2i = _raw
		if _anchor == cell or streamCells.has(_anchor):
			continue
		if not cellTokens.has(_anchor):
			continue
		if AnchorJustified(_anchor):
			continue
		# 把该锚点的棋子记进已还池列表 .
		for _rawToken in cellTokens.get(_anchor, []):
			released.append(_rawToken)
		ReleaseCell(_anchor)


# 锚点 token 现在还需不需要挂着,占地格里还有落在可视矩形内,且本格已探索或锚点已探索的格,与挂载判据同一套 .
func AnchorJustified(anchor: Vector2i) -> bool:
	# 锚点格自己是否已经探索 .
	var _exposed: bool = FogLayer.IsExplored(anchor)
	# 再查锚点占地的每一格 .
	for _rawCell in AnchorCells(anchor):
		# 当前占地格 .
		var _cell: Vector2i = _rawCell
		if not streamCells.has(_cell):
			continue
		if _exposed or FogLayer.IsExplored(_cell):
			return true
	return false


# 单格挂 token,本格的立绘走原规则,铺开集合先记上,再判迷雾和有没有东西 .
func StreamAcquire(cell: Vector2i) -> bool:
	streamCells[cell] = true
	# 保留范围和可见范围分开处理。窗内的格一律铺开建 token，雾只决定可见。
	# AcquireCell 里按锚点是否已探索置 visible,未探索格挂着不可见的 token .
	var _mounted := false
	if not cellTokens.has(cell):
		# 懒树,这格可能是树但 spec 还没建,先现场建好再判"有没有东西".
		EnsureTreeSpec(cell)
		if specs.has(cell) or debris.has(cell):
			_mounted = AcquireCell(cell)
	# 这一格被哪些锚点压着,顺带把它们补挂上 .
	for _raw in coverAnchors.get(cell, []):
		# 当前锚点格 .
		var _anchor: Vector2i = _raw
		if _anchor == cell or cellTokens.has(_anchor):
			continue
		if AcquireCell(_anchor):
			_mounted = true
	return _mounted


# 调试 fog,把当前已挂 token 的可见性按"锚点已探索"重判一次(整图揭雾后用) .
func RefreshVisibilityAll() -> void:
	# 遍历所有已挂棋子的格子 .
	for _rawCell in cellTokens.keys():
		# 当前格子 .
		var _cell: Vector2i = _rawCell
		# 该格锚点是否已经露出 .
		var _exposed := AnchorExposed(_cell)
		# 逐个更新这格棋子的可见性 .
		for _rawToken in cellTokens[_cell]:
			# 当前棋子节点 .
			var _token := _rawToken as CanvasItem
			if _token != null:
				_token.visible = _exposed


# 揭雾翻可见,保留范围拆开后,窗内 token 多半早已挂好(看不见只是雾没揭) .
func RevealCoverTokens(cell: Vector2i) -> Array:
	# 本次新挂或新显出的棋子列表 .
	var _fresh: Array = []
	if map.is_empty() or not streamCells.has(cell):
		return _fresh
	# 先检查这一格自己 .
	var _anchors: Array = [cell]
	# 再检查压着这一格的锚点 .
	for _raw in coverAnchors.get(cell, []):
		# 当前锚点格 .
		var _anchor: Vector2i = _raw
		if _anchor != cell:
			_anchors.append(_anchor)
	# 逐个处理候选锚点 .
	for _rawAnchor in _anchors:
		# 当前锚点格 .
		var _anchor: Vector2i = _rawAnchor
		# 被台风/地震卷走的物件,覆盖索引里可能还留着旧映射,没有 spec 就不挂.
		if not specs.has(_anchor) and not debris.has(_anchor):
			continue
		if AcquireCell(_anchor):
			# 新挂上后把这格棋子都记下来 .
			for _rawToken in cellTokens.get(_anchor, []):
				_fresh.append(_rawToken)
			continue
		# 已经挂着的棋子只把隐藏的翻出来 .
		for _rawToken in cellTokens.get(_anchor, []):
			# 当前棋子节点 .
			var _token := _rawToken as Control
			if is_instance_valid(_token) and not _token.visible and AnchorExposed(_anchor):
				_token.visible = true
				_fresh.append(_token)
	return _fresh


# 迷雾整表灌回后重算已挂 token 的可见性 .
func RefreshVisibility() -> bool:
	# 本次是否有棋子从隐藏变可见 .
	var _revealedAny := false
	# 遍历所有已挂棋子的格子 .
	for _cell in cellTokens.keys():
		# 该格锚点是否应该可见 .
		var _revealed := AnchorExposed(_cell)
		# 逐个更新这格棋子的可见性 .
		for _rawToken in cellTokens[_cell]:
			# 当前棋子节点 .
			var _token := _rawToken as Control
			if _token == null or not is_instance_valid(_token):
				continue
			if _token.visible == _revealed:
				continue
			# 可见性变化后,新显出的棋子补一次遮挡透明度 .
			_token.visible = _revealed
			if _revealed:
				_revealedAny = true
				if applyTokenAlpha.is_valid():
					applyTokenAlpha.call(_token)
	return _revealedAny


# 揭雾和灾后补挂的一次层序收尾,可视矩形没动也要把新进层的 token 排进 z,UpdateStreaming 在矩形不变时直接 return,光靠它救不了当帧 .
func FlushOrder() -> void:
	if ObjectsLayer == null or not is_instance_valid(ObjectsLayer):
		return
	OrderApply([], 0)


# 挂一格 token(锚点格或台风垃圾格) .
func AcquireCell(cell: Vector2i) -> bool:
	if cellTokens.has(cell):
		return false
	# 揭雾/灾害等直调路径也要覆盖"树格 spec 还没建"(懒树).
	EnsureTreeSpec(cell)
	# 这一格要挂的规格列表 .
	var _specs: Array = specs.get(cell, [])
	# 这一格要复现的台风垃圾列表 .
	var _debris: Array = debris.get(cell, [])
	if _specs.is_empty() and _debris.is_empty():
		return false
	# 取对象池管理器 .
	var _pool = Pool()
	if _pool == null:
		return false
	# 本格新挂好的棋子列表 .
	var _tokens: Array = []
	# 逐个规格取棋子并应用 .
	for _raw in _specs:
		# 当前规格 .
		var _spec: Dictionary = _raw
		# 当前规格对应的池键 .
		var _key: StringName = _spec.get("key", &"")
		EnsurePoolKey(_key)
		# 从对象池取一个棋子节点 .
		var _token := _pool.Acquire(_key, GroupFor(_key)) as Control
		if _token == null:
			continue
		# 应用规格并把棋子摆到格心,重置变换和层序 .
		ApplyToken(_token, _spec, cell)
		_token.pivot_offset = Vector2.ZERO
		_token.rotation = 0.0
		_token.scale = Vector2.ONE
		_token.position = WORLD_LOGIC.ObjectPos(cell, _token.size, str(_spec.get("type", "")), MapH, tile)
		_token.z_index = 0
		_tokens.append(_token)
	# 台风落地留下的垃圾,谁进视野谁复现,落点/姿势都是当时存下来的.
	for _raw in _debris:
		# 当前台风垃圾条目 .
		var _entry: Dictionary = _raw
		# 垃圾条目里保存的规格 .
		var _spec: Dictionary = _entry["spec"]
		# 当前垃圾规格对应的池键 .
		var _key: StringName = _spec.get("key", &"")
		EnsurePoolKey(_key)
		# 从对象池取一个棋子节点 .
		var _token := _pool.Acquire(_key, GroupFor(_key)) as Control
		if _token == null:
			continue
		ApplyToken(_token, _spec, cell)
		# 台风垃圾是被乱丢到地上的,不画影子,少一次绘制,也不会出现影子位置对不上的怪相.
		var _debrisShadow := _token.get_node_or_null("Shadow") as TextureRect
		if _debrisShadow != null:
			_debrisShadow.visible = false
		# 倒地的树姿势是随机的,不再吃风摆,风向不用按每棵的朝向重算,也省掉顶点摆动.
		var _debrisSprite := _token.get_node_or_null("Sprite") as TextureRect
		if _debrisSprite != null:
			_debrisSprite.material = null
		_token.pivot_offset = _token.size * 0.5
		_token.position = WORLD_LOGIC.CellCenter(cell, MapH, tile) \
			+ (_entry["offset"] as Vector2) - _token.size * 0.5
		# 垃圾落地时的缩放比例 .
		var _landScale := float(_entry["scale"])
		_token.scale = Vector2(_landScale, _landScale)
		_token.rotation = float(_entry["rotation"])
		_token.z_index = 0
		_tokens.append(_token)
	if _tokens.is_empty():
		return false
	cellTokens[cell] = _tokens
	# 山体/建筑的一角进了已探索区也算"该看见",token 挂在锚点上,不必等锚点格自己揭雾.
	var _revealed := AnchorExposed(cell)
	# 设置每个新棋子的透明度和可见性 .
	for _rawToken in _tokens:
		# 当前棋子节点 .
		var _token := _rawToken as Control
		_token.set_meta("fadeAlpha", 1.0)
		_token.set_meta("occAlpha", 1.0)
		_token.visible = _revealed
		applyTokenAlpha.call(_token)
	if scorched.has(cell):
		# 雷击过的格子把棋子压暗 .
		for _rawToken in _tokens:
			# 当前棋子节点 .
			var _scorched := _rawToken as Control
			_scorched.modulate = Color(scorchedTint.r, scorchedTint.g, scorchedTint.b, _scorched.modulate.a)
	return true


# 归还一格的全部棋子 .
func ReleaseCell(cell: Vector2i) -> bool:
	# 该格当前挂着的棋子 .
	var _tokens: Array = cellTokens.get(cell, [])
	if _tokens.is_empty():
		return false
	# 逐个把棋子还回池里 .
	for _raw in _tokens:
		ReleaseToken(_raw as Control)
	cellTokens.erase(cell)
	return true


# 单个 token 还池 .
func ReleaseToken(token: Control) -> void:
	if token == null or not is_instance_valid(token):
		return
	# 取对象池管理器 .
	var _pool = Pool()
	if _pool != null:
		_pool.Release(StringName(str(token.get_meta("poolKey", ""))), token)
	else:
		token.queue_free()


# 归还全部格子的棋子 .
func ReleaseAllTokens() -> void:
	# 遍历所有已挂棋子的格子并归还 .
	for _rawCell in cellTokens.keys():
		ReleaseCell(_rawCell)
	cellTokens.clear()


## 增量层序,变更 token 时只重排变化的部分 .
## 视图 ResortSprites 是整层 sort custom,立绘 Control 取下方中心,鱼跳节点取水线原点,
## 按 Y 升序,同 Y 按 X 降序拿连续 z,从 2 开始,4096 封顶 . 这里维护同一把键的有序缓存,
## 跨格只把离开的 token 摘掉,新进或挪位的按二分插回原位,再顺次写 z,结果与整层重排逐张相同,
## 只是省掉每次都重排全层 . 缓存对不上(外部增删,token 换了池子)或变动过大时退回整层重排 .

# 类型组容器,按 poolKey 的类型段归组,容器懒建,z 为 0 不参与层序 .
func GroupFor(poolKey: StringName) -> Node2D:
	if ObjectsLayer == null or not is_instance_valid(ObjectsLayer):
		return ObjectsLayer
	# 取池键冒号前的类型段 .
	var _type := str(poolKey).get_slice(":", 0)
	# 查这个类型的分组容器 .
	var _group := groups.get(_type) as Node2D
	if _group == null:
		_group = Node2D.new()
		_group.name = "grp_" + _type
		ObjectsLayer.add_child(_group)
		groups[_type] = _group
	return _group


# 层序参与节点的拍平枚举,2026 11 11 分组后的规则,类型组容器下的 token 与直挂的零散节点,含英雄,队员 token,鱼花和鸟兜底,一起返回,等价于分组前 Objects 的直挂子节点表 .
# 池停放的 token 原地留在组里(不再搬去 Kernel),按 poolIdle 标记跳过,不参与层序/遮挡/鸟z/天气扫描 .
func OrderChildren() -> Array:
	# 拍平后的层序参与节点列表 .
	var _flat: Array = []
	if ObjectsLayer == null or not is_instance_valid(ObjectsLayer):
		return _flat
	# 当前所有类型分组容器 .
	var _groupNodes := groups.values()
	# 遍历物件层的直接子节点 .
	for _child in ObjectsLayer.get_children():
		if _groupNodes.has(_child) and _child is Node2D:
			# 分组容器下的子节点逐个检查 .
			for _kid in (_child as Node2D).get_children():
				if not NodePoolService.IsIdle(_kid):
					_flat.append(_kid)
		elif not NodePoolService.IsIdle(_child):
			_flat.append(_child)
	return _flat


# 参与层序的节点键,Vector2(下沿 Y, 中心 X) .
func OrderKey(node: Node) -> Variant:
	if node is Control:
		# 棋子按下方中心和横向中心取层序键 .
		var _token := node as Control
		return Vector2(_token.position.y + _token.size.y, _token.position.x + _token.size.x * 0.5)
	if node is Node2D and node.has_meta("fishFx"):
		# 鱼跳节点按水线原点取层序键 .
		var _fish := node as Node2D
		return Vector2(_fish.position.y, _fish.position.x)
	return null


# 与视图排序函数同一规则,Y 不同按 Y 升序,Y 相同按 X 降序,负向盖正向 .
func OrderBefore(keyA: Vector2, keyB: Vector2) -> bool:
	if not is_equal_approx(keyA.x, keyB.x):
		return keyA.x < keyB.x
	return keyA.y > keyB.y


# 清空层序缓存和节点 meta .
func OrderClear() -> void:
	# 清掉每个缓存节点上的层序键 meta .
	for _raw in orderNodes:
		if not is_instance_valid(_raw):
			continue
		# 当前缓存节点 .
		var _node := _raw as Node
		if _node != null and _node.has_meta(ORDER_KEY_META):
			_node.remove_meta(ORDER_KEY_META)
	orderNodes.clear()
	orderKeys.clear()
	orderReady = false


# 主角换人时视图会先摘旧 token 再挂新 token,缓存里有旧引用,整层重排一次 .
func RebuildOrder() -> void:
	OrderRebuild()


# 整层重排(兜底),交给视图 ResortSprites(含遮挡/英雄描边刷新),再按 z 次序回填缓存 .
func OrderRebuild() -> void:
	orderNodes.clear()
	orderKeys.clear()
	orderReady = false
	if ObjectsLayer == null or not is_instance_valid(ObjectsLayer):
		return
	if resort.is_valid():
		resort.call()
	# 参与层序的节点数量 .
	var _entries := 0
	# 统计参与层序的节点数量 .
	for _child in OrderChildren():
		if OrderKey(_child) != null:
			_entries += 1
	if _entries <= 0:
		return
	# 按 z 次序填回的节点表 .
	var _nodes: Array = []
	# 按 z 次序填回的键表 .
	var _keys: Array = []
	_nodes.resize(_entries)
	_keys.resize(_entries)
	# 视图是否已经按 i 加 2 写好 z .
	var _indexed := true
	# 按现有 z 次序回填缓存 .
	for _child in OrderChildren():
		# 当前节点的层序键 .
		var _key: Variant = OrderKey(_child)
		if _key == null:
			continue
		# 当前节点对应的缓存下标 .
		var _index := int((_child as CanvasItem).z_index) - 2
		if _index < 0 or _index >= _entries or _nodes[_index] != null:
			_indexed = false
			break
		_nodes[_index] = _child
		_keys[_index] = _key
	if not _indexed:
		# 外部没按 i 加 2 排序,或 resort 不可用,本地按同一把键重排一遍,z 自己写 .
		var _pairs: Array = []
		# 收集所有参与层序的节点和键 .
		for _child in OrderChildren():
			# 当前节点的层序键 .
			var _key: Variant = OrderKey(_child)
			if _key == null:
				continue
			_pairs.append([_key, _child])
		_pairs.sort_custom(func(a: Array, b: Array) -> bool:
			return OrderBefore(a[0], b[0]))
		_nodes.clear()
		_keys.clear()
		# 按排好的顺序填回节点表和键表 .
		for _pair in _pairs:
			_keys.append(_pair[0])
			_nodes.append(_pair[1])
	orderNodes = _nodes
	orderKeys = _keys
	orderReady = true
	OrderWrite()


# 按缓存次序写 z,视图规则从 2 开始,并记键供下一次变更时比对 .
func OrderWrite() -> void:
	# 按缓存次序逐个写 z 和键 meta .
	for _i in range(orderNodes.size()):
		# 当前缓存节点 .
		var _raw = orderNodes[_i]
		if not is_instance_valid(_raw):
			continue
		# 当前节点的画布接口 .
		var _canvas := _raw as CanvasItem
		if _canvas == null:
			continue
		_canvas.z_index = mini(_i + 2, 4096)
		_canvas.set_meta(ORDER_KEY_META, orderKeys[_i])


# 从层序缓存移除一个节点 .
func OrderDrop(node: Node) -> void:
	# 在节点缓存里查找并移除指定节点 .
	for _i in range(orderNodes.size()):
		# 当前缓存节点 .
		var _raw = orderNodes[_i]
		if not is_instance_valid(_raw):
			continue
		# 当前缓存节点 .
		var _other := _raw as Node
		if is_same(_other, node):
			orderNodes.remove_at(_i)
			orderKeys.remove_at(_i)
			return


# 二分插回原位(键有序,同键的次序与整层重排一样不影响) .
func OrderPlace(node: Node, key: Vector2) -> void:
	# 二分查找的左边界 .
	var _lo := 0
	# 二分查找的右边界 .
	var _hi := orderKeys.size()
	while _lo < _hi:
		# 二分查找的中点 .
		var _mid := (_lo + _hi) >> 1
		if OrderBefore(orderKeys[_mid], key):
			_lo = _mid + 1
		else:
			_hi = _mid
	orderNodes.insert(_lo, node)
	orderKeys.insert(_lo, key)


# 只排变更子集。removed 是这一帧收回视野的 token，其余"新进/挪过位"的靠 meta 比对认出来。
func OrderApply(removed: Array, touched: int) -> void:
	if not orderReady or touched > ORDER_SPAN_LIMIT or removed.size() > ORDER_SPAN_LIMIT:
		OrderRebuild()
		return
	# 先把这一帧离开视野的棋子从缓存里移除。
	for _raw in removed:
		# 当前离开视野的节点 .
		var _node := _raw as Node
		if _node == null or not is_instance_valid(_node):
			continue
		OrderDrop(_node)
		if _node.has_meta(ORDER_KEY_META):
			_node.remove_meta(ORDER_KEY_META)
	# 需要重新插回缓存的节点 .
	var _dirty: Array = []
	# 新进层序的节点数量 .
	var _fresh := 0
	# 当前参与层序的节点数量 .
	var _entries := 0
	# 找出新进或挪过位的节点 .
	for _child in OrderChildren():
		# 当前节点的层序键 .
		var _key: Variant = OrderKey(_child)
		if _key == null:
			continue
		_entries += 1
		# 没记过键的算新进节点,键变了的也要重插 .
		if not _child.has_meta(ORDER_KEY_META):
			_fresh += 1
			_dirty.append(_child)
		elif _child.get_meta(ORDER_KEY_META) != _key:
			_dirty.append(_child)
	if _entries != orderNodes.size() + _fresh or _dirty.size() > ORDER_SPAN_LIMIT:
		OrderRebuild()
		return
	# 把变动节点逐个插回有序缓存 .
	for _child in _dirty:
		# 当前节点的层序键 .
		var _key: Variant = OrderKey(_child)
		# 当前节点的层序键 .
		var _vec: Vector2 = _key
		OrderDrop(_child)
		OrderPlace(_child, _vec)
	OrderWrite()


# 礁石浪花,沿每一列的最低不透明像素(石头和水的交线)烘一条宽窄随噪声变化的白沫, 石头外形不同,噪声种子不同,浪花就不会是同一个椭圆 .
func ReefRingTexture(texture: Texture2D) -> ImageTexture:
	if texture == null:
		return null
	# 用贴图实例编号做缓存键 .
	var _key := texture.get_instance_id()
	if reefRings.has(_key):
		return reefRings[_key]
	# 读取贴图原始图像 .
	var _source := texture.get_image()
	if _source == null or _source.is_empty():
		return null
	# 复制一份图像,避免改动原贴图 .
	var _image: Image = _source.duplicate()
	if _image.is_compressed():
		_image.decompress()
	_image.convert(Image.FORMAT_RGBA8)
	_image.resize(_image.get_width() * REEF_RING_SCALE, _image.get_height() * REEF_RING_SCALE, Image.INTERPOLATE_BILINEAR)
	# 贴图宽度 .
	var _w := _image.get_width()
	# 贴图高度 .
	var _h := _image.get_height()
	# 浪花绘制时四周留白的像素数 .
	var _pad := REEF_RING_PAD * REEF_RING_SCALE
	# 新建带留白的输出图像 .
	var _out := Image.create(_w + _pad * 2, _h + _pad * 2, false, Image.FORMAT_RGBA8)
	_out.fill(Color(1, 1, 1, 0))
	# 浪花边缘抖动的噪声源 .
	var _wobble := FastNoiseLite.new()
	_wobble.seed = 1201 + int(_key % 997)
	_wobble.frequency = 0.035
	# 控制浪花厚薄和成团的噪声源 .
	var _rough := FastNoiseLite.new()
	_rough.seed = 7717 + int(_key % 991)
	_rough.frequency = 0.09
	# 白沫颜色 .
	var _foam := Color(0.87, 0.96, 1.0, 1.0)
	# 浪花从石头边缘往里的起始距离 .
	var _inner := 4.0 * REEF_RING_SCALE
	# 浪花基础宽度 .
	var _minWidth := 10.0 * REEF_RING_SCALE
	# 浪花额外宽度上限 .
	var _extraWidth := 16.0 * REEF_RING_SCALE
	# 控制浪花颗粒感的噪声源 .
	var _grain := FastNoiseLite.new()
	_grain.seed = 5501 + int(_key % 983)
	_grain.frequency = 0.09
	# 每列最低不透明像素的行号 .
	var _raw := PackedInt32Array()
	_raw.resize(_w)
	# 逐列扫描贴图 .
	for _x in _w:
		# 当前列的最低不透明行号,找不到为负1 .
		var _bottom := -1
		# 从底往顶找不透明像素 .
		for _y in range(_h - 1, -1, -1):
			if _image.get_pixel(_x, _y).a > 0.5:
				_bottom = _y
				break
		_raw[_x] = _bottom
	# 底边逐列取最低点会有锯齿,用左右各 3 列平均一下,保留外形但不要毛刺.
	var _bottoms := PackedInt32Array()
	_bottoms.resize(_w)
	# 逐列平滑底部轮廓 .
	for _x in _w:
		# 邻列底部行号总和 .
		var _total := 0.0
		# 参与平均的有效邻列数 .
		var _count := 0
		# 取左右各 3 列做平均 .
		for _k in range(-3, 4):
			# 邻列下标,越界时夹到边缘 .
			var _xx := clampi(_x + _k, 0, _w - 1)
			if _raw[_xx] >= 0:
				_total += float(_raw[_xx])
				_count += 1
		_bottoms[_x] = int(round(_total / float(_count))) if _count > 0 else -1
	# 逐列算厚度/亮度后整体抹平,不抹平会变成一排竖条纹,而不是连片的沫子.
	var _tops := PackedFloat32Array()
	# 每列浪花宽度 .
	var _widths := PackedFloat32Array()
	# 每列浪花强度 .
	var _strengths := PackedFloat32Array()
	_tops.resize(_w)
	_widths.resize(_w)
	_strengths.resize(_w)
	# 逐列计算浪花厚度和亮度 .
	for _x in _w:
		# 当前列平滑后的底部行号 .
		var _bottom := _bottoms[_x]
		if _bottom < 0:
			_widths[_x] = 0.0
			_strengths[_x] = 0.0
			_tops[_x] = 0.0
			continue
		# 噪声合成出的成团系数 .
		var _clump: float = smoothstep(0.05, 0.75, _rough.get_noise_1d(float(_x) * 0.9 + 40.0) * 0.5 + 0.5)
		_widths[_x] = (_minWidth + (_rough.get_noise_1d(float(_x) * 0.55) * 0.5 + 0.5) * _extraWidth) * (0.45 + _clump * 0.8)
		_strengths[_x] = 0.35 + _clump * 0.65
		_tops[_x] = float(_bottom) - _inner + _wobble.get_noise_1d(float(_x) * 0.25) * 1.2 * REEF_RING_SCALE
	_tops = WORLD_LOGIC.SmoothCurve(_tops, 6)
	_widths = WORLD_LOGIC.SmoothCurve(_widths, 6)
	_strengths = WORLD_LOGIC.SmoothCurve(_strengths, 4)
	# 逐列生成浪花像素 .
	for _x in _w:
		# 当前列浪花宽度 .
		var _width := _widths[_x]
		if _width <= 1.0 or _strengths[_x] <= 0.02:
			continue
		# 当前列浪花顶部行号 .
		var _top := _tops[_x]
		# 外圈水晕的宽度 .
		var _washWidth := _width * 1.7
		# 飞沫能到达的最远行距 .
		var _sprayEnd := _width * 2.6
		# 逐行绘制这一列的浪花 .
		for _y in range(int(floor(_top)), int(ceil(_top + _sprayEnd)) + 1):
			if _y < 0 or _y >= _h:
				continue
			# 当前行在浪花主体里的相对位置 .
			var _crest: float = (float(_y) - _top) / _width
			# 浪花主体的透明度 .
			var _alpha: float = smoothstep(0.0, 0.16, _crest) * (1.0 - smoothstep(0.55, 1.0, _crest)) * _strengths[_x]
			# 当前行在外圈水晕里的相对位置 .
			var _wash: float = (float(_y) - _top) / _washWidth
			# 外圈水晕的透明度 .
			var _halo: float = smoothstep(0.0, 0.5, _wash) * (1.0 - smoothstep(0.5, 1.0, _wash)) * _strengths[_x] * 0.20
			_alpha = maxf(_alpha, _halo)
			_alpha *= clampf(0.62 + (_grain.get_noise_2d(float(_x) * 1.6, float(_y) * 1.6) * 0.5 + 0.5) * 0.7, 0.0, 1.0)
			# 浪花外侧甩几粒飞沫,用 2D 噪声挑点,越远越淡.
			var _spray: float = (float(_y) - _top - _width) / maxf(_width * 1.6, 1.0)
			if _spray > 0.0:
				# 随机挑出的飞沫强度 .
				var _speck: float = smoothstep(0.52, 0.86, _grain.get_noise_2d(float(_x) * 2.6, float(_y) * 2.6))
				_alpha = maxf(_alpha, _speck * (1.0 - _spray) * _strengths[_x] * 0.45)
			if _alpha <= 0.02:
				continue
			# 输出图像横坐标,加上留白偏移 .
			var _px := _x + _pad
			# 输出图像纵坐标,加上留白偏移 .
			var _py := _y + _pad
			if _out.get_pixel(_px, _py).a < _alpha:
				_out.set_pixel(_px, _py, Color(_foam.r, _foam.g, _foam.b, _alpha))
	# 把输出图像转成纹理 .
	var _ring := ImageTexture.create_from_image(_out)
	reefRings[_key] = _ring
	return _ring


# 把资源名映射成徽标图标名 .
func ResourceIcon(resource: String) -> String:
	match resource:
		"gold":
			return "coins"
		"sawmill":
			return "feather"
		"crystal":
			# 其余资源各用对应的徽标图标名 .
			return "crystal-ball"
		"herb":
			return "lotus-flower"
		_:
			return "gem-pendant"


# 按敌人编号查角色表取立绘路径 .
func EnemySprite(enemyId: String) -> String:
	if enemyId.is_empty() or not DataMgr.IsLive():
		return ""
	# 查敌人编号对应的单位数据行 .
	var _row := UnitRow(enemyId)
	return str(_row.get("sprite", ""))


# 单位行,角色表优先,旧敌人表兜底(敌人表已改成队伍配置,怪物数据在角色表) .
func UnitRow(tag: String) -> Dictionary:
	# 取数据管理器实例 .
	var _data = DataMgr.Instance
	# 依次查角色表和旧敌人表 .
	for _tableName in ["heroes", "enemies"]:
		# 读当前表的全部行 .
		var _tableRows: Variant = _data.Table(_tableName)
		if _tableRows is Array:
			# 遍历表里的每一行 .
			for _row in _tableRows:
				if not (_row is Dictionary):
					continue
				# 依次按标记,名字和编号匹配 .
				for _key in ["tag", "name", "id"]:
					if str((_row as Dictionary).get(_key, "")) == tag:
						return _row
	return {}


# 世界里的怪按战斗场景的占格比例定高,1x1 人类等于主角画出来的高度,2x2 为 2 倍,最多 3 倍 .
func MonsterWorldSize(texture: Texture2D, spritePath: String) -> Vector2:
	# 怪物占格宽度,默认 1 格 .
	var _w := 1
	# 怪物占格高度,默认 1 格 .
	var _h := 1
	# 取数据管理器实例 .
	var _data = DataMgr.Instance
	if DataMgr.IsLive():
		# 依次查角色表和旧敌人表 .
		for _tableName in ["heroes", "enemies"]:
			# 读当前表的全部行 .
			var _rows: Variant = _data.Table(_tableName)
			if not (_rows is Array):
				continue
			# 是否已找到对应的单位行 .
			var _found := false
			# 遍历表里的每一行 .
			for _row in _rows:
				if _row is Dictionary and str(_row.get("sprite", "")) == spritePath:
					_w = int(_row.get("sizeW", 1))
					_h = int(_row.get("sizeH", 1))
					_found = true
					break
			if _found:
				break
	# 按占格宽高平均值算出的高度倍率,范围 1 到 3 .
	var _factor := clampf(float(_w + _h) * 0.5, 1.0, 3.0)
	# 怪物在世界里的显示高度 .
	var _height := (HeroSize.y - 22.0) * heroArtScale * _factor
	# 怪物显示宽度,默认和高度相同 .
	var _width := _height
	if texture != null and texture.get_height() > 0:
		_width = _height * float(texture.get_width()) / float(texture.get_height())
	return Vector2(_width, _height)


# 地震后往空地上撒碎石,没有物件,没有树,不在通道上才放,免得盖住原来的东西 .
func ScatterDebris(doomed: Dictionary, skip: Dictionary, disasterCenter: Vector2i) -> void:
	# 取地图现有的物件数组 .
	var _objects: Array = map.get("objects", [])
	# 已经存在的碎石数量 .
	var _existing := 0
	# 统计已有碎石数量 .
	for _raw in _objects:
		if _raw is Dictionary:
			# 当前遍历到的物件数据 .
			var _old: Dictionary = _raw
			# 该物件所在的格子 .
			var _oldCell := Vector2i(int(_old.get("x", -1)), int(_old.get("y", -1)))
			if doomed.has(_oldCell) and str(_old.get("type", "")) == "rock":
				_existing += 1
	# 还能再撒多少块碎石 .
	var _room := QUAKE_DEBRIS_CAP - _existing
	if _room <= 0:
		return
	# 按地图种子初始化的随机数生成器 .
	var _rng := RandomNumberGenerator.new()
	_rng.seed = absi(int(map.get("seed", 0))) + doomed.size() * 7919
	# 遍历受灾的格子尝试撒碎石 .
	for _rawCell in doomed.keys():
		if _room <= 0:
			break
		# 当前候选格 .
		var _cell: Vector2i = _rawCell
		if skip.has(_cell) or _cell == disasterCenter or ObjectsByCell.has(_cell) or specs.has(_cell) \
				or HasTreeAt(_cell):
			continue
		if _rng.randf() > 0.5:
			continue
		# 组装一块新碎石对象 .
		var _obj := {
			"type": "rock",
			"variant": "group" if _rng.randf() < 0.55 else "one",
			"x": _cell.x,
			"y": _cell.y,
		}
		# 把新碎石登记进地图物件,铺开内的格立即挂上 .
		_objects.append(_obj)
		CollectMapObject(_obj)
		if streamCells.has(_cell):
			AcquireCell(_cell)
		_room -= 1
	map["objects"] = _objects


# 落地那件东西,飞行 token 交回池子,格子已铺开就立刻按垃圾状态重挂 .
func SettleDebris(control: Control, cell: Vector2i) -> void:
	if is_instance_valid(control):
		if control.has_meta("tornado"):
			control.remove_meta("tornado")
		# 取对象池管理器 .
		var _pool = Pool()
		if _pool != null:
			_pool.Release(StringName(str(control.get_meta("poolKey", ""))), control)
		else:
			control.queue_free()
	# 格子还在铺开范围里就重挂垃圾或恢复原来的物件 .
	if streamCells.has(cell):
		if cellTokens.has(cell):
			ReleaseCell(cell)
		EnsureTreeSpec(cell)
		if specs.has(cell) or debris.has(cell):
			AcquireCell(cell)
	resort.call()
