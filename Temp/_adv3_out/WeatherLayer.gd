extends Node2D

## 天气件（结构优化清单 10.2"可登记可摘"）：雨/雪/雾/云影/风/闪电的画面与强度。
## 从 world_view.gd 原样搬来，行为零改动，只改了"依赖从哪来"：
##   · 场景里已有的天气 Rect（%Rain/%Snow/%WeatherFog/%CloudShadow/%WeatherFlash）、
##     镜头件（%MapRoot/%MapClip）、物件层（%Objects）一律 setup(...) 显式传入；
##   · 排班件（WorldEventRuntime）晚于本件创建，用 bind_world_events(...) 补挂；
##   · 地图装载时用 configure_map(...) / configure_rain(...) 灌地图形状与地图数据
##     （对应原 world_view.SetupGround / _setup_layers 里的那几段）；
##   · 视图的立绘 alpha 缩略图（world_view._alpha_image）以 Callable 传入，
##     雨丝遮罩复用同一份缓存，不另算一份。
## 树/灌木的摆动不在本件：本件只把"风域集合"作为一条消息（Topics.WEATHER_WIND）发出去，
## 树所在的物件件按每棵树自己的格子算风强、自己摆（见 object_stream_layer）。
## 不找视图、不引用 world_view 类型；要世界上抛的事走 signal 或事件总线。
## 节拍与原实现一致：世界逻辑每秒一拍（视图闸门调 update_runtime），
## 渲染两帧一拍（render_tick / update_visual / update_clouds，delta 是两帧累计值），
## 强度换档速度 WEATHER_STRENGTH_RATE = 4.0。
## 边界：雷击不是独立天气，是雨的附属——本件只按"玩家所在那档雨"在 Editor 里的
## lightning/thunder 勾选决定闪与劈（玩家没淋到雨就绝不闪、绝不劈，也不落雷），画面 + 判定在这里；
## 画面分两层（11-02 用户口径）：闪电 = 全屏白闪，每次事件都有、天上不出白光；
## 落雷 = 一道白光打下来 + 落点地面冲击，只在摇中几率时画，同一格走灾害链路。
## 雷击落地（灾害）归世界侧接 lightning_strike_requested。台风画面（%Typhoon、龙卷风）
## 不在本件，归灾害台风件；风灾卷走物件（WIND_LIFT_PROPS/_is_wind_liftable）也不在本件。
## 对外查询与落点：鸟脑避雨用的雨区圆 rain_area(...)（读回雨层 shader 的实际渲染
## 状态）；天气排班的落点挑选 pick_weather_cell(...)（地图数据 configure_map 传入），
## 视图各留同名转发壳，探针与排班件按原名字调视图不改口。

## 预载逻辑库：天气圆的格心换算与格越界判定，和视图用的是同一份静态实现。
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
## 地形常量表：pick_weather_cell 挑陆地格要拿 WATER 判水面，和视图用的是同一份定义。
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

## 同时在场的云最多这么多朵；空位半径记为 0。
const CLOUD_SLOTS := 8
## 云影图集里的形状格数（4×3）。
const CLOUD_VARIANTS := 12
## 风往哪边吹：-1 向左、+1 向右。雨倾斜、雪漂移、雾流动、云飘的横向符号都跟它。
const WIND_DIR := -1.0
## 两档风（11-03 拆档）各一格倍率，Editor 手感段里填的就是定值、进游戏不再摇强度。
## 微风 0~2、中风 2~4：微风的上限就是中风的下限，两档相接、不重叠、不留缝。
## 天气层不认档位：雨倾斜、雪横飞、雾变薄、云飘快一律只吃微风那一格；
## 档位只作为风域消息里的 amplitude 交给树那一侧（树自己决定摆幅与快慢）。
const WIND_LIGHT_MIN := 0.0
const WIND_LIGHT_MAX := 2.0
const WIND_MODERATE_MIN := 2.0
const WIND_MODERATE_MAX := 4.0
## 一格斜向的世界像素长度；天气范围按格算，换算成像素时用它。
## （world_view 里同名常量留给台风 visual 用，两处数值必须一致。）
const CELL_DIAGONAL := 98.39
## 三档雨各自的强度参数。
const RAIN_PRESETS := {
	"lightRain": {"intensity": 0.30, "density": 90.0, "speed": 1.5, "slant": 0.10},
	"moderateRain": {"intensity": 0.55, "density": 130.0, "speed": 2.2, "slant": 0.13},
	"heavyRain": {"intensity": 0.85, "density": 170.0, "speed": 2.9, "slant": 0.16},
}
## 雾的兜底浓度：只在两处在用——测试面板点「雾」走的老直开路径，以及雾场身上
## 没带 density 的旧数据。真进游戏的每片雾，浓度由排班按 Editor 的 fog 区间摇出来。
const FOG_DENSITY_FALLBACK := 0.62
## 雨层水花的立绘遮罩分辨率：只用来判断屏幕点压没压到可见立绘，够粗就行。
const RAIN_MASK_W := 320
const RAIN_MASK_H := 180
## 立绘遮罩重画的节拍（秒）。它只跟镜头和立绘走，站着不动时没必要每拍全扫一遍。
const RAIN_MASK_PERIOD := 0.12
## 闪电画面的节拍（真实秒）：每满一拍起一次闪电事件，shader 由事件驱动，不再自己按 TIME 起闪。
const LIGHTNING_PERIOD := 6.0
## 落雷几率没配（排班件没接线）时的兜底：一次闪电里，每片勾了落雷的雨各 8% 劈下来。
const THUNDER_CHANCE_FALLBACK := 0.08
## 一次闪电事件的三连闪时长（秒）：strike_time 从 0 走到这里，之后 shader 输出透明。
const FLASH_EVENT_SECONDS := 0.55
## 闪层亮度钉成满档：白闪出不出现由"玩家有没有淋着勾了闪电的雨"决定，不再乘雨强。
const FLASH_STRENGTH := 0.75
## 天气渲染侧两帧一刷；累计 delta 原样传入，时长不变，只是更新频率减半。
const RENDER_TICK_FRAMES := 2
## 检测结果换档时，画面强度用这个速度淡过去，避免一秒一跳。
const WEATHER_STRENGTH_RATE := 4.0
## 起风后雾的分段循环（11-04 用户口径）：吹散 → 等一段 → 重聚 → 等一段 → 再吹散，
## 直到风停或这片雾到点消失。两段"等一段"各在 5~10 游戏分钟之间摇一个值，
## 换算成现实秒按当前昼夜长度现取：默认白天 4 分 / 夜晚 2 分时约 1.25~2.5 现实秒。
const FOG_CYCLE_WAIT_MIN_GAME_MINUTES := 5.0
const FOG_CYCLE_WAIT_MAX_GAME_MINUTES := 10.0
## 吹散与重聚各自的淡变速度（每现实秒）：吹散快、重聚慢。
const FOG_BLOW_RATE := 1.2
const FOG_GATHER_RATE := 0.15
## 风值过这条线才算"起风"，与拆档前的口径一致。
const FOG_WIND_ON_THRESHOLD := 0.5

## 雾的风循环走到哪一段。
enum FogPhase {
	CALM,          ## 没风：雾按慢速率聚满，不抽循环
	BLOW,          ## 吹散中：浓度快速往 0 走
	WAIT_GATHER,   ## 散着，等一个重聚倒计时
	GATHER,        ## 重聚中：浓度慢慢往满档走
	WAIT_BLOW,     ## 聚满了，等一个再吹散倒计时
}
## 12 张独立的 64×32 云剪影（灰度 WebP，只取 .r）；每朵云出生随机绑一张，不做图集。
const CLOUD_TEXTURES := [
	preload("res://Assets/Resources/Texture/weather/clouds/cloud0.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud1.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud2.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud3.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud4.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud5.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud6.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud7.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud8.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud9.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud10.webp"),
	preload("res://Assets/Resources/Texture/weather/clouds/cloud11.webp"),
]

## 命中雷击时往世界上抛：世界侧拿格子去走 _trigger_disaster_at(&"thunder", ...)。
signal LightningStrikeRequested(cell: Vector2i)

## 玩家淋雨档位变化时往世界上抛（空 = 雨停）：给声音模块播/停雨声用。
## 只在档位真变化时发一次，不做逐帧广播；天气件本身不碰任何音频模块。
signal RainStateChanged(kind: String)

## —— 场景引用（setup 传入，不找视图）——
var WeatherRain: ColorRect
var WeatherSnow: ColorRect
var WeatherFog: ColorRect
var WeatherCloud: ColorRect
var WeatherFlash: ColorRect
var mapRoot: Node2D
var mapClip: Control
var objectsLayer: Node2D
## 视图的立绘 alpha 缩略图查询：func(texture: Texture2D) -> Image。
var alphaLookup: Callable
var cameraZoom := 0.50
var tile := Vector2(176.0, 88.0)
## 排班件（WorldEventRuntime）：晚到依赖，bind_world_events 补挂。
var worldEvents = null

## —— 地图形状与数据（configure_map / configure_rain 传入）——
var mapW := 64
var mapH := 64
## 地图数据引用（configure_map 传入，字典按引用共享不复制）：pick_weather_cell 查地形用。
var mapData: Dictionary = {}

## 摘件闸门：teardown 后 render_tick 归零，画面与状态一并清掉。
var tornDown := false

