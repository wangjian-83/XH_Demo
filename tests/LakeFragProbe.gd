extends SceneTree

## 临时探针：量湖/水块的尺寸分布，定位碎块为何拉高 connect 阶段。
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MD := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")


func _initialize() -> void:
	var _side := 1024
	for _water in [0.27]:
		var _started := Time.get_ticks_msec()
		var _map: Dictionary = GEN.Generate({
			"width": _side, "height": _side, "players": 1,
			"seed": 11, "water": _water, "rock": 0.07, "forest": 0.18,
			"sea": 0.02, "fast": false,
		})
		print("GEN %d ms" % (Time.get_ticks_msec() - _started))
		var _tiles: Array = _map["tiles"]
		var _seen := {}
		var _sizes: Array = []
		for _y in range(_side):
			for _x in range(_side):
				var _start := Vector2i(_x, _y)
				if _seen.has(_start) or int(_tiles[_y][_x]) != MD.WATER:
					continue
				var _queue: Array = [_start]
				_seen[_start] = true
				var _head := 0
				var _count := 0
				while _head < _queue.size():
					var _cell: Vector2i = _queue[_head]
					_head += 1
					_count += 1
					for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
						var _next: Vector2i = _cell + _dir
						if _next.x < 0 or _next.y < 0 or _next.x >= _side or _next.y >= _side:
							continue
						if _seen.has(_next) or int(_tiles[_next.y][_next.x]) != MD.WATER:
							continue
						_seen[_next] = true
						_queue.append(_next)
				_sizes.append(_count)
		_sizes.sort()
		var _buckets := {"1": 0, "2-3": 0, "4-10": 0, "11-50": 0, "51-200": 0, "200+": 0}
		for _size in _sizes:
			var _s := int(_size)
			if _s == 1: _buckets["1"] += 1
			elif _s <= 3: _buckets["2-3"] += 1
			elif _s <= 10: _buckets["4-10"] += 1
			elif _s <= 50: _buckets["11-50"] += 1
			elif _s <= 200: _buckets["51-200"] += 1
			else: _buckets["200+"] += 1
		print("WATER blobs=%d %s" % [_sizes.size(), str(_buckets)])
	quit(0)
