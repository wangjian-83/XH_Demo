extends Node

## 分阶段数山：对比「按场景物体表手画占地」与「退回常量表自动占地」两种口径下
## 山脊阶段各生成多少座，定位山数变化到底来自哪一档。只读。
## 运行：godot --headless --path <项目> res://tests/RidgeCountProbe.tscn

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const MAP_PATH := "res://Assets/Resources/MapData/world.json"

var done := false


func _process(_delta: float) -> void:
	if done:
		return
	done = true
	Run()
	get_tree().quit(0)


func Run() -> void:
	var _data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	var _base: Dictionary = (_data.get("options", {}) as Dictionary).duplicate(true)
	_base["width"] = int(_data.get("width"))
	_base["height"] = int(_data.get("height"))
	_base["seed"] = int(_data.get("seed"))
	_base["players"] = int(_data.get("players", 2))
	_base["ridgeMergeGap"] = int(_base.get("ridgeMergeGap", 2))
	Trial("手画占地（当前表）", _base, true)
	Trial("常量表自动占地", _base, false)


func Trial(label: String, options: Dictionary, manual: bool) -> void:
	var _job: Variant = GEN.CreateJob(options)
	if not manual:
		# 任务在 _init 里灌过一次；这里覆盖掉，模拟"没画过红格"的旧口径。
		GEN.SetManualMassFootprints({})
	var _carved := -1
	var _lakes := -1
	while not bool(_job.Done):
		_job.Step()
		if _carved < 0 and int(_job.phase) > 6:
			_carved = (_job.mountainObjects as Array).size()
		if _lakes < 0 and int(_job.phase) > 7:
			_lakes = (_job.mountainObjects as Array).size()
	var _finalCount := 0
	for _raw in _job.Map.get("objects", []):
		if str((_raw as Dictionary).get("type", "")) == "mountain":
			_finalCount += 1
	print("%s：山脊阶段 %d，湖后 %d，出图 %d" % [label, _carved, _lakes, _finalCount])
	GEN.SetManualMassFootprints(INTERACT_SHAPES.LoadShapes())
