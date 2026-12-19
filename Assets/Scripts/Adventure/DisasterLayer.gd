extends Node2D

# 灾害层,负责天灾触发与落灾,包括地震/雷击/火山/台风,还管台风环流飞行与龙卷风 token,雷击压暗,地震碎石与塌房,台风垃圾落地结算,以及台风屏幕风柱画面 .

@warning_ignore("shadowed_global_identifier")
# 预加载世界逻辑脚本 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
@warning_ignore("shadowed_global_identifier")
# 预加载冒险模型定义脚本 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

# 天灾测试按钮,以玩家格为中心,切比雪夫半径几格的区域一次塌成山岩 .
const DISASTER_TEST_RADIUS := 3
# 雷击后被打到的东西压成这个颜色,视图灌给物件件的也是同一份 .
const SCORCHED_TINT := Color(0.40, 0.38, 0.36)
# 台风从起风到落地持续多少游戏小时,默认昼夜下 1 游戏小时约现实 15 秒,2 小时约 30 秒 .
const TYPHOON_DURATION_HOURS := 2.0
# 能被台风卷上天的 prop,树和灌木 .
const WIND_LIFT_PROPS := ["bushClump", "bushCluster", "shrubs"]
# 地震会震塌的建筑 prop,城堡 town 单独判断 .
const QUAKE_FALL_PROPS := ["cottage", "inn", "pavilion", "temple", "tower",
	"watchtower", "paifang", "shrine"]
# 一格斜向的世界像素长度 .
const CELL_DIAGONAL := 98.39
# 龙卷风柱的世界高度,台风 shader 的 height 参数取 900 乘镜头缩放 .
const TYPHOON_COLUMN_HEIGHT := 900.0

# 场景引用与依赖,由 setup 传入,不在内部查找视图 .
var ObjectsLayer: Node2D = null
# 对象池管理器,用来取还飞行物件的 token .
var poolManager = null
# 物件件实例,specs 和 cell tokens 是活引用,散落/落地/池键/挂装/取还格都直接调用它 .
var ObjectStream = null
# 迷雾件,台风卷走 rock 类物件时调用 unmark rock cell 清掉标记 .
var FogLayer = null
# 台风屏幕风柱 Typhoon 节点,shader 画的龙卷风,位置和强度每渲染拍写一次 .
var typhoonRect: ColorRect = null
# 镜头缩放 .
var CameraZoom := 0.50
# 单个地格的世界像素尺寸 .
var tile := Vector2(176.0, 88.0)
# 视图注入的 Callable,名字与原视图成员或函数同名,调用方只多 .call() .
var gameHours: Callable
# 英雄当前所在格,由视图提供 .
var HeroCell: Callable
# 当前是否显示移动范围 .
var RangeActive: Callable
# 重排地图物件的绘制顺序 .
var resort: Callable
# 局部修补小地图底图 .
var patchMinimap: Callable
# 刷新小地图显示 .
var updateMinimap: Callable
# 显示选中格信息 .
var showCellInfo: Callable
# 设置顶部提示文字 .
var setHint: Callable
# 关闭移动范围 .
var closeMoveRange: Callable

# 地图数据,每次装载时由 configure map 传入 .
var map: Dictionary = {}
# 地图宽度,单位格 .
var MapW := 64
# 地图高度,单位格 .
var MapH := 64
# 地图根节点 .
var MapRoot: Node2D = null
# 地图裁剪容器 .
var MapClip: Control = null
# 格到原始物件数据的映射,视图持有所有权,装载和格信息在读写,灾害增删按原逻辑直接改 .
var ObjectsByCell: Dictionary = {}
# 格到封路偏移数组的映射,视图持有所有权,寻路在读写,灾害清道和卷走按原逻辑直接改 .
var gridFootprints: Dictionary = {}
# 物件仓库,增删改走它,别直接改上面两张表,否则信号不响,视图不刷新 .
var store = null
# 格到台风垃圾条目的映射,视图持有所有权,本件落地时写入,物件件进视野时复现 .
var debris: Dictionary = {}
# 地表类型图,视图持有所有权,小地图在用 .
var typeImage: Image = null
# 地表类型贴图,帧末统一上传 .
var typeTexture: ImageTexture = null
# 地表类型图有改动时等帧末统一上传一次,帧中间上传会让驱动等上一帧绘制跑完 .
var typeDirty := false
# 可走性版本号。网格实心状态每改一次就加 1。
var GridRev := 0
# 寻路网格,由 bind walkability 在构建网格末尾补挂 .
var grid: AStarGrid2D = null
# 传送门配对表,寻路时作为门通道使用 .
var GatePairs: Array = []

# 以下成员与 WorldView 原名一一对应,搬来未改,数据归本件,雷击过的格子会让立绘压暗,重进视野时也保持暗色,物件件拿的是同一份引用 .
var scorched: Dictionary = {}
# 生效中的天灾,台风有持续期,每项带着被卷上天的物件清单,物件逐帧在后台算位置 .
var disasters: Array = []
# 龙卷风屏幕层的淡入淡出值,范围 0 到 1,以及最后一次投影到的屏幕中心 .
var typhoonFade := 0.0
# 台风屏幕风柱当前投影到的屏幕中心 .
var typhoonVisualCenter := Vector2.ZERO
# 最后天灾中心 .
var lastDisasterCenter := Vector2i.ZERO
# 最后一次天灾的半径 .
var lastDisasterRadius := DISASTER_TEST_RADIUS
# 拆件标记,teardown 后 update 和 expire 与 visual 全部静默,触发直接早退 .
var tornDown := false


