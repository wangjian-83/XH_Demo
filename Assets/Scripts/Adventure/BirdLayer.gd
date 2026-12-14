extends Node2D

# 飞鸟件（结构优化清单 10.2"搬家",按业务拆成独立件·鸟）,, 鸟本质是带 AI 的 NPC——行为树在 Assets/Config/ai/birdFlightBt.json，本件只负责, 刷在视野外,每帧喂上下文,把动作翻译成飞行 .

## 预载同名逻辑类：不依赖编辑器的 global class 缓存。
@warning_ignore("shadowed_global_identifier")
# 常量: 冒险模型定义 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
# 常量: 世界逻辑 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 树格判定/树落脚点与物件流式件共用一份,大图懒树后 specs 里可能还没有树，不能各抄一份哈希 .
const OBJECT_STREAM_LAYER := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")
# 常量: 鸟fx .
const BIRD_FX := preload("res://Assets/Scripts/Adventure/BirdFlyFx.gd")
# 常量: 鸟brain .
const BIRD_BRAIN := preload("res://Assets/Scripts/Adventure/BirdBrain.gd")
# 轨迹形状表,刷鸟时抽一种，用来把 A→B 连成曲线 .
const BIRD_PATH := preload("res://Assets/Scripts/Adventure/BirdPath.gd")
# 自定义轨迹的曲线平滑与手画路线共用一份实现 .
const PATH_TASK := preload("res://Assets/Scripts/Adventure/PathTask.gd")

# —— 参数常量（原 WorldView 鸟段常量，原值未动）——, 鸟池键名 .
const BIRD_POOL_KEY := &"birdFly"
# 池子的地板数,面板把同屏上限调到很小（1~2 只）时，池子也至少留这么多常驻与空闲位，, 免得来回造节点 .
const BIRD_POOL_FLOOR := 2
# —— 以下是"这张图的 JSON 里没有 bird 这一段"时的兜底默认（= 11-03 之前的写死行为）——, 面板填了就以面板为准,同屏最多几只,波与波之间等多久,一波几只,波内每只隔多久 .
const DEFAULT_MAX_ACTIVE := 3
# 常量: defaultrest范围 .
const DEFAULT_REST_RANGE := Vector2(15.0, 60.0)
# 常量: defaultwave范围 .
const DEFAULT_WAVE_RANGE := Vector2i(1, 3)
# 常量: defaultgap范围 .
const DEFAULT_GAP_RANGE := Vector2(0.0, 0.0)
# 追鸟行为四档的兜底,flee = 现在游戏里的行为（靠够近就绕开） .
const DEFAULT_CHASE := "flee"
# 出生环带的宽度（地图像素）,只许在"画面外,但贴着画面"这一圈里出生，, 不是全图任意一个画面外的位置——不然鸟会生成在十几屏外，永远飞不进来 .
const BIRD_EDGE_CELLS := 2.0
# 找出生点的尝试次数 .
const BIRD_SPAWN_TRIES := 90
# 落点扫描半径（格） .
const BIRD_PERCH_SCAN := 12
# 能被鸟当成"树/灌木"落脚的 prop（树是 type == tree，灌木是这几种 prop） .
const BIRD_BUSH_PROPS := ["bushClump", "bushCluster", "shrubs"]
# 能被鸟当成"石头"落脚的 prop .
const BIRD_ROCK_PROPS := ["rockery", "rockFormation", "rocksA", "bushRock"]
# 飞着的鸟层序 .
const BIRD_Z := 4096
# 离视野边界多远算"看不见了"（格）,飞出边界两格即回收，和出生点对称 .
const BIRD_EXIT_CELLS := 2.0
# 回收线"贴线即算到线"的容差（世界像素）,覆盖航线终点正好落在线上 + 寻路到达容差 .
const BIRD_RELEASE_TOLERANCE := 24.0
# 近大远小的焦点在画面里的位置（占画面宽/高的比例）,正中偏下 .
const BIRD_FOCUS_X_RATIO := 0.5
# 常量: 鸟focusyratio .
const BIRD_FOCUS_Y_RATIO := 0.75
# 小水滴环的尺寸倍率,现有效果，保留 .
const SMALL_LOOP_SIZE_MIN := 0.95
# 常量: 小loopsize最大 .
const SMALL_LOOP_SIZE_MAX := 1.05
# 大盘旋（图里那种大椭圆）尺寸范围,半宽/半高相对视野 .
const BIG_LOOP_RX_MIN := 0.26
# 常量: 大looprx最大 .
const BIG_LOOP_RX_MAX := 0.42
# 常量: 大looprymin .
const BIG_LOOP_RY_MIN := 0.18
# 常量: 大loopry最大 .
const BIG_LOOP_RY_MAX := 0.34

