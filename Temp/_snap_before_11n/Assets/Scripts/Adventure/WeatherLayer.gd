extends Node2D

# 天气件（结构优化清单 10.2"可登记可摘"）,雨/雪/雾/云影/风/闪电的画面与强度 .

# 预载逻辑库,天气圆的格心换算与格越界判定，和视图用的是同一份静态实现 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 地形常量表,pick_weather_cell 挑陆地格要拿 WATER 判水面，和视图用的是同一份定义 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

# 同时在场的云最多这么多朵 .
const CLOUD_SLOTS := 8
# 云影图集里的形状格数（4×3） .
const CLOUD_VARIANTS := 12
# 风往哪边吹,-1 向左,+1 向右 .
const WIND_DIR := -1.0
# 两档风（11-03 拆档）各一格倍率，Editor 手感段里填的就是定值,进游戏不再摇强度 .
const WIND_LIGHT_MIN := 0.0
# 常量: windlight最大 .
const WIND_LIGHT_MAX := 2.0
# 常量: windmoderatemin .
const WIND_MODERATE_MIN := 2.0
# 常量: windmoderate最大 .
const WIND_MODERATE_MAX := 4.0
# 一格斜向的世界像素长度 .
const CELL_DIAGONAL := 98.39
# 三档雨各自的强度参数 .
const RAIN_PRESETS := {
	"lightRain": {"intensity": 0.30, "density": 90.0, "speed": 1.5, "slant": 0.10},
	"moderateRain": {"intensity": 0.55, "density": 130.0, "speed": 2.2, "slant": 0.13},
	"heavyRain": {"intensity": 0.85, "density": 170.0, "speed": 2.9, "slant": 0.16},
}
# 雾的兜底浓度,只在两处在用——测试面板点「雾」走的老直开路径，以及雾场身上, 没带 density 的旧数据 .
const FOG_DENSITY_FALLBACK := 0.62
# 雨层水花的立绘遮罩分辨率,只用来判断屏幕点压没压到可见立绘，够粗就行 .
const RAIN_MASK_W := 320
# 常量: 雨maskh .
const RAIN_MASK_H := 180
# 立绘遮罩重画的节拍（秒） .
const RAIN_MASK_PERIOD := 0.12
# 闪电画面的节拍（真实秒）,每满一拍起一次闪电事件，shader 由事件驱动，不再自己按 TIME 起闪 .
const LIGHTNING_PERIOD := 6.0
# 落雷几率没配（排班件没接线）时的兜底,一次闪电里，每片勾了落雷的雨各 8% 劈下来 .
const THUNDER_CHANCE_FALLBACK := 0.08
# 一次闪电事件的三连闪时长（秒）,strike_time 从 0 走到这里，之后 shader 输出透明 .
const FLASH_EVENT_SECONDS := 0.55
# 闪层亮度钉成满档,白闪出不出现由"玩家有没有淋着勾了闪电的雨"决定，不再乘雨强 .
const FLASH_STRENGTH := 0.75
# 天气渲染侧两帧一刷 .
const RENDER_TICK_FRAMES := 2
# 检测结果换档时，画面强度用这个速度淡过去，避免一秒一跳 .
const WEATHER_STRENGTH_RATE := 4.0
# 起风后雾的分段循环（11-04 用户口径）,吹散 → 等一段 → 重聚 → 等一段 → 再吹散，, 直到风停或这片雾到点消失 .
const FOG_CYCLE_WAIT_MIN_GAME_MINUTES := 5.0
# 常量: 迷雾cyclewait最大gameminutes .
const FOG_CYCLE_WAIT_MAX_GAME_MINUTES := 10.0
# 吹散与重聚各自的淡变速度（每现实秒）,吹散快,重聚慢 .
const FOG_BLOW_RATE := 1.2
# 常量: 迷雾gatherrate .
const FOG_GATHER_RATE := 0.15
# 风值过这条线才算"起风"，与拆档前的口径一致 .
const FOG_WIND_ON_THRESHOLD := 0.5

## 雾的风循环走到哪一段。
enum FogPhase {
	CALM,          ## 没风：雾按慢速率聚满，不抽循环
	BLOW,          ## 吹散中：浓度快速往 0 走
	WAIT_GATHER,   ## 散着，等一个重聚倒计时
	GATHER,        ## 重聚中：浓度慢慢往满档走
	WAIT_BLOW,     ## 聚满了，等一个再吹散倒计时
}
# 12 张独立的 64×32 云剪影（灰度 WebP，只取 .r） .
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

# 命中雷击时往世界上抛,世界侧拿格子去走 _trigger_disaster_at(&"thunder", ...) .
signal LightningStrikeRequested(cell: Vector2i)

