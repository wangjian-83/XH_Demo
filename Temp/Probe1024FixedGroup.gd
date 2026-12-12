extends SceneTree

## 只读复现：1024 空地上固定组能否落位。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MODEL := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")


func _initialize() -> void:
	var _size := 1024
	var _tiles: Array = []
	for _y in range(_size):
		var _row: Array = []
		for _x in range(_size):
			_row.append(MODEL.GRASS)
		_tiles.append(_row)
	var _objects: Array = []
	var _occupied := {}
	var _reservedBlocked := {}
	var _reservedWalk := {}
	var _world: Dictionary = GEN.LoadMap("res://Assets/Resources/MapData/world.json")
	var _groups: Array = _world.get("groups", [])
	var _def := GEN.GroupOf(_groups, "grp_ai_test3")
	var _rng := RandomNumberGenerator.new()
	_rng.seed = 12345
	var _shapes := SHAPES.LoadShapes()
	var _ok: bool = GEN.PlaceFixedGroup(_tiles, _size, _size, _objects, _occupied,
		_reservedBlocked, _reservedWalk, _shapes, _rng, _def, GEN.LoadNpcs())
	print("FIXED_GROUP_1024 ok=%s box=%s objects=%d" % [
		str(_ok), str(GEN.GroupBoxSize(_def, _shapes)), _objects._size()])
	for _raw in _objects:
		if _raw is Dictionary:
			var _obj: Dictionary = _raw
			print("FIXED_GROUP_1024 obj=%s %s pos=%d,%d" % [
				str(_obj.get("type", "")), str(_obj.get("variant", "")),
				int(_obj.get("x", -1)) + 1, int(_obj.get("y", -1)) + 1])
	quit(0)
