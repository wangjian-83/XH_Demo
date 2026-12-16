extends Node2D

# 天气层,负责雨/雪/雾/云影/风/闪电的画面与强度,按结构优化清单 10.2 做成可登记可卸载的组件 .

# 预载逻辑库,提供天气圆的格心换算与格越界判定,和视图用的是同一份静态实现 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 预载地形常量表,挑天气落点时要拿 WATER 判断水面,和视图用的是同一份定义 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

# 同时在场的云最多 8 朵 .
const CLOUD_SLOTS := 8
# 云影图集里的形状格数,4 列乘 3 行共 12 格 .
const CLOUD_VARIANTS := 12
# 风往哪边吹,负 1 向左,正 1 向右 .
const WIND_DIR := -1.0
# 两档风各一格倍率,11 月 3 日拆档后 Editor 手感段里填的就是定值,进游戏不再摇强度 .
const WIND_LIGHT_MIN := 0.0
# 微风档倍率最大值 2.0 .
const WIND_LIGHT_MAX := 2.0
# 中风档倍率最小值 2.0 .
const WIND_MODERATE_MIN := 2.0
# 中风档倍率最大值 4.0 .
const WIND_MODERATE_MAX := 4.0
# 一格斜向的世界像素长度,用于把格数半径换算成像素 .
const CELL_DIAGONAL := 98.39
# 三档雨各自的强度参数 .
const RAIN_PRESETS := {
	"lightRain": {"intensity": 0.30, "density": 90.0, "speed": 1.5, "slant": 0.10},
	"moderateRain": {"intensity": 0.55, "density": 130.0, "speed": 2.2, "slant": 0.13},
	"heavyRain": {"intensity": 0.85, "density": 170.0, "speed": 2.9, "slant": 0.16},
}
# 雾的兜底浓度,只在两处使用,测试面板点雾走的直开路径,以及雾场数据里没带 density 的旧数据 .
const FOG_DENSITY_FALLBACK := 0.62
# 雨层水花的立绘遮罩分辨率,只用来判断屏幕点有没有压到可见立绘,够粗就行 .
const RAIN_MASK_W := 320
# 立绘遮罩的高度像素数 .
const RAIN_MASK_H := 180
# 立绘遮罩重画的间隔秒数 .
const RAIN_MASK_PERIOD := 0.12
# 闪电画面的节拍,按真实秒计,每满一拍起一次闪电事件,shader 由事件驱动,不再自己按 TIME 起闪 .
const LIGHTNING_PERIOD := 6.0
# 落雷几率没配时的兜底,一次闪电里每片勾了落雷的雨各按 0.08 的几率劈下来 .
const THUNDER_CHANCE_FALLBACK := 0.08
# 一次闪电事件的三连闪时长秒数,strikeTime 从 0 走到这里,之后 shader 输出透明 .
const FLASH_EVENT_SECONDS := 0.55
# 闪层亮度固定为满档,白闪出不出现由玩家有没有淋着勾了闪电的雨决定,不再乘雨强 .
const FLASH_STRENGTH := 0.75
# 天气渲染侧两帧一刷 .
const RENDER_TICK_FRAMES := 2
# 检测结果换档时,画面强度用这个速度淡过去,避免一秒一跳 .
const WEATHER_STRENGTH_RATE := 4.0
# 起风后雾的分段循环,11 月 4 日按用户要求改成循环,吹散,等一段,重聚,等一段,再吹散,直到风停或这片雾到点消失 .
const FOG_CYCLE_WAIT_MIN_GAME_MINUTES := 5.0
# 雾循环里等待段的上限游戏分钟数 .
const FOG_CYCLE_WAIT_MAX_GAME_MINUTES := 10.0
# 吹散与重聚各自的淡变速度,按每现实秒计,吹散快,重聚慢 .
const FOG_BLOW_RATE := 1.2
# 雾重聚时的淡变速度 .
const FOG_GATHER_RATE := 0.15
# 风值过这条线才算起风,与拆档前的规则一致 .
const FOG_WIND_ON_THRESHOLD := 0.5

## 雾的风循环走到哪一段 .
enum FogPhase {
	CALM,          ## 没风,雾按慢速率聚满,不抽循环
	BLOW,          ## 吹散中,浓度快速往 0 走
	WAIT_GATHER,   ## 散着,等一个重聚倒计时
	GATHER,        ## 重聚中,浓度慢慢往满档走
	WAIT_BLOW,     ## 聚满了,等一个再吹散倒计时
}
# 12 张独立的 64 乘 32 云剪影,灰度 WebP,只取红色通道 .
const CLOUD_TEXTURES := [
	preload("res://Assets/Resources/Texture/weather/clouds/cloud0.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud1.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud2.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud3.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud4.webp"),
	# 按序号顺序预载 12 张云剪影,形状编号 0 到 11 .
	preload("res://Assets/Resources/Texture/weather/clouds/cloud5.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud6.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud7.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud8.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud9.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud10.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud11.webp"),
]

# 命中雷击时往世界上抛,世界侧拿这个格子去触发雷击灾害 .
signal LightningStrikeRequested(cell: Vector2i)

# 玩家淋雨档位变化时往世界上抛,空字符串表示雨停,给声音模块播停雨声用 .
signal RainStateChanged(kind: String)

# 场景引用,由 Setup 传入,不自己去查找视图 .
var WeatherRain: ColorRect
# 雪层画面 .
var WeatherSnow: ColorRect
# 雾层画面 .
var WeatherFog: ColorRect
# 云影画面 .
var WeatherCloud: ColorRect
# 闪电白光画面 .
var WeatherFlash: ColorRect
# 地图根节点,用来把世界坐标换算成屏幕坐标 .
var MapRoot: Node2D
# 地图裁剪区域,用来读取可见视口尺寸 .
var MapClip: Control
# 物件层,雨丝遮罩要扫描里面的可见立绘 .
var ObjectsLayer: Node2D
# 视图的立绘 alpha 缩略图查询回调,输入贴图返回缩略图 Image,遮罩收紧时用来省去全图扫描 .
var alphaLookup: Callable
# 当前镜头缩放比例 .
var CameraZoom := 0.50
# 单格地图的像素尺寸 .
var tile := Vector2(176.0, 88.0)
# 天气排班事件运行时,晚到依赖,建好后由 BindWorldEvents 补挂 .
var worldEvents = null

# 地图形状与数据,由 ConfigureMap 和 ConfigureRain 传入 .
var MapW := 64
# 地图高度格数 .
var MapH := 64
# 地图数据引用,由 ConfigureMap 传入,字典按引用共享不复制,挑选天气落点时查地形用 .
var mapData: Dictionary = {}

# 卸载标记,Teardown 后 RenderTick 直接返回 0,画面与状态一并清掉 .
var tornDown := false

# 以下成员和 WorldView 原名一一对应，从视图搬过来后名字不变。
var weatherTargets: Dictionary = {}
# 当前已应用的天气效果表,每秒目标变化后平滑过渡到这里 .
var weatherEffects: Dictionary = {}
# 是否已经应用过至少一次天气效果 .
var weatherApplied := false
# 强度静止检查标记,UpdateRuntime 一秒一拍重建目标档位,内容真变了才让 weatherRev 加一 .
var weatherRev := 0
# 最近一次确认画面已静止时的 weatherRev 值 .
var weatherSteadyRev := -1
# 当前渲染拍累计的帧数 .
var weatherFrames := 0
# 当前渲染拍累计的真实帧间隔 .
var weatherDelta := 0.0
# 当前生效的雨片数据,空字典表示没有雨 .
var rainEffect: Dictionary = {}
# 雾的浓度由 UpdateFogFade 统一写入,这里记基准值和是否由运行时天气驱动 .
var fogRuntime := false
# 上一拍推给雾层 shader 的基准浓度 .
var fogBaseApplied := -1.0
# 云影天气生效时云只在这块圆里刷新 .
var cloudArea: Dictionary = {}
# 雨层水花遮罩的像素图 .
var rainMaskImage: Image
# 雨层水花遮罩的贴图,每拍更新后上传给雨层 shader .
var rainMaskTexture: ImageTexture
# 雨层水花遮罩的重画倒计时 .
var rainMaskTimer := 0.0
# 上一拍遮罩的指纹,包含镜头位置,雨层尺寸和可见立绘指纹,窗口缩放后比例尺变化也要重画 .
var rainMaskCam := Vector2(INF, INF)
# 上一拍可见立绘指纹的数值 .
var rainMaskTokens := -1
# 上一拍雨层的屏幕尺寸 .
var rainMaskScreen := Vector2(INF, INF)
# 雨遮罩扫描缓存,保存 Objects 节点的 Control 子节点表 .
var propScanCache: Array[Control] = []
# Objects 子节点的拍平枚举回调,2026 年 11 月 11 日分组后由视图注入,统一经它取节点表,不再直接翻子节点 .
var orderChildrenCb: Callable = Callable()
# 子节点表是否需要重建的脏标记 .
var propScanDirty := true
# 上次扫描时子节点的总数 .
var propChildCount := -1
# alpha 缩略图是 96 乘 96,生成后内容不变,取不透明范围的结果恒定,按贴图实例编号缓存,省掉每次扫描对每个立绘重扫 9216 个像素 .
var propUsedRects: Dictionary = {}
# 推给雨/雪/雾/云影的风值,已经乘过微风那一格的倍率,档位不混进这里 .
var wind := 0.0
# 风值要收敛到的目标值 .
var windTarget := 0.0
# 上一拍推出去的天气层风值,没变就跳过重推 .
var windApplied := -1.0
# 已发出的风域指纹,只在风场集合变化时才发消息,不逐帧广播 .
var windZonesSent: Array = []
# 测试按钮 ToggleWind 的旁路,不经过排班也起一档全图风,只影响树的风域消息 .
var debugWindAmplitude := 0.0
# 测试旁路当前是否按中风档发风域消息 .
var debugWindModerate := false
# 雪横向位移的风程,对风值按时间积分,只增不减,不回绕 .
var windTime := 0.0
# 上一拍推给雪层 shader 的风程值 .
var windTimeApplied := 0.0
# Editor 手感段的两格风速倍率,对应 tuning 里的微风和中风两项,微风倍率喂给天气层 .
var windScaleLight := 1.5
# 中风档的风速倍率,测试旁路发风域消息时使用 .
var windScaleModerate := 3.0
# 雾的基准浓度,由当前生效的雾片密度和强度算出 .
var fogDensityBase := 0.0
# 雾的淡变系数,吹散时趋近 0,重聚时趋近 1 .
var fogFade := 1.0
# 上一拍推给雾层 shader 的淡变系数 .
var fogFadeApplied := -1.0
# 雾的风循环走到哪一段,配合 fogWait 记录当前段还剩多少现实秒 .
var fogPhase := FogPhase.CALM
# 当前等待段的剩余现实秒数 .
var fogWait := 0.0
# 雾层世界换算参数的推送指纹,相机不动且缩放不变就不重推 .
var fogOriginApplied := Vector2(INF, INF)
# 上一拍推给雾层的镜头缩放值 .
var fogZoomApplied := -1.0
# 各云槽的世界位置与尺寸,前三个分量分别是横坐标,纵坐标和半长 .
var cloudSlots := PackedVector4Array()
# 每朵云用图集第几格,范围 0 到 11 .
var cloudVariants := PackedInt32Array()
# 每朵云当前选用的贴图序号 .
var cloudTexIdx := PackedInt32Array()
# 上一拍推给云层 shader 的贴图序号 .
var cloudTexApplied := PackedInt32Array()
# 下一批云出生前的倒计时秒数 .
var cloudSpawnTimer := 0.0
# 等待延迟出生的云条目列表 .
var cloudPending: Array = []
# 当前是否有一批云正在场上 .
var cloudBatchActive := false
# 云天气结束时若场上还有云,不再刷新新云,让现有的云把这一趟飘完,飘出视野再关层 .
var cloudLingering := false
# 空批次 uniform 检查标记,云全飘出后材质里已是全零值,shader 默认也是零,之后的渲染拍跳过 8 次 cloud 参数推送,直到下一朵云出生,有云和无云切换的那一拍各推一次 .
var cloudPushEmpty := true
# 闪电和落雷按真实秒计时,每次事件的三连闪另有闪层事件时长常量控制 .
var boltTimer := 0.0
# 玩家此刻正淋着且该档在 Editor 里勾了闪电的雨片名单,最多一片,取最强的那档,和雨层画面选的是同一档 .
var stormPatches: Array[Dictionary] = []
# 这一次闪电的宿主雨片,白闪只亮在它的天气圆里,雨没覆盖的地方不许亮,雷击也从这片里落下 .
var flashPatch: Dictionary = {}
# 闪层推送指纹,包含屏幕尺寸,该不该亮和宿主雨片,换片要重推遮罩半径 .
var flashAreaKey := Vector3.ZERO
# 闪电宿主的格子与半径键值,用来判断宿主是否变化 .
var flashHostKey := Vector3i(-1, -1, -1)
# 玩家此刻淋着的那一档雨,取值 lightRain,moderateRain 或 heavyRain .
var rainKind := ""
# 一次闪电事件的计时,flashElapsed 从 0 走到闪层事件时长 .
var flashActive := false
# 当前闪电事件已经过的时间,负值表示没有事件 .
var flashElapsed := -1.0
# 当前闪电事件的随机种子,决定三连闪的节奏 .
var flashSeed := 0.0
# 这次闪电事件画白光的那一格,只有真落雷才有值,横坐标为负表示只闪不劈,天上不画白光 .
var boltCell := Vector2i(-1, -1)
# 测试面板的旁路标记,DebugStrikeLightning 起事件时置位,事件结束或被打断时清掉 .
var debugFlash := false
# 空事件检查标记,shader 里 strikeTime 的默认值就是负 1,没事件时不必每拍重推 .
var flashIdle := true


