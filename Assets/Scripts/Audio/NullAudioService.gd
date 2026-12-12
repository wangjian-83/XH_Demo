class_name NullAudioService
extends RefCounted

## audio 模块没装载时的空执行块：不出声、不建节点、不报错。
## 故意不 extends AudioService：模块目录整个删掉时这里照样能编译。


func Setup(_host: Node) -> bool:
	return true


func Destroy() -> void:
	pass


func PlaySfx(_key: String, _options: Dictionary = {}) -> int:
	return -1


func PlaySfx3d(_key: String, _pos: Vector2, _options: Dictionary = {}) -> int:
	return -1


func PlaySfx3dWorld(_key: String, _pos: Vector3, _options: Dictionary = {}) -> int:
	return -1


func Stop(_handle: int) -> void:
	pass


func StopSfx(_handle: int) -> void:
	pass


func StopFade(_handle: int, _seconds: float = 0.6) -> void:
	pass


func SetHandlePosition(_handle: int, _pos: Vector2) -> void:
	pass


func SetHandleVolumeDb(_handle: int, _db: float) -> void:
	pass


func Pause(_handle: int) -> void:
	pass


func Resume(_handle: int) -> void:
	pass


func IsHandlePlaying(_handle: int) -> bool:
	return false


func IsHandlePaused(_handle: int) -> bool:
	return false


func StopAllSfx() -> void:
	pass


func SfxPlayingCount() -> int:
	return 0


func SetListener(_pos: Vector2) -> void:
	pass


func SetListenerWorld(_pos: Vector3) -> void:
	pass


func FollowListener(_source: Variant) -> void:
	pass


func ListenerPosition() -> Vector3:
	return Vector3.ZERO


func HasListener() -> bool:
	return false


func Tick() -> void:
	pass


func PlayMusic(_key: String, _options: Dictionary = {}) -> bool:
	return false


func StopMusic(_fade: float = -1.0) -> void:
	pass


func PauseMusic() -> void:
	pass


func ResumeMusic() -> void:
	pass


func IsMusicPaused() -> bool:
	return false


func MusicId() -> String:
	return ""


func IsMusicPlaying() -> bool:
	return false


func PlayVoice(_key: String, _options: Dictionary = {}) -> bool:
	return false


func PauseVoice() -> void:
	pass


func ResumeVoice() -> void:
	pass


func IsVoicePlaying() -> bool:
	return false


func StopVoice() -> void:
	pass


func PlayVideo(_key: String, _options: Dictionary = {}) -> Variant:
	return null


func PauseVideo() -> void:
	pass


func ResumeVideo() -> void:
	pass


func IsVideoPaused() -> bool:
	return false


func StopVideo() -> void:
	pass


func IsVideoPlaying() -> bool:
	return false


func CurrentVideoId() -> String:
	return ""


func CurrentZone() -> StringName:
	return &"global"


func EnterZone(_id: StringName) -> void:
	pass


func DisposeZone(_id: StringName) -> void:
	pass


func ResetZones() -> void:
	pass


func PauseAll() -> void:
	pass


func ResumeAll() -> void:
	pass


func SetVolume(_kind: String, _value: float) -> void:
	pass


func GetVolume(_kind: String) -> float:
	return 1.0


func SetMute(_kind: String, _muted: bool) -> void:
	pass


func IsMuted(_kind: String) -> bool:
	return false


func ToggleMute(_kind: String) -> bool:
	return false