# 玩家淋雨档位变化时往世界上抛（空 = 雨停）,给声音模块播/停雨声用 .
signal RainStateChanged(kind: String)

# —— 场景引用（setup 传入，不找视图）—— .
var WeatherRain: ColorRect
# 天气雪 .
var WeatherSnow: ColorRect
# 天气迷雾 .
var WeatherFog: ColorRect
# 天气云 .
var WeatherCloud: ColorRect
# 天气闪电 .
var WeatherFlash: ColorRect
# 地图root .
var MapRoot: Node2D
# 地图clip .
var MapClip: Control
# 物件层 .
var ObjectsLayer: Node2D
# 视图的立绘 alpha 缩略图查询,func(texture: Texture2D) -> Image .
var alphaLookup: Callable
# 镜头缩放 .
var CameraZoom := 0.50
# tile .
var tile := Vector2(176.0, 88.0)
# 排班件（WorldEventRuntime）,晚到依赖，bind_world_events 补挂 .
var worldEvents = null

# —— 地图形状与数据（configure_map / configure_rain 传入）—— .
var MapW := 64
# 地图h .
var MapH := 64
# 地图数据引用（configure_map 传入，字典按引用共享不复制）,pick_weather_cell 查地形用 .
var mapData: Dictionary = {}

# 摘件闸门,teardown 后 render_tick 归零，画面与状态一并清掉 .
var tornDown := false

# —— 以下成员与 WorldView 原名一一对应，搬来未改 —— .
var weatherTargets: Dictionary = {}
# 天气effects .
var weatherEffects: Dictionary = {}
# 天气applied .
var weatherApplied := false
# 强度静止闸门,update_runtime 一秒一拍重建目标档位，内容真变了才让 _weather_rev 加一 .
var weatherRev := 0
# 天气steadyrev .
var weatherSteadyRev := -1
# 天气frames .
var weatherFrames := 0
# 天气delta .
var weatherDelta := 0.0
# 雨effect .
var rainEffect: Dictionary = {}
# 雾的浓度由 _update_fog_fade 统一写,这里记基准值和是否由运行时天气驱动 .
var fogRuntime := false
# 迷雾基础applied .
var fogBaseApplied := -1.0
# 云影天气生效时，云只在这块圆里刷 .
var cloudArea: Dictionary = {}
# 雨mask图像 .
var rainMaskImage: Image
# 雨mask贴图 .
var rainMaskTexture: ImageTexture
# 雨masktimer .
var rainMaskTimer := 0.0
# 上一拍遮罩的指纹,镜头位置 + 雨层尺寸（窗口缩放后比例尺会变）+ 可见立绘指纹 .
var rainMaskCam := Vector2(INF, INF)
# 雨masktokens .
var rainMaskTokens := -1
# 雨maskscreen .
var rainMaskScreen := Vector2(INF, INF)
# 雨遮罩扫描缓存,%Objects 的 Control 子节点表 .
var propScanCache: Array[Control] = []
# Objects 子节点的拍平枚举（2026-11-11 分组后）,视图注入，token 表经它取，不再直翻子节点 .
var orderChildrenCb: Callable = Callable()
# prop扫描dirty .
var propScanDirty := true
# propchild数量 .
var propChildCount := -1
# alpha 缩略图（96×96）生成后内容不变，get_used_rect() 恒定,按贴图实例 id 记忆，, 省掉每次扫描对每个立绘重扫 9216 个像素 .
var propUsedRects: Dictionary = {}
# 风值,推给雨/雪/雾/云影的那一条，已经乘过微风那一格的倍率，档位不掺进来 .
var wind := 0.0
# wind目标 .
var windTarget := 0.0
# 上一拍推出去的天气层风值,没变就跳过重推 .
var windApplied := -1.0
# 已发出的风域指纹,只在风场集合变化时发消息，不逐帧广播 .
var windZonesSent: Array = []
# 测试按钮 toggle_wind 的旁路,不经过排班也起一档全图风（只影响树的风域消息） .
var debugWindAmplitude := 0.0
# 调试windmoderate .
var debugWindModerate := false
# 雪横向位移的风程,∫ 风值 dt（秒×风值），只增不减,不回绕 .
var windTime := 0.0
# windtimeapplied .
var windTimeApplied := 0.0
# Editor 手感段两格倍率（tuning.wind_speed_light / wind_speed_moderate）,, 微风格喂天气层 .
var windScaleLight := 1.5
# windscalemoderate .
var windScaleModerate := 3.0
# 迷雾density基础 .
var fogDensityBase := 0.0
# 迷雾fade .
var fogFade := 1.0
# 迷雾fadeapplied .
var fogFadeApplied := -1.0
# 风循环走到哪一段，与当前那一段还剩多少现实秒 .
var fogPhase := FogPhase.CALM
# 迷雾wait .
var fogWait := 0.0
# 雾层世界换算参数的推送指纹,相机不动,缩放不变就不重推 .
var fogOriginApplied := Vector2(INF, INF)
# 迷雾缩放applied .
var fogZoomApplied := -1.0
# 云slots .
var cloudSlots := PackedVector4Array()
# 每朵云用图集第几格（0..11） .
var cloudVariants := PackedInt32Array()
# 云texidx .
var cloudTexIdx := PackedInt32Array()
# 云texapplied .
var cloudTexApplied := PackedInt32Array()
# 云spawntimer .
var cloudSpawnTimer := 0.0
# 云待处理 .
var cloudPending: Array = []
# 云batch激活 .
var cloudBatchActive := false
# 云天气结束时若场上还有云,不再刷新的同时让它们把这一趟飘完，飘出视野再关层 .
var cloudLingering := false
# 空批次 uniform 闸门,云全飘出后材质里已是全零值（shader 默认也是零），, 之后的渲染拍跳过 8 次 cloudN 推送，直到下一朵云出生（有云↔空切换的那一拍各推一次） .
var cloudPushEmpty := true
# 闪电/落雷按真实秒计时（每次事件的三连闪另有 FLASH_EVENT_SECONDS） .
var boltTimer := 0.0
# 玩家此刻正淋着,且该档在 Editor 里勾了"闪电"的雨,名单最多一片（最强的那档，, 和雨层画面选的是同一档） .
var stormPatches: Array[Dictionary] = []
# 这一次闪电的宿主雨片,白闪只亮在它的天气圆里（雨没覆盖的地方不许亮），, 雷击也从"中签的那片"里落 .
var flashPatch: Dictionary = {}
# 闪层推送指纹,屏尺寸 + 该不该亮 + 宿主雨片（换片要重推遮罩半径） .
var flashAreaKey := Vector3.ZERO
# 闪电host键 .
var flashHostKey := Vector3i(-1, -1, -1)
# 玩家此刻淋着的那一档雨（light_rain/moderate_rain/heavy_rain .
var rainKind := ""
# 一次闪电事件,_flash_elapsed 从 0 走到 FLASH_EVENT_SECONDS .
var flashActive := false
# 闪电elapsed .
var flashElapsed := -1.0
# 闪电seed .
var flashSeed := 0.0
# 这次闪电事件画白光的那一格,只有真落雷才有值（-1 = 只闪不劈，天上不画白光） .
var boltCell := Vector2i(-1, -1)
# 测试面板的旁路,debug_strike_lightning 起事件时置位，事件结束/被打断时清掉 .
var debugFlash := false
# 空事件闸门,shader 里 strike_time 的默认值就是 -1，没事件时不必每拍重推 .
var flashIdle := true