## —— 以下成员与 world_view 原名一一对应，搬来未改 ——
var weatherTargets: Dictionary = {}
var weatherEffects: Dictionary = {}
var weatherApplied := false
## 强度静止闸门：update_runtime 一秒一拍重建目标档位，内容真变了才让 _weather_rev 加一；
## _weather_steady_rev 记的是"哪一版目标已被确认静态收敛"（-1 = 还没收敛）。
## 两者相等且风/雾也稳住了（_weather_settled），update_visual 就不再每拍重建并比较
## 强度 Dictionary；风、雨遮罩、闪电计时的节拍照走。
var weatherRev := 0
var weatherSteadyRev := -1
var weatherFrames := 0
var weatherDelta := 0.0
var rainEffect: Dictionary = {}
## 雾的浓度由 _update_fog_fade 统一写：这里记基准值和“是否由运行时天气驱动”。
var fogRuntime := false
var fogBaseApplied := -1.0
## 云影天气生效时，云只在这块圆里刷。
var cloudArea: Dictionary = {}
var rainMaskImage: Image
var rainMaskTexture: ImageTexture
var rainMaskTimer := 0.0
## 上一拍遮罩的指纹：镜头位置 + 雨层尺寸（窗口缩放后比例尺会变）+ 可见立绘指纹。
## 三项都没变就不重画；只有贴图上传也一起省掉的这一拍才算真省。
var rainMaskCam := Vector2(INF, INF)
var rainMaskTokens := -1
var rainMaskScreen := Vector2(INF, INF)
## 雨遮罩扫描缓存：%Objects 的 Control 子节点表。增删由树信号置脏、下一次扫描重建；
## 每次扫描再对一次子节点总数兜底，防止信号漏拍的增删被漏掉。
var propScanCache: Array[Control] = []
## Objects 子节点的拍平枚举（2026-11-11 分组后）：视图注入，token 表经它取，不再直翻子节点。
var orderChildrenCb: Callable = Callable()
var propScanDirty := true
var propChildCount := -1
## alpha 缩略图（96×96）生成后内容不变，get_used_rect() 恒定：按贴图实例 id 记忆，
## 省掉每次扫描对每个立绘重扫 9216 个像素。setup 时清空，跨地图不串。
var propUsedRects: Dictionary = {}
## 风值：推给雨/雪/雾/云影的那一条，已经乘过微风那一格的倍率，档位不掺进来。
## 树不吃这条：树的风来自 Topics.WEATHER_WIND 消息里的风域（见 _publish_wind）。
var wind := 0.0
var windTarget := 0.0
## 上一拍推出去的天气层风值：没变就跳过重推。
var windApplied := -1.0
## 已发出的风域指纹：只在风场集合变化时发消息，不逐帧广播。
var windZonesSent: Array = []
## 测试按钮 toggle_wind 的旁路：不经过排班也起一档全图风（只影响树的风域消息）。
var debugWindAmplitude := 0.0
var debugWindModerate := false
## 雪横向位移的风程：∫ 风值 dt（秒×风值），只增不减、不回绕。
## shader 里不能写 TIME×wind：风值是平滑爬升的，TIME 越跑越大，每次起风/停风整片雪会被甩出几屏。
## 也不能对它取模：雪片的 hash 按格号取值，回绕几十格等于换一整批雪片（会每秒闪一下）。
## 11-05 实测修复前 TIME=60s 时爬升期 163px/s、稳住 9.7px/s。
var windTime := 0.0
var windTimeApplied := 0.0
## Editor 手感段两格倍率（tuning.wind_speed_light / wind_speed_moderate）：
## 微风格喂天气层；两格都作为风域消息里的 amplitude 交给树那一侧。
var windScaleLight := 1.5
var windScaleModerate := 3.0
var fogDensityBase := 0.0
var fogFade := 1.0
var fogFadeApplied := -1.0
## 风循环走到哪一段，与当前那一段还剩多少现实秒。
var fogPhase := FogPhase.CALM
var fogWait := 0.0
## 雾层世界换算参数的推送指纹：相机不动、缩放不变就不重推。
var fogOriginApplied := Vector2(INF, INF)
var fogZoomApplied := -1.0
var cloudSlots := PackedVector4Array()
## 每朵云用图集第几格（0..11）；出生时随机，飘走前不变。
var cloudVariants := PackedInt32Array()
var cloudTexIdx := PackedInt32Array()
var cloudTexApplied := PackedInt32Array()
var cloudSpawnTimer := 0.0
var cloudPending: Array = []
var cloudBatchActive := false
## 云天气结束时若场上还有云：不再刷新的同时让它们把这一趟飘完，飘出视野再关层。
var cloudLingering := false
## 空批次 uniform 闸门：云全飘出后材质里已是全零值（shader 默认也是零），
## 之后的渲染拍跳过 8 次 cloudN 推送，直到下一朵云出生（“有云↔空”切换的那一拍各推一次）。
var cloudPushEmpty := true
## 闪电/落雷按真实秒计时（每次事件的三连闪另有 FLASH_EVENT_SECONDS）。
var boltTimer := 0.0
## 玩家此刻正淋着、且该档在 Editor 里勾了"闪电"的雨：名单最多一片（最强的那档，
## 和雨层画面选的是同一档）。没淋到雨、或这档没勾闪电，名单就是空的——不渲染、不触发。
## 一秒一拍由 update_runtime 重收；雷的资格只看玩家脚下，不看世界的其它角落。
var stormPatches: Array[Dictionary] = []
## 这一次闪电的宿主雨片：白闪只亮在它的天气圆里（雨没覆盖的地方不许亮），
## 雷击也从"中签的那片"里落；一次闪电最多一个雷击效果，所以同一时刻只有一片雨在闪。
var flashPatch: Dictionary = {}
## 闪层推送指纹：屏尺寸 + 该不该亮 + 宿主雨片（换片要重推遮罩半径）。
var flashAreaKey := Vector3.ZERO
var flashHostKey := Vector3i(-1, -1, -1)
## 玩家此刻淋着的那一档雨（light_rain/moderate_rain/heavy_rain；空 = 没淋雨）。
## 只管雨层的画面和鸟的避雨查询，不再决定闪不闪、劈不劈。
var rainKind := ""
## 一次闪电事件：_flash_elapsed 从 0 走到 FLASH_EVENT_SECONDS；
## _bolt_cell 为空表示这次只闪不劈（天上不画白光），有值才是同一事件要落灾的那一格。
var flashActive := false
var flashElapsed := -1.0
var flashSeed := 0.0
## 这次闪电事件画白光的那一格：只有真落雷才有值（-1 = 只闪不劈，天上不画白光）。
## 起事件时选一次，之后镜头移动也不重抽；一次闪电最多一个雷击效果，所以这里最多一格。
var boltCell := Vector2i(-1, -1)
## 测试面板的旁路：debug_strike_lightning 起事件时置位，事件结束/被打断时清掉。
## 豁免的是"世界上有没有勾了闪电的雨"——玩家淋不淋雨本来就不看了。
var debugFlash := false
## 空事件闸门：shader 里 strike_time 的默认值就是 -1，没事件时不必每拍重推。
var flashIdle := true


## 依赖显式传入（原 world_view 的 @onready 引用与常量，改为这里收参数）：
##   rain/snow/fog_rect/cloud_rect/flash_rect = %Rain/%Snow/%WeatherFog/%CloudShadow/%WeatherFlash
##   map_root_node = %MapRoot（屏幕原点、云的世界坐标换算）
##   map_clip_node = %MapClip（可见视口尺寸，云的出生边缘）
##   objects_node  = %Objects（雨丝遮罩要扫可见立绘）
##   alpha_lookup  = 视图 _alpha_image 的 Callable（遮罩收紧用的 96×96 缩略图缓存）
##   camera_zoom   = CAMERA_ZOOM（0.50）
##   tile          = TILE（Vector2(176, 88)）
## 排班件此时多半还没建，建好后调 bind_world_events(...) 补挂。
func Setup(rain: ColorRect, snow: ColorRect, fogRect: ColorRect, cloudRect: ColorRect,
		flashRect: ColorRect, mapRootNode: Node2D, mapClipNode: Control,
		objectsNode: Node2D, alphaLookup: Callable, cameraZoom: float, tile: Vector2,
		orderChildrenCb: Callable = Callable()) -> void:
	WeatherRain = rain
	WeatherSnow = snow
	WeatherFog = fogRect
	WeatherCloud = cloudRect
	WeatherFlash = flashRect
	mapRoot = mapRootNode
	mapClip = mapClipNode
	objectsLayer = objectsNode
	self.orderChildrenCb = orderChildrenCb
	self.alphaLookup = alphaLookup
	# 子节点增删信号只置脏不增量维护：重建便宜，语义和全量扫描一致。
	if not objectsLayer.child_entered_tree.is_connected(MarkPropScanDirty):
		objectsLayer.child_entered_tree.connect(MarkPropScanDirty)
	if not objectsLayer.child_exiting_tree.is_connected(MarkPropScanDirty):
		objectsLayer.child_exiting_tree.connect(MarkPropScanDirty)
	propScanDirty = true
	propUsedRects.clear()
	rainMaskCam = Vector2(INF, INF)
	rainMaskTokens = -1
	rainMaskScreen = Vector2(INF, INF)
	# 雾层的世界换算两个数按"没推过"起头：装配完第一次生效就补推一次原点与缩放。
	fogOriginApplied = Vector2(INF, INF)
	fogZoomApplied = -1.0
	weatherRev = 0
	weatherSteadyRev = -1
	self.CameraZoom = cameraZoom
	self.tile = tile
	# 闪层的事件参数先归零：换世界后材质可能还留着上一张图的 strike_time/bolt_x。
	if WeatherFlash != null:
		var _flashMaterial := WeatherFlash.material as ShaderMaterial
		if _flashMaterial != null:
			_flashMaterial.set_shader_parameter("strikeTime", -1.0)
			_flashMaterial.set_shader_parameter("boltX", -1.0)
	flashIdle = true
	# 雪的风程按新世界从零起：材质可能还是上一张图用过的同一份。
	windTime = 0.0
	windTimeApplied = 0.0
	if WeatherSnow != null:
		var _snowMaterial := WeatherSnow.material as ShaderMaterial
		if _snowMaterial != null:
			_snowMaterial.set_shader_parameter("windTime", 0.0)
	# 风域消息的指纹按新世界清空：装配完下一拍 update_runtime 会重新发一条。
	windZonesSent = []
	debugWindAmplitude = 0.0


