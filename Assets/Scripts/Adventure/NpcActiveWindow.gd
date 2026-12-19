extends RefCounted

## NPC 空间索引与活跃集合。由世界视图装配，窗口半径由调用方注入。
const worldLogic := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

var blockRadius := 0
var centerBlock := Vector2i.ZERO
var hasCenter := false
var unitsByBlock: Dictionary = {}
var blocksById: Dictionary = {}
var activeUnits: Dictionary = {}


func setup(radius: int) -> void:
	clear()
	blockRadius = maxi(radius, 0)


func registerUnit(id: String, unit: Dictionary) -> void:
	var cell: Vector2i = unit.get("cell", Vector2i(-1, -1))
	if id.is_empty() or cell.x < 0 or cell.y < 0:
		return
	removeUnit(id)
	var block := worldLogic.BlockOfCell(cell)
	addToBlock(id, unit, block)
	if isActiveBlock(block):
		activeUnits[id] = unit


func addToBlock(id: String, unit: Dictionary, block: Vector2i) -> void:
	var bucket: Dictionary = unitsByBlock.get(block, {})
	bucket[id] = unit
	unitsByBlock[block] = bucket
	blocksById[id] = block


func removeUnit(id: String) -> void:
	if blocksById.has(id):
		var block: Vector2i = blocksById[id]
		var bucket: Dictionary = unitsByBlock.get(block, {})
		bucket.erase(id)
		if bucket.is_empty():
			unitsByBlock.erase(block)
	blocksById.erase(id)
	activeUnits.erase(id)


func moveUnit(id: String, cell: Vector2i) -> void:
	if not blocksById.has(id) or cell.x < 0 or cell.y < 0:
		return
	var oldBlock: Vector2i = blocksById[id]
	var newBlock := worldLogic.BlockOfCell(cell)
	if oldBlock == newBlock:
		return
	var bucket: Dictionary = unitsByBlock.get(oldBlock, {})
	var unit: Dictionary = bucket.get(id, {})
	removeUnit(id)
	if not unit.is_empty():
		registerUnit(id, unit)


func isActiveBlock(block: Vector2i) -> bool:
	if not hasCenter:
		return false
	var offset := block - centerBlock
	return maxi(absi(offset.x), absi(offset.y)) <= blockRadius


func refresh(centerCell: Vector2i) -> void:
	if centerCell.x < 0 or centerCell.y < 0:
		hasCenter = false
		activeUnits.clear()
		return
	var block := worldLogic.BlockOfCell(centerCell)
	if hasCenter and centerBlock == block:
		return
	centerBlock = block
	hasCenter = true
	activeUnits.clear()
	for y in range(-blockRadius, blockRadius + 1):
		for x in range(-blockRadius, blockRadius + 1):
			var bucket: Dictionary = unitsByBlock.get(block + Vector2i(x, y), {})
			for id in bucket:
				activeUnits[id] = bucket[id]


func nearbyUnits(cell: Vector2i, radius: float) -> Array:
	var result: Array = []
	if cell.x < 0 or cell.y < 0 or radius < 0.0:
		return result
	var span := int(ceilf(radius))
	var firstBlock := worldLogic.BlockOfCell(cell - Vector2i(span, span))
	var lastBlock := worldLogic.BlockOfCell(cell + Vector2i(span, span))
	for y in range(firstBlock.y, lastBlock.y + 1):
		for x in range(firstBlock.x, lastBlock.x + 1):
			var bucket: Dictionary = unitsByBlock.get(Vector2i(x, y), {})
			for id in bucket:
				if not activeUnits.has(id):
					continue
				var unit: Dictionary = bucket[id]
				var unitCell: Vector2i = unit.get("cell", Vector2i(-1, -1))
				if Vector2(unitCell - cell).length() <= radius:
					result.append(unit)
	return result


## 渲染查询包含休眠单位，使窗口外仍在画面中的 NPC 保持可见。
func unitsInRect(rect: Rect2i) -> Array:
	var result: Array = []
	if not rect.has_area():
		return result
	var firstBlock := worldLogic.BlockOfCell(rect.position)
	var lastBlock := worldLogic.BlockOfCell(rect.end - Vector2i.ONE)
	for y in range(firstBlock.y, lastBlock.y + 1):
		for x in range(firstBlock.x, lastBlock.x + 1):
			var bucket: Dictionary = unitsByBlock.get(Vector2i(x, y), {})
			for id in bucket:
				var unit: Dictionary = bucket[id]
				var cell: Vector2i = unit.get("cell", Vector2i(-1, -1))
				if rect.has_point(cell):
					result.append(unit)
	return result


func clear() -> void:
	unitsByBlock.clear()
	blocksById.clear()
	activeUnits.clear()
	hasCenter = false
