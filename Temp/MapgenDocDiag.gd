extends SceneTree

func _initialize() -> void:
	var _doc = load("res://Assets/Scripts/Adventure/MapDocument.gd")
	var _gen = load("res://Assets/Scripts/Adventure/MapGenerator.gd")
	_doc = _doc.new()
	var _ok := bool(_doc.Open())
	print("DOC open=", _ok)
	var _opts: Dictionary = _doc.Options()
	print("DOC options=", _opts)
	var _job = _gen.CreateJob(_opts)
	var _guard := 0
	while not bool(_job.Done) and _guard < 100000:
		_job.Step()
		_guard += 1
	var _map: Dictionary = _job.Map
	print("DOC done=", _job.Done, " guard=", _guard)
	var _objs: Array = _map.get("objects", [])
	var _counts := {}
	for _o in _objs:
		if _o is Dictionary:
			var _t := str(_o.get("type", "?"))
			_counts[_t] = _counts.get(_t, 0) + 1
	print("DOC objects=", _objs.size(), " by_type=", _counts)
	print("DOC starts=", _map.get("starts", []))
	quit()