# 依赖显式传入,替代原 WorldView 的 onready 引用和转发壳,objects layer 节点是台风飞行 token 的挂载父层,pool manager 节点是 PoolMgr.Instance,object stream 节点是物件件实例,fog layer 节点是迷雾层实例,typhoon 节点是台风屏幕风柱,tile 与 camera zoom 是地格尺寸和镜头缩放,game hours 由视图计算,hero cell 取英雄当前格,range active 判断范围是否激活,resort 与 patch minimap 和 update minimap 以及 show cell info 和 set hint 和 close move range 都是视图同名原件,patch minimap 只吃受灾格并局部改小地图底图 .
func Setup(objectsLayerNode: Node2D, poolManager, objectStreamNode, fogLayerNode,
		typhoonNode: ColorRect, tile: Vector2, cameraZoom: float,
		gameHours: Callable, heroCell: Callable, rangeActive: Callable,
		resort: Callable, patchMinimap: Callable, updateMinimap: Callable,
		showCellInfo: Callable, setHint: Callable, closeMoveRange: Callable) -> void:
	# 保存场景节点引用 .
	ObjectsLayer = objectsLayerNode
	self.poolManager = poolManager
	ObjectStream = objectStreamNode
	FogLayer = fogLayerNode
	typhoonRect = typhoonNode
	# 保存地格尺寸与镜头缩放 .
	self.tile = tile
	self.CameraZoom = cameraZoom
	# 保存视图注入的查询与操作回调 .
	self.gameHours = gameHours
	self.HeroCell = heroCell
	self.RangeActive = rangeActive
	self.resort = resort
	self.patchMinimap = patchMinimap
	self.updateMinimap = updateMinimap
	self.showCellInfo = showCellInfo
	self.setHint = setHint
	self.closeMoveRange = closeMoveRange


# 世界滚轮缩放,龙卷风屏幕投影与柱高按新缩放走,下一帧重算 .
func SetCameraZoom(zoom: float) -> void:
	CameraZoom = zoom


# 每次装载新地图时调用,对应原 WorldView.LoadWorld 里 object stream 的 ConfigureMap 之前那步,地图数据与共享登记按引用灌进来 .
func ConfigureMap(mapData: Dictionary, mapW: int, mapH: int,
		mapRootNode: Node2D, mapClipNode: Control,
		objectsByCell: Dictionary, gridFootprints: Dictionary, debris: Dictionary,
		typeImage: Image, typeTexture: ImageTexture, store = null) -> void:
	# 保存地图数据和尺寸 .
	map = mapData
	self.MapW = mapW
	self.MapH = mapH
	MapRoot = mapRootNode
	MapClip = mapClipNode
	# 保存物件表,封路表,仓库,垃圾表和地表类型图 .
	self.ObjectsByCell = objectsByCell
	self.gridFootprints = gridFootprints
	self.store = store
	self.debris = debris
	self.typeImage = typeImage
	self.typeTexture = typeTexture
	# 地表类型图整张上传排在帧末,帧中间改一张正在被地面 shader 采样的贴图,
	# 驱动会等上一帧绘制跑完,实测同一句调用帧中间 300ms,帧之间 0.1ms .
	if not RenderingServer.is_connected("frame_post_draw", FlushTypeTexture):
		RenderingServer.connect("frame_post_draw", FlushTypeTexture)


# 寻路数据补挂,原视图成员直读改为显式注入,必须在视图 build grid staged 里 gate pairs 取好之后调用,gate pairs 是整组重赋值不是原地改,configure map 时早绑会拿到空数组 .
func BindWalkability(grid: AStarGrid2D, gatePairs: Array) -> void:
	self.grid = grid
	self.GatePairs = gatePairs


# 只读和复位访问器,雷击压暗登记是活引用,视图转灌给物件件 configure map,挂 token 时按格压暗 .
func Scorched() -> Dictionary:
	return scorched


# 正在生效的天灾引用数组。视图加了同名转发，aftermath，时钟，可搬物件和台风镜头都从视图这边取。
func Disasters() -> Array:
	return disasters


# 地图装载复位,原 WorldView.BuildObjectsStaged 里清空 scorched 和 disasters 两行原样搬来,只清登记不还飞行 token,原行为如此,每场景只装载一次,装载期不会有飞行件 .
func ResetForMap() -> void:
	scorched.clear()
	disasters.clear()


# 拆件,飞行中的台风物件全部还池,先 kill tween,然后清空自有登记 .
func Teardown() -> void:
	tornDown = true
	# 逐个处理生效中的天灾 .
	for _rawDisaster in disasters:
		# 当前天灾字典 .
		var _disaster: Dictionary = _rawDisaster
		# 把被卷上天的每件东西还池 .
		for _rawItem in _disaster["items"]:
			# 当前飞行物件字典 .
			var _item: Dictionary = _rawItem
			ReleaseTornadoToken(_item)
	# 清空天灾与焦土登记 .
	disasters.clear()
	scorched.clear()
	typhoonFade = 0.0
	typhoonVisualCenter = Vector2.ZERO
	# 收起台风屏幕风柱 .
	if typhoonRect != null:
		typhoonRect.visible = false
	map = {}
	# 清空地图引用和共享登记 .
	MapRoot = null
	MapClip = null
	ObjectsByCell = {}
	gridFootprints = {}
	store = null
	debris = {}
	typeImage = null
	typeTexture = null
	typeDirty = false
	# 断开帧末上传回调 .
	if RenderingServer.is_connected("frame_post_draw", FlushTypeTexture):
		RenderingServer.disconnect("frame_post_draw", FlushTypeTexture)
	grid = null
	GatePairs = []
	ObjectStream = null
	FogLayer = null


# 落灾入口,原 WorldView 的 trigger disaster at,装载守卫留在视图壳,center 是落点,测试按钮打玩家脚下,运行时用排班挑出来的随机格 .
func TriggerDisasterAt(kind: StringName, center: Vector2i, radius: int,
		durationHours := 0.0) -> void:
	# 已拆件时直接忽略落灾请求 .
	if tornDown:
		return
	lastDisasterCenter = center
	lastDisasterRadius = radius
	# 按天灾类型分派具体处理 .
	match kind:
		# 台风,持续一段时间并卷起能卷的东西 .
		&"typhoon":
			DisasterTyphoon(center, radius,
				durationHours if durationHours > 0.0 else TYPHOON_DURATION_HOURS)
		# 雷击只添加陆地焦痕视觉效果 .
		&"thunder":
			DisasterThunder(center)
			return
		# 火山,按不规则团块换熔岩地表 .
		&"volcano":
			DisasterScar(DisasterBlob(center, radius, 1.0), ADVENTURE_MODEL_DEFINE.LAVA,
				true, "火山", false, false)
		# 其余类型按地震处理 .
		_:
			DisasterScar(DisasterCells(center, radius), ADVENTURE_MODEL_DEFINE.RUIN,
				true, "地震", false, true, true)
	# 可走性变了，版本号加一。
	GridRev += 1


