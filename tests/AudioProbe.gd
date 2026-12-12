extends Node

## audio 模块探针：验证一句话调用、多路并发、3D 距离衰减、暂停/继续/停止、音乐切换、音量与静音。
## 音频资源在运行时现造（写 WAV 到 user://audio/），不依赖美术素材。

const TONE_RATE := 22050
const AUDIO_SERVICE_SCRIPT := preload("res://Assets/Scripts/Audio/AudioService.gd")
const NULL_AUDIO_SERVICE_SCRIPT := preload("res://Assets/Scripts/Audio/NullAudioService.gd")

var passed := 0
var failed := 0


func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		print("[AUDIO] boot FAIL")
		get_tree().quit(1)
		return
	MakeTone("probeBeep", 0.30, 440.0)
	MakeTone("probeMusicA", 0.60, 220.0)
	MakeTone("probeMusicB", 0.60, 330.0)
	MakeTone("probeVoice", 0.25, 880.0)
	Expect(AudioMgr.IsLive(), "模块已装载、AudioMgr 已绑定")
	await TestFlatSfx()
	await TestConcurrency()
	await TestPauseResume()
	await Test3d()
	await TestMusic()
	await TestVoice()
	await TestVolumeMute()
	TestVideoReject()
	TestNullService()
	print("[AUDIO] RESULT passed=%d failed=%d" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


# ---------------------------------------------------------------- 用例

func TestFlatSfx() -> void:
	var _handle := AudioMgr.PlaySfx("probeBeep")
	Expect(_handle > 0, "play_sfx 返回有效句柄")
	Expect(AudioMgr.IsHandlePlaying(_handle), "音效开始播放")
	await Wait(0.6)
	Expect(not AudioMgr.IsHandlePlaying(_handle), "非循环音效播完自动结束")
	var _missing := AudioMgr.PlaySfx("不存在的音频")
	Expect(_missing == -1, "找不到资源返回 -1 不崩")


func TestConcurrency() -> void:
	var _a := AudioMgr.PlaySfx("probeBeep")
	var _b := AudioMgr.PlaySfx("probeBeep", {"pitch": 1.5})
	var _c := AudioMgr.PlaySfx("probeBeep", {"volumeDb": -6.0})
	Expect(_a > 0 and _b > 0 and _c > 0, "多条音效同时拿到句柄")
	Expect(AudioMgr.SfxPlayingCount() >= 3, "多路音效并发播放（count=%d）" % AudioMgr.SfxPlayingCount())
	var _channel1 := AudioMgr.PlaySfx("probeBeep", {"channel": "footstep"})
	var _channel2 := AudioMgr.PlaySfx("probeBeep", {"channel": "footstep"})
	Expect(_channel1 > 0 and _channel2 > 0, "同 channel 再播成功")
	Expect(not AudioMgr.IsHandlePlaying(_channel1), "同 channel 旧音效被顶掉")
	Expect(AudioMgr.IsHandlePlaying(_channel2), "同 channel 新音效在播")
	AudioMgr.StopAllSfx()
	Expect(AudioMgr.SfxPlayingCount() == 0, "stop_all_sfx 清空")
	await Wait(0.1)


func TestPauseResume() -> void:
	var _handle := AudioMgr.PlaySfx("probeBeep", {"loop": true})
	Expect(AudioMgr.IsHandlePlaying(_handle), "循环音效在播")
	AudioMgr.Pause(_handle)
	Expect(AudioMgr.IsHandlePaused(_handle), "音效已暂停")
	Expect(not AudioMgr.IsHandlePlaying(_handle), "暂停中不算 playing")
	await Wait(0.2)
	AudioMgr.Resume(_handle)
	Expect(AudioMgr.IsHandlePlaying(_handle), "继续后重新在播")
	Expect(not AudioMgr.IsHandlePaused(_handle), "继续后不在暂停态")
	AudioMgr.Stop(_handle)
	Expect(not AudioMgr.IsHandlePlaying(_handle), "stop 后停止")
	Expect(AudioMgr.PlaySfx("probeBeep", {"channel": "ch"}) > 0, "channel 用例铺垫")
	AudioMgr.StopAllSfx()


func Test3d() -> void:
	Expect(not AudioMgr.HasListener(), "初始无听者")
	AudioMgr.SetListener(Vector2(1000, 1000))
	Expect(AudioMgr.HasListener(), "set_listener 建好听者")
	Expect(AudioMgr.ListenerPosition() == Vector3(1000, 1000, 0), "听者位置正确")
	var _far := AudioMgr.PlaySfx3d("probeBeep", Vector2(9000, 9000))
	var _near := AudioMgr.PlaySfx3d("probeBeep", Vector2(1050, 1000))
	Expect(_far > 0 and _near > 0, "3D 音效远近两条都能播")
	var _farPlayer := Find3dPlayer(_far)
	var _nearPlayer := Find3dPlayer(_near)
	Expect(_farPlayer != null and _nearPlayer != null, "3D 播放器可定位")
	if _farPlayer != null and _nearPlayer != null:
		var _farDist: float = _farPlayer.global_position.distance_to(AudioMgr.ListenerPosition())
		var _nearDist: float = _nearPlayer.global_position.distance_to(AudioMgr.ListenerPosition())
		Expect(_farDist > _nearDist, "3D 源位置设置正确（远=%d 近=%d）" % [int(_farDist), int(_nearDist)])
		Expect(_farPlayer.attenuation_model == AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE, "默认反比衰减模型")
		Expect(_farPlayer.UnitSize > 0.0 and _farPlayer.max_distance > _farPlayer.UnitSize, "距离参数有效")
		Expect(is_equal_approx(_farPlayer.panning_strength, AUDIO_SERVICE_SCRIPT.DEFAULT_PAN), "声像强度默认值生效")
		Expect(_farDist > _farPlayer.max_distance * 0.5, "远端超出半程（引擎按此调低音量）")
	AudioMgr.Pause(_near)
	Expect(AudioMgr.IsHandlePaused(_near), "3D 音效可暂停")
	AudioMgr.Resume(_near)
	Expect(AudioMgr.IsHandlePlaying(_near), "3D 音效可继续")
	AudioMgr.StopAllSfx()
	var _followed := {"pos": Vector2(300, 400)}
	AudioMgr.FollowListener(func() -> Vector2: return _followed["pos"])
	await Wait(0.05)
	Expect(AudioMgr.ListenerPosition() == Vector3(300, 400, 0), "follow_listener 按 Callable 更新")
	_followed["pos"] = Vector2(-50, 60)
	await Wait(0.05)
	Expect(AudioMgr.ListenerPosition() == Vector3(-50, 60, 0), "跟随源变化后听者跟着动")
	AudioMgr.FollowListener(null)


func TestMusic() -> void:
	Expect(AudioMgr.PlayMusic("probeMusicA", {"fadeIn": 0.0}), "音乐开播")
	Expect(AudioMgr.MusicId() == "probeMusicA", "music_id 正确")
	Expect(AudioMgr.IsMusicPlaying(), "音乐在播")
	Expect(AudioMgr.PlayMusic("probeMusicA"), "同 id 重复调用不重播（返回 true）")
	AudioMgr.PauseMusic()
	Expect(AudioMgr.IsMusicPaused(), "音乐暂停")
	AudioMgr.ResumeMusic()
	Expect(AudioMgr.IsMusicPlaying(), "音乐继续")
	Expect(AudioMgr.PlayMusic("probeMusicB", {"fadeIn": 0.1}), "切换另一首")
	Expect(AudioMgr.MusicId() == "probeMusicB", "music_id 切到新曲")
	await Wait(0.3)
	AudioMgr.StopMusic(0.0)
	Expect(not AudioMgr.IsMusicPlaying(), "音乐停止")
	Expect(AudioMgr.MusicId() == "", "停止后 music_id 清空")


func TestVoice() -> void:
	Expect(AudioMgr.PlayVoice("probeVoice"), "语音开播")
	Expect(AudioMgr.IsVoicePlaying(), "语音在播")
	AudioMgr.PauseVoice()
	Expect(not AudioMgr.IsVoicePlaying(), "语音暂停")
	AudioMgr.ResumeVoice()
	Expect(AudioMgr.IsVoicePlaying(), "语音继续")
	AudioMgr.StopVoice()
	Expect(not AudioMgr.IsVoicePlaying(), "语音停止")


func TestVolumeMute() -> void:
	AudioMgr.SetVolume("music", 0.5)
	Expect(absf(AudioMgr.GetVolume("music") - 0.5) < 0.02, "音乐音量可设 0.5（实际 %.2f）" % AudioMgr.GetVolume("music"))
	AudioMgr.SetVolume("sfx", 0.25)
	Expect(absf(AudioMgr.GetVolume("sfx") - 0.25) < 0.02, "音效音量可设 0.25（实际 %.2f）" % AudioMgr.GetVolume("sfx"))
	AudioMgr.SetMute("voice", true)
	Expect(AudioMgr.IsMuted("voice"), "语音总线静音")
	Expect(AudioMgr.ToggleMute("voice") == false, "toggle 后取消静音")
	Expect(not AudioMgr.IsMuted("voice"), "语音总线恢复")
	AudioMgr.SetVolume("music", 1.0)
	AudioMgr.SetVolume("sfx", 1.0)
	var _playing := AudioMgr.PlaySfx("probeBeep", {"loop": true})
	AudioMgr.PauseAll()
	Expect(AudioMgr.IsHandlePaused(_playing), "pause_all 连音效一起暂停")
	AudioMgr.ResumeAll()
	Expect(AudioMgr.IsHandlePlaying(_playing), "resume_all 全部恢复")
	AudioMgr.StopAllSfx()


func TestVideoReject() -> void:
	var _result: Variant = AudioMgr.PlayVideo("res://不存在的视频.mp4")
	Expect(_result == null, "缺文件返回 null 不崩")
	Expect(not AudioMgr.IsVideoPlaying(), "视频状态未挂")


func TestNullService() -> void:
	var _nullSvc = NULL_AUDIO_SERVICE_SCRIPT.new()
	Expect(_nullSvc.PlaySfx("x") == -1, "空执行块 play_sfx = -1")
	Expect(_nullSvc.PlaySfx3d("x", Vector2.ZERO) == -1, "空执行块 3D = -1")
	Expect(_nullSvc.PlayMusic("x") == false, "空执行块音乐 = false")
	Expect(_nullSvc.PlayVideo("x") == null, "空执行块视频 = null")
	_nullSvc.SetVolume("music", 0.3)
	Expect(_nullSvc.GetVolume("music") == 1.0, "空执行块音量是常量")


# ---------------------------------------------------------------- 工具

func MakeTone(name: String, seconds: float, freq: float) -> void:
	var _frames := int(TONE_RATE * seconds)
	var _bytes := PackedByteArray()
	_bytes.resize(_frames * 2)
	for _i in range(_frames):
		var _value := int(sin(TAU * freq * float(_i) / float(TONE_RATE)) * 9000.0)
		_bytes.encode_s16(_i * 2, _value)
	var _stream := AudioStreamWAV.new()
	_stream.format = AudioStreamWAV.FORMAT_16_BITS
	_stream.mix_rate = TONE_RATE
	_stream.stereo = false
	_stream.data = _bytes
	var _dir := "user://audio"
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(_dir)):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir))
	_stream.save_to_wav("user://audio/%s.wav" % name)


func Find3dPlayer(handle: int) -> AudioStreamPlayer3D:
	var _service: Object = AudioMgr.Instance as Object
	if _service == null:
		return null
	var _handles: Variant = _service.get("_handles")
	if not (_handles is Dictionary):
		return null
	var _info: Variant = (_handles as Dictionary).get(handle, null)
	if not (_info is Dictionary):
		return null
	var _pool := int((_info as Dictionary).get("pool", -1))
	var _slot := int((_info as Dictionary).get("slot", -1))
	if _pool != 1 or _slot < 0:
		return null
	var _players: Variant = _service.get("sfx3dPlayers")
	if not (_players is Array):
		return null
	var _list := _players as Array
	if _slot >= _list.size():
		return null
	return _list[_slot] as AudioStreamPlayer3D


func Expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
		print("[AUDIO] PASS  ", label)
	else:
		failed += 1
		print("[AUDIO] FAIL  ", label)


func Wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
