extends Node

## 整块占地预约探针：生成几张图，核对编辑器画出的障碍/通道没有被别的物件压住。
## 运行：godot --headless --path <项目> res://tests/PassageReserveProbe.tscn

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")

## 生成参数取运行时常驻口径，只把尺寸压到 256² 让探针几秒能跑完。
const OPTIONS := {
	"width": 256, "height": 256, "players": 1,
	"water": 0.27, "rock": 0.08, "forest": 0.21, "sea": 0.05,
	"zoneLandCells": 10000,
}
const SEEDS := [11, 22, 33]

var passCount := 0
var fail := 0
var shapes: Dictionary = {}


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	shapes = SHAPES.LoadShapes()
	for _seedValue in SEEDS:
		var _options := OPTIONS.duplicate()
		_options["seed"] = int(_seedValue)
		var _map: Dictionary = GEN.Generate(_options)
		CheckMap(_map, int(_seedValue))
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(1 if fail > 0 else 0)


func CheckMap(map: Dictionary, seedValue: int) -> void:
	var _width := int(map.get("width", 0))
	var _height := int(map.get("height", 0))
	var _tiles: Array = map.get("tiles", [])
	var _objects: Array = map.get("objects", [])
	var _mines: Array = []
	for _raw in _objects:
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "mine":
			_mines.append(_raw)
	Check(not _mines.is_empty(), "seed %d 有矿洞（%d）" % [seedValue, _mines.size()])
	var _onRock := 0
	for _rawMine in _mines:
		var _mineCell := Vector2i(int((_rawMine as Dictionary).get("x", -1)), int((_rawMine as Dictionary).get("y", -1)))
		if _mineCell.x >= 0 and _mineCell.y >= 0 and _mineCell.x < _width and _mineCell.y < _height \
				and int((_tiles[_mineCell.y] as Array)[_mineCell.x]) == MODEL_DEFINE.ROCK:
			_onRock += 1
	print("  INFO seed %d 矿洞落在山体格 %d/%d" % [seedValue, _onRock, _mines.size()])

	for _raw in _mines:
		var _mine: Dictionary = _raw
		var _mineId := str(_mine.get("id", ""))
		var _anchor := Vector2i(int(_mine.get("x", -1)), int(_mine.get("y", -1)))
		var _unionCells := OwnCells(_mine)
		var _passageCells := Cells(_anchor, PassageOffsets("mine"))
		var _blockedCells := Cells(_anchor, BlockedOffsets("mine"))
		var _waterHits := 0
		for _rawCell in _unionCells:
			var _cell: Vector2i = _rawCell
			if _cell.x < 0 or _cell.y < 0 or _cell.x >= _width or _cell.y >= _height:
				_waterHits += 1
			elif int((_tiles[_cell.y] as Array)[_cell.x]) == MODEL_DEFINE.WATER:
				_waterHits += 1
		Check(_waterHits == 0, "seed %d 矿洞 %s 整块占地在界内且不落水（错 %d）" % [seedValue, str(_anchor), _waterHits])

		# 蓝格（可走圈）里不许有别的封路物件；花草/资源/宝箱这类不挡路的允许。
		var _covered := 0
		for _rawOther in _objects:
			if not (_rawOther is Dictionary):
				continue
			var _other: Dictionary = _rawOther
			if str(_other.get("id", "")) == _mineId:
				continue
			if str(_other.get("type", "")) == "mountain":
				continue
			if not Blocks(_other):
				continue
			if Intersects(OwnCells(_other), _passageCells):
				_covered += 1
		Check(_covered == 0, "seed %d 矿洞 %s 可走圈没有封路物件（错 %d）" % [seedValue, str(_anchor), _covered])

		# 红格（物件本体）里什么别的物件都不许有；山/怪按旧规则保留。
		var _bodyHits := 0
		for _rawOther in _objects:
			if not (_rawOther is Dictionary):
				continue
			var _other: Dictionary = _rawOther
			if str(_other.get("id", "")) == _mineId:
				continue
			var _otherType := str(_other.get("type", ""))
			if _otherType == "mountain" or _otherType == "monster":
				continue
			if Intersects(OwnCells(_other), _blockedCells):
				_bodyHits += 1
		Check(_bodyHits == 0, "seed %d 矿洞 %s 红格里没有别的物件（错 %d）" % [seedValue, str(_anchor), _bodyHits])

	# 全局：非结构类物件不许压进任何建筑/矿洞/城镇的蓝格；任何非结构类物品不许压进红格。
	var _walkIntruders := 0
	var _bodyIntruders := 0
	for _rawOwner in _objects:
		if not (_rawOwner is Dictionary):
			continue
		var _ownerObj: Dictionary = _rawOwner
		var _ownerShape := SHAPES.ShapeOf(shapes, SHAPES.KeyOf(_ownerObj))
		if not SHAPES.HasPassage(_ownerShape):
			continue
		var _ownerId := str(_ownerObj.get("id", ""))
		var _ownerAnchor := Vector2i(int(_ownerObj.get("x", -1)), int(_ownerObj.get("y", -1)))
		var _walkCells := Cells(_ownerAnchor, SHAPES.PassageOf(_ownerShape))
		var _bodyCells := Cells(_ownerAnchor, SHAPES.BlockedOf(_ownerShape))
		for _rawOther in _objects:
			if not (_rawOther is Dictionary):
				continue
			var _other: Dictionary = _rawOther
			if str(_other.get("id", "")) == _ownerId:
				continue
			var _otherType := str(_other.get("type", ""))
			if _otherType == "mountain" or _otherType == "monster":
				continue
			var _otherShape := SHAPES.ShapeOf(shapes, SHAPES.KeyOf(_other))
			# 自己也有可走圈的是城镇内部的结构摆件，布局由 _cluster_ok 管，这里不判。
			if SHAPES.HasPassage(_otherShape):
				continue
			var _otherCells := OwnCells(_other)
			if Blocks(_other) and Intersects(_otherCells, _walkCells):
				_walkIntruders += 1
			if Intersects(_otherCells, _bodyCells):
				_bodyIntruders += 1
	Check(_walkIntruders == 0, "seed %d 非结构封路物件没有压进任何可走圈（错 %d）" % [seedValue, _walkIntruders])
	Check(_bodyIntruders == 0, "seed %d 非结构物件没有压进任何红格（错 %d）" % [seedValue, _bodyIntruders])


