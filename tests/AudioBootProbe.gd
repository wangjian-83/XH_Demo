extends Node

## 启动检查：audio 真的经插座装载、注册了服务、AudioMgr 绑定，且一句话调用生效。

func _ready() -> void:
	var _ok: bool = await Kernel.Boot()
	if not _ok:
		print("[AUDIO_BOOT] FAIL boot")
		get_tree().quit(1)
		return
	var _active: Array = Kernel.ActiveModules()
	var _hasModule := _active.has("audio")
	var _node: Node = Kernel.GetModule("audio")
	var _service: Variant = Kernel.GetService(ConstDefine.SERVICE_AUDIO)
	var _live: bool = AudioMgr.IsLive()
	var _handle: int = AudioMgr.PlaySfx("res://不存在的音效.ogg")
	var _missingOk := _handle == -1
	print("[AUDIO_BOOT] modules=%s" % str(_active))
	print("[AUDIO_BOOT] loaded=%s node=%s service=%s mgr_live=%s missing_ok=%s" % [
		_hasModule, _node != null, _service != null, _live, _missingOk])
	var _passed: bool = _hasModule and _node != null and _service != null and _live and _missingOk
	print("[AUDIO_BOOT] %s" % ("PASS" if _passed else "FAIL"))
	get_tree().quit(0 if _passed else 1)
