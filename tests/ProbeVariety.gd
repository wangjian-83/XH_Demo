extends SceneTree

## 一次性探针：8 个随机种子生成世界，输出岛数/连通块与缩略图。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
@warning_ignore("shadowed_global_identifier")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const OUT_DIR := "E:/GodotProject/WebGameGD/_preview/variety"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	for _i in range(8):
		var _seedValue := randi()
		var _job: Variant = GEN.CreateJob({
			"width": 256, "height": 256, "players": 1,
			"water": 0.21, "rock": 0.09, "forest": 0.16, "sea": 0.4,
			"seed": _seedValue,
		})
		while not bool(_job.Done):
			_job.Step()
		var _map: Dictionary = _job.Map
		var _components := LandComponents(_map)
		var _sizes: Array = []
		for _group in _components:
			_sizes.append((_group as Array).size())
		_sizes.sort()
		_sizes.reverse()
		var _counts: Array = _map.get("counts", [])
		print("SEED %d 陆地块=%d 最大三块=%s 森林=%d 山岩=%d 水=%d" % [
			_seedValue, _components.size(), str(_sizes.slice(0, 3)),
			int(_counts[ADVENTURE_MODEL_DEFINE.FOREST]), int(_counts[ADVENTURE_MODEL_DEFINE.ROCK]), int(_counts[ADVENTURE_MODEL_DEFINE.WATER])])
		SaveMap(_map, _i)
	quit(0)


func LandComponents(map: Dictionary) -> Array:
	var _tiles: Array = map.get("tiles", [])
	var _height := _tiles.size()
	var _width := (_tiles[0] as Array).size() if _height > 0 else 0
	var _seen := {}
	var _groups: Array = []
	for _y in range(_height):
		for _x in range(_width):
			var _start := Vector2i(_x, _y)
			if _seen.has(_start):
				continue
			var _terrain := int(_tiles[_y][_x])
			if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
				continue
			var _group: Array = []
			var _queue: Array = [_start]
			_seen[_start] = true
			var _head := 0
			while _head < _queue.size():
				var _cell: Vector2i = _queue[_head]
				_head += 1
				_group.append(_cell)
				for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var _next: Vector2i = _cell + _dir
					if _next.x < 0 or _next.y < 0 or _next.x >= _width or _next.y >= _height:
						continue
					if _seen.has(_next):
						continue
					var _t := int(_tiles[_next.y][_next.x])
					if _t == ADVENTURE_MODEL_DEFINE.WATER or _t == ADVENTURE_MODEL_DEFINE.ROCK:
						continue
					_seen[_next] = true
					_queue.append(_next)
			if _group.size() > 50:
				_groups.append(_group)
	return _groups


func SaveMap(map: Dictionary, index: int) -> void:
	var _tiles: Array = map.get("tiles", [])
	var _height := _tiles.size()
	var _width := (_tiles[0] as Array).size() if _height > 0 else 0
	var _colors := [
		Color("6f9a4a"), Color("9a7a48"), Color("3f6b35"),
		Color("3a6f9a"), Color("6e6e6e"), Color("b89a62"),
		Color("9aa4ae"), Color("8f8578"), Color("cfc8b8"), Color("7f8f9e"),
	]
	var _image := Image.create(_width, _height, false, Image.FORMAT_RGBA8)
	for _y in range(_height):
		for _x in range(_width):
			var _id := int((_tiles[_y] as Array)[_x])
			_image.set_pixel(_x, _y, _colors[_id] if _id >= 0 and _id < _colors.size() else Color.MAGENTA)
	_image.resize(128, 128, Image.INTERPOLATE_NEAREST)
	_image.save_png("%s/seed_%d.png" % [OUT_DIR, index])