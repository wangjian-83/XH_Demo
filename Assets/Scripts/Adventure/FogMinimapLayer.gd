extends Node2D

# 迷雾与小地图组件, 维护探索迷雾数据与纹理, 小地图和大地图的底图, 迷雾材质, 英雄点, 石堆轮廓遮罩
@warning_ignore("shadowed_global_identifier")
# 世界规则脚本的预加载常量
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 默认视野半径, 英雄每步和己方城镇每个建筑格都按这个半径揭雾
const REVEAL_RADIUS := 6

# 开局初始揭雾半径
const START_REVEAL_RADIUS := 4

# 小地图显示类编号, 内陆水域
const MINIMAP_CLASS_INLAND := 12
# 小地图显示类编号, 海域
const MINIMAP_CLASS_SEA := 13

# 小地图局部窗口边长, 取 96x96 等距单位铺满 192x192 小图, 约每单位 2 像素, 视野比屏幕大约 3 倍
const MINIMAP_LOCAL_SPAN := 96.0

# 当前视野半径, 单位为格
var revealRadius := REVEAL_RADIUS

# 新格揭开迷雾后发出, 携带新格列表与是否播放动画
signal CellsRevealed(cells: Array, animate: bool)


# 设置揭雾半径并同步写入模拟对象
func SetRevealRadius(value: float) -> void:
	revealRadius = maxi(int(roundf(value)), 1)
	if sim != null:
		sim.SetRevealRadius(float(revealRadius))

# 小地图控件
var Minimap: Control
# 小地图底图纹理控件
var MiniTexture: TextureRect
# 小地图上的英雄位置点
var MiniHero: Panel
# 大地图底图纹理控件
var BigMapImage: TextureRect
# 大地图上的英雄位置点
var BigMapHero: Panel
# 大地图标题文本
var BigMapTitle: Label
# 大地图宽高比容器
var BigMapAspect: AspectRatioContainer
# 大地图标记容器
var BigMapMarkers: Control
# 小地图标记容器
var MiniMarkers: Control
# 世界物件列表, 只读引用外部传入的活数组
var objects: Array = []
# 会显示标记的物件缓存, 按物件数量变化重建, 怪物挪格不重建, 位置每次现读
var markerCandidates: Array = []
# 建立候选缓存时的物件数量
var markerCandidatesSize := -1
# 上次重算标记时的可视窗中心与是否已重算
var markerRefreshCenter := Vector2.ZERO
# 标记点是否已经按当前可视窗重算过
var markerRefreshed := false

# 等距瓦片的像素尺寸
var tile := Vector2(176.0, 88.0)
# 各物件变体对应的贴图显示高度
var propHeights: Dictionary = {}
# 外部传入的贴图加载回调
var textureLoader: Callable

# 地图宽度, 单位为格
var MapW := 64
# 地图高度, 单位为格
var MapH := 64

# 小地图局部视图中心, 等距坐标
var miniViewCenter := Vector2.ZERO
# 小地图局部视图跨度, 等距坐标
var miniViewSpan := Vector2(MINIMAP_LOCAL_SPAN, MINIMAP_LOCAL_SPAN)
# 小地图底图使用的着色器材质
var miniMaterial: ShaderMaterial

# 小地图底图是否已构建完成
var miniReady := false
# 小地图地形号二维表
var miniTiles: Array = []
# 小地图逐格地形号字节表
var miniTerrain := PackedByteArray()
# 小地图逐格显示类字节表
var miniClasses := PackedByteArray()
# 小地图逐格颜色小端双字表
var miniWords := PackedInt32Array()
# 小地图颜色双字表的原始字节
var miniBytes := PackedByteArray()
# 显示类到颜色双字的查表数组
var miniColorWords := PackedInt32Array()
# 需要描边的显示类到描边色双字的字典
var miniEdgeWords: Dictionary = {}
# 小地图底图图像
var miniImage: Image
# 小地图底图纹理
var miniBaseTexture: ImageTexture

# 探索模拟对象, 为空时使用本节点的回退逻辑
var sim = null
# 已探索格集合, 键为格子坐标
var explored: Dictionary = {}

# 调试开关, 打开后整张地图都视为已探索
var revealAllDebug := false
# 迷雾覆盖图像, 已探索格为白色
var fogImage: Image
# 迷雾覆盖纹理
var fogTexture: ImageTexture
# 石堆变体到覆盖格偏移列表的缓存
var rockFootprints: Dictionary = {}
# 被石堆轮廓遮住的格子集合
var rockMaskCells: Dictionary = {}


# 绑定界面节点与地图参数
func Setup(minimapNode: Control, miniTextureNode: TextureRect, miniHeroNode: Panel,
		bigMapImageNode: TextureRect, bigMapHeroNode: Panel,
		bigMapTitleNode: Label, bigMapAspectNode: AspectRatioContainer,
		tile: Vector2, propHeights: Dictionary, textureLoader: Callable,
		markerNode: Control = null, miniMarkerNode: Control = null) -> void:
	# 保存界面节点引用
	Minimap = minimapNode
	MiniTexture = miniTextureNode
	MiniHero = miniHeroNode
	BigMapImage = bigMapImageNode
	BigMapHero = bigMapHeroNode
	BigMapTitle = bigMapTitleNode
	BigMapAspect = bigMapAspectNode
	# 保存地图参数, 贴图加载回调和大小地图标记容器
	self.tile = tile
	self.propHeights = propHeights
	self.textureLoader = textureLoader
	BigMapMarkers = markerNode
	MiniMarkers = miniMarkerNode