## 世界滚轮缩放：雨/雾 shader 与雨遮罩缓存按新缩放重推。
func SetCameraZoom(zoom: float) -> void:
	cameraZoom = zoom
	fogZoomApplied = -1.0
	rainMaskCam = Vector2(INF, INF)
	rainMaskTokens = -1
	rainMaskScreen = Vector2(INF, INF)
	if WeatherRain != null:
		var _material := WeatherRain._material as ShaderMaterial
		if _material != null:
			_material.set_shader_parameter("mapZoom", cameraZoom)


## 晚到依赖：世界装载出排班件（WorldEventRuntime）后补挂；等价于 setup 的一个槽位。
func BindWorldEvents(events) -> void:
	worldEvents = events


## 两档风速倍率（Editor 的 tuning.wind_speed_light / wind_speed_moderate）：
## 微风 0~2、中风 2~4，各按自己那格的上下限钳；中风格只作用于树。
func SetWindScales(light: float, moderate: float) -> void:
	windScaleLight = clampf(light, WIND_LIGHT_MIN, WIND_LIGHT_MAX)
	windScaleModerate = clampf(moderate, WIND_MODERATE_MIN, WIND_MODERATE_MAX)
	# 倍率变了要让下一拍重推一次天气层 shader（_wind 本身没变时会被跳过），
	# 并让下一拍把风域消息重发一条（树那一侧的 amplitude 跟着换）。
	windApplied = -1.0
	windZonesSent = []


## 地图装载（原 world_view.SetupGround 里天气那一段，原样搬）：
## 云影铺满整张地图，坐在世界坐标里；顺带记下地图尺寸供格心换算与雷击越界判定，
## 地图数据引用也在这里收（pick_weather_cell 挑落点要查地形）。
func ConfigureMap(mapSize: Vector2, mapW: int, mapH: int, mapData: Dictionary) -> void:
	self.MapW = mapW
	self.MapH = mapH
	self.mapData = mapData
	WeatherCloud.position = Vector2.ZERO
	WeatherCloud.size = mapSize
	var _cloudMaterial := WeatherCloud.material as ShaderMaterial
	if _cloudMaterial != null:
		_cloudMaterial.set_shader_parameter("MapSize", mapSize)
	cloudSlots = PackedVector4Array()
	cloudSlots.resize(CLOUD_SLOTS)
	cloudVariants = PackedInt32Array()
	cloudVariants.resize(CLOUD_SLOTS)
	cloudTexIdx = PackedInt32Array()
	cloudTexIdx.resize(CLOUD_SLOTS)
	cloudTexApplied = PackedInt32Array()
	cloudTexApplied.resize(CLOUD_SLOTS)
	cloudTexApplied.fill(-1)
	cloudPending.clear()
	cloudBatchActive = false
	cloudLingering = false
	cloudSpawnTimer = 1.5
	# 换图后上一张图的风域坐标全部失效：清掉指纹，下一次 update_runtime 重发一条。
	windZonesSent = []


## 雨层参数（原 world_view.SetupLayers 里天气那一段，原样搬）：
## 雨层的水花吃同一张迷雾图：没揭开的格子只下雨丝，不冒落地水花。
func ConfigureRain(exploredMap: Texture2D) -> void:
	var _rainMaterial := WeatherRain.material as ShaderMaterial
	if _rainMaterial != null:
		_rainMaterial.set_shader_parameter("explored_map", exploredMap)
		_rainMaterial.set_shader_parameter("MapSize", Vector2(mapW, mapH))
		_rainMaterial.set_shader_parameter("origin_offset",
				Vector2(mapH * tile.x * 0.5, tile.y * 0.5))
		_rainMaterial.set_shader_parameter("halfW", tile.x * 0.5)
		_rainMaterial.set_shader_parameter("halfH", tile.y * 0.5)
		_rainMaterial.set_shader_parameter("mapZoom", cameraZoom)
	rainMaskImage = Image.create(RAIN_MASK_W, RAIN_MASK_H, false, Image.FORMAT_RGBA8)
	rainMaskImage.fill(Color.BLACK)
	rainMaskTexture = ImageTexture.create_from_image(rainMaskImage)
	if _rainMaterial != null:
		_rainMaterial.set_shader_parameter("prop_mask", rainMaskTexture)


## 雨区查询（原 world_view._bird_rain_area，原样搬）：鸟脑避雨判定要用的
## "世界坐标里的雨圈"。直接读回雨层 shader 里每帧写进去的 area_*（世界锚定的圆），
## 不另存一份状态——读到什么就是画面上正在渲染什么。视图的 bird_in_rain /
## bird_rain_away 转发壳拿它算几何，鸟脑调用口不变。
## 返回 {"center": Vector2 世界坐标, "radius": float 世界像素}；雨没生效给空字典。
func RainArea() -> Dictionary:
	if WeatherRain == null or not WeatherRain.visible or mapRoot == null:
		return {}
	var _material := WeatherRain._material as ShaderMaterial
	if _material == null:
		return {}
	var _on: Variant = _material.get_shader_parameter("area_on")
	if _on == null or float(_on) <= 0.5:
		return {}
	var _radiusRaw: Variant = _material.get_shader_parameter("area_radius")
	if _radiusRaw == null:
		return {}
	var _radiusScreen := float(_radiusRaw)
	if _radiusScreen <= 1.0 or _radiusScreen >= 90000.0:
		return {}
	var _centerRaw: Variant = _material.get_shader_parameter("area_center")
	if _centerRaw == null:
		return {}
	# shader 里的 area_center 是屏幕坐标（map_root.position + 世界点 × 缩放），换回世界坐标。
	var _centerScreen: Vector2 = _centerRaw
	return {
		"center": (_centerScreen - mapRoot.position) / cameraZoom,
		"radius": _radiusScreen / cameraZoom,
	}


## 天气排班的落点挑选（原 world_view.pick_weather_cell，原样搬）：随便一块陆地，
## 不躲城镇（天上下雨不看城里城外）。排班件仍经视图转发壳进来，rng 由调用方给，
## 60 次挑不中就给 (-1, -1) 让排班自己跳过。
func PickWeatherCell(rng: RandomNumberGenerator) -> Vector2i:
	for _attempt in 60:
		var _cell := Vector2i(
			rng.randi_range(0, maxi(mapW - 1, 0)),
			rng.randi_range(0, maxi(mapH - 1, 0)))
		if not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
			continue
		if WORLD_LOGIC.TerrainAt(mapData, _cell) == ADVENTURE_MODEL_DEFINE.WATER:
			continue
		return _cell
	return Vector2i(-1, -1)


## 渲染拍：攒够两帧才返回累计 delta，其余帧返回 0。
## 视图拿同一个返回值喂天灾/台风画面，两帧一拍的节拍全工程只有这一处闸门。
func RenderTick(delta: float) -> float:
	if tornDown:
		return 0.0
	weatherFrames += 1
	weatherDelta += delta
	if weatherFrames < RENDER_TICK_FRAMES:
		return 0.0
	var _step := weatherDelta
	weatherFrames = 0
	weatherDelta = 0.0
	return _step


## 天气检测一秒一拍：按英雄当前位置算哪些天气生效、强度多少；到期清理由排班那一拍顺带做。
## 画面上的强度平滑、圆圈位置和 shader 参数在 update_visual 里按渲染拍写。
## 英雄格由世界侧在逻辑拍上显式传入（原实现直读 _hero_cell）。
func UpdateRuntime(heroCell: Vector2i) -> void:
	if worldEvents == null:
		return
	# 树的风域先发：它只认排班里的固定圆，和玩家脚下这一份强度无关，
	# 所以放在"目标档位没变就早退"之前——风场集合变了照样要通知树。
	PublishWind()
	# 一秒一拍才比一次：目标档位内容真变了才加版本号。update_visual 拿它判断强度是否已静止。
	var _targets := CollectWeatherEffects(heroCell)
	# 雷的雨片名单从玩家脚下这一份算：只有玩家正淋着、且该档勾了"闪电"的雨才有资格。
	# 名单放在早退之前重收：换了一片雨但玩家脚下的强弱没变时，闪的宿主圈也要跟着换。
	stormPatches = CollectRainPatches(_targets)
	if _targets == weatherTargets:
		return
	weatherTargets = _targets
	weatherRev += 1


## 风域消息（Topics.WEATHER_WIND）：只在风场集合变化时发一条，不逐帧广播。
## 消息只描述风本身（固定圆 + 档位倍率 + 方向），不描述树怎么摆——
## 树所在的物件件按每棵树自己的格子算距离衰减，动画由树的 shader 自管。
## 排班里的风域 + toggle_wind 的测试旁路（全图一档风）合在一起发。
func PublishWind() -> void:
	var _zones: Array = []
	var _moderate := false
	if worldEvents != null:
		for _raw in worldEvents.ActiveWeather():
			var _entry: Dictionary = _raw
			var _kind := str(_entry.get("kind", ""))
			if not ConstDefine.WIND_KINDS.has(_kind):
				continue
			var _radius := float(int(_entry.get("radius", 0))) * CELL_DIAGONAL
			if _radius <= 0.0:
				continue
			_zones.append({
				"center": WORLD_LOGIC.CellCenter(_entry["cell"], mapH, tile),
				"radius": _radius,
				"soft": maxf(_radius * 0.22, 90.0),
				"amplitude": windScaleModerate \
						if _kind == ConstDefine.WIND_KIND_MODERATE else windScaleLight,
			})
			_moderate = _moderate or _kind == ConstDefine.WIND_KIND_MODERATE
	if debugWindAmplitude > 0.0:
		_zones.append(DebugWindZone())
		_moderate = _moderate or debugWindModerate
	var _signature: Array = []
	for _raw in _zones:
		var _zone: Dictionary = _raw
		_signature.append([_zone["center"], _zone["radius"], _zone["soft"], _zone["amplitude"]])
	_signature.append(_moderate)
	if _signature == windZonesSent:
		return
	windZonesSent = _signature
	Kernel.Events.Dispatch(Topics.WEATHER_WIND, {
		"zones": _zones, "moderate": _moderate, "dir": WIND_DIR,
	})