# 依赖显式传入（原 WorldView 的 @onready 引用与常量，改为这里收参数）,, rain/snow/fog_rect/cloud_rect/flash_rect = %Rain/%Snow/%WeatherFog/%CloudShadow/%WeatherFlash, map_root_node = %MapRoot（屏幕原点,云的世界坐标换算）, map_clip_node = %MapClip（可见视口尺寸，云的出生边缘）, objects_node  = %Objects（雨丝遮罩要扫可见立绘）, alpha_lookup  = 视图 _alpha_image 的 Callable（遮罩收紧用的 96×96 缩略图缓存）, camera_zoom   = CAMERA_ZOOM（0.50）, tile          = TILE（Vector2(176, 88)）, 排班件此时多半还没建，建好后调 bind_world_events(...) 补挂 .
func Setup(rain: ColorRect, snow: ColorRect, fogRect: ColorRect, cloudRect: ColorRect,
		flashRect: ColorRect, mapRootNode: Node2D, mapClipNode: Control,
		objectsNode: Node2D, alphaLookup: Callable, cameraZoom: float, tile: Vector2,
		orderChildrenCb: Callable = Callable()) -> void:
	WeatherRain = rain
	WeatherSnow = snow
	WeatherFog = fogRect
	WeatherCloud = cloudRect
	WeatherFlash = flashRect
	MapRoot = mapRootNode
	MapClip = mapClipNode
	ObjectsLayer = objectsNode
	self.orderChildrenCb = orderChildrenCb
	self.alphaLookup = alphaLookup
	# 子节点增删信号只置脏不增量维护：重建便宜，语义和全量扫描一致。
	if not ObjectsLayer.child_entered_tree.is_connected(MarkPropScanDirty):
		ObjectsLayer.child_entered_tree.connect(MarkPropScanDirty)
	if not ObjectsLayer.child_exiting_tree.is_connected(MarkPropScanDirty):
		ObjectsLayer.child_exiting_tree.connect(MarkPropScanDirty)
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
			_flashMaterial.set_shader_parameter("strike_time", -1.0)
			_flashMaterial.set_shader_parameter("bolt_x", -1.0)
	flashIdle = true
	# 雪的风程按新世界从零起：材质可能还是上一张图用过的同一份。
	windTime = 0.0
	windTimeApplied = 0.0
	if WeatherSnow != null:
		var _snowMaterial := WeatherSnow.material as ShaderMaterial
		if _snowMaterial != null:
			_snowMaterial.set_shader_parameter("wind_time", 0.0)
	# 风域消息的指纹按新世界清空：装配完下一拍 update_runtime 会重新发一条。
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
		var _material := WeatherRain.material as ShaderMaterial
		if _material != null:
			_material.set_shader_parameter("map_zoom", CameraZoom)


