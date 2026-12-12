extends SceneTree

func _init() -> void:
	var _f := FontFile.new()
	var _err := _f.load_dynamic_font("res://wide_font.woff2")
	print("wide load err=", _err)
	for _ch in ["龘", "㑳", "嗯", "嘛", "😀"]:
		print(_ch, " -> ", _f.has_char(_ch.unicode_at(0)))
	quit()
