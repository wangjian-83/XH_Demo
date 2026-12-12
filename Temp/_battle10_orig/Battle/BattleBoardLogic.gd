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
	var _minX := -float(rows - 1) * tw * 0.5
	var _maxX := float(cols - 1) * tw * 0.5
	var _maxY := float(cols - 1 + rows - 1) * th * 0.5
	var _bboxCenter := Vector2((_minX + _maxX) * 0.5, _maxY * 0.5)
	return viewport * 0.5 - _bboxCenter


# 单格中心的屏幕坐标 .
static func CellCenter(cell: Vector2i, viewOrigin: Vector2, tw: float, th: float) -> Vector2:
	return viewOrigin + Vector2((cell.x - cell.y) * tw * 0.5, (cell.x + cell.y) * th * 0.5)


# 多格单位整块占地中心 .
static func BlockCenter(anchor: Vector2i, size: Vector2i, viewOrigin: Vector2, tw: float, th: float) -> Vector2:
	var _cx := float(anchor.x) + float(size.x - 1) * 0.5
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
	for _x in range(cols):
		for _y in range(rows):
			var _center := CellCenter(Vector2i(_x, _y), viewOrigin, tw, th)
			var _dx := absf(local.x - _center.x) / (tw * 0.5)
			var _dy := absf(local.y - _center.y) / (th * 0.5)
			if _dx + _dy <= 1.0:
				return Vector2i(_x, _y)
	return Vector2i(-1, -1)


# 单位占地格数, 缺字段按 1 乘 1 .
static func UnitSize(unit: Dictionary) -> Vector2i:
	var _raw: Variant = unit.get("size", Vector2i(1, 1))
	if _raw is Vector2i:
		var _pair: Vector2i = _raw
		return Vector2i(maxi(1, _pair.x), maxi(1, _pair.y))
	return Vector2i(1, 1)


# 锚点展开成占地所有格子 .
static func FootprintCells(anchor: Vector2i, size: Vector2i) -> Array:
	var _cells: Array = []
	for _dx in range(maxi(1, size.x)):
		for _dy in range(maxi(1, size.y)):
			_cells.append(anchor + Vector2i(_dx, _dy))
	return _cells


# 等距遮挡层序 .
static func ZFor(anchor: Vector2i, size: Vector2i) -> int:
	var _frontX := anchor.x + size.x - 1
	var _frontY := anchor.y + size.y - 1
	var _depth := _frontX + _frontY
	var _centerX := float(anchor.x) + float(size.x - 1) * 0.5
	var _centerY := float(anchor.y) + float(size.y - 1) * 0.5
	var _tie := 99 - clampi(int(round(_centerX - _centerY)) + 49, 0, 99)
	return _depth * 100 + _tie + 10


# 棋盘底色, 明暗加每格微调 .
static func TileColor(cell: Vector2i, colorA: Color, colorB: Color) -> Color:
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
	var _minCell := Vector2i(9999, 9999)
	var _maxCell := Vector2i(-9999, -9999)
	for _rawCell in cells.keys():
		var _cell: Vector2i = _rawCell
		_minCell.x = mini(_minCell.x, _cell.x)
		_minCell.y = mini(_minCell.y, _cell.y)
		_maxCell.x = maxi(_maxCell.x, _cell.x)
		_maxCell.y = maxi(_maxCell.y, _cell.y)
	if _minCell.x > _maxCell.x:
		return PackedVector2Array()
	var _north := CellCenter(Vector2i(_minCell.x, _minCell.y), viewOrigin, tw, th) + Vector2(0, -th * 0.5)
	var _east := CellCenter(Vector2i(_maxCell.x, _minCell.y), viewOrigin, tw, th) + Vector2(tw * 0.5, 0)
	var _south := CellCenter(Vector2i(_maxCell.x, _maxCell.y), viewOrigin, tw, th) + Vector2(0, th * 0.5)
	var _west := CellCenter(Vector2i(_minCell.x, _maxCell.y), viewOrigin, tw, th) + Vector2(-tw * 0.5, 0)
	return PackedVector2Array([_north, _east, _south, _west, _north])


# 某格被哪个单位占地覆盖 .
static func UnitUidAt(cell: Vector2i, footprints: Dictionary) -> String:
	if cell.x < 0:
		return ""
	for _rawUid in footprints.keys():
		var _foot: Dictionary = footprints[_rawUid]
		var _anchor: Vector2i = _foot.get("anchor", Vector2i(-1, -1))
		var _size: Vector2i = _foot.get("size", Vector2i(1, 1))
		if cell.x >= _anchor.x and cell.x < _anchor.x + _size.x \
				and cell.y >= _anchor.y and cell.y < _anchor.y + _size.y:
			return str(_rawUid)
	return ""


# 用高亮格子反查所属单位 .
static func UidForCells(cells: Array, footprints: Dictionary) -> String:
	if cells.is_empty():
		return ""
	for _rawUid in footprints.keys():
		var _foot: Dictionary = footprints[_rawUid]
		var _anchor: Vector2i = _foot.get("anchor", Vector2i(-1, -1))
		var _size: Vector2i = _foot.get("size", Vector2i(1, 1))
		var _count := 0
		var _ok := true
		for _dx in range(maxi(1, _size.x)):
			for _dy in range(maxi(1, _size.y)):
				if not cells.has(_anchor + Vector2i(_dx, _dy)):
					_ok = false
					break
				_count += 1
			if not _ok:
				break
		if _ok and _count == cells.size():
			return str(_rawUid)
	return ""


# 某格落在哪个技能目标占地里 .
static func TargetUidAt(cell: Vector2i, targetFootprints: Array) -> String:
	if cell.x < 0:
		return ""
	for _entry in targetFootprints:
		var _foot: Dictionary = _entry
		var _anchor: Vector2i = _foot.get("anchor", Vector2i(-1, -1))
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
