extends Node

## 通用寻路任务（path_task.gd）的验收：起终点，动态生成，手画路线，平滑，沿路取样。
## 全部是纯几何，不需要加载世界，也不需要起鸟。
##
## 用法：Godot --headless --path . res://tests/PathTaskProbe.tscn

const PATH_TASK := preload("res://Assets/Scripts/Adventure/PathTask.gd")
const SHAPES := preload("res://Assets/Scripts/Adventure/BirdPath.gd")

var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	CheckBetween()
	CheckLeg()
	CheckSmoothing()
	CheckPreset()
	CheckStep()
	CheckShapeNames()
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


## A→B：两端必须严格落在给的两个点上（这是"起点/终点"的硬承诺）。
func CheckBetween() -> void:
	var _a := Vector2(1200.0, 900.0)
	var _b := Vector2(2800.0, 1400.0)
	var _task = PATH_TASK.new()
	var _ok: bool = _task.BuildBetween(SHAPES.KIND_S_CURVE, _a, _b, 300.0)
	Check(_ok, "aBetweenBuilt", "build_between returned false")
	var _pts: PackedVector2Array = _task.Points
	Check(_pts.size() >= 8, "bBetweenPoints", "只有 %d 个采样点" % _pts.size())
	if _pts.size() >= 2:
		Check(_pts[0].distance_to(_a) < 0.01, "cBetweenStartAtA",
			"起点偏离 A %.2f" % _pts[0].distance_to(_a))
		Check(_pts[_pts.size() - 1].distance_to(_b) < 0.01, "dBetweenEndAtB",
			"终点偏离 B %.2f" % _pts[_pts.size() - 1].distance_to(_b))
	# 中段必须真的鼓起来（不是一条直线），但不超过 maxBow。
	var _maxOff := 0.0
	var _dir := (_b - _a).normalized()
	var _normal := Vector2(-_dir.y, _dir.x)
	for _i in range(1, _pts.size() - 1):
		_maxOff = maxf(_maxOff, absf((_pts[_i] - _a).dot(_normal)))
	Check(_maxOff > 20.0, "eBetweenNotStraight", "最大横向偏移只有 %.1f" % _maxOff)
	Check(_maxOff <= 300.0 + 0.5, "f_between_within_maxBow", "偏移 %.1f 超过上限 300" % _maxOff)


## 动态生成：从给定起点出发，形状对，点列不空。
func CheckLeg() -> void:
	var _start := Vector2(2000.0, 1200.0)
	var _task = PATH_TASK.new()
	var _ok: bool = _task.BuildLeg(SHAPES.CRUISE_KINDS, _start, Vector2.RIGHT, 1200.0)
	Check(_ok, "gLegBuilt", "build_leg returned false")
	Check(_task.Points.size() >= 8, "hLegPoints", "只有 %d 点" % _task.Points.size())
	if _task.Points.size() > 0:
		Check(_task.Points[0].distance_to(_start) < 0.01, "iLegStartsHere",
			"起点偏离 %.2f" % _task.Points[0].distance_to(_start))
	Check(_task.Source == PATH_TASK.SOURCE_RUNTIME, "jLegSourceRuntime", str(_task.Source))
	Check(SHAPES.KINDS.has(_task.Shape), "kLegShapeKnown", str(_task.Shape))


## 平滑：端点不动，拐角变钝，点距均匀。
func CheckSmoothing() -> void:
	# 一个直角：手画路线的典型样子。
	var _raw := PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(800.0, 0.0), Vector2(800.0, 800.0),
	])
	var _sharp := MaxAngle(_raw)
	var _smoothPts: PackedVector2Array = PATH_TASK.SmoothPath(_raw, 1.0)
	Check(_smoothPts.size() > 8, "lSmoothPoints", "只有 %d 点" % _smoothPts.size())
	Check(_smoothPts[0].distance_to(_raw[0]) < 0.01, "mSmoothKeepsStart",
		"起点被移动了 %.2f" % _smoothPts[0].distance_to(_raw[0]))
	Check(_smoothPts[_smoothPts.size() - 1].distance_to(_raw[2]) < 0.01,
		"nSmoothKeepsEnd", "终点被移动了 %.2f" % _smoothPts[_smoothPts.size() - 1].distance_to(_raw[2]))
	var _bent := MaxAngle(_smoothPts)
	var _rawPts: PackedVector2Array = PATH_TASK.SmoothPath(_raw, 0.0)
	print("PROBE.. angle raw=%.1f smooth=%.1f smooth0=%.1f" % [_sharp, _bent, MaxAngle(_rawPts)])
	Check(_bent < _sharp - 20.0, "oSmoothRoundsCorner",
		"最大转角 %.1f° -> %.1f°（应明显变钝）" % [_sharp, _bent])
	var _spacing := SpacingSpread(_smoothPts)
	Check(_spacing < 0.25, "pSmoothSpacingEven",
		"点距最大偏差 %.0f%%（应 < 25%%）" % [_spacing * 100.0])
	# strength = 0 不许动角：只做重采样。重采样会把 90° 的角拆成两个 45°，
	# 所以判据不能拿原始折线的 90 去比，只能比"揉过的那条"还要钝。
	Check(MaxAngle(_rawPts) > _bent + 15.0, "qSmoothZeroKeepsCorner",
		"strength=0 也把角揉圆了（%.1f°）" % MaxAngle(_rawPts))


