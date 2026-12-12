extends SceneTree

func _initialize() -> void:
	var _gen = load("res://Assets/Scripts/Adventure/MapGenerator.gd")
	var _opts := {
		"width": 1024, "height": 1024, "seed": 731212,
		"players": 1, "water": 0.11, "rock": 0.07, "forest": 0.18, "sea": 0.01,
		"zoneLandCells": 10000, "ridgeMergeGap": 2, "minePerZone": 1, "mineSpacing": 4,
	}
	var _job = _gen.CreateJob(_opts)
	var _guard := 0
	while not bool(_job.Done) and _guard < 100000:
		_job.Step()
		_guard += 1
	var _map: Dictionary = _job.Map
	print("DIAG done=", _job.Done, " guard=", _guard, " keys=", _map.keys())
	print("DIAG w=", _map.get("width", 0), " h=", _map.get("height", 0))
	var _objs: Array = _map.get("objects", [])
	var _counts := {}
	for _o in _objs:
		if _o is Dictionary:
			var _t := str(_o.get("type", "?"))
			_counts[_t] = _counts.get(_t, 0) + 1
	print("DIAG objects=", _objs.size(), " by_type=", _counts)
	print("DIAG starts=", _map.get("starts", []))
	print("DIAG groups=", (_map.get("groups", []) as Array).size())
	quit()
