extends Node2D

## 飞鸟件（结构优化清单 10.2"搬家"：按业务拆成独立件·鸟）：
## 鸟本质是带 AI 的 NPC——行为树在 Assets/Config/ai/bird_flight_bt.json，本件只负责
## 刷在视野外、每帧喂上下文、把动作翻译成飞行。很吃资源：走对象池、同屏有硬上限、
## 批次间隔也放长。内容：刷鸟节拍与出生环带选点、鸟池注册与取还、落点/植被/敌人
## 索引、迷雾遮挡、近大远小档位，以及原 world_view.bird_* 那组"世界侧给执行器的数据"API。
## 从 world_view.gd 原样搬来，行为零改动，只改了"依赖从哪来"：
##   · 场景节点（%Objects 立绘父层、迷雾件、PoolMgr、%Rain 雨层、%MapRoot/%MapClip）
##     一律 setup/configure_map 显式传入；
##   · 鸟池 TTL（原 world_view.POOL_TTL）视图保留一份常量，setup 传参进来；
##   · 落点索引读的规格表（原 _specs）与敌人登记（原 _objects_by_cell）按 Dictionary
##     引用共享：所有权在物件流式件/视图，configure_map 灌活引用，件外原地重建
##     （build_objects_staged 里是 clear + 重灌）不影响引用有效性；
##   · 树点解耦（>256 懒树后 specs 里可能还没有树）：森林树格按 tiles + 共享树哈希现算，
##     树落脚点走 ObjectStreamLayer.tree_perch_pos，与物件件同一口径；其余落脚物仍读 specs。
##   · 英雄格（原 _hero_cell）是逐帧变化的视图状态，随 tick(delta, hero_cell) 传入。
## bird_brain 去视图化：setup 改收本件（bird_* 数据 API 的现主人），不再收整个视图。
## 不找视图、不引用 world_view 类型。
## 节拍不变：tick 仍由视图逐帧驱动；重铺地图时视图在 _build_objects_staged 壳里调
## reset()（原壳里"重摇计时 + _bird_reset()"两行的合并）。

## 预载同名逻辑类：不依赖编辑器的 global class 缓存。
@warning_ignore("shadowed_global_identifier")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
## 树格判定/树落脚点与物件流式件共用一份：大图懒树后 specs 里可能还没有树，不能各抄一份哈希。
const OBJECT_STREAM_LAYER := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")
const BIRD_FX := preload("res://Assets/Scripts/Adventure/BirdFlyFx.gd")
const BIRD_BRAIN := preload("res://Assets/Scripts/Adventure/BirdBrain.gd")
## 轨迹形状表：刷鸟时抽一种，用来把 A→B 连成曲线。
const BIRD_PATH := preload("res://Assets/Scripts/Adventure/BirdPath.gd")
## 自定义轨迹的曲线平滑与手画路线共用一份实现。
const PATH_TASK := preload("res://Assets/Scripts/Adventure/PathTask.gd")

## —— 参数常量（原 world_view 鸟段常量，原值未动）——
## 鸟池键名。
const BIRD_POOL_KEY := &"birdFly"
## 池子的地板数：面板把同屏上限调到很小（1~2 只）时，池子也至少留这么多常驻与空闲位，
## 免得来回造节点。真正的常驻数与上限按同屏上限一起放大（见 _acquire_bird）。
const BIRD_POOL_FLOOR := 2
## —— 以下是"这张图的 JSON 里没有 bird 这一段"时的兜底默认（= 11-03 之前的写死行为）——
## 面板填了就以面板为准：同屏最多几只、波与波之间等多久、一波几只、波内每只隔多久。
const DEFAULT_MAX_ACTIVE := 3
const DEFAULT_REST_RANGE := Vector2(15.0, 60.0)
const DEFAULT_WAVE_RANGE := Vector2i(1, 3)
const DEFAULT_GAP_RANGE := Vector2(0.0, 0.0)
## 追鸟行为四档的兜底：flee = 现在游戏里的行为（靠够近就绕开）。
const DEFAULT_CHASE := "flee"
## 出生环带的宽度（地图像素）：只许在"画面外、但贴着画面"这一圈里出生，
## 不是全图任意一个画面外的位置——不然鸟会生成在十几屏外，永远飞不进来。
## 出生环带的宽度：视野边界往外"两格"（单位=格，换算成像素见 _bird_edge_px）。
const BIRD_EDGE_CELLS := 2.0
## 找出生点的尝试次数。
const BIRD_SPAWN_TRIES := 90
## 落点扫描半径（格）。
const BIRD_PERCH_SCAN := 12
## 能被鸟当成"树/灌木"落脚的 prop（树是 type == tree，灌木是这几种 prop）。
const BIRD_BUSH_PROPS := ["bushClump", "bushCluster", "shrubs"]
## 能被鸟当成"石头"落脚的 prop。
const BIRD_ROCK_PROPS := ["rockery", "rockFormation", "rocksA", "bushRock"]
## 飞着的鸟层序。z_index 上限就是 4096，写更大也只是被截回 4096，所以直接给满。
const BIRD_Z := 4096
## 离视野边界多远算"看不见了"（格）：飞出边界两格即回收，和出生点对称。
const BIRD_EXIT_CELLS := 2.0
## 回收线"贴线即算到线"的容差（世界像素）：覆盖航线终点正好落在线上 + 寻路到达容差。
const BIRD_RELEASE_TOLERANCE := 24.0
## 近大远小的焦点在画面里的位置（占画面宽/高的比例）：正中偏下。
## 用户 11-03 先要"中间偏上一点"，实机看下来透视反了，改到对称的下方位置（0.75）。
const BIRD_FOCUS_X_RATIO := 0.5
const BIRD_FOCUS_Y_RATIO := 0.75
## 小水滴环的尺寸倍率：现有效果，保留；在此范围内随机，上限可达到。
const SMALL_LOOP_SIZE_MIN := 0.95
const SMALL_LOOP_SIZE_MAX := 1.05
## 大盘旋（图里那种大椭圆）尺寸范围：半宽/半高相对视野。
## 随机取，上限允许取到；贴顶时再按可用高度收，保证环顶不出画面。
const BIG_LOOP_RX_MIN := 0.26
const BIG_LOOP_RX_MAX := 0.42
const BIG_LOOP_RY_MIN := 0.18
const BIG_LOOP_RY_MAX := 0.34

## —— 场景引用与依赖（setup 传入，不找视图）——
var objectsLayer: Node2D = null
## 迷雾件（fog_minimap_layer 实例）：落点合法性与鸟身遮挡都问 is_explored。
var fogLayer = null
## PoolMgr 实例：鸟池注册与取还（原 world_view._pool() -> PoolMgr.Instance）。
var poolManager = null
## 雨层（%Rain）：雨区直接读它 shader 里每帧写进去的 area_*，不另存一份状态。
var rainLayer = null
## 格尺寸：原 world_view.TILE；数值须与视图侧保持一致。
var tile := Vector2(176.0, 88.0)
var cameraZoom := 0.50
## 鸟池 TTL：原 world_view.POOL_TTL（视图保留一份常量，物件池那份归 object_stream_layer）。
var poolTtl := 300.0
## Objects 子节点的拍平枚举（2026-11-11 分组后）：视图注入，鸟名次经它数 token，不再直翻子节点。
var orderChildrenCb: Callable = Callable()
## 视野外"两格"折算成多少世界像素：换格宽时清一次，取点/收工判定都读这份缓存。
var birdEdgeCache := -1.0
## 地图里配置的自定义进场轨迹（归一化到"当前视野矩形"的点列）。
## 和默认进场线一起参与随机；没配置就只走默认。
var tracks: Array = []

## —— 地图数据（configure_map 每次装载传入；Dictionary 按引用共享）——
var map: Dictionary = {}
var mapW := 64
var mapH := 64
var mapRoot: Node2D = null
var mapClip: Control = null
## 格 -> 原始物件数据（视图持有所有权：敌人登记从这儿读）。
var objectsByCell: Dictionary = {}
## 格 -> 立绘规格数组（活引用，原 world_view 经 _object_stream.specs() 转发的 _specs）。
var specs: Dictionary = {}

