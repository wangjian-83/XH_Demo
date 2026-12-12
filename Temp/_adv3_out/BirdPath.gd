extends RefCounted

## 飞鸟整段轨迹：出生时一次算完，之后执行器只做“沿曲线走”。
##
## 坐标系：在屏幕空间（u = x − y，v = x + y）里按曲率积分，再换回世界坐标。
## 等距视角里屏幕上的一个圆，在世界坐标里正好是一格压扁的椭圆——就是盘旋该有的样子；
## 反过来在世界坐标里画圆，屏幕上会变成一个歪的斜椭圆，不像鸟。
##
## 为什么不会出现折线/突然折返：整条轨迹是一条曲率连续的曲线，并且每一步的转角都被
## 最小转弯半径卡死（每 12 屏幕像素最多转 2.9°）。没有“取下一段目标点”这种一步一跳的
## 操作，朝向是积出来的，也就没有可以突然反向的地方。
##
## 九种轨迹对应两张草图：KIND_STRAIGHT..KIND_HOP 是图 1 的七种滑行段
## （长弧、短弧、S、双弯、大弯掠过、短跳、近似直飞），
## KIND_ORBIT / KIND_SPIRAL 是图 2 的两种盘旋（椭圆绕圈 / 半径一圈比一圈小）。
##
## 采样点等弧长（屏幕弧长），执行器顺着点走即可；点列本身带“还剩多远”。

## 图 1 的七种滑行段。
const KIND_STRAIGHT := 0
const KIND_LONG_ARC := 1
const KIND_SHORT_ARC := 2
const KIND_S_CURVE := 3
const KIND_DOUBLE_BEND := 4
const KIND_SWOOP := 5
const KIND_HOP := 6
## 图 2 的两种盘旋。
const KIND_ORBIT := 7
const KIND_SPIRAL := 8
## 贴到地图边时用来转回图内的平滑掉头：一条大半径的 180° 弧，不是急折返。
## 不进随机抽表——它是执行器的兜底，不是“刷出时抽到的一种”。
const KIND_TURN_BACK := 9
## 严格笔直：曲率恒为 0，屏幕上就是一条直线。只给"从屏外横穿到屏内"的进场段用。
const KIND_PLUMB := 10
## 抽轨迹时先抽这张表（出生/换段的默认口径）。
const KINDS := [KIND_STRAIGHT, KIND_LONG_ARC, KIND_SHORT_ARC, KIND_S_CURVE,
	KIND_DOUBLE_BEND, KIND_SWOOP, KIND_HOP, KIND_ORBIT, KIND_SPIRAL]
## 只在大范围巡飞里抽的“滑行段”（不含盘旋：盘旋要单独压缩长，观感和速度都不一样）。
const CRUISE_KINDS := [KIND_STRAIGHT, KIND_LONG_ARC, KIND_SHORT_ARC, KIND_S_CURVE,
	KIND_DOUBLE_BEND, KIND_SWOOP, KIND_HOP]
## 盘旋类。
const CIRCLE_KINDS := [KIND_ORBIT, KIND_SPIRAL]
## 面板勾选用的稳定 id -> 形状常量（11-03 参数化：鸟件按 id 白名单抽，不按序号抽，
## 以后这里加一种，已经存过的地图 JSON 里那些 id 不会错位）。
## 三种"环"（loop_small / loop_big / spiral）不在此表里选滑行段，走下面三个环线构建器。
const SHAPE_IDS := {
	"straight": KIND_STRAIGHT,
	"longArc": KIND_LONG_ARC,
	"shortArc": KIND_SHORT_ARC,
	"sCurve": KIND_S_CURVE,
	"doubleBend": KIND_DOUBLE_BEND,
	"swoop": KIND_SWOOP,
	"hop": KIND_HOP,
}
## 环线三档的 id（顺序与面板上的勾选同一份）。
const LOOP_SMALL_ID := "loopSmall"
const LOOP_BIG_ID := "loopBig"
const SPIRAL_ID := "spiral"
const LOOP_IDS := [LOOP_SMALL_ID, LOOP_BIG_ID, SPIRAL_ID]
## 收小盘旋每往里卷一圈，半径乘这个倍率（0.7 = 第二圈是头一圈的七成）。
const SPIRAL_SHRINK := 0.7