# 晚到依赖,世界装载出排班件（WorldEventRuntime）后补挂 .
func BindWorldEvents(events) -> void:
	worldEvents = events


# 两档风速倍率（Editor 的 tuning.wind_speed_light / wind_speed_moderate）,, 微风 0~2,中风 2~4，各按自己那格的上下限钳 .
func SetWindScales(light: float, moderate: float) -> void:
	windScaleLight = clampf(light, WIND_LIGHT_MIN, WIND_LIGHT_MAX)
	windScaleModerate = clampf(moderate, WIND_MODERATE_MIN, WIND_MODERATE_MAX)
	# 倍率变了要让下一拍重推一次天气层 shader（_wind 本身没变时会被跳过），
	# 并让下一拍把风域消息重发一条（树那一侧的 amplitude 跟着换）。
	windApplied = -1.0
	windZonesSent = []


# 地图装载（原 WorldView.SetupGround 里天气那一段，原样搬）,, 云影铺满整张地图，坐在世界坐标里 .
func ConfigureMap(mapSize: Vector2, mapW: int, mapH: int, mapData: Dictionary) -> void:
	self.MapW = mapW
	self.MapH = mapH
	self.mapData = mapData
	WeatherCloud.position = Vector2.ZERO
	WeatherCloud.size = mapSize
	var _cloudMaterial := WeatherCloud.material as ShaderMaterial
	if _cloudMaterial != null:
		_cloudMaterial.set_shader_parameter("map_size", mapSize)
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


# 雨层参数（原 WorldView.SetupLayers 里天气那一段，原样搬）,, 雨层的水花吃同一张迷雾图,没揭开的格子只下雨丝，不冒落地水花 .
func ConfigureRain(exploredMap: Texture2D) -> void:
	var _rainMaterial := WeatherRain.material as ShaderMaterial
	if _rainMaterial != null:
		_rainMaterial.set_shader_parameter("explored_map", exploredMap)
		_rainMaterial.set_shader_parameter("map_size", Vector2(MapW, MapH))
		_rainMaterial.set_shader_parameter("origin_offset",
				Vector2(MapH * tile.x * 0.5, tile.y * 0.5))
		_rainMaterial.set_shader_parameter("half_w", tile.x * 0.5)
		_rainMaterial.set_shader_parameter("half_h", tile.y * 0.5)
		_rainMaterial.set_shader_parameter("map_zoom", CameraZoom)
	rainMaskImage = Image.create(RAIN_MASK_W, RAIN_MASK_H, false, Image.FORMAT_RGBA8)
	rainMaskImage.fill(Color.BLACK)
	rainMaskTexture = ImageTexture.create_from_image(rainMaskImage)
	if _rainMaterial != null:
		_rainMaterial.set_shader_parameter("prop_mask", rainMaskTexture)


# 雨区查询（原 WorldView._bird_rain_area，原样搬）,鸟脑避雨判定要用的, "世界坐标里的雨圈" .
func RainArea() -> Dictionary:
	if WeatherRain == null or not WeatherRain.visible or MapRoot == null:
		return {}
	var _material := WeatherRain.material as ShaderMaterial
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
		"center": (_centerScreen - MapRoot.position) / CameraZoom,
		"radius": _radiusScreen / CameraZoom,
	}


