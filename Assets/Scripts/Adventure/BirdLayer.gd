extends Node2D

# 飞鸟群层,从 WorldView 拆出的独立鸟群逻辑,行为树在 Assets/Config/ai/birdFlightBt.json,本件负责在视野外刷鸟,每帧喂给鸟执行器上下文,并把动作翻译成飞行表现 .

## 预载同名逻辑类,不依赖编辑器的 global class 缓存 .
@warning_ignore("shadowed_global_identifier")
# 冒险模型定义,提供鸟的轨迹形状名与地形枚举 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
# 世界逻辑工具,提供格子换算,边界判定与物件落脚点计算 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 树格判定与树落脚点同物件流式件共用一份,大图懒树后 specs 里可能还没有树,不能各抄一份哈希 .
const OBJECT_STREAM_LAYER := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")
# 飞鸟表现节点脚本,负责扇翅与飞行画面 .
const BIRD_FX := preload("res://Assets/Scripts/Adventure/BirdFlyFx.gd")
# 鸟执行器脚本,读取行为树并驱动一只鸟的飞行动作 .
const BIRD_BRAIN := preload("res://Assets/Scripts/Adventure/BirdBrain.gd")
# 轨迹形状表,刷鸟时抽一种,用来把 A 到 B 连成曲线 .
const BIRD_PATH := preload("res://Assets/Scripts/Adventure/BirdPath.gd")
# 自定义轨迹的曲线平滑与手画路线共用一份实现 .
const PATH_TASK := preload("res://Assets/Scripts/Adventure/PathTask.gd")

# 参数常量,沿用原 WorldView 鸟段常量与原值 . 鸟池键名 .
const BIRD_POOL_KEY := &"birdFly"
# 池子的地板数,面板把同屏上限调到很小 1 到 2 只时,池子也至少留这么多常驻与空闲位,免得来回造节点 .
const BIRD_POOL_FLOOR := 2
# 以下是在地图 JSON 里没有 bird 这一段时的兜底默认,等同 2026 年 11 月 3 日之前的写死行为 . 面板填了就以面板为准 . 包含同屏最多几只,波与波之间等多久,一波几只,波内每只隔多久 .
const DEFAULT_MAX_ACTIVE := 3
# 兜底的两波间隔范围,单位秒 .
const DEFAULT_REST_RANGE := Vector2(15.0, 60.0)
# 兜底的一波数量范围,单位只 .
const DEFAULT_WAVE_RANGE := Vector2i(1, 3)
# 兜底的波内放鸟间隔范围,单位秒 .
const DEFAULT_GAP_RANGE := Vector2(0.0, 0.0)
# 追鸟行为四档的兜底,flee 是现在游戏里的行为,靠够近就绕开 .
const DEFAULT_CHASE := "flee"
# 出生环带的宽度,单位地图像素 . 只许在画面外但贴着画面这一圈里出生,不是全图任意一个画面外的位置,不然鸟会生成在十几屏外,永远飞不进来 .
const BIRD_EDGE_CELLS := 2.0
# 找出生点的尝试次数 .
const BIRD_SPAWN_TRIES := 90
# 落点扫描半径,单位格 .
const BIRD_PERCH_SCAN := 12
# 能被鸟当成树或灌木落脚的 prop,树是 type 等于 tree 的物件,灌木是这几种 prop .
const BIRD_BUSH_PROPS := ["bushClump", "bushCluster", "shrubs"]
# 能被鸟当成石头落脚的 prop .
const BIRD_ROCK_PROPS := ["rockery", "rockFormation", "rocksA", "bushRock"]
# 飞着的鸟层序 .
const BIRD_Z := 4096
# 离视野边界多远算看不见了,单位格 . 飞出边界两格即回收,和出生点对称 .
const BIRD_EXIT_CELLS := 2.0
# 回收线贴线即算到线的容差,单位世界像素 . 覆盖航线终点正好落在线上与寻路到达容差 .
const BIRD_RELEASE_TOLERANCE := 24.0
# 近大远小的焦点在画面里的位置,占画面宽和高的比例,正中偏下 .
const BIRD_FOCUS_X_RATIO := 0.5
# 近大远小焦点的纵向位置比例 .
const BIRD_FOCUS_Y_RATIO := 0.75
# 小水滴环的尺寸倍率,现有效果,保留 .
const SMALL_LOOP_SIZE_MIN := 0.95
# 小水滴环尺寸倍率的最大值 .
const SMALL_LOOP_SIZE_MAX := 1.05
# 大盘旋的尺寸范围,大盘旋就是图里那种大椭圆,半宽和半高相对视野 .
const BIG_LOOP_RX_MIN := 0.26
# 大盘旋横向半径倍率的最大值 .
const BIG_LOOP_RX_MAX := 0.42
# 大盘旋纵向半径倍率的最小值 .
const BIG_LOOP_RY_MIN := 0.18
# 大盘旋纵向半径倍率的最大值 .
const BIG_LOOP_RY_MAX := 0.34

# 场景引用与依赖,由 Setup 传入,不向视图查找 .
var ObjectsLayer: Node2D = null
# 迷雾件,即 fog minimap layer 实例,落点合法性与鸟身遮挡都走它的探索判定 .
var FogLayer = null
# PoolMgr 实例,负责鸟池的注册与取还 .
var poolManager = null
# 雨层节点,雨区直接读它 shader 里每帧写进去的面积参数,不另存一份状态 .
var rainLayer = null
# 格尺寸,沿用原 WorldView 的 TILE 值 .
var tile := Vector2(176.0, 88.0)
# 镜头缩放 .
var CameraZoom := 0.50
# 鸟池 TTL,视图保留一份常量,物件池那份归物件流式件 .
var poolTtl := 300.0
# Objects 子节点的拍平枚举,2026 年 11 月 11 日分组后由视图注入,鸟名次经它数 token,不再直翻子节点 .
var orderChildrenCb: Callable = Callable()
# 视野外两格折算成多少世界像素,换格宽时清一次,取点与收工判定都读这份缓存 .
var birdEdgeCache := -1.0
# 地图里配置的自定义进场轨迹,点列按当前视野矩形换算成比例位置 .
var tracks: Array = []

# 地图数据,每次装载地图时传入 .
var map: Dictionary = {}
# 地图宽度,单位格 .
var MapW := 64
# 地图高度,单位格 .
var MapH := 64
# 地图根节点,记录世界坐标偏移 .
var MapRoot: Node2D = null
# 地图裁剪容器,记录画面尺寸 .
var MapClip: Control = null
# 格到原始物件数据的映射,视图持有所有权,敌人登记从这儿读 .
var ObjectsByCell: Dictionary = {}
# 格到立绘规格数组的映射,是活引用,来自物件流式件的立绘规格表 .
var specs: Dictionary = {}

# 以下成员与 WorldView 原名一一对应,搬来未改,数据归本件 . 英雄格逐帧变化,随 tick 传入,即原 WorldView 里的英雄格字段 .
var HeroCell := Vector2i.ZERO
# 刷鸟计时器,单位秒 .
var birdTimer := 0.0
# 当前在场带 AI 的鸟数量 .
var birdsActive := 0
# 鸟池上限,随同屏上限同步 .
var birdPoolSize := 0

# 面板可调参数,由世界事件配置里的 bird 字段灌进来 .
var waveRange := DEFAULT_WAVE_RANGE
# 波内每只隔多久放下一只,0 到 0 表示同一帧全放,就是 2026 年 11 月 3 日之前的行为 .
var gapRange := DEFAULT_GAP_RANGE
# 波与波之间等多久 .
var restRange := DEFAULT_REST_RANGE
# 同屏最多几只带 AI 的鸟 .
var maxActive := DEFAULT_MAX_ACTIVE
# 两个开关之一,入夜要不要继续开新波 .
var nightSpawn := false
# 雨天刷鸟开关 .
var rainSpawn := true
# 轨迹白名单,抽航线只从这份里抽,被取消的一种永远抽不到 .
var shapeIds: Array = ADVENTURE_MODEL_DEFINE.BIRD_SHAPE_NAMES.keys()
# 角色追鸟时鸟怎么做,可取 flee, flee 加速, repeat, vanish .
var chase := DEFAULT_CHASE
# 波内排队状态,这一波还剩几只没放,下一只等到什么时候,以及开波时摇定的总数 .
var waveLeft := 0
# 这一波开波时摇定的总数 .
var waveTotal := 0
# 距离下一只放出的波内计时,单位秒 .
var waveGap := 0.0
# 正在飞的鸟列表,每项包含节点 node 与执行器 brain .
var birds: Array = []
# 落点索引,格到落点字典数组的映射,落点字典包含 cell,kind,pos .
var birdSpots: Dictionary = {}
# 只记树与灌木格,出生点优先挑这些地方,鸟看起来是从植被里钻出来的 .
var birdGreen: Dictionary = {}
# 地图上的敌人格,执行器上下文里的 enemyDist 从这儿算 .
var birdMonsters: Array = []
# 上面三张表只建一次 .
var birdSpotsReady := false
# 出生序号,池子会复用同一个节点,光靠实例 id 会让新鸟继承上一只的 AI 状态 .
var birdSeq := 0
# 夜间判定覆盖,小于 0 跟随时钟,0 当白天,1 当夜晚 .
var forcedNight := -1
# 上一次刷鸟时角色所在的世界点与朝向,世界侧 tick 或点击前写入 .
var heroGround := Vector2.ZERO
# 英雄朝向 .
var HeroFacing := -1