func OwnCells(obj: Dictionary) -> Array:
	var _shape := SHAPES.ShapeOf(shapes, SHAPES.KeyOf(obj))
	var _anchor := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	var _offsets: Array = SHAPES.FootprintOf(_shape)
	if _offsets.is_empty():
		return [_anchor]
	return Cells(_anchor, _offsets)


func Blocks(obj: Dictionary) -> bool:
	var _type := str(obj.get("type", ""))
	var _shape := SHAPES.ShapeOf(shapes, SHAPES.KeyOf(obj))
	if _type == "prop":
		return bool(obj.get("block", false))
	if _type == "resource" or _type == "chest":
		return SHAPES.HasBlocked(_shape) and not SHAPES.BlockedOf(_shape).is_empty()
	return _type == "mountain" or _type == "rock" or _type == "town" or _type == "mine"


func Intersects(a: Array, b: Array) -> bool:
	for _raw in a:
		if InCells(_raw, b):
			return true
	return false


func BlockedOffsets(key: String) -> Array:
	var _shape := SHAPES.ShapeOf(shapes, key)
	return SHAPES.BlockedOf(_shape) if SHAPES.HasBlocked(_shape) else []


func PassageOffsets(key: String) -> Array:
	var _shape := SHAPES.ShapeOf(shapes, key)
	var _offsets: Array = SHAPES.PassageOf(_shape) if SHAPES.HasPassage(_shape) else []
	for _rawPoint in [SHAPES.PointOf(_shape), SHAPES.ClickPointOf(_shape)]:
		if _rawPoint is Vector2:
			var _pointCell: Vector2i = SHAPES.PointCell(_rawPoint)
			if not _offsets.has(_pointCell):
				_offsets.append(_pointCell)
	return _offsets


func Cells(anchor: Vector2i, offsets: Array) -> Array:
	var _out: Array = []
	for _raw in offsets:
		_out.append(anchor + (_raw as Vector2i))
	return _out


func InCells(cell: Variant, cells: Array) -> bool:
	for _raw in cells:
		if (_raw as Vector2i) == (cell as Vector2i):
			return true
	return false


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  ok " + label)
	else:
		fail += 1
		print("  FAIL " + label)
