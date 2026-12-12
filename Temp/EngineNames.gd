extends SceneTree

func _init() -> void:
	var _names := {}
	var _classes: PackedStringArray = ClassDB.get_class_list()
	_classes.append("@GlobalScope")
	for _c in _classes:
		if not ClassDB.class_exists(_c) and _c != "@GlobalScope":
			continue
		for _m in ClassDB.class_get_method_list(_c, true):
			_names[String(_m.name)] = true
		for _p in ClassDB.class_get_property_list(_c, true):
			_names[String(_p.name)] = true
		for _s in ClassDB.class_get_signal_list(_c, true):
			_names[String(_s.name)] = true
		for _k in ClassDB.class_get_integer_constant_list(_c, true):
			_names[String(_k)] = true
		for _e in ClassDB.class_get_enum_list(_c, true):
			for _k2 in ClassDB.class_get_enum_constants(_c, _e, true):
				_names[String(_k2)] = true
	var _f := FileAccess.open("E:/GodotProject/WebGameGD/XunHuanGD/Temp/EngineNames.txt", FileAccess.WRITE)
	if _f == null:
		quit(1)
		return
	var _arr: Array = _names.keys()
	_arr.sort()
	for _k in _arr:
		_f.store_line(_k)
	_f.close()
	print("ENGINE_NAMES ", _arr.size())
	quit(0)