## —— 以下成员与 world_view 原名一一对应，搬来未改，数据归本件 ——
## 英雄格：逐帧变化，随 tick 传入（原 world_view._hero_cell）。
var heroCell := Vector2i.ZERO
var birdTimer := 0.0
var birdsActive := 0
var birdPoolSize := 0

## —— 面板可调参数（world_events.bird 灌进来；缺段就用上面那组兜底默认）——
## 三条区间填的都是定值，只有落点每次在区间里摇；单位现实秒。
## 一波几只。
var waveRange := DEFAULT_WAVE_RANGE
## 波内每只隔多久放下一只（0~0 = 同一帧全放，就是 11-03 之前的行为）。
var gapRange := DEFAULT_GAP_RANGE
## 波与波之间等多久。
var restRange := DEFAULT_REST_RANGE
## 同屏最多几只带 AI 的鸟；对象池的常驻数与上限跟着它放大。
var maxActive := DEFAULT_MAX_ACTIVE
## 两个闸：入夜要不要继续开新波；画面里有雨压着出生带要不要开这一波。
var nightSpawn := false
var rainSpawn := true
## 轨迹白名单：抽航线只从这份里抽，被取消的一种永远抽不到；空表 = 一种都不剩 = 不刷鸟。
## 默认十条全在（这张图的 JSON 里没配 bird 段时就是这个）。
var shapeIds: Array = ADVENTURE_MODEL_DEFINE.BIRD_SHAPE_NAMES.keys()
## 角色追鸟时鸟怎么做（flee / flee_fast / repeat / vanish）；执行器按档决定逃不逃、逃多快。
var chase := DEFAULT_CHASE
## 波内排队：这一波还剩几只没放、下一只等到什么时候、开波时摇定的总数。
var waveLeft := 0
var waveTotal := 0
var waveGap := 0.0
## 正在飞的鸟：[{ "node": bird_fly_fx, "brain": bird_brain }]；每帧 tick brain、按脚下格子刷迷雾。
var birds: Array = []
## 落点索引：格 -> [{ "cell": Vector2i, "kind": String, "pos": Vector2 }]。
var birdSpots: Dictionary = {}
## 只记树/灌木格：出生点优先挑这些地方，鸟看起来是从植被里钻出来的。
var birdGreen: Dictionary = {}
## 地图上的敌人（monster）格：ctx 里的 enemy_dist 从这儿算。
var birdMonsters: Array = []
## 上面三张表只建一次；重铺地图时清掉重来。
var birdSpotsReady := false
## 出生序号：池子会复用同一个节点，光靠实例 id 会让新鸟继承上一只的 AI 状态。
var birdSeq := 0
## 夜间判定覆盖：-1 = 跟随 ClockMgr，0 = 当白天，1 = 当夜晚。
## 只给 headless 探针注入（那里改不了时钟时分）；产品路径永远是 -1。
var forcedNight := -1
## 上一次刷鸟时角色所在的世界点与朝向（世界侧 tick/点击前写入）。
var heroGround := Vector2.ZERO
var heroFacing := -1

## 上一次 tick 是不是夜晚：只用来做边沿动作（入夜改“往外飞”、天亮恢复刷鸟节奏）。
var night := false


## 依赖显式传入（原 world_view 的 @onready 引用、常量与 _pool() 调用，改为这里收参数）：
##   objects_layer_node  = %Objects（鸟 token 父层，pool.Acquire 挂树用）
##   fog_layer_node      = fog_minimap_layer 实例（is_explored）
##   pool_manager_node   = PoolMgr.Instance
##   rain_layer_node     = %Rain（雨区 shader 参数读它；可为 null，件内判空照搬）
##   tile/camera_zoom    = TILE/CAMERA_ZOOM（格换算与画面矩形计算用）
##   pool_ttl            = POOL_TTL（视图保留的那份；物件池 TTL 在 object_stream_layer）
func Setup(objectsLayerNode: Node2D, fogLayerNode, poolManagerNode,
		rainLayerNode, tile: Vector2, cameraZoom: float, poolTtl: float,
		orderChildrenCb: Callable = Callable()) -> void:
	objectsLayer = objectsLayerNode
	fogLayer = fogLayerNode
	poolManager = poolManagerNode
	rainLayer = rainLayerNode
	self.tile = tile
	self.CameraZoom = cameraZoom
	self.poolTtl = poolTtl
	self.orderChildrenCb = orderChildrenCb
	# 两格的像素长度只由格宽决定：换图不重算，装配时清一次缓存即可。
	birdEdgeCache = -1.0


## 世界滚轮缩放：出生环带与出屏判定按新缩放换算，下一次 tick 生效。
func SetCameraZoom(zoom: float) -> void:
	cameraZoom = zoom


## 每次装载新地图时调用（对应原 world_view 装载流程 _object_stream.configure_map 之后）：
## 地图数据与两份共享登记按引用灌进来；specs 是物件流式件 _specs 的活引用。
func ConfigureMap(mapData: Dictionary, mapW: int, mapH: int,
		mapRootNode: Node2D, mapClipNode: Control,
		objectsByCell: Dictionary, specs: Dictionary) -> void:
	map = mapData
	self.MapW = mapW
	self.MapH = mapH
	mapRoot = mapRootNode
	mapClip = mapClipNode
	self.ObjectsByCell = objectsByCell
	self.specs = specs


## 每次装载新地图时紧跟 configure_map 灌一次面板参数（world_events 里的 bird 那一段）。
## 本件不回读 JSON、不找视图、也不问世界事件运行时：视图把已经读好的那一段字典递进来。
## 缺哪个键就保持本件自带的兜底默认（= 11-03 之前写死的那组行为）；
## 但 shapes 只要出现过就照它算，勾成空表是"一种都不许抽"，不许偷偷回退成十条。
func ConfigureFlight(birdCfg: Dictionary) -> void:
	waveRange = PairInt(birdCfg, ConstDefine.FIELD_BIRD_WAVE_MIN,
			ConstDefine.FIELD_BIRD_WAVE_MAX, DEFAULT_WAVE_RANGE)
	gapRange = PairFloat(birdCfg, ConstDefine.FIELD_BIRD_GAP_MIN,
			ConstDefine.FIELD_BIRD_GAP_MAX, DEFAULT_GAP_RANGE)
	restRange = PairFloat(birdCfg, ConstDefine.FIELD_BIRD_REST_MIN,
			ConstDefine.FIELD_BIRD_REST_MAX, DEFAULT_REST_RANGE)
	if birdCfg.has(ConstDefine.FIELD_BIRD_MAX_ACTIVE):
		maxActive = maxi(1, int(birdCfg[ConstDefine.FIELD_BIRD_MAX_ACTIVE]))
	else:
		maxActive = DEFAULT_MAX_ACTIVE
	nightSpawn = bool(birdCfg.get(ConstDefine.FIELD_BIRD_NIGHT_SPAWN, false))
	rainSpawn = bool(birdCfg.get(ConstDefine.FIELD_BIRD_RAIN_SPAWN, true))
	if birdCfg.has(ConstDefine.FIELD_BIRD_SHAPES):
		shapeIds = (birdCfg[ConstDefine.FIELD_BIRD_SHAPES] as Array).duplicate()
	else:
		shapeIds = ADVENTURE_MODEL_DEFINE.BIRD_SHAPE_NAMES.keys()
	chase = str(birdCfg.get(ConstDefine.FIELD_BIRD_CHASE, DEFAULT_CHASE))
	tracks = []
	for _rawTrack in AsTrackList(birdCfg.get(ConstDefine.FIELD_BIRD_TRACKS, [])):
		tracks.append(_rawTrack)
	var _speed := float(birdCfg.get(ConstDefine.FIELD_BIRD_SPEED, 0.0))
	if _speed > 0.0:
		BIRD_BRAIN.SpeedScale = _speed
	# 换了参数就重摇一次等待：正在排的这支波按新数走，不带着旧区间继续放。
	birdTimer = randf_range(restRange.x, restRange.y)
	waveLeft = 0
	waveTotal = 0
	waveGap = 0.0


## 追鸟行为四档给执行器读：flee / flee_fast / repeat / vanish。
func ChaseMode() -> String:
	return chase


