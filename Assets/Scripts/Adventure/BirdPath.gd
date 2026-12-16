extends RefCounted

# 飞鸟整段轨迹,出生时一次算完,之后执行器只做沿曲线走.

# 图 1 的七种滑行段,包含直线,长弧,短弧,S 形,双弯,掠飞和短跳.
const KIND_STRAIGHT := 0
# 长弧滑行段,缓弯飞过一段.
const KIND_LONG_ARC := 1
# 短弧滑行段,转弯更明显.
const KIND_SHORT_ARC := 2
# S 形滑行段,先弯向一侧再反弯回来.
const KIND_S_CURVE := 3
# 双弯滑行段,两段同向弯曲中间略直.
const KIND_DOUBLE_BEND := 4
# 掠飞滑行段,侧身掠过大弧.
const KIND_SWOOP := 5
# 短跳滑行段,一小段弧就收.
const KIND_HOP := 6
# 图 2 的两种盘旋,椭圆盘绕和收拢螺旋.
const KIND_ORBIT := 7
# 收拢螺旋,半径一圈比一圈小.
const KIND_SPIRAL := 8
# 贴到地图边时用来转回图内的平滑掉头,一条大半径的 180 度弧,不是急折返.
const KIND_TURN_BACK := 9
# 严格笔直,曲率恒为 0,屏幕上就是一条直线.
const KIND_PLUMB := 10
# 抽轨迹时先抽这张表,出生和换段的默认形状都在这里.
const KINDS := [KIND_STRAIGHT, KIND_LONG_ARC, KIND_SHORT_ARC, KIND_S_CURVE,
	KIND_DOUBLE_BEND, KIND_SWOOP, KIND_HOP, KIND_ORBIT, KIND_SPIRAL]
# 只在大范围巡飞里抽的滑行段,不含盘旋,盘旋要单独压缩长度,观感和速度都不一样.
const CRUISE_KINDS := [KIND_STRAIGHT, KIND_LONG_ARC, KIND_SHORT_ARC, KIND_S_CURVE,
	KIND_DOUBLE_BEND, KIND_SWOOP, KIND_HOP]
# 盘旋类形状,包含椭圆盘绕和收拢螺旋.
const CIRCLE_KINDS := [KIND_ORBIT, KIND_SPIRAL]
# 面板勾选用的稳定 id 到形状常量的映射,鸟件按 id 白名单抽,不按序号抽,以后这里加一种,已经存过的地图 JSON 里那些 id 不会错位.
const SHAPE_IDS := {
	"straight": KIND_STRAIGHT,
	"longArc": KIND_LONG_ARC,
	"shortArc": KIND_SHORT_ARC,
	"sCurve": KIND_S_CURVE,
	"doubleBend": KIND_DOUBLE_BEND,
	"swoop": KIND_SWOOP,
	"hop": KIND_HOP,
}
# 环线三档的 id,顺序与面板上的勾选同一份.
const LOOP_SMALL_ID := "loopSmall"
# 大盘旋环线的稳定 id.
const LOOP_BIG_ID := "loopBig"
# 收拢螺旋环线的稳定 id.
const SPIRAL_ID := "spiral"
# 三种环线 id 的列表,顺序和面板一致.
const LOOP_IDS := [LOOP_SMALL_ID, LOOP_BIG_ID, SPIRAL_ID]
# 收小盘旋每往里卷一圈,半径乘这个倍率,0.7 表示第二圈是头一圈的七成.
const SPIRAL_SHRINK := 0.7

# 相邻采样点的屏幕弧长(像素).
const STEP := 12.0
# 最小转弯半径(屏幕像素),每步转角等于 STEP 除以半径,600 像素对应 1.15 度,离看得出折线的门槛很远.
const MIN_RADIUS := 240.0
# 玩家要的 S 形但不折返,单段滑行总转角上限 100 度,再多就成绕圈了.
const MAX_CRUISE_TURN := deg_to_rad(100.0)
# 起点到终点至少这么远,否则这条轨迹没意义(世界像素).
const MIN_LENGTH := 260.0