# —— 场景引用与依赖（setup 传入，不找视图）—— .
var ObjectsLayer: Node2D = null
# 迷雾件（fog_minimap_layer 实例）,落点合法性与鸟身遮挡都问 is_explored .
var FogLayer = null
# PoolMgr 实例,鸟池注册与取还（原 WorldView._pool() -> PoolMgr.Instance） .
var poolManager = null
# 雨层（%Rain）,雨区直接读它 shader 里每帧写进去的 area_*，不另存一份状态 .
var rainLayer = null
# 格尺寸,原 WorldView.TILE .
var tile := Vector2(176.0, 88.0)
# 镜头缩放 .
var CameraZoom := 0.50
# 鸟池 TTL,原 WorldView.POOL_TTL（视图保留一份常量，物件池那份归 object_stream_layer） .
var poolTtl := 300.0
# Objects 子节点的拍平枚举（2026-11-11 分组后）,视图注入，鸟名次经它数 token，不再直翻子节点 .
var orderChildrenCb: Callable = Callable()
# 视野外"两格"折算成多少世界像素,换格宽时清一次，取点/收工判定都读这份缓存 .
var birdEdgeCache := -1.0
# 地图里配置的自定义进场轨迹（归一化到"当前视野矩形"的点列） .
var tracks: Array = []

# —— 地图数据（configure_map 每次装载传入 .
var map: Dictionary = {}
# 地图w .
var MapW := 64
# 地图h .
var MapH := 64
# 地图root .
var MapRoot: Node2D = null
# 地图clip .
var MapClip: Control = null
# 格 -> 原始物件数据（视图持有所有权,敌人登记从这儿读） .
var ObjectsByCell: Dictionary = {}
# 格 -> 立绘规格数组（活引用，原 WorldView 经 _object_stream.Specs() 转发的 _specs） .
var specs: Dictionary = {}

# —— 以下成员与 WorldView 原名一一对应，搬来未改，数据归本件 ——, 英雄格,逐帧变化，随 tick 传入（原 WorldView._hero_cell） .
var HeroCell := Vector2i.ZERO
# 鸟timer .
var birdTimer := 0.0
# birds激活 .
var birdsActive := 0
# 鸟poolsize .
var birdPoolSize := 0

# —— 面板可调参数（world_events.bird 灌进来 .
var waveRange := DEFAULT_WAVE_RANGE
# 波内每只隔多久放下一只（0~0 = 同一帧全放，就是 11-03 之前的行为） .
var gapRange := DEFAULT_GAP_RANGE
# 波与波之间等多久 .
var restRange := DEFAULT_REST_RANGE
# 同屏最多几只带 AI 的鸟 .
var maxActive := DEFAULT_MAX_ACTIVE
# 两个闸,入夜要不要继续开新波 .
var nightSpawn := false
# 雨spawn .
var rainSpawn := true
# 轨迹白名单,抽航线只从这份里抽，被取消的一种永远抽不到 .
var shapeIds: Array = ADVENTURE_MODEL_DEFINE.BIRD_SHAPE_NAMES.keys()
# 角色追鸟时鸟怎么做（flee / flee_fast / repeat / vanish） .
var chase := DEFAULT_CHASE
# 波内排队,这一波还剩几只没放,下一只等到什么时候,开波时摇定的总数 .
var waveLeft := 0
# wave总数 .
var waveTotal := 0
# wavegap .
var waveGap := 0.0
# 正在飞的鸟,[{ "node": bird_fly_fx, "brain": bird_brain }] .
var birds: Array = []
# 落点索引,格 -> [{ "cell": Vector2i, "kind": String, "pos": Vector2 }] .
var birdSpots: Dictionary = {}
# 只记树/灌木格,出生点优先挑这些地方，鸟看起来是从植被里钻出来的 .
var birdGreen: Dictionary = {}
# 地图上的敌人（monster）格,ctx 里的 enemyDist 从这儿算 .
var birdMonsters: Array = []
# 上面三张表只建一次 .
var birdSpotsReady := false
# 出生序号,池子会复用同一个节点，光靠实例 id 会让新鸟继承上一只的 AI 状态 .
var birdSeq := 0
# 夜间判定覆盖,-1 = 跟随 ClockMgr，0 = 当白天，1 = 当夜晚 .
var forcedNight := -1
# 上一次刷鸟时角色所在的世界点与朝向（世界侧 tick/点击前写入） .
var heroGround := Vector2.ZERO
# 英雄朝向 .
var HeroFacing := -1