# 天气排班的落点挑选（原 WorldView.pick_weather_cell，原样搬）,随便一块陆地，, 不躲城镇（天上下雨不看城里城外） .
func PickWeatherCell(rng: RandomNumberGenerator) -> Vector2i:
	for _attempt in 60:
		var _cell := Vector2i(
			rng.randi_range(0, maxi(MapW - 1, 0)),
			rng.randi_range(0, maxi(MapH - 1, 0)))
		if not WORLD_LOGIC.InBounds(_cell, MapW, MapH):
			continue
		if WORLD_LOGIC.TerrainAt(mapData, _cell) == ADVENTURE_MODEL_DEFINE.WATER:
			continue
		return _cell
	return Vector2i(-1, -1)


# 渲染拍,攒够两帧才返回累计 delta，其余帧返回 0 .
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


# 天气检测一秒一拍,按英雄当前位置算哪些天气生效,强度多少 .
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


# 风域消息（Topics.WEATHER_WIND）,只在风场集合变化时发一条，不逐帧广播 .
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
				"center": WORLD_LOGIC.CellCenter(_entry["cell"], MapH, tile),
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
		"light_amp": windScaleLight, "strong_amp": windScaleModerate,
	})


# toggle_wind 的测试旁路,不经过排班也起一档全图风（半径盖满整张图），, 与旧按钮"树按中风那一格摆"的行为对齐 .
func DebugWindZone() -> Dictionary:
	@warning_ignore("integer_division")
	var _halfMapW := MapW / 2
	@warning_ignore("integer_division")
	var _halfMapH := MapH / 2
	var _center := WORLD_LOGIC.CellCenter(
		Vector2i(maxi(_halfMapW, 0), maxi(_halfMapH, 0)), MapH, tile)
	var _radius := Vector2(MapW * tile.x, MapH * tile.y).length()
	return {
		"center": _center,
		"radius": _radius + CELL_DIAGONAL,
		"soft": 1.0,
		"amplitude": debugWindAmplitude,
	}


# 渲染拍,把一秒一换的目标强度平滑过去，只在值真的变了时才重写 shader 参数 .
func UpdateVisual(step: float) -> void:
	var _idle := weatherApplied and weatherRev == weatherSteadyRev
	var _changed := false
	var _t := Time.get_ticks_usec()
	if not _idle:
		var _smoothed := SmoothWeatherEffects(step)
		_changed = not weatherApplied or _smoothed != weatherEffects
		if _changed:
			weatherEffects = _smoothed
			weatherApplied = true
			ApplyWeatherEffects(weatherEffects)
	NoteCost("天气:强度", _t)
	_t = Time.get_ticks_usec()
	UpdateWind(step)
	NoteCost("天气:风", _t)
	_t = Time.get_ticks_usec()
	UpdateWeatherFrame(step)
	NoteCost("天气:帧锚点", _t)
	_t = Time.get_ticks_usec()
	UpdateRainPropMask(step)
	NoteCost("天气:雨遮罩", _t)
	if not _idle:
		# 下一拍能不能带着静止标记跳过：这一拍没算出新差值，且风/雾的 shader 值也推到位了。
		# 换天气、淡入淡出、起风/停风期间 changed 为真或 _weather_settled 为假，标记恒为 -1，
		# 之后每拍照旧逐拍平滑，过渡节奏与原来一致。
		weatherSteadyRev = weatherRev if (not _changed and WeatherSettled()) else -1


# 天气画面内部四段分别计时（Kernel.Perf 没装时空转） .
func NoteCost(label: String, started: int) -> void:
	var _perf: Variant = Kernel.Perf
	if _perf == null:
		return
	_perf.call("NoteSpan", label, Time.get_ticks_usec() - started)


# 风与雾都收敛了吗（update_visual 判定强度静止的第二个条件，与强度无关的通道）,, 风值咬住目标,shader 里的 wind 已推到位 .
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


# 云,只管世界坐标里的位置——新云从玩家**当前屏幕右侧**生出来，之后留在场景里往左飘，不跟镜头 .
func UpdateClouds(delta: float) -> void:
	if WeatherCloud == null or not WeatherCloud.visible or cloudSlots.is_empty():
		return
	var _material := WeatherCloud.material as ShaderMaterial
	if _material == null:
		return
	var _view := MapClip.size / CameraZoom
	var _origin := -MapRoot.position / CameraZoom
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


# 天气测试档,一次只开一种，暴雨 = 大雨 + 闪电 + 薄雾 .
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


# 风,吹起来时云飘得更快,雾被吹散变薄 .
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


# 切换云阴影 .
func ToggleCloudShadow() -> void:
	WeatherCloud.visible = not WeatherCloud.visible
	if WeatherCloud.visible:
		# 重新打开时不留上一轮的旧云，清空后等新的从屏幕右边生出来。
		cloudSlots.fill(Vector4.ZERO)
		cloudPending.clear()
		cloudBatchActive = false
		cloudSpawnTimer = 1.5