# 注入世界物件活数组, 小地图动态点只读位置和类型, 不复制物件
func SetMapObjects(objects: Array) -> void:
	self.objects = objects
	markerCandidatesSize = -1
	markerRefreshed = false


# 绑定探索模拟对象并接管探索表引用
func BindSim(sim) -> void:
	self.sim = sim
	if self.sim != null:
		# 模拟对象的探索表可能刚重建, 每次绑定都重新取引用
		explored = self.sim.Explored()
	else:
		explored = {}


# 是否已绑定探索模拟对象
func SimBound() -> bool:
	return sim != null


# 摘除组件, 清掉迷雾与石堆状态并释放纹理和物件引用
func Teardown() -> void:
	revealAllDebug = false
	# 清空探索记录并断开模拟对象
	if sim == null:
		explored.clear()
	explored = {}
	sim = null
	# 释放迷雾图像, 纹理, 石堆缓存和底图材质
	fogImage = null
	fogTexture = null
	rockFootprints.clear()
	rockMaskCells.clear()
	miniMaterial = null
	# 清空物件列表与标记候选缓存
	objects = []
	markerCandidates.clear()
	markerCandidatesSize = -1
	markerRefreshed = false


# 返回当前迷雾覆盖纹理
func FogTexture() -> ImageTexture:
	return fogTexture


# 只读查询, 判断这一格是否已探索
func IsExplored(cell: Vector2i) -> bool:
	return revealAllDebug or explored.has(cell)


# 调试用, 直接点亮整张地图的迷雾与标记
func RevealAllDebug() -> void:
	if revealAllDebug:
		return
	revealAllDebug = true
	# 把迷雾图像整张填白并同步到迷雾纹理
	if fogImage != null:
		fogImage.fill(Color.WHITE)
		if fogTexture != null:
			fogTexture.update(fogImage)
	if miniMaterial != null:
		RefreshMiniMarkers()


# 返回当前揭雾半径
func RevealRadius() -> int:
	return revealRadius


# 跑局快照 B4

# 导出已探索格, 优先从模拟对象读取
func ExportExplored() -> Dictionary:
	if sim != null:
		# 模拟对象导出的探索格数据
		var _simCells: Variant = sim.ExportExplored()
		if _simCells is Dictionary:
			return _simCells
		return {}
	return explored.duplicate()


# 导入已探索格并重画迷雾
func ImportExplored(explored: Dictionary) -> void:
	revealAllDebug = false
	if sim != null:
		sim.ImportExplored(explored)
		# 模拟对象当前的探索格表
		var _simCells: Variant = sim.Explored()
		if _simCells is Dictionary:
			self.explored = _simCells
		RedrawFogTexture()
		return
	if fogImage == null:
		return
	self.explored.clear()
	fogImage.fill(Color(0, 0, 0, 0))
	# 遍历导入数据里的每个坐标条目
	for _raw in explored.keys():
		# 把条目转成格子坐标
		var _cell := CellFromVariant(_raw)
		if not WORLD_LOGIC.InBounds(_cell, MapW, MapH):
			continue
		self.explored[_cell] = true
		fogImage.set_pixel(_cell.x, _cell.y, Color.WHITE)
	if fogTexture != null:
		fogTexture.update(fogImage)
	if miniMaterial != null:
		RefreshMiniMarkers()


# 按当前探索状态重画迷雾图像与纹理
func RedrawFogTexture() -> void:
	if fogImage == null:
		return
	# 调试模式下整张填白并刷新小地图标记
	if revealAllDebug:
		fogImage.fill(Color.WHITE)
		if fogTexture != null:
			fogTexture.update(fogImage)
		if miniMaterial != null:
			RefreshMiniMarkers()
		return
	fogImage.fill(Color(0, 0, 0, 0))
	# 遍历当前已探索格坐标
	for _rawCell in explored.keys():
		# 兼容格子对象和原始坐标格式
		var _cell: Vector2i = _rawCell if _rawCell is Vector2i else CellFromVariant(_rawCell)
		if WORLD_LOGIC.InBounds(_cell, MapW, MapH):
			fogImage.set_pixel(_cell.x, _cell.y, Color.WHITE)
	if fogTexture != null:
		fogTexture.update(fogImage)
	if miniMaterial != null:
		RefreshMiniMarkers()


# 按地图尺寸重建迷雾图像和纹理
func ConfigureFog(mapW: int, mapH: int) -> void:
	self.MapW = mapW
	self.MapH = mapH
	revealAllDebug = false
	if sim != null:
		sim.ImportExplored({})
		# 取模拟对象清空后的探索格表
		var _simCells: Variant = sim.Explored()
		if _simCells is Dictionary:
			explored = _simCells
	else:
		explored.clear()
	fogImage = Image.create(mapW, mapH, false, Image.FORMAT_RGBA8)
	fogImage.fill(Color(0, 0, 0, 0))
	fogTexture = ImageTexture.create_from_image(fogImage)


# 揭雾

# 揭开己方城镇的建筑占地与城门格迷雾
func RevealBuildings(objects: Array, starts: Array) -> void:
	if sim != null:
		PaintSimResult(sim.RevealBuildings(false), false)
		return
	# 取玩家所属阵营
	var _side := PlayerSide(starts)
	# 遍历全部世界物件
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		# 当前物件字典
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "town" or str(_obj.get("owner", "")) != _side:
			continue
		# 城镇占地格列表, 先放入城镇主格
		var _footprint: Array = [Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))]
		# 追加城镇建筑群的每个格子
		for _rawCell in _obj.get("cluster", []):
			_footprint.append(CellFromVariant(_rawCell))
		_footprint.append(CellFromVariant(_obj.get("gate", null)))
		# 遍历城镇所有占地格
		for _value in _footprint:
			# 当前占地格坐标
			var _cell := _value as Vector2i
			if WORLD_LOGIC.InBounds(_cell, MapW, MapH):
				RevealAround(_cell, false)