## 区间读数：两个键都没出现才用兜底；只出现一个就用兜底的另一头补齐，并把小的放前面。
func PairInt(cfg: Dictionary, keyMin: String, keyMax: String,
		fallback: Vector2i) -> Vector2i:
	if not cfg.has(keyMin) and not cfg.has(keyMax):
		return fallback
	var _lo := int(cfg.get(keyMin, fallback.x))
	var _hi := int(cfg.get(keyMax, fallback.y))
	if _hi < _lo:
		var _swap := _lo
		_lo = _hi
		_hi = _swap
	return Vector2i(_lo, _hi)


func PairFloat(cfg: Dictionary, keyMin: String, keyMax: String,
		fallback: Vector2) -> Vector2:
	if not cfg.has(keyMin) and not cfg.has(keyMax):
		return fallback
	var _lo := float(cfg.get(keyMin, fallback.x))
	var _hi := float(cfg.get(keyMax, fallback.y))
	if _hi < _lo:
		var _swap := _lo
		_lo = _hi
		_hi = _swap
	return Vector2(maxf(_lo, 0.0), maxf(_hi, 0.0))


## 摘件：鸟全部还池、清空自有状态；场景节点与共享登记归视图/物件件，这里只放开引用。
## 池子注册不撤销：PoolMgr 常驻，_bird_pool_size 记下最后一次登记的池子大小，
## 换图时同屏上限变了才重新登记（保持原实现"不重复注册"的语义，只改数值时才动）。
func Teardown() -> void:
	ReleaseAllBirds()
	birdTimer = 0.0
	birdSpots.clear()
	birdGreen.clear()
	birdMonsters.clear()
	birdSpotsReady = false
	map = {}
	mapRoot = null
	mapClip = null
	objectsByCell = {}
	specs = {}


## 重铺地图：鸟全部收回，刷鸟计时重摇，波内排队清空，落点/植被/敌人索引作废。
## 对应原 world_view.BuildObjectsStaged 壳里的"重摇计时 + _bird_reset()"两行。
func Reset() -> void:
	birdTimer = randf_range(restRange.x, restRange.y)
	waveLeft = 0
	waveTotal = 0
	waveGap = 0.0
	night = false
	ReleaseAllBirds()
	birdSpots.clear()
	birdGreen.clear()
	birdMonsters.clear()
	birdSpotsReady = false


## 逐帧驱动：先让在场的鸟各走一帧，再按面板那三条区间管刷鸟节拍。
## 节拍（11-03 参数化）：到点摇"这一波几只"，然后一只一只放，每只之间隔"波内每只间隔"
## 摇出来的秒数；这一波放完（或同屏名额满了放不完）就等"波与波之间"摇出来的秒数再开。
## 夜与雨是两个闸：入夜闸只看面板那个勾，雨天闸只看雨圈有没有压到出生带。
## hero_cell 是原 world_view._hero_cell（鸟距玩家/威胁方向的计算要用）。
func Tick(delta: float, heroCell: Vector2i) -> void:
	self.HeroCell = heroCell
	var _night := IsNight()
	ApplyNight(_night)
	TickBirds(delta)
	UpdateBirdFog()
	UpdateBirdDepth()
	if _night and not nightSpawn:
		return
	TickWave(delta)


## 刷鸟节拍：波内计时是唯一节拍源，波没放完不重摇波次大小、也不另起一波。
func TickWave(delta: float) -> void:
	if mapClip == null or mapRoot == null or map.is_empty():
		return
	if waveLeft > 0:
		waveGap -= delta
		if waveGap > 0.0:
			return
		if birdsActive >= maxActive:
			# 名额满了：这一波到此为止（不把剩下的攒到下一波），等下一波重摇。
			waveLeft = 0
			return
		if WaveBlockedByRain():
			waveLeft = 0
			return
		var _lane := 0.0
		if waveTotal > 1:
			# 同一波多只鸟不许共用同一个出生点和盘旋中心：按波内序号给 ±车道，
			# 每只鸟的进场线、中心错开，玩家不会看到两只鸟叠成一个"双头"。
			_lane = float(waveLeft - 1) - float(waveTotal - 1) * 0.5
		var _spot := BirdSpawnPoint(_lane)
		if _spot.is_empty():
			waveLeft = 0
			return
		SpawnBird(_spot)
		waveLeft -= 1
		waveGap = randf_range(gapRange.x, gapRange.y)
		return
	birdTimer -= delta
	if birdTimer > 0.0:
		return
	birdTimer = randf_range(restRange.x, restRange.y)
	var _room := maxActive - birdsActive
	if _room <= 0:
		return
	BirdSpotsEnsure()
	waveTotal = mini(randi_range(waveRange.x, waveRange.y), _room)
	waveLeft = waveTotal
	waveGap = 0.0


## 雨天闸（面板取消"雨天刷鸟"时才生效）：画面里任一雨圈（外扩出生带的两格）压到
## 视野矩形，这一波就不开。雨圈数据仍从雨层 shader 现读，本件不另存一份状态。
func WaveBlockedByRain() -> bool:
	if rainSpawn:
		return false
	var _area := BirdRainArea()
	if _area.is_empty():
		return false
	var _view := BirdViewRect()
	var _center: Vector2 = _area["center"]
	# 圆心到矩形的最近点：圆（含外扩两格）碰到矩形就算压住出生带。
	var _nearest := Vector2(clampf(_center.x, _view.position.x, _view.end.x),
		clampf(_center.y, _view.position.y, _view.end.y))
	return _center.distance_to(_nearest) <= float(_area["radius"]) + BirdEdgePx()


## 入夜/天亮的边沿处理（只在边沿那一刻动手，不每帧重发）：
## 面板勾了"夜晚刷鸟"就什么都不做（夜里照旧开波、鸟也不收工）；
## 没勾才清计时 + 给每只鸟发一次收工请求——在画面里就重摇航线继续飞，
## 出画面才回池（用户 11-03 选 B：画面内永远不许突然消失）；天亮重摇一段完整间隔，
## 不在天亮那一刻立刻补刷一波。
func ApplyNight(night: bool) -> void:
	if night:
		if nightSpawn:
			return
		birdTimer = 0.0
		waveLeft = 0
		if self.night:
			return
		self.night = true
		for _raw in birds:
			var _rec: Dictionary = _raw
			var _brain = _rec.get("brain")
			# 测试面板刷出来的鸟豁免夜间规则（用户 11-02 明确定的要求）。
			if _brain != null and not bool(_brain.IsTestBird()):
				_brain.RequestRelease()
		return
	if self.night:
		self.night = false
		birdTimer = randf_range(restRange.x, restRange.y)


## 现在该不该让鸟收工：只认“时钟在走 + 时钟说不是白天”。
## 时钟模块没装载（营地/未装配）时按白天处理，保留原行为。
func IsNight() -> bool:
	if forcedNight >= 0:
		return forcedNight == 1
	return IsNightState(ClockMgr.IsLive(), bool(ClockMgr.Instance.IsDay()))


## 夜间判定的纯函数：探针直接断言这一条，不依赖 headless 里改系统时间。
static func IsNightState(clockLive: bool, isDayNow: bool) -> bool:
	return clockLive and not isDayNow


## 测试注入：value < 0 跟随时钟，0 当白天，1 当夜晚。产品代码不调用。
func SetNightOverride(value: int) -> void:
	forcedNight = value


## 每只鸟问一次 AI、走一帧；它自己说要收工就还回对象池。
func TickBirds(delta: float) -> void:
	if birds.is_empty():
		return
	var _alive: Array = []
	for _raw in birds:
		var _rec: Dictionary = _raw
		var _node = _rec.get("node")
		if _node == null or not is_instance_valid(_node) or not _node.is_inside_tree():
			birdsActive = maxi(birdsActive - 1, 0)
			continue
		var _brain = _rec.get("brain")
		if _brain != null:
			_brain.tick(delta)
			if bool(_brain.WantsRelease()):
				ReleaseBird(_rec)
				continue
		_alive.append(_rec)
	birds = _alive