# 摘件,清掉运行时状态,关掉全部天气画面 .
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
			_snowMaterial.set_shader_parameter("wind_time", 0.0)
	if WeatherFog != null:
		WeatherFog.visible = false
	if WeatherFlash != null:
		WeatherFlash.visible = false
	if WeatherCloud != null:
		WeatherCloud.visible = false


# smooth天气effects .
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


# collect天气effects .
func CollectWeatherEffects(heroCell: Vector2i) -> Dictionary:
	var _effects: Dictionary = {}
	var _heroPx := WORLD_LOGIC.CellCenter(heroCell, MapH, tile)
	for _raw in worldEvents.ActiveWeather():
		var _entry: Dictionary = _raw
		var _center := WORLD_LOGIC.CellCenter(_entry["cell"], MapH, tile)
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


# 玩家脚下生效的天气里挑出"能打雷的雨",只认玩家正淋着的那档最强雨，, 和 _apply_weather_effects 选雨层画面的规则一致 .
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


# 渲染侧,天气圆钉在世界坐标上，镜头一动手就要重算它的屏幕位置 .
func UpdateWeatherFrame(delta: float) -> void:
	if MapRoot == null:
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
			_rainMat.set_shader_parameter("map_screen_origin", MapRoot.position)
	# 雪格也锚在世界坐标：镜头一动就重推 MapRoot 的屏幕原点，雪不会跟着屏幕滑。
	if WeatherSnow.visible:
		var _snowMat := WeatherSnow.material as ShaderMaterial
		if _snowMat != null:
			_snowMat.set_shader_parameter("map_screen_origin", MapRoot.position)
	TickLightning(delta)


# 雷电同一拍子,每 LIGHTNING_PERIOD 秒起一次闪电事件 .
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


# 一次闪电事件,宿主就是玩家正淋着的那片雨（白闪只亮在它的圆里，雨外不许亮），再摇雷 .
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


# 测试面板,立刻劈一次，绕开排班勾选与触发几率 .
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
			"center": WORLD_LOGIC.CellCenter(cell, MapH, tile),
			"radius": 6.0 * CELL_DIAGONAL,
			"soft": 90.0,
			"thunder": true,
		}
	RefreshFlashArea()
	LightningStrikeRequested.emit(cell)
	if worldEvents != null and worldEvents.has_method("ReportDisaster"):
		worldEvents.call("ReportDisaster", "thunder", cell, 2)


# 把这一拍的事件状态推给 shader,strike_time 驱动三连闪，bolt_x 用落点格当下的屏幕 x .
func PushFlashEvent() -> void:
	if WeatherFlash == null:
		return
	var _material := WeatherFlash.material as ShaderMaterial
	if _material == null:
		return
	if not flashActive or MapRoot == null:
		if flashIdle:
			return
		flashIdle = true
		_material.set_shader_parameter("strike_time", -1.0)
		_material.set_shader_parameter("bolt_x", -1.0)
		# 事件走完：整层关到下一次事件（旧版这里保持可见，空烧一整层全屏混合）。
		WeatherFlash.visible = false
		return
	flashIdle = false
	_material.set_shader_parameter("strike_time", flashElapsed)
	_material.set_shader_parameter("bolt_seed", flashSeed)
	if boltCell.x < 0:
		# 只闪不劈：屏幕亮三下，天上不出现任何白光。
		_material.set_shader_parameter("bolt_x", -1.0)
		return
	var _screen := MapRoot.position \
		+ WORLD_LOGIC.CellCenter(boltCell, MapH, tile) * CameraZoom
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
	_material.set_shader_parameter("bolt_x", _screen.x / _width if _width > 0.0 else -1.0)
	_material.set_shader_parameter("bolt_bottom", clampf(_screen.y / _height, 0.05, 0.95) if _height > 0.0 else 0.82)


# 没有闪电事件,清掉事件状态，并把闪层关到 visible=false / area_on=0 .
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


# 闪不闪的门槛,玩家正淋着的那档雨勾了"闪电"才亮 .
func FlashAllowed() -> bool:
	return debugFlash or not stormPatches.is_empty()


# 闪层的门与遮罩,白闪只亮在这一次的宿主雨片里（雨没覆盖的地方不许打闪电），, 一片合格雨都不剩时整层关掉 .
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
	var _material := WeatherFlash.material as ShaderMaterial
	if _material != null:
		_material.set_shader_parameter("strength", FLASH_STRENGTH)
	RefreshWeatherAnchor(WeatherFlash, _host)


