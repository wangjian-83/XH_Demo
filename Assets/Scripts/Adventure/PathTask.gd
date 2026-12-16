extends RefCounted

# 通用寻路任务,起点到终点生成一整条路径,再沿路取样.

# 形状表,引用 BirdPath 里的所有曲线和包络函数.
const SHAPES := preload("res://Assets/Scripts/Adventure/BirdPath.gd")

# 路径来源标记,表示这条路径是运行时动态生成的.
const SOURCE_RUNTIME := "runtime"
# 路径来源标记,表示这条路径来自手画路线.
const SOURCE_PRESET := "preset"

# 手画点列细分采样,每一段折线拆成这么多小段再走样条,角才会被揉圆.
const SMOOTH_SPLIT := 10
# 手画点列的默认采样间距(世界像素),和曲线一致,执行器不用分两套.
const PRESET_STEP := SHAPES.STEP / sqrt(2.0)
# 要向前看多远(世界像素),太近会贴着点列一抖一抖,太远会切弯.
const DEFAULT_LOOKAHEAD := 26.0
# 离终点这么近就算走完.
const DEFAULT_ARRIVE := 16.0
# 一格的两条斜边步长(世界像素),横向偏移 (88,44),纵向偏移是它横向取反.
const CELL := Vector2(88.0, 44.0)
# 一格在屏幕上的斜边长度(世界像素),算视野外多少格时用它,和刷鸟同一套算法.
const CELL_STEP := 98.386991

# 整条路径(世界坐标,等弧长采样).
var Points := PackedVector2Array()
# 当前走到第几个点.
var Idx := 0
# 这一段最后的方向,下一段从这里接着起头,接缝处不会拐硬弯.
var LegDir := Vector2.ZERO
# 这条路径的来源（runtime 或 preset），调试和测试用。
var Source := SOURCE_RUNTIME
# 生成时用的形状编号,预设路线为负 1.
var Shape := -1


# 丢掉这条路径,但保留航向,换状态时下一段要从上一段的末方向接着起头,保住接缝处才不会拐硬弯.
func Clear() -> void:
	Points = PackedVector2Array()
	Idx = 0
	Shape = -1
	Source = SOURCE_RUNTIME


# 整只鸟从头开始,路径和航向一起清掉(对象池重新取出来时用).
func Reset() -> void:
	Clear()
	LegDir = Vector2.ZERO


# 当前路径的点数.
func Size() -> int:
	return Points.size()


# 这一段还剩没走完,离终点还比 arrive 远.
func Busy(pos: Vector2, arrive := DEFAULT_ARRIVE) -> bool:
	if Points.size() < 2:
		return false
	return pos.distance_to(Points[Points.size() - 1]) > arrive


# 装上一条已经算好的路径,同时记录末方向,来源和形状编号.
func SetPoints(pts: PackedVector2Array, dir := Vector2.ZERO, fromSource := SOURCE_RUNTIME,
		kind := -1) -> void:
	Points = pts
	Idx = 1 if Points.size() > 1 else 0
	LegDir = dir
	Source = fromSource
	Shape = kind


# ------------------------------------------------------------------ 生成

# 动态生成,从 start 沿 heading 走一条指定形状的曲线,失败时返回假.
func BuildLeg(kinds: Array, start: Vector2, heading: Vector2, length: float,
		bounds := Rect2(), side := 0.0, tries := 8, minLength := 110.0,
		trim := Callable()) -> bool:
	# 记录抽到的最长一条候选点列.
	var _best := PackedVector2Array()
	# 最长候选点列的末段方向.
	var _bestDir := heading
	# 最长候选点列使用的形状编号.
	var _bestKind := -1
	# 可接受的最少点数,至少 2 个.
	var _minPoints := maxi(int(minLength / SHAPES.STEP), 2)
	# 最多重抽 tries 次,直到某条轨迹够长.
	for _attempt in tries:
		# 从允许的形状里随机抽一种.
		var _kind: int = kinds[randi() % kinds.size()]
		# 让形状表造一条轨迹,得到点列和末方向.
		var _built: Dictionary = SHAPES.Build(_kind, start, heading, length, bounds, side)
		# 取出轨迹点列,后面可能再按地图裁剪.
		var _pts: PackedVector2Array = _built["points"]
		if trim.is_valid():
			_pts = trim.call(_pts)
		# 记录目前最长的一条候选点列及其末方向和形状,够长就提前结束重抽.
		if _pts.size() > _best.size():
			_best = _pts
			_bestDir = _built["dir"]
			_bestKind = _kind
		if _pts.size() >= _minPoints:
			break
	# 候选点列不足两个点时清空并返回失败,否则装进寻路任务.
	if _best.size() < 2:
		Clear()
		return false
	SetPoints(_best, _bestDir, SOURCE_RUNTIME, _bestKind)
	return true


