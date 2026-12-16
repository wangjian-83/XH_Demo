extends Node

## 真实世界接线探针（临时，跑完即删）：
##  1) 世界装载完成后进 world 音频域，BGM 开播（默认曲）；
##  2) 触发战斗开始 → 世界 BGM 停住，战斗 BGM（bgm_battle）开播，前台域 = battle；
##  3) 结算结果出来（BATTLE_FINISHED）→ 战斗 BGM 继续放，不提前切；
##  4) 界面真正关闭（BATTLE_CLOSED）→ 战斗 BGM 收掉，世界 BGM 原位续播，前台域回 world。
## 战斗用世界战斗桥的真实入口（_on_battle_started / _on_battle_finished），
## 不拉战斗服务，只验音频接线。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/WorldBattleAudioProbe.tscn

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/worldBattleAudioProbeSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "worldBattleAudioProbeSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		print("WBAP boot failed")
		get_tree().quit(1)
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _world := (load("res://Assets/Scene/World/WorldView.tscn") as PackedScene).instantiate()
	_host.add_child(_world)
	var _deadline := Time.get_ticks_msec() + 120000
	while not bool(_world.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if not bool(_world.get("loaded")):
		print("WBAP world not loaded")
		get_tree().quit(1)
		return
	var _bgmDeadline := Time.get_ticks_msec() + 15000
	while AudioMgr.MusicId() != ConstDefine.MUSIC_WORLD_DEFAULT and Time.get_ticks_msec() < _bgmDeadline:
		await get_tree().process_frame
	Check(AudioMgr.CurrentZone() == ConstDefine.AUDIO_ZONE_WORLD, "进世界 → 前台域 = world")
	Check(AudioMgr.MusicId() == ConstDefine.MUSIC_WORLD_DEFAULT and AudioMgr.IsMusicPlaying(),
		"世界 BGM 已开播（%s）" % AudioMgr.MusicId())
	var _env = _world.get("_env")
	Check(_env != null and _env.MusicLayer != null and _env.MusicLayer.CurrentTrack() == ConstDefine.MUSIC_WORLD_DEFAULT,
		"音乐区域件与默认曲一致")

	var _battle = _world.get("battle")
	_battle.call("OnBattleStarted", {})
	await get_tree().process_frame
	await get_tree().process_frame
	Check(AudioMgr.CurrentZone() == ConstDefine.AUDIO_ZONE_BATTLE, "战斗开始 → 前台域 = battle")
	Check(AudioMgr.MusicId() == ConstDefine.MUSIC_BATTLE_DEFAULT and AudioMgr.IsMusicPlaying(),
		"战斗开始 → 战斗 BGM 开播（%s）" % AudioMgr.MusicId())

	# 结算结果出来（BATTLE_FINISHED）时人还在结算面板上：音乐必须仍是战斗 BGM。
	_battle.call("OnBattleFinished", {})
	await get_tree().process_frame
	await get_tree().process_frame
	Check(AudioMgr.CurrentZone() == ConstDefine.AUDIO_ZONE_BATTLE, "结算面板还开着 → 前台域仍是 battle")
	Check(AudioMgr.MusicId() == ConstDefine.MUSIC_BATTLE_DEFAULT and AudioMgr.IsMusicPlaying(),
		"结算面板还开着 → 战斗 BGM 继续放（不提前切世界曲）")

	# 界面真正关掉之后（BATTLE_CLOSED）才切回世界：先换场景，再换音乐。
	Kernel.Events.Dispatch(Topics.BATTLE_CLOSED, {})
	await get_tree().process_frame
	await get_tree().process_frame
	Check(AudioMgr.CurrentZone() == ConstDefine.AUDIO_ZONE_WORLD, "战斗界面关闭 → 前台域回 world")
	Check(AudioMgr.MusicId() == ConstDefine.MUSIC_WORLD_DEFAULT and AudioMgr.IsMusicPlaying(),
		"战斗界面关闭 → 世界 BGM 原位续播")

	Finish()


func Check(ok: bool, text: String) -> void:
	if ok:
		passCount += 1
		print("PASS ", text)
	else:
		fail += 1
		print("FAIL ", text)


func Finish() -> void:
	print("WORLD_BATTLE_AUDIO_PROBE done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)