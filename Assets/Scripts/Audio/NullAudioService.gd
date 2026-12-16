class_name NullAudioService
extends RefCounted

## audio 模块没装载时的空实现, 不出声, 不建节点, 不报错.
## 故意不 extends AudioService, 模块目录整个删掉时这里照样能编译.


## 空实现的初始化入口, 直接返回成功
func Setup(_host: Node) -> bool:
	return true


## 空实现的销毁入口, 不释放任何资源
func Destroy() -> void:
	pass


## 空实现播放入口, 直接返回无效句柄
func PlaySfx(_key: String, _options: Dictionary = {}) -> int:
	return -1


## 空实现 3D 音效播放入口, 直接返回无效句柄
func PlaySfx3d(_key: String, _pos: Vector2, _options: Dictionary = {}) -> int:
	return -1


## 空实现世界坐标 3D 音效入口, 直接返回无效句柄
func PlaySfx3dWorld(_key: String, _pos: Vector3, _options: Dictionary = {}) -> int:
	return -1


## 空实现停止句柄, 不做任何事
func Stop(_handle: int) -> void:
	pass


## 空实现停止音效, 不做任何事
func StopSfx(_handle: int) -> void:
	pass


## 空实现淡出停止, 不做任何事
func StopFade(_handle: int, _seconds: float = 0.6) -> void:
	pass


## 空实现移动音源位置, 不做任何事
func SetHandlePosition(_handle: int, _pos: Vector2) -> void:
	pass


## 空实现修改句柄音量, 不做任何事
func SetHandleVolumeDb(_handle: int, _db: float) -> void:
	pass


## 空实现暂停句柄, 不做任何事
func Pause(_handle: int) -> void:
	pass


## 空实现继续句柄, 不做任何事
func Resume(_handle: int) -> void:
	pass


## 空实现查询句柄播放状态, 永远返回 false
func IsHandlePlaying(_handle: int) -> bool:
	return false


## 空实现查询句柄暂停状态, 永远返回 false
func IsHandlePaused(_handle: int) -> bool:
	return false


## 空实现停止全部音效, 不做任何事
func StopAllSfx() -> void:
	pass


## 空实现统计音效数量, 永远返回 0
func SfxPlayingCount() -> int:
	return 0


## 空实现设置听者位置, 不做任何事
func SetListener(_pos: Vector2) -> void:
	pass


## 空实现设置 Vector3 听者位置, 不做任何事
func SetListenerWorld(_pos: Vector3) -> void:
	pass


## 空实现听者跟随, 不做任何事
func FollowListener(_source: Variant) -> void:
	pass


## 空实现返回听者位置, 永远返回零向量
func ListenerPosition() -> Vector3:
	return Vector3.ZERO


## 空实现查询听者是否存在, 永远返回 false
func HasListener() -> bool:
	return false


## 空实现每帧驱动, 不做任何事
func Tick() -> void:
	pass


## 空实现播放背景音乐, 永远返回 false
func PlayMusic(_key: String, _options: Dictionary = {}) -> bool:
	return false


## 空实现停止背景音乐, 不做任何事
func StopMusic(_fade: float = -1.0) -> void:
	pass


## 空实现暂停背景音乐, 不做任何事
func PauseMusic() -> void:
	pass


## 空实现继续背景音乐, 不做任何事
func ResumeMusic() -> void:
	pass


## 空实现查询背景音乐暂停状态, 永远返回 false
func IsMusicPaused() -> bool:
	return false


## 空实现返回背景音乐 id, 永远返回空串
func MusicId() -> String:
	return ""


## 空实现查询背景音乐播放状态, 永远返回 false
func IsMusicPlaying() -> bool:
	return false


## 空实现播放语音, 永远返回 false
func PlayVoice(_key: String, _options: Dictionary = {}) -> bool:
	return false


## 空实现暂停语音, 不做任何事
func PauseVoice() -> void:
	pass


## 空实现继续语音, 不做任何事
func ResumeVoice() -> void:
	pass


## 空实现查询语音播放状态, 永远返回 false
func IsVoicePlaying() -> bool:
	return false


## 空实现停止语音, 不做任何事
func StopVoice() -> void:
	pass


## 空实现播放视频, 永远返回 null
func PlayVideo(_key: String, _options: Dictionary = {}) -> Variant:
	return null


## 空实现暂停视频, 不做任何事
func PauseVideo() -> void:
	pass


## 空实现继续视频, 不做任何事
func ResumeVideo() -> void:
	pass


## 空实现查询视频暂停状态, 永远返回 false
func IsVideoPaused() -> bool:
	return false


## 空实现停止视频, 不做任何事
func StopVideo() -> void:
	pass


## 空实现查询视频播放状态, 永远返回 false
func IsVideoPlaying() -> bool:
	return false


## 空实现返回当前视频 id, 永远返回空串
func CurrentVideoId() -> String:
	return ""


## 空实现返回当前音频域, 固定为 global
func CurrentZone() -> StringName:
	return &"global"


## 空实现进入音频域, 不做任何事
func EnterZone(_id: StringName) -> void:
	pass


## 空实现销毁音频域, 不做任何事
func DisposeZone(_id: StringName) -> void:
	pass


## 空实现重置全部音频域, 不做任何事
func ResetZones() -> void:
	pass


## 空实现全局暂停, 不做任何事
func PauseAll() -> void:
	pass


## 空实现全局继续, 不做任何事
func ResumeAll() -> void:
	pass


## 空实现设置音量, 不做任何事
func SetVolume(_kind: String, _value: float) -> void:
	pass


## 空实现读取音量, 永远返回 1.0
func GetVolume(_kind: String) -> float:
	return 1.0


## 空实现设置静音, 不做任何事
func SetMute(_kind: String, _muted: bool) -> void:
	pass


## 空实现查询静音状态, 永远返回 false
func IsMuted(_kind: String) -> bool:
	return false


## 空实现切换静音状态, 永远返回 false
func ToggleMute(_kind: String) -> bool:
	return false
