extends Node2D

## 灾害件（结构优化清单 10.3"搬家"）：天灾触发与落灾（地震/雷击/火山/台风）、
## 台风环流飞行与龙卷风 token、雷击压暗（_scorched）、地震碎石与塌房、
## 台风垃圾落地结算、台风屏幕风柱画面（%Typhoon，weather_layer 注释里预留的"灾害台风件"）。
## 从 world_view.gd 原样搬来，行为零改动，只改了"依赖从哪来"：
##   · 场景节点（%Objects 立绘父层、%Typhoon 风柱、迷雾件、PoolMgr、%MapRoot/%MapClip）
##     一律 setup/configure_map 显式传入；
##   · 物件件（object_stream_layer）由 setup 传入：specs()/cell_tokens() 拿活引用，
##     scatter_debris/settle_debris/ensure_pool_key/apply_token/acquire_cell/release_cell 直调
##     （原视图转发壳 _scatter_debris/_settle_debris/_ensure_pool_key/_apply_token 不再经过）；
##   · 地图与共享登记（map/_objects_by_cell/_grid_footprints/_debris/_type_image/_type_texture/_grid）
##     按引用共享：所有权在视图（装载/寻路/小地图还在读写），本件按原逻辑读写同一份；
##     _scorched 归本件所有，视图经 scorched() 取活引用转灌物件件（挂 token 压暗要读），
##     所以本件绝不重新赋值 _scorched，只 clear/写键；
##   · 寻路数据 _grid/_gate_pairs 由视图在 _build_grid_staged 末尾 bind_walkability 补挂
##     （_gate_pairs 是整组重赋值，configure_map 时早绑会拿到空数组）；
##   · 时变视图状态（英雄格、行走范围开合、游戏小时）与视图工艺函数
##     （重排序/小地图/格信息/提示/收范围）走 Callable 注入，成员名与原视图同名，调用点只多 .call()。
## 不找视图、不引用 world_view 类型。
## 节拍不变：update_disasters 吃渲染拍两帧累计 delta（视图 weather_layer.render_tick 的产物）；
## expire_disasters 由视图每秒逻辑拍驱动；update_typhoon_visual 沿用视图 _process 的原调用形态
## （移动中只吃渲染拍，静止时渲染拍 + 每帧 delta 双调，勿"修复"）。

@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
@warning_ignore("shadowed_global_identifier")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

## 天灾测试按钮：以玩家格为中心、切比雪夫半径几格的区域一次塌成山岩。
## 视图 _trigger_disaster 测试壳按原语义引用 _disaster_layer.DISASTER_TEST_RADIUS。
const DISASTER_TEST_RADIUS := 3
## 雷击后被打到的东西压成这个颜色（视图灌给物件件的也是这一份）。
const SCORCHED_TINT := Color(0.40, 0.38, 0.36)
## 台风从起风到落地持续多少游戏小时（默认昼夜下 1 游戏小时 = 现实 15 秒，2 小时约 30 秒）；排班可以覆盖这个默认值。
const TYPHOON_DURATION_HOURS := 2.0
## 能被台风卷上天的 prop：树和灌木；石头只认单个的小石头。
const WIND_LIFT_PROPS := ["bushClump", "bushCluster", "shrubs"]
## 地震会震塌的建筑 prop（城堡 town 单独判断）。
const QUAKE_FALL_PROPS := ["cottage", "inn", "pavilion", "temple", "tower",
	"watchtower", "paifang", "shrine"]
## 一格斜向的世界像素长度；台风范围按格算，换算成像素时用它。
## （weather_layer 里有同名常量给天气范围用，两处数值必须一致。）
const CELL_DIAGONAL := 98.39
## 龙卷风柱的世界高度：weather_typhoon.gdshader 的 height_px = 900 × 镜头缩放。
## 被卷物件的漂浮高度按这个铺开，才和画出来的风柱在同一个高度范围里。
const TYPHOON_COLUMN_HEIGHT := 900.0

## —— 场景引用与依赖（setup 传入，不找视图）——
var objectsLayer: Node2D = null
var poolManager = null
## 物件件：specs()/cell_tokens() 活引用，散落/落地/池键/挂装/取还格直调。
var objectStream = null
## 迷雾件：台风卷走 rock 类物件时 unmark_rock_cell。
var fogLayer = null
## 台风屏幕风柱（%Typhoon）：shader 画的龙卷风，位置/强度每渲染拍写。
var typhoonRect: ColorRect = null
var cameraZoom := 0.50
var tile := Vector2(176.0, 88.0)
## —— 视图注入的 Callable（名字与原视图成员/函数同名，调用点只多 .call()）——
## _game_hours  = 视图 _game_hours（时钟归视图；探针仍按 _view.call("GameHours") 调）
## _hero_cell   = 视图 _hero_cell_now（英雄在动，落灾刷新格信息/保出口时现查）
## _range_active = 视图 _range_active_now（行走范围是否开着）
## _resort/_patch_minimap/_update_minimap/_show_cell_info/_set_hint/_close_move_range = 视图同名原件
var gameHours: Callable
var heroCell: Callable
var rangeActive: Callable
var resort: Callable
var patchMinimap: Callable
var updateMinimap: Callable
var showCellInfo: Callable
var setHint: Callable
var closeMoveRange: Callable