## 鸟不穿迷雾：按它脚下那一格，没探索过就把整只淡掉藏起来。
## 注意用脚点而不是 position：停歇时鸟身抬高了 24 像素，用 position 会判到上一格。
func UpdateBirdFog() -> void:
	if birds.is_empty():
		return
	for _raw in birds:
		var _rec: Dictionary = _raw
		var _node = _rec.get("node")
		if _node == null or not is_instance_valid(_node):
			continue
		# 测试面板刷的鸟不受迷雾遮挡：否则它整趟都飞在没探过的格子上，
		# 画面里 6.4 秒只有 0.8 秒真的画出来，看着就是"点了没出鸟"（11-02 用户报）。
		var _brain = _rec.get("brain")
		if _brain != null and bool(_brain.IsTestBird()):
			_node.set("FogOn", true)
			continue
		var _ground: Vector2 = _node.GroundPoint()
		var _cell := WORLD_LOGIC.CellAt(_ground, mapW, mapH, tile)
		_node.set("FogOn", _cell.x >= 0 and fogLayer.IsExplored(_cell))


## 近大远小：把每只鸟脚点离焦点多远（0=焦点最大、1=屏幕边或已出画面最小）写给表现层。
## 焦点在正中偏下（BIRD_FOCUS_Y_RATIO）。四个方向各按"焦点到那一侧屏幕边的距离"归一，
## 所以上下左右四条边都正好落在最小档，不会因为焦点偏心就让某一侧提前缩到底。
## 画面矩形每帧只取一次。
func UpdateBirdDepth() -> void:
	if birds.is_empty():
		return
	var _view := BirdViewRect()
	if _view.size.x <= 0.0 or _view.size.y <= 0.0:
		return
	var _focus := _view.position + _view.size * Vector2(BIRD_FOCUS_X_RATIO, BIRD_FOCUS_Y_RATIO)
	var _halfX := _view.size.x * 0.5
	var _up := maxf(_focus.y - _view.position.y, 1.0)
	var _down := maxf(_view.end.y - _focus.y, 1.0)
	for _raw in birds:
		var _rec: Dictionary = _raw
		var _node = _rec.get("node")
		if _node == null or not is_instance_valid(_node):
			continue
		var _ground: Vector2 = _node.GroundPoint()
		var _dx := (_ground.x - _focus.x) / _halfX
		var _dy := (_ground.y - _focus.y) / (_up if _ground.y < _focus.y else _down)
		_node.set("DepthT", clampf(Vector2(_dx, _dy).length(), 0.0, 1.0))


## 让一只鸟在 spot["pos"] 出现（已经验过在画面外），并给它配上自己的执行器。
## test = true 是测试面板刷的鸟：豁免夜间规则。
func SpawnBird(spot: Dictionary, test: bool = false) -> void:
	var _bird = AcquireBird()
	if _bird == null:
		return
	var _pos: Vector2 = spot["pos"]
	_bird.position = _pos
	_bird.StartAt(_pos, float(spot.get("dir", 1.0)))
	birdSeq += 1
	var _brain = BIRD_BRAIN.new()
	# 去视图化：执行器的世界数据源是本件（bird_* API 在这），不再收整个视图。
	_brain.setup(self, _bird, birdSeq)
	_brain.SetTestBird(test)
	var _plan: Dictionary = spot.get("plan", {})
	if _plan.is_empty():
		_plan = BirdFlightPlan()
	if not _plan.is_empty():
		var _route: PackedVector2Array = _plan.get("route", PackedVector2Array())
		if _route.size() >= 2:
			# A 用鸟真正站住的那个格心：路线起点和画面上的位置严格重合。
			_route[0] = _pos
			_brain.SetRoute(_route)
		else:
			# 没有环线（图边取点失败等）才退回旧的三段式。
			var _maxBow := BirdViewRect().size.y * 0.22
			_brain.SetSegment(_pos, _plan["mid"], int(_plan["kind"]), _maxBow, _plan["b"])
	birds.append({"node": _bird, "brain": _brain})
	birdsActive += 1


## 测试面板：立刻飞进一只鸟。测试鸟豁免夜晚规则，什么时候点都能看。
## 场上已经满 3 只时先收掉最老的一只再刷——测试按钮的意义就是"点了要看得见"，
## 不能因为上限满了一直不出（11-02 用户报"点好几次也看不到一次"）。
## 返回空串表示成功，否则返回写进事件栏的失败原因。
func DebugSpawnBird() -> String:
	# 面板把十条轨迹全取消时，测试按钮也不许放鸟：自然刷鸟那条已经因为抽不出
	# 航线而不刷，兜底点要是还能刷出一只没航线的鸟，两处口径就不一致了。
	if BirdShapePool().is_empty():
		return "面板上十条飞行轨迹全取消了，没有能飞的航线"
	if birdsActive >= maxActive and not birds.is_empty():
		# 先从登记表摘掉再还池：_tick_birds 遇到空节点也会再减一次计数，不摘会减两次。
		var _oldest: Dictionary = birds[0]
		birds.remove_at(0)
		ReleaseBird(_oldest)
	BirdSpotsEnsure()
	var _spot := BirdSpawnPoint()
	if _spot.is_empty():
		_spot = DebugFallbackSpot()
	if _spot.is_empty():
		return "找不到能站鸟的格子"
	SpawnBird(_spot, true)
	return ""


## 自然出生点找不着时的兜底：视野中心附近随手挑一格能站的。
func DebugFallbackSpot() -> Dictionary:
	if mapClip == null or mapRoot == null or map.is_empty():
		return {}
	var _view := mapClip.size / cameraZoom
	var _center := Vector2(-mapRoot.position.x, -mapRoot.position.y) / cameraZoom \
		+ _view * 0.5
	for _attempt in 12:
		var _px := _center + Vector2(randf_range(-240.0, 240.0), randf_range(-160.0, 160.0))
		var _cell := WORLD_LOGIC.CellAt(_px, mapW, mapH, tile)
		if _cell.x < 0 or not BirdGroundOk(_cell):
			continue
		var _pos := WORLD_LOGIC.CellCenter(_cell, mapH, tile)
		return {
			"cell": _cell, "pos": _pos,
			"dir": 1.0 if _center.x >= _pos.x else -1.0,
		}
	return {}


## 从对象池取一只鸟。池里的鸟平时挂在 Kernel 下、process 关掉，不占算力。
## 常驻数与上限跟着面板的"同屏最多几只"放大（同屏 3 → 常驻 3、上限 6；同屏 8 → 常驻 8、
## 上限 16），但各留一个地板数：调到 1~2 只时也别把池子削成一只。
## register_factory 重登记只改这几份数值、预热只在第一次跑，所以放大后多出来的名额
## 是按需现造，不会一次性多造一堆压内存。
func AcquireBird():
	var _pool = Pool()
	if _pool != null:
		var _resident := maxi(BIRD_POOL_FLOOR, maxActive)
		var _limit := maxi(BIRD_POOL_FLOOR * 2, _resident * 2)
		if birdPoolSize != _limit:
			birdPoolSize = _limit
			_pool.RegisterFactory(BIRD_POOL_KEY, MakeBirdNode, _resident,
					_resident, poolTtl, _limit)
		var _node := _pool.Acquire(BIRD_POOL_KEY, objectsLayer) as Node2D
		if _node != null:
			_node.z_index = BIRD_Z
			return _node
	var _fallback := MakeBirdNode() as Node2D
	if _fallback == null:
		return null
	objectsLayer.add_child(_fallback)
	return _fallback


func MakeBirdNode() -> Node:
	var _node := BIRD_FX.new()
	_node.name = "BirdFly"
	# 鸟在天上：压在所有立绘之上，不被树挡住。降落之后要能被挡，那时再降 z。
	_node.z_index = BIRD_Z
	# 飞多久不再由自己定时长决定：走完由 bird_brain 报告，所以没有 finished 信号。
	return _node


## 还回对象池。层序先复位，免得下次取出来还顶着"地面档位"。
func ReleaseBird(rec: Dictionary) -> void:
	birdsActive = maxi(birdsActive - 1, 0)
	var _node = rec.get("node")
	rec["node"] = null
	if _node == null or not is_instance_valid(_node):
		return
	_node.set("z_index", BIRD_Z)
	var _pool = Pool()
	if _pool != null:
		_pool.Release(BIRD_POOL_KEY, _node)
	else:
		_node.queue_free()


func ReleaseAllBirds() -> void:
	for _raw in birds:
		ReleaseBird(_raw)
	birds.clear()
	birdsActive = 0


