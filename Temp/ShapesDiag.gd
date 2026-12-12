extends SceneTree
func _initialize() -> void:
	var _iS = load("res://Assets/Scripts/Adventure/InteractShapes.gd")
	var _s: Dictionary = _iS.LoadShapes()
	print("SHAPES n=", _s.size())
	var _ks := _s.keys()
	print("SHAPES keys sample=", _ks.slice(0, min(30, _ks.size())))
	for _k in ["town:blue","town:gold","town","building:inn","inn","paifang"]:
		print("HAS ", _k, "=", _iS.HasShape(_s, _k))
	quit()