# 上一次 tick 是不是夜晚,只用来做边沿动作,入夜改往外飞,天亮恢复刷鸟节奏 .
var night := false


# 依赖显式传入,原 WorldView 的编辑器就绪引用,常量与取池调用改为这里收参数 . 依次传入对象层节点,迷雾实例,对象池管理器,雨层节点,格尺寸,镜头缩放,池存活时间与子节点枚举回调 .
func Setup(objectsLayerNode: Node2D, fogLayerNode, poolManagerNode,
		rainLayerNode, tile: Vector2, cameraZoom: float, poolTtl: float,
		orderChildrenCb: Callable = Callable()) -> void:
	# 保存场景注入的依赖与基础参数
	ObjectsLayer = objectsLayerNode
	FogLayer = fogLayerNode
	poolManager = poolManagerNode
	rainLayer = rainLayerNode
	self.tile = tile
	self.CameraZoom = cameraZoom
	self.poolTtl = poolTtl
	self.orderChildrenCb = orderChildrenCb
	# 两格的像素长度只由格宽决定,换图不重算,装配时清一次缓存即可 .
	birdEdgeCache = -1.0


# 世界滚轮缩放,出生环带与出屏判定按新缩放换算,下一次 tick 生效 .
func SetCameraZoom(zoom: float) -> void:
	CameraZoom = zoom


# 每次装载新地图时调用,对应原 WorldView 装载流程的 ConfigureMap 之后,地图数据与两份共享登记按引用灌进来 .
func ConfigureMap(mapData: Dictionary, mapW: int, mapH: int,
		mapRootNode: Node2D, mapClipNode: Control,
		objectsByCell: Dictionary, specs: Dictionary) -> void:
	# 保存地图尺寸,根节点,裁剪容器与共享登记
	map = mapData
	self.MapW = mapW
	self.MapH = mapH
	MapRoot = mapRootNode
	MapClip = mapClipNode
	self.ObjectsByCell = objectsByCell
	self.specs = specs


# 每次装载新地图时紧跟地图配置灌一次面板参数,即世界事件配置里的 bird 那一段 .
func ConfigureFlight(birdCfg: Dictionary) -> void:
	# 读取波次数量,放鸟间隔和波间等待的区间
	waveRange = PairInt(birdCfg, ConstDefine.FIELD_BIRD_WAVE_MIN,
			ConstDefine.FIELD_BIRD_WAVE_MAX, DEFAULT_WAVE_RANGE)
	gapRange = PairFloat(birdCfg, ConstDefine.FIELD_BIRD_GAP_MIN,
			ConstDefine.FIELD_BIRD_GAP_MAX, DEFAULT_GAP_RANGE)
	restRange = PairFloat(birdCfg, ConstDefine.FIELD_BIRD_REST_MIN,
			ConstDefine.FIELD_BIRD_REST_MAX, DEFAULT_REST_RANGE)
	# 读取同屏最多几只带 AI 的鸟
	if birdCfg.has(ConstDefine.FIELD_BIRD_MAX_ACTIVE):
		maxActive = maxi(1, int(birdCfg[ConstDefine.FIELD_BIRD_MAX_ACTIVE]))
	else:
		maxActive = DEFAULT_MAX_ACTIVE
	# 读取夜间刷鸟和雨天刷鸟开关
	nightSpawn = bool(birdCfg.get(ConstDefine.FIELD_BIRD_NIGHT_SPAWN, false))
	rainSpawn = bool(birdCfg.get(ConstDefine.FIELD_BIRD_RAIN_SPAWN, true))
	# 读取面板勾选的轨迹形状白名单
	if birdCfg.has(ConstDefine.FIELD_BIRD_SHAPES):
		shapeIds = (birdCfg[ConstDefine.FIELD_BIRD_SHAPES] as Array).duplicate()
	else:
		shapeIds = ADVENTURE_MODEL_DEFINE.BIRD_SHAPE_NAMES.keys()
	# 读取追鸟行为档位和自定义进场轨迹
	chase = str(birdCfg.get(ConstDefine.FIELD_BIRD_CHASE, DEFAULT_CHASE))
	tracks = []
	# 逐条清洗配置里的自定义轨迹
	for _rawTrack in AsTrackList(birdCfg.get(ConstDefine.FIELD_BIRD_TRACKS, [])):
		tracks.append(_rawTrack)
	# 读取面板配置的全局航速倍率
	var _speed := float(birdCfg.get(ConstDefine.FIELD_BIRD_SPEED, 0.0))
	if _speed > 0.0:
		BIRD_BRAIN.SpeedScale = _speed
	# 换了参数就重摇一次等待,正在排的这支波按新数走,不带着旧区间继续放 .
	birdTimer = randf_range(restRange.x, restRange.y)
	waveLeft = 0
	waveTotal = 0
	waveGap = 0.0


# 追鸟行为四档给执行器读,flee, flee 加速, repeat, vanish .
func ChaseMode() -> String:
	return chase


# 区间读数,两个键都没出现才用兜底 .
func PairInt(cfg: Dictionary, keyMin: String, keyMax: String,
		fallback: Vector2i) -> Vector2i:
	if not cfg.has(keyMin) and not cfg.has(keyMax):
		return fallback
	# 读取区间下限
	var _lo := int(cfg.get(keyMin, fallback.x))
	# 读取区间上限
	var _hi := int(cfg.get(keyMax, fallback.y))
	if _hi < _lo:
		# 上下限颠倒时交换两个临时值
		var _swap := _lo
		_lo = _hi
		_hi = _swap
	return Vector2i(_lo, _hi)


# 浮点区间读数,两个键都没出现才用兜底,结果不小于 0 .
func PairFloat(cfg: Dictionary, keyMin: String, keyMax: String,
		fallback: Vector2) -> Vector2:
	if not cfg.has(keyMin) and not cfg.has(keyMax):
		return fallback
	# 读取浮点区间下限
	var _lo := float(cfg.get(keyMin, fallback.x))
	# 读取浮点区间上限
	var _hi := float(cfg.get(keyMax, fallback.y))
	if _hi < _lo:
		# 上下限颠倒时交换两个临时值
		var _swap := _lo
		_lo = _hi
		_hi = _swap
	return Vector2(maxf(_lo, 0.0), maxf(_hi, 0.0))


# 摘件,鸟全部还池,清空自有状态 .
func Teardown() -> void:
	# 先把在飞的鸟全部还池
	ReleaseAllBirds()
	birdTimer = 0.0
	birdSpots.clear()
	birdGreen.clear()
	birdMonsters.clear()
	birdSpotsReady = false
	# 清空地图引用与共享登记
	map = {}
	MapRoot = null
	MapClip = null
	ObjectsByCell = {}
	specs = {}


# 重铺地图,鸟全部收回,刷鸟计时重摇,波内排队清空,落点与植被及敌人索引作废 .
func Reset() -> void:
	# 重摇刷鸟计时并清空波内排队
	birdTimer = randf_range(restRange.x, restRange.y)
	waveLeft = 0
	waveTotal = 0
	waveGap = 0.0
	night = false
	# 收回在飞的鸟并作废落点索引
	ReleaseAllBirds()
	birdSpots.clear()
	birdGreen.clear()
	birdMonsters.clear()
	birdSpotsReady = false