## —— 地图数据（configure_map 每次装载传入；按引用共享）——
var map: Dictionary = {}
var mapW := 64
var mapH := 64
var mapRoot: Node2D = null
var mapClip: Control = null
## 格 -> 原始物件数据（视图持有所有权：装载/格信息在读写，灾害增删按原逻辑直改）。
var objectsByCell: Dictionary = {}
## 格 -> 封路偏移数组（视图持有所有权：寻路在读写，灾害清道/卷走按原逻辑直改）。
var gridFootprints: Dictionary = {}
## 物件仓库：增删改走它，别直接改上面两张表，否则信号不响、视图不刷新。
var store = null
## 格 -> 台风垃圾条目（视图持有所有权：本件落地时写，物件件进视野复现）。
var debris: Dictionary = {}
## 地表类型图（视图持有所有权：小地图在用；_scar_terrain 换地表时同步打点，可为 null）。
var typeImage: Image = null
var typeTexture: ImageTexture = null
## 地表类型图有改动，等帧末统一上传一次（帧中间上传会让驱动等上一帧绘制跑完）。
var typeDirty := false
## 可走性修订号：每改一次网格实心就 +1；视图靠它作废进行中的点击寻路任务。
var GridRev := 0
## 寻路（bind_walkability 在 _build_grid_staged 末尾补挂；触发被视图壳的装载守卫挡住，不会为 null）。
var grid: AStarGrid2D = null
var gatePairs: Array = []

## —— 以下成员与 world_view 原名一一对应，搬来未改，数据归本件 ——
## 雷击过的格子：立绘压暗，重进视野时也保持暗色（物件件拿的是同一份引用）。
var scorched: Dictionary = {}
## 生效中的天灾（台风有持续期）：每项带着被卷上天的物件清单，物件逐帧在后台算位置。
var disasters: Array = []
## 龙卷风屏幕层的淡入淡出（0~1）和最后一次投影到的屏幕中心。
var typhoonFade := 0.0
var typhoonVisualCenter := Vector2.ZERO
var lastDisasterCenter := Vector2i.ZERO
var lastDisasterRadius := DISASTER_TEST_RADIUS
## 摘件闸门：teardown 后 update/expire/visual 全静、触发早退。
var tornDown := false


## 依赖显式传入（原 world_view 的 @onready 引用、常量与转发壳，改为这里收参数）：
##   objects_layer_node = %Objects（台风飞行 token 的 pool.Acquire 挂树父层）
##   pool_manager_node  = PoolMgr.Instance
##   object_stream_node = 物件件实例（_setup_layers 里先建物件件再建本件）
##   fog_layer_node     = fog_minimap_layer 实例（unmark_rock_cell）
##   typhoon_node       = %Typhoon（台风屏幕风柱，shader 材质在场景里配好）
##   tile/camera_zoom   = TILE/CAMERA_ZOOM
##   game_hours         = 视图 _game_hours（游戏小时归视图算，探针口 _view.call("GameHours") 不变）
##   hero_cell          = 视图 _hero_cell_now（新适配壳，返回 _hero_cell）
##   range_active       = 视图 _range_active_now（新适配壳，返回 _range_active）
##   resort/patch_minimap/update_minimap/show_cell_info/set_hint/close_move_range = 视图同名原件
##   patch_minimap 只吃受灾格，局部改小地图底图；整图 setup 要 450ms，不能每灾重跑。
func Setup(objectsLayerNode: Node2D, poolManager, objectStreamNode, fogLayerNode,
		typhoonNode: ColorRect, tile: Vector2, cameraZoom: float,
		gameHours: Callable, heroCell: Callable, rangeActive: Callable,
		resort: Callable, patchMinimap: Callable, updateMinimap: Callable,
		showCellInfo: Callable, setHint: Callable, closeMoveRange: Callable) -> void:
	objectsLayer = objectsLayerNode
	self.poolManager = poolManager
	objectStream = objectStreamNode
	fogLayer = fogLayerNode
	typhoonRect = typhoonNode
	self.tile = tile
	self.CameraZoom = cameraZoom
	self.GameHours = gameHours
	self.HeroCell = heroCell
	self.RangeActive = rangeActive
	self.resort = resort
	self.patchMinimap = patchMinimap
	self.UpdateMinimap = updateMinimap
	self.ShowCellInfo = showCellInfo
	self.setHint = setHint
	self.CloseMoveRange = closeMoveRange


## 世界滚轮缩放：龙卷风屏幕投影与柱高按新缩放走，下一帧重算。
func SetCameraZoom(zoom: float) -> void:
	cameraZoom = zoom


## 每次装载新地图时调用（对应原 world_view.LoadWorld 里 _object_stream.configure_map 之前那步）：
## 地图数据与共享登记按引用灌进来；共享登记的所有权仍在视图。
## 视图随后要把 scorched() 转灌给物件件（必须是同一份 Dictionary 引用）。
func ConfigureMap(mapData: Dictionary, mapW: int, mapH: int,
		mapRootNode: Node2D, mapClipNode: Control,
		objectsByCell: Dictionary, gridFootprints: Dictionary, debris: Dictionary,
		typeImage: Image, typeTexture: ImageTexture, store = null) -> void:
	map = mapData
	self.MapW = mapW
	self.MapH = mapH
	mapRoot = mapRootNode
	mapClip = mapClipNode
	self.ObjectsByCell = objectsByCell
	self.gridFootprints = gridFootprints
	self.store = store
	self.debris = debris
	self.typeImage = typeImage
	self.typeTexture = typeTexture
	# 地表类型图整张上传排在帧末：帧中间改一张正在被地面 shader 采样的贴图，
	# 驱动会等上一帧绘制跑完（实测同一句调用，帧中间 300ms、帧之间 0.1ms）。
	if not RenderingServer.is_connected("frame_post_draw", FlushTypeTexture):
		RenderingServer.connect("frame_post_draw", FlushTypeTexture)