# 每次闪电落雷的几率（0~1）,读 Editor 的"雷击 · 触发几率"，没配时按 8% 兜底 .
func ThunderChance() -> float:
	var _chance := THUNDER_CHANCE_FALLBACK
	if worldEvents != null and worldEvents.has_method("ThunderChance"):
		var _value := float(worldEvents.call("ThunderChance"))
		if _value >= 0.0:
			_chance = _value
	return clampf(_chance, 0.0, 1.0)


# 刷新天气锚点 .
func RefreshWeatherAnchor(layer: ColorRect, effect: Dictionary) -> void:
	if layer == null or not layer.visible or effect.is_empty():
		return
	var _material := layer.material as ShaderMaterial
	if _material == null:
		return
	_material.set_shader_parameter("area_center",
		MapRoot.position + (effect["center"] as Vector2) * CameraZoom)


# 应用天气effects .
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
			_rainMat.set_shader_parameter("map_screen_origin", MapRoot.position)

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


# 雷击落点,玩家正淋着的这片雨的天气圆里任一格地图格（格心落在圆的像素半径内） .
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
		if not WORLD_LOGIC.InBounds(_cell, MapW, MapH):
			continue
		if WORLD_LOGIC.CellCenter(_cell, MapH, tile).distance_to(_center) > _radius:
			continue
		return _cell
	return Vector2i(-1, -1)


# 把某一层天气限制在屏幕上的一个圆里 .
func ApplyWeatherMask(layer: ColorRect, effect: Dictionary, rect: Vector2) -> void:
	layer.visible = not effect.is_empty()
	var _material := layer.material as ShaderMaterial
	if _material == null:
		return
	_material.set_shader_parameter("rect_px", rect)
	if effect.is_empty():
		_material.set_shader_parameter("area_on", 0.0)
		return
	var _screenCenter := MapRoot.position + (effect["center"] as Vector2) * CameraZoom
	_material.set_shader_parameter("area_center", _screenCenter)
	_material.set_shader_parameter("area_radius", float(effect["radius"]) * CameraZoom)
	_material.set_shader_parameter("area_soft", float(effect["soft"]) * CameraZoom)
	_material.set_shader_parameter("area_on", 1.0)


# 雾层的范围与浓淡,走世界坐标，不走屏幕那套 area_*（其余几层照旧钉屏幕圆） .
func ApplyFogMask(effect: Dictionary, rect: Vector2) -> void:
	WeatherFog.visible = not effect.is_empty()
	var _material := WeatherFog.material as ShaderMaterial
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


# 渲染拍,镜头挪了就把世界换算的两个数补推一次，没挪不推 .
func RefreshFogCamera() -> void:
	if WeatherFog == null or not WeatherFog.visible or MapRoot == null:
		return
	var _material := WeatherFog.material as ShaderMaterial
	if _material != null:
		PushFogCamera(_material)


# 屏幕像素 → 世界像素的两个换算数,MapRoot 在屏幕上的原点 + 镜头缩放 .
func PushFogCamera(material: ShaderMaterial) -> void:
	if MapRoot == null:
		return
	if fogOriginApplied == MapRoot.position and is_equal_approx(fogZoomApplied, CameraZoom):
		return
	fogOriginApplied = MapRoot.position
	fogZoomApplied = CameraZoom
	material.set_shader_parameter("origin_screen", MapRoot.position)
	material.set_shader_parameter("world_zoom", CameraZoom)


# 雨层水花的立绘遮罩,建筑/石头/山体这些高物件的画面位置会落到它们背后的地面格上，, 那里常常还在迷雾里 .
func UpdateRainPropMask(delta: float) -> void:
	if WeatherRain == null or not WeatherRain.visible or rainMaskImage == null:
		return
	rainMaskTimer -= delta
	if rainMaskTimer > 0.0:
		return
	rainMaskTimer = RAIN_MASK_PERIOD
	# 遮罩只跟镜头位置、雨层尺寸和"可见立绘在哪"有关：这一拍先取指纹，和上一拍一样就跳过，
	# 连同贴图上传一起省掉。尺寸也进指纹：窗口缩放后遮罩的比例尺变了，该重画的必须重画。
	if MapRoot == null:
		return
	var _tokens := PropScanList()
	var _tokenHash := VisibleTokenHash(_tokens)
	var _screen := WeatherRain.size
	if MapRoot.position == rainMaskCam and _tokenHash == rainMaskTokens \
			and _screen == rainMaskScreen:
		return
	rainMaskCam = MapRoot.position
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


