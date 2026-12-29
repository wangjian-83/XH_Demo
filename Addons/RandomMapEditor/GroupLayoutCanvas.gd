@tool
extends Control

## 独立布置组画布：等距格（与游戏同为 176×88）上按真实立绘与红蓝占地格展示组内部件 .
## 支持左键拖拽部件（松手吸附整数格）/点左侧素材后点画布放置/右键或 Delete 删除/滚轮缩放/中键平移 .

signal PartsChanged
signal SelectionChanged(index: int)
signal StatusHint(text: String)

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const PLANNER := preload("res://Assets/Scripts/Adventure/GroupLayoutPlanner.gd")
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

const TILE := Vector2(176.0, 88.0)
const TEX_ROOT := "res://Assets/Resources/Texture/"
const BG_COLOR := Color(0.12, 0.14, 0.12, 1.0)
const GRID_LINE := Color(0.35, 0.42, 0.35, 0.35)
const BLOCK_FILL := Color(0.85, 0.22, 0.22, 0.32)
const BLOCK_LINE := Color(0.95, 0.32, 0.32, 0.95)
const WALK_FILL := Color(0.2, 0.65, 0.85, 0.24)
const WALK_LINE := Color(0.35, 0.85, 1.0, 0.9)
const BOUND_LINE := Color(1.0, 0.84, 0.32, 0.95)


#region 变量
# 当前组定义字典（与 MapEditorPanel.groups 中的组为同一引用 , 拖动直接写 elements） .
var groupDef: Dictionary = {}
# 数据表交互形状缓存 .
var shapes: Dictionary = {}
# 立绘贴图缓存（键为 art/xxx 路径） .
var texCache: Dictionary = {}
# 部件描述缓存 , 按 elements 下标缓存（增删/拖动结束后重建） .
var partCache: Dictionary = {}
# 各部件算好的立绘尺寸（像素） , 键为 elements 下标 .
var artSizeCache: Dictionary = {}

# 当前选中部件下标（-1 表示未选中） .
var selectedIndex := -1
# 点击左侧素材后待放置的部件模板（Dictionary） , 空字典表示无待放模板 .
var pendingTemplate: Dictionary = {}

# 画布缩放倍率与平移偏移（屏幕像素） .
var canvasScale := 0.55
var panOffset := Vector2(420.0, 320.0)
# 平移状态 .
var panning := false
var panStartMouse := Vector2.ZERO
var panOrigin := Vector2.ZERO

# 拖拽部件状态 .
var draggingIndex := -1
var dragStartMouse := Vector2.ZERO
var dragStartCell := Vector2i.ZERO
var dragMoved := false
var hoverCell := Vector2i(100000, 100000)
#endregion


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	if shapes.is_empty():
		shapes = INTERACT_SHAPES.LoadShapes()
	set_process_unhandled_key_input(true)


func SetGroup(def: Dictionary) -> void:
	groupDef = def
	selectedIndex = -1
	pendingTemplate = {}
	draggingIndex = -1
	if shapes.is_empty():
		shapes = INTERACT_SHAPES.LoadShapes()
	partCache.clear()
	artSizeCache.clear()
	RebuildCaches()
	if selectedIndex < 0:
		SelectionChanged.emit(-1)
	queue_redraw()


func SetPending(template: Dictionary) -> void:
	pendingTemplate = template.duplicate(true)
	queue_redraw()


func ClearPending() -> void:
	pendingTemplate = {}
	queue_redraw()


func SelectPart(index: int) -> void:
	selectedIndex = index if index >= 0 and index < Elements().size() else -1
	SelectionChanged.emit(selectedIndex)
	queue_redraw()


func Elements() -> Array:
	var _els: Variant = groupDef.get("elements", [])
	return _els if _els is Array else []


func RebuildCaches() -> void:
	if shapes.is_empty():
		shapes = INTERACT_SHAPES.LoadShapes()
	partCache.clear()
	artSizeCache.clear()
	var _els := Elements()
	for _i in range(_els.size()):
		if not (_els[_i] is Dictionary):
			continue
		CachePart(_i, _els[_i])


