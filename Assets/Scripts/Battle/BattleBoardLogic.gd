class_name BattleBoardLogic
extends RefCounted

# 棋盘纯几何: 格与像素互转, 占地格, 层序, 菱形与整块外框顶点, 飘字落点 .
# 只吃数值, 不读节点与 Kernel .

# 飘字横向偏移 .
const FLOAT_TOKEN_DX := 70.0
# 空格飘字横向偏移 .
const FLOAT_CELL_DX := 70.0
# 空格飘字纵向偏移 .
const FLOAT_CELL_DY := 20.0


# 棋盘外接框居中后的格子原点偏移 .
static func BoardOrigin(viewport: Vector2, cols: int, rows: int, tw: float, th: float) -> Vector2:
	# 棋盘最左格中心的横向偏移 .
	var _minX := -float(rows - 1) * tw * 0.5
	# 棋盘最右格中心的横向偏移 .
	var _maxX := float(cols - 1) * tw * 0.5
	# 棋盘最下格中心的纵向偏移 .
	var _maxY := float(cols - 1 + rows - 1) * th * 0.5
	# 外接框中心相对棋盘原点的偏移 .
	var _bboxCenter := Vector2((_minX + _maxX) * 0.5, _maxY * 0.5)
	return viewport * 0.5 - _bboxCenter


# 单格中心的屏幕坐标 .
static func CellCenter(cell: Vector2i, viewOrigin: Vector2, tw: float, th: float) -> Vector2:
	return viewOrigin + Vector2((cell.x - cell.y) * tw * 0.5, (cell.x + cell.y) * th * 0.5)


# 多格单位整块占地中心 .
static func BlockCenter(anchor: Vector2i, size: Vector2i, viewOrigin: Vector2, tw: float, th: float) -> Vector2:
	# 占地块中心列的浮点坐标 .
	var _cx := float(anchor.x) + float(size.x - 1) * 0.5
	# 占地块中心行的浮点坐标 .
	var _cy := float(anchor.y) + float(size.y - 1) * 0.5
	return viewOrigin + Vector2((_cx - _cy) * tw * 0.5, (_cx + _cy) * th * 0.5)


# 棋子左上角相对占地中心的偏移 .
static func TokenOffset(tokenSize: Vector2) -> Vector2:
	return Vector2(tokenSize.x * 0.5, tokenSize.y - 26.0)


# 棋子节点位置 .
static func TokenPosition(anchor: Vector2i, size: Vector2i, viewOrigin: Vector2, tw: float, th: float, tokenSize: Vector2) -> Vector2:
	return BlockCenter(anchor, size, viewOrigin, tw, th) - TokenOffset(tokenSize)


# 屏幕坐标反查格子, 落在所有菱形外返回 -1 .
static func CellAt(local: Vector2, viewOrigin: Vector2, cols: int, rows: int, tw: float, th: float) -> Vector2i:
	# 逐列试探 .
	for _x in range(cols):
		# 逐行试探 .
		for _y in range(rows):
			# 该格中心屏幕坐标 .
			var _center := CellCenter(Vector2i(_x, _y), viewOrigin, tw, th)
			# 横向距离按半格宽折算 .
			var _dx := absf(local.x - _center.x) / (tw * 0.5)
			# 纵向距离按半格高折算 .
			var _dy := absf(local.y - _center.y) / (th * 0.5)
			if _dx + _dy <= 1.0:
				return Vector2i(_x, _y)
	return Vector2i(-1, -1)


# 单位占地格数, 缺字段按 1 乘 1 .
static func UnitSize(unit: Dictionary) -> Vector2i:
	# 原始 size 字段, 不一定是 Vector2i .
	var _raw: Variant = unit.get("size", Vector2i(1, 1))
	if _raw is Vector2i:
		# 取出整型尺寸对 .
		var _pair: Vector2i = _raw
		return Vector2i(maxi(1, _pair.x), maxi(1, _pair.y))
	return Vector2i(1, 1)


# 锚点展开成占地所有格子 .
static func FootprintCells(anchor: Vector2i, size: Vector2i) -> Array:
	# 收集全部占地格 .
	var _cells: Array = []
	# 遍历占地列 .
	for _dx in range(maxi(1, size.x)):
		# 遍历占地行 .
		for _dy in range(maxi(1, size.y)):
			_cells.append(anchor + Vector2i(_dx, _dy))
	return _cells


# 等距遮挡层序 .
static func ZFor(anchor: Vector2i, size: Vector2i) -> int:
	# 占地最前沿的列号 .
	var _frontX := anchor.x + size.x - 1
	# 占地最前沿的行号 .
	var _frontY := anchor.y + size.y - 1
	# 前沿深度, 越大越靠前 .
	var _depth := _frontX + _frontY
	# 占地中心列, 浮点 .
	var _centerX := float(anchor.x) + float(size.x - 1) * 0.5
	# 占地中心行, 浮点 .
	var _centerY := float(anchor.y) + float(size.y - 1) * 0.5
	# 同深度时按对角线微调先后 .
	var _tie := 99 - clampi(int(round(_centerX - _centerY)) + 49, 0, 99)
	return _depth * 100 + _tie + 10


# 棋盘底色, 明暗加每格微调 .
static func TileColor(cell: Vector2i, colorA: Color, colorB: Color) -> Color:
	# 按行列奇偶取深浅底色 .
	var _color := colorA if (cell.x + cell.y) % 2 == 0 else colorB
	return _color.lightened(0.03 * float((cell.x * 5 + cell.y * 3) % 3))