## toggle_wind 的测试旁路：不经过排班也起一档全图风（半径盖满整张图），
## 与旧按钮"树按中风那一格摆"的行为对齐；面板上的真风按钮走排班风域，不走这里。
func DebugWindZone() -> Dictionary:
	var _center := WORLD_LOGIC.CellCenter(
		Vector2i(maxi(mapW / 2, 0), maxi(mapH / 2, 0)), mapH, tile)
	var _radius := Vector2(mapW * tile.x, mapH * tile.y).length()
	return {
		"center": _center,
		"radius": _radius + CELL_DIAGONAL,
		"soft": 1.0,
		"amplitude": debugWindAmplitude,
	}


## 渲染拍：把一秒一换的目标强度平滑过去，只在值真的变了时才重写 shader 参数。
## 静止期（目标档位没换、上一拍算出的 smoothed 已等于已应用值、风与雾都收敛）直接跳过
## 强度那一段，不再每拍重建并比较 Dictionary；风、雨遮罩、闪电计时的节拍照旧往下走。
func UpdateVisual(step: float) -> void:
	var _idle := weatherApplied and weatherRev == weatherSteadyRev
	var _changed := false
	if not _idle:
		var _smoothed := SmoothWeatherEffects(step)
		_changed = not weatherApplied or _smoothed != weatherEffects
		if _changed:
			weatherEffects = _smoothed
			weatherApplied = true
			ApplyWeatherEffects(weatherEffects)
	UpdateWind(step)
	UpdateWeatherFrame(step)
	UpdateRainPropMask(step)
	if not _idle:
		# 下一拍能不能带着静止标记跳过：这一拍没算出新差值，且风/雾的 shader 值也推到位了。
		# 换天气、淡入淡出、起风/停风期间 changed 为真或 _weather_settled 为假，标记恒为 -1，
		# 之后每拍照旧逐拍平滑，过渡节奏与原来一致。
		weatherSteadyRev = weatherRev if (not _changed and WeatherSettled()) else -1


## 风与雾都收敛了吗（update_visual 判定强度静止的第二个条件，与强度无关的通道）：
## 风值咬住目标、shader 里的 wind 已推到位；雾浓度咬住"风循环当前这一段定的档位"，
## 且 density 已按最终基准值推过。容差取得比 _update_wind/_update_fog_fade 自己的
## 跳过阈值宽（0.004 / 0.002），保证"它们不再写"的那一拍这里也已经判为收敛。
func WeatherSettled() -> bool:
	if absf(wind - windTarget) > 0.004:
		return false
	if absf(wind - windApplied) > 0.004:
		return false
	if absf(fogFade - FogFadeTarget()) > 0.002:
		return false
	if absf(fogFade - fogFadeApplied) > 0.002:
		return false
	return absf(fogDensityBase - fogBaseApplied) <= 0.0001


## 云：只管世界坐标里的位置——新云从玩家**当前屏幕右侧**生出来，之后留在场景里往左飘，不跟镜头。
func UpdateClouds(delta: float) -> void:
	if WeatherCloud == null or not WeatherCloud.visible or cloudSlots.is_empty():
		return
	var _material := WeatherCloud._material as ShaderMaterial
	if _material == null:
		return
	var _view := mapClip.size / cameraZoom
	var _origin := -mapRoot.position / cameraZoom
	var _left := _origin.x
	var _right := _origin.x + _view.x
	var _speed := 55.0 * (1.0 + wind * 0.5)
	for _i in CLOUD_SLOTS:
		var _slot := cloudSlots[_i]
		if _slot.z <= 0.0:
			continue
		_slot.x += _speed * delta * WIND_DIR
		# 只按屏幕边缘回收：天气区半径可能有几十格（几千像素），按区心算会让云
		# 永远"没出界"，飘走后不再补，屏幕上就一朵都看不到（11-05 实机复现）。
		# 形变会把云推到名义半长的约 1.5 倍，回收也跟着放宽，别在尾巴还露着时清掉。
		var _gone := (_slot.x + _slot.z * 1.6 < _left) if WIND_DIR < 0.0 else (_slot.x - _slot.z * 1.6 > _right)
		if _gone:
			_slot = Vector4.ZERO
		cloudSlots[_i] = _slot
	var _remaining: Array = []
	for _item in cloudPending:
		_item["delay"] = float(_item["delay"]) - delta
		if float(_item["delay"]) <= 0.0:
			var _edge := _right if WIND_DIR < 0.0 else _left
			SpawnCloud(_edge, float(_item["y"]), float(_item.get("depth", 0.0)))
		else:
			_remaining.append(_item)
	cloudPending = _remaining
	var _activeCount := 0
	for _i in CLOUD_SLOTS:
		if cloudSlots[_i].z > 0.0:
			_activeCount += 1
	if cloudLingering and _activeCount == 0 and cloudPending.is_empty():
		# 这一趟全飘出视野了，关层，等下一次云天气。
		cloudLingering = false
		WeatherCloud.visible = false
		return
	if not cloudLingering and cloudBatchActive:
		# 这一批全部飘出屏幕后才开始空档，避免两批重叠、越飘越密。
		if _activeCount == 0 and cloudPending.is_empty():
			cloudBatchActive = false
			# 天气区生效时补得勤一点：不然"云"天气有一大半时间屏幕上没有云。
			cloudSpawnTimer = randf_range(3.0, 9.0) if not cloudArea.is_empty() 				else randf_range(10.0, 30.0)
	elif not cloudLingering:
		cloudSpawnTimer -= delta
		if cloudSpawnTimer <= 0.0 and _activeCount == 0:
			cloudBatchActive = true
			cloudSpawnTimer = 0.0
			# 一波 1~3 朵，全部在"场上没有云"时生成；但每朵在视野外的**深度**
			# 各自随机（0~3 格），进画面的时间自然错开，不会贴着同一条边排成竖列。
			var _count := randi_range(1, 3)
			for _k in _count:
				cloudPending.append({
					"y": PickCloudY(_origin.y, _view.y),
					"delay": 0.0,
					"depth": randf_range(0.0, CELL_DIAGONAL * 3.0),
				})
	# canvas_item 的 uniform 数组在这个渲染器里传不进 GPU，八朵云各用一个 vec4 参数。
	# 空批次时值恒为全零且已推过，逐帧推送是纯浪费：只在切换帧推一次。
	if _activeCount == 0 and cloudPushEmpty:
		return
	cloudPushEmpty = _activeCount == 0
	if cloudVariants.size() != CLOUD_SLOTS:
		cloudVariants.resize(CLOUD_SLOTS)
	if cloudTexIdx.size() != CLOUD_SLOTS:
		cloudTexIdx.resize(CLOUD_SLOTS)
	if cloudTexApplied.size() != CLOUD_SLOTS:
		cloudTexApplied.resize(CLOUD_SLOTS)
		cloudTexApplied.fill(-1)
	for _i in CLOUD_SLOTS:
		_material.set_shader_parameter("cloud%d" % _i, cloudSlots[_i])
		_material.set_shader_parameter("cloud%d_variant" % _i, float(cloudVariants[_i]))
		if cloudTexApplied[_i] != cloudTexIdx[_i]:
			cloudTexApplied[_i] = cloudTexIdx[_i]
			_material.set_shader_parameter("cloud_tex%d" % _i,
				CLOUD_TEXTURES[cloudTexIdx[_i]])


## 天气测试档：一次只开一种，暴雨 = 大雨 + 闪电 + 薄雾；云影是单独的开关，可以和任意天气叠。
## 视图留同名转发（探针按原名调用），实现搬到这里。
func SetWeather(kind: StringName) -> void:
	WeatherRain.visible = false
	WeatherSnow.visible = false
	WeatherFog.visible = false
	WeatherFlash.visible = false
	match kind:
		&"lightRain":
			ApplyRain(0.30, 90.0, 1.5, 0.10)
		&"heavyRain":
			ApplyRain(0.85, 170.0, 2.9, 0.16)
		&"storm":
			ApplyRain(0.85, 170.0, 2.9, 0.16)
			WeatherFlash.visible = true
			ApplyFog(0.40)
		&"snow":
			WeatherSnow.visible = true
		&"fog":
			ApplyFog(FOG_DENSITY_FALLBACK)
		&"clear":
			WeatherCloud.visible = false


## 风：吹起来时云飘得更快、雾被吹散变薄；风停后雾自己慢慢重新聚厚。
## 测试按钮直接钉满档：天气层吃微风那一格的满档，树吃中风那一格（两档一眼分得开）。
## 树那一侧不在这里推 shader：这里只起一条全图风域消息，树自己接、自己摆。
func ToggleWind() -> void:
	if windTarget > 0.0:
		windTarget = 0.0
		debugWindAmplitude = 0.0
		debugWindModerate = false
		PublishWind()
		return
	windTarget = windScaleLight
	debugWindAmplitude = windScaleModerate
	debugWindModerate = true
	PublishWind()


func ToggleCloudShadow() -> void:
	WeatherCloud.visible = not WeatherCloud.visible
	if WeatherCloud.visible:
		# 重新打开时不留上一轮的旧云，清空后等新的从屏幕右边生出来。
		cloudSlots.fill(Vector4.ZERO)
		cloudPending.clear()
		cloudBatchActive = false
		cloudSpawnTimer = 1.5