## 相邻采样点的屏幕弧长（像素）。世界坐标里约 8.5 像素，一帧一步左右。
const STEP := 12.0
## 最小转弯半径（屏幕像素）：每步转角 = STEP / 半径，600 像素对应 1.15°，
## 离“看得出折线”的门槛很远。盘旋收得最紧到 240（1.6° 一步），仍然连续。
const MIN_RADIUS := 240.0
## 玩家要的“S 形但不折返”：单段滑行总转角上限 100°，再多就成绕圈了。
const MAX_CRUISE_TURN := deg_to_rad(100.0)
## 起点到终点至少这么远，否则这条轨迹没意义（世界像素）。
const MIN_LENGTH := 260.0

## 屏幕空间 <-> 世界坐标（等距）：屏幕横 = x − y，屏幕纵 = x + y。
static func ToScreen(world: Vector2) -> Vector2:
	return Vector2(world.x - world.y, world.x + world.y)


static func ToWorld(screen: Vector2) -> Vector2:
	return Vector2((screen.x + screen.y) * 0.5, (screen.y - screen.x) * 0.5)


## 世界方向 -> 屏幕方向（同一个线性变换，长度变成 √2 倍）。只用来取初始角。
static func ScreenDir(worldDir: Vector2) -> Vector2:
	var _s := Vector2(worldDir.x - worldDir.y, worldDir.x + worldDir.y)
	if _s.length() < 0.0001:
		return Vector2.RIGHT
	return _s.normalized()


## 造一条轨迹。
##   kind      : KINDS 里的一个
##   start     : 世界坐标起点（鸟的脚点）
##   heading   : 世界方向（此刻朝哪）；零向量表示随便
##   length    : 期望世界长度（像素）；盘旋类只用它兜底，实际长度由圈数决定
##   bounds    : 允许活动的世界矩形；越界就截断（传空 Rect2 表示不限制）
##   side      : 0 = 随机转向；+1/-1 强制往哪边弯（贴边掉头用）
## 返回 { "kind", "points": PackedVector2Array（世界坐标、等弧长）, "dir": 末段世界方向,
##        "length": 实际世界长度, "truncated": 是否被地图边界截断 }
static func Build(kind: int, start: Vector2, heading: Vector2, length: float,
		bounds: Rect2 = Rect2(), side: float = 0.0) -> Dictionary:
	var _conf := Conf(kind, maxf(length, MIN_LENGTH), side)
	var _screenLen: float = _conf["screenLen"]
	return Integrate(kind, start, heading, _screenLen, _conf, bounds)


## A→B 之间的整段轨迹：A、B 是触发时取定的两个点（横跨屏幕），
## 形状仍然是那几种（弧、S、双弯、掠过…），数学上写成"弦 + 有界横向包络"：
##   p(u) = A + (B−A)·u + 法线 · 振幅 · 包络(u)，包络(0) = 包络(1) = 0
## 所以两端严格落在 A、B 上，中途只有平顺的横向偏移，既不会折返也不会出现折角。
## max_bow 是横向振幅的上限（世界像素，传 0 表示不额外限制），
## 由调用方按视野高度给——保证整条弧不会自己拱出画面。
static func BuildBetween(kind: int, a: Vector2, b: Vector2, maxBow := 0.0) -> Dictionary:
	var _chord := b - a
	var _length := _chord._length()
	if _length < 1.0:
		return {"kind": kind, "points": PackedVector2Array([a, b]), "dir": Vector2.RIGHT,
			"length": 0.0, "truncated": false}
	var _dir := _chord / _length
	var _normal := Vector2(-_dir.y, _dir.x)
	var _amp := BowAmplitude(kind, _length, maxBow)
	var _step := STEP / sqrt(2.0)
	var _n := maxi(int(round(_length / _step)), 8)
	var _points := PackedVector2Array()
	for _i in range(_n + 1):
		var _u := float(_i) / float(_n)
		_points.append(a + _chord * _u + _normal * _amp * Bore(kind, _u))
	return {
		"kind": kind,
		"points": _points,
		"dir": _dir,
		"length": _length,
		"truncated": false,
	}


