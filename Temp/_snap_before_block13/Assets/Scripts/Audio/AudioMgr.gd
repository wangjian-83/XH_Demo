class_name AudioMgr
extends RefCounted

## audio 模块固定入口：任何地方一句话调用，不需要 Kernel、不需要场景树、不需要节点引用。
## 模块没装载时挂的是空执行块：Instance 永不为 null，调用点拿到的永远是同方法集的对象。
##
## 用法（全部一行）：
##   AudioMgr.PlaySfx("uiClick")                                     # 音效，可同时叠多条
##   AudioMgr.PlaySfx("hit", {"volumeDb": -3.0, "pitch": 1.1})       # 带参数
##   AudioMgr.PlaySfx3d("footstep", Vector2(1200, 800))              # 3D 音效：远轻近响
##   AudioMgr.SetListener(hero.global_position)                       # 听者 = 主角位置
##   AudioMgr.FollowListener(hero)                                    # 听者自动跟随（传节点或返回坐标的 Callable）
##   AudioMgr.PlayMusic("townDay")                                   # 背景音乐（默认循环）
##   AudioMgr.PauseMusic() / ResumeMusic() / StopMusic(0.5)
##   AudioMgr.PlayVoice("npcHello")                                  # 语音（顶掉上一条）
##   AudioMgr.PlayVideo("intro", {"onFinished": onIntroDone})     # 全屏视频覆盖层
##   AudioMgr.SetVolume("music", 0.6) / SetMute("sfx", true)         # 0~1
##   AudioMgr.EnterZone("battle") / DisposeZone("battle")            # 音频域：进新域冻结上一域，回来原位续播
## id 也可以直接传文件路径（res:// / user://，或带扩展名的相对路径），不登记也能播。

const NULL_SERVICE := preload("res://Assets/Scripts/Audio/NullAudioService.gd")

static var Instance = null
static var live := false


static func _static_init() -> void:
	Instance = NULL_SERVICE.new()
	live = false


static func Bind(service) -> void:
	Instance = service
	live = true


static func Unbind(service) -> void:
	if Instance == service:
		Instance = NULL_SERVICE.new()
		live = false


static func IsLive() -> bool:
	return live


# ---------------------------------------------------------------- 音效

## 播放一条平面音效，返回句柄（可给 stop / pause / resume）；失败返回 -1。
## options: volume_db / pitch / loop / bus / channel（同 channel 的新音效顶掉旧的）/ onFinished: Callable
static func PlaySfx(key: String, options: Dictionary = {}) -> int:
	return int(Instance.PlaySfx(key, options))


## 播放 3D 音效：距离越远越轻，左右声像按听者位置自动算。pos 是世界像素坐标。
## options 额外支持：unitSize（多近开始衰减，默认 300px）/ maxDistance（多远听不到，默认 2000px）/
## attenuation（inverse / inverseSquare / logarithmic / none）/ panningStrength。
static func PlaySfx3d(key: String, pos: Vector2, options: Dictionary = {}) -> int:
	return int(Instance.PlaySfx3d(key, pos, options))


## 世界坐标用 Vector3 的场合（已经有了 3D 音效源节点时）。
static func PlaySfx3dWorld(key: String, pos: Vector3, options: Dictionary = {}) -> int:
	return int(Instance.PlaySfx3dWorld(key, pos, options))


## 句柄通用：停 / 暂停 / 继续 / 查询（平面与 3D 音效都认）。
static func Stop(handle: int) -> void:
	Instance.Stop(handle)


static func StopSfx(handle: int) -> void:
	Instance.Stop(handle)


## 淡出停止：seconds 秒内渐隐到静音再停（离开雨圈时用，避免声音突然断）。
static func StopFade(handle: int, seconds: float = 0.6) -> void:
	Instance.StopFade(handle, seconds)


## 运行中搬动 3D 音源位置（雨区中心移动时跟上）。
static func SetHandlePosition(handle: int, pos: Vector2) -> void:
	Instance.SetHandlePosition(handle, pos)


## 运行中改音量（淡出取消时恢复）。
static func SetHandleVolumeDb(handle: int, db: float) -> void:
	Instance.SetHandleVolumeDb(handle, db)


static func Pause(handle: int) -> void:
	Instance.Pause(handle)


static func Resume(handle: int) -> void:
	Instance.Resume(handle)


static func IsHandlePlaying(handle: int) -> bool:
	return bool(Instance.IsHandlePlaying(handle))


static func IsHandlePaused(handle: int) -> bool:
	return bool(Instance.IsHandlePaused(handle))


static func StopAllSfx() -> void:
	Instance.StopAllSfx()


static func SfxPlayingCount() -> int:
	return int(Instance.SfxPlayingCount())


