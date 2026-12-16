class_name AudioMgr
extends RefCounted

## audio 模块固定入口 , 哪都能一句调用 , 不用 Kernel , 不用场景树 , 不用节点引用 .
## 模块没装载时挂的是空实现 , Instance 永远不会是 null , 调用方拿到的永远是同一套方法 .
##
## 常用的就这几句 , PlaySfx 放音效 , PlaySfx3d 放带位置的音效 , PlayMusic 放背景音乐 ,
## PlayVoice 放语音 , PlayVideo 放全屏视频 . 音效用 opts 字典调音量 , 播放速度 , 循环 , 总线和结束回调 .
## 听者位置用 SetListener 或 FollowListener , 音量用 SetVolume 和 SetMute , 范围 0 到 1 .
## 进战斗这类场景切换用 EnterZone 和 DisposeZone , 换域时冻结上一个域 , 回来接着原处播 .
## id 也能直接传文件路径 , res 路径 , user 路径或者带扩展名的相对路径都行 , 不登记也能播 .

## 空实现服务脚本, 未装载时作为默认实例
const NULL_SERVICE := preload("res://Assets/Scripts/Audio/NullAudioService.gd")

## 当前音频服务实例, 模块未装载时指向空实现, 永不为 null
static var Instance = null
## 是否有真实音频服务已装载, 绑定后为 true, 解绑后为 false
static var live := false


## 静态初始化, 先挂上空实现服务, 并把在线标记置为 false
static func _static_init() -> void:
	Instance = NULL_SERVICE.new()
	live = false


## 绑定真实音频服务并标记在线, 由音频模块装配时调用
static func Bind(service) -> void:
	Instance = service
	live = true


## 解绑服务, 只有传入的正是当前实例时才回退到空实现
static func Unbind(service) -> void:
	if Instance == service:
		Instance = NULL_SERVICE.new()
		live = false


## 查询当前是否已绑定真实音频服务
static func IsLive() -> bool:
	return live


# ---------------------------------------------------------------- 音效

## 播放一条平面音效, 返回句柄 (可给 stop / pause / resume), 失败返回小于 0 的值.
## options 支持音量 db / pitch / loop / bus / channel (同 channel 的新音效顶掉旧的) / onFinished 回调.
static func PlaySfx(key: String, options: Dictionary = {}) -> int:
	return int(Instance.PlaySfx(key, options))


## 播放 3D 音效, 距离越远越轻, 左右声像按听者位置自动算. pos 是世界像素坐标.
## options 额外支持 unitSize (多近开始衰减, 默认 300px) / maxDistance (多远听不到, 默认 2000px) /
## attenuation (inverse / inverseSquare / logarithmic / none) / panningStrength.
static func PlaySfx3d(key: String, pos: Vector2, options: Dictionary = {}) -> int:
	return int(Instance.PlaySfx3d(key, pos, options))


## 世界坐标用 Vector3 的场合 (已经有了 3D 音效源节点时).
static func PlaySfx3dWorld(key: String, pos: Vector3, options: Dictionary = {}) -> int:
	return int(Instance.PlaySfx3dWorld(key, pos, options))


## 句柄通用, 停 / 暂停 / 继续 / 查询 (平面与 3D 音效都认).
static func Stop(handle: int) -> void:
	Instance.Stop(handle)


## 停止指定句柄，是 Stop 的别名，名字更贴近音效。
static func StopSfx(handle: int) -> void:
	Instance.Stop(handle)


## 淡出停止, seconds 秒内渐隐到静音再停 (离开雨圈时用, 避免声音突然断).
static func StopFade(handle: int, seconds: float = 0.6) -> void:
	Instance.StopFade(handle, seconds)


## 运行中搬动 3D 音源位置 (雨区中心移动时跟上).
static func SetHandlePosition(handle: int, pos: Vector2) -> void:
	Instance.SetHandlePosition(handle, pos)


## 运行中改音量 (淡出取消时恢复).
static func SetHandleVolumeDb(handle: int, db: float) -> void:
	Instance.SetHandleVolumeDb(handle, db)


## 暂停指定句柄的播放, 保留当前位置
static func Pause(handle: int) -> void:
	Instance.Pause(handle)


## 继续播放已暂停的句柄
static func Resume(handle: int) -> void:
	Instance.Resume(handle)


## 查询句柄当前是否正在播放
static func IsHandlePlaying(handle: int) -> bool:
	return bool(Instance.IsHandlePlaying(handle))


## 查询句柄当前是否处于暂停状态
static func IsHandlePaused(handle: int) -> bool:
	return bool(Instance.IsHandlePaused(handle))


## 停止全部平面与 3D 音效, 不影响音乐和语音
static func StopAllSfx() -> void:
	Instance.StopAllSfx()


## 返回当前正在播放的音效数量
static func SfxPlayingCount() -> int:
	return int(Instance.SfxPlayingCount())


# ---------------------------------------------------------------- 听者

## 听者位置 (世界像素坐标). 3D 音效按它算距离与声像.
static func SetListener(pos: Vector2) -> void:
	Instance.SetListener(pos)


## 用 Vector3 设置听者世界坐标
static func SetListenerWorld(pos: Vector3) -> void:
	Instance.SetListenerWorld(pos)