# 依赖显式传入,代替原 WorldView 的 onready 引用与常量,包括雨/雪/雾/云/闪五个画面节点,地图根节点,地图裁剪节点,物件层,立绘 alpha 缩略图查询回调,镜头缩放,单格像素尺寸和子节点拍平枚举回调,排班事件运行时此时多半还没建,建好后调用 BindWorldEvents 补挂 .
func Setup(rain: ColorRect, snow: ColorRect, fogRect: ColorRect, cloudRect: ColorRect,
		flashRect: ColorRect, mapRootNode: Node2D, mapClipNode: Control,
		objectsNode: Node2D, alphaLookup: Callable, cameraZoom: float, tile: Vector2,
		orderChildrenCb: Callable = Callable()) -> void:
	WeatherRain = rain
	# 把传入的节点和回调保存到成员,后续各天气层直接使用 .
	WeatherSnow = snow
	WeatherFog = fogRect
	WeatherCloud = cloudRect
	WeatherFlash = flashRect
	MapRoot = mapRootNode
	MapClip = mapClipNode
	ObjectsLayer = objectsNode
	self.orderChildrenCb = orderChildrenCb
	self.alphaLookup = alphaLookup
	# 对象层子节点增删的信号只把扫描表标脏，不在信号里做增量维护。重建开销小，结果也和全量扫描一样。
	if not ObjectsLayer.child_entered_tree.is_connected(MarkPropScanDirty):
		ObjectsLayer.child_entered_tree.connect(MarkPropScanDirty)
	if not ObjectsLayer.child_exiting_tree.is_connected(MarkPropScanDirty):
		ObjectsLayer.child_exiting_tree.connect(MarkPropScanDirty)
	propScanDirty = true
	propUsedRects.clear()
	rainMaskCam = Vector2(INF, INF)
	rainMaskTokens = -1
	rainMaskScreen = Vector2(INF, INF)
	# 雾层的世界换算参数按没推过起头,装配完第一次生效就会补推一次原点与缩放 .
	fogOriginApplied = Vector2(INF, INF)
	fogZoomApplied = -1.0
	weatherRev = 0
	weatherSteadyRev = -1
	self.CameraZoom = cameraZoom
	self.tile = tile
	# 闪层的事件参数先归零,换世界后材质可能还留着上一张图的 strikeTime 和 boltX .
	if WeatherFlash != null:
		# 取闪层材质,装配时先把事件参数复位 .
		var _flashMaterial := WeatherFlash.material as ShaderMaterial
		if _flashMaterial != null:
			_flashMaterial.set_shader_parameter("strike_time", -1.0)
			_flashMaterial.set_shader_parameter("bolt_x", -1.0)
	flashIdle = true
	# 雪的风程按新世界从零起,材质可能还是上一张图用过的同一份 .
	windTime = 0.0
	windTimeApplied = 0.0
	if WeatherSnow != null:
		# 取雪层材质,把雪的风程参数复位为 0 .
		var _snowMaterial := WeatherSnow.material as ShaderMaterial
		if _snowMaterial != null:
			_snowMaterial.set_shader_parameter("wind_time", 0.0)
	# 风域消息的指纹按新世界清空,装配完下一拍 UpdateRuntime 会重新发一条 .
	windZonesSent = []
	debugWindAmplitude = 0.0


# 世界滚轮缩放,雨/雾 shader 与雨遮罩缓存按新缩放重推 .
func SetCameraZoom(zoom: float) -> void:
	CameraZoom = zoom
	fogZoomApplied = -1.0
	rainMaskCam = Vector2(INF, INF)
	rainMaskTokens = -1
	rainMaskScreen = Vector2(INF, INF)
	if WeatherRain != null:
		# 取雨层材质,缩放变化时同步给雨层 shader .
		var _material := WeatherRain.material as ShaderMaterial
		if _material != null:
			_material.set_shader_parameter("map_zoom", CameraZoom)


# 晚到依赖,世界装载出天气排班事件运行时后补挂 .
func BindWorldEvents(events) -> void:
	worldEvents = events


# 设置两档风速倍率,对应 Editor 的微风和中风两项,微风范围 0 到 2,中风范围 2 到 4,各按自己那格的上下限钳制 .
func SetWindScales(light: float, moderate: float) -> void:
	windScaleLight = clampf(light, WIND_LIGHT_MIN, WIND_LIGHT_MAX)
	windScaleModerate = clampf(moderate, WIND_MODERATE_MIN, WIND_MODERATE_MAX)
	# 倍率变了要让下一拍重推一次天气层 shader,即使风值本身没变会被跳过也要重推,
	# 并让下一拍把风域消息重发一条,让树那一侧的振幅跟着换 .
	windApplied = -1.0
	windZonesSent = []


# 地图装载,沿用原 WorldView 里天气那一段逻辑,云影铺满整张地图,坐在世界坐标里 .
func ConfigureMap(mapSize: Vector2, mapW: int, mapH: int, mapData: Dictionary) -> void:
	self.MapW = mapW
	self.MapH = mapH
	self.mapData = mapData
	WeatherCloud.position = Vector2.ZERO
	WeatherCloud.size = mapSize
	# 取云层材质,地图尺寸变化时同步给云层 shader .
	var _cloudMaterial := WeatherCloud.material as ShaderMaterial
	if _cloudMaterial != null:
		_cloudMaterial.set_shader_parameter("map_size", mapSize)
	cloudSlots = PackedVector4Array()
	cloudSlots.resize(CLOUD_SLOTS)
	# 初始化云槽和每朵云的形状,贴图序号与已推序号数组 .
	cloudVariants = PackedInt32Array()
	cloudVariants.resize(CLOUD_SLOTS)
	cloudTexIdx = PackedInt32Array()
	cloudTexIdx.resize(CLOUD_SLOTS)
	cloudTexApplied = PackedInt32Array()
	cloudTexApplied.resize(CLOUD_SLOTS)
	# 清空待出生队列,重置云批次状态和首批出生倒计时 .
	cloudTexApplied.fill(-1)
	cloudPending.clear()
	cloudBatchActive = false
	cloudLingering = false
	cloudSpawnTimer = 1.5
	# 换图后上一张图的风域坐标全部失效,清掉指纹,下一次 UpdateRuntime 会重发一条 .
	windZonesSent = []