# 动态生成,A 到 B 之间的一条曲线,两端严格落在 A 和 B 上.
func BuildBetween(kind: int, a: Vector2, b: Vector2, maxBow := 0.0) -> bool:
	# 让形状表生成 A 到 B 的曲线,得到点列和方向.
	var _built: Dictionary = SHAPES.BuildBetween(kind, a, b, maxBow)
	# 取出曲线点列.
	var _pts: PackedVector2Array = _built["points"]
	if _pts.size() < 2:
		Clear()
		return false
	SetPoints(_pts, _built["dir"], SOURCE_RUNTIME, kind)
	return true


# 手画路线,把一串控制点揉顺并按固定间距重采样.
func BuildPreset(raw: PackedVector2Array, smooth := 0.5, step := PRESET_STEP) -> bool:
	if raw.size() < 2:
		Clear()
		return false
	# 把原始点列揉顺并重采样成等间距点列.
	var _pts := SmoothPath(raw, smooth, step)
	if _pts.size() < 2:
		Clear()
		return false
	SetPoints(_pts, (_pts[_pts.size() - 1] - _pts[_pts.size() - 2]).normalized(),
		SOURCE_PRESET, -1)
	return true


# ------------------------------------------------------------------ 平滑

# 折线揉顺,先在折线上做 Catmull Rom 取样,再按固定弧长重采样.
static func SmoothPath(raw: PackedVector2Array, strength: float,
		step := PRESET_STEP) -> PackedVector2Array:
	if raw.size() < 2:
		return raw
	# 平滑强度限制在 0 到 1 之间,0 表示完全不揉圆.
	var _amount := clampf(strength, 0.0, 1.0)
	if _amount <= 0.0001:
		return Resample(raw, step)
	return Resample(Catmull(raw, _amount), step)


# 每一段折线插值,直线与样条按 amount 混合.
static func Catmull(raw: PackedVector2Array, amount: float) -> PackedVector2Array:
	# 插值后的输出点列.
	var _out := PackedVector2Array()
	# 原始点列的点数.
	var _n := raw.size()
	# 逐段处理相邻的两个原始点.
	for _i in range(_n - 1):
		# 前一个控制点,第一段时重复用起点.
		var _p0 := raw[maxi(_i - 1, 0)]
		# 当前段起点.
		var _p1 := raw[_i]
		# 当前段终点.
		var _p2 := raw[_i + 1]
		# 下一个控制点,最后一段时重复用终点.
		var _p3 := raw[mini(_i + 2, _n - 1)]
		# 把这一段拆成若干小段逐点取样.
		for _k in range(SMOOTH_SPLIT):
			# 当前小段内的进度,0 到 1.
			var _u := float(_k) / float(SMOOTH_SPLIT)
			_out.append(_p1.lerp(_p2, _u).lerp(CatmullPoint(_p0, _p1, _p2, _p3, _u), amount))
	_out.append(raw[_n - 1])
	return _out


# 标准 Catmull Rom,过 p1 和 p2,两端用重复点当切线,所以端点不会被拉出去.
static func CatmullPoint(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2,
		u: float) -> Vector2:
	# 参数 u 的平方项.
	var _u2 := u * u
	# 参数 u 的三次方项.
	var _u3 := _u2 * u
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * u
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * _u2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * _u3)


