extends Node

## map_gen_job 单步预算探针（C 拆步专用）：只依赖 map_gen_job，不加载世界/物件件，
## 这样在其它文件施工期间也能单独量 step() 的峰值。
## 用法：Godot --headless --path . res://tests/JobStepBudgetProbe.tscn

const JOB := preload("res://Assets/Scripts/Adventure/MapGenJob.gd")

const CASES := [
	{"w": 512, "h": 512, "seed": 11},
	{"w": 512, "h": 512, "seed": 22},
	{"w": 256, "h": 512, "seed": 11},
]

const OPTIONS := {
	"players": 1,
	"water": 0.27,
	"rock": 0.08,
	"forest": 0.21,
	"sea": 0.05,
	"zoneLandCells": 10000,
}

var names := [
	"terrain", "seaSetup", "seaRows", "seaSort", "seaApply", "sink",
	"mountains", "lakes", "connect", "component", "landSet", "seeds",
	"ZoneMap", "playerZone", "playerTowns", "neutralTown", "fallbackTowns",
	"kinds", "roads", "townPaths", "corridors", "pockets", "mines",
	"props", "counts", "finish",
]


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	for _rawCase in CASES:
		var _case: Dictionary = _rawCase
		var _options := OPTIONS.duplicate()
		_options["width"] = int(_case["w"])
		_options["height"] = int(_case["h"])
		_options["seed"] = int(_case["seed"])
		var _job: RefCounted = JOB.new(_options)
		var _label := "%dx%d seed=%d" % [_options["width"], _options["height"], _options["seed"]]
		var _top: Array = []
		var _tAll := Time.get_ticks_usec()
		var _guard := 0
		while not bool(_job.get("Done")) and _guard < 500000:
			_guard += 1
			var _phase := int(_job.get("phase"))
			var _t0 := Time.get_ticks_usec()
			_job.call("Step")
			var _dt := Time.get_ticks_usec() - _t0
			_top.append({"phase": _phase, "us": _dt})
		var _wall := Time.get_ticks_usec() - _tAll
		_top.sort_custom(func(a, b) -> bool: return int(a["us"]) > int(b["us"]))
		var _parts: Array = []
		for _i in range(mini(12, _top.size())):
			var _item: Dictionary = _top[_i]
			var _pi := int(_item["phase"])
			_parts.append("%s %.1fms" % [names[_pi] if _pi >= 0 and _pi < names.size() else str(_pi), float(_item["us"]) / 1000.0])
		print("JOBSTEP %s wall=%.0fms steps=%d | %s" % [_label, float(_wall) / 1000.0, _guard, " · ".join(_parts)])
		await get_tree().process_frame
	print("JOBSTEP done")
	get_tree().quit(0)