# 屏幕空间与世界坐标的等距换算,屏幕横为 x 减 y,屏幕纵为 x 加 y.
static func ToScreen(world: Vector2) -> Vector2:
	return Vector2(world.x - world.y, world.x + world.y)


# 屏幕坐标转回世界坐标,是上面等距变换的逆运算.
static func ToWorld(screen: Vector2) -> Vector2:
	return Vector2((screen.x + screen.y) * 0.5, (screen.y - screen.x) * 0.5)


# 世界方向转到屏幕方向,用同一个线性变换,长度变成根号 2 倍.
static func ScreenDir(worldDir: Vector2) -> Vector2:
	# 把世界方向按等距变换转成屏幕方向向量.
	var _s := Vector2(worldDir.x - worldDir.y, worldDir.x + worldDir.y)
	if _s.length() < 0.0001:
		return Vector2.RIGHT
	return _s.normalized()


# 按形状和长度造一条轨迹,起点,航向,边界和弯曲方向都传进来.
static func Build(kind: int, start: Vector2, heading: Vector2, length: float,
		bounds: Rect2 = Rect2(), side: float = 0.0) -> Dictionary:
	# 先按形状和长度抽出半径,总转角,屏幕弧长等参数.
	var _conf := Conf(kind, maxf(length, MIN_LENGTH), side)
	# 取出屏幕弧长,积分时按它决定采样步数.
	var _screenLen: float = _conf["screenLen"]
	return Integrate(kind, start, heading, _screenLen, _conf, bounds)


# A 到 B 之间的整段轨迹,A 和 B 是触发时取定的两个点(横跨屏幕),形状仍然是弧,S 形,双弯,掠飞那几种,数学上写成弦加有界横向包络,p(u) 的两端严格落在 A 和 B 上,中途只有平顺的横向偏移,既不会折返也不会出现折角.
static func BuildBetween(kind: int, a: Vector2, b: Vector2, maxBow := 0.0) -> Dictionary:
	# A 到 B 的弦向量.
	var _chord := b - a
	# 弦长,太短时直接退化成两个端点.
	var _length := _chord.length()
	if _length < 1.0:
		return {"kind": kind, "points": PackedVector2Array([a, b]), "dir": Vector2.RIGHT,
			"length": 0.0, "truncated": false}
	# 沿弦方向的单位向量.
	var _dir := _chord / _length
	# 弦的法向量,用来加横向弯曲.
	var _normal := Vector2(-_dir.y, _dir.x)
	# 这条形状允许的横向振幅.
	var _amp := BowAmplitude(kind, _length, maxBow)
	# 世界空间里每一步的长度,屏幕步长除以根号 2.
	var _step := STEP / sqrt(2.0)
	# 采样段数至少 8 段,保证曲线够平滑.
	var _n := maxi(int(round(_length / _step)), 8)
	# 生成的轨迹点列,先放一个空数组.
	var _points := PackedVector2Array()
	# 逐段计算包络偏移,包括首尾两端点.
	for _i in range(_n + 1):
		# 当前进度,0 是 A 点,1 是 B 点.
		var _u := float(_i) / float(_n)
		_points.append(a + _chord * _u + _normal * _amp * Bore(kind, _u))
	return {
		"kind": kind,
		"points": _points,
		"dir": _dir,
		"length": _length,
		"truncated": false,
	}


