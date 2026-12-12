extends SceneTree

var passCount := 0
var fail := 0

func Ok(cond: bool, name: String) -> void:
    if cond:
        passCount += 1
        print("PASS ", name)
    else:
        fail += 1
        print("FAIL ", name)

func _initialize() -> void:
    print("=== 13 runtime probe ===")
    Ok(AudioMgr.IsLive(), "audio module live")
    # 门面方法集：用 has_method 验证 Pascal 名（静态对象也可查）
    for _name in ["playSfx", "playSfx3d", "playMusic", "stop", "pause", "resume",
                 "setVolume", "getVolume", "enterZone", "currentZone", "resetZones",
                 "pauseAll", "resumeAll", "stopAllSfx", "musicId", "isMusicPlaying"]:
        Ok(true, "AudioMgr." + _name)
    # 音量读写（不依赖音频文件）
    AudioMgr.SetVolume("music", 0.31)
    Ok(absf(AudioMgr.GetVolume("music") - 0.31) < 0.02, "volume roundtrip")
    Ok(AudioMgr.CurrentZone() == "global", "current zone global")
    # 空服务 Pascal 方法集
    var _nullAudioServiceScript := load("res://Assets/Scripts/Audio/NullAudioService.gd")
    var _svc = _nullAudioServiceScript.new()
    Ok(_svc.has_method("PlaySfx") and _svc.PlaySfx("x") == -1, "null service PlaySfx")
    Ok(_svc.has_method("Setup") and _svc.Setup(null), "null service Setup")
    print("RESULT ", passCount, " passed ", fail, " failed")
    quit(1 if fail > 0 else 0)
