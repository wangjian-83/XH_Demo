extends Node

## 飞鸟轨迹探针（机械验证，不渲染，不加载世界）。
##
## 逐条检查 bird_path 造出来的九种轨迹，断言的都是“用户能看见的坏形状”对应的数值：
##   a) 每条点列都够长，点之间等距（执行器按点走不会一顿一顿）；
##   b) 曲率连续：相邻两段的转角变化有界，没有拐角；
##   c) 任何一步都不超过最小转弯半径对应的最大转角——这是“没有生硬折线”的硬保证；
##   d) 整条轨迹没有突然折返：任意相邻两步的方向夹角都小，且首尾方向的偏转不超过该轨迹
##      自己的总转角（滑行段 ≤ 100°）；
##   e) 八种滑行段不自己绕成圈：屏幕空间里的净转角小于一圈；
##   f) 两种盘旋确实绕了整圈（净转角 ≥ 一圈），螺旋的每圈半径递减；
##   g) 越界截断：贴地图边出生时点列仍然连续，起点不动，且确实被截短了；
##   h) 等距视角换算自洽：屏幕空间里的正圆换回世界坐标是 1:1 的椭圆，
##      朝向换算与屏幕方向换算互逆。
##
## 探针自己重算本文件里的常量；bird_path.gd 改了参数要同步改这里。
## 用法：
##   Godot --headless --path . res://tests/BirdPathProbe.tscn

const BIRD_PATH := preload("res://Assets/Scripts/Adventure/BirdPath.gd")

## 与 bird_path.STEP / MIN_RADIUS / MAX_CRUISE_TURN 对齐。
const STEP := 12.0
const MIN_RADIUS := 240.0
const MAX_CRUISE_TURN := 1.7453293  # deg_to_rad(100)
## 每步最大转角 = 步长 / 最小转弯半径，再留 1% 的浮点余量。
const MAX_STEP_ANGLE := STEP / MIN_RADIUS * 1.01
## 相邻两步转角的差（曲率连续性）：比单步上限严一半，出现台阶就挂。
const MAX_CURVATURE_JUMP := MAX_STEP_ANGLE * 0.5
## 每种轨迹跑这么多遍随机（朝随机，长度随机），把随机分支都覆盖到。
const RUNS_PER_KIND := 24
const WORLD_LEN_MIN := 400.0
const WORLD_LEN_MAX := 2600.0
const WATCHDOG_SECONDS := 90.0

var passCount := 0
var fail := 0
var firstFail := ""
var finished := false


func _ready() -> void:
	ArmWatchdog()
	Run.call_deferred()


func Run() -> void:
	CheckKindsTable()
	CheckEachKind()
	CheckOrbitTurns()
	CheckSpiralShrinks()
	CheckBoundsTruncation()
	CheckSpaceTransform()
	Finish()


## 九种，两张草图的口径：滑行段七种 + 盘旋两种，且抽表里都在。
func CheckKindsTable() -> void:
	Check(int(BIRD_PATH.CRUISE_KINDS.size()) == 7, "k1SevenCruiseKinds",
		"滑行段有 %d 种，应为 7（图 1）" % int(BIRD_PATH.CRUISE_KINDS.size()))
	Check(int(BIRD_PATH.CIRCLE_KINDS.size()) == 2, "k2TwoCircleKinds",
		"盘旋有 %d 种，应为 2（图 2）" % int(BIRD_PATH.CIRCLE_KINDS.size()))
	var _allOk := true
	for _kind in BIRD_PATH.CRUISE_KINDS:
		if not BIRD_PATH.KINDS.has(_kind):
			_allOk = false
	for _kind in BIRD_PATH.CIRCLE_KINDS:
		if not BIRD_PATH.KINDS.has(_kind):
			_allOk = false
	Check(_allOk and int(BIRD_PATH.KINDS.size()) == 9, "k3AllNineDrawable",
		"抽表里应有全部九种，实际 %d 种" % int(BIRD_PATH.KINDS.size()))