# 雨层参数,沿用原 WorldView 里天气那一段逻辑,雨层水花使用同一张迷雾图,没揭开的格子只下雨丝,不冒落地水花 .
func ConfigureRain(exploredMap: Texture2D) -> void:
	# 取雨层材质,写入已探索地图和地图几何参数 .
	var _rainMaterial := WeatherRain.material as ShaderMaterial
	if _rainMaterial != null:
		_rainMaterial.set_shader_parameter("explored_map", exploredMap)
		_rainMaterial.set_shader_parameter("map_size", Vector2(MapW, MapH))
		_rainMaterial.set_shader_parameter("origin_offset",
				Vector2(MapH * tile.x * 0.5, tile.y * 0.5))
		_rainMaterial.set_shader_parameter("half_w", tile.x * 0.5)
		_rainMaterial.set_shader_parameter("half_h", tile.y * 0.5)
		_rainMaterial.set_shader_parameter("map_zoom", CameraZoom)
	# 新建雨层水花遮罩图和贴图,再把遮罩贴图推给雨层 shader .
	rainMaskImage = Image.create(RAIN_MASK_W, RAIN_MASK_H, false, Image.FORMAT_RGBA8)
	rainMaskImage.fill(Color.BLACK)
	rainMaskTexture = ImageTexture.create_from_image(rainMaskImage)
	if _rainMaterial != null:
		_rainMaterial.set_shader_parameter("prop_mask", rainMaskTexture)


# 雨区查询,沿用原 WorldView 的鸟避雨判定逻辑,返回世界坐标里的雨圈,供鸟脑避雨使用 .
func RainArea() -> Dictionary:
	if WeatherRain == null or not WeatherRain.visible or MapRoot == null:
		return {}
	# 取雨层材质,下面从 shader 参数里读当前雨区 .
	var _material := WeatherRain.material as ShaderMaterial
	if _material == null:
		return {}
	# 读取雨区开关参数 .
	var _on: Variant = _material.get_shader_parameter("area_on")
	if _on == null or float(_on) <= 0.5:
		return {}
	# 读取雨区半径参数 .
	var _radiusRaw: Variant = _material.get_shader_parameter("area_radius")
	if _radiusRaw == null:
		return {}
	# 半径转成浮点数并校验范围 .
	var _radiusScreen := float(_radiusRaw)
	if _radiusScreen <= 1.0 or _radiusScreen >= 90000.0:
		return {}
	# 读取雨区圆心参数 .
	var _centerRaw: Variant = _material.get_shader_parameter("area_center")
	if _centerRaw == null:
		return {}
	# shader 里的 areaCenter 是屏幕坐标,等于地图根节点位置加上世界点乘镜头缩放,这里换回世界坐标 .
	var _centerScreen: Vector2 = _centerRaw
	return {
		"center": (_centerScreen - MapRoot.position) / CameraZoom,
		"radius": _radiusScreen / CameraZoom,
	}


# 天气排班的落点挑选,沿用原 WorldView 的逻辑,随机挑一块陆地,不躲城镇,天上下雨不看城里城外 .
func PickWeatherCell(rng: RandomNumberGenerator) -> Vector2i:
	# 最多尝试 60 次,随机挑一格合法陆地 .
	for _attempt in 60:
		# 在地图范围内随机取一格 .
		var _cell := Vector2i(
			rng.randi_range(0, maxi(MapW - 1, 0)),
			rng.randi_range(0, maxi(MapH - 1, 0)))
		if not WORLD_LOGIC.InBounds(_cell, MapW, MapH):
			continue
		if WORLD_LOGIC.TerrainAt(mapData, _cell) == ADVENTURE_MODEL_DEFINE.WATER:
			continue
		return _cell
	return Vector2i(-1, -1)


# 渲染拍,攒够两帧才返回累计 delta,其余帧返回 0 .
func RenderTick(delta: float) -> float:
	if tornDown:
		return 0.0
	weatherFrames += 1
	weatherDelta += delta
	if weatherFrames < RENDER_TICK_FRAMES:
		return 0.0
	# 取出攒好的累计帧间隔作为这一步的步长 .
	var _step := weatherDelta
	weatherFrames = 0
	weatherDelta = 0.0
	return _step


# 天气检测一秒一拍,按英雄当前位置算哪些天气生效,强度多少 .
func UpdateRuntime(heroCell: Vector2i) -> void:
	if worldEvents == null:
		return
	# 树的风域先发,它只认排班里的固定圆,和玩家脚下这一份强度无关,
	# 所以放在目标档位没变就早退之前,风场集合变了照样要通知树 .
	PublishWind()
	# 一秒一拍才比一次,目标档位内容真变了才加版本号,UpdateVisual 拿它判断强度是否已静止 .
	var _targets := CollectWeatherEffects(heroCell)
	# 雷的雨片名单从玩家脚下这一份算,只有玩家正淋着且该档勾了闪电的雨才有资格 .
	# 名单放在早退之前重收,换了一片雨但玩家脚下的强弱没变时,闪的宿主圈也要跟着换 .
	stormPatches = CollectRainPatches(_targets)
	if _targets == weatherTargets:
		return
	weatherTargets = _targets
	weatherRev += 1


# 风域消息,话题是 Topics 里的风域话题,只在风场集合变化时发一条,不逐帧广播 .
func PublishWind() -> void:
	# 收集本次风域消息里的各个风域 .
	var _zones: Array = []
	# 记录这批风域里是否包含中风档 .
	var _moderate := false
	if worldEvents != null:
		# 遍历排班里所有活跃天气 .
		for _raw in worldEvents.ActiveWeather():
			# 当前天气条目 .
			var _entry: Dictionary = _raw
			# 取天气种类名 .
			var _kind := str(_entry.get("kind", ""))
			if not ConstDefine.WIND_KINDS.has(_kind):
				continue
			# 把格数半径换算成世界像素半径 .
			var _radius := float(int(_entry.get("radius", 0))) * CELL_DIAGONAL
			if _radius <= 0.0:
				continue
			_zones.append({
				# 风域中心取格子像素坐标,软边和振幅按当前风档配置 .
				"center": WORLD_LOGIC.CellCenter(_entry["cell"], MapH, tile),
				"radius": _radius,
				"soft": maxf(_radius * 0.22, 90.0),
				"amplitude": windScaleModerate \
						if _kind == ConstDefine.WIND_KIND_MODERATE else windScaleLight,
			})
			_moderate = _moderate or _kind == ConstDefine.WIND_KIND_MODERATE
	# 测试旁路开启时追加一块盖满全图的风域 .
	if debugWindAmplitude > 0.0:
		_zones.append(DebugWindZone())
		_moderate = _moderate or debugWindModerate
	# 组装风域指纹,用来判断集合有没有变化 .
	var _signature: Array = []
	# 把每个风域的关键字段压进指纹 .
	for _raw in _zones:
		# 当前风域条目 .
		var _zone: Dictionary = _raw
		_signature.append([_zone["center"], _zone["radius"], _zone["soft"], _zone["amplitude"]])
	# 把是否中风也放进指纹,只有指纹变化才广播风域消息 .
	_signature.append(_moderate)
	if _signature == windZonesSent:
		return
	windZonesSent = _signature
	Kernel.Events.Dispatch(Topics.WEATHER_WIND, {
		"zones": _zones, "moderate": _moderate, "dir": WIND_DIR,
		"light_amp": windScaleLight, "strong_amp": windScaleModerate,
	})


# 测试按钮 ToggleWind 的旁路,不经过排班也起一档全图风,半径盖满整张图,与旧按钮让树按中风那一格摆的行为对齐 .
func DebugWindZone() -> Dictionary:
	@warning_ignore("integer_division")
	# 地图宽度的一半,用来取全图中心 .
	var _halfMapW := MapW / 2
	@warning_ignore("integer_division")
	# 地图高度的一半,用来取全图中心 .
	var _halfMapH := MapH / 2
	# 全图中心格的像素坐标 .
	var _center := WORLD_LOGIC.CellCenter(
		Vector2i(maxi(_halfMapW, 0), maxi(_halfMapH, 0)), MapH, tile)
	# 半径取整张地图的对角线长度 .
	var _radius := Vector2(MapW * tile.x, MapH * tile.y).length()
	return {
		"center": _center,
		"radius": _radius + CELL_DIAGONAL,
		"soft": 1.0,
		"amplitude": debugWindAmplitude,
	}


# 渲染拍,把一秒一换的目标强度平滑过去,只在值真的变了时才重写 shader 参数 .
func UpdateVisual(step: float) -> void:
	# 强度已静止且已经应用过时可直接跳过平滑 .
	var _idle := weatherApplied and weatherRev == weatherSteadyRev
	# 记录这一拍强度有没有变化 .
	var _changed := false
	# 记录这一段开始时的微秒时间,用于性能统计 .
	var _t := Time.get_ticks_usec()
	if not _idle:
		# 把目标强度向当前强度平滑一步 .
		var _smoothed := SmoothWeatherEffects(step)
		_changed = not weatherApplied or _smoothed != weatherEffects
		if _changed:
			weatherEffects = _smoothed
			weatherApplied = true
			ApplyWeatherEffects(weatherEffects)
	# 下面依次更新风,天气锚点和雨层水花遮罩,并分别记录耗时 .
	NoteCost("天气:强度", _t)
	_t = Time.get_ticks_usec()
	UpdateWind(step)
	NoteCost("天气:风", _t)
	_t = Time.get_ticks_usec()
	# 刷新天气圆屏幕锚点和闪电状态,再跑雨层遮罩重画 .
	UpdateWeatherFrame(step)
	NoteCost("天气:帧锚点", _t)
	_t = Time.get_ticks_usec()
	UpdateRainPropMask(step)
	NoteCost("天气:雨遮罩", _t)
	if not _idle:
		# 下一拍能不能带着静止标记跳过,取决于这一拍没算出新差值且风与雾的 shader 值也推到位了 .
		# 换天气,淡入淡出,起风或停风期间只要 changed 为真或 WeatherSettled 为假,标记恒为负 1,
		# 之后每拍照旧逐拍平滑,过渡节奏与原来一致 .
		weatherSteadyRev = weatherRev if (not _changed and WeatherSettled()) else -1


# 天气画面内部四段分别计时,性能统计没装时空转 .
func NoteCost(label: String, started: int) -> void:
	# 取性能统计对象,没装时为空 .
	var _perf: Variant = Kernel.Perf
	if _perf == null:
		return
	_perf.call("NoteSpan", label, Time.get_ticks_usec() - started)


# 风与雾都收敛了吗,这是 UpdateVisual 判定强度静止的第二个条件,检查与强度无关的通道,要求风值咬住目标且 shader 里的 wind 已推到位 .
func WeatherSettled() -> bool:
	if absf(wind - windTarget) > 0.004:
		return false
	if absf(wind - windApplied) > 0.004:
		return false
	# 再检查雾的淡变系数和基准浓度是否都已收敛 .
	if absf(fogFade - FogFadeTarget()) > 0.002:
		return false
	if absf(fogFade - fogFadeApplied) > 0.002:
		return false
	return absf(fogDensityBase - fogBaseApplied) <= 0.0001