## 小水滴环（现有效果，保留）：A→P2→（P2 到 P4 之间绕 turns 圈，环落在 A→B 线上方）→P4→B。
## 局部坐标：x 沿 P2→P4 的弦，y 沿"屏幕向上"的法线；
##   x(t) = L*t + rx*sin(2π*turns*t)
##   y(t) = ry*(1 - cos(2π*turns*t))
## 两端 x 切线沿弦、y 切线为 0，所以 A→P2 / P4→B 能顺接。
static func BuildLoopRoute(a: Vector2, p2: Vector2, p4: Vector2, b: Vector2,
		turns: int, rx: float, ry: float) -> PackedVector2Array:
	var _out := PackedVector2Array()
	var _chord := p4 - p2
	var _length := _chord._length()
	if _length < 1.0:
		_out.append(a)
		_out.append(p2)
		_out.append(b)
		return _out
	var _dir := _chord / _length
	# 法线取"屏幕向上"的那一侧：世界 y 更小。
	var _n := Vector2(-_dir.y, _dir.x)
	if _n.y > 0.0:
		_n = -_n
	var _loops := maxi(turns, 1)
	var _arc := TAU * float(_loops) * maxf(rx, ry) * 1.6
	var _count := maxi(int(round(_arc / STEP)), 48)
	_out.append(a)
	_out.append(p2)
	for _i in range(1, _count + 1):
		var _t := float(_i) / float(_count)
		var _ang := TAU * float(_loops) * _t
		var _lx := _length * _t + rx * sin(_ang)
		var _ly := ry * (1.0 - cos(_ang))
		_out.append(p2 + _dir * _lx + _n * _ly)
	_out.append(b)
	return _out


## 收小盘旋（面板第十条，图 2 下面那种往里卷的）：和小水滴环同一条弦、同一套顺接，
## 只是每绕完一圈把环的半径乘一次 SPIRAL_SHRINK 往里收。端点性质不变：
## t=1 时 sin/cos 归零，落点仍是 P4，所以 A→P2 与 P4→B 照样接得上。
static func BuildSpiralLoopRoute(a: Vector2, p2: Vector2, p4: Vector2, b: Vector2,
		turns: int, rx: float, ry: float) -> PackedVector2Array:
	var _out := PackedVector2Array()
	var _chord := p4 - p2
	var _length := _chord._length()
	if _length < 1.0:
		_out.append(a)
		_out.append(p2)
		_out.append(b)
		return _out
	var _dir := _chord / _length
	var _n := Vector2(-_dir.y, _dir.x)
	if _n.y > 0.0:
		_n = -_n
	var _loops := maxi(turns, 1)
	var _arc := TAU * float(_loops) * maxf(rx, ry) * 1.6
	var _count := maxi(int(round(_arc / STEP)), 48)
	_out.append(a)
	_out.append(p2)
	for _i in range(1, _count + 1):
		var _t := float(_i) / float(_count)
		var _ang := TAU * float(_loops) * _t
		# 只收"绕出去"的那部分半径，沿弦往前走的那分量不动：否则圈会缩成倒退。
		var _shrink := pow(SPIRAL_SHRINK, float(int(_ang / TAU)))
		var _lx := _length * _t + rx * _shrink * sin(_ang)
		var _ly := ry * _shrink * (1.0 - cos(_ang))
		_out.append(p2 + _dir * _lx + _n * _ly)
	_out.append(b)
	return _out


