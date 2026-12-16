extends RefCounted

## 用户音量偏好的唯一读写口：设置面板的两条滑条与"进世界前应用一次"共用这一份。
## 存档键/默认值在 ConstDefine（settings/MusicVolume、settings/SfxVolume）。
## 这里只做两件事：读/写存档里的 0~1 音量、推给 AudioMgr 的 Music / SFX 总线；
## 不碰任何画面节点。音频模块本体仍不读存档——用户偏好归界面层，播声音归音频模块。
##
## 用法（调用方用 preload 常量，不依赖全局类名）：
##   const AudioPrefs := preload("res://Assets/Scripts/Audio/AudioPrefs.gd")
##   AudioPrefs.Apply()                 # 进世界、音乐开播前
##   AudioPrefs.SetMusic(0.4)          # 滑条拖动：写存档 + 当场生效


## 音乐音量 0~1：存档没有这项（老档）时按 ConstDefine.AUDIO_MUSIC_DEFAULT。
static func MusicVolume() -> float:
	return clampf(float(Kernel.Saves.GetValue(
		ConstDefine.FIELD_AUDIO_MUSIC, ConstDefine.AUDIO_MUSIC_DEFAULT)), 0.0, 1.0)


## 音效音量 0~1：存档没有这项时按 ConstDefine.AUDIO_SFX_DEFAULT。
static func SfxVolume() -> float:
	return clampf(float(Kernel.Saves.GetValue(
		ConstDefine.FIELD_AUDIO_SFX, ConstDefine.AUDIO_SFX_DEFAULT)), 0.0, 1.0)


## 记音乐音量并当场生效，返回钳过的值（滑条回显用）。
static func SetMusic(value: float) -> float:
	var _volume := clampf(value, 0.0, 1.0)
	Kernel.Saves.SetValue(ConstDefine.FIELD_AUDIO_MUSIC, _volume)
	AudioMgr.SetVolume("music", _volume)
	return _volume


## 记音效音量并当场生效，返回钳过的值。
static func SetSfx(value: float) -> float:
	var _volume := clampf(value, 0.0, 1.0)
	Kernel.Saves.SetValue(ConstDefine.FIELD_AUDIO_SFX, _volume)
	AudioMgr.SetVolume("sfx", _volume)
	return _volume


## 把存档里的两条音量推给总线：进世界、BGM 开播前调一次即可（稳态不逐帧写）。
static func Apply() -> void:
	AudioMgr.SetVolume("music", MusicVolume())
	AudioMgr.SetVolume("sfx", SfxVolume())