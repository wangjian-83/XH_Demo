extends Node

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

var _shapes: Dictionary = {}
var _pass := 0
var _fail := 0


func _ready() -> void:
	call_deferred("Run")


func Check(ok: bool, label: String) -> void:
	if ok:
		_pass += 1
		print("PROBE PASS ", label)
	else:
		_fail += 1
		print("PROBE FAIL ", label)


func Run() -> void:
	_shapes = SHAPES.LoadShapes()
	var _world: Dictionary = GEN.LoadMap("res://Assets/Resources/MapData/world.json")
	var _options := {
		"width": 160, "height": 160, "players": 1, "water": 0.11, "rock": 0.08,
		"forest": 0.17, "sea": 0.01, "zoneLandCells": 10000, "seed": 669432,
		"groups": _world.get("groups", []),
	}
	var _map: Dictionary = GEN.Generate(_options)
	print("MAP objects=", (_map.get("objects", []) as Array).size())
	AuditMap(_map, "world groups")
	# Also try the raw groups.json on a roomy empty map via direct PlaceGroups.
	var _groups: Array = GEN.LoadGroups()
	var _tiles: Array = []
	for _y in range(64):
		var _row: Array = []
		for _x in range(64):
			_row.append(1)
		_tiles.append(_row)
	var _objects: Array = []
	var _occupied := {}
	var _rb := {}
	var _rw := {}
	var _rng := RandomNumberGenerator.new()
	_rng.seed = 12345
	for _rawDef in _groups:
		if _rawDef is Dictionary and not (_rawDef as Dictionary).get("elements", []).is_empty():
			var _def: Dictionary = (_rawDef as Dictionary).duplicate(true)
			_def.erase("fixed")
			_def.erase("x")
			_def.erase("y")
			GEN.PlaceGroupInstance(_tiles, 64, 64, _objects, _occupied, _rb, _rw, _shapes, _rng, _def, GEN.LoadNpcs())
	print("DIRECT objects=", _objects.size())
	AuditObjects(_objects, "direct")
	# Isolate world.json grp_5830 (cottage/inn/watchtower/pavilion) over seeds to catch tower-on-cottage.
	var _grp5830: Dictionary = {}
	for _rawW in _world.get("groups", []):
		if _rawW is Dictionary and str((_rawW as Dictionary).get("id", "")) == "grp_5830":
			_grp5830 = _rawW
	var _towerCottage := 0
	for _seedValue in range(1, 101):
		var _isoTiles: Array = []
		for _y in range(32):
			var _isoRow: Array = []
			for _x in range(32):
				_isoRow.append(ADVENTURE_MODEL_DEFINE.GRASS)
			_isoTiles.append(_isoRow)
		var _isoObjects: Array = []
		var _isoRng := RandomNumberGenerator.new()
		_isoRng.seed = _seedValue
		GEN.PlaceGroupInstance(_isoTiles, 32, 32, _isoObjects, {}, {}, {},
			_shapes, _isoRng, _grp5830, GEN.LoadNpcs())
		var _tower := {}
		var _cottage := {}
		for _rawObj in _isoObjects:
			if not (_rawObj is Dictionary):
				continue
			var _obj: Dictionary = _rawObj
			if str(_obj.get("variant", "")) == "watchtower":
				_tower = _obj
			elif str(_obj.get("variant", "")) == "cottage":
				_cottage = _obj
		if not _tower.is_empty() and not _cottage.is_empty():
			var _tb := Cells(_tower, SHAPES.BlockedOf(SHAPES.ShapeOf(_shapes, SHAPES.KeyOf(_tower))))
			var _tp := Cells(_tower, SHAPES.PassageOf(SHAPES.ShapeOf(_shapes, SHAPES.KeyOf(_tower))))
			var _cb := Cells(_cottage, SHAPES.BlockedOf(SHAPES.ShapeOf(_shapes, SHAPES.KeyOf(_cottage))))
			var _cp := Cells(_cottage, SHAPES.PassageOf(SHAPES.ShapeOf(_shapes, SHAPES.KeyOf(_cottage))))
			if Intersect(_tb, _cb) > 0 or Intersect(_tb, _cp) > 0 or Intersect(_cb, _tp) > 0:
				_towerCottage += 1
				if _towerCottage <= 3:
					print("  TOWER/COTTAGE seed=%d tower@(%d,%d) cottage@(%d,%d) red-red=%d towerRed-on-cottageBlue=%d cottageRed-on-towerBlue=%d" % [
						_seedValue, int(_tower.get("x", -1)), int(_tower.get("y", -1)),
						int(_cottage.get("x", -1)), int(_cottage.get("y", -1)),
						Intersect(_tb, _cb), Intersect(_tb, _cp), Intersect(_cb, _tp)])
	Check(_towerCottage == 0, "grp_5830 100 seeds 瞭望塔不压茅屋（实测压 %d 次）" % _towerCottage)
	print("PROBE RESULT pass=%d fail=%d" % [_pass, _fail])
	get_tree().quit(1 if _fail > 0 else 0)