func CachePart(index: int, element: Dictionary) -> void:
	var _p := PLANNER.DescribePart(element, shapes)
	partCache[index] = _p
	artSizeCache[index] = CalcArtSize(_p, element)


func CalcArtSize(part: Dictionary, element: Dictionary) -> Vector2:
	var _pType := str(part["type"])
	var _tex := LoadTex(str(part["art"]))
	if _pType == "npc":
		# NPC 在游戏里的显示高度为 (HeroSize.y - 22) * heroArtScale , 与角色同档约 150px .
		var _nh := 150.0
		var _nw := _nh
		if _tex != null and _tex.get_height() > 0:
			_nw = _nh * float(_tex.get_width()) / float(_tex.get_height())
		return Vector2(_nw, _nh)
	if _pType == "monster":
		var _mh := 150.0
		var _mw := _mh
		if _tex != null and _tex.get_height() > 0:
			_mw = _mh * float(_tex.get_width()) / float(_tex.get_height())
		var _heroRow := PLANNER.FindRow(PLANNER.ReadJsonArray(PLANNER.HEROES_PATH), str(part["enemyId"]))
		if not _heroRow.is_empty():
			var _wc := maxi(1, int(_heroRow.get("sizeW", 1)))
			var _hc := maxi(1, int(_heroRow.get("sizeH", 1)))
			_mh *= clampf(float(_wc + _hc) * 0.5, 1.0, 3.0)
			if _tex != null and _tex.get_height() > 0:
				_mw = _mh * float(_tex.get_width()) / float(_tex.get_height())
		return Vector2(_mw, _mh)

	# 建筑/山石/城/矿 : 按 InteractShapes.CanvasEntry 默认高度与系数 , 优先读数据表手填 artWidth/artHeight .
	var _key := str(part["shapeKey"])
	var _entry: Dictionary = INTERACT_SHAPES.CanvasEntry(_key)
	var _scale := float(_entry.get("scale", 1.0))
	var _height := float(_entry.get("height", 180.0)) * _scale
	var _cap := float(_entry.get("widthCap", 0.0)) * _scale
	var _explicit := Vector2.ZERO
	var _lookupKey := _key
	if _pType == "prop" and not _lookupKey.begins_with("prop:"):
		_lookupKey = "prop:" + _lookupKey
	# 建筑表 : variant 匹配（town 按 owner 蓝金匹配立绘名） .
	for _bRaw in PLANNER.ReadJsonArray(PLANNER.BUILDINGS_PATH):
		if not (_bRaw is Dictionary):
			continue
		var _b: Dictionary = _bRaw
		var _bKey := INTERACT_SHAPES.WorldKeyForRow("buildings", _b)
		if _bKey == _lookupKey:
			var _aw := float(_b.get("artWidth", 0.0))
			var _ah := float(_b.get("artHeight", 0.0))
			if _aw > 0.0 and _ah > 0.0:
				_explicit = Vector2(_aw, _ah)
			# 建筑行若立绘指向自定义 townBlue 而 variant 为空 , 用该表 height 规则 .
			break
	if _pType == "mountain" or _pType == "rock":
		for _sRaw in PLANNER.ReadJsonArray(PLANNER.SCENE_OBJECTS_PATH):
			if not (_sRaw is Dictionary):
				continue
			var _sr: Dictionary = _sRaw
			var _sk := str(_sr.get("worldKey", ""))
			if (_sk == _lookupKey) or (_lookupKey == "mountain:hill" and _sk == "mountain:small"):
				var _saw := float(_sr.get("artWidth", 0.0))
				var _sah := float(_sr.get("artHeight", 0.0))
				if _saw > 0.0 and _sah > 0.0:
					_explicit = Vector2(_saw, _sah)
				break
	if _explicit.x > 0.0:
		return _explicit
	if _tex == null or _tex.get_height() <= 0:
		return Vector2(_height, _height)
	var _aspect := float(_tex.get_width()) / float(_tex.get_height())
	var _width := _height * _aspect
	if _cap > 0.0 and _width > _cap:
		_width = _cap
		_height = _width / _aspect
	return Vector2(maxf(8.0, _width), maxf(8.0, _height))