# 更新云,只管世界坐标里的位置,新云从玩家当前屏幕右侧生出来,之后留在场景里往左飘,不跟镜头 .
func UpdateClouds(delta: float) -> void:
	if WeatherCloud == null or not WeatherCloud.visible or cloudSlots.is_empty():
		return
	# 取云层材质 .
	var _material := WeatherCloud.material as ShaderMaterial
	if _material == null:
		return
	# 当前可见视口换算到世界坐标后的宽高 .
	var _view := MapClip.size / CameraZoom
	# 当前可见视口左上角的世界坐标 .
	var _origin := -MapRoot.position / CameraZoom
	# 屏幕左边界的世界横坐标 .
	var _left := _origin.x
	# 屏幕右边界的世界横坐标 .
	var _right := _origin.x + _view.x
	# 云的横移速度,基础 55 并随风值加快 .
	var _speed := 55.0 * (1.0 + wind * 0.5)
	# 逐槽更新已有云的位置 .
	for _i in CLOUD_SLOTS:
		# 取出当前槽位的云数据 .
		var _slot := cloudSlots[_i]
		if _slot.z <= 0.0:
			continue
		_slot.x += _speed * delta * WIND_DIR
		# 只按屏幕边缘回收,天气区半径可能有几十格即几千像素,按区心算会让云
		# 永远算作没出界,飘走后不再补,屏幕上就一朵都看不到,11 月 5 日实机复现过 .
		# 形变会把云推到名义半长的约 1.5 倍,回收也跟着放宽,别在尾巴还露着时清掉 .
		var _gone := (_slot.x + _slot.z * 1.6 < _left) if WIND_DIR < 0.0 else (_slot.x - _slot.z * 1.6 > _right)
		if _gone:
			_slot = Vector4.ZERO
		cloudSlots[_i] = _slot
	# 保存还没到出生时间的待处理云 .
	var _remaining: Array = []
	# 推进每个待出生云的延迟计时 .
	for _item in cloudPending:
		_item["delay"] = float(_item["delay"]) - delta
		if float(_item["delay"]) <= 0.0:
			# 根据风向选出生边缘 .
			var _edge := _right if WIND_DIR < 0.0 else _left
			SpawnCloud(_edge, float(_item["y"]), float(_item.get("depth", 0.0)))
		else:
			_remaining.append(_item)
	cloudPending = _remaining
	# 统计当前场上还活着的云数 .
	var _activeCount := 0
	# 逐个槽位检查是否有云 .
	for _i in CLOUD_SLOTS:
		if cloudSlots[_i].z > 0.0:
			_activeCount += 1
	if cloudLingering and _activeCount == 0 and cloudPending.is_empty():
		# 这一趟全飘出视野了,关层,等下一次云天气 .
		cloudLingering = false
		WeatherCloud.visible = false
		return
	if not cloudLingering and cloudBatchActive:
		# 这一批全部飘出屏幕后才开始空档,避免两批重叠,越飘越密 .
		if _activeCount == 0 and cloudPending.is_empty():
			cloudBatchActive = false
			# 天气区生效时补得勤一点,不然云天气有一大半时间屏幕上没有云 .
			cloudSpawnTimer = randf_range(3.0, 9.0) if not cloudArea.is_empty() 				else randf_range(10.0, 30.0)
	elif not cloudLingering:
		cloudSpawnTimer -= delta
		if cloudSpawnTimer <= 0.0 and _activeCount == 0:
			cloudBatchActive = true
			cloudSpawnTimer = 0.0
			# 一波生成 1 到 3 朵,全部在场上没有云时生成,但每朵在视野外的深度
			# 各自随机,范围 0 到 3 格,进画面的时间自然错开,不会贴着同一条边排成竖列 .
			var _count := randi_range(1, 3)
			# 按本波数量生成待出生云条目 .
			for _k in _count:
				cloudPending.append({
					"y": PickCloudY(_origin.y, _view.y),
					"delay": 0.0,
					"depth": randf_range(0.0, CELL_DIAGONAL * 3.0),
				})
	# CanvasItem 的 uniform 数组在这个渲染器里传不进 GPU,八朵云各用一个 vec4 参数 .
	# 空批次时值恒为全零且已推过,逐帧推送是纯浪费,只在切换帧推一次 .
	if _activeCount == 0 and cloudPushEmpty:
		return
	cloudPushEmpty = _activeCount == 0
	# 保证三个云数据数组长度与云槽数一致,缺长度时补齐 .
	if cloudVariants.size() != CLOUD_SLOTS:
		cloudVariants.resize(CLOUD_SLOTS)
	if cloudTexIdx.size() != CLOUD_SLOTS:
		cloudTexIdx.resize(CLOUD_SLOTS)
	if cloudTexApplied.size() != CLOUD_SLOTS:
		cloudTexApplied.resize(CLOUD_SLOTS)
		cloudTexApplied.fill(-1)
	# 把每个云槽的位置,形状和贴图推给 shader .
	for _i in CLOUD_SLOTS:
		_material.set_shader_parameter("cloud%d" % _i, cloudSlots[_i])
		_material.set_shader_parameter("cloud%d_variant" % _i, float(cloudVariants[_i]))
		if cloudTexApplied[_i] != cloudTexIdx[_i]:
			cloudTexApplied[_i] = cloudTexIdx[_i]
			_material.set_shader_parameter("cloud_tex%d" % _i,
				CLOUD_TEXTURES[cloudTexIdx[_i]])


# 天气测试档,一次只开一种,暴雨档等于大雨加闪电加薄雾 .
func SetWeather(kind: StringName) -> void:
	WeatherRain.visible = false
	WeatherSnow.visible = false
	WeatherFog.visible = false
	WeatherFlash.visible = false
	match kind:
		# 小雨档只调雨层参数 .
		&"lightRain":
			ApplyRain(0.30, 90.0, 1.5, 0.10)
		&"heavyRain":
			ApplyRain(0.85, 170.0, 2.9, 0.16)
		&"storm":
			# 暴雨档在大雨基础上打开闪层并加一层薄雾 .
			ApplyRain(0.85, 170.0, 2.9, 0.16)
			WeatherFlash.visible = true
			ApplyFog(0.40)
		&"snow":
			# 雪档和雾档分别打开对应层,晴天档只关掉云影 .
			WeatherSnow.visible = true
		&"fog":
			ApplyFog(FOG_DENSITY_FALLBACK)
		&"clear":
			WeatherCloud.visible = false


# 切换测试风,起风时云飘得更快,雾也被吹散变薄 .
func ToggleWind() -> void:
	if windTarget > 0.0:
		windTarget = 0.0
		debugWindAmplitude = 0.0
		debugWindModerate = false
		PublishWind()
		return
	# 当前没风就切到微风档,并把测试旁路设成中风档再广播一次 .
	windTarget = windScaleLight
	debugWindAmplitude = windScaleModerate
	debugWindModerate = true
	PublishWind()


# 切换云阴影的显示 .
func ToggleCloudShadow() -> void:
	WeatherCloud.visible = not WeatherCloud.visible
	if WeatherCloud.visible:
		# 重新打开时不留上一轮的旧云,清空后等新的从屏幕右边生出来 .
		cloudSlots.fill(Vector4.ZERO)
		cloudPending.clear()
		cloudBatchActive = false
		cloudSpawnTimer = 1.5


# 卸载天气层,清掉运行时状态,关掉全部天气画面 .
func Teardown() -> void:
	tornDown = true
	worldEvents = null
	mapData = {}
	weatherTargets = {}
	weatherEffects = {}
	weatherRev = 0
	weatherSteadyRev = -1
	# 清空雨效果,淋雨档位,雷击雨片名单和闪电事件状态 .
	rainEffect = {}
	rainKind = ""
	stormPatches = []
	flashPatch = {}
	boltTimer = 0.0
	flashActive = false
	flashElapsed = -1.0
	flashSeed = 0.0
	# 复位落点格和空事件标记,避免残留上一张图的闪电 .
	boltCell = Vector2i(-1, -1)
	flashIdle = true
	# 闪层的推送指纹一起清,换图后遮罩要按新图的雨片重推一次 .
	flashAreaKey = Vector3.ZERO
	flashHostKey = Vector3i(-1, -1, -1)
	cloudArea = {}
	cloudPending.clear()
	cloudBatchActive = false
	cloudLingering = false
	# 清掉云层状态,形状序号,贴图序号,雨遮罩图和风值推送记录 .
	cloudSpawnTimer = 0.0
	cloudVariants.fill(0)
	cloudTexIdx.fill(0)
	cloudTexApplied.fill(-1)
	rainMaskImage = null
	rainMaskTexture = null
	wind = 0.0
	# 重置风的运行值和测试旁路,风域停风消息下面再单独发 .
	windTarget = 0.0
	windApplied = -1.0
	windTime = 0.0
	windTimeApplied = 0.0
	debugWindAmplitude = 0.0
	debugWindModerate = false
	# 还有风域在外面生效就先发一条风停消息,树那一侧不等下一条消息,当拍就开始收摆 .
	if not windZonesSent.is_empty():
		windZonesSent = []
		Kernel.Events.Dispatch(Topics.WEATHER_WIND, {"zones": [], "moderate": false, "dir": WIND_DIR})
	fogDensityBase = 0.0
	fogRuntime = false
	fogFade = 1.0
	fogFadeApplied = -1.0
	fogBaseApplied = -1.0
	# 风循环与雾层的世界换算指纹一起清,下一张图从满浓度重新开始,第一节拍也重新摇 .
	fogPhase = FogPhase.CALM
	fogWait = 0.0
	fogOriginApplied = Vector2(INF, INF)
	fogZoomApplied = -1.0
	if WeatherRain != null:
		WeatherRain.visible = false
	if WeatherSnow != null:
		WeatherSnow.visible = false
		# 取雪层材质,卸载时把雪的风程清零 .
		var _snowMaterial := WeatherSnow.material as ShaderMaterial
		if _snowMaterial != null:
			_snowMaterial.set_shader_parameter("wind_time", 0.0)
	if WeatherFog != null:
		WeatherFog.visible = false
	if WeatherFlash != null:
		WeatherFlash.visible = false
	if WeatherCloud != null:
		WeatherCloud.visible = false