# 地震是整片塌,火山和雷击不是,以落点为中心长成一团边缘破碎的形状,每个方向的半径各自抖动,最后只留和中心连得上的部分,不会散成孤岛 .
func DisasterBlob(center: Vector2i, radius: int, ring: float) -> Dictionary:
	# 随机种子,让每次灾害形状不同 .
	var _seed := randi()
	# 先收集所有候选格 .
	var _raw: Dictionary = {}
	# 逐行遍历落点周围的方形范围 .
	for _dy in range(-radius, radius + 1):
		# 逐列遍历落点周围的方形范围 .
		for _dx in range(-radius, radius + 1):
			# 当前候选格坐标 .
			var _cell := center + Vector2i(_dx, _dy)
			if not WORLD_LOGIC.InBounds(_cell, MapW, MapH):
				continue
			# 按半径换算到中心的切比雪夫距离 .
			var _d := float(maxi(absi(_dx), absi(_dy))) / float(maxi(radius, 1))
			# 取当前格的稳定噪声值 .
			var _n := CellNoise(_cell, _seed)
			if _d <= ring * (0.62 + 0.55 * _n):
				_raw[_cell] = true
	# 从落点开始做连通保留,先保留中心 .
	var _keep: Dictionary = {center: true}
	# 待扩展的边界格队列 .
	var _frontier: Array = [center]
	while not _frontier.is_empty():
		# 取一个待扩展的格 .
		var _here: Vector2i = _frontier.pop_back()
		# 尝试四个正交方向的邻格 .
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			# 邻格坐标 .
			var _next: Vector2i = _here + _dir
			if _raw.has(_next) and not _keep.has(_next):
				_keep[_next] = true
				_frontier.append(_next)
	return _keep


# 按格坐标和种子算一个 0 到 1 的稳定噪声值 .
func CellNoise(cell: Vector2i, seed: int) -> float:
	# 用格坐标和种子混合出整数哈希 .
	var _h: int = cell.x * 374761393 + cell.y * 668265263 + seed * 1442695041
	_h = (_h ^ (_h >> 13)) * 1274126177
	return float(absi(_h) % 10000) / 10000.0


# 卡帧记录器分段打点,临时诊断用,记录器没挂上就直接返回 .
func Pw(label: String) -> void:
	# 取卡帧记录器,没挂就跳过打点 .
	var _perf: Variant = Kernel.Perf
	if _perf == null:
		return
	_perf.call("Lap", label)


# 雷击只标记陆地焦痕，地形和寻路数据保持原样。
func DisasterThunder(center: Vector2i) -> void:
	# 以落点为中心生成 2 格半径的焦痕团块。
	var _doomed := DisasterBlob(center, 2, 1.0)
	# 水域保留原来的地形和纹理。
	for rawCell in _doomed.keys():
		var cell: Vector2i = rawCell
		if WORLD_LOGIC.TerrainAt(map, cell) == ADVENTURE_MODEL_DEFINE.WATER:
			_doomed.erase(cell)
	if _doomed.is_empty():
		return
	DarkenObjects(_doomed)
	setHint.call("雷击：%d 格留下焦痕" % _doomed.size())


# 换地表,物件留着 .
func DisasterScar(doomed: Dictionary, terrainId: int, block: bool, label: String,
		darken: bool, rubble: bool, keepLane := false) -> void:
	if doomed.is_empty():
		return
	Pw("灾:换地表")
	ScarTerrain(doomed, terrainId)
	# 地震封路时用来保留的通道集合 .
	var _lane: Dictionary = {}
	if block and keepLane:
		Pw("灾:通道")
		_lane = QuakeLane(lastDisasterCenter, doomed, lastDisasterRadius)
	if rubble:
		# 碎石散落交给物件件处理,灾心是本件状态,直接调用不再经视图壳 .
		Pw("灾:碎石与塌楼")
		ObjectStream.ScatterDebris(doomed, _lane, lastDisasterCenter)
		CollapseBuildings(doomed)
	if darken:
		Pw("灾:压暗")
		DarkenObjects(doomed)
	if block:
		Pw("灾:封路")
		# 逐格封路,跳过要保留的通道 .
		for _rawCell in doomed.keys():
			if _lane.has(_rawCell):
				continue
			# 把非通道格设为实心,挡住寻路 .
			grid.set_point_solid(_rawCell, true)
		if keepLane:
			ClearLane(_lane)
		EnsureDisasterExit(doomed)
	# 刷视图,重排物件并刷新信息和提示 .
	resort.call()
	if RangeActive.call():
		closeMoveRange.call()
	patchMinimap.call(doomed.keys())
	updateMinimap.call()
	showCellInfo.call(HeroCell.call())
	setHint.call("%s：%d 格变成%s" % [label, doomed.size(), TerrainName(terrainId)])


# 地震封路时必留一条穿过去的通道,从落点沿四个方向之一贯穿整片震区 .
func QuakeLane(center: Vector2i, doomed: Dictionary, radius: int) -> Dictionary:
	# 四个可选的贯穿方向,包含斜向 .
	var _dirs := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]
	# 随机选一个方向 .
	var _dir: Vector2i = _dirs[randi_range(0, _dirs.size() - 1)]
	# 要保留的通道格集合 .
	var _lane: Dictionary = {}
	# 沿选定方向从负半径扫到正半径 .
	for _step in range(-radius, radius + 1):
		# 当前通道格坐标 .
		var _cell := center + _dir * _step
		if doomed.has(_cell):
			_lane[_cell] = true
	return _lane


# 通道上的石头一并清掉,包括这次撒的,上次震剩下的,地图原本的,保证真能走过去 .
func ClearLane(lane: Dictionary) -> void:
	# 逐个清理通道格上的障碍 .
	for _rawCell in lane.keys():
		# 当前通道格坐标 .
		var _cell: Vector2i = _rawCell
		if WORLD_LOGIC.TerrainAt(map, _cell) == ADVENTURE_MODEL_DEFINE.WATER:
			continue
		grid.set_point_solid(_cell, false)
		# 取格上的物件数据 .
		var _obj: Dictionary = ObjectsByCell.get(_cell, {})
		if _obj.is_empty() or str(_obj.get("type", "")) != "rock":
			continue
		if store != null:
			store.RemoveAt(_cell)
		else:
			# 没有仓库时直接改地图物件表和物件件侧的表 .
			var _objects: Array = map.get("objects", [])
			_objects.erase(_obj)
			ObjectsByCell.erase(_cell)
			gridFootprints.erase(_cell)
			ObjectStream.Specs().erase(_cell)
			ObjectStream.ReleaseCell(_cell)


