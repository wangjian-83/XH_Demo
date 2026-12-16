extends GameModule

## 音频模块，独立入口，不依赖别的模块，不读表，不碰存档，也不碰场景树以外的东西。
## 任何地方直接调 AudioMgr.PlaySfx("uiClick")。模块没装时 AudioMgr 走空实现，调用处不用判空。
## 资源放在 Assets/Resources/Audio/ (或 user 目录下的 audio, 可热更), 同名 .ogg / .mp3 / .wav 自动找.
## 3D 音效的听者若用 FollowListener 绑了节点或 Callable, 这里每帧跟一下 (没绑就零开销).

## 真实音频服务脚本, 装配时用它创建实例
const AUDIO_SERVICE_SCRIPT := preload("res://Assets/Scripts/Audio/AudioService.gd")
## 音频总入口脚本, 用于绑定和解绑真实服务
const AUDIO_MGR_SCRIPT := preload("res://Assets/Scripts/Audio/AudioMgr.gd")

## 当前装配的音频服务实例, 未初始化时为 null
var audio


## 模块装配入口, 创建音频服务并注册到内核, 同时绑定 AudioMgr
func Setup() -> bool:
	audio = AUDIO_SERVICE_SCRIPT.new()
	if not audio.Setup(self):
		push_error("AudioService 初始化失败")
		audio = null
		return false
	RegisterService(ConstDefine.SERVICE_AUDIO, audio)
	AUDIO_MGR_SCRIPT.Bind(audio)
	return true


## 每帧驱动音频服务, 先判空, 再计时记录性能
func _process(_delta: float) -> void:
	if audio == null:
		return
	## 读取性能统计对象, 便于记录本帧音频耗时
	var _perf: Variant = Kernel.Perf
	if _perf == null:
		audio.Tick()
		return
	## 记录调用 Tick 前的微秒时间戳
	var _started := Time.get_ticks_usec()
	audio.Tick()
	_perf.call("NoteSpan", "音频拍", Time.get_ticks_usec() - _started)


## 模块卸载, 解绑 AudioMgr, 销毁音频服务并清空引用
func Teardown() -> void:
	AUDIO_MGR_SCRIPT.Unbind(audio)
	if audio != null:
		audio.Destroy()
	audio = null
	super.Teardown()
