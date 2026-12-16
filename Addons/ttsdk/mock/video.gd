extends VideoStream


# 创建模拟视频播放实例
func _instantiate_playback() -> VideoStreamPlayback:
	# 加载替代播放器脚本并绑定文件地址
	var playback: VideoStreamPlayback = load("res://addons/ttsdk/mock/video_playback.gd").new()
	playback.load(file)
	return playback


# 返回模拟播放实例
func instantiate_playback() -> VideoStreamPlayback:
	return _instantiate_playback()