# 小水滴环(现有效果,保留),A 到 P2 到绕 turns 圈的环再到 P4 最后到 B,环落在 A 到 B 线上方.
static func BuildLoopRoute(a: Vector2, p2: Vector2, p4: Vector2, b: Vector2,
		turns: int, rx: float, ry: float) -> PackedVector2Array:
	# 小水滴环的输出点列.
	var _out := PackedVector2Array()
	# P2 到 P4 的弦向量,环挂在这条弦上.
	var _chord := p4 - p2
	# 弦长,太短时只保留 A,P2,B 三个点.
	var _length := _chord.length()
	if _length < 1.0:
		_out.append(a)
		_out.append(p2)
		_out.append(b)
		return _out
	# 弦方向的单位向量.
	var _dir := _chord / _length
	# 法线取屏幕向上的那一侧,也就是世界 y 更小的方向.
	var _n := Vector2(-_dir.y, _dir.x)
	if _n.y > 0.0:
		_n = -_n
	# 至少绕一圈.
	var _loops := maxi(turns, 1)
	# 环的近似弧长,用来决定采样点数.
	var _arc := TAU * float(_loops) * maxf(rx, ry) * 1.6
	# 环的采样点数,至少 48 个.
	var _count := maxi(int(round(_arc / STEP)), 48)
	_out.append(a)
	_out.append(p2)
	# 沿环逐点采样,从第一点到整圈结束.
	for _i in range(1, _count + 1):
		# 环上的进度,0 到 1.
		var _t := float(_i) / float(_count)
		# 当前绕出的角度.
		var _ang := TAU * float(_loops) * _t
		# 沿弦方向的位置,叠上横向摆动的正弦分量.
		var _lx := _length * _t + rx * sin(_ang)
		# 环向上的高度,起点为 0,绕起后鼓起.
		var _ly := ry * (1.0 - cos(_ang))
		_out.append(p2 + _dir * _lx + _n * _ly)
	_out.append(b)
	return _out


# 收小盘旋(面板第十条,图 2 下面那种往里卷的),和小水滴环同一条弦,同一套顺接,只是每绕完一圈把环的半径乘一次收拢倍率往里收.
static func BuildSpiralLoopRoute(a: Vector2, p2: Vector2, p4: Vector2, b: Vector2,
		turns: int, rx: float, ry: float) -> PackedVector2Array:
	# 收小盘旋的输出点列.
	var _out := PackedVector2Array()
	# P2 到 P4 的弦向量.
	var _chord := p4 - p2
	# 弦长,太短时只保留三个端点.
	var _length := _chord.length()
	if _length < 1.0:
		_out.append(a)
		_out.append(p2)
		_out.append(b)
		return _out
	# 弦方向的单位向量.
	var _dir := _chord / _length
	# 弦的法向量,随后翻到屏幕向上那一侧.
	var _n := Vector2(-_dir.y, _dir.x)
	if _n.y > 0.0:
		_n = -_n
	# 至少绕一圈.
	var _loops := maxi(turns, 1)
	# 环的近似弧长,用来决定采样点数.
	var _arc := TAU * float(_loops) * maxf(rx, ry) * 1.6
	# 环的采样点数,至少 48 个.
	var _count := maxi(int(round(_arc / STEP)), 48)
	_out.append(a)
	_out.append(p2)
	# 沿收拢螺旋逐点采样.
	for _i in range(1, _count + 1):
		# 螺旋上的进度,0 到 1.
		var _t := float(_i) / float(_count)
		# 当前绕出的角度.
		var _ang := TAU * float(_loops) * _t
		# 只收绕出去的那部分半径,沿弦往前走的分量不动,否则圈会缩成倒退.
		var _shrink := pow(SPIRAL_SHRINK, float(int(_ang / TAU)))
		# 沿弦方向的位置,横向半径按圈数逐圈收缩.
		var _lx := _length * _t + rx * _shrink * sin(_ang)
		# 环向上的高度也随圈数收缩.
		var _ly := ry * _shrink * (1.0 - cos(_ang))
		_out.append(p2 + _dir * _lx + _n * _ly)
	_out.append(b)
	return _out