## 寻路数据补挂（原视图成员直读，改为显式注入）：
## 必须在视图 _build_grid_staged 里 _gate_pairs = WorldLogic.GatePassages(...) 之后调——
## _gate_pairs 是整组重赋值不是原地改，configure_map 时早绑会拿到空数组；
## _grid 是同一个 AStarGrid2D 实例原地改 region/solid，何时绑都行，跟 _gate_pairs 绑一起。
func BindWalkability(grid: AStarGrid2D, gatePairs: Array) -> void:
	self.grid = grid
	self.GatePairs = gatePairs


## —— 只读/复位访问器 ——
## 雷击压暗登记（活引用）：视图转灌给物件件 configure_map，挂 token 时按格压暗。
func Scorched() -> Dictionary:
	return scorched


## 生效中的天灾（活引用）：视图加同名转发壳 disasters() 给探针拿
## （_aftermath/_clock/_liftables/_disaster 探针与 _typhoon_shot 都按 _view 层取过这份清单）。
func Disasters() -> Array:
	return disasters


## 地图装载复位（原 world_view.BuildObjectsStaged 里 _scorched.clear() + _disasters.clear() 两行，原样搬）：
## 只清登记，不还飞行 token——原行为如此（每场景只装载一次，装载期不会有飞行件）。
func ResetForMap() -> void:
	scorched.clear()
	disasters.clear()


## 摘件：飞行中的台风物件全部还池（先 kill tween），清空自有登记；
## 场景节点与共享登记归视图，这里不碰、只放开引用（clear 归视图负责）。
func Teardown() -> void:
	tornDown = true
	for _rawDisaster in disasters:
		var _disaster: Dictionary = _rawDisaster
		for _rawItem in _disaster["items"]:
			var _item: Dictionary = _rawItem
			ReleaseTornadoToken(_item)
	disasters.clear()
	scorched.clear()
	typhoonFade = 0.0
	typhoonVisualCenter = Vector2.ZERO
	if typhoonRect != null:
		typhoonRect.visible = false
	map = {}
	mapRoot = null
	mapClip = null
	objectsByCell = {}
	gridFootprints = {}
	store = null
	debris = {}
	typeImage = null
	typeTexture = null
	typeDirty = false
	if RenderingServer.is_connected("frame_post_draw", FlushTypeTexture):
		RenderingServer.disconnect("frame_post_draw", FlushTypeTexture)
	grid = null
	gatePairs = []
	objectStream = null
	fogLayer = null


## 落灾入口（原 world_view._trigger_disaster_at，"not _loaded or map.is_empty()"装载守卫留在视图壳）：
## center 是落点：测试按钮打玩家脚下，运行时用排班挑出来的随机格。
## duration_hours 只对台风有效；<=0 就用默认持续时长。
func TriggerDisasterAt(kind: StringName, center: Vector2i, radius: int,
		durationHours := 0.0) -> void:
	if tornDown:
		return
	lastDisasterCenter = center
	lastDisasterRadius = radius
	match kind:
		&"typhoon":
			DisasterTyphoon(center, radius,
				durationHours if durationHours > 0.0 else TYPHOON_DURATION_HOURS)
		&"thunder":
			DisasterThunder(center)
		&"volcano":
			DisasterScar(DisasterBlob(center, radius, 1.0), ADVENTURE_MODEL_DEFINE.LAVA,
				true, "火山", false, false)
		_:
			DisasterScar(DisasterCells(center, radius), ADVENTURE_MODEL_DEFINE.RUIN,
				true, "地震", false, true, true)
	GridRev += 1


## 地震是整片塌，火山和雷击不是：以落点为中心长成一团边缘破碎的形状，
## 每个方向的半径各自抖动，最后只留和中心连得上的部分，不会散成孤岛。
func DisasterBlob(center: Vector2i, radius: int, ring: float) -> Dictionary:
	var _seed := randi()
	var _raw: Dictionary = {}
	for _dy in range(-radius, radius + 1):
		for _dx in range(-radius, radius + 1):
			var _cell := center + Vector2i(_dx, _dy)
			if not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
				continue
			var _d := float(maxi(absi(_dx), absi(_dy))) / float(maxi(radius, 1))
			var _n := CellNoise(_cell, _seed)
			if _d <= ring * (0.62 + 0.55 * _n):
				_raw[_cell] = true
	var _keep: Dictionary = {center: true}
	var _frontier: Array = [center]
	while not _frontier.is_empty():
		var _here: Vector2i = _frontier.pop_back()
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var _next: Vector2i = _here + _dir
			if _raw.has(_next) and not _keep.has(_next):
				_keep[_next] = true
				_frontier.append(_next)
	return _keep


func CellNoise(cell: Vector2i, seed: int) -> float:
	var _h: int = cell.x * 374761393 + cell.y * 668265263 + seed * 1442695041
	_h = (_h ^ (_h >> 13)) * 1274126177
	return float(absi(_h) % 10000) / 10000.0


## 卡帧记录器分段打点（临时诊断）：记录器没挂上就一句返回。
func Pw(label: String) -> void:
	var _perf: Variant = Kernel.Perf
	if _perf == null:
		return
	_perf.call("Lap", label)


## 雷击：落点一片烧成焦土（废墟地表），附近立绘压暗并记进 _scorched（重进视野仍暗），
## 定身由视图另接。地面效果要留，但可走性一格不动——雷击区域必须能走（11-10 用户口径）。
## 会封路的只有地震的坍塌区、火山的岩浆、台风的垃圾。
func DisasterThunder(center: Vector2i) -> void:
	var _doomed := DisasterBlob(center, 2, 1.0)
	if _doomed.is_empty():
		return
	Pw("灾:换地表")
	ScarTerrain(_doomed, ADVENTURE_MODEL_DEFINE.RUIN)
	Pw("灾:压暗")
	DarkenObjects(_doomed)
	resort.call()
	if rangeActive.call():
		closeMoveRange.call()
	patchMinimap.call(_doomed.keys())
	updateMinimap.call()
	showCellInfo.call(heroCell.call())
	setHint.call("雷击：%d 格变成焦土" % _doomed.size())