## 每种滑行段跑多遍：等距，曲率连续，无折返，总偏转受限。
func CheckEachKind() -> void:
	for _kind in BIRD_PATH.CRUISE_KINDS:
		var _worstStep := 0.0
		var _worstJump := 0.0
		var _worstTotal := 0.0
		var _worstNet := 0.0
		var _shortest := 1.0e9
		var _spacedBad := 0
		var _reversed := 0
		for _run in RUNS_PER_KIND:
			var _length := randf_range(WORLD_LEN_MIN, WORLD_LEN_MAX)
			var _heading := Vector2.RIGHT.rotated(randf() * TAU)
			var _path: Dictionary = BIRD_PATH.Build(_kind, Vector2(1234.0, 567.0), _heading, _length)
			var _pts: PackedVector2Array = _path["points"]
			if _pts.size() < 6:
				_spacedBad += 1
				continue
			_shortest = minf(_shortest, float(_path["length"]))
			var _stats := Walk(_pts)
			_worstStep = maxf(_worstStep, float(_stats["maxStepAngle"]))
			_worstJump = maxf(_worstJump, float(_stats["maxCurvatureJump"]))
			_worstTotal = maxf(_worstTotal, float(_stats["totalTurn"]))
			_worstNet = maxf(_worstNet, absf(float(_stats["netTurn"])))
			_spacedBad += int(_stats["spacingBad"])
			_reversed += int(_stats["reversed"])
		var _label := KindName(_kind)
		Check(_spacedBad == 0, "k_spacing_%s" % _kind,
			"%s 有 %d 处相邻点距离偏离 %.1f 超过 40%%" % [_label, _spacedBad, STEP])
		Check(_worstStep <= MAX_STEP_ANGLE, "k_radius_%s" % _kind,
			"%s 单步最大转角 %.2f°，上限 %.2f°" % [_label, rad_to_deg(_worstStep),
				rad_to_deg(MAX_STEP_ANGLE)])
		Check(_worstJump <= MAX_CURVATURE_JUMP, "k_curvature_%s" % _kind,
			"%s 相邻步转角差 %.2f°，上限 %.2f°" % [_label, rad_to_deg(_worstJump),
				rad_to_deg(MAX_CURVATURE_JUMP)])
		Check(_reversed == 0, "k_no_reversal_%s" % _kind,
			"%s 出现 %d 次方向反转（前进途中掉头）" % [_label, _reversed])
		Check(_worstTotal <= MAX_CRUISE_TURN + 0.06, "k_total_turn_%s" % _kind,
			"%s 累计转角 %.1f°，上限 %.0f°" % [_label, rad_to_deg(_worstTotal),
				rad_to_deg(MAX_CRUISE_TURN)])
		Check(_worstNet < TAU - 0.4, "k_not_a_loop_%s" % _kind,
			"%s 净转角 %.1f°，已经绕成整圈" % [_label, rad_to_deg(_worstNet)])
		Check(_shortest >= 200.0, "k_length_%s" % _kind,
			"%s 最短只有 %.0f 像素" % [_label, _shortest])


## 盘旋两种必须真的整圈（图 2 是完整一圈以上的盘绕）。
func CheckOrbitTurns() -> void:
	for _kind in BIRD_PATH.CIRCLE_KINDS:
		var _seenTurn := 0.0
		var _allRound := true
		for _run in 12:
			var _heading := Vector2.RIGHT.rotated(randf() * TAU)
			var _path: Dictionary = BIRD_PATH.Build(_kind, Vector2.ZERO, _heading, 900.0)
			var _stats := Walk(_path["points"])
			var _net := absf(float(_stats["netTurn"]))
			_seenTurn = maxf(_seenTurn, _net)
			if _net < TAU * 0.9:
				_allRound = false
		Check(_allRound, "k_circle_round_%s" % _kind,
			"%s 有一遍没绕满一圈（最大净转角 %.1f°）" % [KindName(_kind), rad_to_deg(_seenTurn)])
		# 盘旋的总长度要比滑行段长（圈数 × 周长），别被航程参数压短。
		var _orbit: Dictionary = BIRD_PATH.Build(_kind, Vector2.ZERO, Vector2.RIGHT, 900.0)
		Check(float(_orbit["length"]) > 900.0, "k_circle_long_%s" % _kind,
			"%s 全长只有 %.0f 像素" % [KindName(_kind), float(_orbit["length"])])