## 摘件：清掉运行时状态、关掉全部天气画面；信号断连与本节点 free 由登记方负责。
## 摘完 render_tick 恒返 0，视图侧各 update 也就不再进来。
func Teardown() -> void:
	tornDown = true
	worldEvents = null
	mapData = {}
	weatherTargets = {}
	weatherEffects = {}
	weatherRev = 0
	weatherSteadyRev = -1
	rainEffect = {}
	rainKind = ""
	stormPatches = []
	flashPatch = {}
	boltTimer = 0.0
	flashActive = false
	flashElapsed = -1.0
	flashSeed = 0.0
	boltCell = Vector2i(-1, -1)
	flashIdle = true
	# 闪层的推送指纹一起清：换图后遮罩要按新图的雨片重推一次。
	flashAreaKey = Vector3.ZERO
	flashHostKey = Vector3i(-1, -1, -1)
	cloudArea = {}
	cloudPending.clear()
	cloudBatchActive = false
	cloudLingering = false
	cloudSpawnTimer = 0.0
	cloudVariants.fill(0)
	cloudTexIdx.fill(0)
	cloudTexApplied.fill(-1)
	rainMaskImage = null
	rainMaskTexture = null
	wind = 0.0
	windTarget = 0.0
	windApplied = -1.0
	windTime = 0.0
	windTimeApplied = 0.0
	debugWindAmplitude = 0.0
	debugWindModerate = false
	# 还有风域在外面生效就先发一条"风停"：树那一侧不等下一条消息，当拍就开始收摆。
	if not windZonesSent.is_empty():
		windZonesSent = []
		Kernel.Events.Dispatch(Topics.WEATHER_WIND, {"zones": [], "moderate": false, "dir": WIND_DIR})
	fogDensityBase = 0.0
	fogRuntime = false
	fogFade = 1.0
	fogFadeApplied = -1.0
	fogBaseApplied = -1.0
	# 风循环与雾层的世界换算指纹一起清：下一张图从满浓度重新开始，第一节拍也重摇。
	fogPhase = FogPhase.CALM
	fogWait = 0.0
	fogOriginApplied = Vector2(INF, INF)
	fogZoomApplied = -1.0
	if WeatherRain != null:
		WeatherRain.visible = false
	if WeatherSnow != null:
		WeatherSnow.visible = false
		var _snowMaterial := WeatherSnow.material as ShaderMaterial
		if _snowMaterial != null:
			_snowMaterial.set_shader_parameter("windTime", 0.0)
	if WeatherFog != null:
		WeatherFog.visible = false
	if WeatherFlash != null:
		WeatherFlash.visible = false
	if WeatherCloud != null:
		WeatherCloud.visible = false


func SmoothWeatherEffects(delta: float) -> Dictionary:
	var _result: Dictionary = {}
	for _rawKind in weatherTargets.keys():
		var _kind := str(_rawKind)
		var _target: Dictionary = weatherTargets[_rawKind]
		if not weatherEffects.has(_kind):
			_result[_kind] = _target
			continue
		var _entry := _target.duplicate()
		_entry["strength"] = move_toward(float(weatherEffects[_kind]["strength"]),
			float(_target["strength"]), WEATHER_STRENGTH_RATE * delta)
		_result[_kind] = _entry
	for _rawKind in weatherEffects.keys():
		var _kind := str(_rawKind)
		if _result.has(_kind) or weatherTargets.has(_kind):
			continue
		var _fading: Dictionary = (weatherEffects[_kind] as Dictionary).duplicate()
		var _strength := move_toward(float(_fading["strength"]), 0.0, WEATHER_STRENGTH_RATE * delta)
		if _strength <= 0.01:
			continue
		_fading["strength"] = _strength
		_result[_kind] = _fading
	return _result


func CollectWeatherEffects(heroCell: Vector2i) -> Dictionary:
	var _effects: Dictionary = {}
	var _heroPx := WORLD_LOGIC.CellCenter(heroCell, mapH, tile)
	for _raw in worldEvents.ActiveWeather():
		var _entry: Dictionary = _raw
		var _center := WORLD_LOGIC.CellCenter(_entry["cell"], mapH, tile)
		var _radiusPx := float(_entry["radius"]) * CELL_DIAGONAL
		var _soft := maxf(_radiusPx * 0.22, 90.0)
		var _dist := _heroPx.distance_to(_center)
		var _strength := 0.0
		if _dist <= _radiusPx - _soft:
			_strength = 1.0
		elif _dist < _radiusPx:
			_strength = 1.0 - (_dist - (_radiusPx - _soft)) / _soft
		if _strength <= 0.01:
			continue
		var _kind := str(_entry["kind"])
		var _prev: Dictionary = _effects.get(_kind, {})
		if _prev.is_empty() or float(_prev["strength"]) < _strength:
			_effects[_kind] = {
				"center": _center, "radius": _radiusPx,
				"soft": _soft, "strength": _strength,
				"cell": _entry["cell"], "cells": int(_entry["radius"]),
				"density": float(_entry.get("density", FOG_DENSITY_FALLBACK)),
			}
	return _effects


## 玩家脚下生效的天气里挑出"能打雷的雨"：只认玩家正淋着的那档最强雨，
## 和 _apply_weather_effects 选雨层画面的规则一致；没淋到雨、或这档没勾"闪电"就给空名单。
## 玩家没进入的雨不参与筛选——不渲染白闪，也不触发落雷（11-10 用户口径）。
## 圆半径与 _collect_weather_effects 同一套（格数 × CELL_DIAGONAL 得世界像素）。
func CollectRainPatches(effects: Dictionary) -> Array[Dictionary]:
	var _patches: Array[Dictionary] = []
	if worldEvents == null or not worldEvents.has_method("RainAllowsLightning"):
		return _patches
	var _kind := ""
	var _strength := 0.0
	for _candidate in ["heavyRain", "moderateRain", "lightRain"]:
		if not effects.has(_candidate):
			continue
		if float(effects[_candidate]["strength"]) <= _strength:
			continue
		_kind = _candidate
		_strength = float(effects[_candidate]["strength"])
	if _kind.is_empty():
		return _patches
	if not bool(worldEvents.call("RainAllowsLightning", _kind)):
		return _patches
	var _entry: Dictionary = effects[_kind]
	var _thunder: bool = worldEvents.has_method("RainAllowsThunder") \
		and bool(worldEvents.call("RainAllowsThunder", _kind))
	_patches.append({
		"kind": _kind,
		"cell": _entry["cell"],
		"center": _entry["center"],
		"radius": float(_entry["radius"]),
		"soft": float(_entry["soft"]),
		"thunder": _thunder,
	})
	return _patches


## 渲染侧：天气圆钉在世界坐标上，镜头一动手就要重算它的屏幕位置；
## 闪电按真实秒计时，不跟游戏分钟走。调用方两帧并一拍，delta 是这两帧的累计值。
func UpdateWeatherFrame(delta: float) -> void:
	if mapRoot == null:
		return
	RefreshWeatherAnchor(WeatherRain, rainEffect)
	RefreshWeatherAnchor(WeatherSnow, weatherEffects.get("snow", {}))
	# 雾层不再钉屏幕坐标：花纹与范围都在世界里，镜头一动只重推原点与缩放。
	RefreshFogCamera()
	# 闪层钉在玩家正淋着的那圈雨上：不在雨里时名单为空，闪层整层关掉（不渲染、不触发）。
	RefreshFlashArea()
	if WeatherRain.visible and not rainEffect.is_empty():
		var _rainMat := WeatherRain.material as ShaderMaterial
		if _rainMat != null:
			_rainMat.set_shader_parameter("map_screen_origin", mapRoot.position)
	# 雪格也锚在世界坐标：镜头一动就重推 MapRoot 的屏幕原点，雪不会跟着屏幕滑。
	if WeatherSnow.visible:
		var _snowMat := WeatherSnow.material as ShaderMaterial
		if _snowMat != null:
			_snowMat.set_shader_parameter("map_screen_origin", mapRoot.position)
	TickLightning(delta)


## 雷电同一拍子：每 LIGHTNING_PERIOD 秒起一次闪电事件。
## 雷是不是真落，由这一次事件当场摇骰：玩家淋着的那档雨勾了落雷时按 Editor 的
## "触发几率"摇一次；一次闪电最多产出一个雷击效果——闪必有，雷不一定有。
## 玩家不在雨里（或这档没勾闪电）时计时归零、闪层关掉，一次都不 emit。
func TickLightning(delta: float) -> void:
	if not FlashAllowed():
		boltTimer = 0.0
		StopFlashEvent()
		return
	if flashActive:
		flashElapsed += delta
		if flashElapsed > FLASH_EVENT_SECONDS:
			flashActive = false
			debugFlash = false
	boltTimer += delta
	if boltTimer >= LIGHTNING_PERIOD:
		boltTimer = 0.0
		StartLightningEvent()
	PushFlashEvent()


## 一次闪电事件：宿主就是玩家正淋着的那片雨（白闪只亮在它的圆里，雨外不许亮），再摇雷。
## 这档雨勾了落雷时按 Editor 的触发几率摇一次；摇中就在这片雨的圈内落一格，
## 没摇中或没勾落雷就只闪不劈。玩家不在雨里时名单为空，事件根本不起。
func StartLightningEvent() -> void:
	# 名单空 = 玩家没淋着勾了"闪电"的雨：不能劈一朵玩家不该看见的雷。
	if stormPatches.is_empty():
		return
	flashActive = true
	# 闪层跟事件窗口走（11-22 性能）：事件外的整帧输出本就是全透明（strike_time=-1），
	# 整层关掉省一层全屏混合。开门要先于结尾那次遮罩重推，宿主圆心才带得上当前镜头。
	WeatherFlash.visible = true
	flashElapsed = 0.0
	flashSeed = randf() * 10.0
	boltCell = Vector2i(-1, -1)
	var _host: Dictionary = stormPatches[0]
	if bool(_host["thunder"]) and randf() < ThunderChance():
		# 落点在这片雨自己的覆盖范围里抽一次；镜头移动也不重抽。
		var _cell := StrikeCell(_host)
		if _cell.x >= 0:
			boltCell = _cell
			LightningStrikeRequested.emit(_cell)
			if worldEvents != null and worldEvents.has_method("ReportDisaster"):
				worldEvents.call("ReportDisaster", "thunder", _cell, 2)
	flashPatch = _host
	# 宿主换成这一片：闪层遮罩当场重推一次，别让这一帧的闪亮在上一次的雨圈里。
	RefreshFlashArea()


