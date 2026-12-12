extends Node

## 飞鸟"左右乱颤 / 像两个头"探针（机械验证，不渲染、不加载世界）。
##
## 直接 new 一个 bird_fly_fx，按 bird_brain 的调用顺序逐帧推
## （move_toward_point -> face_toward(目标点 - 脚点) -> _process），
## 输入几串"瞄准点在屏幕竖直方向两侧来回跳"的 leg，逐帧记 heading 与精灵 flip_h，断言：
##   a) 正上/正下飞（屏幕横向比例 0）一次都不翻；
##   b) 横向比例在死区里的小幅摆动不翻（盘旋/直飞时常见的抖动）；
##   c) 同样的比例但航程拉长到四千像素也不翻——旧实现按像素判，
##      瞄准点抖 380 像素就逐帧翻，这是"乱颤"的主因；
##   d) 瞄准点真的在两侧大幅跳时，翻转被限频：两次之间至少 FACE_FLIP_GAP；
##   e) 盘旋（切向每帧扫过屏幕竖直）每圈只翻两次，不连翻；
##   f) 真调头照样翻得过去，限频不会把朝向卡死；
##   g) 立绘绕翻转轴左右对称（offset.x = 0）：flip_h 是绕节点原点镜像的，
##      横向偏多少整只鸟就平移多少，那是"两个头"的第二个来源；
##      并且只有一层 Sprite2D——不存在"身体翻了头没翻"的分层问题。
##
## 探针自己重算本文件里的常量；bird_fly_fx.gd 改了朝向参数要同步改这里。
## 用法：
##   Godot --headless --path . res://tests/BirdFlipProbe.tscn

const BIRD_FX := preload("res://Assets/Scripts/Adventure/BirdFlyFx.gd")

## 模拟帧长：固定 1/60，探针不依赖真实帧率。
const DT := 1.0 / 60.0
## 模拟飞行速度（地图像素/秒），只影响脚点走多远，不影响判朝向。
const SIM_SPEED := 300.0
## 与 bird_fly_fx.FACE_MIN_SIN / FACE_HOLD_SIN / FACE_FLIP_GAP 对齐。
## 11-03 起判据是世界 X 比例（不是屏幕 x−y）。
const FACE_MIN_SIN := 0.03
const FACE_HOLD_SIN := 0.06
const FACE_FLIP_GAP := 0.35
## 旧实现按像素判朝向的门槛（bird_fly_fx 已删），探针留着说明"这个输入以前会翻"。
const OLD_FACE_MIN_DX := 8.0
## 三张鸟图都是这个画布尺寸（bird_flap_up / spread / down）。
const ART_SIZE := Vector2(28.0, 41.0)
## 盘旋模拟参数（与 bird_brain 的公式同口径）：半径 70、速度 320、CIRCLE_LEAD 1.25。
const CIRCLE_R := 70.0
const CIRCLE_OMEGA := 320.0 / 70.0 * 1.25
## 一圈有几个翻转（切向经过屏幕竖直时换边，一圈两次）。
const CIRCLE_FLIPS_PER_TURN := 2
const WATCHDOG_SECONDS := 90.0

const MODE_STRAIGHT := 0
const MODE_VERTICAL := 1
const MODE_DEADZONE := 2
const MODE_LONG_WOBBLE := 3
const MODE_CHATTER := 4
const MODE_REVERSE := 5
const MODE_CIRCLE := 6

var passCount := 0
var fail := 0
var firstFail := ""
var finished := false
## 盘旋模拟的当前相位（只有 MODE_CIRCLE 用）。
var circleAngle := 0.0


func _ready() -> void:
	ArmWatchdog()
	Run.call_deferred()