## 大盘旋（新增，补一种形状）：P2 沿一个**大椭圆**绕 turns 圈到 P4，再从 P4→B。
## P2/P4 固定在椭圆下沿（A→B 线的 2/5、4/5），椭圆中心在弦中点上方 H：
##   H = ry * sqrt(1 - (chord/2/rx)^2)
## 路径先从 P2 沿下沿短弧到 P4，再绕 turns 整圈回到 P4；这样 P2/P4 的进出
## 切线沿下沿、A→P2 / P4→B 能接上，rx/ry 取到上限时就是图里那种撑满视野的大椭圆。
## rx/ry 是半宽/半高（世界像素）；rx 必须大于半弦长。
static func BuildOvalLoopRoute(a: Vector2, p2: Vector2, p4: Vector2, b: Vector2,
		turns: int, rx: float, ry: float) -> PackedVector2Array:
	var _out := PackedVector2Array()
	var _chord := p4 - p2
	var _length := _chord._length()
	var _half := _length * 0.5
	if _length < 1.0 or rx <= _half or ry <= 0.0:
		_out.append(a)
		_out.append(p2)
		_out.append(b)
		return _out
	var _dir := _chord / _length
	var _n := Vector2(-_dir.y, _dir.x)
	if _n.y > 0.0:
		_n = -_n
	var _ratio := clampf(_half / rx, -1.0, 1.0)
	var _h := ry * sqrt(maxf(1.0 - _ratio * _ratio, 0.0))
	var _center := (p2 + p4) * 0.5 + _n * _h
	var _theta2 := atan2(-_h / ry, -_half / rx)
	var _theta4 := atan2(-_h / ry, _half / rx)
	var _arc := _theta4 - _theta2
	if _arc < 0.0:
		_arc += TAU
	var _total := _arc + TAU * float(maxi(turns, 1))
	var _count := maxi(int(round(_total * maxf(rx, ry) / STEP)), 64)
	_out.append(a)
	_out.append(p2)
	for _i in range(1, _count + 1):
		var _t := float(_i) / float(_count)
		var _ang := _theta2 + _total * _t
		var _local := Vector2(rx * cos(_ang), ry * sin(_ang))
		_out.append(_center + _dir * _local.x + _n * _local.y)
	_out.append(b)
	return _out


## 横向振幅（世界像素）：以弦长的固定比例为准，再被 max_bow 与最小转弯半径夹住。
static func BowAmplitude(kind: int, length: float, maxBow: float) -> float:
	var _frac := 0.09
	match kind:
		KIND_STRAIGHT:
			_frac = 0.035
		KIND_LONG_ARC:
			_frac = 0.09
		KIND_SHORT_ARC:
			_frac = 0.12
		KIND_S_CURVE:
			_frac = 0.075
		KIND_DOUBLE_BEND:
			_frac = 0.10
		KIND_SWOOP:
			_frac = 0.15
		KIND_HOP:
			_frac = 0.055
		_:
			_frac = 0.09
	var _amp := length * _frac
	if maxBow > 0.0:
		_amp = minf(_amp, maxBow)
	# 曲率上限：弦长 L、振幅 A 的正弦弧，最大曲率约 A·π²/L²，要求 ≤ 1/MIN_RADIUS。
	var _limit := MIN_RADIUS * (length / PI) * (length / PI)
	return minf(_amp, _limit)


## 横向包络：两端必须为 0，中段在 ±1 之间摆动；形状决定"是哪一种轨迹"。
static func Bore(kind: int, u: float) -> float:
	match kind:
		KIND_STRAIGHT:
			return sin(PI * u) * 0.35
		KIND_LONG_ARC:
			return sin(PI * u)
		KIND_SHORT_ARC:
			return sin(PI * u) * 1.35
		KIND_S_CURVE:
			# 一弯接一反弯：整条线在中线两侧各鼓一次。
			return sin(TAU * u) * 0.9
		KIND_DOUBLE_BEND:
			# 两个同向鼓包：鼓一下、略收、再鼓一下，全程不反向。
			return sin(PI * u) * (0.55 + 0.45 * cos(TAU * u))
		KIND_SWOOP:
			# 掠过去：中段拱得最高，两头平顺。
			return sin(PI * u) * 1.7
		KIND_HOP:
			return sin(PI * u) * 0.6
		KIND_ORBIT, KIND_SPIRAL:
			return sin(PI * u)
	return sin(PI * u)


