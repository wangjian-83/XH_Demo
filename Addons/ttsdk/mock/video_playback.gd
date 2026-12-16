extends VideoStreamPlayback

# 视频可以播放时触发
signal canplay
# 开始播放时触发
signal played
# 暂停时触发
signal paused
# 停止时触发
signal stopped
# 播放结束时触发
signal ended
# 播放出错时触发
signal error(message: String)

# 视频地址
var _url := ""
# 是否循环播放
var _loop := false
# 是否静音
var _muted := false
# 音量大小
var _volume := 1.0


# 加载视频地址
func load(value: String, _autoplay: bool = false) -> void:
	_url = value


# 读取视频地址
func get_url() -> String:
	return _url


# 设置循环播放
func set_loop(value: bool) -> void:
	_loop = value


# 读取循环播放状态
func is_loop() -> bool:
	return _loop


# 设置静音状态
func set_muted(value: bool) -> void:
	_muted = value


# 读取静音状态
func is_muted() -> bool:
	return _muted


# 设置音量并限制范围
func set_volume(value: float) -> void:
	_volume = clampf(value, 0.0, 1.0)


# 读取音量
func get_volume() -> float:
	return _volume


# 开始播放
func play() -> void:
	_play()


# 内部播放实现, 当前环境不可用时报错
func _play() -> void:
	error.emit("TTVideoStreamPlayback class is unavailable")


# 停止播放
func stop() -> void:
	_stop()


# 内部停止实现, 发出停止信号
func _stop() -> void:
	stopped.emit()


# 查询是否正在播放
func is_playing() -> bool:
	return _is_playing()


# 内部播放状态, 模拟实现固定返回否
func _is_playing() -> bool:
	return false


# 设置暂停状态
func set_paused(value: bool) -> void:
	_set_paused(value)


# 内部设置暂停状态
func _set_paused(value: bool) -> void:
	if value:
		paused.emit()


# 查询是否暂停
func is_paused() -> bool:
	return _is_paused()


# 内部暂停状态, 模拟实现固定返回否
func _is_paused() -> bool:
	return false


# 读取视频总时长
func get_length() -> float:
	return _get_length()


# 内部读取时长, 模拟实现返回零
func _get_length() -> float:
	return 0.0


# 读取当前播放位置
func get_playback_position() -> float:
	return _get_playback_position()


# 内部读取播放位置, 模拟实现返回零
func _get_playback_position() -> float:
	return 0.0


# 跳转到指定时间
func seek(time: float) -> void:
	_seek(time)


# 内部跳转实现, 模拟实现忽略
func _seek(_time: float) -> void:
	pass


# 读取当前视频帧纹理
func get_texture() -> Texture2D:
	return _get_texture()


# 内部读取纹理, 模拟实现返回空
func _get_texture() -> Texture2D:
	return null


# 每帧更新播放进度
func update(delta: float) -> void:
	_update(delta)


# 内部更新实现, 模拟实现不做处理
func _update(_delta: float) -> void:
	pass


# 读取视频画面尺寸
func get_video_size() -> Vector2i:
	return Vector2i.ZERO


# 读取音频通道数
func _get_channels() -> int:
	return 0


# 读取音频混合采样率
func _get_mix_rate() -> int:
	return 0
