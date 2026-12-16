extends Node

## 音频域探针（临时，跑完即删）：世界域里放 BGM + 循环音效 + 全局音效，
## 进战斗域 → 世界媒体冻结（音乐停，循环音效暂停），全局音效照响；
## 战斗里播战斗音效；销毁战斗域 → 世界音乐/循环音效复位续播，战斗音效停掉；
## 再进再出一次验证可重复；reset_zones 全清但 global 不动。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/AudioZoneProbe.tscn

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	if not await Kernel.Boot():
		print("AZP boot failed")
		get_tree().quit(1)
		return
	Check(AudioMgr.IsLive(), "音频模块已装载")

	AudioMgr.EnterZone(ConstDefine.AUDIO_ZONE_WORLD)
	Check(AudioMgr.CurrentZone() == ConstDefine.AUDIO_ZONE_WORLD, "前台域 = world")
	var _musicOk := AudioMgr.PlayMusic("bgmDaoshu", {"fadeIn": 0.0})
	Check(_musicOk and AudioMgr.MusicId() == "bgmDaoshu", "世界 BGM 已开播")
	var _rainHandle := AudioMgr.PlaySfx("sfxRain", {"loop": true})
	var _globalHandle := AudioMgr.PlaySfx("sfxRain", {"loop": true, "zone": "global"})
	Check(AudioMgr.IsHandlePlaying(_rainHandle), "世界循环音效在播")
	Check(AudioMgr.IsHandlePlaying(_globalHandle), "全局音效在播")

	# —— 进战斗：世界冻结，global 不动 ——
	AudioMgr.EnterZone(ConstDefine.AUDIO_ZONE_BATTLE)
	Check(AudioMgr.CurrentZone() == ConstDefine.AUDIO_ZONE_BATTLE, "前台域 = battle")
	Check(AudioMgr.MusicId() == "", "进战斗 → 世界 BGM 停住（等回来续播）")
	Check(not AudioMgr.IsMusicPlaying(), "进战斗 → 没有音乐在播")
	Check(AudioMgr.IsHandlePaused(_rainHandle) and not AudioMgr.IsHandlePlaying(_rainHandle),
		"进战斗 → 世界循环音效暂停（记位置）")
	Check(AudioMgr.IsHandlePlaying(_globalHandle), "进战斗 → 全局音效不受影响")
	var _battleHandle := AudioMgr.PlaySfx("sfxRain", {"loop": true})
	Check(AudioMgr.IsHandlePlaying(_battleHandle), "战斗里播的音效正常出声")

	# —— 打完回世界：世界复位续播，战斗音效收掉 ——
	AudioMgr.DisposeZone(ConstDefine.AUDIO_ZONE_BATTLE)
	Check(AudioMgr.CurrentZone() == ConstDefine.AUDIO_ZONE_WORLD, "销毁战斗域 → 前台回到 world")
	Check(AudioMgr.MusicId() == "bgmDaoshu" and AudioMgr.IsMusicPlaying(),
		"回世界 → BGM 按原位续播")
	Check(AudioMgr.IsHandlePlaying(_rainHandle), "回世界 → 循环音效续播")
	Check(not AudioMgr.IsHandlePlaying(_battleHandle), "战斗音效随战斗域销毁")
	Check(AudioMgr.IsHandlePlaying(_globalHandle), "全局音效一直在播")

	# —— 再进再出一次：快照机制可重复 ——
	AudioMgr.EnterZone(ConstDefine.AUDIO_ZONE_BATTLE)
	Check(AudioMgr.MusicId() == "", "第二次进战斗 → BGM 再停")
	AudioMgr.DisposeZone(ConstDefine.AUDIO_ZONE_BATTLE)
	Check(AudioMgr.MusicId() == "bgmDaoshu" and AudioMgr.IsMusicPlaying(),
		"第二次回世界 → BGM 仍能续播")

	# —— 世界退树：reset_zones 全清，global 保留 ——
	AudioMgr.ResetZones()
	Check(AudioMgr.MusicId() == "" and not AudioMgr.IsMusicPlaying(), "reset_zones → 音乐清空")
	Check(not AudioMgr.IsHandlePlaying(_rainHandle) and not AudioMgr.IsHandlePlaying(_rainHandle),
		"reset_zones → 世界循环音效清空")
	Check(AudioMgr.IsHandlePlaying(_globalHandle), "reset_zones → 全局音效保留")
	AudioMgr.Stop(_globalHandle)
	Finish()


func Check(ok: bool, text: String) -> void:
	if ok:
		passCount += 1
		print("PASS ", text)
	else:
		fail += 1
		print("FAIL ", text)


func Finish() -> void:
	print("AUDIO_ZONE_PROBE done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)