extends Node2D

## 物件流式件（结构优化清单 10.2"搬家"任务 #8）：
## 物件采集与规格（_object_spec 一族）、流式铺开（_stream_rect/_stream_cells）、
## 格 token 的取还（_acquire_cell/_release_cell 一族）、物件池注册、地震碎石散落与台风垃圾落地结算。
## 从 world_view.gd 原样搬来，行为零改动，只改了"依赖从哪来"：
##   · 场景节点（%Objects 立绘父层、迷雾件、PoolMgr、%MapRoot/%MapClip）一律 setup/configure_map 显式传入；
##   · 贴图/图标装载走 texture_loader/icon_loader Callable（原 Kernel.Assets.*），
##     阴影纹理/贴图适配/alpha 采样/压暗/重排序走视图注入的 Callable（这些还被英雄/天气共用）；
##   · map 与四份共享登记（_objects_by_cell/_grid_footprints/_debris/_scorched）按 Dictionary
##     引用共享：所有权在视图（灾害/寻路/格信息还在读写），本件只按原逻辑读写同一份。
##   · 本件自有的登记（_specs/_cell_tokens/_stream_cells/_stream_rect/_pool_keys/模板缓存）
##     数据归本件；视图旧读者经 specs()/cell_tokens()/stream_cells()/stream_rect() 拿活引用。
## 不找视图、不引用 world_view 类型；装载进度走 signal build_progress 上抛。
## 节拍不变：update_streaming 仍由视图逐帧驱动；build_objects_staged 是装载期分帧协程。
## 2026-11 增量：update_streaming 只处理新旧可视矩形的差集（只收离开的格、只挂新进的格），
## 层序也只排变更子集（本件自留一份有序缓存，按视图同一把键把进出 token 插拔后顺次写 z）。
## 2026-11 懒树：地图面积 > 256×256（65536 格）时，森林树立绘 spec 不再整图预建：
## 跳过 build_objects_staged 的整图树行循环，树格进流式矩形（且已探雾）时按树哈希现场建并写回 _specs。
## map object（山/石/建筑/矿/资源）的 spec 与 footprint 仍全图预建；≤256 走整图预建旧路径。
## 树格判定/树落脚点由本件静态函数共享（forest_tree_hash / tree_perch_pos），鸟件与视图不再各抄一份。
## 2026-11 占地覆盖索引：物件 footprint 的每一格都映射回锚点格（_cover_anchors，一格可对应多个锚点）。
## 挂载判据从"只看锚点格"改为"本格已探索，或覆盖本格的任一锚点已探索"——山体/建筑/矿洞的一角
## 进了已探索区，token 就挂到锚点上（token 仍只在锚点，不按格复制）；完全未探索的 footprint 不挂。
## 揭雾路径（reveal_cover_tokens）与流式路径共用这套判据，可视矩形没变也能补挂。

@warning_ignore("shadowed_global_identifier")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
@warning_ignore("shadowed_global_identifier")
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")

## 物件 token 池参数（原 world_view.POOL_RESIDENT/POOL_TTL）。
const POOL_RESIDENT := 10
const POOL_TTL := 300.0
## 懒树阈值：地图面积（格）超过这个数才把森林树立绘推迟到进视野时现建；≤256×256 保持整图预建。
const LAZY_TREE_AREA := 65536
## 懒树开局热身：每个树池 key 先备这么多 token（首次注册的常驻预热之外再补一批）。
const TREE_POOL_PREWARM := 12
## 装载分片时长（原 world_view.LOAD_SLICE_US）：每片让出一帧刷进度条。
const LOAD_SLICE_US := 8000
## 树/灌木的摆动幅度比例（原 world_view.WIND_SWAY_RATIO）。
const WIND_SWAY_RATIO := 0.06
## 立绘本身画歪了的回正：只动少数几档。按不透明像素量过各树种的"顶心比底心横移"，
## 秋树 121px ≈ 30°（站着像要倒），花树/松树 9° 上下、其余在 6° 以内——只回正秋树。
## 值 = [回正角度(度，负数往左扳), 轴心横向占比]；轴心纵向固定在底边。
## 轴心取树干落地点而不是画框底心：绕底心转会连树根一起滑出格子，影子也对不上。
const ART_TILT_FIX := {
	"treeAutumn": [-20.0, 0.13],
}
## 森林树随机表（原 world_view.FOREST_TREES）。
const FOREST_TREES := [
	{"key": "treePine", "height": 230.0},
	{"key": "treeGreen", "height": 215.0},
	{"key": "treeYellow", "height": 210.0},
	{"key": "treeAutumn", "height": 220.0},
]
## 礁石浪花：按比例在 2 倍尺寸上烘一遍，缩放显示时边缘自然发虚（原 REEF_RING_SCALE）。
const REEF_RING_SCALE := 2
## 纹理四周留白（纹理像素），让浪花不会贴到贴图边上被裁掉（原 REEF_RING_PAD）。
const REEF_RING_PAD := 10
## 地震碎石总量上限（原 world_view.QUAKE_DEBRIS_CAP）：反复震只复用旧的，不无限堆。
const QUAKE_DEBRIS_CAP := 14
## 增量重排的兜底闸：一次跨格变动超过这么多格（远跳/整块换视野）就退回视图整层重排，
## 少量进出（普通走一格）才走缓存插拔；免得插入次数多到不如一次 sort_custom。
const ORDER_SPAN_LIMIT := 640
## 层序键写在节点上的 meta（与缓存比对用；对不上说明这张 token 挪过位，要重新插回）。
const ORDER_KEY_META := &"streamOrder"
## 建筑占地采样网格：与视图 alpha 缩略图同尺寸，采样坐标不用来回换算。
const FOOTPRINT_MASK := 96
## 地面接触带厚度（格高）：只认立绘最底下这一条贴地带。立绘是 2.5D 透视图，
## 屋顶/屋檐/墙面画在贴着地面的那一块"上面"，按屏幕像素直接反投影会算到房子外侧的空地，
## 这一条只取柱脚真正落地的那一段（用户 11-04：透视要算进去，外面那圈不是障碍）。
const FOOTPRINT_BAND_TILES := 0.75
## 哪一列算"有地面的列"：底轮廓离全图最低点超过这个格数，就是挂在半空的屋檐/草穗，不算。
const FOOTPRINT_GROUND_TOL_TILES := 1.75
## 底轮廓往上连续多厚才算实心底：细丝、薄檐、垂下来的草穗不算地面。
const FOOTPRINT_MIN_RUN_TILES := 0.45
## 一格菱形里贴地带占多少才算占地。
const FOOTPRINT_COVER := 0.22
## 占地采样范围（格）：房子在格里的最大半宽/进深都不可能超过这个数。
const FOOTPRINT_SCAN_RADIUS := 8
const FOOTPRINT_SAMPLE_GRID := 9

## 装载进度上抛：视图接到 _set_loading(ratio, label) 刷进度条。
signal BuildProgress( ratio: float, label: String)

## —— 场景引用与依赖（setup 传入，不找视图）——
var objectsLayer: Node2D = null
var fogLayer = null
var poolManager = null
var tileW := 176.0
var tileH := 88.0
var tile := Vector2(176.0, 88.0)
var cameraZoom := 0.50
var viewMargin := 8
var propHeights: Dictionary = {}
## 数据表里手填的立绘尺寸：world_key -> Vector2(宽,高)；没有就按默认高度/宽度上限。
var artSizes: Dictionary = {}
## 数据表里手填的立绘下移：world_key -> 像素。只影响填了值的那一行，别的物件不挪。
var artOffsets: Dictionary = {}
var scorchedTint := Color(0.40, 0.38, 0.36)
var heroSize := Vector2(150, 176)
var heroArtScale := 0.8
var windMaterial: ShaderMaterial = null
## 贴图/图标装载：原 Kernel.Assets.LoadTexture / load_icon。
var textureLoader: Callable
var iconLoader: Callable
## 视图注入的共享工艺函数（英雄/天气还在用原件）：柔边落影、贴图适配、alpha 采样、
## token 压暗（雾/遮挡合成）、重排序。
var softShadowTexture: Callable
var fitTexture: Callable
var alphaAt: Callable
var applyTokenAlpha: Callable
var resort: Callable

## —— 地图数据（configure_map 每次装载传入；Dictionary 按引用共享）——
var map: Dictionary = {}
var mapW := 64
var mapH := 64
var mapRoot: Node2D = null
var mapClip: Control = null
## 格 -> 原始物件数据（视图持有所有权：灾害增删、格信息、鸟落点都在读）。
var objectsByCell: Dictionary = {}
## 格 -> 封路偏移数组（视图持有所有权：寻路、灾害清道在读写）。
var gridFootprints: Dictionary = {}
## 手动交互设定（全局表）：有手动障碍的物件类型，占地以手画格为准。
var interactShapes: Dictionary = {}
## 数据表里选的立绘（key -> art/...）：没选的物件继续走默认路径。
var artOverrides: Dictionary = {}
## 物件仓库：两张登记由它持有，这里只按引用读写；运行期增删走它的信号。
var store = null
## 本格物件对应的那份立绘规格：拆件时只摘自己那份，不误伤同格的树。
var objectSpecs: Dictionary = {}
## 格 -> 台风垃圾条目（视图持有所有权：灾害写，本件进视野时复现）。
var debris: Dictionary = {}
## 格 -> 雷击压暗标记（视图持有所有权：灾害写，本件挂 token 时读）。
var scorched: Dictionary = {}

## —— 以下成员与 world_view 原名一一对应，搬来未改，数据归本件 ——
var cellTokens: Dictionary = {}
var specs: Dictionary = {}
## 占地格 -> 锚点格数组（覆盖索引）：footprint 的每一格都能找回压着它的物件锚点。
## 同一格被多座山/建筑压着时按数组存，谁都不丢；树与 1 格物件没有 footprint，不登记
## （它们的锚点就是本格，老判据已经覆盖）。≤256 与 >256 走同一条登记路径。
var coverAnchors: Dictionary = {}
## 本次装载是否走懒树（面积 > LAZY_TREE_AREA）；≤256 为 false，整图预建。
var lazyTrees := false
## 懒树已建过 spec 的格：只建一次。台风卷走后 spec 被 erase，靠这张表防止重进视野时"复活"。
var treeDone: Dictionary = {}
var streamCells: Dictionary = {}
var streamRect := Rect2i(0, 0, 0, 0)
## 增量重排缓存：参与层序的节点（Control 立绘 + fish_fx 鱼跳）按视图 _resort_sprites 同一把键
## （下沿 Y 升序、同 Y 按 X 降序）排好的两份平行表 + 是否已建立。跨格只插拔进出视野的 token。
var orderNodes: Array = []
var orderKeys: Array = []
var orderReady := false
var poolKeys: Dictionary = {}
## 装载期纹理路径登记（进度文案用"模板 N 种"）。
var texturePaths: Dictionary = {}
## 建筑/山石 alpha 覆盖采样缓存：贴图实例 id -> 偏移数组。
var buildingFootprints: Dictionary = {}
var massFootprints: Dictionary = {}
## 礁石浪花缓存：贴图实例 id -> 烘好的浪花纹理。
var reefRings: Dictionary = {}


