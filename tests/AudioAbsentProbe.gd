extends Node

## 独立性检查：--disable-modules=audio 启动，AudioMgr 应退化为空执行块，调用一律无效返回、绝不报错。

func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		print("[AUDIO_ABSENT] FAIL boot")
		get_tree().quit(1)
		return
	var _active: Array = Kernel.ActiveModules()
	var _audioOff := not _active.has("audio")
	var _live: bool = AudioMgr.IsLive()
	var _sfx: int = AudioMgr.PlaySfx("uiClick")
	var _sfx3d: int = AudioMgr.PlaySfx3d("x", Vector2(10, 10))
	var _music: bool = AudioMgr.PlayMusic("town")
	var _video: Control = AudioMgr.PlayVideo("intro")
	AudioMgr.Pause(1)
	AudioMgr.Resume(1)
	AudioMgr.Stop(1)
	AudioMgr.PauseAll()
	AudioMgr.ResumeAll()
	AudioMgr.SetVolume("music", 0.5)
	var _volumeOk := AudioMgr.GetVolume("music") == 1.0
	var _othersAlive := _active.has("adventure") and _active.has("quest")
	print("[AUDIO_ABSENT] modules=%s" % str(_active))
	print("[AUDIO_ABSENT] audio_off=%s mgr_live=%s sfx=%d sfx3d=%d music=%s video=%s vol_ok=%s others=%s" % [
		_audioOff, _live, _sfx, _sfx3d, _music, _video == null, _volumeOk, _othersAlive])
	var _passed: bool = _audioOff and not _live and _sfx == -1 and _sfx3d == -1 and not _music and _video == null and _volumeOk and _othersAlive
	print("[AUDIO_ABSENT] %s" % ("PASS" if _passed else "FAIL"))
	get_tree().quit(0 if _passed else 1)