## 换地表，物件留着；darken 把区域内立绘压暗，rubble 往空地上撒碎石堆。
## block 把灾区分成"封死 + 留一条通道"两段：keep_lane 只有地震要（塌方区留一条能穿过去的路），
## 火山整片岩浆都要封，调用方传 false。
func DisasterScar(doomed: Dictionary, terrainId: int, block: bool, label: String,
		darken: bool, rubble: bool, keepLane := false) -> void:
	if doomed.is_empty():
		return
	Pw("灾:换地表")
	ScarTerrain(doomed, terrainId)
	var _lane: Dictionary = {}
	if block and keepLane:
		Pw("灾:通道")
		_lane = QuakeLane(lastDisasterCenter, doomed, lastDisasterRadius)
	if rubble:
		# 碎石散落归物件件（10.2 搬家）：灾心是本件状态，直调不再经视图壳。
		Pw("灾:碎石与塌楼")
		objectStream.ScatterDebris(doomed, _lane, lastDisasterCenter)
		CollapseBuildings(doomed)
	if darken:
		Pw("灾:压暗")
		DarkenObjects(doomed)
	if block:
		Pw("灾:封路")
		for _rawCell in doomed.keys():
			if _lane.has(_rawCell):
				continue
			grid.set_point_solid(_rawCell, true)
		if keepLane:
			ClearLane(_lane)
		EnsureDisasterExit(doomed)
	resort.call()
	if rangeActive.call():
		closeMoveRange.call()
	patchMinimap.call(doomed.keys())
	updateMinimap.call()
	showCellInfo.call(heroCell.call())
	setHint.call("%s：%d 格变成%s" % [label, doomed.size(), TerrainName(terrainId)])


## 地震封路时必留一条穿过去的通道：从落点沿四个方向之一贯穿整片震区。
func QuakeLane(center: Vector2i, doomed: Dictionary, radius: int) -> Dictionary:
	var _dirs := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]
	var _dir: Vector2i = _dirs[randi_range(0, _dirs.size() - 1)]
	var _lane: Dictionary = {}
	for _step in range(-radius, radius + 1):
		var _cell := center + _dir * _step
		if doomed.has(_cell):
			_lane[_cell] = true
	return _lane


## 通道上的石头（这次撒的、上次震剩下的、地图原本的）一并清掉，保证真能走过去。
func ClearLane(lane: Dictionary) -> void:
	for _rawCell in lane.keys():
		var _cell: Vector2i = _rawCell
		if WORLD_LOGIC.TerrainAt(map, _cell) == ADVENTURE_MODEL_DEFINE.WATER:
			continue
		grid.set_point_solid(_cell, false)
		var _obj: Dictionary = objectsByCell.get(_cell, {})
		if _obj.is_empty() or str(_obj.get("type", "")) != "rock":
			continue
		if store != null:
			store.RemoveAt(_cell)
		else:
			var _objects: Array = map.get("objects", [])
			_objects.erase(_obj)
			objectsByCell.erase(_cell)
			gridFootprints.erase(_cell)
			objectStream.specs().erase(_cell)
			objectStream.ReleaseCell(_cell)


## 雷击过的地方：立绘压成暗色，但都留在原位；重进视野时也保持暗色。
func DarkenObjects(doomed: Dictionary) -> void:
	var _tinted := Color(SCORCHED_TINT.r, SCORCHED_TINT.g, SCORCHED_TINT.b)
	for _rawCell in doomed.keys():
		var _cell: Vector2i = _rawCell
		scorched[_cell] = true
		for _rawToken in objectStream.CellTokens().get(_cell, []):
			if _rawToken is Control and is_instance_valid(_rawToken):
				var _token := _rawToken as Control
				_token.modulate = Color(_tinted.r, _tinted.g, _tinted.b, _token.modulate.a)


