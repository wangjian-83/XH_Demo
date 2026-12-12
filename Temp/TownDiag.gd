extends SceneTree
func _initialize() -> void:
	var _doc = load("res://Assets/Scripts/Adventure/MapDocument.gd")
	var _gen = load("res://Assets/Scripts/Adventure/MapGenerator.gd")
	_doc = _doc.new(); _doc.Open()
	var _opts: Dictionary = _doc.Options(); _opts["seed"] = 23527410
	var _job = _gen.CreateJob(_opts)
	while not bool(_job.Done): _job.Step()
	var _map: Dictionary = _job.Map
	for _o in _map.get("objects", []):
		if _o is Dictionary and str(_o.get("type", "")) == "town":
			var _t: Dictionary = _o
			var _cl: Array = _t.get("cluster", [])
			var _g: Variant = _t.get("gate", null)
			print("TOWN ", _t.get("id"), " at (", _t.get("x"), ",", _t.get("y"), ") cluster=", _cl.size(), " gate=", _g)
			for _c in _cl.slice(0, 8):
				print("   B ", _c)
	quit()