# ---------------------------------------------------------------- 听者

## 听者位置（世界像素坐标）。3D 音效按它算距离与声像。
static func SetListener(pos: Vector2) -> void:
	Instance.SetListener(pos)


static func SetListenerWorld(pos: Vector3) -> void:
	Instance.SetListenerWorld(pos)


## 听者自动跟随：传 Node2D / Node3D / 返回坐标的 Callable；传 null 取消跟随。
static func FollowListener(source: Variant) -> void:
	Instance.FollowListener(source)


static func ListenerPosition() -> Vector3:
	return Instance.ListenerPosition()


static func HasListener() -> bool:
	return bool(Instance.HasListener())


# ---------------------------------------------------------------- 音乐

## 播放背景音乐（默认循环、默认淡入）；同 id 重复调用不重播（options.restart=true 可强制重来）。
static func PlayMusic(key: String, options: Dictionary = {}) -> bool:
	return bool(Instance.PlayMusic(key, options))


## fade < 0 用登记表里的默认淡出时长；0 = 立刻停。
static func StopMusic(fade: float = -1.0) -> void:
	Instance.StopMusic(fade)


static func PauseMusic() -> void:
	Instance.PauseMusic()


static func ResumeMusic() -> void:
	Instance.ResumeMusic()


static func IsMusicPaused() -> bool:
	return bool(Instance.IsMusicPaused())


static func MusicId() -> String:
	return str(Instance.MusicId())


static func IsMusicPlaying() -> bool:
	return bool(Instance.IsMusicPlaying())


# ---------------------------------------------------------------- 语音

## 语音单通道：播放新的一条会顶掉正在播的那条。
static func PlayVoice(key: String, options: Dictionary = {}) -> bool:
	return bool(Instance.PlayVoice(key, options))


static func PauseVoice() -> void:
	Instance.PauseVoice()


static func ResumeVoice() -> void:
	Instance.ResumeVoice()


static func IsVoicePlaying() -> bool:
	return bool(Instance.IsVoicePlaying())


static func StopVoice() -> void:
	Instance.StopVoice()


# ---------------------------------------------------------------- 视频

## 播放视频：默认建一个全屏覆盖层（CanvasLayer），播完自动销毁。
## 返回覆盖层根节点；桌面只认 .ogv，mp4 只在抖音端可播（失败返回 null）。
static func PlayVideo(key: String, options: Dictionary = {}) -> Control:
	return Instance.PlayVideo(key, options) as Control


static func PauseVideo() -> void:
	Instance.PauseVideo()


static func ResumeVideo() -> void:
	Instance.ResumeVideo()


static func IsVideoPaused() -> bool:
	return bool(Instance.IsVideoPaused())


static func StopVideo() -> void:
	Instance.StopVideo()


static func IsVideoPlaying() -> bool:
	return bool(Instance.IsVideoPlaying())


static func CurrentVideoId() -> String:
	return str(Instance.CurrentVideoId())


# ---------------------------------------------------------------- 音频域

## 当前前台域；没有域时返回 "global"。
static func CurrentZone() -> String:
	return str(Instance.CurrentZone())


## 进入一个域（世界/战斗/室内…）：上一个前台域的音乐、循环音效、语音冻结并记位置，
## 本域上次的快照恢复。由场景生命周期调用，音频服务不认识任何具体场景。
static func EnterZone(id: String) -> void:
	Instance.EnterZone(StringName(id))


## 退出并销毁一个域：该域的媒体全部停掉、快照作废；若它在前台，恢复下面那一域。
static func DisposeZone(id: String) -> void:
	Instance.DisposeZone(StringName(id))


## 场景整体退出：所有域一起销毁（世界退树时用），global 声音不受影响。
static func ResetZones() -> void:
	Instance.ResetZones()


# ---------------------------------------------------------------- 全局

## 一把暂停 / 继续：音效、音乐、语音、视频全算（游戏暂停、看广告、切后台时用）。
static func PauseAll() -> void:
	Instance.PauseAll()


static func ResumeAll() -> void:
	Instance.ResumeAll()


## kind: master / music / sfx / voice / video（也认 bgm / se / sound 等别名）。
static func SetVolume(kind: String, value: float) -> void:
	Instance.SetVolume(kind, value)


static func GetVolume(kind: String) -> float:
	return float(Instance.GetVolume(kind))


static func SetMute(kind: String, muted: bool) -> void:
	Instance.SetMute(kind, muted)


static func IsMuted(kind: String) -> bool:
	return bool(Instance.IsMuted(kind))


static func ToggleMute(kind: String) -> bool:
	return bool(Instance.ToggleMute(kind))