# 平滑天气效果强度,按当前帧间隔把各天气强度推向目标值,消失中的天气保留到强度归零 .
func SmoothWeatherEffects(delta: float) -> Dictionary:
	# 平滑后的天气效果表 .
	var _result: Dictionary = {}
	# 先处理目标表里的每一种天气 .
	for _rawKind in weatherTargets.keys():
		# 当前天气种类名 .
		var _kind := str(_rawKind)
		# 当前天气的目标数据 .
		var _target: Dictionary = weatherTargets[_rawKind]
		if not weatherEffects.has(_kind):
			_result[_kind] = _target
			continue
		# 复制目标数据,下面只改强度字段 .
		var _entry := _target.duplicate()
		_entry["strength"] = move_toward(float(weatherEffects[_kind]["strength"]),
			float(_target["strength"]), WEATHER_STRENGTH_RATE * delta)
		_result[_kind] = _entry
	# 再处理已经消失但还在淡出的天气 .
	for _rawKind in weatherEffects.keys():
		# 当前淡出天气的种类名 .
		var _kind := str(_rawKind)
		if _result.has(_kind) or weatherTargets.has(_kind):
			continue
		# 复制上一拍的天气数据作为淡出起点 .
		var _fading: Dictionary = (weatherEffects[_kind] as Dictionary).duplicate()
		# 强度按固定速度往 0 靠 .
		var _strength := move_toward(float(_fading["strength"]), 0.0, WEATHER_STRENGTH_RATE * delta)
		if _strength <= 0.01:
			continue
		_fading["strength"] = _strength
		_result[_kind] = _fading
	return _result


# 汇总玩家脚下生效的天气,遍历排班里的活跃天气,按距离和软边算出强度,同种天气取最强的一片 .
func CollectWeatherEffects(heroCell: Vector2i) -> Dictionary:
	# 保存玩家脚下的各类天气效果 .
	var _effects: Dictionary = {}
	# 英雄所在格的像素坐标 .
	var _heroPx := WORLD_LOGIC.CellCenter(heroCell, MapH, tile)
	# 遍历排班里的活跃天气 .
	for _raw in worldEvents.ActiveWeather():
		# 当前天气条目 .
		var _entry: Dictionary = _raw
		# 天气圆心的像素坐标 .
		var _center := WORLD_LOGIC.CellCenter(_entry["cell"], MapH, tile)
		# 天气圆的像素半径 .
		var _radiusPx := float(_entry["radius"]) * CELL_DIAGONAL
		# 软边宽度,至少 90 像素 .
		var _soft := maxf(_radiusPx * 0.22, 90.0)
		# 英雄到天气圆心的像素距离 .
		var _dist := _heroPx.distance_to(_center)
		# 按距离算出的生效强度 .
		var _strength := 0.0
		if _dist <= _radiusPx - _soft:
			_strength = 1.0
		elif _dist < _radiusPx:
			_strength = 1.0 - (_dist - (_radiusPx - _soft)) / _soft
		if _strength <= 0.01:
			continue
		# 取天气种类名 .
		var _kind := str(_entry["kind"])
		# 看同种天气之前是否已收录 .
		var _prev: Dictionary = _effects.get(_kind, {})
		if _prev.is_empty() or float(_prev["strength"]) < _strength:
			_effects[_kind] = {
				"center": _center, "radius": _radiusPx,
				"soft": _soft, "strength": _strength,
				"cell": _entry["cell"], "cells": int(_entry["radius"]),
				"density": float(_entry.get("density", FOG_DENSITY_FALLBACK)),
			}
	return _effects


# 从玩家脚下生效的天气里挑出能打雷的雨,只认玩家正淋着的那档最强雨,和 ApplyWeatherEffects 选雨层画面的规则一致 .
func CollectRainPatches(effects: Dictionary) -> Array[Dictionary]:
	# 保存能打雷的雨片名单 .
	var _patches: Array[Dictionary] = []
	if worldEvents == null or not worldEvents.has_method("RainAllowsLightning"):
		return _patches
	# 玩家正淋着的最强雨档名 .
	var _kind := ""
	# 当前最强雨档的强度 .
	var _strength := 0.0
	# 从大到小检查三档雨,挑强度最高的一档 .
	for _candidate in ["heavyRain", "moderateRain", "lightRain"]:
		if not effects.has(_candidate):
			continue
		if float(effects[_candidate]["strength"]) <= _strength:
			continue
		_kind = _candidate
		_strength = float(effects[_candidate]["strength"])
	# 没挑到雨档或这一档没勾闪电时直接返回空名单 .
	if _kind.is_empty():
		return _patches
	if not bool(worldEvents.call("RainAllowsLightning", _kind)):
		return _patches
	# 取选中雨档的效果数据 .
	var _entry: Dictionary = effects[_kind]
	# 检查这一档雨是否允许落雷 .
	var _thunder: bool = worldEvents.has_method("RainAllowsThunder") \
		and bool(worldEvents.call("RainAllowsThunder", _kind))
	# 把选中雨档的格子和圆参数打包成雷击雨片 .
	_patches.append({
		"kind": _kind,
		"cell": _entry["cell"],
		"center": _entry["center"],
		"radius": float(_entry["radius"]),
		"soft": float(_entry["soft"]),
		"thunder": _thunder,
	})
	return _patches


# 渲染侧刷新,天气圆钉在世界坐标上,镜头一动手就要重算它的屏幕位置 .
func UpdateWeatherFrame(delta: float) -> void:
	if MapRoot == null:
		return
	RefreshWeatherAnchor(WeatherRain, rainEffect)
	RefreshWeatherAnchor(WeatherSnow, weatherEffects.get("snow", {}))
	# 雾层不再钉屏幕坐标,花纹与范围都在世界里,镜头一动只重推原点与缩放 .
	RefreshFogCamera()
	# 闪层钉在玩家正淋着的那圈雨上,不在雨里时名单为空,闪层整层关掉,不渲染也不触发 .
	RefreshFlashArea()
	if WeatherRain.visible and not rainEffect.is_empty():
		# 取雨层材质,把地图屏幕原点推给水花反查 .
		var _rainMat := WeatherRain.material as ShaderMaterial
		if _rainMat != null:
			_rainMat.set_shader_parameter("map_screen_origin", MapRoot.position)
	# 雪格也锚在世界坐标,镜头一动就重推 MapRoot 的屏幕原点,雪不会跟着屏幕滑 .
	if WeatherSnow.visible:
		# 取雪层材质,把地图屏幕原点推给雪格 .
		var _snowMat := WeatherSnow.material as ShaderMaterial
		if _snowMat != null:
			_snowMat.set_shader_parameter("map_screen_origin", MapRoot.position)
	TickLightning(delta)


# 雷电统一时间轴,每满闪电节拍间隔就起一次闪电事件 .
func TickLightning(delta: float) -> void:
	if not FlashAllowed():
		boltTimer = 0.0
		StopFlashEvent()
		return
	# 有事件在走时推进计时,超过事件时长就收尾 .
	if flashActive:
		flashElapsed += delta
		if flashElapsed > FLASH_EVENT_SECONDS:
			flashActive = false
			debugFlash = false
	# 累加闪电节拍计时,到点就起一次新事件并把状态推给 shader .
	boltTimer += delta
	if boltTimer >= LIGHTNING_PERIOD:
		boltTimer = 0.0
		StartLightningEvent()
	PushFlashEvent()


# 一次闪电事件,宿主就是玩家正淋着的那片雨,白闪只亮在它的圆里,雨外不许亮,之后再摇雷 .
func StartLightningEvent() -> void:
	# 名单为空说明玩家没淋着勾了闪电的雨,不能劈一朵玩家不该看见的雷 .
	if stormPatches.is_empty():
		return
	flashActive = true
	# 闪层跟事件窗口走,11 月 22 日为性能改成这样,事件外的整帧输出本就是全透明,strikeTime 为负 1,
	# 整层关掉能省一层全屏混合,开层要早于结尾那次遮罩重推,宿主圆心才带得上当前镜头 .
	WeatherFlash.visible = true
	flashElapsed = 0.0
	flashSeed = randf() * 10.0
	boltCell = Vector2i(-1, -1)
	# 取名单里的第一片雨作为宿主 .
	var _host: Dictionary = stormPatches[0]
	if bool(_host["thunder"]) and randf() < ThunderChance():
		# 落点在这片雨自己的覆盖范围里抽一次,镜头移动也不重抽 .
		var _cell := StrikeCell(_host)
		if _cell.x >= 0:
			boltCell = _cell
			LightningStrikeRequested.emit(_cell)
			if worldEvents != null and worldEvents.has_method("ReportDisaster"):
				worldEvents.call("ReportDisaster", "thunder", _cell, 2)
	flashPatch = _host
	# 宿主换成这一片,闪层遮罩当场重推一次,别让这一帧的闪亮在上一次的雨圈里 .
	RefreshFlashArea()


# 测试面板入口,立刻劈一次,绕开排班勾选与触发几率 .
func DebugStrikeLightning(cell: Vector2i) -> void:
	debugFlash = true
	flashActive = true
	WeatherFlash.visible = true
	flashElapsed = 0.0
	flashSeed = randf() * 10.0
	# 重置调试闪电事件的状态,计时从 0 开始,种子重新随机 .
	boltCell = cell
	if not rainEffect.is_empty():
		flashPatch = rainEffect
	else:
		# 没有生效雨片时,临时拼一片半径 6 格的大雨圆作为宿主 .
		flashPatch = {
			"kind": "heavyRain",
			"cell": cell,
			"center": WORLD_LOGIC.CellCenter(cell, MapH, tile),
			"radius": 6.0 * CELL_DIAGONAL,
			"soft": 90.0,
			"thunder": true,
		}
	# 宿主就绪后重推闪层遮罩,抛出雷击信号并按需上报灾害 .
	RefreshFlashArea()
	LightningStrikeRequested.emit(cell)
	if worldEvents != null and worldEvents.has_method("ReportDisaster"):
		worldEvents.call("ReportDisaster", "thunder", cell, 2)