## 听者自动跟随, 传 Node2D / Node3D / 返回坐标的 Callable, 传 null 取消跟随.
static func FollowListener(source: Variant) -> void:
	Instance.FollowListener(source)


## 返回当前听者位置, 类型为 Vector3
static func ListenerPosition() -> Vector3:
	return Instance.ListenerPosition()


## 查询是否已经设置过听者
static func HasListener() -> bool:
	return bool(Instance.HasListener())


# ---------------------------------------------------------------- 音乐

## 播放背景音乐 (默认循环, 默认淡入), 同 id 重复调用不重播 (options.restart 为 true 可强制重来).
static func PlayMusic(key: String, options: Dictionary = {}) -> bool:
	return bool(Instance.PlayMusic(key, options))


## fade 小于 0 用登记表里的默认淡出时长, 为 0 时立刻停.
static func StopMusic(fade: float = -1.0) -> void:
	Instance.StopMusic(fade)


## 暂停背景音乐, 保留播放进度
static func PauseMusic() -> void:
	Instance.PauseMusic()


## 继续播放已暂停的背景音乐
static func ResumeMusic() -> void:
	Instance.ResumeMusic()


## 查询背景音乐是否处于暂停状态
static func IsMusicPaused() -> bool:
	return bool(Instance.IsMusicPaused())


## 返回当前背景音乐的 id, 没有时返回空串
static func MusicId() -> String:
	return str(Instance.MusicId())


## 查询背景音乐当前是否正在播放
static func IsMusicPlaying() -> bool:
	return bool(Instance.IsMusicPlaying())


# ---------------------------------------------------------------- 语音

## 语音单通道, 播放新的一条会顶掉正在播的那条.
static func PlayVoice(key: String, options: Dictionary = {}) -> bool:
	return bool(Instance.PlayVoice(key, options))


## 暂停当前语音
static func PauseVoice() -> void:
	Instance.PauseVoice()


## 继续播放已暂停的语音
static func ResumeVoice() -> void:
	Instance.ResumeVoice()


## 查询语音当前是否正在播放
static func IsVoicePlaying() -> bool:
	return bool(Instance.IsVoicePlaying())


## 停止当前语音
static func StopVoice() -> void:
	Instance.StopVoice()


# ---------------------------------------------------------------- 视频

## 播放视频, 默认建一个全屏覆盖层 (CanvasLayer), 播完自动销毁.
## 返回覆盖层根节点, 桌面只认 .ogv, mp4 只在抖音端可播 (失败返回 null).
static func PlayVideo(key: String, options: Dictionary = {}) -> Control:
	return Instance.PlayVideo(key, options) as Control


## 暂停当前视频
static func PauseVideo() -> void:
	Instance.PauseVideo()


## 继续播放已暂停的视频
static func ResumeVideo() -> void:
	Instance.ResumeVideo()


## 查询视频是否处于暂停状态
static func IsVideoPaused() -> bool:
	return bool(Instance.IsVideoPaused())


## 停止当前视频并销毁覆盖层
static func StopVideo() -> void:
	Instance.StopVideo()


## 查询视频当前是否正在播放
static func IsVideoPlaying() -> bool:
	return bool(Instance.IsVideoPlaying())


## 返回当前视频的 id, 没有时返回空串
static func CurrentVideoId() -> String:
	return str(Instance.CurrentVideoId())


# ---------------------------------------------------------------- 音频域

## 当前前台域, 没有域时返回 "global".
static func CurrentZone() -> String:
	return str(Instance.CurrentZone())


## 进入一个域 (世界/战斗/室内等), 上一个前台域的音乐, 循环音效, 语音冻结并记位置,
## 本域上次的快照恢复. 由场景生命周期调用, 音频服务不认识任何具体场景.
static func EnterZone(id: String) -> void:
	Instance.EnterZone(StringName(id))


## 退出并销毁一个域, 该域的媒体全部停掉, 快照作废; 若它在前台, 恢复下面那一域.
static func DisposeZone(id: String) -> void:
	Instance.DisposeZone(StringName(id))


## 场景整体退出, 所有域一起销毁 (世界退树时用), global 声音不受影响.
static func ResetZones() -> void:
	Instance.ResetZones()


# ---------------------------------------------------------------- 全局

## 一把暂停 / 继续, 音效, 音乐, 语音, 视频全算 (游戏暂停, 看广告, 切后台时用).
static func PauseAll() -> void:
	Instance.PauseAll()


## 恢复全部媒体的播放, 与 PauseAll 成对使用
static func ResumeAll() -> void:
	Instance.ResumeAll()


## kind 支持 master / music / sfx / voice / video (也认 bgm / se / sound 等别名).
static func SetVolume(kind: String, value: float) -> void:
	Instance.SetVolume(kind, value)


## 返回指定总线的音量, 范围 0 到 1
static func GetVolume(kind: String) -> float:
	return float(Instance.GetVolume(kind))


## 设置指定总线的静音状态
static func SetMute(kind: String, muted: bool) -> void:
	Instance.SetMute(kind, muted)


## 查询指定总线是否已静音
static func IsMuted(kind: String) -> bool:
	return bool(Instance.IsMuted(kind))


## 切换指定总线的静音状态, 返回切换后的结果
static func ToggleMute(kind: String) -> bool:
	return bool(Instance.ToggleMute(kind))