# 上一次 tick 是不是夜晚,只用来做边沿动作（入夜改往外飞,天亮恢复刷鸟节奏） .
var night := false


# 依赖显式传入（原 WorldView 的 @onready 引用,常量与 _pool() 调用，改为这里收参数）,, objects_layer_node  = %Objects（鸟 token 父层，pool.Acquire 挂树用）, fog_layer_node      = fog_minimap_layer 实例（is_explored）, pool_manager_node   = PoolMgr.Instance, rain_layer_node     = %Rain（雨区 shader 参数读它 .
func Setup(objectsLayerNode: Node2D, fogLayerNode, poolManagerNode,
		rainLayerNode, tile: Vector2, cameraZoom: float, poolTtl: float,
		orderChildrenCb: Callable = Callable()) -> void:
	ObjectsLayer = objectsLayerNode
	FogLayer = fogLayerNode
	poolManager = poolManagerNode
	rainLayer = rainLayerNode
	self.tile = tile
	self.CameraZoom = cameraZoom
	self.poolTtl = poolTtl
	self.orderChildrenCb = orderChildrenCb
	# 两格的像素长度只由格宽决定：换图不重算，装配时清一次缓存即可。
	birdEdgeCache = -1.0


# 世界滚轮缩放,出生环带与出屏判定按新缩放换算，下一次 tick 生效 .
func SetCameraZoom(zoom: float) -> void:
	CameraZoom = zoom


# 每次装载新地图时调用（对应原 WorldView 装载流程 _object_stream.ConfigureMap 之后）,, 地图数据与两份共享登记按引用灌进来 .
func ConfigureMap(mapData: Dictionary, mapW: int, mapH: int,
		mapRootNode: Node2D, mapClipNode: Control,
		objectsByCell: Dictionary, specs: Dictionary) -> void:
	map = mapData
	self.MapW = mapW
	self.MapH = mapH
	MapRoot = mapRootNode
	MapClip = mapClipNode
	self.ObjectsByCell = objectsByCell
	self.specs = specs


# 每次装载新地图时紧跟 configure_map 灌一次面板参数（world_events 里的 bird 那一段） .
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


# 追鸟行为四档给执行器读,flee / flee_fast / repeat / vanish .
func ChaseMode() -> String:
	return chase


# 区间读数,两个键都没出现才用兜底 .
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


# pairfloat .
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


# 摘件,鸟全部还池,清空自有状态 .
func Teardown() -> void:
	ReleaseAllBirds()
	birdTimer = 0.0
	birdSpots.clear()
	birdGreen.clear()
	birdMonsters.clear()
	birdSpotsReady = false
	map = {}
	MapRoot = null
	MapClip = null
	ObjectsByCell = {}
	specs = {}


# 重铺地图,鸟全部收回，刷鸟计时重摇，波内排队清空，落点/植被/敌人索引作废 .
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


# 逐帧驱动,先让在场的鸟各走一帧，再按面板那三条区间管刷鸟节拍 .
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


# 刷鸟节拍,波内计时是唯一节拍源，波没放完不重摇波次大小,也不另起一波 .
func TickWave(delta: float) -> void:
	if MapClip == null or MapRoot == null or map.is_empty():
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