## 依赖显式传入（原 world_view 的 @onready 引用、常量与 Kernel 调用，改为这里收参数）：
##   objects_layer_node  = %Objects（物件 token 父层，pool.Acquire 挂树用）
##   fog_layer_node      = fog_minimap_layer 实例（is_explored/clear_rock_cells/mark_rock_cell）
##   pool_manager_node   = PoolMgr.Instance
##   tile_w/tile_h/tile  = TILE_W/TILE_H/TILE
##   camera_zoom/view_margin = CAMERA_ZOOM/VIEW_MARGIN（可视格矩形计算用）
##   prop_heights        = PROP_HEIGHTS（视图自留一份，这里收同一份引用）
##   scorched_tint       = SCORCHED_TINT（雷击压暗色）
##   hero_size/hero_art_scale = HERO_SIZE/HERO_ART_SCALE（怪立绘定高基准）
##   wind_material       = _wind_material（树/灌木摆动 shader；可能为 null，原件判空照搬）
##   texture_loader      = Kernel.Assets.LoadTexture
##   icon_loader         = Kernel.Assets.LoadIcon
##   soft_shadow_texture = 视图 _soft_shadow_texture（英雄落影共用原件）
##   fit_texture         = 视图 _fit_texture（英雄/天气共用原件）
##   alpha_at            = 视图 _alpha_at（天气影子/英雄遮挡共用原件）
##   apply_token_alpha   = 视图 _apply_token_alpha（雾/遮挡 alpha 合成）
##   resort              = 视图 _resort_sprites（挂/收 token 后重排序）
func Setup(objectsLayerNode: Node2D, fogLayerNode, poolManagerNode,
		tileW: float, tileH: float, tile: Vector2, cameraZoom: float, viewMargin: int,
		propHeights: Dictionary, scorchedTint: Color, heroSize: Vector2, heroArtScale: float,
		windMaterial: ShaderMaterial, textureLoader: Callable, iconLoader: Callable,
		softShadowTexture: Callable, fitTexture: Callable, alphaAt: Callable,
		applyTokenAlpha: Callable, resort: Callable) -> void:
	objectsLayer = objectsLayerNode
	fogLayer = fogLayerNode
	poolManager = poolManagerNode
	tileW = tileW
	tileH = tileH
	tile = tile
	cameraZoom = cameraZoom
	viewMargin = viewMargin
	propHeights = propHeights
	scorchedTint = scorchedTint
	heroSize = heroSize
	heroArtScale = heroArtScale
	windMaterial = windMaterial
	textureLoader = textureLoader
	iconLoader = iconLoader
	softShadowTexture = softShadowTexture
	fitTexture = fitTexture
	alphaAt = alphaAt
	applyTokenAlpha = applyTokenAlpha
	resort = resort


## 世界滚轮缩放：可视格矩形按新缩放重算（调用方随后 update_streaming）。
func SetCameraZoom(zoom: float) -> void:
	cameraZoom = zoom


## 全局交互设定（入口点/手动障碍）。必须在 build_objects_staged 之前灌进来：
## 占地是在建规格时算的，晚灌不补算。
func SetInteractShapes(shapes: Dictionary) -> void:
	interactShapes = shapes


func SetArtSizes(sizes: Dictionary) -> void:
	artSizes = sizes


func SetArtOffsets(offsets: Dictionary) -> void:
	artOffsets = offsets


func SetArtOverrides(overrides: Dictionary) -> void:
	artOverrides = overrides


## 每次装载新地图时调用（对应原 world_view 装载流程里 map/_map_w/_map_h 赋值之后）：
## 地图数据与共享登记按引用灌进来；共享登记的所有权仍在视图。
func ConfigureMap(mapData: Dictionary, mapW: int, mapH: int,
		mapRootNode: Node2D, mapClipNode: Control,
		objectsByCell: Dictionary, gridFootprints: Dictionary,
		debris: Dictionary, scorched: Dictionary, store = null) -> void:
	map = mapData
	mapW = mapW
	mapH = mapH
	lazyTrees = mapW * mapH > LAZY_TREE_AREA
	# 覆盖索引是按图的登记，换图先清；随后 build_objects_staged 逐件重填。
	coverAnchors.clear()
	mapRoot = mapRootNode
	mapClip = mapClipNode
	objectsByCell = objectsByCell
	gridFootprints = gridFootprints
	store = store
	debris = debris
	scorched = scorched


## 摘件：交还全部 token、清空自有登记与缓存；场景节点与共享登记归视图，这里不碰。
## 共享登记（_objects_by_cell 等）是引用，clear 归视图负责，这里只放开引用。
func Teardown() -> void:
	ReleaseAllTokens()
	cellTokens.clear()
	specs.clear()
	coverAnchors.clear()
	treeDone.clear()
	lazyTrees = false
	streamCells.clear()
	streamRect = Rect2i(0, 0, 0, 0)
	OrderClear()
	poolKeys.clear()
	texturePaths.clear()
	buildingFootprints.clear()
	massFootprints.clear()
	reefRings.clear()
	map = {}
	mapRoot = null
	mapClip = null
	objectsByCell = {}
	gridFootprints = {}
	store = null
	objectSpecs.clear()
	debris = {}
	scorched = {}


## —— 只读访问器：视图旧读者（灾害/鸟/鱼窝/探针）经这里拿活引用 ——
## 格 -> 立绘规格数组（活引用，原 _specs）。
func Specs() -> Dictionary:
	return specs


## 格 -> token 数组（活引用，原 _cell_tokens）。
func CellTokens() -> Dictionary:
	return cellTokens


## 当前铺开的格子集（活引用，原 _stream_cells）。
func StreamCells() -> Dictionary:
	return streamCells


## 当前可视格矩形（原 _stream_rect）。
func StreamRect() -> Rect2i:
	return streamRect


## 占地格 -> 锚点格数组（活引用，探针与揭雾路径读）。
func CoverAnchors() -> Dictionary:
	return coverAnchors


## —— 树格判定（本件懒建、鸟落点、台风选点共用这一份，不各抄一份会漂的哈希）——
## 森林树格判定：地形 FOREST 且树哈希 %100<65。命中返回 _tree_spec 用的那份哈希，非树格返回 -1。
static func ForestTreeHash(mapData: Dictionary, cell: Vector2i) -> int:
	if WORLD_LOGIC.TerrainAt(mapData, cell) != ADVENTURE_MODEL_DEFINE.FOREST:
		return -1
	var _treeHash := absi((cell.x * 2654435761) ^ (cell.y * 40503))
	if _treeHash % 100 >= 65:
		return -1
	return _treeHash


## 树格落脚点（立绘底边中心）：与 acquire_cell 写 token.position 同口径。
## object_pos(…, size, "tree") + (size.x/2, size.y) 和立绘尺寸无关，等于格心 + 树的抬升。
static func TreePerchPos(cell: Vector2i, mapH: int, tile: Vector2) -> Vector2:
	return WORLD_LOGIC.ObjectPos(cell, Vector2.ZERO, "tree", mapH, tile)


## 这一格当前有没有树：树哈希命中，且懒树"还没建过"或"建过后 spec 仍在"（台风卷走的不算）。
## 用树哈希判定，不要求 spec 已建；≤256 整图预建时等价于查 specs。
func HasTreeAt(cell: Vector2i) -> bool:
	if ForestTreeHash(map, cell) < 0:
		return false
	if not lazyTrees:
		return SpecsHaveTree(cell)
	if not treeDone.has(cell):
		return true
	return SpecsHaveTree(cell)


## 这一片（center ± radius 的方块）有没有树：台风选点用，懒树格按哈希判，不看 spec 建没建。
func AreaHasTree(center: Vector2i, radius: int) -> bool:
	for _dy in range(-radius, radius + 1):
		for _dx in range(-radius, radius + 1):
			var _cell := center + Vector2i(_dx, _dy)
			if WORLD_LOGIC.InBounds(_cell, mapW, mapH) and HasTreeAt(_cell):
				return true
	return false


## 把 center ± radius 方块里的树 spec 当场建好：台风选点按树哈希挑中，起卷却只读 specs，
## 不先确保懒树格就会"挑中却卷不起东西"。≤256 整图已预建，_lazy_trees 为 false 时 no-op；
## 已建过的格 _ensure_tree_spec 会跳过，卷走后也不会因重进视野复活。
func EnsureTreesInRect(center: Vector2i, radius: int) -> void:
	if not lazyTrees:
		return
	for _dy in range(-radius, radius + 1):
		for _dx in range(-radius, radius + 1):
			var _cell := center + Vector2i(_dx, _dy)
			if WORLD_LOGIC.InBounds(_cell, mapW, mapH) and ForestTreeHash(map, _cell) >= 0:
				EnsureTreeSpec(_cell)


## 这一格的 spec 里有没有树（树 spec 只会由整图预建或懒建产生）。
func SpecsHaveTree(cell: Vector2i) -> bool:
	for _raw in specs.get(cell, []):
		if str((_raw as Dictionary).get("type", "")) == "tree":
			return true
	return false


func BuildObjectsStaged() -> void:
	ReleaseAllTokens()
	if store == null:
		objectsByCell.clear()
	cellTokens.clear()
	specs.clear()
	coverAnchors.clear()
	treeDone.clear()
	streamCells.clear()
	streamRect = Rect2i(0, 0, 0, 0)
	OrderClear()
	fogLayer.ClearRockCells()
	texturePaths.clear()
	if store == null:
		gridFootprints.clear()
	var _objects: Array = store.all() if store != null else map.get("objects", [])
	var _total := mapH + _objects.size()
	var _done := 0
	var _deadline := Time.get_ticks_usec() + LOAD_SLICE_US
	if lazyTrees:
		# 大图懒树：整图树行循环跳过（树 spec 进视野时现建），进度按行数记账；map object 仍全量登记。
		_done = mapH
		WarmTreeTemplates()
	else:
		for _y in range(mapH):
			CollectTreeRow(_y)
			_done += 1
			if Time.get_ticks_usec() >= _deadline:
				BuildProgress.emit(0.84 + 0.10 * float(_done) / float(maxi(_total, 1)),
					"登记树木 %d/%d · 模板 %d 种" % [_y + 1, mapH, texturePaths.size()])
				await get_tree().process_frame
				_deadline = Time.get_ticks_usec() + LOAD_SLICE_US
	for _i in range(_objects.size()):
		if _objects[_i] is Dictionary:
			CollectMapObject(_objects[_i])
		_done += 1
		if Time.get_ticks_usec() >= _deadline:
			BuildProgress.emit(0.84 + 0.10 * float(_done) / float(maxi(_total, 1)),
				"登记物件 %d/%d · 模板 %d 种" % [_i + 1, _objects.size(), texturePaths.size()])
			await get_tree().process_frame
			_deadline = Time.get_ticks_usec() + LOAD_SLICE_US


func CollectTreeRow(y: int) -> void:
	for _x in range(mapW):
		var _cell := Vector2i(_x, y)
		var _treeHash := ForestTreeHash(map, _cell)
		if _treeHash >= 0:
			AddSpec(_cell, TreeSpec(_treeHash))