# 逐帧驱动,先让在场的鸟各走一帧,再按面板那三条区间管刷鸟节拍 .
func Tick(delta: float, heroCell: Vector2i) -> void:
	self.HeroCell = heroCell
	# 先判定当前是不是夜晚
	var _night := IsNight()
	ApplyNight(_night)
	TickBirds(delta)
	UpdateBirdFog()
	UpdateBirdDepth()
	if _night and not nightSpawn:
		return
	TickWave(delta)


# 刷鸟节拍,波内计时是唯一节拍源,波没放完不重摇波次大小,也不另起一波 .
func TickWave(delta: float) -> void:
	if MapClip == null or MapRoot == null or map.is_empty():
		return
	if waveLeft > 0:
		waveGap -= delta
		if waveGap > 0.0:
			return
		if birdsActive >= maxActive:
			# 名额满了,这一波到此为止,不把剩下的攒到下一波,等下一波重摇 .
			waveLeft = 0
			return
		if WaveBlockedByRain():
			waveLeft = 0
			return
		# 波内车道偏移,单只鸟时为 0
		var _lane := 0.0
		if waveTotal > 1:
			# 同一波多只鸟不许共用同一个出生点和盘旋中心,按波内序号给正负车道,
			# 每只鸟的进场线和中心错开,玩家不会看到两只鸟叠成一个双头 .
			_lane = float(waveLeft - 1) - float(waveTotal - 1) * 0.5
		# 取一个带车道的出生点
		var _spot := BirdSpawnPoint(_lane)
		if _spot.is_empty():
			waveLeft = 0
			return
		SpawnBird(_spot)
		waveLeft -= 1
		waveGap = randf_range(gapRange.x, gapRange.y)
		return
	# 波内放完后按波间等待计时决定是否开新波
	birdTimer -= delta
	if birdTimer > 0.0:
		return
	birdTimer = randf_range(restRange.x, restRange.y)
	# 还能再放几只鸟的名额
	var _room := maxActive - birdsActive
	if _room <= 0:
		return
	BirdSpotsEnsure()
	waveTotal = mini(randi_range(waveRange.x, waveRange.y), _room)
	waveLeft = waveTotal
	waveGap = 0.0


# 雨天闸,面板取消雨天刷鸟时才生效,画面里任一雨圈压到视野矩形,这一波就不开 . 雨圈按外扩出生带的两格计算 .
func WaveBlockedByRain() -> bool:
	if rainSpawn:
		return false
	# 读取当前雨区
	var _area := BirdRainArea()
	if _area.is_empty():
		return false
	# 当前画面在世界坐标里的矩形
	var _view := BirdViewRect()
	# 雨区圆心
	var _center: Vector2 = _area["center"]
	# 圆心到矩形的最近点,圆含外扩两格碰到矩形就算压住出生带 .
	var _nearest := Vector2(clampf(_center.x, _view.position.x, _view.end.x),
		clampf(_center.y, _view.position.y, _view.end.y))
	return _center.distance_to(_nearest) <= float(_area["radius"]) + BirdEdgePx()


# 入夜与天亮的边沿处理,只在边沿那一刻动手,不每帧重发 . 面板勾了夜晚刷鸟就什么都不做,夜里照旧开波,鸟也不收工 .
func ApplyNight(night: bool) -> void:
	if night:
		if nightSpawn:
			return
		birdTimer = 0.0
		waveLeft = 0
		if self.night:
			return
		self.night = true
		# 夜里逐只检查在飞的鸟
		for _raw in birds:
			# 单只鸟的登记字典
			var _rec: Dictionary = _raw
			# 取这只鸟的执行器
			var _brain = _rec.get("brain")
			# 测试面板刷出来的鸟豁免夜间规则,这是用户 2026 年 11 月 2 日明确的要求 .
			if _brain != null and not bool(_brain.IsTestBird()):
				_brain.RequestRelease()
		return
	if self.night:
		self.night = false
		birdTimer = randf_range(restRange.x, restRange.y)


# 现在该不该让鸟收工,只认时钟在走并且时钟说不是白天 .
func IsNight() -> bool:
	if forcedNight >= 0:
		return forcedNight == 1
	return IsNightState(ClockMgr.IsLive(), bool(ClockMgr.Instance.IsDay()))


# 判断是不是夜间的函数。测试直接断言这个函数，不用去改 headless 的系统时间。
static func IsNightState(clockLive: bool, isDayNow: bool) -> bool:
	return clockLive and not isDayNow


# 测试注入,value 小于 0 跟随时钟,0 当白天,1 当夜晚 .
func SetNightOverride(value: int) -> void:
	forcedNight = value


# 每只鸟问一次 AI,走一帧 .
func TickBirds(delta: float) -> void:
	if birds.is_empty():
		return
	# 装这一帧仍然存活的鸟
	var _alive: Array = []
	# 逐只推进在飞的鸟
	for _raw in birds:
		# 单只鸟的登记字典
		var _rec: Dictionary = _raw
		# 取这只鸟的表现节点
		var _node = _rec.get("node")
		if _node == null or not is_instance_valid(_node) or not _node.is_inside_tree():
			birdsActive = maxi(birdsActive - 1, 0)
			continue
		# 取这只鸟的执行器
		var _brain = _rec.get("brain")
		if _brain != null:
			_brain.Tick(delta)
			if bool(_brain.WantsRelease()):
				ReleaseBird(_rec)
				continue
		_alive.append(_rec)
	birds = _alive


# 鸟不穿迷雾,按它脚下那一格判断,没探索过就把整只淡掉藏起来 .
func UpdateBirdFog() -> void:
	if birds.is_empty():
		return
	# 逐只更新在飞鸟的迷雾可见性
	for _raw in birds:
		# 单只鸟的登记字典
		var _rec: Dictionary = _raw
		# 取这只鸟的表现节点
		var _node = _rec.get("node")
		if _node == null or not is_instance_valid(_node):
			continue
		# 测试面板刷的鸟不受迷雾遮挡,否则它整趟都飞在没探过的格子上,
		# 画面里 6.4 秒只有 0.8 秒真的画出来,看着就是点了没出鸟,这是 2026 年 11 月 2 日用户报的问题 .
		var _brain = _rec.get("brain")
		if _brain != null and bool(_brain.IsTestBird()):
			_node.set("FogOn", true)
			continue
		# 鸟脚下的世界落脚点
		var _ground: Vector2 = _node.GroundPoint()
		# 落脚点所在格子
		var _cell := WORLD_LOGIC.CellAt(_ground, MapW, MapH, tile)
		_node.set("FogOn", _cell.x >= 0 and FogLayer.IsExplored(_cell))


# 近大远小,把每只鸟脚点离焦点多远写给表现层 . 0 是焦点最大,1 是屏幕边或已出画面最小 .
func UpdateBirdDepth() -> void:
	if birds.is_empty():
		return
	# 当前画面在世界坐标里的矩形
	var _view := BirdViewRect()
	if _view.size.x <= 0.0 or _view.size.y <= 0.0:
		return
	# 近大远小的焦点世界坐标
	var _focus := _view.position + _view.size * Vector2(BIRD_FOCUS_X_RATIO, BIRD_FOCUS_Y_RATIO)
	# 画面半宽,用来算横向偏移
	var _halfX := _view.size.x * 0.5
	# 焦点到画面上沿的距离
	var _up := maxf(_focus.y - _view.position.y, 1.0)
	# 焦点到画面下沿的距离
	var _down := maxf(_view.end.y - _focus.y, 1.0)
	# 逐只写入深度系数
	for _raw in birds:
		# 单只鸟的登记字典
		var _rec: Dictionary = _raw
		# 取这只鸟的表现节点
		var _node = _rec.get("node")
		if _node == null or not is_instance_valid(_node):
			continue
		# 鸟脚下的世界落脚点
		var _ground: Vector2 = _node.GroundPoint()
		# 横向相对焦点的偏移
		var _dx := (_ground.x - _focus.x) / _halfX
		# 纵向相对焦点的偏移,上下分别按对应半程算
		var _dy := (_ground.y - _focus.y) / (_up if _ground.y < _focus.y else _down)
		_node.set("DepthT", clampf(Vector2(_dx, _dy).length(), 0.0, 1.0))