func LoadTex(artPath: String) -> Texture2D:
	if artPath.is_empty():
		return null
	if texCache.has(artPath):
		return texCache[artPath]
	var _diskPath := TEX_ROOT
	if artPath.begins_with("art/"):
		_diskPath += artPath.substr(4)
	elif artPath.begins_with("res://"):
		_diskPath = artPath
	else:
		_diskPath += artPath
	var _tex: Texture2D = null
	if ResourceLoader.exists(_diskPath):
		_tex = load(_diskPath) as Texture2D
	if _tex == null and FileAccess.file_exists(_diskPath):
		var _img := Image.load_from_file(ProjectSettings.globalize_path(_diskPath))
		if _img != null and not _img.is_empty():
			_tex = ImageTexture.create_from_image(_img)
	texCache[artPath] = _tex
	return _tex


#region 坐标变换

## 组内格坐标（浮点格空间 , 0 表示外接框坐标系中的格子原点）转画布局部像素 .
func CellToScreen(cell: Vector2) -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.5) + panOffset + Vector2(
		(cell.x - cell.y) * TILE.x * 0.5,
		(cell.x + cell.y) * TILE.y * 0.5) * canvasScale


func ScreenToCell(local: Vector2) -> Vector2i:
	var _p := (local - Vector2(size.x * 0.5, size.y * 0.5) - panOffset) / canvasScale
	var _x := (_p.x / (TILE.x * 0.5) + _p.y / (TILE.y * 0.5)) * 0.5
	var _y := (_p.y / (TILE.y * 0.5) - _p.x / (TILE.x * 0.5)) * 0.5
	return Vector2i(roundi(_x), roundi(_y))


func FitView() -> void:
	panOffset = Vector2.ZERO
	canvasScale = 0.55
	var _bounds := PLANNER.LayoutBounds(groupDef, shapes)
	var _rect: Rect2i = _bounds["rect"]
	if _rect.size.x <= 0 or _rect.size.y <= 0:
		queue_redraw()
		return
	# 矩形四极点的等距像素偏移（相对格坐标 (0,0) 的屏幕偏移 , 不乘 canvasScale） .
	var _x0 := float(_rect.position.x) - 0.5
	var _y0 := float(_rect.position.y) - 0.5
	var _x1 := float(_rect.end.x) - 0.5
	var _y1 := float(_rect.end.y) - 0.5
	var _xs := [(_x0 - _y0) * TILE.x * 0.5, (_x1 - _y0) * TILE.x * 0.5, (_x1 - _y1) * TILE.x * 0.5, (_x0 - _y1) * TILE.x * 0.5]
	var _ys := [(_x0 + _y0) * TILE.y * 0.5, (_x1 + _y0) * TILE.y * 0.5, (_x1 + _y1) * TILE.y * 0.5, (_x0 + _y1) * TILE.y * 0.5]
	# 立绘顶高于格心 , 给上方留足立绘高度（约 260 等距像素） .
	var _minPxX: float = minf(_xs[0], minf(_xs[1], minf(_xs[2], _xs[3]))) - 140.0
	var _maxPxX: float = maxf(_xs[0], maxf(_xs[1], maxf(_xs[2], _xs[3]))) + 140.0
	var _minPxY: float = minf(_ys[0], minf(_ys[1], minf(_ys[2], _ys[3]))) - 240.0
	var _maxPxY: float = maxf(_ys[0], maxf(_ys[1], maxf(_ys[2], _ys[3]))) + 80.0
	var _spanW := maxf(_maxPxX - _minPxX, 200.0)
	var _spanH := maxf(_maxPxY - _minPxY, 200.0)
	canvasScale = clampf(minf(size.x * 0.88 / _spanW, size.y * 0.88 / _spanH), 0.12, 1.35)
	var _midX := (_minPxX + _maxPxX) * 0.5
	var _midY := (_minPxY + _maxPxY) * 0.5
	panOffset = Vector2(-_midX * canvasScale, -_midY * canvasScale)
	queue_redraw()

#endregion