func CollectMapObject(obj: Dictionary) -> void:
	var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	if _cell.x < 0:
		return
	if store == null:
		# 测试夹具直接灌字典时保持旧路径；正式路径由仓库在装载/新增时登记。
		objectsByCell[_cell] = obj
	var _spec := ObjectSpec(obj)
	AddSpec(_cell, _spec)
	objectSpecs[_cell] = _spec
	if str(obj.get("type", "")) == "prop" and ADVENTURE_MODEL_DEFINE.ROCK_FOOTPRINT_PROPS.has(str(obj.get("variant", ""))):
		fogLayer.MarkRockCell(_cell, str(obj.get("variant", "")))
	var _footprint := ObjectFootprint(obj, _spec)
	if not _footprint.is_empty():
		if store != null:
			store.SetFootprint(_cell, _footprint)
		else:
			gridFootprints[_cell] = _footprint
		RegisterCoverage(_cell, _footprint)


## 仓库增件：建规格、算占地、在视野内立刻挂 token。
func OnObjectAdded(obj: Dictionary, cell: Vector2i) -> void:
	CollectMapObject(obj)
	if not streamCells.has(cell) or not fogLayer.IsExplored(cell):
		return
	if AcquireCell(cell):
		FlushOrder()


## 仓库拆件：只摘这件自己的规格，同格的树等其它规格保留；覆盖索引按锚点摘。
func OnObjectRemoved(obj: Dictionary, cell: Vector2i, _footprint: Array) -> void:
	var _spec: Variant = objectSpecs.get(cell)
	if _spec != null:
		var _kept: Array = []
		for _raw in specs.get(cell, []):
			if _raw is Dictionary and is_same(_raw, _spec):
				continue
			_kept.append(_raw)
		if _kept.is_empty():
			specs.erase(cell)
		else:
			specs[cell] = _kept
		objectSpecs.erase(cell)
	UnregisterCoverage(cell)
	if str(obj.get("type", "")) == "prop":
		fogLayer.UnmarkRockCell(cell)
	ReleaseCell(cell)
	if streamCells.has(cell) and (specs.has(cell) or debris.has(cell)):
		AcquireCell(cell)
		FlushOrder()


## 覆盖索引反登记：把这一锚点从它占的每一格里摘掉，空数组一并删。
func UnregisterCoverage(anchor: Vector2i) -> void:
	for _rawCell in AnchorCells(anchor):
		var _cell: Vector2i = _rawCell
		var _anchors: Array = coverAnchors.get(_cell, [])
		if _anchors.is_empty():
			continue
		_anchors.erase(anchor)
		if _anchors.is_empty():
			coverAnchors.erase(_cell)


## 覆盖索引登记：footprint 的每一格（含锚点格自己）都记下"被哪个锚点压着"。
## 一格可以压着多件东西（山脚挨着建筑），按数组追加不覆盖；越界格不登记。
func RegisterCoverage(anchor: Vector2i, footprint: Array) -> void:
	CoverAdd(anchor, anchor)
	for _rawOff in footprint:
		var _off: Vector2i = _rawOff
		if _off == Vector2i.ZERO:
			continue
		var _cell := anchor + _off
		if not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
			continue
		CoverAdd(_cell, anchor)


func CoverAdd(cell: Vector2i, anchor: Vector2i) -> void:
	var _anchors: Array = coverAnchors.get(cell, [])
	if _anchors.is_empty():
		coverAnchors[cell] = [anchor]
		return
	if not _anchors.has(anchor):
		_anchors.append(anchor)


## 一个锚点对象占的格子：锚点格 + footprint（树/1 格物件只有锚点自己）。
func AnchorCells(anchor: Vector2i) -> Array:
	var _cells: Array = [anchor]
	var _offsets: Array = store.FootprintAt(anchor) if store != null else gridFootprints.get(anchor, [])
	for _rawOff in _offsets:
		var _off: Vector2i = _rawOff
		if _off == Vector2i.ZERO:
			continue
		var _cell := anchor + _off
		if WORLD_LOGIC.InBounds(_cell, mapW, mapH):
			_cells.append(_cell)
	return _cells


## 锚点对象的立绘该不该显示：锚点格已探索，或它占地范围内任一格已探索。
## 完全未探索的 footprint 返回 false（不会反向透出未探索区）。
func AnchorExposed(anchor: Vector2i) -> bool:
	if fogLayer.IsExplored(anchor):
		return true
	# 树与 1 格物件没有 footprint：锚点格没揭就是没揭，不用再扫占地格。
	var _hasFootprint: bool = store.HasFootprint(anchor) if store != null else gridFootprints.has(anchor)
	if not _hasFootprint:
		return false
	for _rawCell in AnchorCells(anchor):
		var _cell: Vector2i = _rawCell
		if fogLayer.IsExplored(_cell):
			return true
	return false


func AddSpec(cell: Vector2i, spec: Dictionary) -> void:
	if not specs.has(cell):
		specs[cell] = []
	(specs[cell] as Array).append(spec)


## 立绘本身画歪了的回正（见 ART_TILT_FIX）：把角度和轴心塞进 spec，apply_token 统一执行。
## 森林树（_tree_spec）和手工摆的景物树（prop 分支）各出一条 spec，两处都要调这个。
func ApplyArtTilt(spec: Dictionary, variant: String) -> void:
	var _tilt: Variant = ART_TILT_FIX.get(variant, null)
	if _tilt is Array:
		spec["artRotation"] = deg_to_rad(float((_tilt as Array)[0]))
		spec["artPivotX"] = float((_tilt as Array)[1])


func TreeSpec(hashValue: int) -> Dictionary:
	var _def: Dictionary = FOREST_TREES[hashValue % FOREST_TREES.size()]
	var _key := str(_def.get("key", "treePine"))
	var _path := "art/world/props/%s.webp" % _key
	var _texture: Texture2D = textureLoader.call(_path)
	texturePaths[_path] = true
	var _height := float(_def.get("height", 220.0)) * (0.9 + 0.2 * float((hashValue / 7) % 10) / 10.0)
	var _width := _height
	if _texture != null and _texture.get_height() > 0:
		_width = _height * float(_texture.get_width()) / float(_texture.get_height())
	var _size := Vector2(_width, _height)
	# 和物件同一条可见底边规则：树图底部若留透明行，也跟着下移，别浮在格子上。
	var _drawnRect: Rect2 = fitTexture.call(_size, _texture, Vector2.ZERO)
	var _artShift := Vector2(0.0, INTERACT_SHAPES.VisibleBottomRatio(_texture) * _drawnRect.size.y)
	_drawnRect.position += _artShift
	var _spec := {
		"key": StringName("tree:" + _key),
		"type": "tree",
		"path": _path,
		"texture": _texture,
		"drawn": _drawnRect,
		"artShift": _artShift,
		"size": _size,
		"nearest": false,
		"shadow": Vector2(minf(_width * 0.5, 120.0), maxf(10.0, _height * 0.09)),
		"ringTexture": null,
		"badge": {},
		"sway": _height * WIND_SWAY_RATIO,
	}
	ApplyArtTilt(_spec, _key)
	return _spec


## 懒树：这格是森林树格但树 spec 还没建时，现场建一份写进 _specs（进视野/揭雾路径共用）。
## _tree_done 记"建过"：台风把 spec 卷走后不再重建（否则卷飞的树会当场复活/重进视野复活）。
func EnsureTreeSpec(cell: Vector2i) -> void:
	if not lazyTrees or treeDone.has(cell):
		return
	var _treeHash := ForestTreeHash(map, cell)
	if _treeHash < 0:
		return
	treeDone[cell] = true
	AddSpec(cell, TreeSpec(_treeHash))


## 懒树开局热身：四色树贴图先读进缓存、四个池 key 先注册，再各备一批 token。
## 第一屏树进视野时只现建 spec，不再临场读盘/造节点。≤256 整图预建已覆盖，不走这里。
func WarmTreeTemplates() -> void:
	var _pool = Pool()
	for _raw in FOREST_TREES:
		var _def: Dictionary = _raw
		var _key := str(_def.get("key", "treePine"))
		var _path := "art/world/props/%s.webp" % _key
		textureLoader.call(_path)
		texturePaths[_path] = true
		var _poolKey := StringName("tree:" + _key)
		EnsurePoolKey(_poolKey)
		if _pool == null or objectsLayer == null:
			continue
		# 一次性取够再还：首次注册只预热 POOL_RESIDENT 个，这里补到 TREE_POOL_PREWARM。
		var _warm: Array = []
		for _i in range(TREE_POOL_PREWARM):
			var _token := _pool.Acquire(_poolKey, objectsLayer) as Control
			if _token == null:
				break
			_warm.append(_token)
		for _rawToken in _warm:
			_pool.Release(_poolKey, _rawToken as Control)


