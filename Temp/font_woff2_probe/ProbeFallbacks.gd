extends SceneTree

func _init() -> void:
	var _props: Array = []
	for _p in ClassDB.class_get_property_list("font", true):
		_props.append(str(_p.name))
	print("Font props has fallbacks: ", _props.has("fallbacks"))
	var _f = load("res://chat_font.woff2")
	print("loaded: ", _f != null, " type: ", _f.get_class() if _f != null else "-")
	if _f != null:
		_f.fallbacks = []
		print("fallbacks assign ok: ", _f.fallbacks is Array, " size=", (_f.fallbacks as Array).size())
	quit()
