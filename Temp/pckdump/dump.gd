extends SceneTree
func _init():
	var _p = ProjectSettings.globalize_path("res://../../Temp/pckdump/main.pck")
	var _f = FileAccess.open(_p, FileAccess.READ)
	if _f == null:
		print("打开失败"); quit(); return
	print("文件大小=", _f.get_length())
	quit()
