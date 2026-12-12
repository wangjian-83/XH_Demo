extends Node2D

# 迷雾与小地图件（结构优化清单 10.2"可登记可摘的独立节点"）,, 探索迷雾的数据与纹理,小地图/大地图的底图·迷雾材质·英雄点,石堆轮廓进显示遮罩那套 .
@warning_ignore("shadowed_global_identifier")
# 常量: 世界逻辑 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 视野半径,英雄每步,己方城镇每个建筑格都按这个半径揭雾 .
const REVEAL_RADIUS := 6

# 常量: startrevealradius .
const START_REVEAL_RADIUS := 4

# 常量: 小地图classinland .
const MINIMAP_CLASS_INLAND := 12
# 常量: 小地图class海 .
const MINIMAP_CLASS_SEA := 13

# 小地图局部窗口,正方形局部视图，取 96×96 个等距单位铺满 192×192 小图（2 像素/单位），, 视野比屏幕大约 3 倍 .
const MINIMAP_LOCAL_SPAN := 96.0

# 视野半径（格） .
var revealRadius := REVEAL_RADIUS

# 信号: 格revealed .
signal CellsRevealed(cells: Array, animate: bool)


# setrevealradius .
func SetRevealRadius(value: float) -> void:
	revealRadius = maxi(int(roundf(value)), 1)
	if sim != null:
		sim.SetRevealRadius(float(revealRadius))

# 小地图 .
var Minimap: Control
# 小贴图 .
var MiniTexture: TextureRect
# 小英雄 .
var MiniHero: Panel
# 大地图图像 .
var BigMapImage: TextureRect
# 大地图英雄 .
var BigMapHero: Panel
# 大地图标题 .
var BigMapTitle: Label
# 大地图aspect .
var BigMapAspect: AspectRatioContainer
# 大地图标记 .
var BigMapMarkers: Control
# 小标记 .
var MiniMarkers: Control
# 物件 .
var objects: Array = []

# 瓦片 .
var tile := Vector2(176.0, 88.0)
# propheights .
var propHeights: Dictionary = {}
# 贴图loader .
var textureLoader: Callable

# 地图宽度 .
var mapW := 64
# 地图高度 .
var mapH := 64

# 小view中心 .
var miniViewCenter := Vector2.ZERO
# 小viewspan .
var miniViewSpan := Vector2(MINIMAP_LOCAL_SPAN, MINIMAP_LOCAL_SPAN)
# 小材质 .
var miniMaterial: ShaderMaterial

# 小就绪 .
var miniReady := false
# 小tiles .
var miniTiles: Array = []
# 小地形 .
var miniTerrain := PackedByteArray()
# 小classes .
var miniClasses := PackedByteArray()
# 小words .
var miniWords := PackedInt32Array()
# 小bytes .
var miniBytes := PackedByteArray()
# 小colorwords .
var miniColorWords := PackedInt32Array()
# 小边界words .
var miniEdgeWords: Dictionary = {}
# 小图像 .
var miniImage: Image
# 小基础贴图 .
var miniBaseTexture: ImageTexture

# sim .
var sim = null
# 已探索 .
var explored: Dictionary = {}

# revealalldebug .
var revealAllDebug := false
# 迷雾图像 .
var fogImage: Image
# 迷雾贴图 .
var fogTexture: ImageTexture
# rockfootprints .
var rockFootprints: Dictionary = {}
# rockmask格 .
var rockMaskCells: Dictionary = {}


# setup .
func Setup(minimapNode: Control, miniTextureNode: TextureRect, miniHeroNode: Panel,
		bigMapImageNode: TextureRect, bigMapHeroNode: Panel,
		bigMapTitleNode: Label, bigMapAspectNode: AspectRatioContainer,
		tile: Vector2, propHeights: Dictionary, textureLoader: Callable,
		markerNode: Control = null, miniMarkerNode: Control = null) -> void:
	Minimap = minimapNode
	MiniTexture = miniTextureNode
	MiniHero = miniHeroNode
	BigMapImage = bigMapImageNode
	BigMapHero = bigMapHeroNode
	BigMapTitle = bigMapTitleNode
	BigMapAspect = bigMapAspectNode
	self.tile = tile
	self.propHeights = propHeights
	self.textureLoader = textureLoader
	BigMapMarkers = markerNode
	MiniMarkers = miniMarkerNode