# 雨天闸（面板取消"雨天刷鸟"时才生效）,画面里任一雨圈（外扩出生带的两格）压到, 视野矩形，这一波就不开 .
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


# 入夜/天亮的边沿处理（只在边沿那一刻动手，不每帧重发）,, 面板勾了"夜晚刷鸟"就什么都不做（夜里照旧开波,鸟也不收工） .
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


# 现在该不该让鸟收工,只认时钟在走 + 时钟说不是白天 .
func IsNight() -> bool:
	if forcedNight >= 0:
		return forcedNight == 1
	return IsNightState(ClockMgr.IsLive(), bool(ClockMgr.Instance.IsDay()))


# 夜间判定的纯函数,探针直接断言这一条，不依赖 headless 里改系统时间 .
static func IsNightState(clockLive: bool, isDayNow: bool) -> bool:
	return clockLive and not isDayNow


# 测试注入,value < 0 跟随时钟，0 当白天，1 当夜晚 .
func SetNightOverride(value: int) -> void:
	forcedNight = value


# 每只鸟问一次 AI,走一帧 .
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
			_brain.Tick(delta)
			if bool(_brain.WantsRelease()):
				ReleaseBird(_rec)
				continue
		_alive.append(_rec)
	birds = _alive


# 鸟不穿迷雾,按它脚下那一格，没探索过就把整只淡掉藏起来 .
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
		var _cell := WORLD_LOGIC.CellAt(_ground, MapW, MapH, tile)
		_node.set("FogOn", _cell.x >= 0 and FogLayer.IsExplored(_cell))


# 近大远小,把每只鸟脚点离焦点多远（0=焦点最大,1=屏幕边或已出画面最小）写给表现层 .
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


# 让一只鸟在 spot["pos"] 出现（已经验过在画面外），并给它配上自己的执行器 .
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
	_brain.Setup(self, _bird, birdSeq)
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


# 测试面板,立刻飞进一只鸟 .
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


# 自然出生点找不着时的兜底,视野中心附近随手挑一格能站的 .
func DebugFallbackSpot() -> Dictionary:
	if MapClip == null or MapRoot == null or map.is_empty():
		return {}
	var _view := MapClip.size / CameraZoom
	var _center := Vector2(-MapRoot.position.x, -MapRoot.position.y) / CameraZoom \
		+ _view * 0.5
	for _attempt in 12:
		var _px := _center + Vector2(randf_range(-240.0, 240.0), randf_range(-160.0, 160.0))
		var _cell := WORLD_LOGIC.CellAt(_px, MapW, MapH, tile)
		if _cell.x < 0 or not BirdGroundOk(_cell):
			continue
		var _pos := WORLD_LOGIC.CellCenter(_cell, MapH, tile)
		return {
			"cell": _cell, "pos": _pos,
			"dir": 1.0 if _center.x >= _pos.x else -1.0,
		}
	return {}


# 从对象池取一只鸟 .
func AcquireBird():
	var _pool = Pool()
	if _pool != null:
		var _resident := maxi(BIRD_POOL_FLOOR, maxActive)
		var _limit := maxi(BIRD_POOL_FLOOR * 2, _resident * 2)
		if birdPoolSize != _limit:
			birdPoolSize = _limit
			_pool.RegisterFactory(BIRD_POOL_KEY, MakeBirdNode, _resident,
					_resident, poolTtl, _limit)
		var _node := _pool.Acquire(BIRD_POOL_KEY, ObjectsLayer) as Node2D
		if _node != null:
			_node.z_index = BIRD_Z
			return _node
	var _fallback := MakeBirdNode() as Node2D
	if _fallback == null:
		return null
	ObjectsLayer.add_child(_fallback)
	return _fallback


# make鸟node .
func MakeBirdNode() -> Node:
	var _node := BIRD_FX.new()
	_node.name = "BirdFly"
	# 鸟在天上：压在所有立绘之上，不被树挡住。降落之后要能被挡，那时再降 z。
	_node.z_index = BIRD_Z
	# 飞多久不再由自己定时长决定：走完由 bird_brain 报告，所以没有 finished 信号。
	return _node


# 还回对象池 .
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