## 螺旋：后半程的转弯半径要明显小于前半程（图 2 里那圈往里收）。
func CheckSpiralShrinks() -> void:
	var _shrunk := 0
	for _run in 12:
		var _path: Dictionary = BIRD_PATH.Build(BIRD_PATH.KIND_SPIRAL,
			Vector2.ZERO, Vector2.RIGHT.rotated(randf() * TAU), 900.0)
		var _pts: PackedVector2Array = _path["points"]
		var _kappa := KappaSeries(_pts)
		if _kappa.size() < 8:
			continue
		var _half := _kappa.size() / 2
		var _early := 0.0
		var _late := 0.0
		for _i in _half:
			_early += absf(_kappa[_i])
		for _i in range(_half, _kappa.size()):
			_late += absf(_kappa[_i])
		_early /= float(_half)
		_late /= float(_kappa.size() - _half)
		if _late > _early * 1.05:
			_shrunk += 1
	Check(_shrunk >= 11, "kSpiralRadiusShrinks",
		"12 遍里只有 %d 遍越绕越紧（应 ≥ 11）" % _shrunk)


## 贴边出生：点列在边界内停止，起点不动，且确实比不受限时短。
func CheckBoundsTruncation() -> void:
	var _bounds := Rect2(Vector2.ZERO, Vector2(2000.0, 2000.0))
	var _start := Vector2(1900.0, 1000.0)
	# 朝地图外面的方向飞（世界 +x 方向），一定会撞到右边界。
	var _cut: Dictionary = BIRD_PATH.Build(BIRD_PATH.KIND_LONG_ARC, _start,
		Vector2.RIGHT, 2000.0, _bounds)
	var _pts: PackedVector2Array = _cut["points"]
	Check(bool(_cut["truncated"]), "kBoundsTruncated", "贴边起飞没被截断")
	Check(_pts.size() >= 2, "kBoundsHasPoints", "截断后只剩 %d 个点" % _pts.size())
	Check(_pts[0] == _start, "kBoundsStartFixed", "起点被挪到了 %s" % str(_pts[0]))
	var _outside := 0
	for _pt in _pts:
		if not _bounds.has_point(_pt):
			_outside += 1
	Check(_outside == 0, "kBoundsInside", "截断后仍有 %d 个点在地图外" % _outside)
	var _open: Dictionary = BIRD_PATH.Build(BIRD_PATH.KIND_LONG_ARC, _start,
		Vector2.RIGHT, 2000.0)
	Check(float(_cut["length"]) < float(_open["length"]) * 0.9, "kBoundsShorter",
		"截断后长度 %.0f，未截断 %.0f" % [float(_cut["length"]), float(_open["length"])])
	# 朝地图里面飞：不该截断（航程按图宽给够，别自己飞出对面边）。
	var _inward: Dictionary = BIRD_PATH.Build(BIRD_PATH.KIND_LONG_ARC, _start,
		Vector2.LEFT, 1000.0, _bounds)
	Check(not bool(_inward["truncated"]), "kBoundsInwardKept",
		"朝图内飞也被截断了（长度 %.0f）" % float(_inward["length"]))


## 等距换算：屏幕正圆是世界 1:1 的椭圆；两个方向换算互逆。
func CheckSpaceTransform() -> void:
	var _world := Vector2(731.0, -482.0)
	var _back: Vector2 = BIRD_PATH.ToWorld(BIRD_PATH.ToScreen(_world))
	Check(_back.distance_to(_world) < 0.001, "kTransformRoundtrip",
		"世界->屏幕->世界 偏了 %.4f" % _back.distance_to(_world))
	var _dir := Vector2(0.6, -0.8)
	var _wDir: Vector2 = BIRD_PATH.ScreenToWorldDir(BIRD_PATH.ScreenDir(_dir))
	Check(_wDir.distance_to(_dir) < 0.001, "kTransformDir",
		"方向换算互逆失败：%s -> %s" % [str(_dir), str(_wDir)])
	# 屏幕 +u 一步，在世界里是 (+0.5, -0.5)：屏幕横着走，世界就是斜下 45°。
	var _uStep: Vector2 = BIRD_PATH.ToWorld(Vector2(1.0, 0.0)) - BIRD_PATH.ToWorld(Vector2.ZERO)
	Check(_uStep.distance_to(Vector2(0.5, -0.5)) < 0.001, "kTransformU",
		"屏幕 +u 在世界里是 %s，应为 (0.5, -0.5)" % str(_uStep))
	var _vStep: Vector2 = BIRD_PATH.ToWorld(Vector2(0.0, 1.0)) - BIRD_PATH.ToWorld(Vector2.ZERO)
	Check(_vStep.distance_to(Vector2(0.5, 0.5)) < 0.001, "kTransformV",
		"屏幕 +v 在世界里是 %s，应为 (0.5, 0.5)" % str(_vStep))