# 把这一拍的事件状态推给 shader,strikeTime 驱动三连闪,boltX 用落点格当下的屏幕横向比例 .
func PushFlashEvent() -> void:
	if WeatherFlash == null:
		return
	# 取闪层材质 .
	var _material := WeatherFlash.material as ShaderMaterial
	if _material == null:
		return
	if not flashActive or MapRoot == null:
		if flashIdle:
			return
		flashIdle = true
		_material.set_shader_parameter("strike_time", -1.0)
		_material.set_shader_parameter("bolt_x", -1.0)
		# 事件走完,整层关到下一次事件,旧版这里保持可见会空烧一整层全屏混合 .
		WeatherFlash.visible = false
		return
	flashIdle = false
	_material.set_shader_parameter("strike_time", flashElapsed)
	_material.set_shader_parameter("bolt_seed", flashSeed)
	if boltCell.x < 0:
		# 只闪不劈,屏幕亮三下,天上不出现任何白光 .
		_material.set_shader_parameter("bolt_x", -1.0)
		return
	# 落点格的屏幕坐标 .
	var _screen := MapRoot.position \
		+ WORLD_LOGIC.CellCenter(boltCell, MapH, tile) * CameraZoom
	# UV 的分母和 shader 的 rectPx 取同一份,天气层都是整屏 Rect,雨层尺寸就是 rectPx .
	var _width := 0.0
	# 用来算纵向比例的屏幕高度 .
	var _height := 0.0
	if WeatherRain != null:
		_width = WeatherRain.size.x
		_height = WeatherRain.size.y
	# 雨层缺尺寸时退回闪层尺寸,最后把落点换算成横向和纵向比例 .
	if _width <= 0.0:
		_width = WeatherFlash.size.x
	if _height <= 0.0:
		_height = WeatherFlash.size.y
	_material.set_shader_parameter("bolt_x", _screen.x / _width if _width > 0.0 else -1.0)
	_material.set_shader_parameter("bolt_bottom", clampf(_screen.y / _height, 0.05, 0.95) if _height > 0.0 else 0.82)


# 没有闪电事件时清掉事件状态,并把闪层关到不可见且 areaOn 为 0 .
func StopFlashEvent() -> void:
	flashActive = false
	flashElapsed = -1.0
	flashSeed = 0.0
	boltCell = Vector2i(-1, -1)
	debugFlash = false
	if WeatherFlash != null and WeatherFlash.visible:
		# 雨层尺寸,作为遮罩的整屏矩形 .
		var _rect := WeatherRain.size if WeatherRain != null else Vector2.ZERO
		ApplyWeatherMask(WeatherFlash, {}, _rect)
	PushFlashEvent()


# 闪不闪的门槛,玩家正淋着的那档雨勾了闪电才亮 .
func FlashAllowed() -> bool:
	return debugFlash or not stormPatches.is_empty()


# 闪层的开关与遮罩,白闪只亮在这一次的宿主雨片里,雨没覆盖的地方不许打闪电,一片合格雨都不剩时整层关掉 .
func RefreshFlashArea() -> void:
	if WeatherFlash == null:
		return
	# 取雨层尺寸,没有雨层时退回闪层尺寸 .
	var _rect := WeatherRain.size if WeatherRain != null else WeatherFlash.size
	# 取当前宿主雨片,不允许闪电时为空 .
	var _host: Dictionary = flashPatch if FlashAllowed() else {}
	# 宿主雨片的格子与半径键值 .
	var _hostKey := Vector3i(-1, -1, -1)
	if not _host.is_empty():
		# 宿主雨片所在的地图格 .
		var _hostCell: Vector2i = _host["cell"]
		_hostKey = Vector3i(_hostCell.x, _hostCell.y, int(_host["radius"]))
	# 闪层推送指纹,由屏幕尺寸和是否有宿主组成 .
	var _key := Vector3(_rect.x, _rect.y, 1.0 if not _host.is_empty() else 0.0)
	if _key == flashAreaKey and _hostKey == flashHostKey:
		if not _host.is_empty():
			RefreshWeatherAnchor(WeatherFlash, _host)
		return
	# 指纹变了就记下来,没有宿主就清空遮罩,否则按宿主重写遮罩 .
	flashAreaKey = _key
	flashHostKey = _hostKey
	if _host.is_empty():
		ApplyWeatherMask(WeatherFlash, {}, _rect)
		return
	ApplyWeatherMask(WeatherFlash, _host, _rect)
	# 宿主在而事件不在时,也就是两次闪电之间,层保持关着,别被上面的通用开层写回去 .
	WeatherFlash.visible = flashActive
	# 取闪层材质,写入固定亮度 .
	var _material := WeatherFlash.material as ShaderMaterial
	if _material != null:
		_material.set_shader_parameter("strength", FLASH_STRENGTH)
	RefreshWeatherAnchor(WeatherFlash, _host)


# 每次闪电落雷的几率,范围 0 到 1,读 Editor 的雷击触发几率,没配时按 0.08 兜底 .
func ThunderChance() -> float:
	# 默认先用兜底几率 .
	var _chance := THUNDER_CHANCE_FALLBACK
	if worldEvents != null and worldEvents.has_method("ThunderChance"):
		# 读取排班件配置的落雷几率 .
		var _value := float(worldEvents.call("ThunderChance"))
		if _value >= 0.0:
			_chance = _value
	return clampf(_chance, 0.0, 1.0)


# 刷新某层天气圆的屏幕圆心,按地图根节点位置和镜头缩放换算 .
func RefreshWeatherAnchor(layer: ColorRect, effect: Dictionary) -> void:
	if layer == null or not layer.visible or effect.is_empty():
		return
	# 取当前天气层的材质 .
	var _material := layer.material as ShaderMaterial
	if _material == null:
		return
	_material.set_shader_parameter("area_center",
		MapRoot.position + (effect["center"] as Vector2) * CameraZoom)


# 应用天气效果,选出玩家正淋着的最强雨档,写入雨雪雾的风 shader 参数和显隐 .
func ApplyWeatherEffects(effects: Dictionary) -> void:
	# 以雨层尺寸作为整屏遮罩矩形 .
	var _rect := WeatherRain.size
	# 这一拍选出的雨档名 .
	var _rainKind := ""
	# 选出的雨档强度 .
	var _rainStrength := 0.0
	# 记下变化前的雨档,用来判断要不要发通知 .
	var _prevRainKind := _rainKind
	# 从大到小找强度最高的雨档 .
	for _kind in ["heavyRain", "moderateRain", "lightRain"]:
		if effects.has(_kind) and float(effects[_kind]["strength"]) > _rainStrength:
			_rainKind = str(_kind)
			_rainStrength = float(effects[_kind]["strength"])
	if _rainKind.is_empty():
		_rainKind = ""
		rainEffect = {}
		ApplyWeatherMask(WeatherRain, {}, _rect)
	else:
		# 记住玩家此刻淋的那一档雨,闪电和落雷只看这一档自己的勾选 .
		self.rainKind = _rainKind
		# 取选中的雨片数据 .
		var _chosen: Dictionary = effects[_rainKind]
		rainEffect = _chosen
		ApplyWeatherMask(WeatherRain, _chosen, _rect)
		# 取雨层材质,写入雨档参数 .
		var _rainMat := WeatherRain.material as ShaderMaterial
		if _rainMat != null:
			# 取该雨档的强度参数预设 .
			var _preset: Dictionary = RAIN_PRESETS[_rainKind]
			_rainMat.set_shader_parameter("intensity", float(_preset["intensity"]) * _rainStrength)
			_rainMat.set_shader_parameter("density", float(_preset["density"]))
			_rainMat.set_shader_parameter("fall_speed", float(_preset["speed"]))
			_rainMat.set_shader_parameter("slant", float(_preset["slant"]))
			# 水花按屏幕像素反查世界格,镜头一动就要跟着更新地图的屏幕原点 .
			_rainMat.set_shader_parameter("map_screen_origin", MapRoot.position)

	if effects.has("snow"):
		ApplyWeatherMask(WeatherSnow, effects["snow"], _rect)
		# 取雪层材质,写入雪强 .
		var _snowMat := WeatherSnow.material as ShaderMaterial
		if _snowMat != null:
			_snowMat.set_shader_parameter("intensity",
				0.85 * float(effects["snow"]["strength"]))
	else:
		ApplyWeatherMask(WeatherSnow, {}, _rect)

	if effects.has("fog"):
		ApplyFogMask(effects["fog"], _rect)
		# 基准浓度等于这片雾落地时按 Editor 区间摇出来的那个值,再乘玩家离雾心的深浅 .
		fogDensityBase = float(effects["fog"].get("density", FOG_DENSITY_FALLBACK)) \
			* float(effects["fog"]["strength"])
		fogRuntime = true
	else:
		ApplyFogMask({}, _rect)
		if fogRuntime:
			fogRuntime = false
			fogDensityBase = 0.0
			# 这片雾到点散了,循环退回没风那一档,下一片雾从满浓度重新开始 .
			fogPhase = FogPhase.CALM
			fogWait = 0.0

	# 闪层这里不管,它由 RefreshFlashArea 自己定开关与遮罩,开关取决于玩家脚下那片雨 .
	# 不要在这里按雨强推强度,白闪的亮灭由事件与开关决定,乘雨强会让闪忽明忽暗 .

	# 风是独立通道,只改雨雪雾的倾斜和流速,不和它们抢启停 .
	# 天气层不区分档位,不管来的是微风还是中风,推给雨/雪/雾/云影的一律是微风那一格的风值,
	# 和拆档前一直沿用的规则一模一样,档位只进风域消息,树那一侧自己处理 .
	windTarget = 0.0
	# 遍历风的两档,看哪一档正在生效 .
	for _raw in ConstDefine.WIND_KINDS:
		# 当前风档名 .
		var _tier := str(_raw)
		if not effects.has(_tier):
			continue
		# 当前风档的生效强度 .
		var _strength := float(effects[_tier]["strength"])
		windTarget = maxf(windTarget, _strength * windScaleLight)
	if effects.has("cloud"):
		if cloudArea.is_empty():
			# 第一次进入云区时清空旧云,重置批次状态和首批出生倒计时 .
			cloudSlots.fill(Vector4.ZERO)
			cloudPending.clear()
			cloudBatchActive = false
			cloudSpawnTimer = 1.0
		cloudArea = {
			"center": effects["cloud"]["center"],
			"radius": effects["cloud"]["radius"],
		}
		# 记录云区范围并打开云层,没有云天气时进入停云分支 .
		cloudLingering = false
		WeatherCloud.visible = true
	else:
		cloudArea = {}
		cloudPending.clear()
		# 检查场上是否还有没飘走的云 .
		var _anyCloud := false
		# 逐槽查看云的半长是否为正 .
		for _slot in cloudSlots:
			if _slot.z > 0.0:
				_anyCloud = true
				break
		if _anyCloud:
			# 视野里的云不凭空消失,停止刷新新云,等它们自己飘出去再关层 .
			cloudLingering = true
		else:
			cloudLingering = false
			WeatherCloud.visible = false

	# 淋雨档位真变了才通知,空字符串表示雨停,必须放在 shader 参数写完之后,
	# 收听方雨声模块要立刻读雨区查询拿雨区中心和半径,早了会读到上一拍的空状态 .
	if _rainKind != _prevRainKind:
		RainStateChanged.emit(_rainKind)


