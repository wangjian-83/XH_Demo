extends Node

## 临时探针：1024² / 27% 水，阶段名表按当前 map_gen_job 的 P_* 全量 29 段，
## 用于替代 _gen_1024_probe（其阶段名表只到 25，24-28 会错位）。

const MAP_GEN_JOB := preload("res://Assets/Scripts/Adventure/MapGenJob.gd")
const PHASE_NAMES := [
	"terrain", "seaSetup", "seaRows", "seaSort", "seaApply", "sink",
	"mountains", "lakes", "connect", "component", "landSet", "seeds",
	"ZoneMap", "playerZone", "playerTowns", "neutralTown", "fallbackTowns",
	"kinds", "roads", "townPaths", "corridors", "pockets", "mines",
	"props", "monsters", "groups", "dig", "counts", "finish",
]

const OPTIONS := {
	"width": 1024, "height": 1024, "seed": 11, "players": 1,
	"water": 0.27, "rock": 0.07, "forest": 0.18,
	"sea": 0.02, "zoneLandCells": 10000, "minePerZone": 1.0,
	"mineSpacing": 4.0, "ridgeMergeGap": 2,
}


func _ready() -> void:
	print("CPUS=", OS.get_processor_count())
	var _job = MAP_GEN_JOB.new(OPTIONS)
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
	print("RUN 1024 seed=11 water=0.270  WALL=%.0f ms  steps=%d" % [_total, _steps])
	var _rows: Array = []
	for _name in _agg:
		var _row: Dictionary = _agg[_name]
		_rows.append({"name": _name, "total": float(_row["total"]), "steps": int(_row["steps"]),
			"max": float(_row["max"]), "pct": 100.0 * float(_row["total"]) / maxf(1.0, _total)})
	_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["total"]) > float(b["total"]))
	for _r in _rows:
		print("   %-14s %6.0f ms  %5.1f%%  steps=%-5d max=%.1f" % [
			_r["name"], _r["total"], _r["pct"], _r["steps"], _r["max"]])
	print("PROBE DONE")
	get_tree().quit(0)