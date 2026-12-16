extends Node

## 飞鸟路径执行器探针（机械验证，不渲染，不加载世界）。
##
## 用户 11-02 的规则：
##   1) 刷出时立刻算好整条轨迹，之后整段飞完之前不换目标；
##   2) 到点不删不藏，以鸟当前坐标为起点做第二次计算；
##   3) 每只鸟速度略有差别；
##   4) 盘旋也是整段轨迹（图 2），不是每帧追一个动点。
##
## 探针给执行器喂一个假世界 + 假鸟，逐帧 tick，断言：
##   a) 第一帧就有轨迹（出生即算）；
##   b) 没飞完之前轨迹点列一个字节都不变（不换目标）；
##   c) 飞完当帧就以当前坐标为起点算出下一条，且不回收；
##   d) 接缝处方向连续：新一段的第一步和上一段的末方向夹角不大；
##   e) 轨迹每个点都在地图内；
##   f) 逐帧“胡萝卜点”方向变化受限，不存在一帧掉头；
##   g) 每只鸟的速度倍率落在 0.88~1.12 且有分布；
##   h) 盘旋一次算完整圈（净转角 ≥ 2π），且不在飞完之后才补圈。
##
## 用法：
##   Godot --headless --path . res://tests/BirdPathFollowProbe.tscn

const BIRD_BRAIN := preload("res://Assets/Scripts/Adventure/BirdBrain.gd")
const BIRD_PATH := preload("res://Assets/Scripts/Adventure/BirdPath.gd")

const DT := 1.0 / 60.0
const WATCHDOG_SECONDS := 90.0
## 与 bird_brain.SPEED_VARY 对齐。
const SPEED_VARY := Vector2(0.88, 1.12)
## 接缝处允许的最大夹角（度）：两条轨迹在同一位置同一航向上接。
const MAX_SEAM_DEG := 25.0
## 逐帧胡萝卜点方向的最大变化（度）：走曲线时一帧转不了这么多。
const MAX_FRAME_TURN_DEG := 15.0
## 跑这么多帧（约 66 秒），足够飞完三段以上。
const FRAMES := 4000

var passCount := 0
var fail := 0
var firstFail := ""
var finished := false


## 假世界：bird_layer 里 bird_brain 会问到的那组 API。
class FakeWorld:

	# 地图给得足够大：这条用例验的是"接缝顺不顺"，不是"飞到图边怎么回收"。
	# 266 秒的行程也到不了边，避免把边缘回收入掺进来。
	var bounds := Rect2(Vector2(-60000.0, -60000.0), Vector2(120000.0, 120000.0))

	func BirdCell(pos: Vector2) -> Vector2i:
		return Vector2i(1, 1) if bounds.has_point(pos) else Vector2i(-1, -1)

	func BirdActorDist(_ground: Vector2) -> float:
		return 999.0

	func BirdEnemyDist(_ground: Vector2) -> float:
		return 999.0

	func BirdInRain(_ground: Vector2) -> bool:
		return false

	func BirdPerchDist(_ground: Vector2, _radius: int) -> float:
		return 0.0

	func BirdLandingNear(_ground: Vector2, _kinds: Array, _maxDist: int) -> Dictionary:
		return {}

	func BirdZForY(_y: float) -> int:
		return 0

	func BirdFlyZ() -> int:
		return 4096

	func BirdInView(_ground: Vector2) -> bool:
		return true

	func BirdOutOfView(_ground: Vector2) -> bool:
		return false

	func BirdThreatAway(_ground: Vector2) -> Vector2:
		return Vector2.ZERO

	func BirdRainAway(_ground: Vector2) -> Vector2:
		return Vector2.ZERO

	func BirdAwayTarget(ground: Vector2, dir: Vector2, cells: float) -> Vector2:
		return ground + dir * cells * 98.0

	func BirdNightExitTarget(_ground: Vector2) -> Vector2:
		return Vector2.ZERO

	func BirdMapBounds() -> Rect2:
		return bounds


## 假鸟：bird_brain 用到的方法集，脚点自己挪，不碰渲染。
class FakeBird:
	extends Node2D

	var ground := Vector2.ZERO
	var alt := 0.0
	var perched := false
	var headingNow := 1.0
	var lastFace := Vector2.ZERO

	func StartAt(pos: Vector2, dir: float) -> void:
		ground = pos
		headingNow = 1.0 if dir >= 0.0 else -1.0
		perched = false

	func GroundPoint() -> Vector2:
		return ground

	func IsPerched() -> bool:
		return perched

	func TakeOff() -> void:
		perched = false

	func Altitude() -> float:
		return alt

	func HoldAltitude(value: float, _delta: float) -> void:
		alt = maxf(value, 0.0)

	func MoveTowardPoint(target: Vector2, speed: float, delta: float) -> float:
		var _to := target - ground
		var _dist := _to.length()
		if _dist <= 0.001 or speed <= 0.0:
			return _dist
		var _step := minf(speed * delta, _dist)
		ground += _to / _dist * _step
		return _dist - _step

	func FaceToward(leg: Vector2) -> void:
		if leg.length() < 0.001:
			return
		lastFace = leg.normalized()
		if absf(leg.x) > 0.5:
			headingNow = 1.0 if leg.x > 0.0 else -1.0

	func Heading() -> float:
		return headingNow