func Run() -> void:
	var _fx: Node2D = BIRD_FX.new()
	_fx.name = "BirdFlipProbeFx"
	add_child(_fx)
	# 表现层自己也会 _process；关掉它，由探针逐帧手动推，保证同一输入每次跑结果一样。
	_fx.set_process(false)
	var _spr: Sprite2D = _fx.get("_sprite") as Sprite2D
	Check(_spr != null, "spriteReady", "bird_fly_fx._ready 没有建出 Wings 精灵")
	if _spr == null:
		Finish()
		return

	# 先起飞跑一帧，让精灵挂上纹理（立绘几何要量图；没有纹理时退回画布尺寸）。
	_fx.call("StartAt", Vector2.ZERO, 1.0)
	_fx.call("Process", DT)
	# _fade 只会由 _process 推进：它没动就说明"手动逐帧"这条路不通，后面的断言全不算数。
	Check(float(_fx.get("fade")) > 0.0, "processHook",
		"直接调 _process 没生效（_fade 没走表），探针的逐帧推进不成立")
	CheckSpriteGeometry(_fx, _spr)
	CheckInputs()

	var _bad := 0
	var _mismatch := 0

	# a) 正上/正下：屏幕横向 = x - y = 0。
	var _straight := Fresh(_fx, 90, MODE_VERTICAL)
	_bad += int(_straight["badHeading"])
	_mismatch += int(_straight["mismatch"])
	Check(int((_straight["flips"] as Array).size()) == 0, "aVerticalNoFlip",
		"正上/正下飞翻了 %d 次（%s）" % [(_straight["flips"] as Array).size(), str(_straight["flips"])])

	# b) 横向比例 ±0.112（< 死区 0.12）：瞄准点在竖直两侧小幅摆动。
	var _dead := Fresh(_fx, 120, MODE_DEADZONE)
	_bad += int(_dead["badHeading"])
	_mismatch += int(_dead["mismatch"])
	Check(int((_dead["flips"] as Array).size()) == 0, "bDeadzoneNoFlip",
		"120 帧里翻了 %d 次（%s）" % [(_dead["flips"] as Array).size(), str(_dead["flips"])])

	# c) 同样的比例、航程拉到四千像素：横向差 380 像素，旧实现会逐帧翻。
	var _far := Fresh(_fx, 120, MODE_LONG_WOBBLE)
	_bad += int(_far["badHeading"])
	_mismatch += int(_far["mismatch"])
	Check(int((_far["flips"] as Array).size()) == 0, "cLongLegNoFlip",
		"远瞄准点小幅摆动翻了 %d 次（%s）" % [(_far["flips"] as Array).size(), str(_far["flips"])])

	# d) 瞄准点真的在两侧大幅跳（横向比例 ±0.90）：只许限频，不许连成闪烁。
	var _chatter := Fresh(_fx, 180, MODE_CHATTER)
	_bad += int(_chatter["badHeading"])
	_mismatch += int(_chatter["mismatch"])
	var _chFlips: Array = _chatter["flips"]
	var _chLimit := int(180.0 * DT / FACE_FLIP_GAP) + 2
	Check(not _chFlips.is_empty(), "d1ChatterStillFlips", "3 秒里一次都没翻，限频把朝向锁死了")
	Check(_chFlips.size() <= _chLimit, "d2ChatterRate",
		"3 秒翻了 %d 次（上限 %d）" % [_chFlips.size(), _chLimit])
	var _chGap := MinGap(_chFlips)
	Check(_chGap >= 19, "d3ChatterGap",
		"最短间隔 %d 帧（%.3f 秒），要求不低于 %.2f 秒" % [_chGap, _chGap * DT, FACE_FLIP_GAP])

	# e) 盘旋两圈：每圈两次翻转，且不在 X=0 那一段连翻。
	var _turns := 2
	var _circleFrames := int(round(TAU * _turns / CIRCLE_OMEGA / DT))
	# 起点相位取"切向 X 朝右"（和起飞的 +1 一致），两圈里正好过四次 X=0。
	circleAngle = deg_to_rad(225.0)
	var _circle := Sim(_fx, _circleFrames, MODE_CIRCLE)
	_bad += int(_circle["badHeading"])
	_mismatch += int(_circle["mismatch"])
	var _cFlips: Array = _circle["flips"]
	var _want := CIRCLE_FLIPS_PER_TURN * _turns
	Check(_cFlips.size() >= _want - 1 and _cFlips.size() <= _want + 1, "e1CircleFlips",
		"%d 帧（%d 圈）翻了 %d 次，应为 %d 次左右" % [_circleFrames, _turns, _cFlips.size(), _want])
	Check(MinGap(_cFlips) >= 3, "e2CircleNoDoubleFlip",
		"盘旋时两次翻转只隔 %d 帧，会在竖直那一段连翻" % MinGap(_cFlips))
	# 最后一段切向朝屏幕右侧（起点相位 + 两整圈）：朝向必须已经翻回右。
	Check(float(_fx.call("Heading")) > 0.0, "e3CircleFinalHeading",
		"盘旋结束时朝向 %s 与切向（屏幕右）相反" % str(_fx.call("Heading")))

	# f) 真调头：先翻到左，再要求朝右——限频只延迟 0.35 秒，不许永远不翻。
	var _rev := Fresh(_fx, 60, MODE_REVERSE)
	_bad += int(_rev["badHeading"])
	_mismatch += int(_rev["mismatch"])
	var _rFlips: Array = _rev["flips"]
	var _okGap := _rFlips.size() == 2
	if _okGap:
		_okGap = int(_rFlips[0]) == 0 and int(_rFlips[1]) >= 19 and int(_rFlips[1]) <= 25
	Check(_okGap, "f1ReverseNotWedged", "调头翻转帧 %s，应为 [0, 19..25]" % str(_rFlips))
	Check(float(_fx.call("Heading")) > 0.0, "f2ReverseHeading",
		"调头后朝向应为 +1，实际 %s" % str(_fx.call("Heading")))

	# g) 直飞：屏幕横向比例 0.73，朝向应当一直不动。
	var _straightLeg := Fresh(_fx, 90, MODE_STRAIGHT)
	_bad += int(_straightLeg["badHeading"])
	_mismatch += int(_straightLeg["mismatch"])
	Check(int((_straightLeg["flips"] as Array).size()) == 0, "gStraightNoFlip",
		"直飞也翻了 %d 次（%s）" % [(_straightLeg["flips"] as Array).size(), str(_straightLeg["flips"])])

	Check(_bad == 0, "hHeadingIsPmOne", "有 %d 帧朝向不是 ±1" % _bad)
	# 朝向只有一个状态：精灵的 flip_h 必须每帧都跟着 heading 走（不许身体翻了头没翻）。
	Check(_mismatch == 0, "iFlipMatchesHeading",
		"有 %d 帧 flip_h 与 heading 不一致" % _mismatch)
	Finish()