func Pool():
	return poolManager


# ------------------------------------------------------------------ 鸟：世界侧给执行器的数据

## 世界像素 -> 格子（出界给 (-1,-1)）。执行器不直接碰 TILE / 地图尺寸。
func BirdCell(pos: Vector2) -> Vector2i:
	return WORLD_LOGIC.CellAt(pos, mapW, mapH, tile)


## 飞着的鸟用哪一层 z。
func BirdFlyZ() -> int:
	return BIRD_Z


## 玩家到鸟（格）。玩家格未知时给 999，行为树就不会误判"很近"。
func BirdActorDist(ground: Vector2) -> float:
	var _cell := WORLD_LOGIC.CellAt(ground, mapW, mapH, tile)
	if _cell.x < 0 or not WORLD_LOGIC.InBounds(heroCell, mapW, mapH):
		return 999.0
	return Vector2(_cell - heroCell).length()


## 最近的敌人（地图上的守卫）到鸟（格）。
func BirdEnemyDist(ground: Vector2) -> float:
	var _cell := WORLD_LOGIC.CellAt(ground, mapW, mapH, tile)
	if _cell.x < 0:
		return 999.0
	var _best := 999.0
	for _raw in birdMonsters:
		var _enemy: Vector2i = _raw
		_best = minf(_best, Vector2(_cell - _enemy).length())
	return _best


## 脚下这一点在不在雨区里。雨区没有生效时永远 false。
func BirdInRain(ground: Vector2) -> bool:
	var _area := BirdRainArea()
	if _area.is_empty():
		return false
	var _center: Vector2 = _area["center"]
	return ground.distance_to(_center) <= float(_area["radius"])


## 背对雨区圆心的方向（雨停了 / 正好在圆心就给 0）。
func BirdRainAway(ground: Vector2) -> Vector2:
	var _area := BirdRainArea()
	if _area.is_empty():
		return Vector2.ZERO
	var _center: Vector2 = _area["center"]
	var _away := ground - _center
	if _away.length() < 0.01:
		return Vector2.ZERO
	return _away.normalized()


## 背对最近的敌人（地图守卫）的方向；场上没有敌人就给 0。
## 不看玩家：鸟刷出之后不受玩家影响（用户 11-02）。
func BirdThreatAway(ground: Vector2) -> Vector2:
	var _best := INF
	var _threat := Vector2.ZERO
	for _raw in birdMonsters:
		var _enemy: Vector2i = _raw
		var _enemyPx := WORLD_LOGIC.CellCenter(_enemy, mapH, tile)
		var _dist := ground.distance_to(_enemyPx)
		if _dist < _best:
			_best = _dist
			_threat = _enemyPx
	if _best == INF:
		return Vector2.ZERO
	var _away := ground - _threat
	if _away.length() < 0.01:
		return Vector2.ZERO
	return _away.normalized()


## 沿 dir 走 cells 格的落点，夹回地图内（别把鸟指挥出图）。
func BirdAwayTarget(ground: Vector2, dir: Vector2, cells: float) -> Vector2:
	var _cell := WORLD_LOGIC.CellAt(ground, mapW, mapH, tile)
	if _cell.x < 0:
		_cell = heroCell
	var _target := _cell + Vector2i(roundi(dir.x * cells), roundi(dir.y * cells))
	_target.x = clampi(_target.x, 1, maxi(mapW - 2, 1))
	_target.y = clampi(_target.y, 1, maxi(mapH - 2, 1))
	return WORLD_LOGIC.CellCenter(_target, mapH, tile)


## 地图在世界坐标里的包围盒：鸟的轨迹不许飞出这张图（贴边时执行器会平滑掉头）。
func BirdMapBounds() -> Rect2:
	if map.is_empty() or mapW <= 0 or mapH <= 0:
		return Rect2()
	var _corners: Array = [
		WORLD_LOGIC.CellCenter(Vector2i(0, 0), mapH, tile),
		WORLD_LOGIC.CellCenter(Vector2i(mapW - 1, 0), mapH, tile),
		WORLD_LOGIC.CellCenter(Vector2i(0, mapH - 1), mapH, tile),
		WORLD_LOGIC.CellCenter(Vector2i(mapW - 1, mapH - 1), mapH, tile),
	]
	var _lo: Vector2 = _corners[0]
	var _hi: Vector2 = _corners[0]
	for _raw in _corners:
		var _pt: Vector2 = _raw
		_lo = Vector2(minf(_lo.x, _pt.x), minf(_lo.y, _pt.y))
		_hi = Vector2(maxf(_hi.x, _pt.x), maxf(_hi.y, _pt.y))
	return Rect2(_lo, _hi - _lo)


## 这只有没有落在当前画面里。（刷鸟按"世界事件"那一套：画面里不算消失，
## 出了画面要撑满一段时间才收，所以判定必须用画面本身，不是"几屏之外"。）
func BirdInView(ground: Vector2) -> bool:
	if mapClip == null or mapRoot == null:
		return false
	var _view := mapClip.size / cameraZoom
	var _origin := -mapRoot.position / cameraZoom
	return Rect2(_origin, _view).has_point(ground)


## 当前画面在世界坐标里的矩形；还没装配好视野时给空矩形。
func BirdViewRect() -> Rect2:
	if mapClip == null or mapRoot == null:
		return Rect2()
	return Rect2(-mapRoot.position / cameraZoom, mapClip.size / cameraZoom)


## 当前视野的中心（世界坐标）：手画路线的格子原点是这里。
func BirdViewCenter() -> Vector2:
	return BirdViewRect().get_center()


## 是否已经离开画面、并到达"视野外两格"这条回收线。
## 收工请求唯一的视野判据：还在画面里的永远 false，鸟就绝不会在玩家眼皮底下消失。
## 贴线即算到线：航线终点 B 正落在这条线上（都取 pad），寻路又允许差一点
## （bird_brain.PATH_ARRIVE = 16 像素），所以判据必须把线上这一小段算作"到了"。
## 少了这段容差，鸟到 B 会被判成"还在画面里"，于是每趟都续飞、永远不回池
## （11-03 实测：镜头不动也 7 趟 0 回收）。24 像素换进来仍离可见矩形 173 像素。
func BirdOutOfView(ground: Vector2) -> bool:
	var _view := BirdViewRect()
	if _view.size.x <= 0.0 or _view.size.y <= 0.0:
		return false
	return not _view.grow(BirdEdgePx() - BIRD_RELEASE_TOLERANCE).has_point(ground)


## 从近到远一圈圈找落点，返回 {"cell","kind","pos"}；附近没有就 {}。
## 只落"图内 + 探过雾 + 不是水/熔岩"的格子：落进黑雾或海里都是 bug。
func BirdLandingNear(ground: Vector2, kinds: Array, maxDist: int) -> Dictionary:
	var _cell := WORLD_LOGIC.CellAt(ground, mapW, mapH, tile)
	if _cell.x < 0:
		return {}
	var _allow: Array = kinds
	if _allow.is_empty():
		_allow = ["tree", "rock", "mountain", "ground"]
	var _radius := clampi(maxDist, 1, BIRD_PERCH_SCAN)
	for _ring in range(_radius + 1):
		var _found: Array = []
		for _dy in range(-_ring, _ring + 1):
			for _dx in range(-_ring, _ring + 1):
				if _ring > 0 and maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _probe := _cell + Vector2i(_dx, _dy)
				# 先查雾（字典）：没探索过的格连地形都不用问，扫描快一半。
				if not fogLayer.IsExplored(_probe) or not BirdGroundOk(_probe):
					continue
				for _raw in birdSpots.get(_probe, []):
					var _spot: Dictionary = _raw
					if _allow.has(str(_spot["kind"])):
						_found.append(_spot)
				# 懒树：森林树格 spec 还没建时按 tiles + 树哈希现算树点，保持"能落到树上"的旧语义。
				var _treeSpot := BirdTreeSpot(_probe)
				if _allow.has("tree") and not _treeSpot.is_empty():
					_found.append(_treeSpot)
				if _allow.has("ground") and _treeSpot.is_empty() and not specs.has(_probe):
					_found.append({"cell": _probe, "kind": "ground",
						"pos": WORLD_LOGIC.CellCenter(_probe, mapH, tile)})
		if not _found.is_empty():
			return _found[randi_range(0, _found.size() - 1)]
	return {}