# 让一只鸟在 spot 里的 pos 位置出现,已经验过在画面外,并给它配上自己的执行器 .
func SpawnBird(spot: Dictionary, test: bool = false) -> void:
	# 从对象池取一只鸟节点
	var _bird = AcquireBird()
	if _bird == null:
		return
	# 出生点世界坐标
	var _pos: Vector2 = spot["pos"]
	_bird.position = _pos
	_bird.StartAt(_pos, float(spot.get("dir", 1.0)))
	birdSeq += 1
	# 为这只鸟新建执行器
	var _brain = BIRD_BRAIN.new()
	# 执行器的世界数据源是本件,鸟群接口都在这,不再收整个视图 .
	_brain.Setup(self, _bird, birdSeq)
	_brain.SetTestBird(test)
	# 读取出生点附带的飞行计划
	var _plan: Dictionary = spot.get("plan", {})
	if _plan.is_empty():
		_plan = BirdFlightPlan()
	if not _plan.is_empty():
		# 读取计划里的完整航线点列
		var _route: PackedVector2Array = _plan.get("route", PackedVector2Array())
		if _route.size() >= 2:
			# A 用鸟真正站住的那个格心,路线起点和画面上的位置严格重合 .
			_route[0] = _pos
			_brain.SetRoute(_route)
		else:
			# 没有环线,例如图边取点失败时,才退回旧的三段式 .
			var _maxBow := BirdViewRect().size.y * 0.22
			_brain.SetSegment(_pos, _plan["mid"], int(_plan["kind"]), _maxBow, _plan["b"])
	birds.append({"node": _bird, "brain": _brain})
	birdsActive += 1


# 测试面板用的入口,立刻飞进一只鸟 .
func DebugSpawnBird() -> String:
	# 面板把十条轨迹全取消时,测试按钮也不许放鸟,自然刷鸟那条已经因为抽不出
	# 航线而不刷,兜底点要是还能刷出一只没航线的鸟,两处行为就不一致了 .
	if BirdShapePool().is_empty():
		return "面板上十条飞行轨迹全取消了，没有能飞的航线"
	if birdsActive >= maxActive and not birds.is_empty():
		# 先从登记表摘掉再还池,每帧推进时遇到空节点也会再减一次计数,不摘会减两次 .
		var _oldest: Dictionary = birds[0]
		birds.remove_at(0)
		ReleaseBird(_oldest)
	BirdSpotsEnsure()
	# 先按正常流程取出生点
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
	# 当前画面尺寸换算到世界像素
	var _view := MapClip.size / CameraZoom
	# 画面中心的世界坐标
	var _center := Vector2(-MapRoot.position.x, -MapRoot.position.y) / CameraZoom \
		+ _view * 0.5
	# 最多试 12 次找一个能站的格
	for _attempt in 12:
		# 中心附近随机取一个世界点
		var _px := _center + Vector2(randf_range(-240.0, 240.0), randf_range(-160.0, 160.0))
		# 随机点所在格子
		var _cell := WORLD_LOGIC.CellAt(_px, MapW, MapH, tile)
		if _cell.x < 0 or not BirdGroundOk(_cell):
			continue
		# 格心世界坐标
		var _pos := WORLD_LOGIC.CellCenter(_cell, MapH, tile)
		return {
			"cell": _cell, "pos": _pos,
			"dir": 1.0 if _center.x >= _pos.x else -1.0,
		}
	return {}


# 从对象池取一只鸟 .
func AcquireBird():
	# 取对象池管理器
	var _pool = Pool()
	if _pool != null:
		# 池子的常驻数量
		var _resident := maxi(BIRD_POOL_FLOOR, maxActive)
		# 池子的上限数量
		var _limit := maxi(BIRD_POOL_FLOOR * 2, _resident * 2)
		if birdPoolSize != _limit:
			birdPoolSize = _limit
			_pool.RegisterFactory(BIRD_POOL_KEY, MakeBirdNode, _resident,
					_resident, poolTtl, _limit)
		# 从池里取一只鸟节点
		var _node := _pool.Acquire(BIRD_POOL_KEY, ObjectsLayer) as Node2D
		if _node != null:
			_node.z_index = BIRD_Z
			return _node
	# 池不可用时直接造一只兜底
	var _fallback := MakeBirdNode() as Node2D
	if _fallback == null:
		return null
	ObjectsLayer.add_child(_fallback)
	return _fallback


# 造一只鸟的表现节点 .
func MakeBirdNode() -> Node:
	# 新建飞鸟表现节点
	var _node := BIRD_FX.new()
	_node.name = "BirdFly"
	# 鸟在天上时压在所有立绘之上,不被树挡住,降落之后要能被挡,那时再降 z .
	_node.z_index = BIRD_Z
	# 飞多久不再由自己定时长决定,走完由鸟执行器报告,所以没有 finished 信号 .
	return _node


# 把一只鸟还回对象池 .
func ReleaseBird(rec: Dictionary) -> void:
	birdsActive = maxi(birdsActive - 1, 0)
	# 取要还池的表现节点
	var _node = rec.get("node")
	rec["node"] = null
	if _node == null or not is_instance_valid(_node):
		return
	_node.set("z_index", BIRD_Z)
	# 取对象池管理器
	var _pool = Pool()
	if _pool != null:
		_pool.Release(BIRD_POOL_KEY, _node)
	else:
		_node.queue_free()


# 释放所有在飞的鸟,清空列表与计数 .
func ReleaseAllBirds() -> void:
	# 逐只把在飞的鸟还池
	for _raw in birds:
		ReleaseBird(_raw)
	birds.clear()
	birdsActive = 0


# 取当前对象池管理器 .
func Pool():
	return poolManager


# 鸟群层给执行器提供的世界侧数据接口 .

# 世界像素转到格子,出界给横纵坐标都为负一的格 .
func BirdCell(pos: Vector2) -> Vector2i:
	return WORLD_LOGIC.CellAt(pos, MapW, MapH, tile)


# 飞着的鸟用哪一层 z .
func BirdFlyZ() -> int:
	return BIRD_Z


# 玩家到鸟的距离,单位格 .
func BirdActorDist(ground: Vector2) -> float:
	# 鸟所在格子
	var _cell := WORLD_LOGIC.CellAt(ground, MapW, MapH, tile)
	if _cell.x < 0 or not WORLD_LOGIC.InBounds(HeroCell, MapW, MapH):
		return 999.0
	return Vector2(_cell - HeroCell).length()


# 最近的敌人到鸟的距离,单位格,敌人指地图上的守卫 .
func BirdEnemyDist(ground: Vector2) -> float:
	# 鸟所在格子
	var _cell := WORLD_LOGIC.CellAt(ground, MapW, MapH, tile)
	if _cell.x < 0:
		return 999.0
	# 目前找到的最近距离,初始给大值
	var _best := 999.0
	# 逐个敌人格比较距离
	for _raw in birdMonsters:
		# 单个敌人所在格
		var _enemy: Vector2i = _raw
		_best = minf(_best, Vector2(_cell - _enemy).length())
	return _best


# 脚下这一点在不在雨区里 .
func BirdInRain(ground: Vector2) -> bool:
	# 读取当前雨区
	var _area := BirdRainArea()
	if _area.is_empty():
		return false
	# 雨区圆心
	var _center: Vector2 = _area["center"]
	return ground.distance_to(_center) <= float(_area["radius"])


# 背对雨区圆心的方向,雨停了或正好在圆心就给 0 .
func BirdRainAway(ground: Vector2) -> Vector2:
	# 读取当前雨区
	var _area := BirdRainArea()
	if _area.is_empty():
		return Vector2.ZERO
	# 雨区圆心
	var _center: Vector2 = _area["center"]
	# 从圆心指向鸟脚点的向量
	var _away := ground - _center
	if _away.length() < 0.01:
		return Vector2.ZERO
	return _away.normalized()


# 背对最近的敌人方向,敌人指地图守卫 .
func BirdThreatAway(ground: Vector2) -> Vector2:
	# 目前找到的最近距离,初始给无穷大
	var _best := INF
	# 最近敌人的世界坐标
	var _threat := Vector2.ZERO
	# 逐个敌人格找最近的
	for _raw in birdMonsters:
		# 单个敌人所在格
		var _enemy: Vector2i = _raw
		# 敌人格心世界坐标
		var _enemyPx := WORLD_LOGIC.CellCenter(_enemy, MapH, tile)
		# 鸟到敌人的距离
		var _dist := ground.distance_to(_enemyPx)
		if _dist < _best:
			_best = _dist
			_threat = _enemyPx
	if _best == INF:
		return Vector2.ZERO
	# 从敌人指向鸟脚点的向量
	var _away := ground - _threat
	if _away.length() < 0.01:
		return Vector2.ZERO
	return _away.normalized()