#region 绘制

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG_COLOR)
	if groupDef.is_empty():
		return

	# 画组内可视网格 : 按所有部件坐标范围外扩 10 格 .
	var _gridRect := VisibleGridRect()
	for _gy in range(_gridRect.position.y, _gridRect.end.y + 1):
		for _gx in range(_gridRect.position.x, _gridRect.end.x + 1):
			DrawDiamond(Vector2i(_gx, _gy), GRID_LINE, 1.0)

	# 画所有部件的占地红/蓝格（先铺格再画立绘 , 保证立绘在上层） .
	var _els := Elements()
	var _conflictCells := ComputeConflictCells()
	for _i in range(_els.size()):
		if not (_els[_i] is Dictionary):
			continue
		var _part: Dictionary = partCache.get(_i, {})
		if _part.is_empty():
			continue
		var _base := Vector2i(int((_els[_i] as Dictionary).get("x", 0)), int((_els[_i] as Dictionary).get("y", 0)))
		if _i == draggingIndex:
			_base = dragStartCell + ScreenDeltaToCell(dragPreviewDelta())
		# 蓝色通道格（非红格） .
		for _off in (_part["walk"] as Array):
			var _c: Vector2i = _base + (_off as Vector2i)
			if not (_part["blocked"] as Array).has(_off):
				DrawDiamondFill(_c, WALK_FILL)
				DrawDiamond(_c, WALK_LINE, 1.2)
		for _bOff in (_part["blocked"] as Array):
			var _bc: Vector2i = _base + (_bOff as Vector2i)
			var _overlap := _conflictCells.has(_bc)
			DrawDiamondFill(_bc, Color(0.95, 0.1, 0.1, 0.55) if _overlap else BLOCK_FILL)
			DrawDiamond(_bc, Color(1, 0.15, 0.15, 1.0) if _overlap else BLOCK_LINE, 1.5)
		DrawDiamond(_base, Color(1, 0.85, 0.3, 0.9), 1.6)

	# 画外接矩形边界框（按所有部件当前格位置算 , 拖动时实时跟手） .
	var _liveRect := ComputeLiveBoundsRect()
	if _liveRect.size.x > 0 and _liveRect.size.y > 0:
		DrawBoundsFill(_liveRect, Color(0.26, 0.32, 0.24, 0.32))
		DrawBoundsOutline(_liveRect, Color(0.0, 0.0, 0.0, 0.7), 5.0)
		DrawBoundsOutline(_liveRect, BOUND_LINE, 2.5)

	# 按等距深度（x + y）排序后绘制立绘 , 前排在上面 .
	var _drawOrder: Array = []
	for _j in range(_els.size()):
		if _els[_j] is Dictionary:
			_drawOrder.append(_j)
	_drawOrder.sort_custom(func(a: int, b: int) -> bool:
		var _ea: Dictionary = _els[a]
		var _eb: Dictionary = _els[b]
		var _ca := Vector2i(int(_ea.get("x", 0)), int(_ea.get("y", 0)))
		var _cb := Vector2i(int(_eb.get("x", 0)), int(_eb.get("y", 0)))
		if _iInDrag(a):
			_ca = dragStartCell + ScreenDeltaToCell(dragPreviewDelta())
		if _iInDrag(b):
			_cb = dragStartCell + ScreenDeltaToCell(dragPreviewDelta())
		return (_ca.x + _ca.y) < (_cb.x + _cb.y))

	var _font := get_theme_default_font()
	var _fontSize := maxi(10, int(round(13.0 * minf(canvasScale + 0.4, 1.3))))
	for _idxRaw in _drawOrder:
		var _idx := int(_idxRaw)
		var _el: Dictionary = _els[_idx]
		var _p: Dictionary = partCache.get(_idx, {})
		if _p.is_empty():
			continue
		var _cell := Vector2i(int(_el.get("x", 0)), int(_el.get("y", 0)))
		if _iInDrag(_idx):
			_cell = dragStartCell + ScreenDeltaToCell(dragPreviewDelta())
		DrawPartArt(_cell, _p, _idx == selectedIndex or _iInDrag(_idx))
		# 底部名称标签（仅缩放适中时画 , 避免小字糊成一团） .
		if canvasScale >= 0.3 and _font != null:
			var _center := CellToScreen(Vector2(_cell))
			draw_string(_font, _center + Vector2(-42, 18), str(_p["name"]).substr(0, 8),
				HORIZONTAL_ALIGNMENT_CENTER, 84, _fontSize, Color(0.95, 0.95, 0.9, 0.92))

	# 画待放置预览 ghost 或悬停格 .
	if not pendingTemplate.is_empty() and hoverCell.x < 10000:
		DrawGhost(hoverCell, pendingTemplate)
	elif hoverCell.x < 10000 and draggingIndex < 0:
		DrawDiamond(hoverCell, Color(1, 1, 1, 0.45), 1.5)


