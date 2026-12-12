extends Node

## 音频域复核：世界退树后音乐/音效是否真的停。

var view: Node = null

func _ready() -> void:
	call_deferred("Run")

func Wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func Dump(tag: String) -> void:
	var _a = AudioMgr.Instance
	var _handles: Dictionary = _a.get("handles")
	var _playing := 0
	for _h in _handles.keys():
		if _a.IsHandlePlaying(int(_h)):
			_playing += 1
	print("A6 ", tag,
		" musicId=", _a.get("musicId"),
		" musicZone=", _a.get("musicZone"),
		" musicPlaying=", _a.IsMusicPlaying(),
		" zones=", _a.get("zoneStack"),
		" handles=", _handles.size(),
		" handlesPlaying=", _playing,
		" sampleInfo=", (_handles.values()[0] if not _handles.is_empty() else {}))

func Run() -> void:
	if not await Kernel.Boot():
		print("A6 boot FAIL")
		get_tree().quit(2)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < _deadline:
		if bool(view.get("loaded")): break
		await get_tree().process_frame
	await Wait(1.5)
	Dump("in-world")
	var _handle := AudioMgr.PlaySfx("sfxRain", {
		"loop": true, "volumeDb": -10.0, "channel": "rain",
		"position": Vector2(100, 100), "unitSize": 1.0, "maxDistance": 600.0, "falloffDb": 18.0,
	})
	print("A6 rain handle=", _handle, " playing=", AudioMgr.IsHandlePlaying(_handle))
	Dump("after-rain")
	view.queue_free()
	await Wait(1.2)
	Dump("after-exit")
	print("A6 done")
	get_tree().quit(0)
