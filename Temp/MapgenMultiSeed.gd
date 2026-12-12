extends SceneTree

func RunOne(seedValue: int) -> void:
	var _doc = load("res://Assets/Scripts/Adventure/MapDocument.gd")
	var _gen = load("res://Assets/Scripts/Adventure/MapGenerator.gd")
	var _logic = load("res://Assets/Scripts/Adventure/WorldLogic.gd")
	_doc = _doc.new(); _doc.Open()
	var _opts: Dictionary = _doc.Options(); _opts["seed"] = seedValue
	var _job = _gen.CreateJob(_opts)
	while not bool(_job.Done): _job.Step()
	var _map: Dictionary = _job.Map
	var _towns: Array = []
	for _o in _map.get("objects", []):
		if _o is Dictionary and str(_o.get("type", "")) == "town":
			_towns.append([int(_o.get("x", -1)), int(_o.get("y", -1)), (_o as Dictionary).get("cluster", []).size()])
	var _starts: Array = _map.get("starts", [])
	var _line := "SEED %d towns=%s" % [seedValue, str(_towns)]
	for _s in _starts:
		var _hero: Dictionary = (_s as Dictionary).get("hero", {})
		var _hc := Vector2i(int(_hero.get("x", -1)), int(_hero.get("y", -1)))
		var _terrain: int = int(_logic.TerrainAt(_map, _hc))
		_line += " HERO%s t%d" % [str(_hc), _terrain]
	print(_line)

func _initialize() -> void:
	for _s in [1982529386, 20261205, 777001, 424242]:
		RunOne(_s)
	quit()