## 最近的落点有多远（格，切比雪夫圈距）；0 = 附近没有。
## 0 在 AI 约定里专门表示"没有落点"，所以真找到了也给一点正值。
func BirdPerchDist(ground: Vector2, radius: int) -> float:
	var _cell := WORLD_LOGIC.CellAt(ground, mapW, mapH, tile)
	if _cell.x < 0:
		return 0.0
	var _limit := clampi(radius, 1, BIRD_PERCH_SCAN)
	for _ring in range(_limit + 1):
		for _dy in range(-_ring, _ring + 1):
			for _dx in range(-_ring, _ring + 1):
				if _ring > 0 and maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _probe := _cell + Vector2i(_dx, _dy)
				if not fogLayer.IsExplored(_probe) or not BirdGroundOk(_probe):
					continue
				var _spots: Array = birdSpots.get(_probe, [])
				# 懒树格 spec 可能还没建：有树也算有落点（旧口径 specs 里必然有这棵树的规格）。
				if _spots.is_empty() and specs.has(_probe) and not BirdTreeAt(_probe):
					continue
				return maxf(0.2, Vector2(_dx, _dy).length())
	return 0.0


## 停歇的鸟要能被前面的树挡住：按 prop 那套层序算一个等价档位。
## 视图的 _resort_sprites() 是“下沿 Y 升序、z = i + 2”，这里数一比它更靠上的立绘和鱼跳有多少张，就是同一个名次。
func BirdZForY(feetY: float) -> int:
	var _rank := 2
	# 2026-11-11 分组后：token 表走视图注入的拍平 Callable，直接翻 Objects 只会见到类型组容器。
	var _kids: Array = orderChildrenCb.call() if orderChildrenCb.is_valid() \
		else (objectsLayer.get_children() if objectsLayer != null else [])
	for _child in _kids:
		if _child is Control:
			var _token := _child as Control
			if _token.position.y + _token.size.y < feetY - 0.5:
				_rank += 1
		elif _child is Node2D and _child.has_meta("FISHFX"):
			var _fx := _child as Node2D
			if _fx.position.y < feetY - 0.5:
				_rank += 1
	return mini(_rank, BIRD_Z - 1)


## 落点是否合法：在图上、不是水/熔岩（虚空就是出界，已经挡掉了）。
func BirdGroundOk(cell: Vector2i) -> bool:
	if map.is_empty() or not WORLD_LOGIC.InBounds(cell, mapW, mapH):
		return false
	var _terrain := WORLD_LOGIC.TerrainAt(map, cell)
	return _terrain != ADVENTURE_MODEL_DEFINE.WATER and _terrain != ADVENTURE_MODEL_DEFINE.LAVA


## 落点索引只建一次：_specs 是"格 -> 立绘规格"，重铺地图会清空它（见 reset）。
func BirdSpotsEnsure() -> void:
	if birdSpotsReady:
		return
	birdSpotsReady = true
	birdSpots.clear()
	birdGreen.clear()
	birdMonsters.clear()
	for _rawCell in specs.keys():
		var _cell: Vector2i = _rawCell
		var _spots: Array = []
		for _raw in specs[_cell]:
			var _spec: Dictionary = _raw
			var _kind := BirdSpecKind(_spec)
			if _kind.is_empty():
				continue
			var _size: Vector2 = _spec.get("size", Vector2.ZERO)
			# 落点就是立绘自己的落脚点：和物件件 _acquire_cell 写 token.position 用的是同一个公式
			# （WorldLogic.ObjectPos 已经算进 type 带来的抬升），底边中心 = 鸟的脚，不是格子中心。
			var _pos: Vector2 = WORLD_LOGIC.ObjectPos(_cell, _size, str(_spec.get("type", "")),
				mapH, tile) + Vector2(_size.x * 0.5, _size.y)
			_spots.append({"cell": _cell, "kind": _kind, "pos": _pos})
			if _kind == "tree":
				birdGreen[_cell] = true
		if not _spots.is_empty():
			birdSpots[_cell] = _spots
	RefreshMonsters()


## 地图上的怪格变了（仓库增删）时重算一次；只在信号里调用，不逐帧轮询。
func RefreshMonsters() -> void:
	birdMonsters.clear()
	for _rawObj in objectsByCell.values():
		var _obj: Dictionary = _rawObj
		if str(_obj.get("type", "")) == "monster":
			birdMonsters.append(Vector2i(int(_obj.get("x", 0)), int(_obj.get("y", 0))))


## 增量维护威胁格表（2026-11-15）：怪每走一格只挪一个格，不再重扫整张物件表。
## 初始列表仍由 refresh_monsters 在全量装载时建一次。
func OnMonsterAdded(cell: Vector2i) -> void:
	if not birdMonsters.has(cell):
		birdMonsters.append(cell)


func OnMonsterRemoved(cell: Vector2i) -> void:
	birdMonsters.erase(cell)


func OnMonsterMoved(oldCell: Vector2i, newCell: Vector2i) -> void:
	if oldCell != newCell:
		birdMonsters.erase(oldCell)
	if not birdMonsters.has(newCell):
		birdMonsters.append(newCell)


## 立绘规格 -> 四种落点类型之一；不是能落脚的东西就返回空。
func BirdSpecKind(spec: Dictionary) -> String:
	var _type := str(spec.get("type", ""))
	if _type == "tree":
		return "tree"
	if _type == "mountain":
		return "mountain"
	if _type == "rock":
		return "rock"
	if _type != "prop":
		return ""
	# prop 的变体名就在贴图文件名上（art/world/props/<变体>.png），不用再查表。
	var _variant := str(spec.get("path", "")).get_file().get_basename()
	if _variant.begins_with("tree_") or BIRD_BUSH_PROPS.has(_variant):
		return "tree"
	if BIRD_ROCK_PROPS.has(_variant):
		return "rock"
	return ""


## 这格算不算树：已从 specs 建过树点（含树/灌木 prop）的格，或懒树还没建 spec 的森林树格。
func BirdTreeAt(cell: Vector2i) -> bool:
	return birdGreen.has(cell) or OBJECT_STREAM_LAYER.ForestTreeHash(map, cell) >= 0


## 懒树的树点：按 tiles + 共享树哈希现算（不依赖 specs 已建）；这格已有 specs 树点或不是树格返回 {}。
func BirdTreeSpot(cell: Vector2i) -> Dictionary:
	if birdGreen.has(cell):
		return {}
	if OBJECT_STREAM_LAYER.ForestTreeHash(map, cell) < 0:
		return {}
	return {
		"cell": cell,
		"kind": "tree",
		# 位置与物件件 acquire_cell 的树 token 底边中心同口径（树抬升和立绘尺寸无关）。
		"pos": OBJECT_STREAM_LAYER.TreePerchPos(cell, mapH, tile),
	}


## 雨区：直接读雨层 shader 里每帧写进去的 area_*（世界锚定的圆），不另存一份状态。
func BirdRainArea() -> Dictionary:
	if rainLayer == null or not rainLayer.visible or mapRoot == null:
		return {}
	var _material := rainLayer._material as ShaderMaterial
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


## 出生点：视野边界（画面矩形）外、两格以内的环带里，优先植被格。
## 返回 {"cell","pos","dir","plan"}；plan 是关于 A/B 与轨迹形状的完整计划，
## 调用方直接用它 SetSegment，不再重新摇一次（重摇会让位置与轨迹不是同一份）。
##
## 规则（11-02 用户口径）：只认"当前视野边界"，边界之外两格刷新。
## UI 不参与任何计算——鸟看得见看不见是轨迹的事，不是按钮列/小地图的事。
@warning_ignore("shadowed_variable_base_class")
func BirdSpawnPoint(lane: float = 0.0) -> Dictionary:
	if mapClip == null or mapRoot == null or map.is_empty():
		return {}
	# 自定义轨迹：和默认进场线一起参与随机（没配就只走默认）。
	# 每条轨迹自己带起点和点列；点列归一化到"当前视野矩形"，镜头怎么动都贴着画面同一位置。
	if not tracks.is_empty():
		var _pick := randi() % (tracks.size() + 1)
		if _pick < tracks.size():
			var _custom := CustomTrackSpot(tracks[_pick], lane)
			if not _custom.is_empty():
				return _custom
	var _plan := BirdFlightPlan(lane)
	if _plan.is_empty():
		return {}
	# 出生点就是 A（进视野的那一端）：鸟从 A 出生、沿曲线飞到屏幕中心。
	# 鸟是在飞，不是落地：出生格允许是水面/熔岩/稀疏地形，只要是图内。
	var _a: Vector2 = _plan["a"]
	var _cell := WORLD_LOGIC.CellAt(_a, mapW, mapH, tile)
	if _cell.x < 0:
		return {}
	var _pos := WORLD_LOGIC.CellCenter(_cell, mapH, tile)
	var _view := BirdViewRect()
	if _view.has_point(_pos) or not _view.grow(BirdEdgePx() * 1.5).has_point(_pos):
		return {}
	return {
		"cell": _cell,
		"pos": _pos,
		"dir": float(_plan["dir"]),
		"plan": _plan,
	}


