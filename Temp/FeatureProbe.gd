extends SceneTree


func _initialize() -> void:
	print("FEATURE editor=", OS.has_feature("editor"), " template=", OS.has_feature("template"), " debug=", OS.has_feature("debug"))
	quit()