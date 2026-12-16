extends RefCounted

## 用户音量偏好的唯一读写口 , 设置面板的两条滑条和进世界前应用一次都走这里 .
## 存档键与默认值在 ConstDefine 里 , 这里只读写存档里 0 到 1 的音量 , 再推给 AudioMgr 的总线 .
## 不碰画面节点 , 音频模块本身也不读存档 , 用户偏好归界面层管 .
##
## 调用方用 preload 常量进来就行 , 不依赖全局类名 .
## 进世界时调一次 Apply , 拖动滑条时 SetMusic 或 SetSfx 会写存档并当场生效 .


## 音乐音量 0 到 1, 存档没有这项 (老档) 时按 ConstDefine 里的音乐默认值.
static func MusicVolume() -> float:
	return clampf(float(Kernel.Saves.GetValue(
		ConstDefine.FIELD_AUDIO_MUSIC, ConstDefine.AUDIO_MUSIC_DEFAULT)), 0.0, 1.0)


## 音效音量 0 到 1, 存档没有这项时按 ConstDefine 里的音效默认值.
static func SfxVolume() -> float:
	return clampf(float(Kernel.Saves.GetValue(
		ConstDefine.FIELD_AUDIO_SFX, ConstDefine.AUDIO_SFX_DEFAULT)), 0.0, 1.0)


## 记音乐音量并当场生效, 返回钳过的值 (滑条回显用).
static func SetMusic(value: float) -> float:
	## 把传入音量钳到 0 到 1 之间
	var _volume := clampf(value, 0.0, 1.0)
	Kernel.Saves.SetValue(ConstDefine.FIELD_AUDIO_MUSIC, _volume)
	AudioMgr.SetVolume("music", _volume)
	return _volume


## 记音效音量并当场生效, 返回钳过的值.
static func SetSfx(value: float) -> float:
	## 把传入音效音量钳到 0 到 1 之间
	var _volume := clampf(value, 0.0, 1.0)
	Kernel.Saves.SetValue(ConstDefine.FIELD_AUDIO_SFX, _volume)
	AudioMgr.SetVolume("sfx", _volume)
	return _volume


## 把存档里的两条音量推给总线, 进世界, BGM 开播前调一次即可 (稳态不逐帧写).
static func Apply() -> void:
	AudioMgr.SetVolume("music", MusicVolume())
	AudioMgr.SetVolume("sfx", SfxVolume())