extends Control
class_name TTVideoStreamPlayer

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

# 视频尺寸模式枚举 .
enum SizeMode {
	STRETCH,
	WIDTH_EXPAND,
	HEIGHT_EXPAND,
}

# 底层播放器实例
var playback
# 当前视频地址
var _current_url := ""
# 是否自动播放
var _autoplay := false
# 是否循环播放
var _loop := false
# 是否静音
var _muted := false
# 当前音量
var _volume := 1.0

# 自动播放开关
@export var autoplay := false:
	set(value):
		_autoplay = value
	get:
		return _autoplay

# 循环播放开关
@export var loop := false:
	set(value):
		_loop = value
		if playback != null:
			playback.set_loop(value)
	get:
		return _loop

# 静音开关
@export var muted := false:
	set(value):
		_muted = value
		if playback != null:
			playback.set_muted(value)
	get:
		return _muted

@export_range(0.0, 1.0, 0.01) var volume := 1.0:
	set(value):
		_volume = clampf(value, 0.0, 1.0)
		if playback != null:
			playback.set_volume(_volume)
	get:
		return _volume

# 画面缩放模式
@export var size_mode := SizeMode.STRETCH:
	set(value):
		size_mode = value
		queue_redraw()


# 初始化时创建播放器
func _init() -> void:
	_create_playback()


# 创建底层播放器并连接信号
func _create_playback() -> void:
	if ClassDB.class_exists("TTVideoStreamPlayback"):
		playback = ClassDB.instantiate("TTVideoStreamPlayback")
	else:
		playback = ResourceLoader.load("res://addons/ttsdk/mock/video_playback.gd").new()
	# 连接底层播放器的全部信号
	playback.canplay.connect(_on_playback_canplay)
	playback.played.connect(_on_playback_played)
	playback.paused.connect(_on_playback_paused)
	playback.stopped.connect(_on_playback_stopped)
	playback.ended.connect(_on_playback_ended)
	playback.error.connect(_on_playback_error)


# 离开场景树时停止播放
func _exit_tree() -> void:
	stop()


# 每帧推动播放器更新并重绘
func _process(delta: float) -> void:
	if playback == null:
		return
	if !playback.is_playing() or playback.is_paused():
		return
	playback.update(delta)
	queue_redraw()


# 绘制当前视频帧
func _draw() -> void:
	if playback == null:
		return
	# 读取当前视频帧纹理
	var texture: Texture2D = playback.get_texture()
	if texture == null or texture.get_width() == 0:
		return
	# 计算画面绘制区域
	var draw_rect := _get_draw_rect()
	# 与控件区域求交集, 避免越界绘制
	var clipped_rect := draw_rect.intersection(Rect2(Vector2.ZERO, size))
	if !clipped_rect.has_area():
		return
	if clipped_rect == draw_rect:
		draw_texture_rect(texture, draw_rect, false)
		return
	# 计算裁剪区域对应的纹理缩放
	var source_scale := texture.get_size() / draw_rect.size
	# 计算纹理裁剪矩形
	var source_rect := Rect2(
		(clipped_rect.position - draw_rect.position) * source_scale,
		clipped_rect.size * source_scale
	)
	draw_texture_rect_region(texture, clipped_rect, source_rect)


# 加载视频地址并应用播放参数
func load(url: String) -> void:
	_create_playback()
	_current_url = url
	playback.set_loop(_loop)
	playback.set_muted(_muted)
	playback.set_volume(_volume)
	playback.load(url, _autoplay)
	queue_redraw()


# 开始播放
func play() -> void:
	playback.play()


# 停止播放
func stop() -> void:
	playback.stop()


# 设置暂停状态
func set_paused(value: bool) -> void:
	playback.set_paused(value)


# 查询是否暂停
func is_paused() -> bool:
	return playback.is_paused()


# 查询是否正在播放
func is_playing() -> bool:
	return playback.is_playing()


# 跳转到指定播放位置
func seek(position: float) -> void:
	playback.seek(position)


# 读取视频总时长
func get_duration() -> float:
	return playback.get_length()


# 读取当前播放位置
func get_stream_position() -> float:
	return playback.get_playback_position()


# 读取视频原始尺寸
func get_video_size() -> Vector2i:
	return playback.get_video_size()


# 读取当前视频地址
func get_url() -> String:
	return _current_url


# 设置音量
func set_volume(value: float) -> void:
	volume = value


# 读取音量
func get_volume() -> float:
	return volume


# 按缩放模式计算画面区域
func _get_draw_rect() -> Rect2:
	# 读取视频原始尺寸
	var video_size := get_video_size()
	if video_size.x <= 0 or video_size.y <= 0:
		return Rect2(Vector2.ZERO, size)

	# 默认按控件尺寸铺满
	var draw_size := size
	match size_mode:
		SizeMode.WIDTH_EXPAND:
			draw_size.y = size.x * float(video_size.y) / float(video_size.x)
		SizeMode.HEIGHT_EXPAND:
			draw_size.x = size.y * float(video_size.x) / float(video_size.y)
	return Rect2((size - draw_size) * 0.5, draw_size)


# 底层播放器可播放时转发信号
func _on_playback_canplay() -> void:
	queue_redraw()
	canplay.emit()


# 底层播放器开始播放时转发信号
func _on_playback_played() -> void:
	played.emit()


# 底层播放器暂停时转发信号
func _on_playback_paused() -> void:
	paused.emit()


# 底层播放器停止时清理画面并转发信号
func _on_playback_stopped() -> void:
	queue_redraw()
	stopped.emit()


# 底层播放器播放结束时转发信号
func _on_playback_ended() -> void:
	ended.emit()


# 底层播放器出错时清理画面并转发错误
func _on_playback_error(message: String) -> void:
	queue_redraw()
	error.emit(message)