func ObjectSpec(obj: Dictionary) -> Dictionary:
	var _objectType := str(obj.get("type", ""))
	# 立绘尺寸/下移按这一份键查（和 _art_sizes / _art_offsets 同一口径）。
	var _artKey := ""
	var _spec := {
		"key": StringName(_objectType),
		"type": _objectType,
		"path": "",
		"texture": null,
		"drawn": Rect2(),
		"artShift": Vector2.ZERO,
		"size": Vector2(52, 52),
		"nearest": false,
		"shadow": Vector2.ZERO,
		"ringTexture": null,
		"badge": {},
	}
	match _objectType:
		"town":
			var _owner := str(obj.get("owner", ""))
			# 蓝城/金城各读各的行（town:blue / town:gold）；只配了一行 "town" 时回退共用。
			var _townKey := INTERACT_SHAPES.TownKeyForOwner(_owner)
			_artKey = _townKey
			var _townPath := str(artOverrides.get(_townKey, ""))
			if _townPath.is_empty():
				_townPath = str(artOverrides.get("town", ""))
			if _townPath.is_empty():
				_townPath = "art/world/towns/townBlue.webp" if _owner == "blue" else "art/world/towns/townGold.webp"
			var _townTexture: Texture2D = textureLoader.call(_townPath)
			texturePaths[_townPath] = true
			var _townExplicit: Variant = artSizes.get(_townKey)
			if not (_townExplicit is Vector2):
				_townExplicit = artSizes.get("town")
			var _townScale := ADVENTURE_MODEL_DEFINE.BUILDING_ART_SCALE
			var _townHeight := 380.0 * _townScale
			var _townWidth := 525.0 * _townScale
			if _townExplicit is Vector2 and (_townExplicit as Vector2).x > 0.0 and (_townExplicit as Vector2).y > 0.0:
				_townWidth = (_townExplicit as Vector2).x
				_townHeight = (_townExplicit as Vector2).y
			else:
				if _townTexture != null and _townTexture.get_height() > 0:
					_townWidth = _townHeight * float(_townTexture.get_width()) / float(_townTexture.get_height())
				if _townWidth > 560.0 * _townScale:
					_townWidth = 560.0 * _townScale
					if _townTexture != null and _townTexture.get_width() > 0:
						_townHeight = _townWidth * float(_townTexture.get_height()) / float(_townTexture.get_width())
			_spec["key"] = StringName("town:" + ("blue" if _owner == "blue" else "gold"))
			_spec["path"] = _townPath
			_spec["texture"] = _townTexture
			_spec["size"] = Vector2(_townWidth, _townHeight)
			_spec["shadow"] = Vector2(minf(_townWidth * 0.55, 280.0), maxf(16.0, _townHeight * 0.10))
		"monster":
			var _unitPath := EnemySprite(str(obj.get("enemyId", "")))
			if _unitPath.is_empty():
				var _h := absi(int(obj.get("x", 0)) * 31 + int(obj.get("y", 0)) * 17)
				_unitPath = "art/units/baize.webp" if _h % 2 == 0 else "art/units/shanxiao.webp"
			var _unitTexture: Texture2D = textureLoader.call(_unitPath)
			_spec["key"] = StringName("monster:" + _unitPath.get_file().get_basename())
			_spec["path"] = _unitPath
			_spec["texture"] = _unitTexture
			texturePaths[_unitPath] = true
			var _monsterSize := MonsterWorldSize(_unitTexture, _unitPath)
			_spec["size"] = _monsterSize
			_spec["nearest"] = true
			_spec["shadow"] = Vector2(minf(_monsterSize.x * 0.5, 120.0), maxf(14.0, _monsterSize.y * 0.08))
		"mine":
			var _minePath := str(artOverrides.get("mine", ""))
			if _minePath.is_empty():
				_minePath = "art/world/towns/mine.webp"
			var _mineTexture: Texture2D = textureLoader.call(_minePath)
			texturePaths[_minePath] = true
			var _mineExplicit: Variant = artSizes.get("mine")
			_artKey = "mine"
			var _mineScale := ADVENTURE_MODEL_DEFINE.BUILDING_ART_SCALE
			var _mineHeight := 260.0 * _mineScale
			var _mineWidth := 351.0 * _mineScale
			if _mineExplicit is Vector2 and (_mineExplicit as Vector2).x > 0.0 and (_mineExplicit as Vector2).y > 0.0:
				_mineWidth = (_mineExplicit as Vector2).x
				_mineHeight = (_mineExplicit as Vector2).y
			elif _mineTexture != null and _mineTexture.get_height() > 0:
				_mineWidth = _mineHeight * float(_mineTexture.get_width()) / float(_mineTexture.get_height())
			_spec["path"] = _minePath
			_spec["texture"] = _mineTexture
			_spec["size"] = Vector2(_mineWidth, _mineHeight)
			_spec["shadow"] = Vector2(minf(_mineWidth * 0.55, 190.0), maxf(14.0, _mineHeight * 0.10))
			var _mineIcon := ResourceIcon(str(obj.get("resource", "")))
			_spec["key"] = StringName("mine:" + _mineIcon)
			_spec["badge"] = {"icon": _mineIcon, "size": Vector2(30, 30), "at": Vector2(_mineWidth * 0.5 - 15.0, 0.0)}
		"resource":
			var _resIcon := ResourceIcon(str(obj.get("resource", "")))
			_spec["key"] = StringName("badge:" + _resIcon)
			_spec["size"] = Vector2(64, 64)
			_spec["badge"] = {"icon": _resIcon, "size": Vector2(48, 48), "at": Vector2(8, 8)}
		"chest":
			_spec["key"] = &"badge:treasure-map"
			_spec["size"] = Vector2(58, 58)
			_spec["badge"] = {"icon": "treasure-map", "size": Vector2(42, 42), "at": Vector2(8, 8)}
		"mountain", "rock":
			# 四档山石（mountain:big / mountain:small / rock:group / rock:one）的默认立绘、
			# 显示尺寸、落影都在 InteractShapes.MASS_ART 里：编辑器画布预览与运行时出规格共用
			# 同一份，手画的红格才对得上画面。场景物体表里换了图或填了立绘尺寸，这里跟着走。
			var _massVariant := str(obj.get("variant", "big" if _objectType == "mountain" else "one"))
			var _massKeyStr := INTERACT_SHAPES.MassKey(_objectType, _massVariant)
			_artKey = _massKeyStr
			var _massEntry: Dictionary = INTERACT_SHAPES.MassArt(_massKeyStr)
			var _massPath := str(artOverrides.get(_massKeyStr, ""))
			if _massPath.is_empty():
				_massPath = str(_massEntry.get("art", ""))
			var _massTexture: Texture2D = textureLoader.call(_massPath)
			texturePaths[_massPath] = true
			var _massSize: Vector2 = _massEntry.get("size", Vector2(120, 120))
			var _massShadow: Vector2 = _massEntry.get("shadow", Vector2(60, 16))
			var _massExplicit: Variant = artSizes.get(_massKeyStr)
			if _massExplicit is Vector2 and (_massExplicit as Vector2).x > 0.0 \
					and (_massExplicit as Vector2).y > 0.0:
				# 落影按倍数跟着走，改尺寸不会把影子留在原比例。
				_massShadow = _massShadow * Vector2(
					(_massExplicit as Vector2).x / _massSize.x,
					(_massExplicit as Vector2).y / _massSize.y)
				_massSize = _massExplicit
			_spec["key"] = StringName(_massKeyStr)
			_spec["path"] = _massPath
			_spec["texture"] = _massTexture
			_spec["size"] = _massSize
			_spec["shadow"] = _massShadow
		"prop":
			var _propVariant := str(obj.get("variant", ""))
			_artKey = "prop:%s" % _propVariant
			var _propPath := str(artOverrides.get("prop:%s" % _propVariant, ""))
			if _propPath.is_empty():
				_propPath = "art/world/props/%s.webp" % _propVariant
			var _propTexture: Texture2D = textureLoader.call(_propPath)
			texturePaths[_propPath] = true
			var _propScale := (ADVENTURE_MODEL_DEFINE.BUILDING_ART_SCALE
				if ADVENTURE_MODEL_DEFINE.BUILDING_ART_PROPS.has(_propVariant) else 1.0)
			var _targetHeight := float(propHeights.get(_propVariant, 180.0)) * _propScale
			var _targetWidth := _targetHeight
			var _propExplicit: Variant = artSizes.get("prop:%s" % _propVariant)
			if _propExplicit is Vector2 and (_propExplicit as Vector2).x > 0.0 and (_propExplicit as Vector2).y > 0.0:
				_targetWidth = (_propExplicit as Vector2).x
				_targetHeight = (_propExplicit as Vector2).y
			else:
				if _propTexture != null and _propTexture.get_height() > 0:
					_targetWidth = _targetHeight * float(_propTexture.get_width()) / float(_propTexture.get_height())
				# 宽度上限跟着系数走，否则放大到一半就被上限顶回去，等于白放。
				var _widthCap := 430.0 * _propScale
				if _targetWidth > _widthCap:
					_targetWidth = _widthCap
					if _propTexture != null and _propTexture.get_width() > 0:
						_targetHeight = _targetWidth * float(_propTexture.get_height()) / float(_propTexture.get_width())
			var _isReef := bool(obj.get("reef", false))
			_spec["key"] = StringName("prop:%s:%s" % [_propVariant, "reef" if _isReef else "land"])
			_spec["path"] = _propPath
			_spec["texture"] = _propTexture
			_spec["size"] = Vector2(_targetWidth, _targetHeight)
			if _isReef:
				_spec["ringTexture"] = ReefRingTexture(_propTexture)
			else:
				_spec["shadow"] = Vector2(minf(_targetWidth * 0.6, 190.0), maxf(12.0, _targetHeight * 0.10))
			# 只有树和灌木跟风摆；房子、石头、牌坊这些不动产不跟着动。
			if _propVariant.begins_with("tree_") or _propVariant in ["bushClump", "bushCluster", "shrubs"]:
				_spec["sway"] = _targetHeight * WIND_SWAY_RATIO
			# 少数树种的立绘天生是斜的，按树干落地点回正一点（见 ART_TILT_FIX）。
			ApplyArtTilt(_spec, _propVariant)
		_:
			_spec["key"] = &"badge:compass"
			_spec["badge"] = {"icon": "compass", "size": Vector2(38, 38), "at": Vector2(7, 7)}
	_spec["drawn"] = fitTexture.call(_spec["size"], _spec["texture"], Vector2.ZERO)
	# 可见底边对齐：贴图底下那几行全透明不算画面，按框底边锚会把立绘顶得浮在格子上方。
	# 这里把绘制矩形和 Sprite 一起下移「透明底边」那截，看得见的底边才压在格心；
	# 编辑器画布用同一份 InteractShapes.VisibleBottomRatio，手画的占格两边都对得上。
	_spec["artShift"] = Vector2.ZERO
	if _spec["texture"] != null and _spec["drawn"].size.y > 0.0:
		var _padY: float = INTERACT_SHAPES.VisibleBottomRatio(_spec["texture"]) * float(_spec["drawn"].size.y)
		_spec["artShift"] = Vector2(0.0, _padY)
		if not _artKey.is_empty():
			# 表里手填的「立绘偏移 X/Y」：只有填了值的那一行才多挪，别的物件位移仍是 0。
			_spec["artShift"] += artOffsets.get(_artKey, Vector2.ZERO)
		_spec["drawn"] = Rect2(_spec["drawn"].position + _spec["artShift"], _spec["drawn"].size)
	var _ringTexture: Variant = _spec.get("ringTexture")
	if _ringTexture != null and _spec["drawn"].size.x > 0.0:
		var _texSize: Vector2 = _spec["texture"].GetSize()
		var _unit: float = _spec["drawn"].size.x / _texSize.x
		var _pad := Vector2(REEF_RING_PAD, REEF_RING_PAD)
		_spec["ringRect"] = Rect2(_spec["drawn"].position - _pad * _unit, (_texSize + _pad * 2.0) * _unit)
	return _spec


## 物件立绘在 map-root 像素空间的矩形（底边贴锚点格中心、按实际显示尺寸）。
## 数据编辑器里的交互点存的是这个矩形的归一化 UV；运行时必须用同一份矩形反推世界点，
## 不能再用格子坐标猜——立绘放大后点要跟着图走。看不见的物件也能算（不依赖 token）。
func ArtRectOf(obj: Dictionary) -> Rect2:
	var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	if _cell.x < 0 or _cell.y < 0:
		return Rect2()
	var _spec := ObjectSpec(obj)
	var _drawn: Rect2 = _spec.get("drawn", Rect2())
	if _drawn.size.x <= 0.0 or _drawn.size.y <= 0.0:
		return Rect2()
	var _pos := WORLD_LOGIC.ObjectPos(_cell, _spec.get("size", Vector2.ZERO),
		str(_spec.get("type", "")), mapH, tile)
	return Rect2(_pos + _drawn.position, _drawn.size)


## 立绘在 token 里的格心锚点：drawn 已按「可见底边」下移过，锚点要减回那截透明边，
## 否则占地采样会跟着整张图一起往下偏。
func ArtAnchorLocal(drawn: Rect2, texture: Texture2D) -> Vector2:
	var _pad := INTERACT_SHAPES.VisibleBottomRatio(texture) * drawn.size.y
	return Vector2(drawn.position.x + drawn.size.x * 0.5,
		drawn.position.y + drawn.size.y - _pad)