## 台风：地面不动，区域里能卷的东西被拔上天，整个持续期间在空里转；
## 时间一到全部落到灾区内，落地就是垃圾（挡住格子），进视野按格子状态复现。
## 被卷物件直接改物件件的 specs 活引用；封路登记按共享引用清；
## 飞行 token 直调物件件的 ensure_pool_key/apply_token（原视图转发壳取消）。
func DisasterTyphoon(center: Vector2i, radius: int, durationHours: float) -> void:
	# 懒树：选点按树哈希挑中懒树格，起卷却只读 specs；先把这片树 spec 建好，
	# 随后 _disaster_cells 覆盖到的树格 _typhoon_item 才卷得起来（≤256 时为 no-op）。
	if objectStream != null and is_instance_valid(objectStream):
		objectStream.EnsureTreesInRect(center, radius)
	var _doomed := DisasterCells(center, radius)
	if _doomed.is_empty():
		return
	var _rng := RandomNumberGenerator.new()
	_rng.seed = randi()
	# 环流轴心取台风底部格心：每件东西按自己的静止中心再加海拔，见 _typhoon_item。
	var _orbitCenter := WORLD_LOGIC.CellCenter(center, mapH, tile)
	var _items: Array = []
	var _streamed: Dictionary = {}
	for _rawCell in _doomed.keys():
		var _cell: Vector2i = _rawCell
		if objectStream.CellTokens().has(_cell):
			_streamed[_cell] = true
		var _specs: Array = objectStream._specs().get(_cell, [])
		var _obj: Dictionary = objectsByCell.get(_cell, {})
		var _objLiftable := not _obj.is_empty() and IsWindLiftable(_obj)
		if _specs.is_empty() and not _objLiftable:
			continue
		var _keep: Array = []
		for _rawSpec in _specs:
			var _spec: Dictionary = _rawSpec
			var _specType := str(_spec.get("type", ""))
			var _lift := _specType == "tree" \
				or (_objLiftable and _specType == str(_obj.get("type", "")))
			if _lift:
				_items.append(TyphoonItem(_spec, _cell, radius, _orbitCenter, _rng, _doomed))
			else:
				_keep.append(_spec)
		if _keep.is_empty():
			objectStream._specs().erase(_cell)
		else:
			objectStream._specs()[_cell] = _keep
		if _objLiftable:
			if store != null:
				store.RemoveAt(_cell)
			else:
				for _rawOff in gridFootprints.get(_cell, [Vector2i.ZERO]):
					grid.set_point_solid(_cell + (_rawOff as Vector2i), false)
				objectsByCell.erase(_cell)
				gridFootprints.erase(_cell)
				fogLayer.UnmarkRockCell(_cell)
	# 有仓库时物件已由 remove_at 逐个摘掉，数组是同一份引用，不能再重建（重建会换引用，仓库就脱钩）。
	# 只有夹具直灌字典的回退路径才需要自己重建。
	if store == null:
		var _keptObjects: Array = []
		for _raw in map.get("objects", []):
			if _raw is Dictionary:
				var _obj: Dictionary = _raw
				var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
				if _doomed.has(_cell) and IsWindLiftable(_obj):
					continue
			_keptObjects.append(_raw)
		map["objects"] = _keptObjects
	# 已经画出来的格子先收回 token：被卷的换成“飞行件”，没被卷的按剩余 specs 重挂。
	for _rawCell in _streamed.keys():
		objectStream.ReleaseCell(_rawCell)
	for _rawCell in _streamed.keys():
		objectStream.AcquireCell(_rawCell)
	var _disaster := {
		"kind": &"typhoon",
		"center": center,
		"radius": radius,
		"orbitCenter": _orbitCenter,
		"untilHour": gameHours.call() + maxf(durationHours, 0.05),
		"items": _items,
	}
	disasters.append(_disaster)
	for _raw in _items:
		var _item: Dictionary = _raw
		if _streamed.has(_item["cell"]):
			SpawnTornadoToken(_item, true)
	if rangeActive.call():
		closeMoveRange.call()
	resort.call()
	# 台风不改地表：小地图底图不动，只刷英雄点与标记。
	updateMinimap.call()
	showCellInfo.call(heroCell.call())
	if _items.is_empty():
		setHint.call("台风起来了：附近没有可卷的东西")
	else:
		setHint.call("台风：%d 件东西被卷上天" % _items.size())