# 大盘旋(新增,补一种形状),P2 沿一个大椭圆绕 turns 圈到 P4,再从 P4 到 B.
static func BuildOvalLoopRoute(a: Vector2, p2: Vector2, p4: Vector2, b: Vector2,
		turns: int, rx: float, ry: float) -> PackedVector2Array:
	# 大盘旋的输出点列.
	var _out := PackedVector2Array()
	# P2 到 P4 的弦向量.
	var _chord := p4 - p2
	# 弦长,太短时只保留三个端点.
	var _length := _chord.length()
	# 半弦长,用来判断椭圆能不能盖住 P2 和 P4.
	var _half := _length * 0.5
	if _length < 1.0 or rx <= _half or ry <= 0.0:
		_out.append(a)
		_out.append(p2)
		_out.append(b)
		return _out
	# 弦方向的单位向量.
	var _dir := _chord / _length
	# 弦的法向量,随后翻到屏幕向上那一侧.
	var _n := Vector2(-_dir.y, _dir.x)
	if _n.y > 0.0:
		_n = -_n
	# 半弦长与椭圆横半轴的比值,用来求椭圆中心高度.
	var _ratio := clampf(_half / rx, -1.0, 1.0)
	# 椭圆中心到弦的垂直距离.
	var _h := ry * sqrt(maxf(1.0 - _ratio * _ratio, 0.0))
	# 椭圆的中心点.
	var _center := (p2 + p4) * 0.5 + _n * _h
	# P2 在椭圆上的起始角度.
	var _theta2 := atan2(-_h / ry, -_half / rx)
	# P4 在椭圆上的结束角度.
	var _theta4 := atan2(-_h / ry, _half / rx)
	# 从 P2 到 P4 沿椭圆要走过的角度差.
	var _arc := _theta4 - _theta2
	if _arc < 0.0:
		_arc += TAU
	# 总角度再加上整圈数,保证至少完整绕一圈.
	var _total := _arc + TAU * float(maxi(turns, 1))
	# 椭圆采样点数,至少 64 个.
	var _count := maxi(int(round(_total * maxf(rx, ry) / STEP)), 64)
	_out.append(a)
	_out.append(p2)
	# 沿椭圆逐点采样.
	for _i in range(1, _count + 1):
		# 椭圆上的进度,0 到 1.
		var _t := float(_i) / float(_count)
		# 当前椭圆参数角.
		var _ang := _theta2 + _total * _t
		# 椭圆局部坐标,再按弦方向和法线摆到世界坐标里.
		var _local := Vector2(rx * cos(_ang), ry * sin(_ang))
		_out.append(_center + _dir * _local.x + _n * _local.y)
	_out.append(b)
	return _out


# 横向振幅(世界像素),以弦长的固定比例为准,再被 maxBow 与最小转弯半径夹住.
static func BowAmplitude(kind: int, length: float, maxBow: float) -> float:
	# 默认振幅占弦长的比例,下面按形状覆盖.
	var _frac := 0.09
	match kind:
		# 直飞几乎不弯,振幅只取弦长的 3.5 个百分点.
		KIND_STRAIGHT:
			_frac = 0.035
		KIND_LONG_ARC:
			_frac = 0.09
		KIND_SHORT_ARC:
			_frac = 0.12
		KIND_S_CURVE:
			_frac = 0.075
		# 双弯和掠飞的振幅更大,短跳收得更紧,其余情况回到默认比例.
		KIND_DOUBLE_BEND:
			_frac = 0.10
		KIND_SWOOP:
			_frac = 0.15
		KIND_HOP:
			_frac = 0.055
		_:
			_frac = 0.09
	# 按形状比例算出初始振幅.
	var _amp := length * _frac
	if maxBow > 0.0:
		_amp = minf(_amp, maxBow)
	# 曲率上限,弦长为 L 振幅为 A 的正弦弧,最大曲率约 A 乘 pi 平方除以 L 平方,要求它不超过最小转弯半径的倒数.
	var _limit := MIN_RADIUS * (length / PI) * (length / PI)
	return minf(_amp, _limit)


# 横向包络,两端必须为 0,中段在正负 1 之间摆动.
static func Bore(kind: int, u: float) -> float:
	match kind:
		KIND_STRAIGHT:
			return sin(PI * u) * 0.35
		KIND_LONG_ARC:
			return sin(PI * u)
		KIND_SHORT_ARC:
			return sin(PI * u) * 1.35
		KIND_S_CURVE:
			# 一弯接一反弯,整条线在中线两侧各鼓一次.
			return sin(TAU * u) * 0.9
		KIND_DOUBLE_BEND:
			# 两个同向鼓包,鼓一下,略收,再鼓一下,全程不反向.
			return sin(PI * u) * (0.55 + 0.45 * cos(TAU * u))
		KIND_SWOOP:
			# 掠过去,中段拱得最高,两头平顺.
			return sin(PI * u) * 1.7
		KIND_HOP:
			return sin(PI * u) * 0.6
		KIND_ORBIT, KIND_SPIRAL:
			return sin(PI * u)
	return sin(PI * u)