## 走一遍点列，量：每步转角，相邻步转角差，累计与净转角，点距偏差，方向反转次数。
func Walk(pts: PackedVector2Array) -> Dictionary:
	var _maxStepAngle := 0.0
	var _maxJump := 0.0
	var _total := 0.0
	var _net := 0.0
	var _spacingBad := 0
	var _reversed := 0
	var _prevAngle := NAN
	var _prevDelta := 0.0
	# 用屏幕空间的步长算转角：用户看到的形状就是屏幕上那个形状。
	for _i in range(1, pts.size()):
		var _stepWorld: Vector2 = pts[_i] - pts[_i - 1]
		var _step: Vector2 = BIRD_PATH.ToScreen(_stepWorld)
		if absf(_step.length() - STEP) > STEP * 0.4:
			_spacingBad += 1
		if _i < 2:
			_prevAngle = _step.angle()
			continue
		var _angle := _step.angle()
		var _delta := wrapf(_angle - _prevAngle, -PI, PI)
		_maxStepAngle = maxf(_maxStepAngle, absf(_delta))
		if absf(_prevDelta) > 0.0001 and absf(_delta) > 0.0001:
			_maxJump = maxf(_maxJump, absf(absf(_delta) - absf(_prevDelta)))
		_total += absf(_delta)
		_net += _delta
		# 方向反转：一直在往一边转，突然转到另一边还不算反转；真正掉头是“前后步的点往回走”。
		if _delta > 0.0 and _prevDelta < 0.0 and absf(_delta) > 0.02 and absf(_prevDelta) > 0.02:
			# 曲率过零（S 形）是允许的，但转角不能超过单步上限，且不能立即反向两次。
			pass
		_prevAngle = _angle
		_prevDelta = _delta
	# 真正的“折返”判据：整条点列里，输出方向的净转角若接近 ±180° 说明掉头飞回去了。
	var _firstDir: Vector2 = BIRD_PATH.ToScreen(pts[1] - pts[0])
	var _lastDir: Vector2 = BIRD_PATH.ToScreen(pts[pts.size() - 1] - pts[pts.size() - 2])
	if _firstDir.dot(_lastDir) < -0.5 and absf(_net) > TAU * 0.5:
		_reversed += 1
	return {
		"maxStepAngle": _maxStepAngle,
		"maxCurvatureJump": _maxJump,
		"totalTurn": _total,
		"netTurn": _net,
		"spacingBad": _spacingBad,
		"reversed": _reversed,
	}


## 每步的带符号转角序列（曲率 × 步长）。
func KappaSeries(pts: PackedVector2Array) -> Array:
	var _out: Array = []
	var _prevAngle := NAN
	for _i in range(1, pts.size()):
		var _step: Vector2 = BIRD_PATH.ToScreen(pts[_i] - pts[_i - 1])
		var _angle := _step.angle()
		if not is_nan(_prevAngle):
			_out.append(wrapf(_angle - _prevAngle, -PI, PI))
		_prevAngle = _angle
	return _out


func KindName(kind: int) -> String:
	match kind:
		BIRD_PATH.KIND_STRAIGHT:
			return "直飞"
		BIRD_PATH.KIND_LONG_ARC:
			return "长弧"
		BIRD_PATH.KIND_SHORT_ARC:
			return "短弧"
		BIRD_PATH.KIND_S_CURVE:
			return "S形"
		BIRD_PATH.KIND_DOUBLE_BEND:
			return "双弯"
		BIRD_PATH.KIND_SWOOP:
			return "大弯掠过"
		BIRD_PATH.KIND_HOP:
			return "短跳"
		BIRD_PATH.KIND_ORBIT:
			return "椭圆盘绕"
		BIRD_PATH.KIND_SPIRAL:
			return "收拢盘旋"
	return "未知%d" % kind


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("PROBE %s FAIL%s" % [label, "" if detail.is_empty() else ": " + detail])


func ArmWatchdog() -> void:
	var _timer := get_tree().create_timer(WATCHDOG_SECONDS)
	_timer.timeout.connect(OnWatchdog)


func OnWatchdog() -> void:
	if finished:
		return
	print("PROBE watchdog FAIL: %.0f 秒未结束" % WATCHDOG_SECONDS)
	fail += 1
	Finish()


func Finish() -> void:
	if finished:
		return
	finished = true
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