# 世界物件仓库的活数组灌进来（小地图动态点只读位置/类型，不复制物件） .
func SetMapObjects(objects: Array) -> void:
	self.objects = objects


# bindsim .
func BindSim(sim) -> void:
	self.sim = sim
	if sim != null:
		# sim 的探索表可能是刚重建的（如 load_checkpoint 换了一张新表），每次都重新取引用。
		explored = sim.Explored()
	else:
		explored = {}


# simbound .
func SimBound() -> bool:
	return sim != null


# 摘件,清掉迷雾与石堆状态,放开纹理引用 .
func Teardown() -> void:
	revealAllDebug = false
	if sim == null:
		explored.clear()
	explored = {}
	sim = null
	fogImage = null
	fogTexture = null
	rockFootprints.clear()
	rockMaskCells.clear()
	miniMaterial = null
	objects = []


# 迷雾贴图 .
func FogTexture() -> ImageTexture:
	return fogTexture


# 只读查询,这一格探过没有 .
func IsExplored(cell: Vector2i) -> bool:
	return revealAllDebug or explored.has(cell)


# revealalldebug .
func RevealAllDebug() -> void:
	if revealAllDebug:
		return
	revealAllDebug = true
	if fogImage != null:
		fogImage.fill(Color.WHITE)
		if fogTexture != null:
			fogTexture.update(fogImage)
	if miniMaterial != null:
		RefreshMiniMarkers()


# revealradius .
func RevealRadius() -> int:
	return revealRadius


# ------------------------------------------------------------------ 跑局快照（B4）

# exportexplored .
func ExportExplored() -> Dictionary:
	if sim != null:
		var _simCells: Variant = sim.ExportExplored()
		if _simCells is Dictionary:
			return _simCells
		return {}
	return explored.duplicate()


# importexplored .
func ImportExplored(explored: Dictionary) -> void:
	revealAllDebug = false
	if sim != null:
		sim.ImportExplored(explored)
		var _simCells: Variant = sim.Explored()
		if _simCells is Dictionary:
			explored = _simCells
		RedrawFogTexture()
		return
	if fogImage == null:
		return
	self.explored.clear()
	fogImage.fill(Color(0, 0, 0, 0))
	for _raw in explored.keys():
		var _cell := CellFromVariant(_raw)
		if not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
			continue
		self.explored[_cell] = true
		fogImage.set_pixel(_cell.x, _cell.y, Color.WHITE)
	if fogTexture != null:
		fogTexture.update(fogImage)
	if miniMaterial != null:
		RefreshMiniMarkers()


# redraw迷雾贴图 .
func RedrawFogTexture() -> void:
	if fogImage == null:
		return
	if revealAllDebug:
		fogImage.fill(Color.WHITE)
		if fogTexture != null:
			fogTexture.update(fogImage)
		if miniMaterial != null:
			RefreshMiniMarkers()
		return
	fogImage.fill(Color(0, 0, 0, 0))
	for _rawCell in explored.keys():
		var _cell: Vector2i = _rawCell if _rawCell is Vector2i else CellFromVariant(_rawCell)
		if WORLD_LOGIC.InBounds(_cell, mapW, mapH):
			fogImage.set_pixel(_cell.x, _cell.y, Color.WHITE)
	if fogTexture != null:
		fogTexture.update(fogImage)
	if miniMaterial != null:
		RefreshMiniMarkers()


# configure迷雾 .
func ConfigureFog(mapW: int, mapH: int) -> void:
	self.MapW = mapW
	self.MapH = mapH
	revealAllDebug = false
	if sim != null:
		sim.ImportExplored({})
		var _simCells: Variant = sim.Explored()
		if _simCells is Dictionary:
			explored = _simCells
	else:
		explored.clear()
	fogImage = Image.create(mapW, mapH, false, Image.FORMAT_RGBA8)
	fogImage.fill(Color(0, 0, 0, 0))
	fogTexture = ImageTexture.create_from_image(fogImage)


# ------------------------------------------------------------------ 揭雾

# revealbuildings .
func RevealBuildings(objects: Array, starts: Array) -> void:
	if sim != null:
		PaintSimResult(sim.RevealBuildings(false), false)
		return
	var _side := PlayerSide(starts)
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "town" or str(_obj.get("owner", "")) != _side:
			continue
		var _footprint: Array = [Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))]
		for _rawCell in _obj.get("cluster", []):
			_footprint.append(CellFromVariant(_rawCell))
		_footprint.append(CellFromVariant(_obj.get("gate", null)))
		for _value in _footprint:
			var _cell := _value as Vector2i
			if WORLD_LOGIC.InBounds(_cell, mapW, mapH):
				RevealAround(_cell, false)