# 每条轨迹抽参数,总转角,由弧长反推的半径,屏幕弧长.
static func Conf(kind: int, length: float, side: float = 0.0) -> Dictionary:
	# 世界长度换算成屏幕弧长,等距投影下是根号 2 倍.
	var _screenLen := maxf(length * sqrt(2.0), 220.0)
	# 这条轨迹的总转角,弧度制.
	var _turn := 0.0
	# 随机决定往左还是往右弯.
	var _sign := 1.0 if randf() < 0.5 else -1.0
	if side != 0.0:
		_sign = 1.0 if side > 0.0 else -1.0
	# 由总转角反推出来的轨迹半径.
	var _radius := 0.0
	match kind:
		KIND_STRAIGHT:
			# 几乎直飞,只在中段鼓一个极浅的包.
			_turn = randf_range(0.08, 0.20) * _sign
		KIND_LONG_ARC:
			# 图 1 里最长的那几条,几十度的缓弯.
			_turn = randf_range(0.35, 0.75) * _sign
		KIND_SHORT_ARC:
			_turn = randf_range(0.55, 1.05) * _sign
		KIND_S_CURVE:
			# 一个弯接一个反弯,曲率按余弦过零,总转角正负抵消.
			_turn = randf_range(0.45, 0.85) * _sign
		KIND_DOUBLE_BEND:
			# 两段同向缓弯,中间只是略直一点,不掉头,只是走走又弯一下.
			_turn = randf_range(0.45, 0.80) * _sign
		KIND_SWOOP:
			# 转得最多的一种滑行段,掠过去的时候侧过身,跟草图里那几个大弧一样.
			_turn = randf_range(0.90, 1.50) * _sign
		KIND_HOP:
			# 短跳,一小段弧就收,长度按比例缩,但不许短过最小长度.
			_turn = randf_range(0.30, 0.60) * _sign
			_screenLen = maxf(_screenLen * 0.45, MIN_LENGTH * sqrt(2.0))
		KIND_ORBIT:
			# 椭圆盘绕,屏幕空间是正圆,世界坐标里就是压扁的椭圆(图 2 上面那种).
			# 盘旋的长度由圈数和半径决定,不跟巡飞航程走.
			_radius = randf_range(280.0, 430.0)
			_turn = float(randi_range(1, 2)) * TAU * _sign
			_screenLen = absf(_turn) * _radius
		KIND_SPIRAL:
			# 收拢盘旋,半径一圈比一圈小(图 2 下面那种往里卷的).
			_radius = randf_range(340.0, 470.0)
			_turn = float(randi_range(1, 2)) * TAU * _sign
			_screenLen = absf(_turn) * _radius * 0.78
		KIND_TURN_BACK:
			# 贴边掉头,半径很大的 180 度弧,沿着当前航向平滑转回图内.
			_radius = randf_range(700.0, 900.0)
			_turn = PI * randf_range(0.92, 1.02) * _sign
			_screenLen = absf(_turn) * _radius
		KIND_PLUMB:
			# 零曲率直线,屏幕上没有任何弯曲,进场段用它才是一条水平横穿.
			_turn = 0.0
	# 滑行类的总转角封顶,再多就成绕圈,不是飞过一段.
	if CRUISE_KINDS.has(kind):
		_turn = clampf(_turn, -MAX_CRUISE_TURN, MAX_CRUISE_TURN)
		# 弧长定了,转角定了,半径就是弧长除以转角,转得太急就把转角压下来.
		_radius = _screenLen / maxf(absf(_turn), 0.0001)
		if _radius < MIN_RADIUS:
			_radius = MIN_RADIUS
			_turn = _sign * _screenLen / _radius
	# 把半径,总转角,屏幕弧长和形状编号打包返回.
	return {
		"radius": _radius,
		"turn": _turn,
		"screenLen": _screenLen,
		"kind": kind,
	}