func ObjectFootprint(obj: Dictionary, spec: Dictionary) -> Array:
	# 编辑器里手画过障碍的物件：占地就是手画的那几格（空数组=不额外封，锚点仍按旧规则）；
	# 只设了交互点、没画障碍的，继续走原来的自动占地。
	if not interactShapes.is_empty():
		var _key := INTERACT_SHAPES.KeyOf(obj)
		var _shape := INTERACT_SHAPES.ShapeOf(interactShapes, _key)
		if INTERACT_SHAPES.HasBlocked(_shape):
			return INTERACT_SHAPES.BlockedOf(_shape)
	var _type := str(obj.get("type", ""))
	# 山体/大石：整张立绘都是障碍；只封锚点格的话，人能走到山体画面上（看起来像穿过山）。
	if _type == "mountain" or _type == "rock":
		return MassFootprint(spec)
	# 矿洞：立绘盖住的格全封，但锚点格是门洞前的空地（门洞画在上一排），不封。
	# 只封锚点正好反了：门口空地变红走不上去，矿洞山体画面却能穿过去。
	if _type == "mine":
		return MineFootprint(spec)
	var _variant := str(obj.get("variant", ""))
	var _isBuilding := _type == "town" or (_type == "prop" and ADVENTURE_MODEL_DEFINE.BUILDING_PROPS.has(_variant))
	# 瞭望塔和房子走同一套贴地带采样：原来手写 (-1,0)/(0,-1) 两格，放大后与画面对不上——
	# 画面上真站得住的塔基没封，人能从塔台里走进去；没画东西的那格反倒白封一格。
	var _isTower := _type == "prop" and _variant == "watchtower"
	if not _isBuilding and not _isTower:
		return []
	var _texture: Texture2D = spec.get("texture")
	if _texture == null:
		return []
	var _key := _texture.get_instance_id()
	if buildingFootprints.has(_key):
		return buildingFootprints[_key]
	var _drawn: Rect2 = spec.get("drawn", Rect2())
	var _offsets := ContactFootprint(_texture, _drawn)
	# 房子/城镇主楼的锚点格（自己脚下那格）强制封：立绘底边留透明边时，那一格可能
	# 刚好低于覆盖率线。但整格都没墨的不封——那是画出来的空地（用户 11-04：透明即可走）。
	var _anchorLocal := ArtAnchorLocal(_drawn, _texture)
	if _isBuilding and not _offsets.has(Vector2i.ZERO) and CellHasInk(_texture, _drawn, _anchorLocal, 0, 0):
		_offsets.append(Vector2i.ZERO)
	# 瞭望塔的锚点格与门缝格就是那道门，永远留成可走。
	if _isTower:
		_offsets.erase(Vector2i.ZERO)
		_offsets.erase(ADVENTURE_MODEL_DEFINE.WATCHTOWER_PASSAGE)
	buildingFootprints[_key] = _offsets
	return _offsets


## 建筑占地 = 立绘"落地那一条接触带"盖住的格子（用户 11-04 两轮定案）：
##   · 立绘是 2.5D 透视图，屋顶、屋檐、墙身都画在落地点的上方，直接按屏幕像素当占地
##     会把房子外侧的空地圈进来；所以先逐列找"这一列最底的不透明段"（柱脚落地线），
##     只有它往上 FOOTPRINT_BAND_TILES 高的一条带算地面；
##   · 离全图最低点太远的列是挂空的屋檐/草穗，底段太薄的（细草穗、薄檐）也不算；
##   · 不做包围盒补块：整片透明的天井、门洞、塔缝本来就没有落地像素，自然不封，保持可走。
func ContactFootprint(texture: Texture2D, drawn: Rect2) -> Array:
	if drawn.size.x <= 0.0 or drawn.size.y <= 0.0:
		return [Vector2i.ZERO]
	var _image := texture.get_image()
	if _image == null or _image.is_empty():
		return [Vector2i.ZERO]
	# get_image() 有的贴图类型会返回内部引用，别原地 resize 把贴图改了。
	_image = _image.duplicate()
	if _image.is_compressed():
		_image.decompress()
	# 与视图遮挡采样同一张 96×96 缩略图：分辨率够定占地边界，又不用把大图常驻。
	_image.resize(FOOTPRINT_MASK, FOOTPRINT_MASK, Image.INTERPOLATE_BILINEAR)
	if _image.GetFormat() != Image.FORMAT_RGBA8:
		_image.convert(Image.FORMAT_RGBA8)
	var _data := _image.get_data()
	# 逐列落地线：ground = 最底不透明像素的 y，run = 它往上连续多厚（缩略图坐标）。
	var _ground := PackedInt32Array()
	_ground.resize(FOOTPRINT_MASK)
	_ground.fill(-1)
	var _run := PackedInt32Array()
	_run.resize(FOOTPRINT_MASK)
	_run.fill(0)
	var _lowest := -1
	for _x in range(FOOTPRINT_MASK):
		var _y := FOOTPRINT_MASK - 1
		while _y >= 0 and _data[(_y * FOOTPRINT_MASK + _x) * 4 + 3] <= 127:
			_y -= 1
		if _y < 0:
			continue
		var _bottom := _y
		while _y >= 0 and _data[(_y * FOOTPRINT_MASK + _x) * 4 + 3] > 127:
			_y -= 1
		_ground[_x] = _bottom
		_run[_x] = _bottom - _y
		_lowest = maxi(_lowest, _bottom)
	if _lowest < 0:
		return [Vector2i.ZERO]
	var _scaleY := float(FOOTPRINT_MASK) / drawn.size.y
	var _band := FOOTPRINT_BAND_TILES * tileH * _scaleY
	var _tolerance := FOOTPRINT_GROUND_TOL_TILES * tileH * _scaleY
	var _minRun := FOOTPRINT_MIN_RUN_TILES * tileH * _scaleY
	var _anchorLocal := ArtAnchorLocal(drawn, texture)
	var _offsets: Array = []
	for _dy in range(-FOOTPRINT_SCAN_RADIUS, FOOTPRINT_SCAN_RADIUS + 1):
		for _dx in range(-FOOTPRINT_SCAN_RADIUS, FOOTPRINT_SCAN_RADIUS + 1):
			var _hits := 0
			var _total := 0
			for _iy in range(FOOTPRINT_SAMPLE_GRID):
				for _ix in range(FOOTPRINT_SAMPLE_GRID):
					var _ox := -1.0 + 2.0 * (float(_ix) + 0.5) / float(FOOTPRINT_SAMPLE_GRID)
					var _oy := -1.0 + 2.0 * (float(_iy) + 0.5) / float(FOOTPRINT_SAMPLE_GRID)
					if absf(_ox) + absf(_oy) > 1.0:
						continue
					_total += 1
					var _local := _anchorLocal + Vector2(
						float(_dx - _dy) * tileW * 0.5 + _ox * tileW * 0.5,
						float(_dx + _dy) * tileH * 0.5 + _oy * tileH * 0.5)
					var _fx := (_local.x - drawn.position.x) / drawn.size.x * float(FOOTPRINT_MASK)
					var _fy := (_local.y - drawn.position.y) / drawn.size.y * float(FOOTPRINT_MASK)
					var _tx := int(_fx)
					var _ty := int(_fy)
					if _tx < 0 or _ty < 0 or _tx >= FOOTPRINT_MASK or _ty >= FOOTPRINT_MASK:
						continue
					var _baseY := _ground[_tx]
					if _baseY < 0 or _baseY < _lowest - int(_tolerance):
						continue
					if _run[_tx] < int(_minRun):
						continue
					if _fy < float(_baseY) - _band or _fy > float(_baseY) + 1.0:
						continue
					if _data[(_ty * FOOTPRINT_MASK + _tx) * 4 + 3] > 127:
						_hits += 1
			if _total > 0 and float(_hits) / float(_total) >= FOOTPRINT_COVER:
				_offsets.append(Vector2i(_dx, _dy))
	return _offsets


## 这一格菱形里有没有一点不透明像素（不限高度）：整格透明的就是画出来的空地。
func CellHasInk(texture: Texture2D, drawn: Rect2, anchorLocal: Vector2, dx: int, dy: int) -> bool:
	var _image := texture.get_image()
	if _image == null or _image.is_empty():
		return false
	_image = _image.duplicate()
	if _image.is_compressed():
		_image.decompress()
	_image.resize(FOOTPRINT_MASK, FOOTPRINT_MASK, Image.INTERPOLATE_BILINEAR)
	if _image.GetFormat() != Image.FORMAT_RGBA8:
		_image.convert(Image.FORMAT_RGBA8)
	var _data := _image.get_data()
	for _iy in range(FOOTPRINT_SAMPLE_GRID):
		for _ix in range(FOOTPRINT_SAMPLE_GRID):
			var _ox := -1.0 + 2.0 * (float(_ix) + 0.5) / float(FOOTPRINT_SAMPLE_GRID)
			var _oy := -1.0 + 2.0 * (float(_iy) + 0.5) / float(FOOTPRINT_SAMPLE_GRID)
			if absf(_ox) + absf(_oy) > 1.0:
				continue
			var _local := anchorLocal + Vector2(
				float(dx - dy) * tileW * 0.5 + _ox * tileW * 0.5,
				float(dx + dy) * tileH * 0.5 + _oy * tileH * 0.5)
			var _tx := int((_local.x - drawn.position.x) / drawn.size.x * float(FOOTPRINT_MASK))
			var _ty := int((_local.y - drawn.position.y) / drawn.size.y * float(FOOTPRINT_MASK))
			if _tx < 0 or _ty < 0 or _tx >= FOOTPRINT_MASK or _ty >= FOOTPRINT_MASK:
				continue
			if _data[(_ty * FOOTPRINT_MASK + _tx) * 4 + 3] > 127:
				return true
	return false


## 山/石立绘盖住的格子：整张图按格子菱形做 alpha 覆盖率采样；锚点格必封。
func MassFootprint(spec: Dictionary) -> Array:
	var _texture: Texture2D = spec.get("texture")
	if _texture == null:
		return [Vector2i.ZERO]
	var _drawn: Rect2 = spec.get("drawn", Rect2())
	var _key := _texture.get_instance_id()
	if massFootprints.has(_key):
		return massFootprints[_key]
	var _offsets: Array = [Vector2i.ZERO]
	var _anchorLocal := ArtAnchorLocal(_drawn, _texture)
	# 格心落在立绘里才算山：红格贴着立绘本身，不往外留缓冲（用户要求"人要紧贴山体"）。
	var _probes: Array = [Vector2(0.0, 0.0), Vector2(0.23, 0.0), Vector2(-0.23, 0.0), Vector2(0.0, 0.23), Vector2(0.0, -0.23)]
	for _dy in range(-4, 2):
		for _dx in range(-4, 2):
			if _dx == 0 and _dy == 0:
				continue
			var _hits := 0
			var _centerHit := false
			for _probeIndex in _probes.size():
				var _probe: Vector2 = _probes[_probeIndex]
				var _local := _anchorLocal + Vector2(float(_dx - _dy) * tileW * 0.5, float(_dx + _dy) * tileH * 0.5)
				_local += Vector2(_probe.x * tileW * 0.5, _probe.y * tileH * 0.5)
				if alphaAt.call(_texture, _drawn, _local) > 0.5:
					_hits += 1
					if _probeIndex == 0:
						_centerHit = true
			if _centerHit and _hits >= 3:
				_offsets.append(Vector2i(_dx, _dy))
	massFootprints[_key] = _offsets
	return _offsets


## 矿洞占格：锚点格（矿洞本体/门洞）必须封死，山体立绘盖住的格也封；门口空地是锚点
## 前方的独立格，不由矿洞 footprint 放行。采样失败时至少封锚点，宁可封死也不让人走进立绘。
func MineFootprint(spec: Dictionary) -> Array:
	var _offsets: Array = MassFootprint(spec)
	if _offsets.is_empty():
		return [Vector2i.ZERO]
	return _offsets


func EnsurePoolKey(key: StringName) -> void:
	if poolKeys.has(key):
		return
	poolKeys[key] = true
	var _pool = Pool()
	if _pool != null:
		_pool.RegisterFactory(key, MakePooledToken, POOL_RESIDENT, POOL_RESIDENT, POOL_TTL)