# 雷击落点,在玩家正淋着的这片雨的天气圆里随机挑一格地图格,格心要落在圆的像素半径内 .
func StrikeCell(effect: Dictionary) -> Vector2i:
	if effect.is_empty():
		return Vector2i(-1, -1)
	# 天气圆圆心的像素坐标 .
	var _center: Vector2 = effect["center"]
	# 天气圆的像素半径 .
	var _radius := float(effect["radius"])
	# 天气圆所在格的基准格 .
	var _base: Vector2i = effect["cell"]
	# 外接方形换算成格数,横向一格 tile.x 像素,纵向一格 tile.y 像素 .
	var _reach := int(ceilf(_radius * (1.0 / tile.x + 1.0 / tile.y)))
	# 最多尝试 60 次,在圆内随机挑格 .
	for _attempt in 60:
		# 在基准格周围随机偏移出一格 .
		var _cell := Vector2i(
			_base.x + randi_range(-_reach, _reach),
			_base.y + randi_range(-_reach, _reach))
		if not WORLD_LOGIC.InBounds(_cell, MapW, MapH):
			continue
		if WORLD_LOGIC.CellCenter(_cell, MapH, tile).distance_to(_center) > _radius:
			continue
		return _cell
	return Vector2i(-1, -1)


# 把某一层天气限制在屏幕上的一个圆里 .
func ApplyWeatherMask(layer: ColorRect, effect: Dictionary, rect: Vector2) -> void:
	layer.visible = not effect.is_empty()
	# 取这一层天气的材质 .
	var _material := layer.material as ShaderMaterial
	if _material == null:
		return
	_material.set_shader_parameter("rect_px", rect)
	if effect.is_empty():
		_material.set_shader_parameter("area_on", 0.0)
		return
	# 把天气圆圆心换算成屏幕坐标 .
	var _screenCenter := MapRoot.position + (effect["center"] as Vector2) * CameraZoom
	_material.set_shader_parameter("area_center", _screenCenter)
	_material.set_shader_parameter("area_radius", float(effect["radius"]) * CameraZoom)
	_material.set_shader_parameter("area_soft", float(effect["soft"]) * CameraZoom)
	_material.set_shader_parameter("area_on", 1.0)


# 雾层的范围与浓淡,走世界坐标,不走屏幕那套 area 参数,其余几层照旧钉屏幕圆 .
func ApplyFogMask(effect: Dictionary, rect: Vector2) -> void:
	WeatherFog.visible = not effect.is_empty()
	# 取雾层材质 .
	var _material := WeatherFog.material as ShaderMaterial
	if _material == null:
		return
	_material.set_shader_parameter("rect_px", rect)
	# 没有雾时关掉雾区,有雾时写入世界坐标下的圆心,半径和软边 .
	if effect.is_empty():
		_material.set_shader_parameter("area_on", 0.0)
		return
	_material.set_shader_parameter("world_center", effect["center"])
	_material.set_shader_parameter("world_radius", float(effect["radius"]))
	_material.set_shader_parameter("world_soft", float(effect["soft"]))
	_material.set_shader_parameter("area_on", 1.0)
	PushFogCamera(_material)


# 渲染拍,镜头挪了就把世界换算的两个数补推一次,没挪不推 .
func RefreshFogCamera() -> void:
	if WeatherFog == null or not WeatherFog.visible or MapRoot == null:
		return
	# 取雾层材质,只有它可见时才推送 .
	var _material := WeatherFog.material as ShaderMaterial
	if _material != null:
		PushFogCamera(_material)


# 推屏幕像素到世界像素的两个换算数,即 MapRoot 在屏幕上的原点和镜头缩放 .
func PushFogCamera(material: ShaderMaterial) -> void:
	if MapRoot == null:
		return
	if fogOriginApplied == MapRoot.position and is_equal_approx(fogZoomApplied, CameraZoom):
		return
	fogOriginApplied = MapRoot.position
	fogZoomApplied = CameraZoom
	material.set_shader_parameter("origin_screen", MapRoot.position)
	material.set_shader_parameter("world_zoom", CameraZoom)


# 雨层水花的立绘遮罩,建筑/石头/山体这些高物件的画面位置会落到它们背后的地面格上,那里常常还在迷雾里 .
func UpdateRainPropMask(delta: float) -> void:
	if WeatherRain == null or not WeatherRain.visible or rainMaskImage == null:
		return
	rainMaskTimer -= delta
	if rainMaskTimer > 0.0:
		return
	rainMaskTimer = RAIN_MASK_PERIOD
	# 遮罩只跟镜头位置,雨层尺寸和可见立绘位置有关,这一拍先取指纹,和上一拍一样就跳过,
	# 连同贴图上传一起省掉,尺寸也进指纹,窗口缩放后遮罩的比例尺变了,该重画的必须重画 .
	if MapRoot == null:
		return
	# 取当前可见立绘的节点表 .
	var _tokens := PropScanList()
	# 算出可见立绘的指纹 .
	var _tokenHash := VisibleTokenHash(_tokens)
	# 取雨层的屏幕尺寸 .
	var _screen := WeatherRain.size
	if MapRoot.position == rainMaskCam and _tokenHash == rainMaskTokens \
			and _screen == rainMaskScreen:
		return
	rainMaskCam = MapRoot.position
	rainMaskTokens = _tokenHash
	rainMaskScreen = _screen
	rainMaskImage.fill(Color.BLACK)
	if _screen.x <= 0.0 or _screen.y <= 0.0:
		# 尺寸归零时遮罩清空就够了,尺寸回来时指纹对不上,下一拍自己重画 .
		return
	# 屏幕像素到遮罩像素的缩放比例 .
	var _scale := Vector2(float(RAIN_MASK_W), float(RAIN_MASK_H)) / _screen
	# 遮罩的整张矩形范围 .
	var _bounds := Rect2i(0, 0, RAIN_MASK_W, RAIN_MASK_H)
	# 遍历每个可见立绘,把它的位置写进遮罩 .
	for _token in _tokens:
		if not is_instance_valid(_token):
			continue
		if not _token.visible or not _token.has_meta("drawnRect") or not _token.has_meta("tex"):
			continue
		# 立绘在父节点里的绘制矩形 .
		var _drawn: Rect2 = _token.get_meta("drawnRect")
		# 立绘使用的贴图 .
		var _texture: Texture2D = _token.get_meta("tex")
		if _texture != null:
			# 用遮挡那套 96 乘 96 alpha 缩略图把矩形收紧到实际不透明范围,别把透明留白算成物件 .
			var _alpha := alphaLookup.call(_texture) as Image
			if _alpha != null and _alpha.get_width() > 0 and _alpha.get_height() > 0:
				# 取贴图 alpha 缩略图里的不透明范围 .
				var _used := UsedRectFor(_texture, _alpha)
				# alpha 缩略图的尺寸 .
				var _alphaSize := Vector2(_alpha.get_width(), _alpha.get_height())
				if _used.size.x > 0 and _used.size.y > 0:
					_drawn = Rect2(
						_drawn.position + _drawn.size * (Vector2(_used.position) / _alphaSize),
						_drawn.size * (Vector2(_used.size) / _alphaSize))
		if _drawn.size.x <= 0.0 or _drawn.size.y <= 0.0:
			continue
		# 立绘的全局变换 .
		var _xform := _token.get_global_transform()
		# 绘制矩形左上角的全局坐标 .
		var _p0 := _xform * _drawn.position
		# 绘制矩形右下角的全局坐标 .
		var _p1 := _xform * (_drawn.position + _drawn.size)
		# 变换后的全局矩形 .
		var _rect := Rect2(_p0, _p1 - _p0)
		# 换算到遮罩像素坐标并向外取整 .
		var _maskRect := Rect2i(
			Vector2i(floori(_rect.position.x * _scale.x), floori(_rect.position.y * _scale.y)),
			Vector2i(ceili(_rect.size.x * _scale.x), ceili(_rect.size.y * _scale.y)))
		_maskRect = _maskRect.intersection(_bounds).grow(-1)
		if _maskRect.size.x <= 0 or _maskRect.size.y <= 0:
			continue
		rainMaskImage.fill_rect(_maskRect, Color.WHITE)
	rainMaskTexture.update(rainMaskImage)


# Objects 子节点增删的置脏钩子,不在信号里改缓存,留给下一次扫描重建 .
func MarkPropScanDirty(_node: Node = null) -> void:
	propScanDirty = true


# 可见立绘的指纹,按遍历顺序把每张可见立绘滚进一个整数 .
func VisibleTokenHash(tokens: Array[Control]) -> int:
	# 累积起来的指纹值 .
	var _total := 0
	# 遍历节点表里的每个立绘 .
	for _token in tokens:
		if not is_instance_valid(_token) or not _token.visible:
			continue
		# 取立绘的全局变换 .
		var _xform := _token.get_global_transform()
		# 贴图实例编号,没有贴图时保持 0 .
		var _texId := 0
		if _token.has_meta("tex"):
			# 取立绘贴图 .
			var _tex := _token.get_meta("tex") as Texture2D
			if _tex != null:
				_texId = int(_tex.get_instance_id())
		# 把节点编号,位置,尺寸,旋转,缩放和贴图编号一起滚进指纹 .
		_total = (_total * 1000003 \
			+ _token.get_instance_id() \
			+ int(_xform.origin.x) * 7919 + int(_xform.origin.y) * 104729 \
			+ int(_token.size.x) + int(_token.size.y) * 31 \
			+ int(_xform.get_rotation() * 4096.0) \
			+ int(_xform.get_scale().x * 4096.0) \
			+ int(_xform.get_scale().y * 4096.0) * 131 \
			+ int(_texId)) & 0x7FFFFFFF
	return _total