# 恢复或添加陆地焦痕，使用地表贴图的绿色通道保存视觉标记。
func MarkScorchedCell(cell: Vector2i) -> void:
	if not WORLD_LOGIC.InBounds(cell, MapW, MapH) or WORLD_LOGIC.TerrainAt(map, cell) == ADVENTURE_MODEL_DEFINE.WATER:
		return
	scorched[cell] = true
	if typeImage != null:
		var pixel := typeImage.get_pixelv(cell)
		pixel.g = 1.0
		typeImage.set_pixelv(cell, pixel)
		if typeTexture != null:
			typeDirty = true


# 雷击过的地方,立绘压成暗色,但都留在原位 .
func DarkenObjects(doomed: Dictionary) -> void:
	# 压暗颜色,后面会叠上原来的透明度 .
	var _tinted := Color(SCORCHED_TINT.r, SCORCHED_TINT.g, SCORCHED_TINT.b)
	# 逐个处理受灾格 .
	for _rawCell in doomed.keys():
		# 当前受灾格坐标 .
		var _cell: Vector2i = _rawCell
		MarkScorchedCell(_cell)
		# 遍历格上挂着的每个显示 token .
		for _rawToken in ObjectStream.CellTokens().get(_cell, []):
			if _rawToken is Control and is_instance_valid(_rawToken):
				# 只处理有效的 Control 节点 .
				var _token := _rawToken as Control
				_token.modulate = Color(_tinted.r, _tinted.g, _tinted.b, _token.modulate.a)


# 台风,地面不动,区域里能卷的东西被拔上天,整个持续期间在空里转 .
func DisasterTyphoon(center: Vector2i, radius: int, durationHours: float) -> void:
	# 懒树,选点按树哈希挑中懒树格,起卷却只读 specs,先把这片树 spec 建好,
	# 随后灾区覆盖到的树格才卷得起来,数量不超过 256 时不做事 .
	if ObjectStream != null and is_instance_valid(ObjectStream):
		ObjectStream.EnsureTreesInRect(center, radius)
	# 收集台风范围内的所有格 .
	var _doomed := DisasterCells(center, radius)
	if _doomed.is_empty():
		return
	# 建立随机数生成器,供环流参数和落点使用 .
	var _rng := RandomNumberGenerator.new()
	_rng.seed = randi()
	# 环流轴心取台风底部格心,每件东西按自己的静止中心再加海拔,见 TyphoonItem .
	var _orbitCenter := WORLD_LOGIC.CellCenter(center, MapH, tile)
	# 被卷上天的物件清单 .
	var _items: Array = []
	# 记录原本已经显示出来的格 .
	var _streamed: Dictionary = {}
	# 逐格检查能卷走的东西 .
	for _rawCell in _doomed.keys():
		# 当前格坐标 .
		var _cell: Vector2i = _rawCell
		if ObjectStream.CellTokens().has(_cell):
			_streamed[_cell] = true
		# 当前格上的物件显示项列表 .
		var _specs: Array = ObjectStream.Specs().get(_cell, [])
		# 当前格的原始物件数据 .
		var _obj: Dictionary = ObjectsByCell.get(_cell, {})
		# 原始物件本身是否可以被风卷起 .
		var _objLiftable := not _obj.is_empty() and IsWindLiftable(_obj)
		if _specs.is_empty() and not _objLiftable:
			continue
		# 留在格上的显示项 .
		var _keep: Array = []
		# 逐个检查当前格的显示项 .
		for _rawSpec in _specs:
			# 当前显示项字典 .
			var _spec: Dictionary = _rawSpec
			# 当前显示项类型 .
			var _specType := str(_spec.get("type", ""))
			# 树一定卷走,其它类型要和原始物件类型一致且可卷 .
			var _lift := _specType == "tree" \
				or (_objLiftable and _specType == str(_obj.get("type", "")))
			if _lift:
				_items.append(TyphoonItem(_spec, _cell, radius, _orbitCenter, _rng, _doomed))
			else:
				_keep.append(_spec)
		# 没被卷走的显示项保留下来,没有就清掉该格记录 .
		if _keep.is_empty():
			ObjectStream.Specs().erase(_cell)
		else:
			ObjectStream.Specs()[_cell] = _keep
		if _objLiftable:
			if store != null:
				store.RemoveAt(_cell)
			else:
				# 没有仓库时手工解开物件占用的封路格 .
				for _rawOff in gridFootprints.get(_cell, [Vector2i.ZERO]):
					grid.set_point_solid(_cell + (_rawOff as Vector2i), false)
				ObjectsByCell.erase(_cell)
				gridFootprints.erase(_cell)
				FogLayer.UnmarkRockCell(_cell)
	# 有仓库时物件已由 remove at 逐个摘掉,数组是同一份引用不能再重建,重建会换引用导致仓库脱钩 .
	# 只有夹具直灌字典的回退路径才需要自己重建 .
	if store == null:
		# 没有仓库时重建保留下来的物件数组 .
		var _keptObjects: Array = []
		# 遍历原地图物件列表 .
		for _raw in map.get("objects", []):
			if _raw is Dictionary:
				# 当前物件字典 .
				var _obj: Dictionary = _raw
				# 物件所在格坐标 .
				var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
				if _doomed.has(_cell) and IsWindLiftable(_obj):
					continue
			_keptObjects.append(_raw)
		map["objects"] = _keptObjects
	# 已经画出来的格子先收回 token,被卷的换成飞行件,没被卷的按剩余 specs 重挂 .
	for _rawCell in _streamed.keys():
		ObjectStream.ReleaseCell(_rawCell)
	# 再按剩余显示项重新挂回 token .
	for _rawCell in _streamed.keys():
		ObjectStream.AcquireCell(_rawCell)
	# 组装本次台风的状态记录 .
	var _disaster := {
		"kind": &"typhoon",
		"center": center,
		"radius": radius,
		"orbitCenter": _orbitCenter,
		"untilHour": gameHours.call() + maxf(durationHours, 0.05),
		"items": _items,
	}
	disasters.append(_disaster)
	# 已经在画面里的飞行件立刻从地面起飞 .
	for _raw in _items:
		# 当前飞行物件字典 .
		var _item: Dictionary = _raw
		if _streamed.has(_item["cell"]):
			SpawnTornadoToken(_item, true)
	if RangeActive.call():
		closeMoveRange.call()
	resort.call()
	# 台风不改地表,小地图底图不动,只刷英雄点与标记 .
	updateMinimap.call()
	showCellInfo.call(HeroCell.call())
	if _items.is_empty():
		setHint.call("台风起来了：附近没有可卷的东西")
	else:
		setHint.call("台风：%d 件东西被卷上天" % _items.size())