# 菱形四顶点 .
static func DiamondPoints(center: Vector2, tw: float, th: float, inset: float = 1.0) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2(0, -th * 0.5) * inset,
		center + Vector2(tw * 0.5, 0) * inset,
		center + Vector2(0, th * 0.5) * inset,
		center + Vector2(-tw * 0.5, 0) * inset,
	])


# 整块外轮廓闭合折线 .
static func OutlinePoints(cells: Dictionary, viewOrigin: Vector2, tw: float, th: float) -> PackedVector2Array:
	if cells.is_empty():
		return PackedVector2Array()
	# 记录最小行列 .
	var _minCell := Vector2i(9999, 9999)
	# 记录最大行列 .
	var _maxCell := Vector2i(-9999, -9999)
	# 逐格扩展范围 .
	for _rawCell in cells.keys():
		# 字典键即格子坐标 .
		var _cell: Vector2i = _rawCell
		_minCell.x = mini(_minCell.x, _cell.x)
		_minCell.y = mini(_minCell.y, _cell.y)
		_maxCell.x = maxi(_maxCell.x, _cell.x)
		_maxCell.y = maxi(_maxCell.y, _cell.y)
	if _minCell.x > _maxCell.x:
		return PackedVector2Array()
	# 北顶点 .
	var _north := CellCenter(Vector2i(_minCell.x, _minCell.y), viewOrigin, tw, th) + Vector2(0, -th * 0.5)
	# 东顶点 .
	var _east := CellCenter(Vector2i(_maxCell.x, _minCell.y), viewOrigin, tw, th) + Vector2(tw * 0.5, 0)
	# 南顶点 .
	var _south := CellCenter(Vector2i(_maxCell.x, _maxCell.y), viewOrigin, tw, th) + Vector2(0, th * 0.5)
	# 西顶点 .
	var _west := CellCenter(Vector2i(_minCell.x, _maxCell.y), viewOrigin, tw, th) + Vector2(-tw * 0.5, 0)
	return PackedVector2Array([_north, _east, _south, _west, _north])


# 某格被哪个单位占地覆盖 .
static func UnitUidAt(cell: Vector2i, footprints: Dictionary) -> String:
	if cell.x < 0:
		return ""
	# 逐个单位检查占地范围 .
	for _rawUid in footprints.keys():
		# 该单位占地信息 .
		var _foot: Dictionary = footprints[_rawUid]
		# 占地锚点, 缺省为无效格 .
		var _anchor: Vector2i = _foot.get("anchor", Vector2i(-1, -1))
		# 占地尺寸, 缺省 1 乘 1 .
		var _size: Vector2i = _foot.get("size", Vector2i(1, 1))
		if cell.x >= _anchor.x and cell.x < _anchor.x + _size.x \
				and cell.y >= _anchor.y and cell.y < _anchor.y + _size.y:
			return str(_rawUid)
	return ""


# 用高亮格子反查所属单位 .
static func UidForCells(cells: Array, footprints: Dictionary) -> String:
	if cells.is_empty():
		return ""
	# 逐个单位比对占地格 .
	for _rawUid in footprints.keys():
		# 该单位占地信息 .
		var _foot: Dictionary = footprints[_rawUid]
		# 占地锚点 .
		var _anchor: Vector2i = _foot.get("anchor", Vector2i(-1, -1))
		# 占地尺寸 .
		var _size: Vector2i = _foot.get("size", Vector2i(1, 1))
		# 已确认落在高亮里的格数 .
		var _count := 0
		# 只要有一格不在就判失败 .
		var _ok := true
		# 遍历占地列 .
		for _dx in range(maxi(1, _size.x)):
			# 遍历占地行 .
			for _dy in range(maxi(1, _size.y)):
				if not cells.has(_anchor + Vector2i(_dx, _dy)):
					_ok = false
					break
				_count += 1
			if not _ok:
				break
		# 占地全部被命中且数量一致才算归属 .
		if _ok and _count == cells.size():
			return str(_rawUid)
	return ""


# 某格落在哪个技能目标占地里 .
static func TargetUidAt(cell: Vector2i, targetFootprints: Array) -> String:
	if cell.x < 0:
		return ""
	# 逐个目标占地比对 .
	for _entry in targetFootprints:
		# 目标占地条目 .
		var _foot: Dictionary = _entry
		# 目标锚点 .
		var _anchor: Vector2i = _foot.get("anchor", Vector2i(-1, -1))
		# 目标尺寸 .
		var _size: Vector2i = _foot.get("size", Vector2i(1, 1))
		if _anchor.x < 0:
			continue
		if cell.x >= _anchor.x and cell.x < _anchor.x + _size.x \
				and cell.y >= _anchor.y and cell.y < _anchor.y + _size.y:
			return str(_foot.get("uid", ""))
	return ""


# 飘字相对棋子左上角偏移 .
static func FloatOffset(tokenSize: Vector2) -> Vector2:
	return Vector2(tokenSize.x * 0.5 - FLOAT_TOKEN_DX, 6.0)


# 落空飘字相对格子中心偏移 .
static func FloatCellOffset() -> Vector2:
	return Vector2(-FLOAT_CELL_DX, -FLOAT_CELL_DY)


# 突进方向, 两格中心连线归一化 .
static func Direction(fromCenter: Vector2, toCenter: Vector2) -> Vector2:
	return (toCenter - fromCenter).normalized()