func Pool():
	return poolManager


func MakePooledToken() -> Node:
	var _token := Control.new()
	_token.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var _shadow := TextureRect.new()
	_shadow.name = "Shadow"
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow.zAsRelative = false
	_shadow.z_index = 0
	_shadow.expandMode = TextureRect.EXPAND_IGNORE_SIZE
	_shadow.stretch_mode = TextureRect.STRETCH_SCALE
	_shadow.texture = softShadowTexture.call()
	_token.add_child(_shadow)
	var _ring := TextureRect.new()
	_ring.name = "Ring"
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.expandMode = TextureRect.EXPAND_IGNORE_SIZE
	_ring.stretch_mode = TextureRect.STRETCH_SCALE
	_token.add_child(_ring)
	var _sprite := TextureRect.new()
	_sprite.name = "Sprite"
	_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sprite.expandMode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_token.add_child(_sprite)
	var _badge := Panel.new()
	_badge.name = "Badge"
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var _style := StyleBoxFlat.new()
	_style.bgColor = Color(0.07, 0.08, 0.10, 0.9)
	_style.borderColor = Color(0.85, 0.72, 0.45, 0.95)
	_style.SetBorderWidthAll(2)
	_badge.AddThemeStyleboxOverride("panel", _style)
	var _icon := TextureRect.new()
	_icon.name = "Icon"
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.expandMode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_badge.add_child(_icon)
	_token.add_child(_badge)
	return _token


func ApplyToken(token: Control, spec: Dictionary) -> void:
	var _size: Vector2 = spec.get("size", Vector2(52, 52))
	token.size = _size
	var _shadow := token.get_node_or_null("Shadow") as TextureRect
	if _shadow != null:
		var _shadowSize: Vector2 = spec.get("shadow", Vector2.ZERO)
		_shadow.visible = _shadowSize != Vector2.ZERO
		if _shadow.visible:
			_shadow.size = _shadowSize
			_shadow.position = Vector2((_size.x - _shadowSize.x) * 0.5, _size.y - _shadowSize.y - 2.0)
	var _ring := token.get_node_or_null("Ring") as TextureRect
	if _ring != null:
		var _ringTexture: Texture2D = spec.get("ringTexture")
		_ring.visible = _ringTexture != null
		if _ring.visible:
			var _ringRect: Rect2 = spec.get("ringRect", Rect2(Vector2.ZERO, _size))
			_ring.texture = _ringTexture
			_ring.position = _ringRect.position
			_ring.size = _ringRect.size
	var _sprite := token.get_node_or_null("Sprite") as TextureRect
	if _sprite != null:
		var _spritePath := str(spec.get("path", ""))
		_sprite.visible = not _spritePath.is_empty()
		if _sprite.visible:
			_sprite.size = _size
			# 只有立绘要偏移：token 的框和影子还留在格心，落影正好压在看得见的底边上。
			_sprite.position = spec.get("artShift", Vector2.ZERO)
			_sprite.texture = spec.get("texture")
			# 立绘回正：绕树干落地点转。转 0 时必须把轴心复位，否则池里复用会带着上一棵的轴心。
			var _artRotation := float(spec.get("artRotation", 0.0))
			_sprite.rotation = _artRotation
			if is_zero_approx(_artRotation):
				_sprite.pivot_offset = Vector2.ZERO
			else:
				_sprite.pivot_offset = Vector2(_size.x * float(spec.get("artPivotX", 0.5)), _size.y)
			_sprite.textureFilter = CanvasItem.TEXTURE_FILTER_NEAREST if bool(spec.get("nearest", false)) else CanvasItem.TEXTURE_FILTER_LINEAR
			var _sway := float(spec.get("sway", 0.0))
			if _sway > 0.0 and windMaterial != null:
				_sprite.material = windMaterial
				# 黄金角把连续实例 id 打散：相邻的树不会同相位齐步摆。
				_sprite.SetInstanceShaderParameter("swayPhase",
						fmod(float(token.get_instance_id()) * 2.399963229728653, TAU))
				_sprite.SetInstanceShaderParameter("swayPx", _sway)
	var _badge := token.get_node_or_null("Badge") as Panel
	if _badge != null:
		var _badgeDef: Dictionary = spec.get("badge", {})
		_badge.visible = not _badgeDef.is_empty()
		if _badge.visible:
			var _badgeSize: Vector2 = _badgeDef.get("size", Vector2(30, 30))
			_badge.size = _badgeSize
			_badge.position = _badgeDef.get("at", Vector2.ZERO)
			var _style := _badge.GetThemeStylebox("panel") as StyleBoxFlat
			if _style != null:
				_style.SetCornerRadiusAll(int(_badgeSize.x * 0.5))
			var _icon := _badge.get_node_or_null("Icon") as TextureRect
			if _icon != null:
				_icon.position = _badgeSize * 0.18
				_icon.size = _badgeSize * 0.64
				_icon.texture = iconLoader.call(str(_badgeDef.get("icon", "compass")))
	var _texture: Texture2D = spec.get("texture")
	if _texture != null:
		token.set_meta("tex", _texture)
		token.set_meta("drawnRect", spec.get("drawn", fitTexture.call(_size, _texture, Vector2.ZERO)))
	else:
		if token.has_meta("tex"):
			token.RemoveMeta("tex")
		if token.has_meta("drawnRect"):
			token.RemoveMeta("drawnRect")


func UpdateStreaming(force := false) -> void:
	if map.is_empty() or mapRoot == null or mapClip == null:
		return
	var _rect := WORLD_LOGIC.VisibleCellRect(
		mapRoot.position, mapClip.size, mapW, mapH, tile, cameraZoom, viewMargin)
	if _rect == streamRect:
		if not force:
			return
		# 强制刷新但可视矩形没动（装载/揭雾/灾害结算后）：整矩形补一遍缺失的 token（原行为）。
		var _forced := false
		for _y in range(_rect.position.y, _rect.position.y + _rect.size.y):
			if StreamAcquireSpan(_y, _rect.position.x, _rect.position.x + _rect.size.x):
				_forced = true
		if _forced:
			OrderApply([], 0)
		return
	var _old := streamRect
	streamRect = _rect
	var _released: Array = []
	# 1) 离开的格：只扫旧矩形落在新矩形外的那几段条带（上/下两整行带 + 交叠行里的左右两段）。
	var _topEnd := mini(_old.position.y + _old.size.y, _rect.position.y)
	for _y in range(_old.position.y, _topEnd):
		StreamReleaseSpan(_y, _old.position.x, _old.position.x + _old.size.x, _released)
	var _bottomStart := maxi(maxi(_old.position.y, _rect.position.y + _rect.size.y), _topEnd)
	for _y in range(_bottomStart, _old.position.y + _old.size.y):
		StreamReleaseSpan(_y, _old.position.x, _old.position.x + _old.size.x, _released)
	var _midStart := maxi(_old.position.y, _rect.position.y)
	var _midEnd := mini(_old.position.y + _old.size.y, _rect.position.y + _rect.size.y)
	for _y in range(_midStart, _midEnd):
		StreamReleaseSpan(_y, _old.position.x, mini(_old.position.x + _old.size.x, _rect.position.x), _released)
		StreamReleaseSpan(_y, maxi(_old.position.x, _rect.position.x + _rect.size.x), _old.position.x + _old.size.x, _released)
	# 2) 进入的格：镜像同一套条带，只对新进视野的格挂 token。
	var _changed := false
	var _topEndNew := mini(_rect.position.y + _rect.size.y, _old.position.y)
	for _y in range(_rect.position.y, _topEndNew):
		if StreamAcquireSpan(_y, _rect.position.x, _rect.position.x + _rect.size.x):
			_changed = true
	var _bottomStartNew := maxi(maxi(_rect.position.y, _old.position.y + _old.size.y), _topEndNew)
	for _y in range(_bottomStartNew, _rect.position.y + _rect.size.y):
		if StreamAcquireSpan(_y, _rect.position.x, _rect.position.x + _rect.size.x):
			_changed = true
	for _y in range(_midStart, _midEnd):
		if StreamAcquireSpan(_y, _rect.position.x, mini(_rect.position.x + _rect.size.x, _old.position.x)):
			_changed = true
		if StreamAcquireSpan(_y, maxi(_rect.position.x, _old.position.x + _old.size.x), _rect.position.x + _rect.size.x):
			_changed = true
	if _changed or not _released.is_empty():
		# 变动规模：旧区 + 新区 - 2×交叠，普通走一格是一两行/列，远跳则是整块。
		var _overlap := _old.intersection(_rect)
		var _touched := _old.size.x * _old.size.y + _rect.size.x * _rect.size.y \
			- 2 * _overlap.size.x * _overlap.size.y
		OrderApply(_released, _touched)


## 收回旧矩形落在新矩形外的一列段：只走条带，token 取还配对不变（谁挂谁收）。
## 另外这一格可能是某座山/建筑占地的一角：它离开视野后，只靠它撑着、锚点又不在矩形里的
## 锚点 token 一并收回（不然锚点 token 会一直挂着不再收）。
func StreamReleaseSpan(y: int, x0: int, x1: int, released: Array) -> void:
	for _x in range(x0, x1):
		var _cell := Vector2i(_x, y)
		streamCells.erase(_cell)
		var _tokens: Array = cellTokens.get(_cell, [])
		if not _tokens.is_empty():
			for _raw in _tokens:
				released.append(_raw)
			ReleaseCell(_cell)
		ReleaseOrphanAnchors(_cell, released)


## 收掉"只靠这一格撑着"的锚点 token：锚点自己不在可视矩形里，且占地范围内也没有
## 别的格里还有"本格已探索或锚点已探索"的格，就该还池。
func ReleaseOrphanAnchors(cell: Vector2i, released: Array) -> void:
	var _anchors: Array = coverAnchors.get(cell, [])
	for _raw in _anchors:
		var _anchor: Vector2i = _raw
		if _anchor == cell or streamCells.has(_anchor):
			continue
		if not cellTokens.has(_anchor):
			continue
		if AnchorJustified(_anchor):
			continue
		for _rawToken in cellTokens.get(_anchor, []):
			released.append(_rawToken)
		ReleaseCell(_anchor)


## 锚点 token 现在还需不需要挂着：占地格（含锚点格）里还有落在可视矩形内、
## 且"本格已探索或锚点已探索"的格——与挂载判据同一套。
func AnchorJustified(anchor: Vector2i) -> bool:
	var _exposed: bool = fogLayer.IsExplored(anchor)
	for _rawCell in AnchorCells(anchor):
		var _cell: Vector2i = _rawCell
		if not streamCells.has(_cell):
			continue
		if _exposed or fogLayer.IsExplored(_cell):
			return true
	return false


## 挂上新区里新进视野的一列段；返回这一段是否真的挂出了 token（决定要不要重排）。
func StreamAcquireSpan(y: int, x0: int, x1: int) -> bool:
	var _changed := false
	for _x in range(x0, x1):
		if StreamAcquire(Vector2i(_x, y)):
			_changed = true
	return _changed