## 一件被卷起来的东西：环流参数和落点当场算死，之后不管在不在视野里都按同一套公式走。
func TyphoonItem(spec: Dictionary, cell: Vector2i, radius: int,
		orbitCenter: Vector2, rng: RandomNumberGenerator,
		doomed: Dictionary) -> Dictionary:
	var _size: Vector2 = spec.get("size", Vector2(52, 52))
	# 静止时 token 的中心，和 object_pos 的抬升一致；飞行高度从它往上算，
	# 高度最低的那件也不会陷进地里。
	var _rest := WORLD_LOGIC.ObjectPos(cell, _size, str(spec.get("type", "")),
		mapH, tile) + _size * 0.5
	var _anchor := Vector2(orbitCenter.x, _rest.y)
	# 高度沿风柱中段铺开（0.34~0.72 × 900 = 306~648 世界像素）：全部在半空，
	# 最低那件离自己的地面 3 格以上；上下仍有差异，但不从地面一路拉到柱顶。
	var _hc := rng.randf_range(0.34, 0.72)
	var _alt := TYPHOON_COLUMN_HEIGHT * _hc
	# 环流半径取风柱在该高度的半宽（下窄上宽）× 0.35~1.0：窄处靠轴，宽处散开。
	var _halfW := float(radius) * CELL_DIAGONAL * 0.5 \
		* (0.34 + 1.55 * pow(_hc, 1.18))
	var _rx := _halfW * rng.randf_range(0.35, 1.0)
	var _ry := rng.randf_range(28.0, 64.0)
	var _land := cell
	for _attempt in 24:
		var _probe: Vector2i = cell + Vector2i(
			rng.randi_range(-radius, radius), rng.randi_range(-radius, radius))
		if doomed.has(_probe) \
				and WORLD_LOGIC.TerrainAt(map, _probe) != ADVENTURE_MODEL_DEFINE.WATER:
			_land = _probe
			break
	return {
		"spec": spec,
		"cell": cell,
		"orbitCenter": orbitCenter,
		"anchor": _anchor,
		"alt": _alt,
		"rx": _rx,
		"ry": _ry,
		"phase": rng.randf_range(0.0, TAU),
		"speed": rng.randf_range(1.3, 1.9),
		"salt": rng.randf_range(0.0, TAU),
		"bobAmp": rng.randf_range(14.0, 40.0),
		"bobFreq": rng.randf_range(0.6, 1.5),
		"wobble": rng.randf_range(0.06, 0.16),
		"spin": (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(0.8, 2.0),
		"t": 0.0,
		"intro": 0.0,
		"pos": _anchor - Vector2(0.0, _alt),
		"scale": 1.0,
		"rotation": 0.0,
		"token": null,
		"tween": null,
		"landCell": _land,
		"landOffset": Vector2(rng.randf_range(-28.0, 28.0),
			rng.randf_range(-10.0, 14.0)),
		"landScale": rng.randf_range(0.85, 1.12),
		"landRotation": (1.0 if rng.randf() < 0.5 else -1.0)
			* rng.randf_range(0.7, 1.3),
	}


## 台风物件的空中运动：位置和挂 token 都是视觉状态，吃渲染拍的两帧累计 delta。
## 到期判定不在这里，由 expire_disasters 每秒查一次（视图逻辑拍转发）。
func UpdateDisasters(delta: float) -> void:
	if tornDown or disasters.is_empty():
		return
	var _perf: Variant = Kernel.Perf
	var _started := Time.get_ticks_usec()
	var _itemCount := 0
	# 屏幕坐标：map_root.position + 世界像素 × 缩放；可见矩形从 (0,0) 起算，不是从 map_root.position 起。
	var _viewRect := Rect2(Vector2.ZERO, mapClip.size).grow(260.0) \
		if mapRoot != null and mapClip != null else Rect2()
	for _disaster in disasters:
		_itemCount += (_disaster["items"] as Array).size()
		SimulateTyphoon(_disaster, delta)
		SyncTornadoTokens(_disaster, _viewRect)
	var _cost := Time.get_ticks_usec() - _started
	if _perf != null:
		_perf.call("NoteSpan", "灾害画面", _cost)
	if _cost >= 20000:
		print("DISASTER_SLOW ms=%.1f items=%d" % [_cost / 1000.0, _itemCount])


## 天灾到期每秒查一次：时间到就整批落地，不依赖渲染拍。
func ExpireDisasters() -> void:
	if tornDown or disasters.is_empty() or not ClockMgr.IsLive():
		return
	var _hour := float(gameHours.call())
	for _i in range(disasters.size() - 1, -1, -1):
		var _disaster: Dictionary = disasters[_i]
		if _hour >= float(_disaster["untilHour"]):
			disasters.remove_at(_i)
			DispatchEnd(_disaster)


## 到期落地先问分帧预算：多个灾同一拍到期时不许一口气全落地。
## 落地本身是原子的（一路 tween 到落地回调），切不进内部，所以只能控同一帧落几个。
func DispatchEnd(disaster: Dictionary) -> void:
	var _budget: Variant = Kernel.Jobs
	if _budget != null and is_instance_valid(_budget):
		_budget.call("TryRun", "灾落地", EndTyphoon.bind(disaster))
		return
	EndTyphoon(disaster)


## 龙卷风的屏幕层：把台风底部格心投影到屏幕，起风淡入、结束淡出，位置跟着镜头走。
## 风柱本身是 shader 画的，不依赖被卷物件是否在视野里。
func UpdateTyphoonVisual(delta: float) -> void:
	if tornDown:
		return
	var _material := typhoonRect._material as ShaderMaterial
	if _material == null:
		return
	# 无灾且已淡完：风柱是隐的，move_toward 和四次 uniform 都没有意义，整段跳过。
	# 起风那一拍 active 变真、淡出最后一拍 _typhoon_fade 归零，两头都不漏。
	if disasters.is_empty() and typhoonFade <= 0.0:
		return
	var _active := not disasters.is_empty() and mapRoot != null and mapClip != null
	if _active:
		var _disaster: Dictionary = disasters[0]
		var _base := WORLD_LOGIC.CellCenter(Vector2i(_disaster["center"]), mapH, tile)
		typhoonVisualCenter = mapRoot.position + _base * cameraZoom
		_material.set_shader_parameter("baseRadius",
			float(_disaster["radius"]) * CELL_DIAGONAL * cameraZoom * 0.50)
		_material.set_shader_parameter("heightPx", 900.0 * cameraZoom)
	typhoonFade = move_toward(typhoonFade, 1.0 if _active else 0.0, delta * 1.6)
	typhoonRect.visible = typhoonFade > 0.005
	if not typhoonRect.visible:
		return
	_material.set_shader_parameter("rect_px", typhoonRect.size)
	_material.set_shader_parameter("center", typhoonVisualCenter)
	_material.set_shader_parameter("strength", typhoonFade)


func SimulateTyphoon(disaster: Dictionary, delta: float) -> void:
	for _raw in disaster["items"]:
		var _item: Dictionary = _raw
		var _t := float(_item["t"]) + delta
		_item["t"] = _t
		if float(_item["intro"]) > 0.0:
			_item["intro"] = maxf(0.0, float(_item["intro"]) - delta)
			continue
		var _salt := float(_item["salt"])
		var _speed := float(_item["speed"]) * (1.0 + 0.28 * sin(_t * 0.7 + _salt))
		var _phase := float(_item["phase"]) - _speed * delta
		_item["phase"] = _phase
		var _depth := sin(_phase)
		var _wobble := 1.0 + float(_item["wobble"]) * sin(_t * 0.9 + _salt * 1.7)
		var _bob := sin(_t * float(_item["bobFreq"]) + _salt) * float(_item["bobAmp"])
		_item["pos"] = (_item["anchor"] as Vector2) + Vector2(
			cos(_phase) * float(_item["rx"]) * _wobble,
			-float(_item["alt"]) + _depth * float(_item["ry"]) + _bob)
		_item["scale"] = 1.0 + 0.30 * _depth
		_item["rotation"] = float(_item["rotation"]) + float(_item["spin"]) * delta


## 视野里才挂 token；中途走进来直接按当前相位补画，不做拔起动画。
func SyncTornadoTokens(disaster: Dictionary, viewRect: Rect2) -> void:
	if mapRoot == null:
		return
	for _raw in disaster["items"]:
		var _item: Dictionary = _raw
		var _screen := mapRoot.position + (_item["pos"] as Vector2) * cameraZoom
		var _inView := viewRect.has_point(_screen)
		var _token = _item.get("token")
		var _live := _token is Control and is_instance_valid(_token)
		if _inView and not _live:
			SpawnTornadoToken(_item, false)
			continue
		if not _inView and _live:
			ReleaseTornadoToken(_item)
			continue
		if not _live or float(_item["intro"]) > 0.0:
			continue
		var _control := _token as Control
		_control.position = (_item["pos"] as Vector2) - _control.size * 0.5
		var _s := float(_item["scale"])
		_control.scale = Vector2(_s, _s)
		_control.rotation = float(_item["rotation"])
		var _depth := sin(float(_item["phase"]))
		_control.z_index = 2000 + int(_depth * 200.0)


func SpawnTornadoToken(item: Dictionary, fromGround: bool) -> void:
	var _pool = Pool()
	if _pool == null:
		return
	var _spec: Dictionary = item["spec"]
	var _key: StringName = _spec.get("key", &"")
	objectStream.EnsurePoolKey(_key)
	var _token := _pool.Acquire(_key, objectsLayer) as Control
	if _token == null:
		return
	objectStream.ApplyToken(_token, _spec)
	# 影子是缝在物件底部的子节点，跟着飞就挂在半空；飞行期间不画。
	var _shadow := _token.get_node_or_null("Shadow") as TextureRect
	if _shadow != null:
		_shadow.visible = false
	# 被台风卷上天的树由台风自己转，不再叠一层风摆（与落地垃圾同一口径）。
	var _flyingSprite := _token.get_node_or_null("Sprite") as TextureRect
	if _flyingSprite != null:
		_flyingSprite.material = null
	_token.visible = true
	_token.pivot_offset = _token.size * 0.5
	_token.set_meta("tornado", true)
	item["token"] = _token
	item["intro"] = 0.0
	if fromGround:
		_token.position = WORLD_LOGIC.ObjectPos(Vector2i(item["cell"]), _token.size,
			str(_spec.get("type", "")), mapH, tile)
		_token.scale = Vector2.ONE
		_token.rotation = 0.0
		LaunchTornadoToken(item)
	else:
		_token.position = (item["pos"] as Vector2) - _token.size * 0.5
		var _s := float(item["scale"])
		_token.scale = Vector2(_s, _s)
		_token.rotation = float(item["rotation"])


## 起风瞬间就在画面里的东西：从原地被吸进环流；中途进场的直接按当前相位出现。
func LaunchTornadoToken(item: Dictionary) -> void:
	var _token = item.get("token")
	if not (_token is Control) or not is_instance_valid(_token):
		return
	var _control := _token as Control
	var _anchor: Vector2 = item["anchor"]
	var _phase := float(item["phase"])
	var _target := _anchor + Vector2(
		cos(_phase) * float(item["rx"]),
		-float(item["alt"]) + sin(_phase) * float(item["ry"]))
	item["pos"] = _target
	item["intro"] = 0.55
	var _startScale := 1.0 + 0.30 * sin(_phase)
	var _tween := _control.create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(_control, "position", _target - _control.size * 0.5, 0.55) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_control, "scale", Vector2(_startScale, _startScale), 0.55)
	item["tween"] = _tween


