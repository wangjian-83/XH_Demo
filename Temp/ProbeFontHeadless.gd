extends SceneTree

func _initialize() -> void:
	var _pck := "E:/GodotProject/WebGameGD/XunHuanGD/Temp/pub_plus/godot/main.pck"
	if not FileAccess.file_exists(_pck):
		print("PCK_MISSING ", _pck)
		quit()
		return
	var _ok := ProjectSettings.load_resource_pack(_pck, true)
	print("LOAD_PACK ", _ok)
	var _path := "res://Assets/Fonts/ui.ttf"
	var _ex := ResourceLoader.exists(_path)
	print("EXISTS ui.ttf ", _ex)
	var _f = load(_path) if _ex else null
	print("LOADED ", _f != null)
	if _f is Font:
		var _ff := _f as FontFile
		print("FONT_NAME ", _ff.get_font_name())
		print("FONT_STYLE ", _ff.get_font_style_name())
		for _ch in ["汉", "循", "环", "商", "城", "设", "置", "攻", "击"]:
			print("HASCHAR ", _ch, " ", _ff.has_char(_ch.unicode_at(0)))
		print("WIDTH 26px 汉 ", _ff.get_string_size("汉", HORIZONTAL_ALIGNMENT_LEFT, -1, 26))
	var _ts := TextServerManager.get_primary_interface()
	print("TEXTSERVER ", _ts.get_name() if _ts != null else "none")
	print("TEXTSERVER_COUNT ", TextServerManager.get_interface_count())
	quit()