var dragPreviewStart := Vector2.ZERO
var dragPreviewNow := Vector2.ZERO


func _iInDrag(index: int) -> bool:
	return draggingIndex == index and dragMoved


func dragPreviewDelta() -> Vector2:
	return dragPreviewNow - dragPreviewStart


func ScreenDeltaToCell(deltaPx: Vector2) -> Vector2i:
	if absf(canvasScale) < 0.001:
		return Vector2i.ZERO
	var _d := deltaPx / canvasScale
	return Vector2i(
		roundi((_d.x / (TILE.x * 0.5) + _d.y / (TILE.y * 0.5)) * 0.5),
		roundi((_d.y / (TILE.y * 0.5) - _d.x / (TILE.x * 0.5)) * 0.5))


func ComputeLiveBoundsRect() -> Rect2i:
	# 按当前 elements 里的 x/y 算（拖动过程中拖动件随预览位置算 , 让用户实时看到组边界怎么长） .
	var _minX := 0
	var _minY := 0
	var _maxX := -1
	var _maxY := -1
	var _any := false
	var _els := Elements()
	for _i in range(_els.size()):
		if not (_els[_i] is Dictionary):
			continue
		var _p: Dictionary = partCache.get(_i, {})
		if _p.is_empty():
			continue
		var _base := Vector2i(int((_els[_i] as Dictionary).get("x", 0)), int((_els[_i] as Dictionary).get("y", 0)))
		if _iInDrag(_i):
			_base = dragStartCell + ScreenDeltaToCell(dragPreviewDelta())
		var _pts: Array = [_base]
		for _off in (_p["foot"] as Array):
			_pts.append(_base + (_off as Vector2i))
		for _cRaw in _pts:
			var _c: Vector2i = _cRaw
			if not _any:
				_minX = _c.x
				_minY = _c.y
				_maxX = _c.x
				_maxY = _c.y
				_any = true
			else:
				_minX = mini(_minX, _c.x)
				_minY = mini(_minY, _c.y)
				_maxX = maxi(_maxX, _c.x)
				_maxY = maxi(_maxY, _c.y)
	if not _any:
		return Rect2i()
	return Rect2i(Vector2i(_minX, _minY), Vector2i(_maxX - _minX + 1, _maxY - _minY + 1))


func ComputeConflictCells() -> Dictionary:
	var _seen: Dictionary = {}
	var _conflict: Dictionary = {}
	var _els := Elements()
	for _i in range(_els.size()):
		if not (_els[_i] is Dictionary):
			continue
		var _p: Dictionary = partCache.get(_i, {})
		if _p.is_empty():
			continue
		var _base := Vector2i(int((_els[_i] as Dictionary).get("x", 0)), int((_els[_i] as Dictionary).get("y", 0)))
		if _iInDrag(_i):
			_base = dragStartCell + ScreenDeltaToCell(dragPreviewDelta())
		var _own: Dictionary = {_base: true}
		for _off in (_p["foot"] as Array):
			_own[_base + (_off as Vector2i)] = true
		for _cRaw in _own.keys():
			var _c: Vector2i = _cRaw
			if _seen.has(_c):
				_conflict[_c] = true
			_seen[_c] = true
	return _conflict


