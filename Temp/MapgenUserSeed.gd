extends SceneTree

func RunOne(seedValue: int) -> void:
	var _doc = load("res://Assets/Scripts/Adventure/MapDocument.gd")
	var _gen = load("res://Assets/Scripts/Adventure/MapGenerator.gd")
	var _logic = load("res://Assets/Scripts/Adventure/WorldLogic.gd")
	var _model = load("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
	_doc = _doc.new()
	_doc.Open()
	var _opts: Dictionary = _doc.Options()
	_opts["seed"] = seedValue
	var _job = _gen.CreateJob(_opts)
	var _guard := 0
	while not bool(_job.Done) and _guard < 100000:
		_job.Step()
		_guard += 1
	var _map: Dictionary = _job.Map
	var _w := int(_map.get("width", 0)); var h := int(_map.get("height", 0))
	var _tiles: Array = _map.get("tiles", [])
	var _towns: Array = []
	var _townClusters: Array = []
	for _o in _map.get("objects", []):
		if _o is Dictionary and str(_o.get("type", "")) == "town":
			_towns.append([int(_o.get("x", -1)), int(_o.get("y", -1))])
			_townClusters.append((_o as Dictionary).get("cluster", []).size())
	var _starts: Array = _map.get("starts", [])
	print("SEED ", seedValue, " w=", _w, " h=", h, " towns=", _towns, " clusters=", _townClusters, " starts=", _starts)
	for _s in _starts:
		var _hero: Dictionary = (_s as Dictionary).get("hero", {})
		var _hc := Vector2i(int(_hero.get("x", -1)), int(_hero.get("y", -1)))
		var _terrain: int = int(_logic.TerrainAt(_map, _hc))
		print("  HERO ", _hc, " terrain=", _terrain, " walkable=", _gen.Walkable(_terrain), " water=", _model.WATER, " grass=", _model.GRASS)
	quit()

func _initialize() -> void:
	RunOne(23527410)