## 立绘几何：只有一层、绕翻转轴对称、画布横向正中。
func CheckSpriteGeometry(fx: Node2D, spr: Sprite2D) -> void:
	var _layers := 0
	for _child in fx.get_children():
		if _child is Sprite2D:
			_layers += 1
	Check(_layers == 1, "g1SingleArtLayer",
		"bird_fly_fx 下有 %d 个 Sprite2D，多一层就可能出现身体和头不同步" % _layers)

	var _texW := ART_SIZE.x
	if spr.texture == null:
		print("PROBE 立绘 SKIP：纹理没加载（headless 未导入），只按画布尺寸 %s 判" % str(ART_SIZE))
	else:
		_texW = float(spr.texture.get_size().x)
		Check(spr.texture.get_size() == ART_SIZE, "g2ArtSize",
			"画布 %s，探针按 %s 判" % [str(spr.texture.get_size()), str(ART_SIZE)])
	# 画布横向中心 = 翻转轴（节点原点）：否则 flip_h 会把整只鸟横移一个画布宽。
	var _centerX := float(spr.offset.x)
	if not bool(spr.centered):
		_centerX += _texW * 0.5
	Check(absf(_centerX) <= 1.0, "g3FlipAxisCentered",
		"立绘横向中心离翻转轴 %.2f 像素（offset=%s centered=%s），翻一下整只鸟就横移这么多"
			% [_centerX, str(spr.offset), str(spr.centered)])

	# 美术本体也得在画布横向正中，offset.x = 0 才是对的。
	if spr.texture == null:
		return
	var _image := spr.texture.get_image()
	if _image == null:
		return
	var _used := _image.get_used_rect()
	if _used.size.x <= 0:
		return
	var _artCenter := float(_used.position.x) + float(_used.size.x) * 0.5
	var _canvasCenter := float(_image.get_size().x) * 0.5
	Check(absf(_artCenter - _canvasCenter) <= 1.5, "g4ArtCentered",
		"鸟身在图里偏了 %.2f 像素（used=%s，画布宽 %d）"
			% [_artCenter - _canvasCenter, str(_used), _image.get_size().x])