# playerside .
func PlayerSide(starts: Array) -> String:
	if starts.is_empty():
		return "blue"
	return str((starts[0] as Dictionary).get("owner", "blue"))


# 格fromvariant .
func CellFromVariant(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value
	if value is Array and (value as Array).size() >= 2:
		var _arr: Array = value
		return Vector2i(int(_arr[0]), int(_arr[1]))
	if value is Dictionary:
		var _dict: Dictionary = value
		if _dict.has("x") and _dict.has("y"):
			return Vector2i(int(_dict["x"]), int(_dict["y"]))
		return Vector2i(-1, -1)
	var _text := str(value).strip_edges()
	if _text.begins_with("(") and _text.ends_with(")"):
		var _parts := _text.substr(1, _text.length() - 2).split(",", false)
		if _parts.size() >= 2:
			return Vector2i(int(_parts[0].strip_edges()), int(_parts[1].strip_edges()))
	return Vector2i(-1, -1)


# 揭示周围 .
func RevealAround(center: Vector2i, animate := true) -> void:
	if sim != null:
		# 规则半径只有 sim 一个源（tuning 经 set_reveal_radius 落进去）。
		# 同步取回新格当场画：开机揭雾发生在事件订阅之前，不能只等 fog_revealed。
		PaintSimResult(sim.RevealAround(center, SimRevealRadius(), animate), animate)
		return
	RevealWithRadius(center, revealRadius, animate)


# simrevealradius .
func SimRevealRadius() -> int:
	var _value: Variant = sim.RevealRadius()
	if _value is int or _value is float:
		return maxi(int(_value), 1)
	return revealRadius


# paintsimresult .
func PaintSimResult(cells: Variant, animate: bool) -> void:
	if cells is Array:
		PaintAndEmit(cells, animate)


# revealstart .
func RevealStart(center: Vector2i) -> void:
	if sim != null:
		PaintSimResult(sim.RevealStart(center, false), false)
		return
	RevealWithRadius(center, START_REVEAL_RADIUS, false)


# revealwithradius .
func RevealWithRadius(center: Vector2i, radius: int, animate: bool) -> void:
	if sim != null:
		PaintSimResult(sim.RevealAround(center, radius, animate), animate)
		return
	if fogImage == null:
		return
	var _touched := WORLD_LOGIC.RevealCells(center, radius, explored, mapW, mapH, tile)
	for _rawCell in _touched:
		var _cell: Vector2i = _rawCell
		self.explored[_cell] = true
		fogImage.set_pixel(_cell.x, _cell.y, Color.WHITE)
	if _touched.is_empty():
		return
	fogTexture.update(fogImage)
	# 立绘揭出归世界侧（物件池在视图）：整批上抛，逐格口径与原 _reveal_tokens 一致。
	CellsRevealed.emit(_touched, animate)


# paintandemit .
func PaintAndEmit(cells: Array, animate: bool) -> void:
	if cells.is_empty() or fogImage == null:
		return
	var _fresh: Array = []
	for _rawCell in cells:
		var _cell: Vector2i = _rawCell
		if not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
			continue
		if fogImage.get_pixel(_cell.x, _cell.y).a > 0.5:
			continue
		fogImage.set_pixel(_cell.x, _cell.y, Color.WHITE)
		_fresh.append(_cell)
	if _fresh.is_empty():
		return
	fogTexture.update(fogImage)
	CellsRevealed.emit(_fresh, animate)


# applyexplored .
func ApplyExplored(cells: Array, animate: bool = false) -> void:
	if cells.is_empty():
		return
	PaintAndEmit(cells, animate)


# 对外揭雾入口（预留,鸟落点揭雾——鸟件上抛落点信号，世界侧转到这里） .
func RevealCell(cell: Vector2i) -> void:
	RevealAround(cell, true)


# ------------------------------------------------------------------ 小地图

# setup小地图 .
func SetupMinimap(tiles: Array) -> void:
	var _colors := [
		Color("80a85e"), Color("a28254"), Color("2f5a2f"),
		Color("6fd0ee"), Color("e2c24a"), Color("d6b674"),
		Color("baaa96"), Color("9c917f"), Color("d2c9b5"), Color("8c8171"),
		Color("787068"), Color("b8452a"),
		Color("6fd0ee"), Color("1d4f86"),
	]
	# 山岩不描边：山体的 footprint 多为 3×3 小团，按四邻描边会把 8/9 的格子染成深黄，
	# 大地图上整片山脉只剩一圈暗线（用户 2026-12-01 报"完全没有山脉"）。山岩整格亮黄。
	var _edgeColors := {
		AdventureModelDefine.FOREST: Color("223e22"),
		MINIMAP_CLASS_INLAND: Color("2a7f9e"),
		MINIMAP_CLASS_SEA: Color("0c2c52"),
	}
	# 底图整块快写：先把颜色表量化成 RGBA 小端双字（截断口径与 set_pixel 逐位一致），
	# 再按行查表灌 PackedInt32Array，最后一趟 to_byte_array() 交给 create_from_data，
	# 省掉逐格 set_pixel 的 Color 装箱；地形号到颜色下标的映射不变。
	var _missWord := WORLD_LOGIC.RgbaWord(Color.MAGENTA)
	var _colorWords := PackedInt32Array()
	_colorWords.resize(256)
	for _i in range(256):
		if _i < _colors.size():
			var _entry: Color = _colors[_i]
			_colorWords[_i] = WORLD_LOGIC.RgbaWord(_entry)
		else:
			_colorWords[_i] = _missWord
	# 地形号先摊成一格一字节：描边要查四邻，按 byte 数组读比回读 Array 行快。
	var _terrain := PackedByteArray()
	_terrain.resize(mapW * mapH)
	for _y in range(mapH):
		var _row: Array = tiles[_y] if _y < tiles.size() else []
		var _base := _y * mapW
		for _x in range(mapW):
			var _terrainId := int(_row[_x]) if _x < _row.size() else 0
			_terrain[_base + _x] = clampi(_terrainId, 0, 255) if _terrainId >= 0 else 255
	# 海域判定：从图边所有水格出发，四邻连通的水都算海；剩下的水是内陆湖/河。
	var _seaMask := PackedByteArray()
	_seaMask.resize(mapW * mapH)
	var _queue := PackedInt32Array()
	for _x in range(mapW):
		var _top := _x
		if _terrain[_top] == AdventureModelDefine.WATER and _seaMask[_top] == 0:
			_seaMask[_top] = 1
			_queue.append(_top)
		var _bottom := (mapH - 1) * mapW + _x
		if _terrain[_bottom] == AdventureModelDefine.WATER and _seaMask[_bottom] == 0:
			_seaMask[_bottom] = 1
			_queue.append(_bottom)
	for _y in range(mapH):
		var _left := _y * mapW
		if _terrain[_left] == AdventureModelDefine.WATER and _seaMask[_left] == 0:
			_seaMask[_left] = 1
			_queue.append(_left)
		var _right := _y * mapW + mapW - 1
		if _terrain[_right] == AdventureModelDefine.WATER and _seaMask[_right] == 0:
			_seaMask[_right] = 1
			_queue.append(_right)
	var _cursor := 0
	while _cursor < _queue.size():
		var _idx := _queue[_cursor]
		_cursor += 1
		var _x := _idx % mapW
		var _y := _idx / mapW
		if _x > 0 and _terrain[_idx - 1] == AdventureModelDefine.WATER and _seaMask[_idx - 1] == 0:
			_seaMask[_idx - 1] = 1
			_queue.append(_idx - 1)
		if _x < mapW - 1 and _terrain[_idx + 1] == AdventureModelDefine.WATER and _seaMask[_idx + 1] == 0:
			_seaMask[_idx + 1] = 1
			_queue.append(_idx + 1)
		if _y > 0 and _terrain[_idx - mapW] == AdventureModelDefine.WATER and _seaMask[_idx - mapW] == 0:
			_seaMask[_idx - mapW] = 1
			_queue.append(_idx - mapW)
		if _y < mapH - 1 and _terrain[_idx + mapW] == AdventureModelDefine.WATER and _seaMask[_idx + mapW] == 0:
			_seaMask[_idx + mapW] = 1
			_queue.append(_idx + mapW)
	var _classes := _terrain.duplicate()
	for _i in range(_classes.size()):
		if _terrain[_i] == AdventureModelDefine.WATER:
			_classes[_i] = MINIMAP_CLASS_SEA if _seaMask[_i] == 1 else MINIMAP_CLASS_INLAND
	var _words := PackedInt32Array()
	_words.resize(mapW * mapH)
	for _i in range(_words.size()):
		_words[_i] = _colorWords[_classes[_i]]
	# 描边只做四类有实心形状的显示类；图边也算边界，海岸线不会缺一圈。
	var _edgeWords := {}
	for _rawId in _edgeColors:
		_edgeWords[int(_rawId)] = WORLD_LOGIC.RgbaWord(_edgeColors[_rawId])
	for _y in range(mapH):
		var _base := _y * mapW
		for _x in range(mapW):
			var _classId := int(_classes[_base + _x])
			if not _edgeWords.has(_classId):
				continue
			var _bordered := _x == 0 or _x == mapW - 1 or _y == 0 or _y == mapH - 1
			if not _bordered:
				var _index := _base + _x
				_bordered = int(_classes[_index - 1]) != _classId \
					or int(_classes[_index + 1]) != _classId \
					or int(_classes[_index - mapW]) != _classId \
					or int(_classes[_index + mapW]) != _classId
			if _bordered:
				_words[_base + _x] = _edgeWords[_classId]
	var _texture := ImageTexture.create_from_image(
		Image.create_from_data(mapW, mapH, false, Image.FORMAT_RGBA8, _words.to_byte_array()))
	# 常驻中间结果：灾后 patch_minimap_cells 只重写受灾格，不再整图重算。
	miniTiles = tiles
	miniTerrain = _terrain
	miniClasses = _classes
	miniWords = _words
	miniBytes = _words.to_byte_array()
	miniColorWords = _colorWords
	miniEdgeWords = _edgeWords
	miniImage = Image.create_from_data(mapW, mapH, false, Image.FORMAT_RGBA8, miniBytes)
	miniBaseTexture = _texture
	miniReady = true
	# 等距投影由 shader 反算：TextureRect 只挂一张 1:1 占位纹理决定画出来的矩形
	# （小图是正方形，大图由 AspectRatioContainer 拉成 2:1），真正的底图/迷雾都走 shader uniform。
	var _placeholder := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	_placeholder.fill(Color.WHITE)
	var _placeholderTexture := ImageTexture.create_from_image(_placeholder)
	MiniTexture.texture = _placeholderTexture
	# 标记点按 fit_texture 的留边矩形换算，绘制方式必须和它一致，不能改成裁切铺满。
	MiniTexture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	BigMapImage.texture = _placeholderTexture
	# 等距整图的包围盒是 2:1（宽 W+H、高 (W+H)/2）。
	BigMapAspect.ratio = 2.0
	BigMapTitle.text = "世界地图 · %d×%d" % [mapW, mapH]
	var _shader := load("res://Assets/Resources/Shaders/MinimapFog.gdshader") as Shader
	var _miniMaterial := ShaderMaterial.new()
	_miniMaterial.shader = _shader
	MiniTexture.material = _miniMaterial
	var _bigMaterial := ShaderMaterial.new()
	_bigMaterial.shader = _shader
	BigMapImage.material = _bigMaterial
	self.miniMaterial = _miniMaterial
	for _raw in [_miniMaterial, _bigMaterial]:
		var _material: ShaderMaterial = _raw
		_material.set_shader_parameter("base_map", _texture)
		_material.set_shader_parameter("explored_map", fogTexture)
		_material.set_shader_parameter("MapSize", Vector2(mapW, mapH))
	var _mapSpan := float(mapW + mapH)
	_bigMaterial.set_shader_parameter("viewCenter", Vector2(_mapSpan * 0.5, _mapSpan * 0.25))
	_bigMaterial.set_shader_parameter("viewSpan", Vector2(_mapSpan, _mapSpan * 0.5))
	miniViewSpan = Vector2(MINIMAP_LOCAL_SPAN, MINIMAP_LOCAL_SPAN)
	miniViewCenter = Vector2(_mapSpan * 0.5, _mapSpan * 0.25)
	_miniMaterial.set_shader_parameter("viewCenter", miniViewCenter)
	_miniMaterial.set_shader_parameter("viewSpan", miniViewSpan)
	_miniMaterial.set_shader_parameter("outsideAlpha", 1.0)
	_miniMaterial.set_shader_parameter("circular", 1.0)
	_bigMaterial.set_shader_parameter("outsideAlpha", 0.0)
	_bigMaterial.set_shader_parameter("circular", 0.0)


# 更新小地图 .
func UpdateMinimap(heroCell: Vector2i) -> void:
	UpdateMinimapAt(Vector2(heroCell))


# 灾后只重写受灾格的小地图底色，不重建整张底图 .
func PatchMinimapCells(cells: Array) -> void:
	if not miniReady or miniImage == null or miniBaseTexture == null:
		SetupMinimap(miniTiles)
		return
	if cells.is_empty():
		return
	var _w := mapW
	var _h := mapH
	var _dirtyRows := {}
	for _rawCell in cells:
		if not (_rawCell is Vector2i):
			continue
		var _cell: Vector2i = _rawCell
		if _cell.x < 0 or _cell.y < 0 or _cell.x >= _w or _cell.y >= _h:
			continue
		var _index := _cell.y * _w + _cell.x
		var _terrainId := int(miniTiles[_cell.y][_cell.x]) \
			if _cell.y < miniTiles.size() and _cell.x < (miniTiles[_cell.y] as Array).size() else 0
		var _value := clampi(_terrainId, 0, 255) if _terrainId >= 0 else 255
		if miniTerrain[_index] == _value:
			continue
		miniTerrain[_index] = _value
		_dirtyRows[_cell.y] = true
		for _dy in range(-1, 2):
			for _dx in range(-1, 2):
				var _n := Vector2i(_cell.x + _dx, _cell.y + _dy)
				if _n.x >= 0 and _n.y >= 0 and _n.x < _w and _n.y < _h:
					miniClasses[_n.y * _w + _n.x] = MiniClassAt(_n.x, _n.y)
					_dirtyRows[_n.y] = true
	if _dirtyRows.is_empty():
		return
	for _rawY in _dirtyRows.keys():
		var _y: int = _rawY
		var _base := _y * _w
		for _x in range(_w):
			miniWords[_base + _x] = miniColorWords[miniClasses[_base + _x]]
		for _x in range(_w):
			var _classId := int(miniClasses[_base + _x])
			if not miniEdgeWords.has(_classId):
				continue
			var _bordered := _x == 0 or _x == _w - 1 or _y == 0 or _y == _h - 1
			if not _bordered:
				var _index := _base + _x
				_bordered = int(miniClasses[_index - 1]) != _classId \
					or int(miniClasses[_index + 1]) != _classId \
					or int(miniClasses[_index - _w]) != _classId \
					or int(miniClasses[_index + _w]) != _classId
			if _bordered:
				miniWords[_base + _x] = miniEdgeWords[_classId]
	miniBytes = miniWords.to_byte_array()
	miniImage.set_data(_w, _h, false, Image.FORMAT_RGBA8, miniBytes)
	miniBaseTexture.update(miniImage)


# 单格显示类,水按是否连到图边分海域/内陆，其余直接用地形号 .
func MiniClassAt(x: int, y: int) -> int:
	var _index := y * mapW + x
	var _terrainId := int(miniTerrain[_index])
	if _terrainId != AdventureModelDefine.WATER:
		return _terrainId
	# 海域判定不能只看 3×3：一格水是否连到图边要沿整张图的水面走。
	# 局部补丁里用完整 BFS 结果不可得，退化成"和已判定为海的邻格连通则算海"，
	# 并继续向外传播，直到不再变化——只碰这次受灾格周围的水。
	var _classId := MINIMAP_CLASS_INLAND
	if miniClasses[_index] == MINIMAP_CLASS_SEA:
		return MINIMAP_CLASS_SEA
	if x == 0 or y == 0 or x == mapW - 1 or y == mapH - 1:
		return MINIMAP_CLASS_SEA
	var _queue := PackedInt32Array([_index])
	var _seen := {_index: true}
	var _cursor := 0
	while _cursor < _queue.size():
		var _current := _queue[_cursor]
		_cursor += 1
		var _cx := _current % mapW
		var _cy := _current / mapW
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var _nx: int = _cx + _dir.x
			var _ny: int = _cy + _dir.y
			if _nx < 0 or _ny < 0 or _nx >= mapW or _ny >= mapH:
				_classId = MINIMAP_CLASS_SEA
				_cursor = _queue.size()
				break
			var _ni := _ny * mapW + _nx
			if _seen.has(_ni) or int(miniTerrain[_ni]) != AdventureModelDefine.WATER:
				continue
			_seen[_ni] = true
			# 邻格已经是海域，沿着它也能到图边。
			if miniClasses[_ni] == MINIMAP_CLASS_SEA:
				_classId = MINIMAP_CLASS_SEA
				_cursor = _queue.size()
				break
			_queue.append(_ni)
	return _classId


# 浮点格坐标版本,移动途中逐帧调，点跟着脚下的连续位置走，不等走到终点才跳 .
func UpdateMinimapAt(cellPos: Vector2) -> void:
	if Minimap == null or Minimap.size.x <= 0.0:
		return
	UpdateMinimapView(cellPos)
	RefreshMiniMarkers()
	var _drawn := WORLD_LOGIC.FitTexture(Minimap.size, MiniTexture.texture, Vector2.ZERO)
	var _anchor := WORLD_LOGIC.IsoAnchorView(cellPos, mapH, miniViewCenter, miniViewSpan)
	# 圆形小图：玩家贴边时把点夹在内切圆里，别跑到框外。
	var _delta := _anchor - Vector2(0.5, 0.5)
	var _dist := _delta.length()
	if _dist > 0.46:
		_anchor = Vector2(0.5, 0.5) + _delta / _dist * 0.46
	MiniHero.position = _drawn.position + _anchor * _drawn.size - Vector2(3, 3)
	UpdateBigMapHeroAt(cellPos)


# update小地图view .
func UpdateMinimapView(cellPos: Vector2) -> void:
	var _mapSpan := float(mapW + mapH)
	var _heroU := cellPos.x - cellPos.y + float(mapH)
	var _heroV := (cellPos.x + cellPos.y) * 0.5 + 0.5
	var _half := MINIMAP_LOCAL_SPAN * 0.5
	miniViewSpan = Vector2(MINIMAP_LOCAL_SPAN, MINIMAP_LOCAL_SPAN)
	miniViewCenter = Vector2(
		clampf(_heroU, _half, maxf(_half, _mapSpan - _half)),
		clampf(_heroV, _half, maxf(_half, _mapSpan * 0.5 - _half)))
	if miniMaterial != null:
		miniMaterial.set_shader_parameter("viewCenter", miniViewCenter)
		miniMaterial.set_shader_parameter("viewSpan", miniViewSpan)


# refresh小标记 .
func RefreshMiniMarkers() -> void:
	if MiniMarkers == null:
		return
	var _items: Array = []
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _type := str(_obj.get("type", ""))
		var _kind := ""
		var _owner := ""
		if _type == "town":
			_kind = "town"
			_owner = str(_obj.get("owner", ""))
		elif _type == "prop":
			var _variant := str(_obj.get("variant", ""))
			if AdventureModelDefine.CITY_BUILDINGS.has(_variant) or _variant == "paifang":
				_kind = "building"
		elif _type == "monster" or _type == "npc" or bool(_obj.get("npc", false)) or bool(_obj.get("peaceful", false)):
			var _isNpc := _type == "npc" or bool(_obj.get("npc", false)) or bool(_obj.get("peaceful", false))
			_kind = "npc" if _isNpc else "monster"
		if _kind.is_empty():
			continue
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _cell.x < 0 or _cell.y < 0 or not IsExplored(_cell):
			continue
		var _uv := WORLD_LOGIC.IsoAnchorView(Vector2(_cell), mapH, miniViewCenter, miniViewSpan)
		if _uv.x < 0.0 or _uv.x > 1.0 or _uv.y < 0.0 or _uv.y > 1.0:
			continue
		_items.append({"uv": _uv, "kind": _kind, "owner": _owner})
	MiniMarkers.call("SetMarkers", _items)


# 大图英雄点按格子比例设锚点,地图无论放大到多少,窗口怎么变，点都压在那一格中心 .
func UpdateBigMapHeroAt(cellPos: Vector2) -> void:
	if BigMapHero == null:
		return
	var _anchor := WORLD_LOGIC.CellAnchorF(cellPos, mapW, mapH)
	var _rx := _anchor.x
	var _ry := _anchor.y
	BigMapHero.anchor_left = _rx
	BigMapHero.anchor_right = _rx
	BigMapHero.anchor_top = _ry
	BigMapHero.anchor_bottom = _ry


# ------------------------------------------------------------------ 大地图标记

# 标记只在已探索格出现,城镇/矿洞/资源点/宝箱/房子 .
func RefreshBigMapMarkers(objects: Array) -> void:
	if BigMapMarkers == null:
		return
	var _items: Array = []
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _cell.x < 0 or _cell.y < 0 or not IsExplored(_cell):
			continue
		var _kind := MarkerKind(_obj)
		if _kind.is_empty():
			continue
		_items.append({
			"cell": _cell,
			"kind": _kind,
			"owner": str(_obj.get("owner", "")),
			"resource": str(_obj.get("resource", "")),
		})
	BigMapMarkers.call("SetMarkers", _items, Vector2i(mapW, mapH))


# markerkind .
func MarkerKind(obj: Dictionary) -> String:
	var _type := str(obj.get("type", ""))
	# 怪物不上大地图（11-10 用户口径：不然成全景雷达，怪没有秘密）；小地图只画地形与玩家。
	if _type == "town" or _type == "mine" or _type == "resource" or _type == "chest":
		return _type
	if _type == "prop":
		var _variant := str(obj.get("variant", ""))
		if AdventureModelDefine.CITY_BUILDINGS.has(_variant) or _variant == "paifang":
			return "building"
	return ""


# ------------------------------------------------------------------ 石堆轮廓进显示遮罩

# rockfootprint .
func RockFootprint(variant: String) -> Array:
	if rockFootprints.has(variant):
		return rockFootprints[variant]
	var _offsets: Array = []
	var _texture: Texture2D = textureLoader.call("art/world/props/%s.webp" % variant)
	if _texture != null and _texture.get_width() > 0 and _texture.get_height() > 0:
		var _image := _texture.get_image()
		if _image != null and not _image.is_empty():
			var _targetHeight := float(propHeights.get(variant, 180.0))
			var _targetWidth := _targetHeight * float(_texture.get_width()) / float(_texture.get_height())
			if _targetWidth > 430.0:
				_targetWidth = 430.0
				_targetHeight = _targetWidth * float(_texture.get_height()) / float(_texture.get_width())
			var _imgW := _image.get_width()
			var _imgH := _image.get_height()
			for _dy in range(-6, 7):
				for _dx in range(-6, 7):
					var _centerX := float(_dx - _dy) * tile.x * 0.5
					var _centerY := float(_dx + _dy) * tile.y * 0.5
					var _covered := 0
					var _samples := 0
					for _oy in [-0.68, -0.23, 0.23, 0.68]:
						for _ox in [-0.68, -0.23, 0.23, 0.68]:
							var _sx := _centerX + float(_ox) * tile.x * 0.5
							var _sy := _centerY + float(_oy) * tile.y * 0.5
							if absf(_sx) / (tile.x * 0.5) + absf(_sy) / (tile.y * 0.5) > 1.0:
								continue
							_samples += 1
							var _u := (_sx + _targetWidth * 0.5) / _targetWidth
							var _v := (_sy + _targetHeight) / _targetHeight
							if _u < 0.0 or _u > 1.0 or _v < 0.0 or _v > 1.0:
								continue
							var _px := clampi(int(_u * float(_imgW)), 0, _imgW - 1)
							var _py := clampi(int(_v * float(_imgH)), 0, _imgH - 1)
							if _image.get_pixel(_px, _py).a > 0.5:
								_covered += 1
					if _samples > 0 and _covered * 5 >= _samples:
						_offsets.append(Vector2i(_dx, _dy))
	rockFootprints[variant] = _offsets
	return _offsets


# markrock格 .
func MarkRockCell(cell: Vector2i, variant: String) -> void:
	rockMaskCells[cell] = true
	for _rawOff in RockFootprint(variant):
		var _off: Vector2i = _rawOff
		var _masked := cell + _off
		if WORLD_LOGIC.InBounds(_masked, mapW, mapH):
			rockMaskCells[_masked] = true


# unmarkrock格 .
func UnmarkRockCell(cell: Vector2i) -> void:
	rockMaskCells.erase(cell)


# clearrock格 .
func ClearRockCells() -> void:
	rockMaskCells.clear()


# 只读查询,这一格被石堆轮廓盖着（世界侧画行走范围显示时跳过它） .
func RockMasked(cell: Vector2i) -> bool:
	return rockMaskCells.has(cell)