# 按固定弧长重采样,执行器拿到的点间距一致,前进速度才均匀.
static func Resample(raw: PackedVector2Array, step: float) -> PackedVector2Array:
	if raw.size() < 2:
		return raw
	# 目标采样间距,至少 1 像素.
	var _spacing := maxf(step, 1.0)
	# 整条折线的总长度,先累加每一段.
	var _total := 0.0
	# 累加相邻点之间的距离.
	for _i in range(raw.size() - 1):
		_total += raw[_i].distance_to(raw[_i + 1])
	if _total < 0.001:
		return raw
	# 按目标间距算要切成几段,至少 1 段.
	var _count := maxi(int(round(_total / _spacing)), 1)
	# 每一段的实际长度,保证均匀.
	var _piece := _total / float(_count)
	# 重采样后的输出点列,先放起点.
	var _out := PackedVector2Array()
	_out.append(raw[0])
	# 当前落在原始折线的第几段上.
	var _segI := 0
	# 当前原始段的起点.
	var _segStart := raw[0]
	# 当前原始段的长度.
	var _segLen := raw[0].distance_to(raw[1])
	# 已经走过的原始折线长度.
	var _travelled := 0.0
	# 逐段生成新的采样点,起点已经放进去了.
	for _k in range(1, _count):
		# 第 k 个采样点在整条折线上的目标距离.
		var _want := _piece * float(_k)
		while _segI < raw.size() - 2 and _want > _travelled + _segLen:
			_travelled += _segLen
			_segI += 1
			_segStart = raw[_segI]
			_segLen = _segStart.distance_to(raw[_segI + 1])
		# 找到目标所在的原始段后按比例插值,零长度段直接复用起点.
		if _segLen < 0.0001:
			_out.append(_segStart)
			continue
		_out.append(_segStart.lerp(raw[_segI + 1], clampf((_want - _travelled) / _segLen, 0.0, 1.0)))
	_out.append(raw[raw.size() - 1])
	return _out


# ------------------------------------------------------------------ 沿路走

# 走一帧,返回包含 done,target,dir 的字典.
func Step(pos: Vector2, lookahead := DEFAULT_LOOKAHEAD,
		arrive := DEFAULT_ARRIVE) -> Dictionary:
	if Points.size() < 2:
		return {"done": true, "target": pos, "dir": LegDir}
	if Idx >= Points.size() - 1 and pos.distance_to(Points[Points.size() - 1]) <= arrive:
		return {"done": true, "target": Points[Points.size() - 1], "dir": LegDir}
	while Idx < Points.size() - 1 and pos.distance_to(Points[Idx]) < lookahead:
		Idx += 1
	# 当前的目标胡萝卜点,也就是前方最近一个路径点.
	var _carrot := Points[Idx]
	# 用于更新末段方向的切向量.
	var _tangent := Vector2.ZERO
	if Idx + 1 < Points.size() and pos.distance_to(_carrot) >= arrive:
		_tangent = Points[Idx + 1] - Points[Idx]
	elif Idx > 0:
		_tangent = Points[Idx] - Points[Idx - 1]
	else:
		_tangent = _carrot - pos
	# 用切向量更新末段航向,长度太短时保留旧航向.
	if _tangent.length() > 0.001:
		LegDir = _tangent.normalized()
	return {"done": false, "target": _carrot, "dir": LegDir}


# ------------------------------------------------------------------ 格子

# 格子偏移转世界像素偏移(相对视野中心).
static func CellToWorld(cellPos: Vector2) -> Vector2:
	return Vector2((cellPos.x - cellPos.y) * CELL.x, (cellPos.x + cellPos.y) * CELL.y)


# 世界像素偏移转格子偏移(编辑器拖动控制点时用).
static func WorldToCell(worldPos: Vector2) -> Vector2:
	# 反推格子横坐标,把世界偏移换算回格子偏移.
	var _dx := worldPos.y / (2.0 * CELL.y) + worldPos.x / (2.0 * CELL.x)
	# 反推格子纵坐标.
	var _dy := worldPos.y / (2.0 * CELL.y) - worldPos.x / (2.0 * CELL.x)
	return Vector2(_dx, _dy)