## 先确认探针喂的输入确实落在它声称的区间里（常量改了要能立刻发现）。
func CheckInputs() -> void:
	var _deadRatio := LateralRatio(Leg(MODE_DEADZONE, 0))
	var _chatRatio := LateralRatio(Leg(MODE_CHATTER, 0))
	var _farLeg := Leg(MODE_LONG_WOBBLE, 0)
	Check(absf(_deadRatio) < FACE_MIN_SIN, "prepDeadzoneInput",
		"小摆动的横向比例 %.3f 不在死区 %.2f 以内" % [_deadRatio, FACE_MIN_SIN])
	Check(absf(_chatRatio) > FACE_HOLD_SIN, "prepChatterInput",
		"大幅跳的横向比例 %.3f 没有超过滞回 %.2f" % [_chatRatio, FACE_HOLD_SIN])
	Check(absf(_farLeg.x - _farLeg.y) > OLD_FACE_MIN_DX * 20.0, "prepLongWobbleInput",
		"远瞄准点的横向像素差 %.1f 太小，说明不了旧实现会翻" % absf(_farLeg.x - _farLeg.y))


## 每个场景都先重新起飞，把朝向/限频清干净。
func Fresh(fx: Node2D, frames: int, mode: int) -> Dictionary:
	fx.call("StartAt", Vector2.ZERO, 1.0)
	return Sim(fx, frames, mode)


func Sim(fx: Node2D, frames: int, mode: int) -> Dictionary:
	var _flips: Array = []
	var _mismatch := 0
	var _badHeading := 0
	var _prev := float(fx.call("Heading"))
	var _spr: Sprite2D = fx.get("_sprite") as Sprite2D
	for _i in frames:
		var _leg: Vector2
		if mode == MODE_CIRCLE:
			circleAngle += CIRCLE_OMEGA * DT
			_leg = Vector2(-sin(circleAngle), cos(circleAngle)) * CIRCLE_R
		else:
			_leg = Leg(mode, _i)
		Step(fx, _leg)
		var _h := float(fx.call("Heading"))
		if absf(_h) != 1.0:
			_badHeading += 1
		if absf(_h - _prev) > 0.5:
			_flips.append(_i)
			_prev = _h
		if _spr != null and bool(_spr.flip_h) != (_h < 0.0):
			_mismatch += 1
	return {"flips": _flips, "mismatch": _mismatch, "badHeading": _badHeading}


## 一帧：先迈一步，再按"目标点 - 脚点"给朝向，最后跑一次表现层，与 bird_brain 同序。
func Step(fx: Node2D, leg: Vector2) -> void:
	var _ground: Vector2 = fx.call("GroundPoint")
	var _target: Vector2 = _ground + leg
	fx.call("MoveTowardPoint", _target, SIM_SPEED, DT)
	var _groundNow: Vector2 = fx.call("GroundPoint")
	fx.call("FaceToward", _target - _groundNow)
	fx.call("Process", DT)


func Leg(mode: int, i: int) -> Vector2:
	var _even := i % 2 == 0
	match mode:
		MODE_STRAIGHT:
			return Vector2(1200.0, 300.0)
		MODE_VERTICAL:
			# 世界竖直：X=0，左右都合理，一次都不该翻。
			return Vector2(0.0, 2000.0)
		MODE_DEADZONE:
			# X 比例 ±0.025（< 死区 0.03），世界竖直两侧的小摆动。
			return Vector2(50.0, 2000.0) if _even else Vector2(-50.0, 2000.0)
		MODE_LONG_WOBBLE:
			# X 比例 ±0.05（在死区和滞回之间），X 像素差 200；仍不该翻。
			return Vector2(200.0, 4000.0) if _even else Vector2(-200.0, 4000.0)
		MODE_CHATTER:
			# X 比例 ±0.995：瞄准点真在两侧跳。
			return Vector2(2000.0, 200.0) if _even else Vector2(-2000.0, 200.0)
		MODE_REVERSE:
			# 第一帧要求朝左，之后一片朝右：测限频会不会把朝向卡死。
			return Vector2(-2000.0, 0.0) if i == 0 else Vector2(2000.0, 0.0)
	return Vector2.ZERO


func LateralRatio(leg: Vector2) -> float:
	var _legLen := leg.length()
	if _legLen < 0.001:
		return 0.0
	return leg.x / _legLen


func MinGap(flips: Array) -> int:
	if flips.size() < 2:
		return 1 << 20
	var _best := 1 << 20
	for _i in range(1, flips.size()):
		_best = mini(_best, int(flips[_i]) - int(flips[_i - 1]))
	return _best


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
