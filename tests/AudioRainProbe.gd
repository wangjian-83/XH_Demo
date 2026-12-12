extends Node

## 雨声/空间音效探针：
## 1) 雨声用平面播放器 + 模块空间衰减：主角离雨区中心越远 volume_db 越低；
## 2) 任意 play_sfx 带 position 也遵循近大远小；不带 position 的 UI 音效不受影响；
## 3) 雨停渐隐、退树清理；
## 4) 实测 tick 每帧开销（含两帧节流）。

var view: Node = null
var frames := 0
var started := false


func _ready() -> void:
	if not await Kernel.Boot():
		print("[RAIN] FAIL boot")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if view.get("loaded") != true:
		if frames > 20000:
			print("[RAIN] FAIL world load timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func FlatDb(handle: int) -> float:
	var _svc: Object = AudioMgr.Instance as Object
	if _svc == null:
		return 999.0
	var _handles: Dictionary = _svc.get("_handles")
	if not _handles.has(handle):
		return 999.0
	var _info := _handles[handle] as Dictionary
	if int(_info.get("pool", -1)) != 0:
		return -999.0
	var _players := _svc.get("sfxPlayers") as Array
	return float((_players[int(_info.get("slot", -1))] as AudioStreamPlayer).volume_db)


func Run() -> void:
	await get_tree().create_timer(0.3).timeout
	view.get("_env").call("OnDebugWeather", "heavyRain")
	await get_tree().create_timer(0.5).timeout
	var _handle: int = int(view.get("_env").get("rainSfxHandle"))
	var _baseDb := FlatDb(_handle)
	var _hero = view.get("heroView").get("_heroToken")
	var _area: Dictionary = view.get("WeatherLayer").call("RainArea")
	var _center: Vector2 = _area["center"]
	var _radius := maxf(float(_area["radius"]), 1.0)
	var _saved: Vector2 = _hero.position
	# 主角站中心附近 → 音量应接近基准 -4
	_hero.position = _center
	await get_tree().create_timer(0.15).timeout
	var _nearDb := FlatDb(_handle)
	# 主角挪到雨区边缘 → 音量应明显降低
	_hero.position = _center + Vector2(_radius * 0.95, 0.0)
	await get_tree().create_timer(0.15).timeout
	var _edgeDb := FlatDb(_handle)
	_hero.position = _saved
	await get_tree().create_timer(0.15).timeout
	print("[RAIN] 雨声 中心=%.1fdB 边缘=%.1fdB 基准=%.1fdB radius=%.0f" % [_nearDb, _edgeDb, _baseDb, _radius])
	var _rainFalloff := _nearDb - _edgeDb > 8.0

	# 通用空间音效：同一条音效，近处 vs 远处
	var _hNear := AudioMgr.PlaySfx("sfxRain", {"loop": true, "volumeDb": -6.0, "channel": "tNear",
		"position": _saved + Vector2(10, 0), "unitSize": 1.0, "maxDistance": 1000.0, "falloffDb": 18.0})
	var _hFar := AudioMgr.PlaySfx("sfxRain", {"loop": true, "volumeDb": -6.0, "channel": "tFar",
		"position": _saved + Vector2(2000, 0), "unitSize": 1.0, "maxDistance": 1000.0, "falloffDb": 18.0})
	# UI 音效（无位置）不应被距离影响
	var _hUi := AudioMgr.PlaySfx("sfxRain", {"loop": true, "volumeDb": -6.0, "channel": "tUi"})
	await get_tree().create_timer(0.15).timeout
	var _nearGeneric := FlatDb(_hNear)
	var _farGeneric := FlatDb(_hFar)
	var _uiDb := FlatDb(_hUi)
	print("[RAIN] 通用 近=%.1fdB 远=%.1fdB UI=%.1fdB(应=-6)" % [_nearGeneric, _farGeneric, _uiDb])
	var _genericOk := _nearGeneric > _farGeneric + 8.0 and absf(_uiDb + 6.0) < 0.5
	AudioMgr.Stop(_hNear)
	AudioMgr.Stop(_hFar)
	AudioMgr.Stop(_hUi)

	# 性能：8 条空间音效，连续 tick 600 次测平均
	var _perfHandles: Array = []
	for _i in range(8):
		_perfHandles.append(AudioMgr.PlaySfx("sfxRain", {"loop": true, "volumeDb": -6.0,
			"channel": "perf_%d" % _i, "position": _saved + Vector2(_i * 100, 0)}))
	var _svc: Object = AudioMgr.Instance as Object
	var _t0 := Time.get_ticks_usec()
	for _i in range(600):
		AudioMgr.Instance.tick()
	var _avgUs := float(Time.get_ticks_usec() - _t0) / 600.0
	for _h in _perfHandles:
		AudioMgr.Stop(int(_h))
	print("[RAIN] tick 平均 %.3f µs/帧（8 条空间音效、两帧节流）" % _avgUs)

	# 雨停渐隐 + 退树清理
	view.get("_env").call("OnDebugWeather", "clear")
	await get_tree().create_timer(0.6).timeout
	var _handleAfter: int = int(view.get("_env").get("rainSfxHandle"))
	var _fading := (_svc.get("_handles") as Dictionary).has(_handle)
	await get_tree().create_timer(1.2).timeout
	var _stopped := not (_svc.get("_handles") as Dictionary).has(_handle)
	var _stopOk := _handleAfter == -1 and _fading and _stopped
	view.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	var _leftover := AudioMgr.SfxPlayingCount()
	print("[RAIN] 雨停 渐隐=%s 已停=%s 退树 sfx_count=%d" % [_fading, _stopped, _leftover])
	var _passed := _rainFalloff and _genericOk and _stopOk and _leftover == 0
	print("[RAIN] RESULT %s (雨声衰减=%s 通用衰减=%s 渐隐=%s 清理=%s)" % [
		"PASS" if _passed else "FAIL", _rainFalloff, _genericOk, _stopOk, _leftover == 0])
	get_tree().quit(0 if _passed else 1)