# 沿 dir 走 cells 格的落点,夹回地图内,别把鸟指挥出图 .
func BirdAwayTarget(ground: Vector2, dir: Vector2, cells: float) -> Vector2:
	# 当前落脚点所在格子
	var _cell := WORLD_LOGIC.CellAt(ground, MapW, MapH, tile)
	if _cell.x < 0:
		_cell = HeroCell
	# 按方向走指定格数得到目标格
	var _target := _cell + Vector2i(roundi(dir.x * cells), roundi(dir.y * cells))
	_target.x = clampi(_target.x, 1, maxi(MapW - 2, 1))
	_target.y = clampi(_target.y, 1, maxi(MapH - 2, 1))
	return WORLD_LOGIC.CellCenter(_target, MapH, tile)


# 地图在世界坐标里的包围盒,鸟的轨迹不许飞出这张图,贴边时执行器会平滑掉头 .
func BirdMapBounds() -> Rect2:
	if map.is_empty() or MapW <= 0 or MapH <= 0:
		return Rect2()
	# 地图四个角的格心世界坐标
	var _corners: Array = [
		WORLD_LOGIC.CellCenter(Vector2i(0, 0), MapH, tile),
		WORLD_LOGIC.CellCenter(Vector2i(MapW - 1, 0), MapH, tile),
		WORLD_LOGIC.CellCenter(Vector2i(0, MapH - 1), MapH, tile),
		WORLD_LOGIC.CellCenter(Vector2i(MapW - 1, MapH - 1), MapH, tile),
	]
	# 包围盒左下角,初始取第一个角
	var _lo: Vector2 = _corners[0]
	# 包围盒右上角,初始取第一个角
	var _hi: Vector2 = _corners[0]
	# 用四个角扩展包围盒
	for _raw in _corners:
		# 单个角点世界坐标
		var _pt: Vector2 = _raw
		_lo = Vector2(minf(_lo.x, _pt.x), minf(_lo.y, _pt.y))
		_hi = Vector2(maxf(_hi.x, _pt.x), maxf(_hi.y, _pt.y))
	return Rect2(_lo, _hi - _lo)


# 这只鸟有没有落在当前画面里 .
func BirdInView(ground: Vector2) -> bool:
	if MapClip == null or MapRoot == null:
		return false
	# 当前画面尺寸换算到世界像素
	var _view := MapClip.size / CameraZoom
	# 当前画面左上角世界坐标
	var _origin := -MapRoot.position / CameraZoom
	return Rect2(_origin, _view).has_point(ground)


# 当前画面在世界坐标里的矩形 .
func BirdViewRect() -> Rect2:
	if MapClip == null or MapRoot == null:
		return Rect2()
	return Rect2(-MapRoot.position / CameraZoom, MapClip.size / CameraZoom)


# 当前视野的中心,单位世界坐标,手画路线的格子原点是这里 .
func BirdViewCenter() -> Vector2:
	return BirdViewRect().get_center()


# 是否已经离开画面,并到达视野外两格的回收线 .
func BirdOutOfView(ground: Vector2) -> bool:
	# 当前画面在世界坐标里的矩形
	var _view := BirdViewRect()
	if _view.size.x <= 0.0 or _view.size.y <= 0.0:
		return false
	return not _view.grow(BirdEdgePx() - BIRD_RELEASE_TOLERANCE).has_point(ground)


# 从近到远一圈圈找落点,返回包含 cell,kind,pos 的字典 .
func BirdLandingNear(ground: Vector2, kinds: Array, maxDist: int) -> Dictionary:
	# 起点所在格子
	var _cell := WORLD_LOGIC.CellAt(ground, MapW, MapH, tile)
	if _cell.x < 0:
		return {}
	# 允许的落点类型列表
	var _allow: Array = kinds
	if _allow.is_empty():
		_allow = ["tree", "rock", "mountain", "ground"]
	# 扫描半径,夹在允许范围内
	var _radius := clampi(maxDist, 1, BIRD_PERCH_SCAN)
	# 由近到远逐圈扫描
	for _ring in range(_radius + 1):
		# 这一圈里找到的落点
		var _found: Array = []
		# 扫这一圈的纵向偏移
		for _dy in range(-_ring, _ring + 1):
			# 扫这一圈的横向偏移
			for _dx in range(-_ring, _ring + 1):
				if _ring > 0 and maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				# 当前探测格
				var _probe := _cell + Vector2i(_dx, _dy)
				# 先查雾,没探索过的格连地形都不用问,扫描快一半 .
				if not FogLayer.IsExplored(_probe) or not BirdGroundOk(_probe):
					continue
				# 检查这一格已登记的落点
				for _raw in birdSpots.get(_probe, []):
					# 单个落点字典
					var _spot: Dictionary = _raw
					if _allow.has(str(_spot["kind"])):
						_found.append(_spot)
				# 懒加载的树格子。森林树格 spec 还没建时，就按 tiles 和树哈希现场算树点，保证还能落在树上。
				var _treeSpot := BirdTreeSpot(_probe)
				if _allow.has("tree") and not _treeSpot.is_empty():
					_found.append(_treeSpot)
				if _allow.has("ground") and _treeSpot.is_empty() and not specs.has(_probe):
					_found.append({"cell": _probe, "kind": "ground",
						"pos": WORLD_LOGIC.CellCenter(_probe, MapH, tile)})
		if not _found.is_empty():
			return _found[randi_range(0, _found.size() - 1)]
	return {}


# 最近的落点有多远,单位格,按切比雪夫圈距计算 .
func BirdPerchDist(ground: Vector2, radius: int) -> float:
	# 起点所在格子
	var _cell := WORLD_LOGIC.CellAt(ground, MapW, MapH, tile)
	if _cell.x < 0:
		return 0.0
	# 扫描半径,夹在允许范围内
	var _limit := clampi(radius, 1, BIRD_PERCH_SCAN)
	# 由近到远逐圈扫描
	for _ring in range(_limit + 1):
		# 扫这一圈的纵向偏移
		for _dy in range(-_ring, _ring + 1):
			# 扫这一圈的横向偏移
			for _dx in range(-_ring, _ring + 1):
				if _ring > 0 and maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				# 当前探测格
				var _probe := _cell + Vector2i(_dx, _dy)
				if not FogLayer.IsExplored(_probe) or not BirdGroundOk(_probe):
					continue
				# 这一格已登记的落点列表
				var _spots: Array = birdSpots.get(_probe, [])
				# 懒树格 spec 可能还没建,有树也算有落点,旧逻辑里 specs 必然有这棵树的规格 .
				if _spots.is_empty() and specs.has(_probe) and not BirdTreeAt(_probe):
					continue
				return maxf(0.2, Vector2(_dx, _dy).length())
	return 0.0


# 停歇的鸟要能被前面的树挡住,按 prop 那套层序算一个等价档位 .
func BirdZForY(feetY: float) -> int:
	# 基础层序档位
	var _rank := 2
	# 2026 年 11 月 11 日分组后,token 表走视图注入的拍平 Callable,直接翻 Objects 只会见到类型组容器 .
	var _kids: Array = orderChildrenCb.call() if orderChildrenCb.is_valid() \
		else (ObjectsLayer.get_children() if ObjectsLayer != null else [])
	# 逐个对象节点累计层序
	for _child in _kids:
		# 池停放中的 token 原地留在层里,不再搬去 Kernel,不参与停歇鸟的挡序计算 .
		if NodePoolService.IsIdle(_child):
			continue
		if _child is Control:
			# 立绘节点
			var _token := _child as Control
			if _token.position.y + _token.size.y < feetY - 0.5:
				_rank += 1
		elif _child is Node2D and _child.has_meta("fishFx"):
			# 鱼群特效节点
			var _fx := _child as Node2D
			if _fx.position.y < feetY - 0.5:
				_rank += 1
	return mini(_rank, BIRD_Z - 1)