# releaseallbirds .
func ReleaseAllBirds() -> void:
	for _raw in birds:
		ReleaseBird(_raw)
	birds.clear()
	birdsActive = 0


# pool .
func Pool():
	return poolManager


# ------------------------------------------------------------------ 鸟：世界侧给执行器的数据

# 世界像素 -> 格子（出界给 (-1,-1)） .
func BirdCell(pos: Vector2) -> Vector2i:
	return WORLD_LOGIC.CellAt(pos, MapW, MapH, tile)


# 飞着的鸟用哪一层 z .
func BirdFlyZ() -> int:
	return BIRD_Z


# 玩家到鸟（格） .
func BirdActorDist(ground: Vector2) -> float:
	var _cell := WORLD_LOGIC.CellAt(ground, MapW, MapH, tile)
	if _cell.x < 0 or not WORLD_LOGIC.InBounds(HeroCell, MapW, MapH):
		return 999.0
	return Vector2(_cell - HeroCell).length()


# 最近的敌人（地图上的守卫）到鸟（格） .
func BirdEnemyDist(ground: Vector2) -> float:
	var _cell := WORLD_LOGIC.CellAt(ground, MapW, MapH, tile)
	if _cell.x < 0:
		return 999.0
	var _best := 999.0
	for _raw in birdMonsters:
		var _enemy: Vector2i = _raw
		_best = minf(_best, Vector2(_cell - _enemy).length())
	return _best


# 脚下这一点在不在雨区里 .
func BirdInRain(ground: Vector2) -> bool:
	var _area := BirdRainArea()
	if _area.is_empty():
		return false
	var _center: Vector2 = _area["center"]
	return ground.distance_to(_center) <= float(_area["radius"])


# 背对雨区圆心的方向（雨停了 / 正好在圆心就给 0） .
func BirdRainAway(ground: Vector2) -> Vector2:
	var _area := BirdRainArea()
	if _area.is_empty():
		return Vector2.ZERO
	var _center: Vector2 = _area["center"]
	var _away := ground - _center
	if _away.length() < 0.01:
		return Vector2.ZERO
	return _away.normalized()


# 背对最近的敌人（地图守卫）的方向 .
func BirdThreatAway(ground: Vector2) -> Vector2:
	var _best := INF
	var _threat := Vector2.ZERO
	for _raw in birdMonsters:
		var _enemy: Vector2i = _raw
		var _enemyPx := WORLD_LOGIC.CellCenter(_enemy, MapH, tile)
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


# 沿 dir 走 cells 格的落点，夹回地图内（别把鸟指挥出图） .
func BirdAwayTarget(ground: Vector2, dir: Vector2, cells: float) -> Vector2:
	var _cell := WORLD_LOGIC.CellAt(ground, MapW, MapH, tile)
	if _cell.x < 0:
		_cell = HeroCell
	var _target := _cell + Vector2i(roundi(dir.x * cells), roundi(dir.y * cells))
	_target.x = clampi(_target.x, 1, maxi(MapW - 2, 1))
	_target.y = clampi(_target.y, 1, maxi(MapH - 2, 1))
	return WORLD_LOGIC.CellCenter(_target, MapH, tile)


# 地图在世界坐标里的包围盒,鸟的轨迹不许飞出这张图（贴边时执行器会平滑掉头） .
func BirdMapBounds() -> Rect2:
	if map.is_empty() or MapW <= 0 or MapH <= 0:
		return Rect2()
	var _corners: Array = [
		WORLD_LOGIC.CellCenter(Vector2i(0, 0), MapH, tile),
		WORLD_LOGIC.CellCenter(Vector2i(MapW - 1, 0), MapH, tile),
		WORLD_LOGIC.CellCenter(Vector2i(0, MapH - 1), MapH, tile),
		WORLD_LOGIC.CellCenter(Vector2i(MapW - 1, MapH - 1), MapH, tile),
	]
	var _lo: Vector2 = _corners[0]
	var _hi: Vector2 = _corners[0]
	for _raw in _corners:
		var _pt: Vector2 = _raw
		_lo = Vector2(minf(_lo.x, _pt.x), minf(_lo.y, _pt.y))
		_hi = Vector2(maxf(_hi.x, _pt.x), maxf(_hi.y, _pt.y))
	return Rect2(_lo, _hi - _lo)