# %Objects 子节点增删的置脏钩子,不在信号里改缓存，留给下一次扫描重建 .
func MarkPropScanDirty(_node: Node = null) -> void:
	propScanDirty = true


# 可见立绘的指纹,按遍历顺序把每张可见立绘滚进一个整数 .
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


# 扫描用的 Control 子节点表,脏了或子节点总数对不上才重建，其余扫描直接复用 .
func PropScanList() -> Array[Control]:
	var _flat: Array = orderChildrenCb.call() if orderChildrenCb.is_valid() \
		else (ObjectsLayer.get_children() if ObjectsLayer != null else [])
	var _count := _flat.size()
	if not propScanDirty and propChildCount == _count:
		return propScanCache
	propScanDirty = false
	propChildCount = _count
	var _list: Array[Control] = []
	for _child in _flat:
		# 池停放中的 token 原地留在层里（不再搬去 Kernel），雨遮罩扫描要跳过。
		if NodePoolService.IsIdle(_child):
			continue
		if _child is Control:
			_list.append(_child)
	propScanCache = _list
	return _list


# 恒定值的记忆化,同一贴图的 alpha 缩略图不会变，used_rect 只算一次 .
func UsedRectFor(texture: Texture2D, alpha: Image) -> Rect2i:
	var _key := texture.get_instance_id()
	if propUsedRects.has(_key):
		return propUsedRects[_key]
	var _used := alpha.get_used_rect()
	propUsedRects[_key] = _used
	return _used


# 应用雨 .
func ApplyRain(intensity: float, density: float, speed: float, slant: float) -> void:
	var _material := WeatherRain.material as ShaderMaterial
	if _material != null:
		_material.set_shader_parameter("intensity", intensity)
		_material.set_shader_parameter("density", density)
		_material.set_shader_parameter("fall_speed", speed)
		_material.set_shader_parameter("slant", slant)
	WeatherRain.visible = true


# 应用迷雾 .
func ApplyFog(density: float) -> void:
	fogDensityBase = density
	fogRuntime = false
	var _material := WeatherFog.material as ShaderMaterial
	if _material != null:
		_material.set_shader_parameter("density", density * fogFade)
	WeatherFog.visible = true


# 更新wind .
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
			_snowPhase.set_shader_parameter("wind_time", windTime)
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


# 起风后雾不是一次吹散就完事（11-04 用户口径）,快速吹散 → 等一段 → 慢慢重聚 → 再等一段, → 又被吹散，这样一轮轮走到风停,或者这片雾到点消失 .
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
	var _material := WeatherFog.material as ShaderMaterial
	if _material != null:
		_material.set_shader_parameter("density", fogDensityBase * fogFade)


# 当前这一段把雾定在哪个档位（给强度静止判定用，与 _update_fog_fade 的分工一一对应）,, 吹散中与散着等重聚这两段定在空，重聚中与聚满等再吹散这两段定在满 .
func FogFadeTarget() -> float:
	return 0.0 if (fogPhase == FogPhase.BLOW or fogPhase == FogPhase.WAIT_GATHER) else 1.0


# 一段"等一等"有多久,5~10 游戏分钟里摇一个落点，再按当前昼夜长度换成现实秒 .
func RollFogWait() -> float:
	var _minutes := randf_range(FOG_CYCLE_WAIT_MIN_GAME_MINUTES, FOG_CYCLE_WAIT_MAX_GAME_MINUTES)
	var _hourSeconds := float(ClockMgr.Instance.HourSeconds())
	if _hourSeconds <= 0.0:
		return _minutes
	return _minutes * _hourSeconds / 60.0


# 云的纵向落点,整屏偏上/偏下都行，纯随机 .
func PickCloudY(originY: float, viewY: float) -> float:
	return randf_range(originY + viewY * 0.08, originY + viewY * 0.92)


# 测试面板"云",清掉场上这波,立刻重开（自然天气仍按"出视野才补"的节奏） .
func DebugRestartClouds() -> void:
	if WeatherCloud == null:
		return
	cloudSlots.fill(Vector4.ZERO)
	cloudPending.clear()
	cloudBatchActive = false
	cloudLingering = false
	cloudSpawnTimer = 0.2


# spawn云 .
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
		_x = clampf(_x, _visHalf, maxf(_mapPx.x - _visHalf, _visHalf))
		var _cy := clampf(y, _hy, maxf(_mapPx.y - _hy, _hy))
		cloudSlots[_i] = Vector4(_x, _cy, _halfLen, randf_range(0.28, 0.48))
		var _shape := randi_range(0, CLOUD_TEXTURES.size() - 1)
		cloudTexIdx[_i] = _shape
		cloudVariants[_i] = _shape
		return