# 每段弯曲程度,0 是直线,正负 1 是往两侧鼓满一段弦长的横向弧.
static func ApplyBends(raw: PackedVector2Array, bends: Array) -> PackedVector2Array:
	if raw.size() < 2:
		return raw
	# 加了弯曲之后的输出点列,先放首点.
	var _out := PackedVector2Array()
	_out.append(raw[0])
	# 逐段处理相邻两个控制点.
	for _i in range(raw.size() - 1):
		# 当前段起点.
		var _a := raw[_i]
		# 当前段终点.
		var _b := raw[_i + 1]
		# 这一段对应的弯曲量,没有配置就是直线.
		var _bend := float(bends[_i]) if _i < bends.size() else 0.0
		if absf(_bend) < 0.001:
			_out.append(_b)
			continue
		# 这一段的弦向量.
		var _chord := _b - _a
		# 这一段的弦长.
		var _length := _chord.length()
		if _length < 0.001:
			_out.append(_b)
			continue
		# 弦的单位法向量.
		var _normal := Vector2(-_chord.y, _chord.x) / _length
		# 二次贝塞尔的控制点,由弯曲量沿法线偏移得到.
		var _control := (_a + _b) * 0.5 + _normal * _bend * _length * 0.5
		# 这一段拆成多少小步,限制在 6 到 64 之间.
		var _steps := clampi(int(_length / 12.0), 6, 64)
		# 逐小步采样二次贝塞尔曲线上的点.
		for _k in range(1, _steps + 1):
			# 当前小步的进度,0 到 1.
			var _u := float(_k) / float(_steps)
			# 一减进度,用来配二次贝塞尔权重.
			var _inv := 1.0 - _u
			_out.append(_a * _inv * _inv + _control * 2.0 * _inv * _u + _b * _u * _u)
	return _out


# 一条手画路线转成可以直接飞的绝对世界坐标点列.
static func RoutePoints(points: Array, bends: Array, smooth: float,
		origin := Vector2.ZERO) -> PackedVector2Array:
	# 先收集原始控制点,再统一加弯曲和揉顺.
	var _raw := PackedVector2Array()
	# 遍历手画路线里的每个控制点.
	for _rawPoint in points:
		# 运行时存的是 [x,y] 数组,编辑器画布上直接拿 Vector2,两种都收.
		if _rawPoint is Vector2:
			_raw.append(origin + CellToWorld(_rawPoint))
		elif _rawPoint is Array and (_rawPoint as Array).size() >= 2:
			# 确认是数组后,取出横纵坐标对.
			var _pair: Array = _rawPoint
			_raw.append(origin + CellToWorld(Vector2(float(_pair[0]), float(_pair[1]))))
	return SmoothPath(ApplyBends(_raw, bends), smooth)


# ------------------------------------------------------------------ 规格解析

# 把行为树节点里那份 JSON 规格整理成可执行的形式.
static func ParseSpec(spec: Dictionary) -> Dictionary:
	# 解析后的规格字典,里面是运行时和预设路线共用的字段.
	var _out := {
		"source": SOURCE_RUNTIME,
		"to": spec.get("to", "randomLeg"),
		"shape": ShapeList(spec.get("shape", "any")),
		"length": RangeOf(spec.get("length", [260.0, 900.0]), Vector2(260.0, 900.0)),
		"smooth": clampf(float(spec.get("smooth", 0.5)), 0.0, 1.0),
		# 速度,高度和持续时长也按范围配置整理,最后限制最大弯曲量不小于 0.
		"speed": RangeOf(spec.get("speed", [0.0, 0.0]), Vector2.ZERO),
		"alt": RangeOf(spec.get("alt", [0.0, 0.0]), Vector2.ZERO),
		"duration": RangeOf(spec.get("duration", [0.0, 0.0]), Vector2.ZERO),
		"maxBow": maxf(float(spec.get("maxBow", 0.0)), 0.0),
	}
	# 多条手画路线,目前只有随机一档,等概率抽一条.
	# 按角色朝向或天气挑路线的条件判断留了 pick 字段,等要做时在这里分叉.
	var _routes: Variant = spec.get("routes", [])
	if _routes is Array and not (_routes as Array).is_empty():
		# 收集点列至少有 2 个点的有效路线.
		var _valid: Array = []
		# 逐条检查候选手画路线.
		for _rawRoute in _routes:
			if _rawRoute is Dictionary:
				# 确认是字典后,按一条路线读取.
				var _route: Dictionary = _rawRoute
				if PointsOf(_route.get("points", null)).size() >= 2:
					_valid.append(_route)
		if not _valid.is_empty():
			# 从有效路线里等概率抽一条.
			var _picked: Dictionary = _valid[randi() % _valid.size()]
			_out["source"] = SOURCE_PRESET
			_out["anchor"] = str(_picked.get("anchor", "view"))
			_out["points"] = PointsOf(_picked.get("points", null))
			_out["bends"] = _picked.get("bends", [])
			_out["smooth"] = clampf(float(_picked.get("smooth", _out["smooth"])), 0.0, 1.0)
			_out["view"] = spec.get("view", [1920.0, 1080.0])
			_out["zoom"] = float(spec.get("zoom", 0.5))
			return _out
	# 没有多条路线时,再尝试读单条路线的点列.
	var _preset := PointsOf(spec.get("points", null))
	if _preset.size() >= 2:
		_out["source"] = SOURCE_PRESET
		_out["points"] = _preset
	return _out