# 落点是否合法,必须在图上,且不是水或熔岩,虚空就是出界,已经挡掉了 .
func BirdGroundOk(cell: Vector2i) -> bool:
	if map.is_empty() or not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		return false
	# 这一格的地形类型
	var _terrain := WORLD_LOGIC.TerrainAt(map, cell)
	return _terrain != ADVENTURE_MODEL_DEFINE.WATER and _terrain != ADVENTURE_MODEL_DEFINE.LAVA


# 落点索引只建一次,specs 是格到立绘规格的映射,重铺地图会清空它,见 Reset .
func BirdSpotsEnsure() -> void:
	if birdSpotsReady:
		return
	birdSpotsReady = true
	birdSpots.clear()
	birdGreen.clear()
	birdMonsters.clear()
	# 逐格建立落点索引
	for _rawCell in specs.keys():
		# 当前格
		var _cell: Vector2i = _rawCell
		# 这一格收集到的落点列表
		var _spots: Array = []
		# 逐个检查这一格的立绘规格
		for _raw in specs[_cell]:
			# 单份立绘规格
			var _spec: Dictionary = _raw
			# 这份规格对应的落点类型
			var _kind := BirdSpecKind(_spec)
			if _kind.is_empty():
				continue
			# 立绘尺寸
			var _size: Vector2 = _spec.get("size", Vector2.ZERO)
			# 落点就是立绘自己的落脚点,和物件件取格时写 token.position 用的是同一个公式
			# WorldLogic.ObjectPos 已经算进 type 带来的抬升,底边中心就是鸟的脚,不是格子中心 .
			var _pos: Vector2 = WORLD_LOGIC.ObjectPos(_cell, _size, str(_spec.get("type", "")),
				MapH, tile) + Vector2(_size.x * 0.5, _size.y)
			_spots.append({"cell": _cell, "kind": _kind, "pos": _pos})
			if _kind == "tree":
				birdGreen[_cell] = true
		if not _spots.is_empty():
			birdSpots[_cell] = _spots
	RefreshMonsters()


# 地图上的怪格变了,仓库增删时重算一次 .
func RefreshMonsters() -> void:
	birdMonsters.clear()
	# 遍历物件表找敌人格
	for _rawObj in ObjectsByCell.values():
		# 单个物件数据
		var _obj: Dictionary = _rawObj
		if str(_obj.get("type", "")) == "monster":
			birdMonsters.append(Vector2i(int(_obj.get("x", 0)), int(_obj.get("y", 0))))


# 增量维护威胁格表,2026 年 11 月 15 日,怪每走一格只挪一个格,不再重扫整张物件表 .
func OnMonsterAdded(cell: Vector2i) -> void:
	if not birdMonsters.has(cell):
		birdMonsters.append(cell)


# 当怪物被移除时同步威胁格表 .
func OnMonsterRemoved(cell: Vector2i) -> void:
	birdMonsters.erase(cell)


# 当怪物移动时同步威胁格表 .
func OnMonsterMoved(oldCell: Vector2i, newCell: Vector2i) -> void:
	if oldCell != newCell:
		birdMonsters.erase(oldCell)
	if not birdMonsters.has(newCell):
		birdMonsters.append(newCell)


# 立绘规格到四种落点类型之一的映射 .
func BirdSpecKind(spec: Dictionary) -> String:
	# 物件类型
	var _type := str(spec.get("type", ""))
	if _type == "tree":
		return "tree"
	if _type == "mountain":
		return "mountain"
	if _type == "rock":
		return "rock"
	if _type != "prop":
		return ""
	# prop 的变体名就在贴图文件名上,路径是 art/world/props/<变体>.png,不用再查表 .
	var _variant := str(spec.get("path", "")).get_file().get_basename()
	if _variant.begins_with("tree") or BIRD_BUSH_PROPS.has(_variant):
		return "tree"
	if BIRD_ROCK_PROPS.has(_variant):
		return "rock"
	return ""


# 这格算不算树,已从 specs 建过树点,含树与灌木 prop 的格,或懒树还没建 spec 的森林树格 .
func BirdTreeAt(cell: Vector2i) -> bool:
	return birdGreen.has(cell) or OBJECT_STREAM_LAYER.ForestTreeHash(map, cell) >= 0


# 懒树的树点,按 tiles 和共享树哈希现算,不依赖 specs 已建 .
func BirdTreeSpot(cell: Vector2i) -> Dictionary:
	if birdGreen.has(cell):
		return {}
	if OBJECT_STREAM_LAYER.ForestTreeHash(map, cell) < 0:
		return {}
	return {
		"cell": cell,
		"kind": "tree",
		# 位置与物件件取格时的树 token 底边中心同一套公式,树抬升和立绘尺寸无关 .
		"pos": OBJECT_STREAM_LAYER.TreePerchPos(cell, MapH, tile),
	}


# 读取雨区,直接读雨层 shader 里每帧写进去的面积参数,是世界锚定的圆,不另存一份状态 .
func BirdRainArea() -> Dictionary:
	if rainLayer == null or not rainLayer.visible or MapRoot == null:
		return {}
	# 雨层的着色器材质
	var _material := rainLayer.material as ShaderMaterial
	if _material == null:
		return {}
	# 雨区开关参数
	var _on: Variant = _material.get_shader_parameter("area_on")
	if _on == null or float(_on) <= 0.5:
		return {}
	# 雨区半径参数
	var _radiusRaw: Variant = _material.get_shader_parameter("area_radius")
	if _radiusRaw == null:
		return {}
	# 雨区半径的屏幕像素值
	var _radiusScreen := float(_radiusRaw)
	if _radiusScreen <= 1.0 or _radiusScreen >= 90000.0:
		return {}
	# 雨区圆心参数
	var _centerRaw: Variant = _material.get_shader_parameter("area_center")
	if _centerRaw == null:
		return {}
	# shader 里的面积中心是屏幕坐标,等于根节点位置加世界点乘缩放,这里换回世界坐标 .
	var _centerScreen: Vector2 = _centerRaw
	return {
		"center": (_centerScreen - MapRoot.position) / CameraZoom,
		"radius": _radiusScreen / CameraZoom,
	}


## 出生点,在视野边界即画面矩形外,两格以内的环带里找,优先植被格 .
## 返回包含 cell,pos,dir,plan 的字典 . plan 是关于 A 和 B 与轨迹形状的完整计划,
## 调用方直接用它 SetSegment,不再重新摇一次,重摇会让位置与轨迹不是同一份 .
## 规则如下 .
## 规则要点,只认当前视野边界,边界之外两格刷新,这是 2026 年 11 月 2 日用户确认的行为 .
## UI 不参与任何计算,鸟看得见看不见是轨迹的事,不是按钮列或小地图的事 .
@warning_ignore("shadowed_variable_base_class")
# 取一个鸟出生点,支持自定义轨迹与默认进场线 .
func BirdSpawnPoint(lane: float = 0.0) -> Dictionary:
	if MapClip == null or MapRoot == null or map.is_empty():
		return {}
	# 自定义轨迹和默认进场线一起参与随机,没配就只走默认 .
	# 每条轨迹自己带起点和点列,点列按当前视野矩形换算成比例位置,镜头怎么动都贴着画面同一位置 .
	if not tracks.is_empty():
		# 在自定义轨迹和默认线之间随机抽一项
		var _pick := randi() % (tracks.size() + 1)
		if _pick < tracks.size():
			# 用抽中的自定义轨迹求出生点
			var _custom := CustomTrackSpot(tracks[_pick], lane)
			if not _custom.is_empty():
				return _custom
	# 没抽到自定义轨迹就生成默认飞行计划
	var _plan := BirdFlightPlan(lane)
	if _plan.is_empty():
		return {}
	# 出生点就是 A,也就是进视野的那一端,鸟从 A 出生并沿曲线飞到屏幕中心 .
	# 鸟是在飞,不是落地,出生格允许是水面,熔岩或稀疏地形,只要是图内 .
	var _a: Vector2 = _plan["a"]
	# 出生点所在格子
	var _cell := WORLD_LOGIC.CellAt(_a, MapW, MapH, tile)
	if _cell.x < 0:
		return {}
	# 出生格心世界坐标
	var _pos := WORLD_LOGIC.CellCenter(_cell, MapH, tile)
	# 当前画面在世界坐标里的矩形
	var _view := BirdViewRect()
	if _view.has_point(_pos) or not _view.grow(BirdEdgePx() * 1.5).has_point(_pos):
		return {}
	return {
		"cell": _cell,
		"pos": _pos,
		"dir": float(_plan["dir"]),
		"plan": _plan,
	}