func VisibleGridRect() -> Rect2i:
	var _lr := ComputeLiveBoundsRect()
	if _lr.size.x <= 0 or _lr.size.y <= 0:
		return Rect2i(Vector2i(-10, -10), Vector2i(20, 20))
	var _pad := 8
	return _lr.grow(_pad)


func DrawDiamondFill(cell: Vector2i, color: Color) -> void:
	draw_colored_polygon(DiamondPoints(cell), color)


func DrawDiamond(cell: Vector2i, color: Color, lineWidth: float) -> void:
	var _pts := DiamondPoints(cell)
	_pts.append(_pts[0])
	draw_polyline(_pts, color, lineWidth, true)


func DiamondPoints(cell: Vector2i) -> PackedVector2Array:
	var _c := CellToScreen(Vector2(cell))
	var _hw := TILE.x * 0.5 * canvasScale
	var _hh := TILE.y * 0.5 * canvasScale
	return PackedVector2Array([
		_c + Vector2(0, -_hh), _c + Vector2(_hw, 0), _c + Vector2(0, _hh), _c + Vector2(-_hw, 0)])


func OuterQuad(rect: Rect2i) -> PackedVector2Array:
	var _q0 := IsoOuter(Vector2(rect.position.x - 0.5, rect.position.y - 0.5))
	var _q1 := IsoOuter(Vector2(rect.end.x - 0.5, rect.position.y - 0.5))
	var _q2 := IsoOuter(Vector2(rect.end.x - 0.5, rect.end.y - 0.5))
	var _q3 := IsoOuter(Vector2(rect.position.x - 0.5, rect.end.y - 0.5))
	return PackedVector2Array([_q0, _q1, _q2, _q3])


func DrawBoundsFill(rect: Rect2i, color: Color) -> void:
	draw_colored_polygon(OuterQuad(rect), color)


func DrawBoundsOutline(rect: Rect2i, color: Color, lineWidth: float) -> void:
	var _pts := OuterQuad(rect)
	_pts.append(_pts[0])
	draw_polyline(_pts, color, lineWidth, true)


func IsoOuter(gridEdge: Vector2) -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.5) + panOffset + Vector2(
		(gridEdge.x - gridEdge.y) * TILE.x * 0.5,
		(gridEdge.x + gridEdge.y) * TILE.y * 0.5) * canvasScale


func DrawPartArt(cell: Vector2i, part: Dictionary, highlight: bool) -> void:
	var _tex := LoadTex(str(part["art"]))
	var _artSize: Vector2 = FindArtSizeOf(part)
	var _center := CellToScreen(Vector2(cell))
	if _tex != null:
		# 底边中心压锚点格 , 并按透明底边下移一点（与 InteractShapeCanvas 同规则） .
		var _drawn := Vector2(_artSize.x, _artSize.y) * canvasScale
		# 贴图按框比例缩放（fitTexture 规则） .
		var _fit := minf((_artSize.x * canvasScale) / maxf(_tex.get_width(), 1.0), (_artSize.y * canvasScale) / maxf(_tex.get_height(), 1.0))
		_drawn = Vector2(_tex.get_width(), _tex.get_height()) * _fit
		var _boxW := _artSize.x * canvasScale
		var _boxH := _artSize.y * canvasScale
		var _pos := _center + Vector2((_boxW - _drawn.x) * 0.5, -_boxH + (_boxH - _drawn.y) * 0.5)
		draw_texture_rect(_tex, Rect2(_pos, _drawn), false)
		if highlight:
			draw_rect(Rect2(_pos - Vector2(3, 3), _drawn + Vector2(6, 6)), Color(1.0, 0.85, 0.3, 0.95), false, 2.0)
	else:
		# 无立绘时画一个小色块 + 描边兜底 .
		var _box := Rect2(_center - Vector2(14, 22) * canvasScale * 2.0, Vector2(28, 22) * canvasScale * 2.0)
		draw_rect(_box, Color(0.4, 0.7, 0.5, 0.85))
		draw_rect(_box, Color(1, 0.9, 0.4, 1.0) if highlight else Color(0.9, 0.9, 0.9, 0.8), false, 2.0)