## 手画路线：points 一出现就走 preset，source，端点和点列都要对。
func CheckPreset() -> void:
	var _raw := [[100.0, 100.0], [500.0, 300.0], [900.0, 100.0]]
	var _spec: Dictionary = PATH_TASK.ParseSpec({
		"action": "path", "points": _raw, "smooth": 0.8,
	})
	Check(str(_spec["source"]) == PATH_TASK.SOURCE_PRESET, "rSpecDetectsPreset",
		str(_spec["source"]))
	var _task = PATH_TASK.new()
	var _ok: bool = _task.BuildPreset(_spec["points"], float(_spec["smooth"]))
	Check(_ok, "sSpecPresetBuilt", "build_preset returned false")
	Check(_task.Source == PATH_TASK.SOURCE_PRESET, "tPresetSource", _task.Source)
	if _task.Points.size() >= 2:
		var _first := Vector2(100.0, 100.0)
		var _last := Vector2(900.0, 100.0)
		Check(_task.Points[0].distance_to(_first) < 0.01, "uPresetStart",
			"起点偏离 %.2f" % _task.Points[0].distance_to(_first))
		Check(_task.Points[_task.Points.size() - 1].distance_to(_last) < 0.01,
			"vPresetEnd", "终点偏离 %.2f" % _task.Points[_task.Points.size() - 1].distance_to(_last))


## 沿路取样：一步一步走能走完；方向连续，不会一帧掉头。
func CheckStep() -> void:
	var _task = PATH_TASK.new()
	_task.BuildBetween(SHAPES.KIND_LONG_ARC,
		Vector2(1000.0, 1000.0), Vector2(2200.0, 1000.0), 200.0)
	var _pos := Vector2(1000.0, 1000.0)
	var _prevDir := Vector2.ZERO
	var _worst := 0.0
	var _done := false
	for _i in 2000:
		var _step: Dictionary = _task.Step(_pos)
		if bool(_step["done"]):
			_done = true
			break
		var _dir: Vector2 = _step["dir"]
		if _prevDir != Vector2.ZERO:
			_worst = maxf(_worst, rad_to_deg(absf(_prevDir.angle_to(_dir))))
		_prevDir = _dir
		_pos = _pos.move_toward(_step["target"], 20.0)
	Check(_done, "wStepReachesEnd", "2000 帧都没走完")
	var _span: float = _pos.distance_to(Vector2(2200.0, 1000.0))
	Check(_span <= 20.0, "xStepLandsOnB", "终点差 %.1f 像素" % _span)
	Check(_worst < 12.0, "yStepTurnsSmooth",
		"单帧最大转向 %.1f°（应 < 12°）" % _worst)


## 形状名：编辑器里写什么名字都能认，写错也退回滑行段而不是空表。
func CheckShapeNames() -> void:
	var _named: Dictionary = PATH_TASK.ParseSpec({"shape": "swoop"})
	Check((_named["shape"] as Array) == [SHAPES.KIND_SWOOP], "zShapeByName",
		str(_named["shape"]))
	var _circle: Dictionary = PATH_TASK.ParseSpec({"shape": "circle"})
	Check((_circle["shape"] as Array).size() == 2, "aaShapeCircleGroup",
		str(_circle["shape"]))
	var _junk: Dictionary = PATH_TASK.ParseSpec({"shape": "不存在"})
	Check((_junk["shape"] as Array).size() == SHAPES.CRUISE_KINDS.size(),
		"abShapeFallback", str(_junk["shape"]))


## 点列里相邻三点的最大转角（度）。直线为 0，直角约 90。
func MaxAngle(pts: PackedVector2Array) -> float:
	var _worst := 0.0
	for _i in range(1, pts.size() - 1):
		var _a := pts[_i] - pts[_i - 1]
		var _b := pts[_i + 1] - pts[_i]
		if _a.length() < 0.001 or _b.length() < 0.001:
			continue
		_worst = maxf(_worst, rad_to_deg(absf(_a.angle_to(_b))))
	return _worst


## 相邻点距的相对偏差（最大/最小 - 1）：均匀采样应该接近 0。
func SpacingSpread(pts: PackedVector2Array) -> float:
	if pts.size() < 3:
		return 0.0
	var _lo := 1.0e9
	var _hi := 0.0
	for _i in range(pts.size() - 1):
		var _d := pts[_i].distance_to(pts[_i + 1])
		if _d < 0.001:
			continue
		_lo = minf(_lo, _d)
		_hi = maxf(_hi, _d)
	if _lo > 1.0e8:
		return 0.0
	return _hi / _lo - 1.0


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("PROBE %s FAIL%s" % [label, "" if detail.is_empty() else ": " + detail])