# 按曲率积分出等弧长点列,每一小步都按当前曲率转一点再前进一步.
static func Integrate(kind: int, start: Vector2, heading: Vector2,
		screenLen: float, conf: Dictionary, bounds: Rect2) -> Dictionary:
	# 从配置里取出轨迹半径.
	var _radius: float = conf["radius"]
	# 从配置里取出总转角.
	var _turn: float = conf["turn"]
	# 按屏幕步长算采样点数,至少 6 个.
	var _n := maxi(int(round(screenLen / STEP)), 6)
	# 当前屏幕坐标,从起点开始.
	var _p := ToScreen(start)
	# 起始屏幕方向.
	var _dir := ScreenDir(heading)
	# 当前屏幕朝向角,积分时每一步按曲率累加.
	var _a := atan2(_dir.y, _dir.x)
	# 生成的轨迹点列,先放起点.
	var _points := PackedVector2Array()
	_points.append(start)
	# 轨迹是否被地图边界截断过.
	var _truncated := false
	# 每一步按曲率推进一小步,并检查是否出界.
	for _i in range(1, _n + 1):
		# 当前在整条轨迹上的进度,0 到 1.
		var _u := float(_i) / float(_n)
		# 当前进度处的曲率.
		var _kappa := Kappa(kind, _u, _radius, _turn, screenLen)
		_a += _kappa * STEP
		_p += Vector2(cos(_a), sin(_a)) * STEP
		# 把当前屏幕点转回世界坐标.
		var _world := ToWorld(_p)
		if bounds.size.x > 0.0 and bounds.size.y > 0.0 and not bounds.has_point(_world):
			_truncated = true
			break
		_points.append(_world)
	if _points.size() < 2:
		_points.append(start + Vector2.RIGHT)
	# 用最终屏幕朝向算出世界方向的末段方向.
	var _endDir := ScreenToWorldDir(Vector2(cos(_a), sin(_a)))
	# 点列是屏幕等弧长的,世界长度等于段数乘每步世界步长.
	var _outLen := float(_points.size() - 1) * STEP / sqrt(2.0)
	return {
		"kind": kind,
		"points": _points,
		"dir": _endDir,
		"length": _outLen,
		"truncated": _truncated,
	}


# 曲率,单位是 1 除以屏幕像素.
static func Kappa(kind: int, u: float, _radius: float, turn: float, screenLen: float) -> float:
	# 总转角除以总弧长等于平均曲率,各形状只是在平均曲率上乘一个形状包络.
	var _base := turn / maxf(screenLen, 1.0)
	# 默认先按平均曲率走,下面按形状改成不同的包络.
	var _raw := _base
	match kind:
		KIND_LONG_ARC, KIND_SHORT_ARC, KIND_HOP, KIND_ORBIT, KIND_TURN_BACK:
			_raw = _base
		KIND_PLUMB:
			_raw = 0.0
		KIND_STRAIGHT:
			# 中段鼓包,两端是直的,看起来才像径直掠过.
			_raw = _base * sin(PI * u) * 1.6
		KIND_S_CURVE:
			# 先一个弯,后一个反弯,曲率在 u 为 0.5 处过零,总转角正负抵消.
			_raw = _base * cos(PI * u) * 1.6
		KIND_DOUBLE_BEND:
			# 两个同向鼓包,弯一下,略直,再弯一下,全程不反向.
			_raw = _base * (0.55 + 0.9 * sin(2.0 * PI * u))
		KIND_SWOOP:
			# 掠过去,中段转得最狠,两头平顺.
			_raw = _base * (0.35 + 1.3 * sin(PI * u))
		KIND_SPIRAL:
			# 半径一圈比一圈小,曲率随进度变紧.
			_raw = _base * (0.7 + 1.1 * u)
	# 曲率上限,由最小转弯半径决定.
	var _cap := 1.0 / MIN_RADIUS
	return clampf(_raw, -_cap, _cap)


# 屏幕方向转回世界方向,转回来并缩成单位长度.
static func ScreenToWorldDir(screen: Vector2) -> Vector2:
	# 先把屏幕向量当点转回世界向量.
	var _w := ToWorld(screen)
	if _w.length() < 0.0001:
		return Vector2.RIGHT
	return _w.normalized()