func FindArtSizeOf(part: Dictionary) -> Vector2:
	for _k in artSizeCache.keys():
		if partCache.get(_k, null) == part or (partCache.has(_k) and is_same(partCache[_k], part)):
			return artSizeCache[_k]
	return Vector2(120, 150)


func DrawGhost(cell: Vector2i, template: Dictionary) -> void:
	var _p := PLANNER.DescribePart(template, shapes)
	for _off in (_p["walk"] as Array):
		DrawDiamondFill(cell + (_off as Vector2i), WALK_FILL)
	for _bOff in (_p["blocked"] as Array):
		DrawDiamondFill(cell + (_bOff as Vector2i), BLOCK_FILL)
	DrawPartArt(cell, _p, true)
	DrawDiamond(cell, Color(1, 1, 1, 0.9), 2.0)

#endregion


#region 鼠标与键盘交互

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var _btn := event as InputEventMouseButton
		if _btn.button_index == MOUSE_BUTTON_WHEEL_UP and _btn.pressed:
			ZoomAt(_btn.position, 1.12)
			accept_event()
			return
		if _btn.button_index == MOUSE_BUTTON_WHEEL_DOWN and _btn.pressed:
			ZoomAt(_btn.position, 1.0 / 1.12)
			accept_event()
			return
		if _btn.button_index == MOUSE_BUTTON_MIDDLE:
			panning = _btn.pressed
			panStartMouse = _btn.position
			panOrigin = panOffset
			accept_event()
			return
		if _btn.button_index == MOUSE_BUTTON_RIGHT and _btn.pressed:
			if not pendingTemplate.is_empty():
				ClearPending()
				StatusHint.emit("已取消待放置素材")
			else:
				var _hitR := HitTestPart(_btn.position)
				if _hitR >= 0:
					DeletePart(_hitR)
			accept_event()
			return
		if _btn.button_index == MOUSE_BUTTON_LEFT:
			if _btn.pressed:
				# 有待放素材 : 点击画布直接放置到该格（连点可连续放多个同类） .
				if not pendingTemplate.is_empty():
					PlaceTemplateAt(hoverCell)
					accept_event()
					return
				var _hit := HitTestPart(_btn.position)
				if _hit >= 0:
					SelectPart(_hit)
					draggingIndex = _hit
					dragStartMouse = _btn.position
					dragPreviewStart = _btn.position
					dragPreviewNow = _btn.position
					dragStartCell = Vector2i(int((Elements()[_hit] as Dictionary).get("x", 0)), int((Elements()[_hit] as Dictionary).get("y", 0)))
					dragMoved = false
					accept_event()
					return
				SelectPart(-1)
			else:
				if draggingIndex >= 0:
					FinishDrag()
					accept_event()
					return
	elif event is InputEventMouseMotion:
		var _motion := event as InputEventMouseMotion
		hoverCell = ScreenToCell(_motion.position)
		if panning:
			panOffset = panOrigin + (_motion.position - panStartMouse)
			queue_redraw()
		elif draggingIndex >= 0:
			dragPreviewNow = _motion.position
			if dragPreviewNow.distance_to(dragPreviewStart) > 6.0:
				dragMoved = true
			queue_redraw()
		else:
			queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var _keycode := (event as InputEventKey).keycode
		if _keycode == KEY_DELETE or _keycode == KEY_BACKSPACE:
			if selectedIndex >= 0 and draggingIndex < 0:
				DeletePart(selectedIndex)
				get_viewport().set_input_as_handled()
		elif _keycode == KEY_ESCAPE:
			if not pendingTemplate.is_empty():
				ClearPending()
				get_viewport().set_input_as_handled()


func ZoomAt(at: Vector2, factor: float) -> void:
	var _oldScale := canvasScale
	canvasScale = clampf(canvasScale * factor, 0.12, 2.5)
	# 以鼠标位置为缩放中心：保持鼠标指向的画布点不漂移 .
	var _center := Vector2(size.x * 0.5, size.y * 0.5)
	panOffset = at - _center - (at - _center - panOffset) * (canvasScale / _oldScale)
	queue_redraw()