# 把一条自定义轨迹转成出生点和进场路线,坐标是世界坐标 .
func CustomTrackSpot(track: Dictionary, lane: float) -> Dictionary:
	# 当前画面在世界坐标里的矩形
	var _view := BirdViewRect()
	if _view.size.x <= 0.0 or _view.size.y <= 0.0:
		return {}
	# 把轨迹点列换算到世界坐标
	var _points := TrackWorldPoints(track, _view)
	if _points.size() < 2:
		return {}
	# 地图包围盒,用来挡住出图的起点
	var _bounds := BirdMapBounds()
	if _bounds.size.x > 0.0 and _bounds.size.y > 0.0 and not _bounds.grow(1.0).has_point(_points[0]):
		return {}
	# 按车道给纵向偏移
	var _laneShift := lane * tile.y * 2.0
	if absf(_laneShift) > 0.0:
		# 存放平移后的点列
		var _shifted := PackedVector2Array()
		# 逐点做纵向平移
		for _point in _points:
			_shifted.append(_point + Vector2(0.0, _laneShift))
		_points = _shifted
	# 按起点到第二点的横向走向定朝向
	var _dir := 1.0 if _points[1].x >= _points[0].x else -1.0
	return {
		"cell": WORLD_LOGIC.CellAt(_points[0], MapW, MapH, tile),
		"pos": _points[0],
		"dir": _dir,
		"plan": {"route": _points},
	}


# 把轨迹点列转成世界坐标点列 .
func TrackWorldPoints(track: Dictionary, view: Rect2) -> PackedVector2Array:
	# 读取原始点列
	var _rawPoints: Variant = track.get("points", [])
	if not (_rawPoints is Array):
		return PackedVector2Array()
	# 换算后的世界坐标点列
	var _points := PackedVector2Array()
	# 逐条处理原始点
	for _raw in _rawPoints:
		if not (_raw is Array) or (_raw as Array).size() < 2:
			continue
		# 单个原始点,横纵坐标按比例记
		var _pair: Array = _raw
		_points.append(Vector2(
			view.position.x + float(_pair[0]) * view.size.x,
			view.position.y + float(_pair[1]) * view.size.y))
	if _points.size() < 2:
		return PackedVector2Array()
	if str(track.get("mode", "polyline")) == "curve":
		# 曲线平滑强度,夹在 0 到 1 之间
		var _curve := clampf(float(track.get("curve", 0.5)), 0.0, 1.0)
		# 走曲线模式时平滑点列
		var _smoothed: PackedVector2Array = PATH_TASK.SmoothPath(_points, _curve)
		if _smoothed.size() >= 2:
			return _smoothed
	return _points


# 清洗配置里的轨迹表,只保留点列至少两个点的条目,其余原样带过来 .
func AsTrackList(value: Variant) -> Array:
	# 清洗后保留的轨迹列表
	var _out: Array = []
	if not (value is Array):
		return _out
	# 逐条检查配置里的轨迹
	for _raw in value:
		if not (_raw is Dictionary):
			continue
		# 这条轨迹的点列
		var _points: Variant = (_raw as Dictionary).get("points", [])
		if _points is Array and (_points as Array).size() >= 2:
			_out.append(_raw)
	return _out


# 出生时由世界侧给的落脚点与朝向,用来决定进场高度和从哪一侧进来 .
func SetHeroAnchor(ground: Vector2, facing: int) -> void:
	heroGround = ground
	HeroFacing = facing


# 编辑器可调的全局航速倍率 .
func SetSpeedScale(value: float) -> void:
	BIRD_BRAIN.SpeedScale = value


# 生成飞行计划,进度点 A,B,P2,P4,环参数和整条路线都在触发那一刻取一次,之后镜头再动也不重算 .
func BirdFlightPlan(lane: float = 0.0) -> Dictionary:
	# 当前画面在世界坐标里的矩形
	var _view := BirdViewRect()
	if _view.size.x <= 0.0 or _view.size.y <= 0.0:
		return {}
	# 视野外两格的世界像素宽度
	var _pad := BirdEdgePx()
	# 当前画面中心
	var _center := _view.get_center()
	# 按车道给纵向偏移
	var _laneShift := lane * tile.y * 2.0
	# 进场高度,优先取角色落脚点的高度
	var _aimY := clampf(heroGround.y + _laneShift, _view.position.y + _pad, _view.end.y - _pad)
	if heroGround == Vector2.ZERO:
		_aimY = clampf(_center.y + _laneShift, _view.position.y + _pad, _view.end.y - _pad)
	# 航线中段高度,按画面中心加车道偏移
	var _midY := clampf(_center.y + _laneShift, _view.position.y + _pad, _view.end.y - _pad)
	# 画面左边界外两格的起点
	var _leftEdge := Vector2(_view.position.x - _pad, _aimY)
	# 画面右边界外两格的终点
	var _rightEdge := Vector2(_view.end.x + _pad, _aimY)
	# A 和 B 必须在图内,出图的那一头夹回图的包围盒,否则整段会被地图边界裁掉 .
	var _bounds := BirdMapBounds()
	if _bounds.size.x > 0.0 and _bounds.size.y > 0.0:
		# 地图包围盒向内收半格带宽
		var _inset := _bounds.grow(-_pad * 0.5)
		_leftEdge.x = maxf(_leftEdge.x, _inset.position.x)
		_rightEdge.x = minf(_rightEdge.x, _inset.end.x)
		_aimY = clampf(_aimY, _inset.position.y, _inset.end.y)
		_midY = clampf(_midY, _inset.position.y, _inset.end.y)
		_leftEdge.y = _aimY
		_rightEdge.y = _aimY
		_center.x = clampf(_center.x, _inset.position.x, _inset.end.x)
	# 航线中段控制点
	var _mid := Vector2(_center.x, _midY)
	# 先按角色朝向选一侧,地图贴边导致这一侧的 A 被夹进画面或出图时,换另一侧再试 .
	# 不能直接回退到屏内兜底点,那会让玩家看到鸟凭空出现在画面中央 .
	var _fromLeft := HeroFacing <= 0
	# 先试角色朝向那一侧,不行再换边
	for _wantLeft in [_fromLeft, not _fromLeft]:
		# 这一侧尝试的起点
		var _a := _leftEdge if bool(_wantLeft) else _rightEdge
		# 这一侧尝试的终点
		var _b := _rightEdge if bool(_wantLeft) else _leftEdge
		# 起点所在格子,用来判定是否在图内
		var _cell := WORLD_LOGIC.CellAt(_a, MapW, MapH, tile)
		if _cell.x < 0 or _view.has_point(_a) or not _view.grow(_pad * 1.5).has_point(_a):
			continue
		# 尝试用起点和终点生成航线
		var _built := BirdBuildRoute(_a, _b, _view, _pad)
		if not _built.is_empty():
			_built["mid"] = _mid
			_built["dir"] = 1.0 if bool(_wantLeft) else -1.0
			return _built
	return {}


