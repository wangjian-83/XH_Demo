extends Label

# 飘字: 伤害或治疗数字上飘淡出 .

# 播放结束 .
signal Finished


# 播放一段飘字动画 .
func Play(text: String, color: Color, critical: bool = false) -> void:
	self.text = text
	add_theme_color_override("font_color", color)
	add_theme_font_size_override("font_size", 34 if critical else 26)
	modulate.a = 1.0
	scale = Vector2.ONE
	# 创建飘字动画 .
	var _tween := create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(self, "position:y", position.y - 78.0, 0.72).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "modulate:a", 0.0, 0.5).set_delay(0.22)
	_tween.set_parallel(false)
	_tween.tween_callback(func() -> void: Finished.emit())
