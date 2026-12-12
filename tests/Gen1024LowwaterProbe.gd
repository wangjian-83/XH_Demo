extends Node

## 临时探针：与 _gen_1024_probe 同参数，只把 water 降到 0.2%，
## 用于对比「水域额度」本身吃多少时间（不改任何游戏代码）。

const MAP_GEN_JOB := preload("res://Assets/Scripts/Adventure/MapGenJob.gd")
const PHASE_NAMES := [
	"terrain", "seaSetup", "seaRows", "seaSort", "seaApply", "sink",
	"mountains", "lakes", "connect", "component", "landSet", "seeds",
	"ZoneMap", "playerZone", "playerTowns", "neutralTown", "fallbackTowns",
	"kinds", "roads", "townPaths", "corridors", "pockets", "mines",
	"props", "counts", "finish",
]

const RUNS := [
	{"w": 1024, "h": 1024, "seed": 11},
]

const OPTIONS := {
	"players": 1, "water": 0.002, "rock": 0.07, "forest": 0.18,
	"sea": 0.02, "zoneLandCells": 10000, "minePerZone": 1.0,
	"mineSpacing": 4.0, "ridgeMergeGap": 2,
}


func _ready() -> void:
	for _run in RUNS:
		Run(_run)
	print("PROBE DONE")
	get_tree().quit(0)


func Run(run: Dictionary) -> void:
	var _options := OPTIONS.duplicate()
	_options["width"] = int(run["w"])
	_options["height"] = int(run["h"])
	_options["seed"] = int(run["seed"])
	var _job = MAP_GEN_JOB.new(_options)
	var _agg: Dictionary = {}
	var _steps := 0
	var _wall := 0
	var _guard := 600000
	while not bool(_job.Done) and _guard > 0:
		_guard -= 1
		var _phase := int(_job.phase)
		var _t0 := Time.get_ticks_usec()
		_job.Step()
		var _used := (Time.get_ticks_usec() - _t0) / 1000.0
		_wall += _used
		_steps += 1
		var _name := "?" if _phase >= PHASE_NAMES.size() else str(PHASE_NAMES[_phase])
		if not _agg.has(_name):
			_agg[_name] = {"total": 0.0, "steps": 0, "max": 0.0}
		var _row: Dictionary = _agg[_name]
		_row["total"] = float(_row["total"]) + _used
		_row["steps"] = int(_row["steps"]) + 1
		_row["max"] = maxf(float(_row["max"]), _used)

	var _total: float = float(_wall)
	print("RUN %dx%d seed=%d water=%.3f  WALL=%.0f ms  steps=%d" % [run["w"], run["h"], run["seed"], float(_options["water"]), _total, _steps])
	var _rows: Array = []
	for _name in _agg:
		var _row: Dictionary = _agg[_name]
		_rows.append({"name": _name, "total": float(_row["total"]), "steps": int(_row["steps"]),
			"max": float(_row["max"]), "pct": 100.0 * float(_row["total"]) / maxf(1.0, _total)})
	_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["total"]) > float(b["total"]))
	for _i in range(mini(12, _rows.size())):
		var _r: Dictionary = _rows[_i]
		print("   %-14s %6.0f ms  %5.1f%%  steps=%-5d max=%.1f" % [
			_r["name"], _r["total"], _r["pct"], _r["steps"], _r["max"]])