# 一件被卷起来的东西,环流参数和落点当场算死,之后不管在不在视野里都按同一套公式走 .
func TyphoonItem(spec: Dictionary, cell: Vector2i, radius: int,
		orbitCenter: Vector2, rng: RandomNumberGenerator,
		doomed: Dictionary) -> Dictionary:
	# 取物件尺寸,缺省 52 乘 52 .
	var _size: Vector2 = spec.get("size", Vector2(52, 52))
	# 静止时 token 的中心,和物件位置的抬升一致,飞行高度从它往上算,
	# 高度最低的那件也不会陷进地里 .
	var _rest := WORLD_LOGIC.ObjectPos(cell, _size, str(spec.get("type", "")),
		MapH, tile) + _size * 0.5
	# 轴心横向取台风中心,纵向取物件静止高度 .
	var _anchor := Vector2(orbitCenter.x, _rest.y)
	# 高度沿风柱中段铺开,比例 0.34 到 0.72 乘 900 得 306 到 648 世界像素,全部在半空,
	# 最低那件离自己的地面 3 格以上,上下仍有差异,但不从地面一路拉到柱顶 .
	var _hc := rng.randf_range(0.34, 0.72)
	# 飞行高度,风柱高度乘随机比例 .
	var _alt := TYPHOON_COLUMN_HEIGHT * _hc
	# 环流半径取风柱在该高度的半宽,下窄上宽,再乘 0.35 到 1.0,窄处靠轴,宽处散开 .
	var _halfW := float(radius) * CELL_DIAGONAL * 0.5 \
		* (0.34 + 1.55 * pow(_hc, 1.18))
	# 环流横向半径 .
	var _rx := _halfW * rng.randf_range(0.35, 1.0)
	# 环流纵向半径 .
	var _ry := rng.randf_range(28.0, 64.0)
	# 落地格,先默认原地 .
	var _land := cell
	# 最多尝试 24 次找灾区内的非水面格 .
	for _attempt in 24:
		# 在灾区内随机挑一个候选落点 .
		var _probe: Vector2i = cell + Vector2i(
			rng.randi_range(-radius, radius), rng.randi_range(-radius, radius))
		if doomed.has(_probe) \
				and WORLD_LOGIC.TerrainAt(map, _probe) != ADVENTURE_MODEL_DEFINE.WATER:
			_land = _probe
			break
	# 返回飞行和落地所需的全部参数,位置与相位等在这里定死 .
	return {
		# 物件原始信息与所在格 .
		"spec": spec,
		"cell": cell,
		"orbitCenter": orbitCenter,
		"anchor": _anchor,
		"alt": _alt,
		"rx": _rx,
		"ry": _ry,
		# 环流相位,速度,浮动和摇摆参数 .
		"phase": rng.randf_range(0.0, TAU),
		"speed": rng.randf_range(1.3, 1.9),
		"salt": rng.randf_range(0.0, TAU),
		"bobAmp": rng.randf_range(14.0, 40.0),
		"bobFreq": rng.randf_range(0.6, 1.5),
		"wobble": rng.randf_range(0.06, 0.16),
		"spin": (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(0.8, 2.0),
		# 运行状态和当前位置,缩放与旋转初值 .
		"t": 0.0,
		"intro": 0.0,
		"pos": _anchor - Vector2(0.0, _alt),
		"scale": 1.0,
		"rotation": 0.0,
		"token": null,
		"tween": null,
		# 落地格与落地偏移,缩放和旋转 .
		"landCell": _land,
		"landOffset": Vector2(rng.randf_range(-28.0, 28.0),
			rng.randf_range(-10.0, 14.0)),
		"landScale": rng.randf_range(0.85, 1.12),
		"landRotation": (1.0 if rng.randf() < 0.5 else -1.0)
			* rng.randf_range(0.7, 1.3),
	}


# 台风物件的空中运动,位置和挂 token 都是视觉状态,吃渲染拍的两帧累计 delta .
func UpdateDisasters(delta: float) -> void:
	if tornDown or disasters.is_empty():
		return
	# 取性能记录器并开始计时 .
	var _perf: Variant = Kernel.Perf
	# 记录本帧开始时间,用于统计耗时 .
	var _started := Time.get_ticks_usec()
	# 本帧参与模拟的物件数量 .
	var _itemCount := 0
	# 屏幕坐标,地图根节点位置加世界像素乘缩放,可见矩形从 (0,0) 起算,不是从地图根节点位置起 .
	var _viewRect := Rect2(Vector2.ZERO, MapClip.size).grow(260.0) \
		if MapRoot != null and MapClip != null else Rect2()
	# 逐场推进天灾,先算位置再同步视野内的 token .
	for _disaster in disasters:
		_itemCount += (_disaster["items"] as Array).size()
		SimulateTyphoon(_disaster, delta)
		SyncTornadoTokens(_disaster, _viewRect)
	# 统计本次模拟耗时,超过阈值就打印慢帧 .
	var _cost := Time.get_ticks_usec() - _started
	if _perf != null:
		_perf.call("NoteSpan", "灾害画面", _cost)
	if _cost >= 20000:
		print("DISASTER_SLOW ms=%.1f items=%d" % [_cost / 1000.0, _itemCount])


# 天灾到期每秒查一次,时间到就整批落地,不依赖渲染拍 .
func ExpireDisasters() -> void:
	if tornDown or disasters.is_empty() or not ClockMgr.IsLive():
		return
	# 取当前游戏小时 .
	var _hour := float(gameHours.call())
	# 从后往前遍历,方便删除到期的天灾 .
	for _i in range(disasters.size() - 1, -1, -1):
		# 当前天灾记录 .
		var _disaster: Dictionary = disasters[_i]
		if _hour >= float(_disaster["untilHour"]):
			disasters.remove_at(_i)
			DispatchEnd(_disaster)


# 到期落地先问分帧预算,多个灾同一拍到期时不许一口气全落地 .
func DispatchEnd(disaster: Dictionary) -> void:
	# 取分帧任务调度器,没有就直接落地 .
	var _budget: Variant = Kernel.Jobs
	if _budget != null and is_instance_valid(_budget):
		_budget.call("TryRun", "灾落地", EndTyphoon.bind(disaster))
		return
	EndTyphoon(disaster)


# 龙卷风的屏幕层,把台风底部格心投影到屏幕,起风淡入,结束淡出,位置跟着镜头走 .
func UpdateTyphoonVisual(delta: float) -> void:
	if tornDown:
		return
	# 取台风风柱的 shader 材质,没配就直接返回 .
	var _material := typhoonRect.material as ShaderMaterial
	if _material == null:
		return
	# 无灾且已淡完,风柱是隐的,move toward 和四次 uniform 都没有意义,整段跳过 .
	# 起风那一拍 active 变真,淡出最后一拍 typhoonFade 归零,两头都不漏 .
	if disasters.is_empty() and typhoonFade <= 0.0:
		return
	# 当前是否有生效天灾并且地图节点齐全 .
	var _active := not disasters.is_empty() and MapRoot != null and MapClip != null
	if _active:
		# 取第一个生效天灾作为风柱位置来源 .
		var _disaster: Dictionary = disasters[0]
		# 台风底部格心换算成世界像素坐标 .
		var _base := WORLD_LOGIC.CellCenter(Vector2i(_disaster["center"]), MapH, tile)
		typhoonVisualCenter = MapRoot.position + _base * CameraZoom
		_material.set_shader_parameter("baseRadius",
			float(_disaster["radius"]) * CELL_DIAGONAL * CameraZoom * 0.50)
		_material.set_shader_parameter("heightPx", 900.0 * CameraZoom)
	# 按淡入淡出速度推进风柱透明度 .
	typhoonFade = move_toward(typhoonFade, 1.0 if _active else 0.0, delta * 1.6)
	typhoonRect.visible = typhoonFade > 0.005
	if not typhoonRect.visible:
		return
	_material.set_shader_parameter("rectPx", typhoonRect.size)
	_material.set_shader_parameter("center", typhoonVisualCenter)
	_material.set_shader_parameter("strength", typhoonFade)


# 推进台风中每件东西的环流运动 .
func SimulateTyphoon(disaster: Dictionary, delta: float) -> void:
	# 逐个推进被卷物件的运动 .
	for _raw in disaster["items"]:
		# 当前物件字典 .
		var _item: Dictionary = _raw
		# 累计时间加上本帧 delta .
		var _t := float(_item["t"]) + delta
		_item["t"] = _t
		if float(_item["intro"]) > 0.0:
			_item["intro"] = maxf(0.0, float(_item["intro"]) - delta)
			continue
		# 相位偏移,用来错开各物件的节奏 .
		var _salt := float(_item["salt"])
		# 当前角速度,随时间轻微起伏 .
		var _speed := float(_item["speed"]) * (1.0 + 0.28 * sin(_t * 0.7 + _salt))
		# 环流相位,减去本帧转过的角度 .
		var _phase := float(_item["phase"]) - _speed * delta
		_item["phase"] = _phase
		# 深度值,决定前后位置和缩放 .
		var _depth := sin(_phase)
		# 摆动系数,让环流半径有轻微起伏 .
		var _wobble := 1.0 + float(_item["wobble"]) * sin(_t * 0.9 + _salt * 1.7)
		# 上下浮动偏移 .
		var _bob := sin(_t * float(_item["bobFreq"]) + _salt) * float(_item["bobAmp"])
		_item["pos"] = (_item["anchor"] as Vector2) + Vector2(
			cos(_phase) * float(_item["rx"]) * _wobble,
			-float(_item["alt"]) + _depth * float(_item["ry"]) + _bob)
		_item["scale"] = 1.0 + 0.30 * _depth
		_item["rotation"] = float(_item["rotation"]) + float(_item["spin"]) * delta


# 视野里才挂 token .
func SyncTornadoTokens(disaster: Dictionary, viewRect: Rect2) -> void:
	if MapRoot == null:
		return
	# 逐个检查物件是否在视野内 .
	for _raw in disaster["items"]:
		# 当前物件字典 .
		var _item: Dictionary = _raw
		# 把物件世界坐标换算成屏幕坐标 .
		var _screen := MapRoot.position + (_item["pos"] as Vector2) * CameraZoom
		# 判断该屏幕点是否落在可见矩形内 .
		var _inView := viewRect.has_point(_screen)
		# 当前物件挂着的 token .
		var _token = _item.get("token")
		# token 是否存在且有效 .
		var _live := _token is Control and is_instance_valid(_token)
		if _inView and not _live:
			SpawnTornadoToken(_item, false)
			continue
		if not _inView and _live:
			ReleaseTornadoToken(_item)
			continue
		if not _live or float(_item["intro"]) > 0.0:
			continue
		# 转为 Control 节点后同步位置和姿态 .
		var _control := _token as Control
		_control.position = (_item["pos"] as Vector2) - _control.size * 0.5
		# 按深度缩放系数 .
		var _s := float(_item["scale"])
		_control.scale = Vector2(_s, _s)
		_control.rotation = float(_item["rotation"])
		# 按深度调整绘制层次,靠前的盖在上面 .
		var _depth := sin(float(_item["phase"]))
		_control.z_index = 2000 + int(_depth * 200.0)


# 生成或唤醒龙卷风飞行棋子 .
func SpawnTornadoToken(item: Dictionary, fromGround: bool) -> void:
	# 取对象池管理器,没有就放弃生成 .
	var _pool = Pool()
	if _pool == null:
		return
	# 取物件显示项和池键 .
	var _spec: Dictionary = item["spec"]
	# 从显示项里取池键,缺省为空 .
	var _key: StringName = _spec.get("key", &"")
	ObjectStream.EnsurePoolKey(_key)
	# 从池中取一个 Control 作为飞行 token .
	var _token := _pool.Acquire(_key, ObjectsLayer) as Control
	if _token == null:
		return
	ObjectStream.ApplyToken(_token, _spec)
	# 影子是缝在物件底部的子节点,跟着飞就挂在半空,飞行期间不画 .
	var _shadow := _token.get_node_or_null("Shadow") as TextureRect
	if _shadow != null:
		_shadow.visible = false
	# 被台风卷上天的树由台风自己转,不再叠一层风摆,和落地垃圾保持一致 .
	var _flyingSprite := _token.get_node_or_null("Sprite") as TextureRect
	if _flyingSprite != null:
		_flyingSprite.material = null
	# 显示 token 并对齐枢轴与元数据 .
	_token.visible = true
	_token.pivot_offset = _token.size * 0.5
	_token.set_meta("tornado", true)
	item["token"] = _token
	item["intro"] = 0.0
	# 从地面起飞就摆到原位并播放起飞动画,否则按环流位置摆放 .
	if fromGround:
		_token.position = WORLD_LOGIC.ObjectPos(Vector2i(item["cell"]), _token.size,
			str(_spec.get("type", "")), MapH, tile)
		_token.scale = Vector2.ONE
		_token.rotation = 0.0
		LaunchTornadoToken(item)
	else:
		_token.position = (item["pos"] as Vector2) - _token.size * 0.5
		# 按当前缩放初值恢复姿态 .
		var _s := float(item["scale"])
		_token.scale = Vector2(_s, _s)
		_token.rotation = float(item["rotation"])


# 起风瞬间就在画面里的东西,从原地被吸进环流 .
func LaunchTornadoToken(item: Dictionary) -> void:
	# 取物件当前挂着的 token,无效就直接返回 .
	var _token = item.get("token")
	if not (_token is Control) or not is_instance_valid(_token):
		return
	# 转为 Control 节点 .
	var _control := _token as Control
	# 取环流锚点和起始相位 .
	var _anchor: Vector2 = item["anchor"]
	# 起始相位用于算第一帧目标位置 .
	var _phase := float(item["phase"])
	# 算出被吸进环流后的第一帧目标位置 .
	var _target := _anchor + Vector2(
		cos(_phase) * float(item["rx"]),
		-float(item["alt"]) + sin(_phase) * float(item["ry"]))
	item["pos"] = _target
	item["intro"] = 0.55
	# 起始缩放与相位深度对应 .
	var _startScale := 1.0 + 0.30 * sin(_phase)
	# 建立并行动画,把物件从原地拉到目标位置 .
	var _tween := _control.create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(_control, "position", _target - _control.size * 0.5, 0.55) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_control, "scale", Vector2(_startScale, _startScale), 0.55)
	item["tween"] = _tween


