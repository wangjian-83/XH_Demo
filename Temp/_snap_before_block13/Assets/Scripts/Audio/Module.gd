extends GameModule

## 音频模块：独立插座，零依赖，不读表、不碰存档、不碰场景树以外的任何东西。
## 任何地方一句话调用：AudioMgr.PlaySfx("uiClick")；模块没装载时 AudioMgr 走空执行块，调用点不用判空。
## 资源放在 Assets/Resources/Audio/（或 user://audio/，可热更）：同名 .ogg / .mp3 / .wav 自动找。
## 3D 音效的听者若用 FollowListener 绑了节点/Callable，这里每帧跟一下（没绑就零开销）。

const AUDIO_SERVICE_SCRIPT := preload("res://Assets/Scripts/Audio/AudioService.gd")
const AUDIO_MGR_SCRIPT := preload("res://Assets/Scripts/Audio/AudioMgr.gd")

var audio


func Setup() -> bool:
	audio = AUDIO_SERVICE_SCRIPT.new()
	if not audio.Setup(self):
		push_error("AudioService 初始化失败")
		audio = null
		return false
	RegisterService(ConstDefine.SERVICE_AUDIO, audio)
	AUDIO_MGR_SCRIPT.Bind(audio)
	return true


func _process(_delta: float) -> void:
	if audio == null:
		return
	var _perf: Variant = Kernel.Perf
	if _perf == null:
		audio.Tick()
		return
	var _started := Time.get_ticks_usec()
	audio.Tick()
	_perf.call("NoteSpan", "音频拍", Time.get_ticks_usec() - _started)


func Teardown() -> void:
	AUDIO_MGR_SCRIPT.Unbind(audio)
	if audio != null:
		audio.Destroy()
	audio = null
	super.Teardown()