# 形状名转形状编号表.
static func ShapeList(value: Variant) -> Array:
	# 把传入的形状配置整理成小写名字列表.
	var _names: Array = []
	if value is Array:
		# 逐个取出形状名,统一转小写并去掉空白.
		for _raw in value:
			_names.append(str(_raw).to_lower().strip_edges())
	elif value != null:
		_names.append(str(value).to_lower().strip_edges())
	# 整理后的形状编号列表.
	var _out: Array = []
	# 逐个把形状名转成对应编号.
	for _name in _names:
		match _name:
			"any", "random", "":
				# 遇到 any 或 random 时展开成全部滑行段.
				for _kind in SHAPES.CRUISE_KINDS:
					if not _out.has(_kind):
						_out.append(_kind)
			# 逐个把形状名映射到形状编号,先处理直线,长弧和短弧.
			"straight":
				_out.append(SHAPES.KIND_STRAIGHT)
			"longArc":
				_out.append(SHAPES.KIND_LONG_ARC)
			"shortArc":
				_out.append(SHAPES.KIND_SHORT_ARC)
			# 接着是 S 形,双弯,掠飞和短跳这些滑行段.
			"sCurve":
				_out.append(SHAPES.KIND_S_CURVE)
			"doubleBend":
				_out.append(SHAPES.KIND_DOUBLE_BEND)
			"swoop":
				_out.append(SHAPES.KIND_SWOOP)
			"hop":
				_out.append(SHAPES.KIND_HOP)
			# 盘旋,收拢螺旋和贴边掉头也各有对应编号.
			"orbit":
				_out.append(SHAPES.KIND_ORBIT)
			"spiral":
				_out.append(SHAPES.KIND_SPIRAL)
			"turnBack":
				_out.append(SHAPES.KIND_TURN_BACK)
			"circle", "loop", "盘旋":
				# 遇到 circle 或 loop 时展开成全部盘旋形状.
				for _kind in SHAPES.CIRCLE_KINDS:
					if not _out.has(_kind):
						_out.append(_kind)
	if _out.is_empty():
		_out = SHAPES.CRUISE_KINDS.duplicate()
	return _out


# 把范围配置整理成 Vector2,支持数组,单个数或直接返回默认值.
static func RangeOf(value: Variant, fallback: Vector2) -> Vector2:
	if value is Array:
		# 确认传入的是数组后,按数组取值.
		var _arr: Array = value
		if _arr.size() >= 2:
			return Vector2(minf(float(_arr[0]), float(_arr[1])), maxf(float(_arr[0]), float(_arr[1])))
		if _arr.size() == 1:
			return Vector2(float(_arr[0]), float(_arr[0]))
	if value is int or value is float:
		return Vector2(float(value), float(value))
	return fallback


# 手画点列,支持 [[x,y],...] 或 [{x,y},...] 两种写法.
static func PointsOf(value: Variant) -> PackedVector2Array:
	# 解析出来的点列,先放一个空数组.
	var _out := PackedVector2Array()
	if not (value is Array):
		return _out
	# 遍历点列表,支持数组对和字典两种写法.
	for _raw in value:
		if _raw is Array and (_raw as Array).size() >= 2:
			# 确认是数组对后,按横纵坐标取出.
			var _pair: Array = _raw
			_out.append(Vector2(float(_pair[0]), float(_pair[1])))
		elif _raw is Dictionary:
			# 确认是字典后,按 x 和 y 字段取出.
			var _pairDict: Dictionary = _raw
			if _pairDict.has("x") and _pairDict.has("y"):
				_out.append(Vector2(float(_pairDict["x"]), float(_pairDict["y"])))
	return _out