func _ready() -> void:
	ArmWatchdog()
	Run.call_deferred()


func Run() -> void:
	CheckSpawnPath()
	CheckFollowAndSecondCalc()
	CheckCircleLeg()
	CheckSpeedVary()
	Finish()


## 出生第一帧就有轨迹（用户：刷新的时候立刻算飞行目标和整条轨迹）。
func CheckSpawnPath() -> void:
	var _world := FakeWorld.new()
	var _bird := FakeBird.new()
	_bird.name = "SpawnBird"
	add_child(_bird)
	var _brain = BIRD_BRAIN.new()
	_brain.Setup(_world, _bird, 1)
	_bird.StartAt(Vector2(0.0, 0.0), 1.0)
	_brain.Tick(DT)
	var _path: PackedVector2Array = _brain.get("path")
	Check(_path.size() >= 2, "aSpawnPathReady",
		"第一帧后轨迹只有 %d 个点" % _path.size())
	Check(_path.size() > 0 and _path[0].distance_to(_bird.ground) <= 5.0, "aPathStartsAtBird",
		"轨迹起点 %s 不在鸟脚下 %s" % [str(_path[0]) if _path.size() > 0 else "-", str(_bird.ground)])
	_bird.queue_free()


## 主循环：整段不换目标 -> 飞完同帧重算 -> 不回收 -> 接缝连续。
func CheckFollowAndSecondCalc() -> void:
	var _world := FakeWorld.new()
	var _bird := FakeBird.new()
	_bird.name = "FollowBird"
	add_child(_bird)
	var _brain = BIRD_BRAIN.new()
	_brain.Setup(_world, _bird, 2)
	_bird.StartAt(Vector2(0.0, 0.0), 1.0)

	var _prevPath: PackedVector2Array = PackedVector2Array()
	var _prevFirst := Vector2.INF
	var _prevEndDir := Vector2.ZERO
	var _legs := 0
	var _changedMidFlight := 0
	var _badSeam := 0
	var _seamWorst := 0.0
	var _outOfMap := 0
	var _badFrameTurn := 0
	var _frameTurnWorst := 0.0
	var _despawned := 0
	var _startGround: Vector2 = _bird.ground
	var _lastFace := Vector2.ZERO
	var _arrivalsWithoutRebuild := 0

	for _i in FRAMES:
		var _before: PackedVector2Array = _brain.get("path")
		var _busyBefore := bool(_brain.call("PathBusy"))
		var _endDirBefore := Vector2(_brain.get("legDir"))
		var _firstBefore := _before[0] if _before.size() > 0 else Vector2.INF
		_brain.Tick(DT)
		var _after: PackedVector2Array = _brain.get("path")
		# 没飞完却换了轨迹：就是“频繁切目标”。
		if _busyBefore and _after.size() > 0 and _before.size() > 0:
			if _after.size() != _before.size() or _after[0] != _before[0] \
					or _after[_after.size() - 1] != _before[_before.size() - 1]:
				_changedMidFlight += 1
		# 飞完的那一帧必须已经算出下一段，并且从鸟当前位置起头。
		if _after.size() > 0 and (_before.size() == 0 or _after[0] != _firstBefore):
			_legs += 1
			if _legs > 1:
				if _after[0].distance_to(_bird.ground) > 5.0:
					_arrivalsWithoutRebuild += 1
				var _step: Vector2 = _after[1] - _after[0]
				var _ref := _endDirBefore if _endDirBefore != Vector2.ZERO else _prevEndDir
				if _step.length() > 0.001 and _ref != Vector2.ZERO:
					var _angle := rad_to_deg(absf(_ref.angle_to(_step.normalized())))
					_seamWorst = maxf(_seamWorst, _angle)
					if _angle > MAX_SEAM_DEG:
						_badSeam += 1
			_prevEndDir = _endDirBefore if _endDirBefore != Vector2.ZERO else _prevEndDir
			_prevFirst = _after[0]
		elif not _busyBefore and _after.size() > 0:
			_prevEndDir = _endDirBefore if _endDirBefore != Vector2.ZERO else _prevEndDir
		for _pt in _after:
			if not _world.bounds.has_point(_pt):
				_outOfMap += 1
				break
		# 逐帧方向变化：胡萝卜点在哪，鸟就往哪转。
		var _face: Vector2 = _bird.lastFace
		if _face != Vector2.ZERO and _lastFace != Vector2.ZERO:
			var _turn := rad_to_deg(absf(_lastFace.angle_to(_face)))
			_frameTurnWorst = maxf(_frameTurnWorst, _turn)
			if _turn > MAX_FRAME_TURN_DEG:
				_badFrameTurn += 1
				if _badFrameTurn <= 3:
					var _beforePts: int = (_before as PackedVector2Array).size()
					var _afterPts: int = (_after as PackedVector2Array).size()
					print("  .. big turn frame=%d %.1f° kind=%s state=%s idx=%s pts %d->%d busy_before=%s" % [
						_i, _turn, str(_brain.get("kind")), str(_brain.get("state")),
						str(_brain.get("pathIdx")), _beforePts, _afterPts, str(_busyBefore)])
		_lastFace = _face
		if bool(_brain.WantsRelease()):
			_despawned += 1
		_prevPath = _after

	Check(_legs >= 3, "bSecondCalculationHappened",
		"%d 帧里只飞完 %d 段（应 ≥ 3）" % [FRAMES, _legs])
	Check(_changedMidFlight == 0, "cNoTargetSwitchMidLeg",
		"飞行途中换了 %d 次轨迹" % _changedMidFlight)
	Check(_arrivalsWithoutRebuild == 0, "dRebuildFromCurrentPos",
		"%d 次到点后新轨迹不是从当前位置起头" % _arrivalsWithoutRebuild)
	Check(_despawned == 0, "eNeverDespawnOnArrival",
		"到点被回收了 %d 帧" % _despawned)
	Check(_badSeam == 0, "fSeamIsSmooth",
		"%d 处接缝超过 %.0f°（最大 %.1f°）" % [_badSeam, MAX_SEAM_DEG, _seamWorst])
	Check(_outOfMap == 0, "gPathInsideMap", "有轨迹点飞到地图外")
	Check(_badFrameTurn == 0, "hNoSingleFrameTurn",
		"%d 帧转向超过 %.0f°（最大 %.1f°）" % [_badFrameTurn, MAX_FRAME_TURN_DEG,
			_frameTurnWorst])
	Check(_bird.ground.distance_to(_startGround) > 300.0, "iReallyFlew",
		"4000 帧只挪了 %.0f 像素" % _bird.ground.distance_to(_startGround))
	_bird.queue_free()


