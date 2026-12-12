extends Node

## 快速路径等价探针（C 团补验）：同一 options 跑两遍——
## 一遍正常（面积 >256² 自动走快速路径），一遍把 _fast 强制关掉（等价旧全扫路径），
## 逐项比较 tiles/objects/zones/starts，专门覆盖游戏实际用的 256×512 非方形尺寸。
## 用法：Godot --headless --path . res://tests/FastEquivProbe.tscn

const JOB := preload("res://Assets/Scripts/Adventure/MapGenJob.gd")
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

const CASES := [
	{"w": 256, "h": 512, "seed": 11},
	{"w": 256, "h": 512, "seed": 22},
	{"w": 512, "h": 512, "seed": 11},
]

const OPTIONS := {
	"players": 1,
	"water": 0.27,
	"rock": 0.08,
	"forest": 0.21,
	"sea": 0.05,
	"zoneLandCells": 10000,
}


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	var _passCount := 0
	var _failCount := 0
	for _rawCase in CASES:
		var _case: Dictionary = _rawCase
		var _options := OPTIONS.duplicate()
		_options["width"] = int(_case["w"])
		_options["height"] = int(_case["h"])
		_options["seed"] = int(_case["seed"])
		var _label := "%dx%d seed=%d" % [_options["width"], _options["height"], _options["seed"]]
		print("FAST EQUIV %s ..." % _label)
		var _t0 := Time.get_ticks_usec()
		var _mapFast: Dictionary = Generate(_options, true)
		var _tFast := float(Time.get_ticks_usec() - _t0) / 1000.0
		_t0 = Time.get_ticks_usec()
		var _mapSlow: Dictionary = Generate(_options, false)
		var _tSlow := float(Time.get_ticks_usec() - _t0) / 1000.0
		var _keys := ["tiles", "objects", "zones", "starts", "counts"]
		var _ok := true
		for _key in _keys:
			if not Equal(_mapFast.get(_key), _mapSlow.get(_key)):
				_ok = false
				print("  FAIL %s · %s 不一致" % [_label, _key])
		if _ok:
			_passCount += 1
			print("  PASS %s（fast %.0fms / slow %.0fms）" % [_label, _tFast, _tSlow])
		else:
			_failCount += 1
		await get_tree().process_frame
	print("FAST EQUIV RESULT: %d passed, %d failed" % [_passCount, _failCount])
	get_tree().quit(0 if _failCount == 0 else 1)


func Generate(options: Dictionary, fast: bool) -> Dictionary:
	var _job: RefCounted = JOB.new(options)
	if not fast:
		_job.set("fast", false)
	while not bool(_job.get("Done")):
		_job.call("Step")
	var _m = _job.get("map")
	return _m if _m is Dictionary else {}


func Equal(a: Variant, b: Variant) -> bool:
	if a is Array and b is Array:
		if (a as Array).size() != (b as Array).size():
			return false
		for _i in range((a as Array).size()):
			if not Equal((a as Array)[_i], (b as Array)[_i]):
				return false
		return true
	if a is Dictionary and b is Dictionary:
		var _da: Dictionary = a
		var _db: Dictionary = b
		if _da.size() != _db.size():
			return false
		for _key in _da.keys():
			if not _db.has(_key) or not Equal(_da[_key], _db[_key]):
				return false
		return true
	if (a is float or a is int) and (b is float or b is int):
		return int(a) == int(b)
	return str(a) == str(b)
