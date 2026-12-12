extends SceneTree

func _init() -> void:
	var _f := FontFile.new()
	var _err := _f.load_dynamic_font("res://noto_fallback.woff2")
	print("noto woff2 load err=", _err, " (0=OK)")
	for _ch in ["喆", "玥", "芃", "頔", "㑳", "龘", "𠮷"]:
		print(_ch, " has=", _f.has_char(_ch.unicode_at(0)))
	quit()