## 每条轨迹抽参数：总转角、由弧长反推的半径、屏幕弧长。全部在这里，_integrate 只管走。
## 半径一律由“弧长 ÷ 转角”反推，转角再反过来受 MIN_RADIUS 封顶——
## 所以最小转弯半径是硬保证，不是注释里的一句话。
static func Conf(kind: int, length: float, side: float = 0.0) -> Dictionary:
	# 世界长度 -> 屏幕弧长（√2 倍）。
	var _screenLen := maxf(length * sqrt(2.0), 220.0)
	var _turn := 0.0
	var _sign := 1.0 if randf() < 0.5 else -1.0
	if side != 0.0:
		_sign = 1.0 if side > 0.0 else -1.0
	var _radius := 0.0
	match kind:
		KIND_STRAIGHT:
			# 几乎直飞：只在中段鼓一个极浅的包。
			_turn = randf_range(0.08, 0.20) * _sign
		KIND_LONG_ARC:
			# 图 1 里最长的那几条：几十度的缓弯。
			_turn = randf_range(0.35, 0.75) * _sign
		KIND_SHORT_ARC:
			_turn = randf_range(0.55, 1.05) * _sign
		KIND_S_CURVE:
			# 一个弯接一个反弯：曲率按余弦过零，总转角正负抵消。
			_turn = randf_range(0.45, 0.85) * _sign
		KIND_DOUBLE_BEND:
			# 两段同向缓弯、中间只是略直一点：不掉头，只是“走走又弯一下”。
			_turn = randf_range(0.45, 0.80) * _sign
		KIND_SWOOP:
			# 转得最多的一种滑行段：掠过去的时候侧过身，跟草图里那几个大弧一样。
			_turn = randf_range(0.90, 1.50) * _sign
		KIND_HOP:
			# 短跳：一小段弧就收，长度按比例缩（但不许短过 MIN_LENGTH）。
			_turn = randf_range(0.30, 0.60) * _sign
			_screenLen = maxf(_screenLen * 0.45, MIN_LENGTH * sqrt(2.0))
		KIND_ORBIT:
			# 椭圆盘绕：屏幕空间是正圆，世界坐标里就是压扁的椭圆（图 2 上面那种）。
			# 盘旋的长度由圈数和半径决定，不跟巡飞航程走。
			_radius = randf_range(280.0, 430.0)
			_turn = float(randi_range(1, 2)) * TAU * _sign
			_screenLen = absf(_turn) * _radius
		KIND_SPIRAL:
			# 收拢盘旋：半径一圈比一圈小（图 2 下面那种往里卷的）。
			_radius = randf_range(340.0, 470.0)
			_turn = float(randi_range(1, 2)) * TAU * _sign
			_screenLen = absf(_turn) * _radius * 0.78
		KIND_TURN_BACK:
			# 贴边掉头：半径很大的 180° 弧，沿着当前航向平滑转回图内。
			_radius = randf_range(700.0, 900.0)
			_turn = PI * randf_range(0.92, 1.02) * _sign
			_screenLen = absf(_turn) * _radius
		KIND_PLUMB:
			# 零曲率直线：屏幕上没有任何弯曲，进场段用它才是一条水平横穿。
			_turn = 0.0
	# 滑行类的总转角封顶：再多就成绕圈，不是“飞过一段”。
	if CRUISE_KINDS.has(kind):
		_turn = clampf(_turn, -MAX_CRUISE_TURN, MAX_CRUISE_TURN)
		# 弧长定了、转角定了，半径就是弧长 ÷ 转角；转得太急就把转角压下来。
		_radius = _screenLen / maxf(absf(_turn), 0.0001)
		if _radius < MIN_RADIUS:
			_radius = MIN_RADIUS
			_turn = _sign * _screenLen / _radius
	return {
		"radius": _radius,
		"turn": _turn,
		"screenLen": _screenLen,
		"kind": kind,
	}