# 从出生点列表取玩家所属阵营, 缺省为蓝方
func PlayerSide(starts: Array) -> String:
	if starts.is_empty():
		return "blue"
	return str((starts[0] as Dictionary).get("owner", "blue"))


# 把数组, 字典或字符串形式的坐标转成格子坐标
func CellFromVariant(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value
	if value is Array and (value as Array).size() >= 2:
		# 把输入当作数组读取前两项
		var _arr: Array = value
		return Vector2i(int(_arr[0]), int(_arr[1]))
	if value is Dictionary:
		# 把输入当作字典读取横纵坐标
		var _dict: Dictionary = value
		if _dict.has("x") and _dict.has("y"):
			return Vector2i(int(_dict["x"]), int(_dict["y"]))
		return Vector2i(-1, -1)
	# 把输入转成去空白的文本
	var _text := str(value).strip_edges()
	if _text.begins_with("(") and _text.ends_with(")"):
		# 去掉括号后按逗号拆分文本
		var _parts := _text.substr(1, _text.length() - 2).split(",", false)
		if _parts.size() >= 2:
			return Vector2i(int(_parts[0].strip_edges()), int(_parts[1].strip_edges()))
	return Vector2i(-1, -1)


# 以某格为中心揭开周围一定半径的迷雾
func RevealAround(center: Vector2i, animate := true) -> void:
	if sim != null:
		# 规则半径以模拟对象为唯一来源, 调参值由其设置方法写入
		# 同步取回新格并立即绘制, 开局揭雾早于事件订阅, 不能只等通知
		PaintSimResult(sim.RevealAround(center, SimRevealRadius(), animate), animate)
		return
	RevealWithRadius(center, revealRadius, animate)


# 读取模拟对象的揭雾半径并限制至少为 1
func SimRevealRadius() -> int:
	# 读取模拟对象返回的半径值
	var _value: Variant = sim.RevealRadius()
	if _value is int or _value is float:
		return maxi(int(_value), 1)
	return revealRadius


# 绘制模拟对象返回的新格
func PaintSimResult(cells: Variant, animate: bool) -> void:
	if cells is Array:
		PaintAndEmit(cells, animate)


# 揭开出生点周围的开局视野
func RevealStart(center: Vector2i) -> void:
	if sim != null:
		PaintSimResult(sim.RevealStart(center, false), false)
		return
	RevealWithRadius(center, START_REVEAL_RADIUS, false)


# 按指定半径揭开迷雾, 无模拟对象时走本地回退
func RevealWithRadius(center: Vector2i, radius: int, animate: bool) -> void:
	if sim != null:
		PaintSimResult(sim.RevealAround(center, radius, animate), animate)
		return
	if fogImage == null:
		return
	# 本地计算本次新揭开的格子
	var _touched := WORLD_LOGIC.RevealCells(center, radius, explored, MapW, MapH, tile)
	# 遍历本次新揭开的格子
	for _rawCell in _touched:
		# 当前新揭开格坐标
		var _cell: Vector2i = _rawCell
		self.explored[_cell] = true
		fogImage.set_pixel(_cell.x, _cell.y, Color.WHITE)
	if _touched.is_empty():
		return
	fogTexture.update(fogImage)
	# 立绘显示交给世界侧处理, 物件池在视图层, 这里整批抛出并保持逐格结果一致
	CellsRevealed.emit(_touched, animate)


# 逐格点亮未探索格并发出新格信号
func PaintAndEmit(cells: Array, animate: bool) -> void:
	if cells.is_empty() or fogImage == null:
		return
	# 收集本次真正新点亮的格子
	var _fresh: Array = []
	# 遍历待应用的一组格子
	for _rawCell in cells:
		# 当前待处理格坐标
		var _cell: Vector2i = _rawCell
		if not WORLD_LOGIC.InBounds(_cell, MapW, MapH):
			continue
		if fogImage.get_pixel(_cell.x, _cell.y).a > 0.5:
			continue
		fogImage.set_pixel(_cell.x, _cell.y, Color.WHITE)
		_fresh.append(_cell)
	# 有新点亮格时才更新纹理并通知世界侧
	if _fresh.is_empty():
		return
	fogTexture.update(fogImage)
	CellsRevealed.emit(_fresh, animate)


# 外部应用一组已探索格
func ApplyExplored(cells: Array, animate: bool = false) -> void:
	if cells.is_empty():
		return
	PaintAndEmit(cells, animate)


# 对外揭雾入口, 预留给飞鸟落点揭雾, 由世界侧转发到这里
func RevealCell(cell: Vector2i) -> void:
	RevealAround(cell, true)


# 小地图

# 构建小地图底图, 着色器材质和标记基础
func SetupMinimap(tiles: Array) -> void:
	# 地形显示类到小地图颜色的对照表
	var _colors := [
		Color("80a85e"), Color("a28254"), Color("2f5a2f"),
		Color("6fd0ee"), Color("e2c24a"), Color("d6b674"),
		Color("baaa96"), Color("9c917f"), Color("d2c9b5"), Color("8c8171"),
		Color("787068"), Color("b8452a"),
		Color("6fd0ee"), Color("1d4f86"),
	]
	# 山岩不描边, 山体占地多为 3x3 小团, 按四邻描边会把大半格子染成深黄
	# 大地图上整片山脉只剩一圈暗线, 所以山岩整格亮黄
	var _edgeColors := {
		AdventureModelDefine.FOREST: Color("223e22"),
		MINIMAP_CLASS_INLAND: Color("2a7f9e"),
		MINIMAP_CLASS_SEA: Color("0c2c52"),
	}
	# 底图整块快写, 先把颜色表转成 RGBA 小端双字, 与逐格写入像素的结果一致
	# 再按行查表写入 PackedInt32Array, 最后转成字节交给图像创建接口
	# 省掉逐格设置像素的颜色装箱, 地形号到颜色下标的映射保持不变
	var _missWord := WORLD_LOGIC.RgbaWord(Color.MAGENTA)
	# 颜色对照表对应的小端颜色双字数组
	var _colorWords := PackedInt32Array()
	_colorWords.resize(256)
	# 填满 256 个地形号的颜色查表
	for _i in range(256):
		if _i < _colors.size():
			# 取当前地形号对应的颜色
			var _entry: Color = _colors[_i]
			_colorWords[_i] = WORLD_LOGIC.RgbaWord(_entry)
		else:
			_colorWords[_i] = _missWord
	# 地形号先摊成一格一字节, 描边要查四邻, 按字节数组读取比回读二维表快
	var _terrain := PackedByteArray()
	_terrain.resize(MapW * MapH)
	# 逐行把地形号写入字节表
	for _y in range(MapH):
		# 当前行的地形数据, 缺失时为空数组
		var _row: Array = tiles[_y] if _y < tiles.size() else []
		# 当前行在字节表里的起始下标
		var _base := _y * MapW
		# 逐列读取当前格的地形号
		for _x in range(MapW):
			# 当前格地形号, 越界时按 0 处理
			var _terrainId := int(_row[_x]) if _x < _row.size() else 0
			_terrain[_base + _x] = clampi(_terrainId, 0, 255) if _terrainId >= 0 else 255
	# 海域判定, 从图边所有水格出发, 四邻连通的水都算海, 剩下的水算内陆湖或河
	var _seaMask := PackedByteArray()
	_seaMask.resize(MapW * MapH)
	# 海域搜索的待访问格队列
	var _queue := PackedInt32Array()
	# 从上下两条图边收集水格作为搜索起点
	for _x in range(MapW):
		# 顶边当前列的格子下标
		var _top := _x
		if _terrain[_top] == AdventureModelDefine.WATER and _seaMask[_top] == 0:
			_seaMask[_top] = 1
			_queue.append(_top)
		# 底边当前列的格子下标
		var _bottom := (MapH - 1) * MapW + _x
		if _terrain[_bottom] == AdventureModelDefine.WATER and _seaMask[_bottom] == 0:
			_seaMask[_bottom] = 1
			_queue.append(_bottom)
	# 从左右两条图边收集水格作为搜索起点
	for _y in range(MapH):
		# 左边当前行的格子下标
		var _left := _y * MapW
		if _terrain[_left] == AdventureModelDefine.WATER and _seaMask[_left] == 0:
			_seaMask[_left] = 1
			_queue.append(_left)
		# 右边当前行的格子下标
		var _right := _y * MapW + MapW - 1
		if _terrain[_right] == AdventureModelDefine.WATER and _seaMask[_right] == 0:
			_seaMask[_right] = 1
			_queue.append(_right)
	# 队列读取游标
	var _cursor := 0
	while _cursor < _queue.size():
		# 取出队首格子下标
		var _idx := _queue[_cursor]
		_cursor += 1
		# 队首格子的横坐标
		var _x := _idx % MapW
		@warning_ignore("integer_division")
		# 队首格子的纵坐标
		var _y := _idx / MapW
		# 检查左右相邻格并把连通的水格入队
		if _x > 0 and _terrain[_idx - 1] == AdventureModelDefine.WATER and _seaMask[_idx - 1] == 0:
			_seaMask[_idx - 1] = 1
			_queue.append(_idx - 1)
		if _x < MapW - 1 and _terrain[_idx + 1] == AdventureModelDefine.WATER and _seaMask[_idx + 1] == 0:
			_seaMask[_idx + 1] = 1
			_queue.append(_idx + 1)
		# 检查上下相邻格并把连通的水格入队
		if _y > 0 and _terrain[_idx - MapW] == AdventureModelDefine.WATER and _seaMask[_idx - MapW] == 0:
			_seaMask[_idx - MapW] = 1
			_queue.append(_idx - MapW)
		if _y < MapH - 1 and _terrain[_idx + MapW] == AdventureModelDefine.WATER and _seaMask[_idx + MapW] == 0:
			_seaMask[_idx + MapW] = 1
			_queue.append(_idx + MapW)
	# 复制地形表作为显示类表
	var _classes := _terrain.duplicate()
	# 把每个水格改写成海域或内陆类
	for _i in range(_classes.size()):
		if _terrain[_i] == AdventureModelDefine.WATER:
			_classes[_i] = MINIMAP_CLASS_SEA if _seaMask[_i] == 1 else MINIMAP_CLASS_INLAND
	# 小地图逐格颜色双字数组
	var _words := PackedInt32Array()
	_words.resize(MapW * MapH)
	# 按显示类查表填入每格颜色
	for _i in range(_words.size()):
		_words[_i] = _colorWords[_classes[_i]]
	# 描边只做有实心形状的显示类, 图边也算边界, 海岸线不会缺一圈
	var _edgeWords := {}
	# 预先把描边颜色转成小端双字
	for _rawId in _edgeColors:
		_edgeWords[int(_rawId)] = WORLD_LOGIC.RgbaWord(_edgeColors[_rawId])
	# 逐行检查需要描边的格子
	for _y in range(MapH):
		# 当前行在颜色表里的起始下标
		var _base := _y * MapW
		# 逐列检查当前格的显示类
		for _x in range(MapW):
			# 当前格的显示类编号
			var _classId := int(_classes[_base + _x])
			if not _edgeWords.has(_classId):
				continue
			# 图边上的格子默认算作边界
			var _bordered := _x == 0 or _x == MapW - 1 or _y == 0 or _y == MapH - 1
			if not _bordered:
				# 当前格在逐格数组里的下标
				var _index := _base + _x
				_bordered = int(_classes[_index - 1]) != _classId \
					or int(_classes[_index + 1]) != _classId \
					or int(_classes[_index - MapW]) != _classId \
					or int(_classes[_index + MapW]) != _classId
			if _bordered:
				_words[_base + _x] = _edgeWords[_classId]
	# 用颜色双字数组创建小地图底图纹理
	var _texture := ImageTexture.create_from_image(
		Image.create_from_data(MapW, MapH, false, Image.FORMAT_RGBA8, _words.to_byte_array()))
	# 常驻中间结果, 灾后只重写受灾格, 不再整图重算
	miniTiles = tiles
	miniTerrain = _terrain
	miniClasses = _classes
	miniWords = _words
	miniBytes = _words.to_byte_array()
	# 保存颜色查表, 描边色表, 底图图像和纹理
	miniColorWords = _colorWords
	miniEdgeWords = _edgeWords
	miniImage = Image.create_from_data(MapW, MapH, false, Image.FORMAT_RGBA8, miniBytes)
	miniBaseTexture = _texture
	miniReady = true
	# 等距投影由着色器反算, 纹理控件只挂一张 1 比 1 占位纹理决定绘制矩形
	# 小图是正方形, 大图由宽高比容器拉成 2 比 1, 真正的底图和迷雾都走着色器参数
	var _placeholder := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	_placeholder.fill(Color.WHITE)
	# 供大小地图控件挂载的一像素占位纹理
	var _placeholderTexture := ImageTexture.create_from_image(_placeholder)
	MiniTexture.texture = _placeholderTexture
	# 标记点按底图适配后的留边矩形换算, 绘制方式必须和它一致, 不能改成裁切铺满
	MiniTexture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	BigMapImage.texture = _placeholderTexture
	# 等距整图的包围盒是 2 比 1, 宽为地图宽高之和, 高为其一半
	BigMapAspect.ratio = 2.0
	BigMapTitle.text = "世界地图 · %d×%d" % [MapW, MapH]
	# 加载小地图和大地图共用的迷雾着色器
	var _shader := load("res://Assets/Resources/Shaders/MinimapFog.gdshader") as Shader
	# 小地图底图材质
	var _miniMaterial := ShaderMaterial.new()
	_miniMaterial.shader = _shader
	MiniTexture.material = _miniMaterial
	# 大地图底图材质
	var _bigMaterial := ShaderMaterial.new()
	_bigMaterial.shader = _shader
	BigMapImage.material = _bigMaterial
	self.miniMaterial = _miniMaterial
	# 给两套材质写入共用的着色器参数
	for _raw in [_miniMaterial, _bigMaterial]:
		# 当前正在配置的材质
		var _material: ShaderMaterial = _raw
		_material.set_shader_parameter("baseMap", _texture)
		_material.set_shader_parameter("exploredMap", fogTexture)
		_material.set_shader_parameter("mapSize", Vector2(MapW, MapH))
	# 等距整图的宽高跨度
	var _mapSpan := float(MapW + MapH)
	_bigMaterial.set_shader_parameter("viewCenter", Vector2(_mapSpan * 0.5, _mapSpan * 0.25))
	_bigMaterial.set_shader_parameter("viewSpan", Vector2(_mapSpan, _mapSpan * 0.5))
	# 设置小地图初始视窗并配置两套材质的边缘参数
	miniViewSpan = Vector2(MINIMAP_LOCAL_SPAN, MINIMAP_LOCAL_SPAN)
	miniViewCenter = Vector2(_mapSpan * 0.5, _mapSpan * 0.25)
	_miniMaterial.set_shader_parameter("viewCenter", miniViewCenter)
	_miniMaterial.set_shader_parameter("viewSpan", miniViewSpan)
	_miniMaterial.set_shader_parameter("outsideAlpha", 1.0)
	_miniMaterial.set_shader_parameter("circular", 1.0)
	_bigMaterial.set_shader_parameter("outsideAlpha", 0.0)
	_bigMaterial.set_shader_parameter("circular", 0.0)


# 按英雄格子坐标更新小地图
func UpdateMinimap(heroCell: Vector2i) -> void:
	UpdateMinimapAt(Vector2(heroCell))


# 灾后只重写受灾格的小地图底色, 不重建整张底图
func PatchMinimapCells(cells: Array) -> void:
	if not miniReady or miniImage == null or miniBaseTexture == null:
		SetupMinimap(miniTiles)
		return
	if cells.is_empty():
		return
	# 局部缓存地图宽度
	var _w := MapW
	# 局部缓存地图高度
	var _h := MapH
	# 记录地形变化后需要重写的行
	var _dirtyRows := {}
	# 遍历灾后传入的受影响的格子
	for _rawCell in cells:
		if not (_rawCell is Vector2i):
			continue
		# 当前受影响的格子
		var _cell: Vector2i = _rawCell
		if _cell.x < 0 or _cell.y < 0 or _cell.x >= _w or _cell.y >= _h:
			continue
		# 当前格在一维表里的下标
		var _index := _cell.y * _w + _cell.x
		# 读取当前格的新地形号
		var _terrainId := int(miniTiles[_cell.y][_cell.x]) \
			if _cell.y < miniTiles.size() and _cell.x < (miniTiles[_cell.y] as Array).size() else 0
		# 把地形号限制在字节范围内
		var _value := clampi(_terrainId, 0, 255) if _terrainId >= 0 else 255
		if miniTerrain[_index] == _value:
			continue
		miniTerrain[_index] = _value
		_dirtyRows[_cell.y] = true
		# 遍历受影响的格及其上下邻行
		for _dy in range(-1, 2):
			# 遍历受影响的格及其左右邻列
			for _dx in range(-1, 2):
				# 当前邻格坐标
				var _n := Vector2i(_cell.x + _dx, _cell.y + _dy)
				if _n.x >= 0 and _n.y >= 0 and _n.x < _w and _n.y < _h:
					miniClasses[_n.y * _w + _n.x] = MiniClassAt(_n.x, _n.y)
					_dirtyRows[_n.y] = true
	if _dirtyRows.is_empty():
		return
	# 遍历所有需要重写的行号
	for _rawY in _dirtyRows.keys():
		# 当前要重写的行号
		var _y: int = _rawY
		# 当前行在一维表里的起始下标
		var _base := _y * _w
		# 逐列重填这一行的颜色双字
		for _x in range(_w):
			miniWords[_base + _x] = miniColorWords[miniClasses[_base + _x]]
		# 逐列重新检查这一行的描边
		for _x in range(_w):
			# 当前格的显示类编号
			var _classId := int(miniClasses[_base + _x])
			if not miniEdgeWords.has(_classId):
				continue
			# 图边上的格子默认算作边界
			var _bordered := _x == 0 or _x == _w - 1 or _y == 0 or _y == _h - 1
			if not _bordered:
				# 当前格在逐格数组里的下标
				var _index := _base + _x
				_bordered = int(miniClasses[_index - 1]) != _classId \
					or int(miniClasses[_index + 1]) != _classId \
					or int(miniClasses[_index - _w]) != _classId \
					or int(miniClasses[_index + _w]) != _classId
			# 四邻显示类不同时给这一格写描边色
			if _bordered:
				miniWords[_base + _x] = miniEdgeWords[_classId]
	miniBytes = miniWords.to_byte_array()
	miniImage.set_data(_w, _h, false, Image.FORMAT_RGBA8, miniBytes)
	miniBaseTexture.update(miniImage)


# 求单格显示类, 水按是否连到图边分海域或内陆, 其余直接用地形号
func MiniClassAt(x: int, y: int) -> int:
	# 目标格在一维表里的下标
	var _index := y * MapW + x
	# 目标格的地形号
	var _terrainId := int(miniTerrain[_index])
	if _terrainId != AdventureModelDefine.WATER:
		return _terrainId
	# 海域判定不能只看 3x3, 一格水是否连到图边要沿整张图的水面走
	# 局部补丁里拿不到完整搜索结果, 退化成和已判定为海的邻格连通就算海
	# 并继续向外传播直到不再变化, 只碰这次受灾格周围的水
	var _classId := MINIMAP_CLASS_INLAND
	if miniClasses[_index] == MINIMAP_CLASS_SEA:
		return MINIMAP_CLASS_SEA
	if x == 0 or y == 0 or x == MapW - 1 or y == MapH - 1:
		return MINIMAP_CLASS_SEA
	# 局部海域搜索的待访问格队列
	var _queue := PackedInt32Array([_index])
	# 记录已经访问过的格子
	var _seen := {_index: true}
	# 队列读取游标
	var _cursor := 0
	while _cursor < _queue.size():
		# 取出队首格子下标
		var _current := _queue[_cursor]
		_cursor += 1
		# 队首格子的横坐标
		var _cx := _current % MapW
		@warning_ignore("integer_division")
		# 队首格子的纵坐标
		var _cy := _current / MapW
		# 检查上下左右四个相邻方向
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			# 邻格横坐标
			var _nx: int = _cx + _dir.x
			# 邻格纵坐标
			var _ny: int = _cy + _dir.y
			if _nx < 0 or _ny < 0 or _nx >= MapW or _ny >= MapH:
				_classId = MINIMAP_CLASS_SEA
				_cursor = _queue.size()
				break
			# 邻格在一维表里的下标
			var _ni := _ny * MapW + _nx
			if _seen.has(_ni) or int(miniTerrain[_ni]) != AdventureModelDefine.WATER:
				continue
			_seen[_ni] = true
			# 邻格已经是海域, 沿着它也能到图边
			if miniClasses[_ni] == MINIMAP_CLASS_SEA:
				_classId = MINIMAP_CLASS_SEA
				_cursor = _queue.size()
				break
			_queue.append(_ni)
	return _classId


# 浮点格坐标版本, 移动途中逐帧调用, 点跟着脚下的连续位置走, 不等走到终点才跳
func UpdateMinimapAt(cellPos: Vector2) -> void:
	if Minimap == null or Minimap.size.x <= 0.0:
		return
	UpdateMinimapView(cellPos)
	# 标记点只在可视窗挪动超过半格时重算, 逐帧全表扫物件每次移动约有 4ms 固定开销
	if not markerRefreshed or miniViewCenter.distance_to(markerRefreshCenter) >= 0.5:
		RefreshMiniMarkers()
	# 计算底图适配后画在小地图控件里的矩形
	var _drawn := WORLD_LOGIC.FitTexture(Minimap.size, MiniTexture.texture, Vector2.ZERO)
	# 计算英雄在小地图视窗里的相对锚点
	var _anchor := WORLD_LOGIC.IsoAnchorView(cellPos, MapH, miniViewCenter, miniViewSpan)
	# 圆形小图, 玩家贴边时把点夹在内切圆里, 不要跑到框外
	var _delta := _anchor - Vector2(0.5, 0.5)
	# 偏移向量的长度
	var _dist := _delta.length()
	if _dist > 0.46:
		_anchor = Vector2(0.5, 0.5) + _delta / _dist * 0.46
	MiniHero.position = _drawn.position + _anchor * _drawn.size - Vector2(3, 3)
	UpdateBigMapHeroAt(cellPos)


# 更新小地图局部视图中心与跨度
func UpdateMinimapView(cellPos: Vector2) -> void:
	# 等距整图的宽高跨度
	var _mapSpan := float(MapW + MapH)
	# 英雄在等距横向轴上的位置
	var _heroU := cellPos.x - cellPos.y + float(MapH)
	# 英雄在等距纵向轴上的位置
	var _heroV := (cellPos.x + cellPos.y) * 0.5 + 0.5
	# 局部视窗的半边长
	var _half := MINIMAP_LOCAL_SPAN * 0.5
	miniViewSpan = Vector2(MINIMAP_LOCAL_SPAN, MINIMAP_LOCAL_SPAN)
	miniViewCenter = Vector2(
		clampf(_heroU, _half, maxf(_half, _mapSpan - _half)),
		clampf(_heroV, _half, maxf(_half, _mapSpan * 0.5 - _half)))
	if miniMaterial != null:
		miniMaterial.set_shader_parameter("viewCenter", miniViewCenter)
		miniMaterial.set_shader_parameter("viewSpan", miniViewSpan)


# 重算小地图上的城镇, 建筑, 怪物和 NPC 标记
func RefreshMiniMarkers() -> void:
	if MiniMarkers == null:
		return
	if markerCandidatesSize != objects.size():
		RebuildMarkerCandidates()
	# 收集本次要显示的小地图标记
	var _items: Array = []
	# 遍历会出标记的候选物件
	for _raw in markerCandidates:
		# 当前候选物件字典
		var _obj: Dictionary = _raw
		# 当前物件的类型
		var _type := str(_obj.get("type", ""))
		# 标记显示类型, 空字符串表示不显示
		var _kind := ""
		# 城镇所属阵营
		var _owner := ""
		if _type == "town":
			_kind = "town"
			_owner = str(_obj.get("owner", ""))
		elif _type == "prop":
			# 建筑类物件的变体名
			var _variant := str(_obj.get("variant", ""))
			if AdventureModelDefine.CITY_BUILDINGS.has(_variant) or _variant == "paifang":
				_kind = "building"
		elif _type == "cave":
			# 洞（副本FB）入口在小地图上按建筑图标显示
			_kind = "building"
		elif _type == "monster" or _type == "npc" or bool(_obj.get("npc", false)) or bool(_obj.get("peaceful", false)):
			# 判断这个非玩家角色是否属于友好阵营
			var _isNpc := _type == "npc" or bool(_obj.get("npc", false)) or bool(_obj.get("peaceful", false))
			_kind = "npc" if _isNpc else "monster"
		if _kind.is_empty():
			continue
		# 当前物件所在格子
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _cell.x < 0 or _cell.y < 0:
			continue
		# 先算窗口位置, 窗外的直接丢弃, 省掉探索状态查询
		var _uv := WORLD_LOGIC.IsoAnchorView(Vector2(_cell), MapH, miniViewCenter, miniViewSpan)
		if _uv.x < 0.0 or _uv.x > 1.0 or _uv.y < 0.0 or _uv.y > 1.0:
			continue
		if not IsExplored(_cell):
			continue
		_items.append({"uv": _uv, "kind": _kind, "owner": _owner})
	MiniMarkers.call("SetMarkers", _items)
	markerRefreshCenter = miniViewCenter
	markerRefreshed = true


# 只留会出标记的城镇, 建筑, 怪物和 NPC, 其余大量物件不再逐帧遍历
func RebuildMarkerCandidates() -> void:
	markerCandidates.clear()
	# 遍历世界物件列表
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		# 当前物件字典
		var _obj: Dictionary = _raw
		# 当前物件的类型
		var _type := str(_obj.get("type", ""))
		if _type == "town" or _type == "prop" or _type == "cave" or _type == "monster" or _type == "npc" \
				or bool(_obj.get("npc", false)) or bool(_obj.get("peaceful", false)):
			markerCandidates.append(_obj)
	markerCandidatesSize = objects.size()


# 大图英雄点按格子比例设锚点, 地图无论放大到多少或窗口怎么变, 点都压在那一格中心
func UpdateBigMapHeroAt(cellPos: Vector2) -> void:
	if BigMapHero == null:
		return
	# 按地图宽高求格子在小地图里的相对锚点
	var _anchor := WORLD_LOGIC.CellAnchorF(cellPos, MapW, MapH)
	# 英雄点的水平锚点比例
	var _rx := _anchor.x
	# 英雄点的垂直锚点比例
	var _ry := _anchor.y
	BigMapHero.anchor_left = _rx
	BigMapHero.anchor_right = _rx
	BigMapHero.anchor_top = _ry
	BigMapHero.anchor_bottom = _ry


# 大地图标记

# 标记只在已探索格出现, 包括城镇, 矿洞, 资源点, 宝箱和房屋
func RefreshBigMapMarkers(objects: Array) -> void:
	if BigMapMarkers == null:
		return
	# 收集本次要显示的大地图标记
	var _items: Array = []
	# 遍历世界物件列表
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		# 当前物件字典
		var _obj: Dictionary = _raw
		# 当前物件所在格子
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _cell.x < 0 or _cell.y < 0 or not IsExplored(_cell):
			continue
		# 判断物件对应的标记类型
		var _kind := MarkerKind(_obj)
		if _kind.is_empty():
			continue
		# 把有效标记的格子, 类型, 阵营和资源写入列表
		_items.append({
			"cell": _cell,
			"kind": _kind,
			"owner": str(_obj.get("owner", "")),
			"resource": str(_obj.get("resource", "")),
		})
	BigMapMarkers.call("SetMarkers", _items, Vector2i(MapW, MapH))


# 判断物件在大地图上的标记类型
func MarkerKind(obj: Dictionary) -> String:
	# 当前物件的类型
	var _type := str(obj.get("type", ""))
	# 怪物不上大地图, 否则会变成全景雷达, 小地图也只画地形与玩家
	if _type == "town" or _type == "mine" or _type == "resource" or _type == "chest":
		return _type
	if _type == "prop":
		# 建筑类物件的变体名
		var _variant := str(obj.get("variant", ""))
		if AdventureModelDefine.CITY_BUILDINGS.has(_variant) or _variant == "paifang":
			return "building"
	if _type == "cave":
		# 洞（副本FB）入口在大地图上按建筑图标显示
		return "building"
	return ""


# 石堆轮廓进显示遮罩

# 按石堆贴图不透明区域算出它覆盖的格子偏移
func RockFootprint(variant: String) -> Array:
	if rockFootprints.has(variant):
		return rockFootprints[variant]
	# 收集石堆覆盖的格子偏移
	var _offsets: Array = []
	# 加载石堆变体的贴图
	var _texture: Texture2D = textureLoader.call("art/world/props/%s.webp" % variant)
	if _texture != null and _texture.get_width() > 0 and _texture.get_height() > 0:
		# 取贴图像素数据
		var _image := _texture.get_image()
		if _image != null and not _image.is_empty():
			# 石堆贴图在场景里的目标高度
			var _targetHeight := float(propHeights.get(variant, 180.0))
			# 按贴图宽高比换算出的目标宽度
			var _targetWidth := _targetHeight * float(_texture.get_width()) / float(_texture.get_height())
			if _targetWidth > 430.0:
				_targetWidth = 430.0
				_targetHeight = _targetWidth * float(_texture.get_height()) / float(_texture.get_width())
			# 贴图像素宽度
			var _imgW := _image.get_width()
			# 贴图像素高度
			var _imgH := _image.get_height()
			# 遍历石堆周围的行偏移
			for _dy in range(-6, 7):
				# 遍历石堆周围的列偏移
				for _dx in range(-6, 7):
					# 当前被检查格中心的屏幕横坐标
					var _centerX := float(_dx - _dy) * tile.x * 0.5
					# 当前被检查格中心的屏幕纵坐标
					var _centerY := float(_dx + _dy) * tile.y * 0.5
					# 命中贴图不透明区域的采样点数
					var _covered := 0
					# 落在菱形格内的采样点总数
					var _samples := 0
					# 遍历纵向采样偏移
					for _oy in [-0.68, -0.23, 0.23, 0.68]:
						# 遍历横向采样偏移
						for _ox in [-0.68, -0.23, 0.23, 0.68]:
							# 当前采样点的横坐标
							var _sx := _centerX + float(_ox) * tile.x * 0.5
							# 当前采样点的纵坐标
							var _sy := _centerY + float(_oy) * tile.y * 0.5
							if absf(_sx) / (tile.x * 0.5) + absf(_sy) / (tile.y * 0.5) > 1.0:
								continue
							_samples += 1
							# 采样点换算到贴图上的横向比例
							var _u := (_sx + _targetWidth * 0.5) / _targetWidth
							# 采样点换算到贴图上的纵向比例
							var _v := (_sy + _targetHeight) / _targetHeight
							if _u < 0.0 or _u > 1.0 or _v < 0.0 or _v > 1.0:
								continue
							# 贴图上的采样像素横坐标
							var _px := clampi(int(_u * float(_imgW)), 0, _imgW - 1)
							# 贴图上的采样像素纵坐标
							var _py := clampi(int(_v * float(_imgH)), 0, _imgH - 1)
							if _image.get_pixel(_px, _py).a > 0.5:
								_covered += 1
					if _samples > 0 and _covered * 5 >= _samples:
						_offsets.append(Vector2i(_dx, _dy))
	rockFootprints[variant] = _offsets
	return _offsets


# 登记被石堆覆盖的格子及其轮廓偏移格
func MarkRockCell(cell: Vector2i, variant: String) -> void:
	rockMaskCells[cell] = true
	# 遍历石堆轮廓覆盖的格子偏移
	for _rawOff in RockFootprint(variant):
		# 当前轮廓偏移
		var _off: Vector2i = _rawOff
		# 当前被遮罩的格子坐标
		var _masked := cell + _off
		if WORLD_LOGIC.InBounds(_masked, MapW, MapH):
			rockMaskCells[_masked] = true


# 移除单个被石堆覆盖的格子
func UnmarkRockCell(cell: Vector2i) -> void:
	rockMaskCells.erase(cell)


# 清空全部石堆遮罩记录
func ClearRockCells() -> void:
	rockMaskCells.clear()


# 只读查询, 判断这一格是否被石堆轮廓盖住, 世界侧绘制行走范围时跳过它
func RockMasked(cell: Vector2i) -> bool:
	return rockMaskCells.has(cell)