func ReleaseTornadoToken(item: Dictionary) -> void:
	var _tween = item.get("tween")
	if _tween is Tween and _tween.is_valid():
		_tween.kill()
	item["tween"] = null
	var _token = item.get("token")
	item["token"] = null
	item["intro"] = 0.0
	if not (_token is Control) or not is_instance_valid(_token):
		return
	var _control := _token as Control
	if _control.has_meta("tornado"):
		_control.remove_meta("tornado")
	var _pool = Pool()
	if _pool != null:
		_pool.Release(StringName(str(_control.get_meta("poolKey", ""))), _control)
	else:
		_control.queue_free()


## 台风结束：空中的东西全部落到灾区内随机一格，落地状态按格存下来；
## 视野里的当场掉，视野外的等玩家进视野再按状态画。
func EndTyphoon(disaster: Dictionary) -> void:
	var _blocked: Dictionary = {}
	for _raw in disaster["items"]:
		var _item: Dictionary = _raw
		var _cell: Vector2i = _item["landCell"]
		if not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
			_cell = disaster["center"]
			_item["landCell"] = _cell
		_blocked[_cell] = true
		if not debris.has(_cell):
			debris[_cell] = []
		(debris[_cell] as Array).append({
			"spec": _item["spec"],
			"offset": _item["landOffset"],
			"scale": _item["landScale"],
			"rotation": _item["landRotation"],
		})
	for _rawCell in _blocked.keys():
		grid.set_point_solid(Vector2i(_rawCell), true)
	for _raw in disaster["items"]:
		var _item: Dictionary = _raw
		var _token = _item.get("token")
		if not (_token is Control) or not is_instance_valid(_token):
			ReleaseTornadoToken(_item)
			continue
		var _control := _token as Control
		_item["token"] = null
		var _tween = _item.get("tween")
		if _tween is Tween and _tween.is_valid():
			_tween.kill()
		_item["tween"] = null
		var _landing: Vector2 = WORLD_LOGIC.CellCenter(
			Vector2i(_item["landCell"]), mapH, tile) \
			+ (_item["landOffset"] as Vector2)
		var _drop := _control.create_tween()
		_drop.set_parallel(true)
		_drop.tween_property(_control, "position", _landing - _control.size * 0.5,
			randf_range(0.45, 0.8)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_drop.tween_property(_control, "scale",
			Vector2(float(_item["landScale"]), float(_item["landScale"])), 0.7)
		_drop.tween_property(_control, "rotation", float(_item["landRotation"]), 0.7)
		# 落地那件东西归物件件结算（还池 + 按垃圾状态重挂），直调不再经视图壳。
		_drop.chain().tween_callback(objectStream.SettleDebris.bind(_control, _item["landCell"]))
	if rangeActive.call():
		closeMoveRange.call()
	EnsureDisasterExit(_blocked)
	resort.call()
	updateMinimap.call()
	showCellInfo.call(heroCell.call())
	if _blocked.is_empty():
		setHint.call("台风停了")
	else:
		setHint.call("台风停了：%d 件东西堆在地上" % _blocked.size())
	GridRev += 1


## 台风能卷的只有植物和小石头：树、灌木，以及单个的小石头；大石头和土丘都不动。
## 公开：排班挑落点经 sim.area_has_liftable → 本件 is_wind_liftable 判定。
func IsWindLiftable(obj: Dictionary) -> bool:
	var _type := str(obj.get("type", ""))
	if _type == "rock":
		return str(obj.get("variant", "one")) == "one"
	if _type != "prop":
		return false
	var _variant := str(obj.get("variant", ""))
	return _variant.begins_with("tree_") or WIND_LIFT_PROPS.has(_variant)


func IsQuakeBuilding(obj: Dictionary) -> bool:
	if obj.is_empty():
		return false
	var _type := str(obj.get("type", ""))
	if _type == "town":
		return true
	return _type == "prop" and QUAKE_FALL_PROPS.has(str(obj.get("variant", "")))


## 地震把房子震塌：绕中心歪倒、往下沉一点，落地保持这个姿势，和台风吹落的房子一个样子。
func CollapseBuildings(doomed: Dictionary) -> void:
	for _rawCell in doomed.keys():
		var _cell: Vector2i = _rawCell
		var _obj: Dictionary = objectsByCell.get(_cell, {})
		if not IsQuakeBuilding(_obj):
			continue
		for _rawToken in objectStream.CellTokens().get(_cell, []):
			if not (_rawToken is Control) or not is_instance_valid(_rawToken):
				continue
			var _token := _rawToken as Control
			_token.pivot_offset = _token.size * 0.5
			var _angle := randf_range(0.25, 0.95) * (1.0 if randf() < 0.5 else -1.0)
			var _tween := _token.create_tween()
			_tween.set_parallel(true)
			_tween.tween_property(_token, "rotation", _angle, randf_range(0.5, 0.85)) \
				.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			_tween.tween_property(_token, "position",
				_token.position + Vector2(randf_range(-24.0, 24.0), randf_range(26.0, 54.0)), 0.7) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			_tween.tween_property(_token, "scale", Vector2(0.96, 0.96), 0.7)


func DisasterCells(center: Vector2i, radius: int) -> Dictionary:
	var _cells: Dictionary = {}
	for _dy in range(-radius, radius + 1):
		for _dx in range(-radius, radius + 1):
			var _cell := center + Vector2i(_dx, _dy)
			if WORLD_LOGIC.InBounds(_cell, mapW, mapH):
				_cells[_cell] = true
	return _cells


## 换地表：map.tiles 直改 + 地表类型图打点（小地图下一帧就是新地表）。
func ScarTerrain(doomed: Dictionary, terrainId: int) -> void:
	var _tiles: Array = map.get("tiles", [])
	var _pixel := Color(float(terrainId) / 255.0, 0.0, 0.0, 1.0)
	for _rawCell in doomed.keys():
		var _cell: Vector2i = _rawCell
		(_tiles[_cell.y] as Array)[_cell.x] = terrainId
		if typeImage != null:
			typeImage.set_pixel(_cell.x, _cell.y, _pixel)
	if typeTexture != null and typeImage != null:
		typeDirty = true


## 帧末把攒下的地表改动一次传完。挂在 RenderingServer.frame_post_draw 上：
## 那时这一帧已经呈现，驱动不必再等绘制跑完；同一句 update 帧中间要 300ms，帧末只要零点几毫秒。
func FlushTypeTexture() -> void:
	if not typeDirty:
		return
	typeDirty = false
	if typeTexture == null or typeImage == null:
		return
	var _started := Time.get_ticks_usec()
	typeTexture.update(typeImage)
	var _perf: Variant = Kernel.Perf
	if _perf != null:
		_perf.call("NoteSpan", "灾:地表上传(帧末)", Time.get_ticks_usec() - _started)


func TerrainName(terrainId: int) -> String:
	var _names: Array = ADVENTURE_MODEL_DEFINE.TERRAIN_NAMES
	return str(_names[terrainId]) if terrainId >= 0 and terrainId < _names.size() else ""


## 地震/台风封路后兜底：若灾外已无可达格，就沿英雄某个方向砸穿一条出路。
## 英雄格读的是视图注入的查询（同步函数内不会变，先取一次）。
func EnsureDisasterExit(doomed: Dictionary) -> void:
	var _hero: Vector2i = heroCell.call()
	# 只有"可达格全在灾区里"才算被封死。所以 BFS 收到"灾区格数+1"就够：
	# 多出那一格按鸽笼原理必然在灾区外，结论已经出完，地图再大也不用扫全图
	# （2026-11-03 实测：扫满 4096 格要 263 毫秒，是地震卡一下的唯一大头）。
	var _cap := doomed.size() + 1
	var _reachable: Dictionary = WORLD_LOGIC.ComputeMoveRange(
		_hero, grid, gatePairs, mapW, mapH, 4096, _cap)
	if _reachable.size() >= _cap:
		return
	for _rawCell in _reachable.keys():
		if not doomed.has(_rawCell):
			return
	for _rawDir in WORLD_LOGIC.NEIGHBORS:
		var _dir: Vector2i = _rawDir
		var _outside := _hero + _dir * (lastDisasterRadius + 1)
		if not WORLD_LOGIC.InBounds(_outside, mapW, mapH) or grid.is_point_solid(_outside):
			continue
		for _step in range(1, lastDisasterRadius + 1):
			grid.set_point_solid(_hero + _dir * _step, false)
		return


func Pool():
	return poolManager