## 测试面板：立刻劈一次，绕开排班勾选与触发几率；落点由调用方给（通常在玩家屏内）。
## 闪的宿主圈：有淋着的雨就用它那圈，没有就围着落点给 6 格，保证白闪看得见。
## 闪与劈同源的老规矩不变：这回事件既闪也劈，bolt 和焦土走同一条自然链路。
func DebugStrikeLightning(cell: Vector2i) -> void:
	debugFlash = true
	flashActive = true
	WeatherFlash.visible = true
	flashElapsed = 0.0
	flashSeed = randf() * 10.0
	boltCell = cell
	if not rainEffect.is_empty():
		flashPatch = rainEffect
	else:
		flashPatch = {
			"kind": "heavyRain",
			"cell": cell,
			"center": WORLD_LOGIC.CellCenter(cell, mapH, tile),
			"radius": 6.0 * CELL_DIAGONAL,
			"soft": 90.0,
			"thunder": true,
		}
	RefreshFlashArea()
	LightningStrikeRequested.emit(cell)
	if worldEvents != null and worldEvents.has_method("ReportDisaster"):
		worldEvents.call("ReportDisaster", "thunder", cell, 2)


## 把这一拍的事件状态推给 shader：strike_time 驱动三连闪，bolt_x 用落点格当下的屏幕 x。
## 镜头移动时每拍重算，闪电始终贴住那一格；没有事件时推一次 -1 后就跳过。
## 闪电（屏幕白闪）和落雷（一道白光下来）是两件事：闪电每次都有，白光只在真落雷时画，
## 判据就是 _bolt_cell 有没有落点（用户 11-02：闪电不该带雷，白光才是落雷）。
func PushFlashEvent() -> void:
	if WeatherFlash == null:
		return
	var _material := WeatherFlash._material as ShaderMaterial
	if _material == null:
		return
	if not flashActive or mapRoot == null:
		if flashIdle:
			return
		flashIdle = true
		_material.set_shader_parameter("strikeTime", -1.0)
		_material.set_shader_parameter("boltX", -1.0)
		# 事件走完：整层关到下一次事件（旧版这里保持可见，空烧一整层全屏混合）。
		WeatherFlash.visible = false
		return
	flashIdle = false
	_material.set_shader_parameter("strikeTime", flashElapsed)
	_material.set_shader_parameter("boltSeed", flashSeed)
	if boltCell.x < 0:
		# 只闪不劈：屏幕亮三下，天上不出现任何白光。
		_material.set_shader_parameter("boltX", -1.0)
		return
	var _screen := mapRoot.position \
		+ WORLD_LOGIC.CellCenter(boltCell, mapH, tile) * cameraZoom
	# UV 的分母和 shader 的 rect_px 取同一份（天气层都是整屏 Rect，雨层尺寸就是 rect_px）。
	var _width := 0.0
	var _height := 0.0
	if WeatherRain != null:
		_width = WeatherRain.size.x
		_height = WeatherRain.size.y
	if _width <= 0.0:
		_width = WeatherFlash.size.x
	if _height <= 0.0:
		_height = WeatherFlash.size.y
	_material.set_shader_parameter("boltX", _screen.x / _width if _width > 0.0 else -1.0)
	_material.set_shader_parameter("boltBottom", clampf(_screen.y / _height, 0.05, 0.95) if _height > 0.0 else 0.82)


## 没有闪电事件：清掉事件状态，并把闪层关到 visible=false / area_on=0。
func StopFlashEvent() -> void:
	flashActive = false
	flashElapsed = -1.0
	flashSeed = 0.0
	boltCell = Vector2i(-1, -1)
	debugFlash = false
	if WeatherFlash != null and WeatherFlash.visible:
		var _rect := WeatherRain.size if WeatherRain != null else Vector2.ZERO
		ApplyWeatherMask(WeatherFlash, {}, _rect)
	PushFlashEvent()


## 闪不闪的门槛：玩家正淋着的那档雨勾了"闪电"才亮；没淋雨、或这档没勾就整层关掉，
## 计时归零、事件一次都不起（11-10 用户口径：不进入雨里就不渲染、不触发）。
## 名单由 _collect_rain_patches 从玩家脚下的天气里收，测试面板走 _debug_flash 旁路。
func FlashAllowed() -> bool:
	return debugFlash or not stormPatches.is_empty()


## 闪层的门与遮罩：白闪只亮在这一次的宿主雨片里（雨没覆盖的地方不许打闪电），
## 一片合格雨都不剩时整层关掉。宿主换片、屏尺寸变、有↔无雨时各推一次遮罩；
## 其余渲染拍只跟着镜头挪圆心，别让闪和它那片雨脱开。
func RefreshFlashArea() -> void:
	if WeatherFlash == null:
		return
	var _rect := WeatherRain.size if WeatherRain != null else WeatherFlash.size
	var _host: Dictionary = flashPatch if FlashAllowed() else {}
	var _hostKey := Vector3i(-1, -1, -1)
	if not _host.is_empty():
		var _hostCell: Vector2i = _host["cell"]
		_hostKey = Vector3i(_hostCell.x, _hostCell.y, int(_host["radius"]))
	var _key := Vector3(_rect.x, _rect.y, 1.0 if not _host.is_empty() else 0.0)
	if _key == flashAreaKey and _hostKey == flashHostKey:
		if not _host.is_empty():
			RefreshWeatherAnchor(WeatherFlash, _host)
		return
	flashAreaKey = _key
	flashHostKey = _hostKey
	if _host.is_empty():
		ApplyWeatherMask(WeatherFlash, {}, _rect)
		return
	ApplyWeatherMask(WeatherFlash, _host, _rect)
	# 宿主在而事件不在（两次闪电之间）：层保持关着，别被上面的通用开层写回去。
	WeatherFlash.visible = flashActive
	var _material := WeatherFlash._material as ShaderMaterial
	if _material != null:
		_material.set_shader_parameter("strength", FLASH_STRENGTH)
	RefreshWeatherAnchor(WeatherFlash, _host)


## 每次闪电落雷的几率（0~1）：读 Editor 的"雷击 · 触发几率"，没配时按 8% 兜底。
## 这是"每闪一次摇一次"的概率，不是间隔；雷击是低概率天灾，默认就该很少见。
func ThunderChance() -> float:
	var _chance := THUNDER_CHANCE_FALLBACK
	if worldEvents != null and worldEvents.has_method("ThunderChance"):
		var _value := float(worldEvents.call("ThunderChance"))
		if _value >= 0.0:
			_chance = _value
	return clampf(_chance, 0.0, 1.0)


func RefreshWeatherAnchor(layer: ColorRect, effect: Dictionary) -> void:
	if layer == null or not layer.visible or effect.is_empty():
		return
	var _material := layer._material as ShaderMaterial
	if _material == null:
		return
	_material.set_shader_parameter("area_center",
		mapRoot.position + (effect["center"] as Vector2) * cameraZoom)


func ApplyWeatherEffects(effects: Dictionary) -> void:
	var _rect := WeatherRain.size
	var _rainKind := ""
	var _rainStrength := 0.0
	var _prevRainKind := _rainKind
	for _kind in ["heavyRain", "moderateRain", "lightRain"]:
		if effects.has(_kind) and float(effects[_kind]["strength"]) > _rainStrength:
			_rainKind = str(_kind)
			_rainStrength = float(effects[_kind]["strength"])
	if _rainKind.is_empty():
		_rainKind = ""
		rainEffect = {}
		ApplyWeatherMask(WeatherRain, {}, _rect)
	else:
		# 记住玩家此刻淋的那一档雨：闪/劈只看这一档自己的勾选。
		self.rainKind = _rainKind
		var _chosen: Dictionary = effects[_rainKind]
		rainEffect = _chosen
		ApplyWeatherMask(WeatherRain, _chosen, _rect)
		var _rainMat := WeatherRain.material as ShaderMaterial
		if _rainMat != null:
			var _preset: Dictionary = RAIN_PRESETS[_rainKind]
			_rainMat.set_shader_parameter("intensity", float(_preset["intensity"]) * _rainStrength)
			_rainMat.set_shader_parameter("density", float(_preset["density"]))
			_rainMat.set_shader_parameter("fall_speed", float(_preset["speed"]))
			_rainMat.set_shader_parameter("slant", float(_preset["slant"]))
			# 水花按屏幕像素反查世界格，镜头一动就要跟着更新地图的屏幕原点。
			_rainMat.set_shader_parameter("map_screen_origin", mapRoot.position)

	if effects.has("snow"):
		ApplyWeatherMask(WeatherSnow, effects["snow"], _rect)
		var _snowMat := WeatherSnow.material as ShaderMaterial
		if _snowMat != null:
			_snowMat.set_shader_parameter("intensity",
				0.85 * float(effects["snow"]["strength"]))
	else:
		ApplyWeatherMask(WeatherSnow, {}, _rect)

	if effects.has("fog"):
		ApplyFogMask(effects["fog"], _rect)
		# 基准浓度 = 这片雾落地时按 Editor 区间摇出来的那个值，再乘玩家离雾心的深浅。
		fogDensityBase = float(effects["fog"].get("density", FOG_DENSITY_FALLBACK)) \
			* float(effects["fog"]["strength"])
		fogRuntime = true
	else:
		ApplyFogMask({}, _rect)
		if fogRuntime:
			fogRuntime = false
			fogDensityBase = 0.0
			# 这片雾到点散了：循环退回没风那一档，下一片雾从满浓度重新开始。
			fogPhase = FogPhase.CALM
			fogWait = 0.0

	# 闪层这里不管：它由 _refresh_flash_area 自己定门与遮罩（门 = 玩家脚下那片雨）。
	# 不要在这里按雨强推强度：白闪的亮灭由事件与门决定，乘雨强会让闪忽明忽暗。

	# 风是独立通道：只改雨雪雾的倾斜和流速，不和它们抢启停。
	# 天气层不认档位：不管来的是微风还是中风，推给雨/雪/雾/云影的一律是微风那一格的风值，
	# 和拆档前一条到底的口径一模一样。档位只进风域消息（树那一侧自己吃）。
	windTarget = 0.0
	for _raw in ConstDefine.WIND_KINDS:
		var _tier := str(_raw)
		if not effects.has(_tier):
			continue
		var _strength := float(effects[_tier]["strength"])
		windTarget = maxf(windTarget, _strength * windScaleLight)
	if effects.has("cloud"):
		if cloudArea.is_empty():
			cloudSlots.fill(Vector4.ZERO)
			cloudPending.clear()
			cloudBatchActive = false
			cloudSpawnTimer = 1.0
		cloudArea = {
			"center": effects["cloud"]["center"],
			"radius": effects["cloud"]["radius"],
		}
		cloudLingering = false
		WeatherCloud.visible = true
	else:
		cloudArea = {}
		cloudPending.clear()
		var _anyCloud := false
		for _slot in cloudSlots:
			if _slot.z > 0.0:
				_anyCloud = true
				break
		if _anyCloud:
			# 视野里的云不凭空消失：停刷，等它们自己飘出去再关层。
			cloudLingering = true
		else:
			cloudLingering = false
			WeatherCloud.visible = false

	# 淋雨档位真变了才通知（空 = 雨停）。必须放在 shader 参数写完之后：
	# 收听方（雨声）要立刻读 rain_area() 拿雨区中心/半径，早了会读到上一拍的空状态。
	if _rainKind != _prevRainKind:
		RainStateChanged.emit(_rainKind)