## 单格挂 token：本格的立绘走原口径（铺开集合先记上，再判迷雾/有没有东西）。
## 另外这一格可能是山体/建筑/矿洞占地的一角：判据"本格已探索，或覆盖本格的任一锚点已探索"，
## 成立就把那个锚点的 token 挂到锚点上（token 仍只在锚点，不按格复制）。
func StreamAcquire(cell: Vector2i) -> bool:
	streamCells[cell] = true
	var _explored: bool = fogLayer.IsExplored(cell)
	var _mounted := false
	if _explored and not cellTokens.has(cell):
		# 懒树：这格可能是树但 spec 还没建，先现场建好再判"有没有东西"。
		EnsureTreeSpec(cell)
		if specs.has(cell) or debris.has(cell):
			_mounted = AcquireCell(cell)
	for _raw in coverAnchors.get(cell, []):
		var _anchor: Vector2i = _raw
		if _anchor == cell or cellTokens.has(_anchor):
			continue
		if not (_explored or fogLayer.IsExplored(_anchor)):
			continue
		if AcquireCell(_anchor):
			_mounted = true
	return _mounted


## 揭雾补挂：这一格刚被揭开，把盖住它的锚点对象的 token 补挂到锚点上。
## 只对本格已落在可视矩形里时补挂（屏幕外的揭雾不挂着等，免得漏收）；
## 锚点自己还在雾里也照挂——已探索区里的那部分要看得见，未探索格不会反向透出。
## 返回本次新挂出来的 token 数组（视图负责淡入），没挂出东西返回空数组。
func RevealCoverTokens(cell: Vector2i) -> Array:
	var _fresh: Array = []
	if map.is_empty() or not streamCells.has(cell):
		return _fresh
	for _raw in coverAnchors.get(cell, []):
		var _anchor: Vector2i = _raw
		if _anchor == cell or cellTokens.has(_anchor):
			continue
		# 被台风/地震卷走的物件，覆盖索引里可能还留着旧映射：没有 spec 就不挂。
		if not specs.has(_anchor) and not debris.has(_anchor):
			continue
		if not AcquireCell(_anchor):
			continue
		for _rawToken in cellTokens.get(_anchor, []):
			_fresh.append(_rawToken)
	return _fresh


## 揭雾/灾后补挂的一次层序收尾：可视矩形没动也要把新进层的 token 排进 z
## （update_streaming 在矩形不变时直接 return，光靠它救不了当帧）。
func FlushOrder() -> void:
	if objectsLayer == null or not is_instance_valid(objectsLayer):
		return
	OrderApply([], 0)


## 挂一格 token（锚点格或台风垃圾格）。返回这一格是否真的挂出了 token。
## 显示判据：这一格已探索，或它占地范围内任一格已探索（山体/建筑露出已探索区的那一角）。
func AcquireCell(cell: Vector2i) -> bool:
	if cellTokens.has(cell):
		return false
	# 揭雾/灾害等直调路径也要覆盖"树格 spec 还没建"（懒树）。
	EnsureTreeSpec(cell)
	var _specs: Array = specs.get(cell, [])
	var _debris: Array = debris.get(cell, [])
	if _specs.is_empty() and _debris.is_empty():
		return false
	var _pool = Pool()
	if _pool == null:
		return false
	var _tokens: Array = []
	for _raw in _specs:
		var _spec: Dictionary = _raw
		var _key: StringName = _spec.get("key", &"")
		EnsurePoolKey(_key)
		var _token := _pool.Acquire(_key, objectsLayer) as Control
		if _token == null:
			continue
		ApplyToken(_token, _spec)
		_token.pivot_offset = Vector2.ZERO
		_token.rotation = 0.0
		_token.scale = Vector2.ONE
		_token.position = WORLD_LOGIC.ObjectPos(cell, _token.size, str(_spec.get("type", "")), mapH, tile)
		_token.z_index = 0
		_tokens.append(_token)
	# 台风落地留下的垃圾：谁进视野谁复现，落点/姿势都是当时存下来的。
	for _raw in _debris:
		var _entry: Dictionary = _raw
		var _spec: Dictionary = _entry["spec"]
		var _key: StringName = _spec.get("key", &"")
		EnsurePoolKey(_key)
		var _token := _pool.Acquire(_key, objectsLayer) as Control
		if _token == null:
			continue
		ApplyToken(_token, _spec)
		# 台风垃圾是被乱丢到地上的，不画影子：少一次绘制，也不会出现影子位置对不上的怪相。
		var _debrisShadow := _token.get_node_or_null("Shadow") as TextureRect
		if _debrisShadow != null:
			_debrisShadow.visible = false
		# 倒地的树姿势是随机的，不再吃风摆：风向不用按每棵的朝向重算，也省掉顶点摆动。
		var _debrisSprite := _token.get_node_or_null("Sprite") as TextureRect
		if _debrisSprite != null:
			_debrisSprite.material = null
		_token.pivot_offset = _token.size * 0.5
		_token.position = WORLD_LOGIC.CellCenter(cell, mapH, tile) \
			+ (_entry["offset"] as Vector2) - _token.size * 0.5
		var _landScale := float(_entry["scale"])
		_token.scale = Vector2(_landScale, _landScale)
		_token.rotation = float(_entry["rotation"])
		_token.z_index = 0
		_tokens.append(_token)
	if _tokens.is_empty():
		return false
	cellTokens[cell] = _tokens
	# 山体/建筑的一角进了已探索区也算"该看见"：token 挂在锚点上，不必等锚点格自己揭雾。
	var _revealed := AnchorExposed(cell)
	for _rawToken in _tokens:
		var _token := _rawToken as Control
		_token.set_meta("fadeAlpha", 1.0)
		_token.set_meta("occAlpha", 1.0)
		_token.visible = _revealed
		applyTokenAlpha.call(_token)
	if scorched.has(cell):
		for _rawToken in _tokens:
			var _scorched := _rawToken as Control
			_scorched.modulate = Color(scorchedTint.r, scorchedTint.g, scorchedTint.b, _scorched.modulate.a)
	return true


func ReleaseCell(cell: Vector2i) -> bool:
	var _tokens: Array = cellTokens.get(cell, [])
	if _tokens.is_empty():
		return false
	var _pool = Pool()
	for _raw in _tokens:
		var _token := _raw as Control
		if not is_instance_valid(_token):
			continue
		if _pool != null:
			_pool.Release(StringName(str(_token.get_meta("poolKey", ""))), _token)
		else:
			_token.queue_free()
	cellTokens.erase(cell)
	return true


func ReleaseAllTokens() -> void:
	for _rawCell in cellTokens.keys():
		ReleaseCell(_rawCell)
	cellTokens.clear()


## —— 增量层序（变更 token 重排）——
## 视图 _resort_sprites 是整层 sort_custom：立绘（Control）取"下沿中心"、鱼跳（fish_fx）取水线原点，
## 按 Y 升序、同 Y 按 X 降序拿连续 z（i + 2，4096 封顶）。这里维护同一把键的有序缓存：
## 跨格只把离开的 token 摘掉、新进/挪位的按二分插回原位，再顺次写 z——结果与整层重排逐张相同，
## 只是省掉每次都重排全层。缓存对不上（外部增删、token 换了池子）或变动过大时退回整层重排。

## 参与层序的节点键：Vector2(下沿 Y, 中心 X)；不是层序节点（鸟等）返回 null。
func OrderKey(node: Node) -> Variant:
	if node is Control:
		var _token := node as Control
		return Vector2(_token.position.y + _token.size.y, _token.position.x + _token.size.x * 0.5)
	if node is Node2D and node.has_meta("fishFx"):
		var _fish := node as Node2D
		return Vector2(_fish.position.y, _fish.position.x)
	return null


## 与视图排序函数同一口径：Y 不同按 Y 升序，Y 相同按 X 降序（负向盖正向）。
func OrderBefore(keyA: Vector2, keyB: Vector2) -> bool:
	if not is_equal_approx(keyA.x, keyB.x):
		return keyA.x < keyB.x
	return keyA.y > keyB.y


func OrderClear() -> void:
	for _raw in orderNodes:
		if not is_instance_valid(_raw):
			continue
		var _node := _raw as Node
		if _node != null and _node.has_meta(ORDER_KEY_META):
			_node.RemoveMeta(ORDER_KEY_META)
	orderNodes.clear()
	orderKeys.clear()
	orderReady = false


## 主角换人时视图会先摘旧 token 再挂新 token：缓存里有旧引用，整层重排一次。
func RebuildOrder() -> void:
	OrderRebuild()


## 整层重排（兜底）：交给视图 _resort_sprites（含遮挡/英雄描边刷新），再按 z 次序回填缓存。
func OrderRebuild() -> void:
	orderNodes.clear()
	orderKeys.clear()
	orderReady = false
	if objectsLayer == null or not is_instance_valid(objectsLayer):
		return
	if resort.is_valid():
		resort.call()
	var _entries := 0
	for _child in objectsLayer.get_children():
		if OrderKey(_child) != null:
			_entries += 1
	if _entries <= 0:
		return
	var _nodes: Array = []
	var _keys: Array = []
	_nodes.resize(_entries)
	_keys.resize(_entries)
	var _indexed := true
	for _child in objectsLayer.get_children():
		var _key: Variant = OrderKey(_child)
		if _key == null:
			continue
		var _index := int((_child as CanvasItem).z_index) - 2
		if _index < 0 or _index >= _entries or _nodes[_index] != null:
			_indexed = false
			break
		_nodes[_index] = _child
		_keys[_index] = _key
	if not _indexed:
		# 外部没按 i+2 排序（或 _resort 不可用）：本地按同一把键重排一遍，z 自己写。
		var _pairs: Array = []
		for _child in objectsLayer.get_children():
			var _key: Variant = OrderKey(_child)
			if _key == null:
				continue
			_pairs.append([_key, _child])
		_pairs.sort_custom(func(a: Array, b: Array) -> bool:
			return OrderBefore(a[0], b[0]))
		_nodes.clear()
		_keys.clear()
		for _pair in _pairs:
			_keys.append(_pair[0])
			_nodes.append(_pair[1])
	orderNodes = _nodes
	orderKeys = _keys
	orderReady = true
	OrderWrite()


## 按缓存次序写 z（视图口径 i + 2）并记键，供下一次变更时比对。
func OrderWrite() -> void:
	for _i in range(orderNodes.size()):
		var _raw = orderNodes[_i]
		if not is_instance_valid(_raw):
			continue
		var _canvas := _raw as CanvasItem
		if _canvas == null:
			continue
		_canvas.z_index = mini(_i + 2, 4096)
		_canvas.set_meta(ORDER_KEY_META, orderKeys[_i])


func OrderDrop(node: Node) -> void:
	for _i in range(orderNodes.size()):
		var _raw = orderNodes[_i]
		if not is_instance_valid(_raw):
			continue
		var _other := _raw as Node
		if is_same(_other, node):
			orderNodes.remove_at(_i)
			orderKeys.remove_at(_i)
			return


## 二分插回原位（键有序，同键的次序与整层重排一样不影响）。
func OrderPlace(node: Node, key: Vector2) -> void:
	var _lo := 0
	var _hi := orderKeys.size()
	while _lo < _hi:
		var _mid := (_lo + _hi) >> 1
		if OrderBefore(orderKeys[_mid], key):
			_lo = _mid + 1
		else:
			_hi = _mid
	orderNodes.insert(_lo, node)
	orderKeys.insert(_lo, key)