func HitTestPart(pos: Vector2) -> int:
	# 优先按脚面锚点格距离找（一格内） , 同时支持点立绘矩形命中 .
	var _cell := ScreenToCell(pos)
	var _els := Elements()
	# 后画的优先（深度大的在前） .
	for _i in range(_els.size() - 1, -1, -1):
		if not (_els[_i] is Dictionary):
			continue
		var _base := Vector2i(int((_els[_i] as Dictionary).get("x", 0)), int((_els[_i] as Dictionary).get("y", 0)))
		if _base == _cell:
			return _i
	# 立绘区域命中（底边中心附近的像素框） .
	for _i2 in range(_els.size() - 1, -1, -1):
		if not (_els[_i2] is Dictionary):
			continue
		var _p: Dictionary = partCache.get(_i2, {})
		if _p.is_empty():
			continue
		var _base2 := Vector2i(int((_els[_i2] as Dictionary).get("x", 0)), int((_els[_i2] as Dictionary).get("y", 0)))
		var _center := CellToScreen(Vector2(_base2))
		var _size2 := FindArtSizeOf(_p) * canvasScale
		var _rect := Rect2(_center - Vector2(_size2.x * 0.5, _size2.y), _size2)
		if _rect.has_point(pos):
			return _i2
	return -1


## 从素材模板按白名单挑业务字段 , 绝不把 _label/_art 等显示辅助键写进地图配置 JSON .
static func CleanElementFromTemplate(template: Dictionary) -> Dictionary:
	var _out: Dictionary = {}
	for _k in ["kind", "variant", "worldKey", "enemy", "npc", "level", "heroSingle",
			"ai", "dialogue", "sceneId", "respawnDays", "npcX", "npcY"]:
		if template.has(_k):
			_out[_k] = template[_k]
	if not _out.has("kind"):
		_out["kind"] = "building"
	return _out


func _can_drop_data(atPosition: Vector2, data: Variant) -> bool:
	return data is Dictionary and str((data as Dictionary).get("type", "")) == "groupLayoutTemplate"


func _drop_data(atPosition: Vector2, data: Variant) -> void:
	if not _can_drop_data(atPosition, data):
		return
	var _tpl: Dictionary = (data as Dictionary).get("template", {})
	if _tpl.is_empty():
		return
	var _cell := ScreenToCell(atPosition)
	var _oldPending := pendingTemplate
	pendingTemplate = _tpl
	PlaceTemplateAt(_cell)
	pendingTemplate = _oldPending


func PlaceTemplateAt(cell: Vector2i) -> void:
	if cell.x < -500 or cell.y < -500 or cell.x > 500 or cell.y > 500:
		return
	var _els := Elements()
	if groupDef.get("elements", null) == null or not (groupDef["elements"] is Array):
		groupDef["elements"] = []
	var _newEl := CleanElementFromTemplate(pendingTemplate)
	_newEl["x"] = cell.x
	_newEl["y"] = cell.y
	(groupDef["elements"] as Array).append(_newEl)
	var _newIndex := (groupDef["elements"] as Array).size() - 1
	CachePart(_newIndex, _newEl)
	selectedIndex = _newIndex
	PartsChanged.emit()
	SelectionChanged.emit(selectedIndex)
	queue_redraw()


func DeletePart(index: int) -> void:
	if index < 0 or index >= Elements().size():
		return
	(groupDef["elements"] as Array).remove_at(index)
	if draggingIndex == index:
		draggingIndex = -1
		dragMoved = false
	selectedIndex = -1
	RebuildCaches()
	PartsChanged.emit()
	SelectionChanged.emit(-1)
	queue_redraw()


func FinishDrag() -> void:
	if draggingIndex < 0 or draggingIndex >= Elements().size():
		draggingIndex = -1
		dragMoved = false
		return
	if dragMoved:
		var _newCell := dragStartCell + ScreenDeltaToCell(dragPreviewDelta())
		var _el: Dictionary = Elements()[draggingIndex]
		_el["x"] = _newCell.x
		_el["y"] = _newCell.y
		PartsChanged.emit()
	draggingIndex = -1
	dragMoved = false
	queue_redraw()

#endregion