## 雷击落点：玩家正淋着的这片雨的天气圆里任一格地图格（格心落在圆的像素半径内）；
## 玩家在雨里，落点在圈内即使屏外也照劈。落点跟着这片雨走、不跟镜头走；
## 摇不中给 (-1,-1)，这一次退回只闪不劈。
## 圆在等距投影里是斜的，按外接方形反复撒点、命中圈内即取（和 pick_weather_cell 同一套路子）。
func StrikeCell(effect: Dictionary) -> Vector2i:
	if effect.is_empty():
		return Vector2i(-1, -1)
	var _center: Vector2 = effect["center"]
	var _radius := float(effect["radius"])
	var _base: Vector2i = effect["cell"]
	# 外接方形换算成格数：横着一格 _tile.x 像素、纵着一格 _tile.y 像素。
	var _reach := int(ceilf(_radius * (1.0 / tile.x + 1.0 / tile.y)))
	for _attempt in 60:
		var _cell := Vector2i(
			_base.x + randi_range(-_reach, _reach),
			_base.y + randi_range(-_reach, _reach))
		if not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
			continue
		if WORLD_LOGIC.CellCenter(_cell, mapH, tile).distance_to(_center) > _radius:
			continue
		return _cell
	return Vector2i(-1, -1)


## 把某一层天气限制在屏幕上的一个圆里；effect 为空就整层关掉。
func ApplyWeatherMask(layer: ColorRect, effect: Dictionary, rect: Vector2) -> void:
	layer.visible = not effect.is_empty()
	var _material := layer._material as ShaderMaterial
	if _material == null:
		return
	_material.set_shader_parameter("rect_px", rect)
	if effect.is_empty():
		_material.set_shader_parameter("area_on", 0.0)
		return
	var _screenCenter := mapRoot.position + (effect["center"] as Vector2) * cameraZoom
	_material.set_shader_parameter("area_center", _screenCenter)
	_material.set_shader_parameter("area_radius", float(effect["radius"]) * cameraZoom)
	_material.set_shader_parameter("areaSoft", float(effect["soft"]) * cameraZoom)
	_material.set_shader_parameter("area_on", 1.0)


## 雾层的范围与浓淡：走世界坐标，不走屏幕那套 area_*（其余几层照旧钉屏幕圆）。
## effect 为空就整层关掉；雾心、半径、羽化一律收世界像素，缩放交给 shader 自己算。
func ApplyFogMask(effect: Dictionary, rect: Vector2) -> void:
	WeatherFog.visible = not effect.is_empty()
	var _material := WeatherFog._material as ShaderMaterial
	if _material == null:
		return
	_material.set_shader_parameter("rect_px", rect)
	if effect.is_empty():
		_material.set_shader_parameter("area_on", 0.0)
		return
	_material.set_shader_parameter("world_center", effect["center"])
	_material.set_shader_parameter("world_radius", float(effect["radius"]))
	_material.set_shader_parameter("world_soft", float(effect["soft"]))
	_material.set_shader_parameter("area_on", 1.0)
	PushFogCamera(_material)


## 渲染拍：镜头挪了就把世界换算的两个数补推一次，没挪不推。
func RefreshFogCamera() -> void:
	if WeatherFog == null or not WeatherFog.visible or mapRoot == null:
		return
	var _material := WeatherFog._material as ShaderMaterial
	if _material != null:
		PushFogCamera(_material)


## 屏幕像素 → 世界像素的两个换算数：MapRoot 在屏幕上的原点 + 镜头缩放。
## 相机一动雾的花纹就跟着地形走，不再是贴着一块屏幕滑。
func PushFogCamera(material: ShaderMaterial) -> void:
	if mapRoot == null:
		return
	if fogOriginApplied == mapRoot.position and is_equal_approx(fogZoomApplied, cameraZoom):
		return
	fogOriginApplied = mapRoot.position
	fogZoomApplied = cameraZoom
	material.set_shader_parameter("origin_screen", mapRoot.position)
	material.set_shader_parameter("world_zoom", cameraZoom)


## 雨层水花的立绘遮罩：建筑/石头/山体这些高物件的画面位置会落到它们背后的地面格上，
## 那里常常还在迷雾里；把当前可见立绘的绘制矩形画进一张 160×90 的小图，
## 让雨 shader 在“已探索地面”之外也允许落在立绘上。节流 0.12 秒。
func UpdateRainPropMask(delta: float) -> void:
	if WeatherRain == null or not WeatherRain.visible or rainMaskImage == null:
		return
	rainMaskTimer -= delta
	if rainMaskTimer > 0.0:
		return
	rainMaskTimer = RAIN_MASK_PERIOD
	# 遮罩只跟镜头位置、雨层尺寸和"可见立绘在哪"有关：这一拍先取指纹，和上一拍一样就跳过，
	# 连同贴图上传一起省掉。尺寸也进指纹：窗口缩放后遮罩的比例尺变了，该重画的必须重画。
	if mapRoot == null:
		return
	var _tokens := PropScanList()
	var _tokenHash := VisibleTokenHash(_tokens)
	var _screen := WeatherRain.size
	if mapRoot.position == rainMaskCam and _tokenHash == rainMaskTokens \
			and _screen == rainMaskScreen:
		return
	rainMaskCam = mapRoot.position
	rainMaskTokens = _tokenHash
	rainMaskScreen = _screen
	rainMaskImage.fill(Color.BLACK)
	if _screen.x <= 0.0 or _screen.y <= 0.0:
		# 尺寸归零时遮罩清空就够了；尺寸回来时指纹对不上，下一拍自己重画。
		return
	var _scale := Vector2(float(RAIN_MASK_W), float(RAIN_MASK_H)) / _screen
	var _bounds := Rect2i(0, 0, RAIN_MASK_W, RAIN_MASK_H)
	for _token in _tokens:
		if not is_instance_valid(_token):
			continue
		if not _token.visible or not _token.has_meta("drawnRect") or not _token.has_meta("tex"):
			continue
		var _drawn: Rect2 = _token.get_meta("drawnRect")
		var _texture: Texture2D = _token.get_meta("tex")
		if _texture != null:
			# 用遮挡那套 96×96 alpha 缩略图把矩形收紧到实际不透明范围，别把透明留白算成物件。
			var _alpha := alphaLookup.call(_texture) as Image
			if _alpha != null and _alpha.get_width() > 0 and _alpha.get_height() > 0:
				var _used := UsedRectFor(_texture, _alpha)
				var _alphaSize := Vector2(_alpha.get_width(), _alpha.get_height())
				if _used.size.x > 0 and _used.size.y > 0:
					_drawn = Rect2(
						_drawn.position + _drawn.size * (Vector2(_used.position) / _alphaSize),
						_drawn.size * (Vector2(_used.size) / _alphaSize))
		if _drawn.size.x <= 0.0 or _drawn.size.y <= 0.0:
			continue
		var _xform := _token.get_global_transform()
		var _p0 := _xform * _drawn.position
		var _p1 := _xform * (_drawn.position + _drawn.size)
		var _rect := Rect2(_p0, _p1 - _p0)
		var _maskRect := Rect2i(
			Vector2i(floori(_rect.position.x * _scale.x), floori(_rect.position.y * _scale.y)),
			Vector2i(ceili(_rect.size.x * _scale.x), ceili(_rect.size.y * _scale.y)))
		_maskRect = _maskRect.intersection(_bounds).grow(-1)
		if _maskRect.size.x <= 0 or _maskRect.size.y <= 0:
			continue
		rainMaskImage.fill_rect(_maskRect, Color.WHITE)
	rainMaskTexture.update(rainMaskImage)


## %Objects 子节点增删的置脏钩子：不在信号里改缓存，留给下一次扫描重建。
## child_entered_tree/child_exiting_tree 各带一个 Node 参数，默认收下不用的它，
## 直调（无参）也兼容。
func MarkPropScanDirty(_node: Node = null) -> void:
	propScanDirty = true


## 可见立绘的指纹：按遍历顺序把每张可见立绘滚进一个整数。
## 遮罩由位置、尺寸、旋转和非等比缩放（x/y 都要，非等比缩放会改变投影后的矩形）以及贴图决定，
## 所以整份变换里除平移外的三项都得混进来：
## 物件池会原地换内容（实例不变、位置/贴图变），台风垃圾还带旋转缩放，这些都必须计入；
## 用顺序相关的滚法而不是求和，两个立绘互换位置也能发现。
func VisibleTokenHash(tokens: Array[Control]) -> int:
	var _total := 0
	for _token in tokens:
		if not is_instance_valid(_token) or not _token.visible:
			continue
		var _xform := _token.get_global_transform()
		var _texId := 0
		if _token.has_meta("tex"):
			var _tex := _token.get_meta("tex") as Texture2D
			if _tex != null:
				_texId = int(_tex.get_instance_id())
		_total = (_total * 1000003 \
			+ _token.get_instance_id() \
			+ int(_xform.origin.x) * 7919 + int(_xform.origin.y) * 104729 \
			+ int(_token.size.x) + int(_token.size.y) * 31 \
			+ int(_xform.get_rotation() * 4096.0) \
			+ int(_xform.get_scale().x * 4096.0) \
			+ int(_xform.get_scale().y * 4096.0) * 131 \
			+ int(_texId)) & 0x7FFFFFFF
	return _total