# A 到 B 这一趟的航线抽奖,只从面板勾剩的那些轨迹里抽 . 共十条,等于 7 种滑行加小水滴环与大椭圆环再加收小盘旋 . 7 种滑行是直飞,长弧,短弧,S 形,双弯,大弯掠过,短跳 .
func BirdBuildRoute(a: Vector2, b: Vector2, view: Rect2, pad: float) -> Dictionary:
	if (b - a).length() < tile.x:
		return {}
	# 从可用轨迹里抽一种
	var _id := BirdShapeRoll()
	if _id.is_empty():
		return {}
	# 把 A 到 B 按五个阶段切分,P2 在五分之二处,P4 在五分之四处,环落在 P2 到 P4 之间,两端切线沿 A 到 B 顺接 .
	var _p2 := a + (b - a) * 0.4
	# 航线上的第四进度点,在五分之四处
	var _p4 := a + (b - a) * 0.8
	# 环所在弦段长度
	var _chord := (_p4 - _p2).length()
	# 轨迹形状编号
	var _kind: int
	# 生成出来的航线点列
	var _route: PackedVector2Array
	# 环或盘旋的圈数
	var _turns := 0
	# 环的横向半径
	var _rx := 0.0
	# 环的纵向半径
	var _ry := 0.0
	# 环的类型名
	var _loopType := ""
	if BIRD_PATH.SHAPE_IDS.has(_id):
		# 七种滑行,A 到 B 整段一条曲线,中间不停 .
		_kind = int(BIRD_PATH.SHAPE_IDS[_id])
		# 七种滑行直接按两端点生成曲线
		var _built: Dictionary = BIRD_PATH.BuildBetween(_kind, a, b, view.size.y * 0.22)
		_route = _built["points"]
	elif _id == BIRD_PATH.LOOP_BIG_ID:
		# 大盘旋,图里那种撑满视野的大椭圆 .
		_kind = BIRD_PATH.KIND_ORBIT
		_loopType = "big"
		_turns = randi_range(1, 3)
		# 弦段一半长度
		var _half := _chord * 0.5
		# 环的中心横坐标
		var _centerX := (_p2.x + _p4.x) * 0.5
		# 环中心到左右两侧可用边界的较小余量
		var _sideRoom := minf(_centerX - (view.position.x + pad),
			(view.end.x - pad) - _centerX)
		# 大盘旋横向半径下限,至少过两端点
		var _rxMin := maxf(_half * 1.02, view.size.x * BIG_LOOP_RX_MIN)
		# 大盘旋横向半径上限,受视野与两侧余量限制
		var _rxMax := minf(view.size.x * BIG_LOOP_RX_MAX, _sideRoom)
		_rxMax = maxf(_rxMax, _rxMin)
		_rx = randf_range(_rxMin, _rxMax)
		# 半弦长占横半径的比例
		var _ratio := clampf(_half / _rx, -1.0, 1.0)
		# 椭圆在弦端点处的纵向抬升比例
		var _lift := sqrt(maxf(1.0 - _ratio * _ratio, 0.0))
		# 弦段上方到画面上边界的余量
		var _topRoom := maxf(_p2.y - (view.position.y + pad), 1.0)
		# 弦段下方到画面下边界的余量
		var _bottomRoom := maxf((view.end.y - pad) - _p2.y, 1.0)
		# 由上方余量反推的纵半径上限
		var _topCap := _topRoom / maxf(_lift + 1.0, 0.001)
		# 由下方余量反推的纵半径上限
		var _bottomCap := 1.0e9
		if _lift < 0.999:
			_bottomCap = _bottomRoom / maxf(1.0 - _lift, 0.001)
		# 综合三者的纵半径上限
		var _ryCap := minf(view.size.y * BIG_LOOP_RY_MAX, minf(_topCap, _bottomCap))
		# 纵半径下限,不超过上限
		var _ryMin := minf(view.size.y * BIG_LOOP_RY_MIN, _ryCap)
		_ry = randf_range(_ryMin, _ryCap)
		_route = BIRD_PATH.BuildOvalLoopRoute(a, _p2, _p4, b, _turns, _rx, _ry)
	else:
		# 小水滴环与收小盘旋,同一条弦和同一套尺寸,只是一个绕圈一个往里卷 .
		var _spiral := _id == BIRD_PATH.SPIRAL_ID
		_kind = BIRD_PATH.KIND_SPIRAL if _spiral else BIRD_PATH.KIND_ORBIT
		_loopType = "spiral" if _spiral else "small"
		# 往里卷至少要两圈才看得出在收,小水滴环保持原来的 1 到 3 圈 .
		_turns = randi_range(2, 3) if _spiral else randi_range(1, 3)
		# 小环尺寸倍率
		var _sizeMul := randf_range(SMALL_LOOP_SIZE_MIN, SMALL_LOOP_SIZE_MAX)
		_rx = _chord * 0.22 * _sizeMul
		_ry = view.size.y * 0.16 * _sizeMul
		# 环顶是 P2 上方两倍 ry 的高度,给画面上沿留出 pad,贴顶时把环压扁,别拱出屏幕 .
		var _available := maxf(_p2.y - (view.position.y + pad), 1.0)
		_ry = minf(_ry, _available * 0.45)
		if _spiral:
			_route = BIRD_PATH.BuildSpiralLoopRoute(a, _p2, _p4, b, _turns, _rx, _ry)
		else:
			_route = BIRD_PATH.BuildLoopRoute(a, _p2, _p4, b, _turns, _rx, _ry)
	return {"a": a, "b": b, "p2": _p2, "p4": _p4, "turns": _turns,
		"loopRx": _rx, "loopRy": _ry, "kind": _kind, "loopType": _loopType,
		"route": _route, "styleId": _id}


# 面板勾剩的轨迹 id 列表,只保留本件认识的 id,认识不上的 id 例如手改过 JSON 的直接跳过 .
func BirdShapePool() -> Array:
	# 本件认识的可用轨迹 id 列表
	var _usable: Array = []
	# 逐条检查面板勾选的轨迹 id
	for _rawId in shapeIds:
		# 单条轨迹 id
		var _id := str(_rawId)
		if BIRD_PATH.SHAPE_IDS.has(_id) or BIRD_PATH.LOOP_IDS.has(_id):
			_usable.append(_id)
	return _usable


# 从可用轨迹里随机抽一条 id .
func BirdShapeRoll() -> String:
	# 取可用轨迹列表
	var _usable := BirdShapePool()
	if _usable.is_empty():
		return ""
	return str(_usable[randi() % _usable.size()])


# 续飞,用户 2026 年 11 月 3 日选 B 的方案,鸟想收工却还在画面里时,以它当前站的点为新起点 A, B 取对侧画面边外两格,重摇一条和出生同样式的完整航线,在此起飞 .
func BirdRelaunchPlan(from: Vector2) -> Dictionary:
	# 当前画面在世界坐标里的矩形
	var _view := BirdViewRect()
	if _view.size.x <= 0.0 or _view.size.y <= 0.0:
		return {}
	# 视野外两格的世界像素宽度
	var _pad := BirdEdgePx()
	# 默认用当前画面作为可用范围
	var _inset := _view
	# 地图包围盒,用来挡住出图的终点
	var _bounds := BirdMapBounds()
	if _bounds.size.x > 0.0 and _bounds.size.y > 0.0:
		_inset = _bounds.grow(-_pad * 0.5)
	# 续飞不改变高度,出场点 y 就用鸟当前这一条水平线,只在夹回图内时收一次 .
	var _aimY := clampf(clampf(from.y, _view.position.y + _pad, _view.end.y - _pad),
		_inset.position.y, _inset.end.y)
	# 在画面左半边就往右穿,右半边就往左穿,横穿画面后从另一侧出去 .
	var _toRight := from.x <= _view.get_center().x
	# 先试横穿方向那一侧,不行再换边
	for _wantRight in [_toRight, not _toRight]:
		# 终点横坐标,取对侧画面边外两格
		var _bx := _view.end.x + _pad if bool(_wantRight) else _view.position.x - _pad
		_bx = minf(_bx, _inset.end.x) if bool(_wantRight) else maxf(_bx, _inset.position.x)
		# 终点世界坐标
		var _b := Vector2(_bx, _aimY)
		if _view.has_point(_b) or not _view.grow(_pad * 1.5).has_point(_b):
			continue
		# 尝试用当前点和终点生成续飞航线
		var _built := BirdBuildRoute(from, _b, _view, _pad)
		if not _built.is_empty():
			return _built
	return {}


# 视野外两格折算成世界像素,一格的正交步长约 98,等距 tile 为 176 x 88 .
func BirdEdgePx() -> float:
	if birdEdgeCache < 0.0:
		birdEdgeCache = Vector2(tile.x * 0.5, tile.y * 0.5).length() * BIRD_EDGE_CELLS
	return birdEdgeCache


# 从这个格朝视野中心飞,前一段是不是都在图内,至少要有半个屏的路在图内 .
func BirdReachView(cell: Vector2i, center: Vector2) -> bool:
	# 起点格心世界坐标
	var _start := WORLD_LOGIC.CellCenter(cell, MapH, tile)
	# 从起点指向视野中心的向量
	var _to := center - _start
	if _to.length() < 1.0:
		return false
	# 指向视野中心的单位方向
	var _dir := _to.normalized()
	# 一格的正交步长
	var _step := Vector2(tile.x * 0.5, tile.y * 0.5).length()
	# 当前已沿方向走出的距离
	var _reach := 0.0
	while _reach < minf(_to.length(), _step * 8.0):
		_reach += _step
		if int(WORLD_LOGIC.CellAt(_start + _dir * _reach, MapW, MapH, tile).x) < 0:
			return false
	return true