func AuditMap(map: Dictionary, label: String) -> void:
	AuditObjects(map.get("objects", []), label)


func AuditObjects(objects: Array, label: String) -> void:
	var _props: Array = []
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "prop":
			continue
		var _shape: Dictionary = SHAPES.ShapeOf(_shapes, SHAPES.KeyOf(_obj))
		if _shape.is_empty():
			continue
		_props.append(_obj)
	var _redHits := 0
	var _blueHits := 0
	var _sameGroupHits := 0
	for _i in range(_props.size()):
		for _j in range(_i + 1, _props.size()):
			var _a: Dictionary = _props[_i]
			var _b: Dictionary = _props[_j]
			var _ac := Cells(_a, SHAPES.BlockedOf(SHAPES.ShapeOf(_shapes, SHAPES.KeyOf(_a))))
			var _bc := Cells(_b, SHAPES.BlockedOf(SHAPES.ShapeOf(_shapes, SHAPES.KeyOf(_b))))
			var _ap := Cells(_a, SHAPES.PassageOf(SHAPES.ShapeOf(_shapes, SHAPES.KeyOf(_a))))
			var _bp := Cells(_b, SHAPES.PassageOf(SHAPES.ShapeOf(_shapes, SHAPES.KeyOf(_b))))
			var _redRed := Intersect(_ac, _bc)
			var _redBlue := Intersect(_ac, _bp) + Intersect(_bc, _ap)
			if _redRed > 0:
				_redHits += 1
			if _redBlue > 0:
				_blueHits += 1
			var _ga := str(_a.get("group", ""))
			var _gb := str(_b.get("group", ""))
			if not _ga.is_empty() and _ga == _gb and (_redRed > 0 or _redBlue > 0):
				_sameGroupHits += 1
				print("  OVERLAP [%s] group=%s %s@(%d,%d) vs %s@(%d,%d) red-red=%d red-blue=%d" % [
					label, _ga, str(_a.get("variant", "")), int(_a.get("x", -1)), int(_a.get("y", -1)),
					str(_b.get("variant", "")), int(_b.get("x", -1)), int(_b.get("y", -1)), _redRed, _redBlue])
			elif _redRed > 0 or _redBlue > 0:
				print("  XOVERLAP [%s] %s(%s)@(%d,%d) vs %s(%s)@(%d,%d) red-red=%d red-blue=%d" % [
					label, str(_a.get("variant", "")), _ga, int(_a.get("x", -1)), int(_a.get("y", -1)),
					str(_b.get("variant", "")), _gb, int(_b.get("x", -1)), int(_b.get("y", -1)), _redRed, _redBlue])
	Check(_redHits == 0, "%s 建筑红格互不重叠（错 %d 对）" % [label, _redHits])
	Check(_blueHits == 0, "%s 建筑红格不压别人通道蓝格（错 %d 对）" % [label, _blueHits])


func Cells(obj: Dictionary, offsets: Array) -> Array:
	var _out: Array = []
	var _base := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	for _raw in offsets:
		_out.append(_base + (_raw as Vector2i))
	return _out


func Intersect(a: Array, b: Array) -> int:
	var _set := {}
	for _raw in a:
		_set[_raw] = true
	var _n := 0
	for _raw in b:
		if _set.has(_raw):
			_n += 1
	return _n