## 按曲率积分出等弧长点列。
## 曲率 κ(u) 对 u 连续，积分时 a += κ * STEP，每一步转角都是 STEP / 半径，
## 所以整条线只有曲率变化、没有拐角，也没有可以瞬间反向的地方。
static func Integrate(kind: int, start: Vector2, heading: Vector2,
		screenLen: float, conf: Dictionary, bounds: Rect2) -> Dictionary:
	var _radius: float = conf["radius"]
	var _turn: float = conf["turn"]
	var _n := maxi(int(round(screenLen / STEP)), 6)
	var _p := ToScreen(start)
	var _dir := ScreenDir(heading)
	var _a := atan2(_dir.y, _dir.x)
	var _points := PackedVector2Array()
	_points.append(start)
	var _truncated := false
	for _i in range(1, _n + 1):
		var _u := float(_i) / float(_n)
		var _kappa := Kappa(kind, _u, _radius, _turn, screenLen)
		_a += _kappa * STEP
		_p += Vector2(cos(_a), sin(_a)) * STEP
		var _world := ToWorld(_p)
		if bounds.size.x > 0.0 and bounds.size.y > 0.0 and not bounds.has_point(_world):
			_truncated = true
			break
		_points.append(_world)
	if _points.size() < 2:
		_points.append(start + Vector2.RIGHT)
	var _endDir := ScreenToWorldDir(Vector2(cos(_a), sin(_a)))
	# 点列是屏幕等弧长的：世界长度 = 段数 × 每步世界步长。
	var _outLen := float(_points.size() - 1) * STEP / sqrt(2.0)
	return {
		"kind": kind,
		"points": _points,
		"dir": _endDir,
		"length": _outLen,
		"truncated": _truncated,
	}


## 曲率（1/屏幕像素）。u ∈ (0,1] 是这一段的进度。
## 返回值一律夹在 ±1/MIN_RADIUS 内：这是“没有生硬折线”的硬保证，
## 形状包络怎么设计都不会突破最小转弯半径。
static func Kappa(kind: int, u: float, radius: float, turn: float, screenLen: float) -> float:
	# 总转角 / 总弧长 = 平均曲率；各形状只是在平均曲率上乘一个形状包络。
	var _base := turn / maxf(screenLen, 1.0)
	var _raw := _base
	match kind:
		KIND_LONG_ARC, KIND_SHORT_ARC, KIND_HOP, KIND_ORBIT, KIND_TURN_BACK:
			_raw = _base
		KIND_PLUMB:
			_raw = 0.0
		KIND_STRAIGHT:
			# 中段鼓包：两端是直的，看起来才像“径直掠过”。
			_raw = _base * sin(PI * u) * 1.6
		KIND_S_CURVE:
			# 先一个弯、后一个反弯，曲率在 u = 0.5 过零；总转角正负抵消。
			_raw = _base * cos(PI * u) * 1.6
		KIND_DOUBLE_BEND:
			# 两个同向鼓包：弯一下、略直、再弯一下，全程不反向。
			_raw = _base * (0.55 + 0.9 * sin(2.0 * PI * u))
		KIND_SWOOP:
			# 掠过去：中段转得最狠，两头平顺。
			_raw = _base * (0.35 + 1.3 * sin(PI * u))
		KIND_SPIRAL:
			# 半径一圈比一圈小：曲率随进度变紧。
			_raw = _base * (0.7 + 1.1 * u)
	var _cap := 1.0 / MIN_RADIUS
	return clampf(_raw, -_cap, _cap)


## 屏幕方向 -> 世界方向（转回来，长度归一）。
static func ScreenToWorldDir(screen: Vector2) -> Vector2:
	var _w := ToWorld(screen)
	if _w.length() < 0.0001:
		return Vector2.RIGHT
	return _w.normalized()