## 一条自定义轨迹 → 出生点 + 进场路线（世界坐标）。
## 轨迹点存的是"相对当前视野矩形的比例"：0=左/上边，1=右/下边，允许超出（画面外起飞）。
## 曲线模式用 path_task 的平滑按曲率插值；任一点落到地图外就作废，退回默认进场线。
func CustomTrackSpot(track: Dictionary, lane: float) -> Dictionary:
	var _view := BirdViewRect()
	if _view.size.x <= 0.0 or _view.size.y <= 0.0:
		return {}
	var _points := TrackWorldPoints(track, _view)
	if _points.size() < 2:
		return {}
	var _bounds := BirdMapBounds()
	if _bounds.size.x > 0.0 and _bounds.size.y > 0.0 and not _bounds.grow(1.0).has_point(_points[0]):
		return {}
	var _laneShift := lane * tile.y * 2.0
	if absf(_laneShift) > 0.0:
		var _shifted := PackedVector2Array()
		for _point in _points:
			_shifted.append(_point + Vector2(0.0, _laneShift))
		_points = _shifted
	var _dir := 1.0 if _points[1].x >= _points[0].x else -1.0
	return {
		"cell": WORLD_LOGIC.CellAt(_points[0], mapW, mapH, tile),
		"pos": _points[0],
		"dir": _dir,
		"plan": {"route": _points},
	}


## 轨迹点列 → 世界坐标；curve 模式按曲率平滑。点数不足 2 返回空。
func TrackWorldPoints(track: Dictionary, view: Rect2) -> PackedVector2Array:
	var _rawPoints: Variant = track.get("points", [])
	if not (_rawPoints is Array):
		return PackedVector2Array()
	var _points := PackedVector2Array()
	for _raw in _rawPoints:
		if not (_raw is Array) or (_raw as Array).size() < 2:
			continue
		var _pair: Array = _raw
		_points.append(Vector2(
			view.position.x + float(_pair[0]) * view.size.x,
			view.position.y + float(_pair[1]) * view.size.y))
	if _points.size() < 2:
		return PackedVector2Array()
	if str(track.get("mode", "polyline")) == "curve":
		var _curve := clampf(float(track.get("curve", 0.5)), 0.0, 1.0)
		var _smoothed: PackedVector2Array = PATH_TASK.SmoothPath(_points, _curve)
		if _smoothed.size() >= 2:
			return _smoothed
	return _points


## 配置里的轨迹表清洗：只要点列至少两个点的条目，其余原样带过来。
func AsTrackList(value: Variant) -> Array:
	var _out: Array = []
	if not (value is Array):
		return _out
	for _raw in value:
		if not (_raw is Dictionary):
			continue
		var _points: Variant = (_raw as Dictionary).get("points", [])
		if _points is Array and (_points as Array).size() >= 2:
			_out.append(_raw)
	return _out


## 出生时由世界侧给的"角色脚下点 + 朝向"：决定进场高度与从哪一侧进来。
## 只影响刷鸟取点，不影响已出生的鸟（11-02 用户口径）。
func SetHeroAnchor(ground: Vector2, facing: int) -> void:
	heroGround = ground
	heroFacing = facing


## Editor 可调：全局航速倍率。11-03 起这份数跟着 world_events.bird.speed 进来
## （configure_flight 里已经设好），这个方法留给探针与调试面板直接改。
func SetSpeedScale(value: float) -> void:
	BIRD_BRAIN.SpeedScale = value


## 进度：A、B、P2、P4、环参数和整条路线都在**触发那一刻**取一次，之后镜头再动也不重算。
## 返回 {"a","mid","b","p2","p4","turns","loop_rx","loop_ry","kind","dir","route"}。
##
## 口径（11-03 用户修正）：
##   · A 在一侧视野外两格、B 在另一侧视野外两格；
##   · 把 A→B 分 5 段，P2=2/5、P4=4/5；鸟飞 A→P2→（P2..P4 之间绕 1~3 圈）→P4→B；
##   · 环落在 A→B 线上方，大小随机但只在 ±10% 内浮动；环的两端切线沿 A→B，进场/出场顺接；
##   · 从哪一侧进来由**角色朝向**决定（朝左就从左边进，朝右就从右边进），上下不看；
##   · 同一批多只鸟用 lane 错开，避免同点同轨迹叠成"双头"。
func BirdFlightPlan(lane: float = 0.0) -> Dictionary:
	var _view := BirdViewRect()
	if _view.size.x <= 0.0 or _view.size.y <= 0.0:
		return {}
	var _pad := BirdEdgePx()
	var _center := _view.get_center()
	var _laneShift := lane * tile.y * 2.0
	var _aimY := clampf(heroGround.y + _laneShift, _view.position.y + _pad, _view.end.y - _pad)
	if heroGround == Vector2.ZERO:
		_aimY = clampf(_center.y + _laneShift, _view.position.y + _pad, _view.end.y - _pad)
	var _midY := clampf(_center.y + _laneShift, _view.position.y + _pad, _view.end.y - _pad)
	var _leftEdge := Vector2(_view.position.x - _pad, _aimY)
	var _rightEdge := Vector2(_view.end.x + _pad, _aimY)
	# A/B 必须在图内：出图的那一头夹回图的包围盒（否则整段会被地图边界裁掉）。
	var _bounds := BirdMapBounds()
	if _bounds.size.x > 0.0 and _bounds.size.y > 0.0:
		var _inset := _bounds.grow(-_pad * 0.5)
		_leftEdge.x = maxf(_leftEdge.x, _inset.position.x)
		_rightEdge.x = minf(_rightEdge.x, _inset.end.x)
		_aimY = clampf(_aimY, _inset.position.y, _inset.end.y)
		_midY = clampf(_midY, _inset.position.y, _inset.end.y)
		_leftEdge.y = _aimY
		_rightEdge.y = _aimY
		_center.x = clampf(_center.x, _inset.position.x, _inset.end.x)
	var _mid := Vector2(_center.x, _midY)
	# 先按角色朝向选一侧；地图贴边导致这一侧的 A 被夹进画面/出图时，换另一侧再试。
	# 不能直接回退到"屏内兜底点"——那会让玩家看到鸟凭空出现在画面中央。
	var _fromLeft := heroFacing <= 0
	for _wantLeft in [_fromLeft, not _fromLeft]:
		var _a := _leftEdge if bool(_wantLeft) else _rightEdge
		var _b := _rightEdge if bool(_wantLeft) else _leftEdge
		var _cell := WORLD_LOGIC.CellAt(_a, mapW, mapH, tile)
		if _cell.x < 0 or _view.has_point(_a) or not _view.grow(_pad * 1.5).has_point(_a):
			continue
		var _built := BirdBuildRoute(_a, _b, _view, _pad)
		if not _built.is_empty():
			_built["mid"] = _mid
			_built["dir"] = 1.0 if bool(_wantLeft) else -1.0
			return _built
	return {}