# 这只有没有落在当前画面里 .
func BirdInView(ground: Vector2) -> bool:
	if MapClip == null or MapRoot == null:
		return false
	var _view := MapClip.size / CameraZoom
	var _origin := -MapRoot.position / CameraZoom
	return Rect2(_origin, _view).has_point(ground)


# 当前画面在世界坐标里的矩形 .
func BirdViewRect() -> Rect2:
	if MapClip == null or MapRoot == null:
		return Rect2()
	return Rect2(-MapRoot.position / CameraZoom, MapClip.size / CameraZoom)


# 当前视野的中心（世界坐标）,手画路线的格子原点是这里 .
func BirdViewCenter() -> Vector2:
	return BirdViewRect().get_center()


# 是否已经离开画面,并到达"视野外两格"这条回收线 .
func BirdOutOfView(ground: Vector2) -> bool:
	var _view := BirdViewRect()
	if _view.size.x <= 0.0 or _view.size.y <= 0.0:
		return false
	return not _view.grow(BirdEdgePx() - BIRD_RELEASE_TOLERANCE).has_point(ground)


# 从近到远一圈圈找落点，返回 {"cell","kind","pos"} .
func BirdLandingNear(ground: Vector2, kinds: Array, maxDist: int) -> Dictionary:
	var _cell := WORLD_LOGIC.CellAt(ground, MapW, MapH, tile)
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
				if not FogLayer.IsExplored(_probe) or not BirdGroundOk(_probe):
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
						"pos": WORLD_LOGIC.CellCenter(_probe, MapH, tile)})
		if not _found.is_empty():
			return _found[randi_range(0, _found.size() - 1)]
	return {}


# 最近的落点有多远（格，切比雪夫圈距） .
func BirdPerchDist(ground: Vector2, radius: int) -> float:
	var _cell := WORLD_LOGIC.CellAt(ground, MapW, MapH, tile)
	if _cell.x < 0:
		return 0.0
	var _limit := clampi(radius, 1, BIRD_PERCH_SCAN)
	for _ring in range(_limit + 1):
		for _dy in range(-_ring, _ring + 1):
			for _dx in range(-_ring, _ring + 1):
				if _ring > 0 and maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _probe := _cell + Vector2i(_dx, _dy)
				if not FogLayer.IsExplored(_probe) or not BirdGroundOk(_probe):
					continue
				var _spots: Array = birdSpots.get(_probe, [])
				# 懒树格 spec 可能还没建：有树也算有落点（旧口径 specs 里必然有这棵树的规格）。
				if _spots.is_empty() and specs.has(_probe) and not BirdTreeAt(_probe):
					continue
				return maxf(0.2, Vector2(_dx, _dy).length())
	return 0.0


# 停歇的鸟要能被前面的树挡住,按 prop 那套层序算一个等价档位 .
func BirdZForY(feetY: float) -> int:
	var _rank := 2
	# 2026-11-11 分组后：token 表走视图注入的拍平 Callable，直接翻 Objects 只会见到类型组容器。
	var _kids: Array = orderChildrenCb.call() if orderChildrenCb.is_valid() \
		else (ObjectsLayer.get_children() if ObjectsLayer != null else [])
	for _child in _kids:
		# 池停放中的 token 原地留在层里（不再搬去 Kernel），不参与停歇鸟的挡序计算。
		if NodePoolService.IsIdle(_child):
			continue
		if _child is Control:
			var _token := _child as Control
			if _token.position.y + _token.size.y < feetY - 0.5:
				_rank += 1
		elif _child is Node2D and _child.has_meta("fishFx"):
			var _fx := _child as Node2D
			if _fx.position.y < feetY - 0.5:
				_rank += 1
	return mini(_rank, BIRD_Z - 1)


# 落点是否合法,在图上,不是水/熔岩（虚空就是出界，已经挡掉了） .
func BirdGroundOk(cell: Vector2i) -> bool:
	if map.is_empty() or not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		return false
	var _terrain := WORLD_LOGIC.TerrainAt(map, cell)
	return _terrain != ADVENTURE_MODEL_DEFINE.WATER and _terrain != ADVENTURE_MODEL_DEFINE.LAVA


