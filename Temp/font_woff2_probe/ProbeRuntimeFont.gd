extends SceneTree

func _init() -> void:
	# 模拟 CDN 下载到 user:// 后的运行时加载（不走编辑器导入）
	var _src := "res://chat_font.woff2"
	var _bytes := FileAccess.get_file_as_bytes(_src)
	var _dst := "user://chat_font_runtime.woff2"
	var _fa := FileAccess.open(_dst, FileAccess.WRITE)
	_fa.store_buffer(_bytes)
	_fa.close()

	var _f := FontFile.new()
	var _err := _f.load_dynamic_font(_dst)
	print("load_dynamic_font(woff2) err=", _err, " (0=OK)")

	# 查生僻字是否有字形：龘(GBK)、㑳(扩展A)
	print("has 龘: ", _f.has_char("龘".unicode_at(0)))
	print("has 㑳: ", _f.has_char("㑳".unicode_at(0)))

	# 主字体(fallback 链宿主)挂兜底：验证属性可运行时赋值
	var _main := FontFile.new()
	_main.load_dynamic_font("res://chat_font.woff2")
	_main.fallbacks = [_f]
	print("fallbacks chained: ", (_main.fallbacks as Array).size())
	quit()