# 释放龙卷风飞行棋子,先停补间再还池 .
func ReleaseTornadoToken(item: Dictionary) -> void:
	# 停掉还在播放的起飞补间 .
	var _tween = item.get("tween")
	if _tween is Tween and _tween.is_valid():
		_tween.kill()
	item["tween"] = null
	# 清掉物件上的 token 引用和起飞计时 .
	var _token = item.get("token")
	item["token"] = null
	item["intro"] = 0.0
	if not (_token is Control) or not is_instance_valid(_token):
		return
	# 去掉台风标记,准备还池 .
	var _control := _token as Control
	if _control.has_meta("tornado"):
		_control.remove_meta("tornado")
	# 有池就还池,没有池就直接释放节点 .
	var _pool = Pool()
	if _pool != null:
		_pool.Release(StringName(str(_control.get_meta("poolKey", ""))), _control)
	else:
		_control.queue_free()


# 台风结束,空中的东西全部落到灾区内随机一格,落地状态按格存下来 .
func EndTyphoon(disaster: Dictionary) -> void:
	# 记录被落地垃圾占用的格 .
	var _blocked: Dictionary = {}
	# 先登记每件东西的落地信息 .
	for _raw in disaster["items"]:
		# 当前飞行物件字典 .
		var _item: Dictionary = _raw
		# 取预设落地格,越界就退回台风中心 .
		var _cell: Vector2i = _item["landCell"]
		if not WORLD_LOGIC.InBounds(_cell, MapW, MapH):
			_cell = disaster["center"]
			_item["landCell"] = _cell
		_blocked[_cell] = true
		# 把落地物件的显示参数追加进该格垃圾表 .
		if not debris.has(_cell):
			debris[_cell] = []
		(debris[_cell] as Array).append({
			"spec": _item["spec"],
			"offset": _item["landOffset"],
			"scale": _item["landScale"],
			"rotation": _item["landRotation"],
		})
	# 把所有落地垃圾所在的格设为实心 .
	for _rawCell in _blocked.keys():
		grid.set_point_solid(Vector2i(_rawCell), true)
	# 再处理飞行中的 token,让它们播放落地动画 .
	for _raw in disaster["items"]:
		# 当前飞行物件字典 .
		var _item: Dictionary = _raw
		# 取物件当前挂着的 token .
		var _token = _item.get("token")
		if not (_token is Control) or not is_instance_valid(_token):
			ReleaseTornadoToken(_item)
			continue
		# 转为 Control 并停掉起飞补间 .
		var _control := _token as Control
		_item["token"] = null
		# 取起飞补间,停掉后清空引用 .
		var _tween = _item.get("tween")
		if _tween is Tween and _tween.is_valid():
			_tween.kill()
		_item["tween"] = null
		# 算落地位置,格心加落地偏移 .
		var _landing: Vector2 = WORLD_LOGIC.CellCenter(
			Vector2i(_item["landCell"]), MapH, tile) \
			+ (_item["landOffset"] as Vector2)
		# 建立落地补间,同步改位置/缩放/旋转 .
		var _drop := _control.create_tween()
		_drop.set_parallel(true)
		_drop.tween_property(_control, "position", _landing - _control.size * 0.5,
			randf_range(0.45, 0.8)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_drop.tween_property(_control, "scale",
			Vector2(float(_item["landScale"]), float(_item["landScale"])), 0.7)
		_drop.tween_property(_control, "rotation", float(_item["landRotation"]), 0.7)
		# 落地那件东西交给物件件结算,还池并按垃圾状态重挂,直接调用不再经视图壳 .
		_drop.chain().tween_callback(ObjectStream.SettleDebris.bind(_control, _item["landCell"]))
	if RangeActive.call():
		closeMoveRange.call()
	# 兜底检查灾后是否还有出口并刷新视图 .
	EnsureDisasterExit(_blocked)
	resort.call()
	updateMinimap.call()
	showCellInfo.call(HeroCell.call())
	if _blocked.is_empty():
		setHint.call("台风停了")
	else:
		setHint.call("台风停了：%d 件东西堆在地上" % _blocked.size())
	GridRev += 1


# 台风能卷的只有植物和小石头,包括树和灌木以及单个的小石头 .
func IsWindLiftable(obj: Dictionary) -> bool:
	# 取物件类型 .
	var _type := str(obj.get("type", ""))
	if _type == "rock":
		return str(obj.get("variant", "one")) == "one"
	if _type != "prop":
		return false
	# 建筑类 prop 取变体名 .
	var _variant := str(obj.get("variant", ""))
	return _variant.begins_with("tree") or WIND_LIFT_PROPS.has(_variant)


# 判断物件是不是地震会震塌的建筑 .
func IsQuakeBuilding(obj: Dictionary) -> bool:
	if obj.is_empty():
		return false
	# 取物件类型 .
	var _type := str(obj.get("type", ""))
	if _type == "town":
		return true
	return _type == "prop" and QUAKE_FALL_PROPS.has(str(obj.get("variant", "")))


# 地震把房子震塌,绕中心歪倒并往下沉一点,落地保持这个姿势,和台风吹落的房子一个样子 .
func CollapseBuildings(doomed: Dictionary) -> void:
	# 逐个检查受灾格上的建筑 .
	for _rawCell in doomed.keys():
		# 当前受灾格坐标 .
		var _cell: Vector2i = _rawCell
		# 取格上的物件数据 .
		var _obj: Dictionary = ObjectsByCell.get(_cell, {})
		if not IsQuakeBuilding(_obj):
			continue
		# 遍历格上的显示 token .
		for _rawToken in ObjectStream.CellTokens().get(_cell, []):
			if not (_rawToken is Control) or not is_instance_valid(_rawToken):
				continue
			# 只处理有效的 Control 节点 .
			var _token := _rawToken as Control
			_token.pivot_offset = _token.size * 0.5
			# 随机倒向,角度和方向都随机 .
			var _angle := randf_range(0.25, 0.95) * (1.0 if randf() < 0.5 else -1.0)
			# 建立并行动画,让建筑歪倒并下沉 .
			var _tween := _token.create_tween()
			_tween.set_parallel(true)
			_tween.tween_property(_token, "rotation", _angle, randf_range(0.5, 0.85)) \
				.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			_tween.tween_property(_token, "position",
				_token.position + Vector2(randf_range(-24.0, 24.0), randf_range(26.0, 54.0)), 0.7) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			_tween.tween_property(_token, "scale", Vector2(0.96, 0.96), 0.7)


# 收集以落点为中心方形范围内的所有有效格 .
func DisasterCells(center: Vector2i, radius: int) -> Dictionary:
	# 收集到的有效格集合 .
	var _cells: Dictionary = {}
	# 逐行遍历方形范围 .
	for _dy in range(-radius, radius + 1):
		# 逐列遍历方形范围 .
		for _dx in range(-radius, radius + 1):
			# 当前格坐标 .
			var _cell := center + Vector2i(_dx, _dy)
			if WORLD_LOGIC.InBounds(_cell, MapW, MapH):
				_cells[_cell] = true
	return _cells


# 换地表,直接改地图 tile 表并给地表类型图打点,小地图下一帧就是新地表 .
func ScarTerrain(doomed: Dictionary, terrainId: int) -> void:
	# 取地图 tile 表,直接改地表编号 .
	var _tiles: Array = map.get("tiles", [])
	# 小地图地表图上的像素颜色,红通道存地形编号 .
	var _pixel := Color(float(terrainId) / 255.0, 0.0, 0.0, 1.0)
	# 逐个受灾格修改地表 .
	for _rawCell in doomed.keys():
		# 当前受灾格坐标 .
		var _cell: Vector2i = _rawCell
		(_tiles[_cell.y] as Array)[_cell.x] = terrainId
		# 地形被其他灾害替换时清除旧焦痕。
		scorched.erase(_cell)
		if typeImage != null:
			typeImage.set_pixel(_cell.x, _cell.y, _pixel)
	if typeTexture != null and typeImage != null:
		typeDirty = true


# 帧末把攒下的地表改动一次传完 .
func FlushTypeTexture() -> void:
	if not typeDirty:
		return
	typeDirty = false
	if typeTexture == null or typeImage == null:
		return
	# 记录上传开始时间 .
	var _started := Time.get_ticks_usec()
	typeTexture.update(typeImage)
	# 记录上传耗时到性能记录器 .
	var _perf: Variant = Kernel.Perf
	if _perf != null:
		_perf.call("NoteSpan", "灾:地表上传(帧末)", Time.get_ticks_usec() - _started)


# 按地形编号取显示名称 .
func TerrainName(terrainId: int) -> String:
	# 取地形名称表并校验下标 .
	var _names: Array = ADVENTURE_MODEL_DEFINE.TERRAIN_NAMES
	return str(_names[terrainId]) if terrainId >= 0 and terrainId < _names.size() else ""


# 地震和台风封路后的兜底,若灾外已无可达格,就沿英雄某个方向砸穿一条出路 .
func EnsureDisasterExit(doomed: Dictionary) -> void:
	# 取英雄当前所在格 .
	var _hero: Vector2i = HeroCell.call()
	# 只有可达格全在灾区里才算被封死,所以 BFS 收到灾区格数加 1 就够,
	# 多出那一格按鸽笼原理必然在灾区外,结论已经出完,地图再大也不用扫全图
	# 2026 年 11 月 3 日实测,扫满 4096 格要 263 毫秒,是地震卡一下的唯一大头 .
	var _cap := doomed.size() + 1
	# 计算英雄可达格,只收到灾区格数加 1 为止 .
	var _reachable: Dictionary = WORLD_LOGIC.ComputeMoveRange(
		_hero, grid, GatePairs, MapW, MapH, 4096, _cap)
	if _reachable.size() >= _cap:
		return
	# 若存在一个可达格在灾区外,说明没被封死 .
	for _rawCell in _reachable.keys():
		if not doomed.has(_rawCell):
			return
	# 试英雄的每个邻接方向,找一条能砸出去的直线 .
	for _rawDir in WORLD_LOGIC.NEIGHBORS:
		# 当前方向向量 .
		var _dir: Vector2i = _rawDir
		# 该方向灾区外第一格 .
		var _outside := _hero + _dir * (lastDisasterRadius + 1)
		if not WORLD_LOGIC.InBounds(_outside, MapW, MapH) or grid.is_point_solid(_outside):
			continue
		# 把这条直线上的格全部打通 .
		for _step in range(1, lastDisasterRadius + 1):
			grid.set_point_solid(_hero + _dir * _step, false)
		return


# 取对象池管理器 .
func Pool():
	return poolManager