## A→B 这一趟的航线抽奖：只从面板勾剩的那些轨迹里抽——十条 = 7 种滑行
## （直飞/长弧/短弧/S形/双弯/大弯掠过/短跳）+ 小水滴环 + 大椭圆环 + 收小盘旋。
## 出生航线和续飞航线共用这一份，续飞只是把 A 换成"鸟当前站的点"，形状口径一样。
## 返回 {"a","b","p2","p4","turns","loop_rx","loop_ry","kind","loop_type","route","style_id"}；
## 弦长不到一个格宽（画面被夹得没地方铺线）、或十条全被取消时返回 {}。
func BirdBuildRoute(a: Vector2, b: Vector2, view: Rect2, pad: float) -> Dictionary:
	if (b - a).length() < tile.x:
		return {}
	var _id := BirdShapeRoll()
	if _id.is_empty():
		return {}
	# 把 A→B 分 5 段：P2=2/5、P4=4/5，环落在 P2..P4 之间，两端切线沿 A→B 顺接。
	var _p2 := a + (b - a) * 0.4
	var _p4 := a + (b - a) * 0.8
	var _chord := (_p4 - _p2).length()
	var _kind: int
	var _route: PackedVector2Array
	var _turns := 0
	var _rx := 0.0
	var _ry := 0.0
	var _loopType := ""
	if BIRD_PATH.SHAPE_IDS.has(_id):
		# 七种滑行：A→B 整段一条曲线，中间不停。
		_kind = int(BIRD_PATH.SHAPE_IDS[_id])
		var _built: Dictionary = BIRD_PATH.BuildBetween(_kind, a, b, view.size.y * 0.22)
		_route = _built["points"]
	elif _id == BIRD_PATH.LOOP_BIG_ID:
		# 大盘旋：图里那种撑满视野的大椭圆。
		_kind = BIRD_PATH.KIND_ORBIT
		_loopType = "big"
		_turns = randi_range(1, 3)
		var _half := _chord * 0.5
		var _centerX := (_p2.x + _p4.x) * 0.5
		var _sideRoom := minf(_centerX - (view.position.x + pad),
			(view.end.x - pad) - _centerX)
		var _rxMin := maxf(_half * 1.02, view.size.x * BIG_LOOP_RX_MIN)
		var _rxMax := minf(view.size.x * BIG_LOOP_RX_MAX, _sideRoom)
		_rxMax = maxf(_rxMax, _rxMin)
		_rx = randf_range(_rxMin, _rxMax)
		var _ratio := clampf(_half / _rx, -1.0, 1.0)
		var _lift := sqrt(maxf(1.0 - _ratio * _ratio, 0.0))
		var _topRoom := maxf(_p2.y - (view.position.y + pad), 1.0)
		var _bottomRoom := maxf((view.end.y - pad) - _p2.y, 1.0)
		var _topCap := _topRoom / maxf(_lift + 1.0, 0.001)
		var _bottomCap := 1.0e9
		if _lift < 0.999:
			_bottomCap = _bottomRoom / maxf(1.0 - _lift, 0.001)
		var _ryCap := minf(view.size.y * BIG_LOOP_RY_MAX, minf(_topCap, _bottomCap))
		var _ryMin := minf(view.size.y * BIG_LOOP_RY_MIN, _ryCap)
		_ry = randf_range(_ryMin, _ryCap)
		_route = BIRD_PATH.BuildOvalLoopRoute(a, _p2, _p4, b, _turns, _rx, _ry)
	else:
		# 小水滴环与收小盘旋：同一条弦、同一套尺寸口径，只是一个绕圈一个往里卷。
		var _spiral := _id == BIRD_PATH.SPIRAL_ID
		_kind = BIRD_PATH.KIND_SPIRAL if _spiral else BIRD_PATH.KIND_ORBIT
		_loopType = "spiral" if _spiral else "small"
		# 往里卷至少要两圈才看得出在收；小水滴环保持原来的 1~3 圈。
		_turns = randi_range(2, 3) if _spiral else randi_range(1, 3)
		var _sizeMul := randf_range(SMALL_LOOP_SIZE_MIN, SMALL_LOOP_SIZE_MAX)
		_rx = _chord * 0.22 * _sizeMul
		_ry = view.size.y * 0.16 * _sizeMul
		# 环顶是 P2 上方 2*ry：给画面上沿留出 pad，贴顶时把环压扁，别拱出屏幕。
		var _available := maxf(_p2.y - (view.position.y + pad), 1.0)
		_ry = minf(_ry, _available * 0.45)
		if _spiral:
			_route = BIRD_PATH.BuildSpiralLoopRoute(a, _p2, _p4, b, _turns, _rx, _ry)
		else:
			_route = BIRD_PATH.BuildLoopRoute(a, _p2, _p4, b, _turns, _rx, _ry)
	return {"a": a, "b": b, "p2": _p2, "p4": _p4, "turns": _turns,
		"loopRx": _rx, "loopRy": _ry, "kind": _kind, "loopType": _loopType,
		"route": _route, "styleId": _id}


## 面板勾剩的、本件还真认识的轨迹 id 列表：认识不上的 id（手改过 JSON）直接跳过。
func BirdShapePool() -> Array:
	var _usable: Array = []
	for _rawId in shapeIds:
		var _id := str(_rawId)
		if BIRD_PATH.SHAPE_IDS.has(_id) or BIRD_PATH.LOOP_IDS.has(_id):
			_usable.append(_id)
	return _usable


## 从里面抽一条 id；一条都没剩返回空串（= 这一趟不建线，鸟不刷）。
func BirdShapeRoll() -> String:
	var _usable := BirdShapePool()
	if _usable.is_empty():
		return ""
	return str(_usable[randi() % _usable.size()])


## 续飞（用户 11-03 选 B）：鸟想收工却还在画面里时，以它当前站的点为新起点 A，
## B 取对侧画面边外两格，重摇一条和出生同口径的完整航线，在此起飞。
## 两侧 B 都被图边夹回画面里就返回 {}，调用方退回随机巡航——绝不在画面里消失。
func BirdRelaunchPlan(from: Vector2) -> Dictionary:
	var _view := BirdViewRect()
	if _view.size.x <= 0.0 or _view.size.y <= 0.0:
		return {}
	var _pad := BirdEdgePx()
	var _inset := _view
	var _bounds := BirdMapBounds()
	if _bounds.size.x > 0.0 and _bounds.size.y > 0.0:
		_inset = _bounds.grow(-_pad * 0.5)
	# 续飞不改变高度：出场点 y 就用鸟当前这一条水平线，只在夹回图内时收一次。
	var _aimY := clampf(clampf(from.y, _view.position.y + _pad, _view.end.y - _pad),
		_inset.position.y, _inset.end.y)
	# 在画面左半边就往右穿、右半边就往左穿：横穿画面后从另一侧出去。
	var _toRight := from.x <= _view.get_center().x
	for _wantRight in [_toRight, not _toRight]:
		var _bx := _view.end.x + _pad if bool(_wantRight) else _view.position.x - _pad
		_bx = minf(_bx, _inset.end.x) if bool(_wantRight) else maxf(_bx, _inset.position.x)
		var _b := Vector2(_bx, _aimY)
		if _view.has_point(_b) or not _view.grow(_pad * 1.5).has_point(_b):
			continue
		var _built := BirdBuildRoute(from, _b, _view, _pad)
		if not _built.is_empty():
			return _built
	return {}


## 视野外"两格"折算成世界像素：一格的正交步长约 98（等距 tile 176×88）。
## 换格宽（setup）时清一次缓存：取点和收工判定都读这一份，不再每次开方。
func BirdEdgePx() -> float:
	if birdEdgeCache < 0.0:
		birdEdgeCache = Vector2(tile.x * 0.5, tile.y * 0.5).length() * BIRD_EDGE_CELLS
	return birdEdgeCache


## 从这个格朝视野中心飞，前一段是不是都在图内（至少要有半个屏的路在图内）。
func BirdReachView(cell: Vector2i, center: Vector2) -> bool:
	var _start := WORLD_LOGIC.CellCenter(cell, mapH, tile)
	var _to := center - _start
	if _to.length() < 1.0:
		return false
	var _dir := _to.normalized()
	var _step := Vector2(tile.x * 0.5, tile.y * 0.5).length()
	var _reach := 0.0
	while _reach < minf(_to.length(), _step * 8.0):
		_reach += _step
		if int(WORLD_LOGIC.CellAt(_start + _dir * _reach, mapW, mapH, tile).x) < 0:
			return false
	return true