# 扫描用的 Control 子节点表,脏了或子节点总数对不上才重建,其余扫描直接复用 .
func PropScanList() -> Array[Control]:
	# 通过回调取 Objects 下的拍平子节点表,没有回调时退回直接取子节点 .
	var _flat: Array = orderChildrenCb.call() if orderChildrenCb.is_valid() \
		else (ObjectsLayer.get_children() if ObjectsLayer != null else [])
	# 当前子节点总数 .
	var _count := _flat.size()
	if not propScanDirty and propChildCount == _count:
		return propScanCache
	propScanDirty = false
	propChildCount = _count
	# 重建后的可见节点表 .
	var _list: Array[Control] = []
	# 过滤出不在对象池停放中的 Control 节点 .
	for _child in _flat:
		# 池停放中的节点原地留在层里,不再搬去 Kernel,雨遮罩扫描要跳过 .
		if NodePoolService.IsIdle(_child):
			continue
		if _child is Control:
			_list.append(_child)
	propScanCache = _list
	return _list


# 缓存不会变的结果,同一贴图的 alpha 缩略图不会变,不透明范围只算一次 .
func UsedRectFor(texture: Texture2D, alpha: Image) -> Rect2i:
	# 用贴图实例编号做缓存键 .
	var _key := texture.get_instance_id()
	if propUsedRects.has(_key):
		return propUsedRects[_key]
	# 算出缩略图的不透明范围 .
	var _used := alpha.get_used_rect()
	propUsedRects[_key] = _used
	return _used


# 测试用直接应用雨层参数,写入雨层 shader 并显示雨层 .
func ApplyRain(intensity: float, density: float, speed: float, slant: float) -> void:
	# 取雨层材质 .
	var _material := WeatherRain.material as ShaderMaterial
	if _material != null:
		_material.set_shader_parameter("intensity", intensity)
		_material.set_shader_parameter("density", density)
		_material.set_shader_parameter("fall_speed", speed)
		_material.set_shader_parameter("slant", slant)
	WeatherRain.visible = true


# 测试用直接应用雾层浓度,写入雾层 shader 并显示雾层 .
func ApplyFog(density: float) -> void:
	fogDensityBase = density
	fogRuntime = false
	# 取雾层材质 .
	var _material := WeatherFog.material as ShaderMaterial
	if _material != null:
		_material.set_shader_parameter("density", density * fogFade)
	WeatherFog.visible = true


# 更新风值与雾的淡变,把新的风值推给雨雪雾云四层 shader .
func UpdateWind(delta: float) -> void:
	wind = move_toward(wind, windTarget, delta * 0.4)
	UpdateFogFade(delta)
	# 雪的风程在这里按平滑后的风值积分,起风或停风只改横漂速度本身,
	# 不能像旧版那样让 shader 直接算 TIME 乘 wind,TIME 越跑越大,换风那几秒会整片横扫 .
	# 只累加不回绕,float32 跑到几小时也只有零点几像素的量化,不存在精度问题 .
	windTime += wind * delta
	if absf(windTime - windTimeApplied) >= 0.0005:
		windTimeApplied = windTime
		# 取雪层材质,推送风程参数 .
		var _snowPhase := WeatherSnow.material as ShaderMaterial
		if _snowPhase != null:
			_snowPhase.set_shader_parameter("wind_time", windTime)
	if absf(wind - windApplied) < 0.004:
		return
	# 推给天气层的那一条风值,在应用画面时就已经乘过微风那一格,档位不混进来,
	# 所以雨/雪/雾/云影拿到的数和拆档前一直沿用时一模一样,连单位都没变 .
	# 树不从这条通道取值,树的风域消息在 UpdateRuntime 里发,UpdateWind 不再碰风摆材质 .
	var _applied := wind
	windApplied = wind
	# 取雾层材质,推送风值和风向 .
	var _fogMaterial := WeatherFog.material as ShaderMaterial
	if _fogMaterial != null:
		_fogMaterial.set_shader_parameter("wind", _applied)
		_fogMaterial.set_shader_parameter("wind_dir", WIND_DIR)
	# 取云层材质,推送风值 .
	var _cloudMaterial := WeatherCloud.material as ShaderMaterial
	if _cloudMaterial != null:
		_cloudMaterial.set_shader_parameter("wind", _applied)
	# 风推雨和雪,雨只倾斜不加速,雪只把横漂速度按风值轻推,下坠不受风影响 .
	var _rainMaterial := WeatherRain.material as ShaderMaterial
	if _rainMaterial != null:
		_rainMaterial.set_shader_parameter("wind", _applied)
		_rainMaterial.set_shader_parameter("wind_dir", WIND_DIR)
	# 取雪层材质,推送风值和风向 .
	var _snowMaterial := WeatherSnow.material as ShaderMaterial
	if _snowMaterial != null:
		_snowMaterial.set_shader_parameter("wind", _applied)
		_snowMaterial.set_shader_parameter("wind_dir", WIND_DIR)


# 起风后雾不是一次吹散就完事,11 月 4 日按用户要求改成循环,快速吹散,等一段,慢慢重聚,再等一段,又被吹散,这样一轮轮走到风停或者这片雾到点消失 .
func UpdateFogFade(delta: float) -> void:
	if windTarget <= FOG_WIND_ON_THRESHOLD:
		# 风散了就不跑循环,按慢速率把雾聚回来,与改之前的风停行为一模一样 .
		fogPhase = FogPhase.CALM
		fogWait = 0.0
		fogFade = move_toward(fogFade, 1.0, FOG_GATHER_RATE * delta)
	elif fogPhase == FogPhase.CALM:
		# 起风这一刻先转入吹散,下一拍开始往下压 .
		fogPhase = FogPhase.BLOW
	elif fogPhase == FogPhase.BLOW:
		fogFade = move_toward(fogFade, 0.0, FOG_BLOW_RATE * delta)
		if fogFade <= 0.001:
			fogPhase = FogPhase.WAIT_GATHER
			fogWait = RollFogWait()
	elif fogPhase == FogPhase.WAIT_GATHER:
		# 散着不动,等重聚倒计时到点 .
		fogWait -= delta
		if fogWait <= 0.0:
			fogPhase = FogPhase.GATHER
	elif fogPhase == FogPhase.GATHER:
		fogFade = move_toward(fogFade, 1.0, FOG_GATHER_RATE * delta)
		if fogFade >= 0.999:
			fogPhase = FogPhase.WAIT_BLOW
			fogWait = RollFogWait()
	elif fogPhase == FogPhase.WAIT_BLOW:
		# 聚满了顶着风撑一段再吹散倒计时,到点再来一轮 .
		fogWait -= delta
		if fogWait <= 0.0:
			fogPhase = FogPhase.BLOW
	if absf(fogFade - fogFadeApplied) < 0.002 \
			and is_equal_approx(fogDensityBase, fogBaseApplied):
		return
	fogFadeApplied = fogFade
	fogBaseApplied = fogDensityBase
	# 取雾层材质,推送新的雾浓度 .
	var _material := WeatherFog.material as ShaderMaterial
	if _material != null:
		_material.set_shader_parameter("density", fogDensityBase * fogFade)


# 当前这一段把雾定在哪个档位,给强度静止判定用,与 UpdateFogFade 的分工一一对应,吹散中和散着等重聚这两段定在空,重聚中和聚满等再吹散这两段定在满 .
func FogFadeTarget() -> float:
	return 0.0 if (fogPhase == FogPhase.BLOW or fogPhase == FogPhase.WAIT_GATHER) else 1.0


# 一段等待有多久,在 5 到 10 游戏分钟里随机取一个值,再按当前昼夜长度换成现实秒 .
func RollFogWait() -> float:
	# 在配置的游戏分钟区间里随机取等待时长 .
	var _minutes := randf_range(FOG_CYCLE_WAIT_MIN_GAME_MINUTES, FOG_CYCLE_WAIT_MAX_GAME_MINUTES)
	# 取当前昼夜设置下一小时对应的现实秒数 .
	var _hourSeconds := float(ClockMgr.Instance.HourSeconds())
	if _hourSeconds <= 0.0:
		return _minutes
	return _minutes * _hourSeconds / 60.0


# 云的纵向落点,整屏偏上或偏下都行,纯随机 .
func PickCloudY(originY: float, viewY: float) -> float:
	return randf_range(originY + viewY * 0.08, originY + viewY * 0.92)


# 测试面板的云按钮,清掉场上这一波并立刻重开,自然天气仍按出视野才补的节奏 .
func DebugRestartClouds() -> void:
	if WeatherCloud == null:
		return
	cloudSlots.fill(Vector4.ZERO)
	cloudPending.clear()
	cloudBatchActive = false
	cloudLingering = false
	cloudSpawnTimer = 0.2


# 在指定边缘和纵坐标出生一朵云,占用第一个空槽位 .
func SpawnCloud(edge: float, y: float, depth: float) -> void:
	# 找一个空槽位来放新云 .
	for _i in CLOUD_SLOTS:
		if cloudSlots[_i].z > 0.0:
			continue
		# 半长,单位为世界像素,云从屏幕边缘出生,随风横穿画面 .
		# 不按天气区中心撒点,区半径 41 到 100 格,撒出来基本都在屏幕外,11 月 5 日实机复现过 .
		var _halfLen := randf_range(260.0, 560.0)
		# 云的实际轮廓约占世界矩形的百分之 90,让它贴着视野右边界外 0 到 1 格出生,
		# 正常向左走 1 到 2 秒就进画面,每秒 55 像素,不会刷到看不见的远处 .
		var _visHalf := _halfLen * 0.9
		# 出生点离边缘的额外距离,由深度和随机量组成 .
		var _margin := depth + randf_range(0.0, CELL_DIAGONAL * 0.5)
		# 按风向把出生横坐标放在边缘外侧 .
		var _x := edge + _visHalf + _margin if WIND_DIR < 0.0 else edge - _visHalf - _margin
		# 不能出地图,人在地图边上时屏幕外就是黑边,云落在黑边上看不见 .
		var _mapPx := WeatherCloud.size
		# 云纵向半高,用来限制云的纵坐标不超出地图 .
		var _hy := _halfLen * 0.45
		_x = clampf(_x, _visHalf, maxf(_mapPx.x - _visHalf, _visHalf))
		# 把纵坐标钳在地图高度范围内 .
		var _cy := clampf(y, _hy, maxf(_mapPx.y - _hy, _hy))
		cloudSlots[_i] = Vector4(_x, _cy, _halfLen, randf_range(0.28, 0.48))
		# 随机挑一个云剪影形状 .
		var _shape := randi_range(0, CLOUD_TEXTURES.size() - 1)
		cloudTexIdx[_i] = _shape
		cloudVariants[_i] = _shape
		return
