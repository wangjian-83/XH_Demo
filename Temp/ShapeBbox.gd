extends SceneTree
func _initialize() -> void:
	var _iS = load("res://Assets/Scripts/Adventure/InteractShapes.gd")
	var _s: Dictionary = _iS.LoadShapes()
	for _k in ["town:blue", "town:gold"]:
		var _sh: Dictionary = _iS.ShapeOf(_s, _k)
		var _offs: Array = []
		_offs.append_array(_iS.BlockedOf(_sh))
		_offs.append_array(_iS.PassageOf(_sh))
		var _ps: Variant = _sh.get("points", [])
		if _ps is Array: _offs.append_array(_ps)
		var _xmin := 999; var xmax := -999; var ymin := 999; var ymax := -999
		for _o in _offs:
			if _o is Vector2i:
				_xmin = mini(_xmin, _o.x); xmax = maxi(xmax, _o.x)
				ymin = mini(ymin, _o.y); ymax = maxi(ymax, _o.y)
		print("SHAPE ", _k, " n=", _offs.size(), " x[", _xmin, ",", xmax, "] y[", ymin, ",", ymax, "]")
	quit()