## 盘旋：进入 circle 就是一条完整的整圈轨迹（图 2 的两种之一）。
func CheckCircleLeg() -> void:
	var _world := FakeWorld.new()
	var _bird := FakeBird.new()
	_bird.name = "CircleBird"
	add_child(_bird)
	var _brain = BIRD_BRAIN.new()
	_brain.Setup(_world, _bird, 3)
	_bird.StartAt(Vector2(200.0, -80.0), 1.0)
	_brain.call("Enter", "circle", {"action": "circle", "speed": [90, 130],
		"alt": [120, 190]})
	var _path: PackedVector2Array = _brain.get("path")
	Check(_path.size() >= 40, "j1CirclePathBuilt", "盘旋轨迹只有 %d 个点" % _path.size())
	var _net := 0.0
	var _totalLen := 0.0
	for _i in range(1, _path.size()):
		var _step: Vector2 = _path[_i] - _path[_i - 1]
		_totalLen += _step.length()
		if _i >= 2:
			var _a: Vector2 = _path[_i - 1] - _path[_i - 2]
			_net += wrapf(BIRD_PATH.ToScreen(_step).angle() - BIRD_PATH.ToScreen(_a).angle(),
				-PI, PI)
	Check(absf(_net) >= TAU * 0.9, "j2CircleFullTurn",
		"盘旋轨迹净转角 %.0f°（应 ≥ 360°）" % rad_to_deg(absf(_net)))
	Check(_totalLen > 900.0, "j3CircleLength",
		"盘旋轨迹总长只有 %.0f 像素" % _totalLen)
	_bird.queue_free()


## 每只鸟的速度倍率：落在区间里，且确实有差别。
func CheckSpeedVary() -> void:
	var _world := FakeWorld.new()
	var _lo := 1.0e9
	var _hi := -1.0e9
	var _outOfBand := 0
	for _i in 40:
		var _bird := FakeBird.new()
		_bird.name = "SpeedBird%d" % _i
		add_child(_bird)
		var _brain = BIRD_BRAIN.new()
		_brain.Setup(_world, _bird, 100 + _i)
		var _scale := float(_brain.get("SpeedScale"))
		_lo = minf(_lo, _scale)
		_hi = maxf(_hi, _scale)
		if _scale < SPEED_VARY.x - 0.001 or _scale > SPEED_VARY.y + 0.001:
			_outOfBand += 1
		_bird.queue_free()
	Check(_outOfBand == 0, "k1SpeedScaleInBand",
		"%d 只鸟的速度倍率超出 %.2f~%.2f" % [_outOfBand, SPEED_VARY.x, SPEED_VARY.y])
	Check(_hi - _lo > 0.02, "k2SpeedScaleSpread",
		"40 只鸟速度倍率只在 %.3f~%.3f 之间，没有差别" % [_lo, _hi])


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