## 只排变更子集：removed 是本轮收回视野的 token，其余"新进/挪过位"的靠 meta 比对认出来。
func OrderApply(removed: Array, touched: int) -> void:
	if not orderReady or touched > ORDER_SPAN_LIMIT or removed.size() > ORDER_SPAN_LIMIT:
		OrderRebuild()
		return
	for _raw in removed:
		var _node := _raw as Node
		if _node == null or not is_instance_valid(_node):
			continue
		OrderDrop(_node)
		if _node.has_meta(ORDER_KEY_META):
			_node.RemoveMeta(ORDER_KEY_META)
	var _dirty: Array = []
	var _fresh := 0
	var _entries := 0
	for _child in objectsLayer.get_children():
		var _key: Variant = OrderKey(_child)
		if _key == null:
			continue
		_entries += 1
		if not _child.has_meta(ORDER_KEY_META):
			_fresh += 1
			_dirty.append(_child)
		elif _child.get_meta(ORDER_KEY_META) != _key:
			_dirty.append(_child)
	if _entries != orderNodes.size() + _fresh or _dirty.size() > ORDER_SPAN_LIMIT:
		OrderRebuild()
		return
	for _child in _dirty:
		var _key: Variant = OrderKey(_child)
		var _vec: Vector2 = _key
		OrderDrop(_child)
		OrderPlace(_child, _vec)
	OrderWrite()


## 礁石浪花：沿每一列的最低不透明像素（石头和水的交线）烘一条宽窄随噪声变化的白沫，
## 石头外形不同、噪声种子不同，浪花就不会是同一个椭圆。生成一次按贴图缓存。
func ReefRingTexture(texture: Texture2D) -> ImageTexture:
	if texture == null:
		return null
	var _key := texture.get_instance_id()
	if reefRings.has(_key):
		return reefRings[_key]
	var _source := texture.get_image()
	if _source == null or _source.is_empty():
		return null
	var _image: Image = _source.duplicate()
	if _image.is_compressed():
		_image.decompress()
	_image.convert(Image.FORMAT_RGBA8)
	_image.resize(_image.get_width() * REEF_RING_SCALE, _image.get_height() * REEF_RING_SCALE, Image.INTERPOLATE_BILINEAR)
	var _w := _image.get_width()
	var _h := _image.get_height()
	var _pad := REEF_RING_PAD * REEF_RING_SCALE
	var _out := Image.create(_w + _pad * 2, _h + _pad * 2, false, Image.FORMAT_RGBA8)
	_out.fill(Color(1, 1, 1, 0))
	var _wobble := FastNoiseLite.new()
	_wobble.seed = 1201 + int(_key % 997)
	_wobble.frequency = 0.035
	var _rough := FastNoiseLite.new()
	_rough.seed = 7717 + int(_key % 991)
	_rough.frequency = 0.09
	var _foam := Color(0.87, 0.96, 1.0, 1.0)
	var _inner := 4.0 * REEF_RING_SCALE
	var _minWidth := 10.0 * REEF_RING_SCALE
	var _extraWidth := 16.0 * REEF_RING_SCALE
	var _grain := FastNoiseLite.new()
	_grain.seed = 5501 + int(_key % 983)
	_grain.frequency = 0.09
	var _raw := PackedInt32Array()
	_raw.resize(_w)
	for _x in _w:
		var _bottom := -1
		for _y in range(_h - 1, -1, -1):
			if _image.get_pixel(_x, _y).a > 0.5:
				_bottom = _y
				break
		_raw[_x] = _bottom
	# 底边逐列取最低点会有锯齿，用左右各 3 列平均一下，保留外形但不要毛刺。
	var _bottoms := PackedInt32Array()
	_bottoms.resize(_w)
	for _x in _w:
		var _total := 0.0
		var _count := 0
		for _k in range(-3, 4):
			var _xx := clampi(_x + _k, 0, _w - 1)
			if _raw[_xx] >= 0:
				_total += float(_raw[_xx])
				_count += 1
		_bottoms[_x] = int(round(_total / float(_count))) if _count > 0 else -1
	# 逐列算厚度/亮度后整体抹平：不抹平会变成一排竖条纹，而不是连片的沫子。
	var _tops := PackedFloat32Array()
	var _widths := PackedFloat32Array()
	var _strengths := PackedFloat32Array()
	_tops.resize(_w)
	_widths.resize(_w)
	_strengths.resize(_w)
	for _x in _w:
		var _bottom := _bottoms[_x]
		if _bottom < 0:
			_widths[_x] = 0.0
			_strengths[_x] = 0.0
			_tops[_x] = 0.0
			continue
		var _clump: float = smoothstep(0.05, 0.75, _rough.GetNoise1d(float(_x) * 0.9 + 40.0) * 0.5 + 0.5)
		_widths[_x] = (_minWidth + (_rough.GetNoise1d(float(_x) * 0.55) * 0.5 + 0.5) * _extraWidth) * (0.45 + _clump * 0.8)
		_strengths[_x] = 0.35 + _clump * 0.65
		_tops[_x] = float(_bottom) - _inner + _wobble.GetNoise1d(float(_x) * 0.25) * 1.2 * REEF_RING_SCALE
	_tops = WORLD_LOGIC.SmoothCurve(_tops, 6)
	_widths = WORLD_LOGIC.SmoothCurve(_widths, 6)
	_strengths = WORLD_LOGIC.SmoothCurve(_strengths, 4)
	for _x in _w:
		var _width := _widths[_x]
		if _width <= 1.0 or _strengths[_x] <= 0.02:
			continue
		var _top := _tops[_x]
		var _washWidth := _width * 1.7
		var _sprayEnd := _width * 2.6
		for _y in range(int(floor(_top)), int(ceil(_top + _sprayEnd)) + 1):
			if _y < 0 or _y >= _h:
				continue
			var _crest: float = (float(_y) - _top) / _width
			var _alpha: float = smoothstep(0.0, 0.16, _crest) * (1.0 - smoothstep(0.55, 1.0, _crest)) * _strengths[_x]
			var _wash: float = (float(_y) - _top) / _washWidth
			var _halo: float = smoothstep(0.0, 0.5, _wash) * (1.0 - smoothstep(0.5, 1.0, _wash)) * _strengths[_x] * 0.20
			_alpha = maxf(_alpha, _halo)
			_alpha *= clampf(0.62 + (_grain.GetNoise2d(float(_x) * 1.6, float(_y) * 1.6) * 0.5 + 0.5) * 0.7, 0.0, 1.0)
			# 浪花外侧甩几粒飞沫：用 2D 噪声挑点，越远越淡。
			var _spray: float = (float(_y) - _top - _width) / maxf(_width * 1.6, 1.0)
			if _spray > 0.0:
				var _speck: float = smoothstep(0.52, 0.86, _grain.GetNoise2d(float(_x) * 2.6, float(_y) * 2.6))
				_alpha = maxf(_alpha, _speck * (1.0 - _spray) * _strengths[_x] * 0.45)
			if _alpha <= 0.02:
				continue
			var _px := _x + _pad
			var _py := _y + _pad
			if _out.get_pixel(_px, _py).a < _alpha:
				_out.set_pixel(_px, _py, Color(_foam.r, _foam.g, _foam.b, _alpha))
	var _ring := ImageTexture.create_from_image(_out)
	reefRings[_key] = _ring
	return _ring


func ResourceIcon(resource: String) -> String:
	match resource:
		"gold":
			return "coins"
		"sawmill":
			return "feather"
		"crystal":
			return "crystal-ball"
		_:
			return "gem-pendant"


## 必刷怪按敌人表取立绘；没有 enemy_id 的随机怪仍按格子哈希二选一。
func EnemySprite(enemyId: String) -> String:
	if enemyId.is_empty() or not DataMgr.IsLive():
		return ""
	var _rows: Variant = DataMgr.Instance.Table("enemies")
	if _rows is Array:
		for _row in _rows:
			if _row is Dictionary and str((_row as Dictionary).get("tag", (_row as Dictionary).get("id", ""))) == enemyId:
				return str((_row as Dictionary).get("sprite", ""))
	return ""


## 世界里的怪按战斗场景的占格比例定高：1x1 人类 = 主角画出来的高度，2x2 = 2 倍，最多 3 倍。
## 占格取 enemies.json 的 size_w/size_h，和战斗里 unit.size 是同一份数据。
func MonsterWorldSize(texture: Texture2D, spritePath: String) -> Vector2:
	var _w := 1
	var _h := 1
	var _data = DataMgr.Instance
	if DataMgr.IsLive():
		var _rows: Variant = _data.table("enemies")
		if _rows is Array:
			for _row in _rows:
				if _row is Dictionary and str(_row.get("sprite", "")) == spritePath:
					_w = int(_row.get("sizeW", 1))
					_h = int(_row.get("sizeH", 1))
					break
	var _factor := clampf(float(_w + _h) * 0.5, 1.0, 3.0)
	var _height := (heroSize.y - 22.0) * heroArtScale * _factor
	var _width := _height
	if texture != null and texture.get_height() > 0:
		_width = _height * float(texture.get_width()) / float(texture.get_height())
	return Vector2(_width, _height)


## 地震后往空地上撒碎石：没有物件、没有树、不在通道上才放，免得盖住原来的东西。
## 同一片震区已有碎石时不重复堆，总量封顶——反复震只是复用旧的。
## disaster_center 由视图转发时传 _last_disaster_center（灾心是灾害件的状态，不搬）。
func ScatterDebris(doomed: Dictionary, skip: Dictionary, disasterCenter: Vector2i) -> void:
	var _objects: Array = map.get("objects", [])
	var _existing := 0
	for _raw in _objects:
		if _raw is Dictionary:
			var _old: Dictionary = _raw
			var _oldCell := Vector2i(int(_old.get("x", -1)), int(_old.get("y", -1)))
			if doomed.has(_oldCell) and str(_old.get("type", "")) == "rock":
				_existing += 1
	var _room := QUAKE_DEBRIS_CAP - _existing
	if _room <= 0:
		return
	var _rng := RandomNumberGenerator.new()
	_rng.seed = absi(int(map.get("seed", 0))) + doomed.size() * 7919
	for _rawCell in doomed.keys():
		if _room <= 0:
			break
		var _cell: Vector2i = _rawCell
		if skip.has(_cell) or _cell == disasterCenter or objectsByCell.has(_cell) or specs.has(_cell) \
				or HasTreeAt(_cell):
			continue
		if _rng.randf() > 0.5:
			continue
		var _obj := {
			"type": "rock",
			"variant": "group" if _rng.randf() < 0.55 else "one",
			"x": _cell.x,
			"y": _cell.y,
		}
		_objects.append(_obj)
		CollectMapObject(_obj)
		if streamCells.has(_cell) and fogLayer.IsExplored(_cell):
			AcquireCell(_cell)
		_room -= 1
	map["objects"] = _objects


## 落地那件东西：飞行 token 交回池子，格子已铺开就立刻按垃圾状态重挂。
func SettleDebris(control: Control, cell: Vector2i) -> void:
	if is_instance_valid(control):
		if control.has_meta("tornado"):
			control.RemoveMeta("tornado")
		var _pool = Pool()
		if _pool != null:
			_pool.Release(StringName(str(control.get_meta("poolKey", ""))), control)
		else:
			control.queue_free()
	if streamCells.has(cell):
		if cellTokens.has(cell):
			ReleaseCell(cell)
		EnsureTreeSpec(cell)
		if fogLayer.IsExplored(cell) and (specs.has(cell) or debris.has(cell)):
			AcquireCell(cell)
	resort.call()