# 落点索引只建一次,_specs 是"格 -> 立绘规格"，重铺地图会清空它（见 reset） .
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
				MapH, tile) + Vector2(_size.x * 0.5, _size.y)
			_spots.append({"cell": _cell, "kind": _kind, "pos": _pos})
			if _kind == "tree":
				birdGreen[_cell] = true
		if not _spots.is_empty():
			birdSpots[_cell] = _spots
	RefreshMonsters()


# 地图上的怪格变了（仓库增删）时重算一次 .
func RefreshMonsters() -> void:
	birdMonsters.clear()
	for _rawObj in ObjectsByCell.values():
		var _obj: Dictionary = _rawObj
		if str(_obj.get("type", "")) == "monster":
			birdMonsters.append(Vector2i(int(_obj.get("x", 0)), int(_obj.get("y", 0))))


# 增量维护威胁格表（2026-11-15）,怪每走一格只挪一个格，不再重扫整张物件表 .
func OnMonsterAdded(cell: Vector2i) -> void:
	if not birdMonsters.has(cell):
		birdMonsters.append(cell)


# 当怪物removed .
func OnMonsterRemoved(cell: Vector2i) -> void:
	birdMonsters.erase(cell)


# 当怪物moved .
func OnMonsterMoved(oldCell: Vector2i, newCell: Vector2i) -> void:
	if oldCell != newCell:
		birdMonsters.erase(oldCell)
	if not birdMonsters.has(newCell):
		birdMonsters.append(newCell)


# 立绘规格 -> 四种落点类型之一 .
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
	if _variant.begins_with("tree") or BIRD_BUSH_PROPS.has(_variant):
		return "tree"
	if BIRD_ROCK_PROPS.has(_variant):
		return "rock"
	return ""


# 这格算不算树,已从 specs 建过树点（含树/灌木 prop）的格，或懒树还没建 spec 的森林树格 .
func BirdTreeAt(cell: Vector2i) -> bool:
	return birdGreen.has(cell) or OBJECT_STREAM_LAYER.ForestTreeHash(map, cell) >= 0


# 懒树的树点,按 tiles + 共享树哈希现算（不依赖 specs 已建） .
func BirdTreeSpot(cell: Vector2i) -> Dictionary:
	if birdGreen.has(cell):
		return {}
	if OBJECT_STREAM_LAYER.ForestTreeHash(map, cell) < 0:
		return {}
	return {
		"cell": cell,
		"kind": "tree",
		# 位置与物件件 acquire_cell 的树 token 底边中心同口径（树抬升和立绘尺寸无关）。
		"pos": OBJECT_STREAM_LAYER.TreePerchPos(cell, MapH, tile),
	}


# 雨区,直接读雨层 shader 里每帧写进去的 area_*（世界锚定的圆），不另存一份状态 .
func BirdRainArea() -> Dictionary:
	if rainLayer == null or not rainLayer.visible or MapRoot == null:
		return {}
	var _material := rainLayer.material as ShaderMaterial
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


## 出生点：视野边界（画面矩形）外、两格以内的环带里，优先植被格。
## 返回 {"cell","pos","dir","plan"}；plan 是关于 A/B 与轨迹形状的完整计划，
## 调用方直接用它 SetSegment，不再重新摇一次（重摇会让位置与轨迹不是同一份）。
##
## 规则（11-02 用户口径）：只认"当前视野边界"，边界之外两格刷新。
## UI 不参与任何计算——鸟看得见看不见是轨迹的事，不是按钮列/小地图的事。
@warning_ignore("shadowed_variable_base_class")
# 鸟spawn点 .
func BirdSpawnPoint(lane: float = 0.0) -> Dictionary:
	if MapClip == null or MapRoot == null or map.is_empty():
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
	var _cell := WORLD_LOGIC.CellAt(_a, MapW, MapH, tile)
	if _cell.x < 0:
		return {}
	var _pos := WORLD_LOGIC.CellCenter(_cell, MapH, tile)
	var _view := BirdViewRect()
	if _view.has_point(_pos) or not _view.grow(BirdEdgePx() * 1.5).has_point(_pos):
		return {}
	return {
		"cell": _cell,
		"pos": _pos,
		"dir": float(_plan["dir"]),
		"plan": _plan,
	}