## 扫描用的 Control 子节点表：脏了或子节点总数对不上才重建，其余扫描直接复用。
## 2026-11-11 分组后 Objects 直挂的是类型组容器：token 表走视图注入的拍平 Callable。
func PropScanList() -> Array[Control]:
	var _flat: Array = orderChildrenCb.call() if orderChildrenCb.is_valid() \
		else (objectsLayer.get_children() if objectsLayer != null else [])
	var _count := _flat.size()
	if not propScanDirty and propChildCount == _count:
		return propScanCache
	propScanDirty = false
	propChildCount = _count
	var _list: Array[Control] = []
	for _child in _flat:
		if _child is Control:
			_list.append(_child)
	propScanCache = _list
	return _list


## 恒定值的记忆化：同一贴图的 alpha 缩略图不会变，used_rect 只算一次。
func UsedRectFor(texture: Texture2D, alpha: Image) -> Rect2i:
	var _key := texture.get_instance_id()
	if propUsedRects.has(_key):
		return propUsedRects[_key]
	var _used := alpha.get_used_rect()
	propUsedRects[_key] = _used
	return _used


func ApplyRain(intensity: float, density: float, speed: float, slant: float) -> void:
	var _material := WeatherRain._material as ShaderMaterial
	if _material != null:
		_material.set_shader_parameter("intensity", intensity)
		_material.set_shader_parameter("density", density)
		_material.set_shader_parameter("fall_speed", speed)
		_material.set_shader_parameter("slant", slant)
	WeatherRain.visible = true


func ApplyFog(density: float) -> void:
	fogDensityBase = density
	fogRuntime = false
	var _material := WeatherFog._material as ShaderMaterial
	if _material != null:
		_material.set_shader_parameter("density", density * fogFade)
	WeatherFog.visible = true


func UpdateWind(delta: float) -> void:
	wind = move_toward(wind, windTarget, delta * 0.4)
	UpdateFogFade(delta)
	# 雪的风程在这里按平滑后的风值积分：起风/停风只改横漂速度本身，
	# 不能像旧版那样让 shader 写 TIME×wind——TIME 越跑越大，换风那几秒会整片横扫。
	# 只累加不回绕：float32 跑到几小时也只有零点几像素的量化，不存在精度问题。
	windTime += wind * delta
	if absf(windTime - windTimeApplied) >= 0.0005:
		windTimeApplied = windTime
		var _snowPhase := WeatherSnow.material as ShaderMaterial
		if _snowPhase != null:
			_snowPhase.set_shader_parameter("windTime", windTime)
	if absf(wind - windApplied) < 0.004:
		return
	# 天气层吃的那一条：_wind 在 _apply_visual 里就乘过微风那一格了，档位不掺进来，
	# 所以雨/雪/雾/云影拿到的数和拆档前一条到底时一模一样，连单位都没变。
	# 树不吃这里：树的风域消息在 update_runtime 里发，_update_wind 不再碰风摆材质。
	var _applied := wind
	windApplied = wind
	var _fogMaterial := WeatherFog.material as ShaderMaterial
	if _fogMaterial != null:
		_fogMaterial.set_shader_parameter("wind", _applied)
		_fogMaterial.set_shader_parameter("wind_dir", WIND_DIR)
	var _cloudMaterial := WeatherCloud.material as ShaderMaterial
	if _cloudMaterial != null:
		_cloudMaterial.set_shader_parameter("wind", _applied)
	# 风推雨和雪：雨只倾斜不加速；雪只把横漂速度按风值轻推，下坠不受风影响。
	var _rainMaterial := WeatherRain.material as ShaderMaterial
	if _rainMaterial != null:
		_rainMaterial.set_shader_parameter("wind", _applied)
		_rainMaterial.set_shader_parameter("wind_dir", WIND_DIR)
	var _snowMaterial := WeatherSnow.material as ShaderMaterial
	if _snowMaterial != null:
		_snowMaterial.set_shader_parameter("wind", _applied)
		_snowMaterial.set_shader_parameter("wind_dir", WIND_DIR)


## 起风后雾不是一次吹散就完事（11-04 用户口径）：快速吹散 → 等一段 → 慢慢重聚 → 再等一段
## → 又被吹散，这样一轮轮走到风停、或者这片雾到点消失。风停退回原来的慢档聚满。
## 雾浓度的单一写入口径：density 一律 = _fog_density_base × _fog_fade，只在这一处写。
func UpdateFogFade(delta: float) -> void:
	if windTarget <= FOG_WIND_ON_THRESHOLD:
		# 风散了：不抽循环，按慢速率把雾聚回来（与改之前的风停行为一模一样）。
		fogPhase = FogPhase.CALM
		fogWait = 0.0
		fogFade = move_toward(fogFade, 1.0, FOG_GATHER_RATE * delta)
	elif fogPhase == FogPhase.CALM:
		# 起风这一刻先转入吹散，下一拍开始往下压。
		fogPhase = FogPhase.BLOW
	elif fogPhase == FogPhase.BLOW:
		fogFade = move_toward(fogFade, 0.0, FOG_BLOW_RATE * delta)
		if fogFade <= 0.001:
			fogPhase = FogPhase.WAIT_GATHER
			fogWait = RollFogWait()
	elif fogPhase == FogPhase.WAIT_GATHER:
		# 散着不动，等"重聚倒计时"到点。
		fogWait -= delta
		if fogWait <= 0.0:
			fogPhase = FogPhase.GATHER
	elif fogPhase == FogPhase.GATHER:
		fogFade = move_toward(fogFade, 1.0, FOG_GATHER_RATE * delta)
		if fogFade >= 0.999:
			fogPhase = FogPhase.WAIT_BLOW
			fogWait = RollFogWait()
	elif fogPhase == FogPhase.WAIT_BLOW:
		# 聚满了顶着风撑一段"再吹散倒计时"，到点再来一轮。
		fogWait -= delta
		if fogWait <= 0.0:
			fogPhase = FogPhase.BLOW
	if absf(fogFade - fogFadeApplied) < 0.002 \
			and is_equal_approx(fogDensityBase, fogBaseApplied):
		return
	fogFadeApplied = fogFade
	fogBaseApplied = fogDensityBase
	var _material := WeatherFog._material as ShaderMaterial
	if _material != null:
		_material.set_shader_parameter("density", fogDensityBase * fogFade)


## 当前这一段把雾定在哪个档位（给强度静止判定用，与 _update_fog_fade 的分工一一对应）：
## 吹散中与散着等重聚这两段定在空，重聚中与聚满等再吹散这两段定在满。
func FogFadeTarget() -> float:
	return 0.0 if (fogPhase == FogPhase.BLOW or fogPhase == FogPhase.WAIT_GATHER) else 1.0


## 一段"等一等"有多久：5~10 游戏分钟里摇一个落点，再按当前昼夜长度换成现实秒。
## 默认白天 4 分 / 夜晚 2 分（1 游戏小时 = 15 现实秒）时，5~10 游戏分钟 = 1.25~2.5 现实秒。
## 摇值用本件自己的随机数：这是画面节律，不进地图存盘，也不受世界事件那颗种子影响。
func RollFogWait() -> float:
	var _minutes := randf_range(FOG_CYCLE_WAIT_MIN_GAME_MINUTES, FOG_CYCLE_WAIT_MAX_GAME_MINUTES)
	var _hourSeconds := float(ClockMgr.Instance.HourSeconds())
	if _hourSeconds <= 0.0:
		return _minutes
	return _minutes * _hourSeconds / 60.0


## 云的纵向落点：整屏偏上/偏下都行，纯随机。以前按"现有云的最大空隙"挑，
## 结果每次都往中间空档钻、看起来又挤又规整；允许叠、允许散才自然。
func PickCloudY(originY: float, viewY: float) -> float:
	return randf_range(originY + viewY * 0.08, originY + viewY * 0.92)


## 测试面板"云"：清掉场上这波、立刻重开（自然天气仍按"出视野才补"的节奏）。
func DebugRestartClouds() -> void:
	if WeatherCloud == null:
		return
	cloudSlots.fill(Vector4.ZERO)
	cloudPending.clear()
	cloudBatchActive = false
	cloudLingering = false
	cloudSpawnTimer = 0.2


func SpawnCloud(edge: float, y: float, depth: float) -> void:
	for _i in CLOUD_SLOTS:
		if cloudSlots[_i].z > 0.0:
			continue
		# 半长（世界像素）；屏幕边缘出生、随风横穿画面。
		# 不按天气区中心撒点：区半径 41~100 格，撒出来基本都在屏幕外（11-05 实机复现）。
		var _halfLen := randf_range(260.0, 560.0)
		# 云的实际轮廓约占世界矩形的 90%；让它贴着视野右边界外 0~1 格出生，
		# 正常向左走 1~2 秒就进画面（55px/s），不会刷到看不见的远处。
		var _visHalf := _halfLen * 0.9
		var _margin := depth + randf_range(0.0, CELL_DIAGONAL * 0.5)
		var _x := edge + _visHalf + _margin if WIND_DIR < 0.0 else edge - _visHalf - _margin
		# 不能出地图：人在地图边上时屏幕外就是黑边，云落在黑边上看不见。
		var _mapPx := WeatherCloud.size
		var _hy := _halfLen * 0.45
		_x = clampf(_x, _visHalf, maxf(_mapPx._x - _visHalf, _visHalf))
		var _cy := clampf(y, _hy, maxf(_mapPx.y - _hy, _hy))
		cloudSlots[_i] = Vector4(_x, _cy, _halfLen, randf_range(0.28, 0.48))
		var _shape := randi_range(0, CLOUD_TEXTURES.size() - 1)
		cloudTexIdx[_i] = _shape
		cloudVariants[_i] = _shape
		return
