extends Node

## 音乐区域探针（临时，跑完即删）：
##  1) 不在区域 → 默认曲；走进区域 → 换区域曲；同区域反复 tick 不重播；
##  2) 出区留 2 格迟滞（站在边界外 1 格不切，再远才回默认曲）；
##  3) 重叠区域按 priority 取最高（同优先级取半径小的）。
## 区域曲用 user://audio 下的两份临时副本（现有资产只有一首 BGM），跑完删掉。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/MusicRegionProbe.tscn

const MUSIC_REGION_LAYER := preload("res://Assets/Scripts/Adventure/MusicRegionLayer.gd")
const TRACK_A := "probeRegionA.mp3"
const TRACK_B := "probeRegionB.mp3"

var passCount := 0
var fail := 0
var tempDir := ""


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	if not await Kernel.Boot():
		print("MRP boot failed")
		get_tree().quit(1)
		return
	tempDir = ProjectSettings.globalize_path("user://audio")
	DirAccess.make_dir_recursive_absolute(tempDir)
	var _source := ProjectSettings.globalize_path("res://Assets/Resources/Audio/bgmDaoshu.mp3")
	DirAccess.copy_absolute(_source, tempDir + "/" + TRACK_A)
	DirAccess.copy_absolute(_source, tempDir + "/" + TRACK_B)

	AudioMgr.EnterZone(ConstDefine.AUDIO_ZONE_WORLD)
	var _layer = MUSIC_REGION_LAYER.new()
	add_child(_layer)
	_layer.Setup(ConstDefine.MUSIC_WORLD_DEFAULT)
	# A：小片普通区域；B：另一片；C：与 B 同心更高优先级（验证 priority）。
	_layer.ConfigureRegions([
		{"name": "甲", "x": 10.0, "y": 10.0, "radius": 5.0, "music": TRACK_A, "priority": 0},
		{"name": "乙", "x": 30.0, "y": 10.0, "radius": 5.0, "music": TRACK_B, "priority": 0},
	])
	_layer.Start(Vector2i(0, 0))
	Check(_layer.CurrentTrack() == ConstDefine.MUSIC_WORLD_DEFAULT,
		"区域外 → 默认曲（%s）" % _layer.CurrentTrack())
	Check(AudioMgr.MusicId() == ConstDefine.MUSIC_WORLD_DEFAULT, "默认曲已实际开播")

	_layer.Tick(Vector2i(10, 10))
	Check(_layer.CurrentTrack() == TRACK_A, "进甲区 → 换甲曲（%s）" % _layer.CurrentTrack())
	Check(AudioMgr.MusicId() == TRACK_A, "甲曲已实际开播")

	_layer.Tick(Vector2i(10, 12))
	Check(_layer.CurrentTrack() == TRACK_A, "同区域内 tick 不重播")
	_layer.Tick(Vector2i(16, 10))
	Check(_layer.CurrentTrack() == TRACK_A, "出界 1 格（迟滞内）不切曲")
	_layer.Tick(Vector2i(18, 10))
	Check(_layer.CurrentTrack() == ConstDefine.MUSIC_WORLD_DEFAULT, "出界 3 格（超迟滞）回默认曲")

	_layer.Tick(Vector2i(30, 10))
	Check(_layer.CurrentTrack() == TRACK_B, "进乙区 → 换乙曲（%s）" % _layer.CurrentTrack())

	# 重叠区域：甲大圆 priority 0 + 里面一片小圆 priority 5。
	_layer.ConfigureRegions([
		{"name": "外圈", "x": 50.0, "y": 50.0, "radius": 10.0, "music": TRACK_A, "priority": 0},
		{"name": "内圈", "x": 50.0, "y": 50.0, "radius": 3.0, "music": TRACK_B, "priority": 5},
	])
	_layer.Start(Vector2i(50, 50))
	Check(_layer.CurrentTrack() == TRACK_B, "重叠区域 → 取高优先级那片")
	_layer.Tick(Vector2i(58, 50))
	Check(_layer.CurrentTrack() == TRACK_A, "走出内圈 → 落到外圈那片")
	_layer.Tick(Vector2i(64, 50))
	Check(_layer.CurrentTrack() == ConstDefine.MUSIC_WORLD_DEFAULT, "走出外圈 → 回默认曲")

	AudioMgr.ResetZones()
	_layer.queue_free()
	DirAccess.remove_absolute(tempDir + "/" + TRACK_A)
	DirAccess.remove_absolute(tempDir + "/" + TRACK_B)
	Finish()


func Check(ok: bool, text: String) -> void:
	if ok:
		passCount += 1
		print("PASS ", text)
	else:
		fail += 1
		print("FAIL ", text)


func Finish() -> void:
	print("MUSIC_REGION_PROBE done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)