# 一条自定义轨迹 → 出生点 + 进场路线（世界坐标） .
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
		"cell": WORLD_LOGIC.CellAt(_points[0], MapW, MapH, tile),
		"pos": _points[0],
		"dir": _dir,
		"plan": {"route": _points},
	}


# 轨迹点列 → 世界坐标 .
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


# 配置里的轨迹表清洗,只要点列至少两个点的条目，其余原样带过来 .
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


# 出生时由世界侧给的"角色脚下点 + 朝向",决定进场高度与从哪一侧进来 .
func SetHeroAnchor(ground: Vector2, facing: int) -> void:
	heroGround = ground
	HeroFacing = facing


# Editor 可调,全局航速倍率 .
func SetSpeedScale(value: float) -> void:
	BIRD_BRAIN.SpeedScale = value


# 进度,A,B,P2,P4,环参数和整条路线都在**触发那一刻**取一次，之后镜头再动也不重算 .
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
	var _fromLeft := HeroFacing <= 0
	for _wantLeft in [_fromLeft, not _fromLeft]:
		var _a := _leftEdge if bool(_wantLeft) else _rightEdge
		var _b := _rightEdge if bool(_wantLeft) else _leftEdge
		var _cell := WORLD_LOGIC.CellAt(_a, MapW, MapH, tile)
		if _cell.x < 0 or _view.has_point(_a) or not _view.grow(_pad * 1.5).has_point(_a):
			continue
		var _built := BirdBuildRoute(_a, _b, _view, _pad)
		if not _built.is_empty():
			_built["mid"] = _mid
			_built["dir"] = 1.0 if bool(_wantLeft) else -1.0
			return _built
	return {}


# A→B 这一趟的航线抽奖,只从面板勾剩的那些轨迹里抽——十条 = 7 种滑行, （直飞/长弧/短弧/S形/双弯/大弯掠过/短跳）+ 小水滴环 + 大椭圆环 + 收小盘旋 .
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


# 面板勾剩的,本件还真认识的轨迹 id 列表,认识不上的 id（手改过 JSON）直接跳过 .
func BirdShapePool() -> Array:
	var _usable: Array = []
	for _rawId in shapeIds:
		var _id := str(_rawId)
		if BIRD_PATH.SHAPE_IDS.has(_id) or BIRD_PATH.LOOP_IDS.has(_id):
			_usable.append(_id)
	return _usable


# 从里面抽一条 id .
func BirdShapeRoll() -> String:
	var _usable := BirdShapePool()
	if _usable.is_empty():
		return ""
	return str(_usable[randi() % _usable.size()])


# 续飞（用户 11-03 选 B）,鸟想收工却还在画面里时，以它当前站的点为新起点 A，, B 取对侧画面边外两格，重摇一条和出生同口径的完整航线，在此起飞 .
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


# 视野外"两格"折算成世界像素,一格的正交步长约 98（等距 tile 176×88） .
func BirdEdgePx() -> float:
	if birdEdgeCache < 0.0:
		birdEdgeCache = Vector2(tile.x * 0.5, tile.y * 0.5).length() * BIRD_EDGE_CELLS
	return birdEdgeCache


# 从这个格朝视野中心飞，前一段是不是都在图内（至少要有半个屏的路在图内） .
func BirdReachView(cell: Vector2i, center: Vector2) -> bool:
	var _start := WORLD_LOGIC.CellCenter(cell, MapH, tile)
	var _to := center - _start
	if _to.length() < 1.0:
		return false
	var _dir := _to.normalized()
	var _step := Vector2(tile.x * 0.5, tile.y * 0.5).length()
	var _reach := 0.0
	while _reach < minf(_to.length(), _step * 8.0):
		_reach += _step
		if int(WORLD_LOGIC.CellAt(_start + _dir * _reach, MapW, MapH, tile).x) < 0:
			return false
	return true
