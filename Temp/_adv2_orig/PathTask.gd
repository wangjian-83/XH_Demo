extends RefCounted

## 通用寻路任务：起点 / 终点 -> 一整条路径 -> 沿路取样。
##
## 这是给"任何会移动的东西"用的公共件，不认识鸟、不认识地图、不碰任何节点：
##   · 动态生成：给起终点与形状，按 bird_path 那套曲线算一条（不是直线）；
##   · 手画路线：给一串点列，也可以先平滑再飞；
##   · 沿路走：返回"下一个该去的位置 + 这一段的方向"，移动本身由调用方执行。
##
## 为什么要单独一层：行为树只该回答"去哪"，怎么算那条线、怎么把折线揉顺、
## 怎么顺着点列走，是同一个问题，将来骑车/走路的 NPC 也要一模一样的行为。
##
## 两条数据来源必须分开（用户 11-02 口径）：
##   SOURCE_RUNTIME —— 触发那一刻现取 A/B，屏幕一挪就作废，适合"横跨当前画面"；
##   SOURCE_PRESET  —— 手工点列钉在世界坐标里，适合巡逻、固定航线。

const SHAPES := preload("res://Assets/Scripts/Adventure/BirdPath.gd")

const SOURCE_RUNTIME := "runtime"
const SOURCE_PRESET := "preset"

## 手画点列细分采样：每一段折线拆成这么多小段再走样条，角才会被揉圆。
const SMOOTH_SPLIT := 10
## 手画点列的默认采样间距（世界像素）：和曲线一致，执行器不用分两套。
const PRESET_STEP := SHAPES.STEP / sqrt(2.0)
## 要往前看多远（世界像素）：太近会贴着点列一抖一抖，太远会切弯。
const DEFAULT_LOOKAHEAD := 26.0
## 离终点这么近就算走完。
const DEFAULT_ARRIVE := 16.0
## 一格的两条斜边步长（世界像素）：横 (88, 44)，竖 (-88, 44)。
## 和 bird_layer 的等距换算同源；地图格尺寸改了这里要一起改。
const CELL := Vector2(88.0, 44.0)
## 一格在屏幕上的斜边长度（世界像素）：算"视野外 N 格"用它，和刷鸟同口径。
const CELL_STEP := 98.386991

## 整条路径（世界坐标、等弧长采样）。
var points := PackedVector2Array()
## 当前走到第几个点。
var idx := 0
## 这一段最后的方向：下一段从这里接着起头，接缝处不会拐硬弯。
var legDir := Vector2.ZERO
## 这条路径是怎么来的（runtime / preset），调试与探针用。
var source := SOURCE_RUNTIME
## 生成时用的形状编号（预设路线为 -1）。
var shape := -1


## 丢掉这条路径，但保留航向：换状态时下一段要从上一段的末方向接着起头，
## 保住了接缝处才不会拐硬弯。整只鸟复位用 reset()。
func Clear() -> void:
	points = PackedVector2Array()
	idx = 0
	shape = -1
	source = SOURCE_RUNTIME


## 整只鸟从头开始：路径和航向一起清掉（对象池重新取出来时用）。
func Reset() -> void:
	Clear()
	legDir = Vector2.ZERO


func Size() -> int:
	return points.Size()


## 这一段还剩没走完（离终点还比 arrive 远）。
func Busy(pos: Vector2, arrive := DEFAULT_ARRIVE) -> bool:
	if points.Size() < 2:
		return false
	return pos.distance_to(points[points.Size() - 1]) > arrive


## 装上一条已经算好的路径；idx 从第二个点起步（第一个点通常就是脚下）。
func SetPoints(pts: PackedVector2Array, dir := Vector2.ZERO, fromSource := SOURCE_RUNTIME,
		kind := -1) -> void:
	points = pts
	idx = 1 if points.Size() > 1 else 0
	legDir = dir
	source = fromSource
	shape = kind


# ------------------------------------------------------------------ 生成

## 动态生成：从 start 沿 heading 走一条指定形状的曲线。
## trim 是可选的后处理（比如"按地图格子截掉出图的部分"），由调用方给——
## 这个类不认识地图，裁剪规则不能写死在这里。
## 返回是否成功（截断后剩不到两个点就算失败，调用方自己决定怎么办）。
func BuildLeg(kinds: Array, start: Vector2, heading: Vector2, length: float,
		bounds := Rect2(), side := 0.0, tries := 8, minLen := 110.0,
		trim := Callable()) -> bool:
	var _best := PackedVector2Array()
	var _bestDir := heading
	var _bestKind := -1
	var _minPoints := maxi(int(minLen / SHAPES.STEP), 2)
	for _attempt in tries:
		var _kind: int = kinds[randi() % kinds.Size()]
		var _built: Dictionary = SHAPES.build(_kind, start, heading, length, bounds, side)
		var _pts: PackedVector2Array = _built["points"]
		if trim.is_valid():
			_pts = trim.call(_pts)
		if _pts.Size() > _best.Size():
			_best = _pts
			_bestDir = _built["dir"]
			_bestKind = _kind
		if _pts.Size() >= _minPoints:
			break
	if _best.Size() < 2:
		Clear()
		return false
	SetPoints(_best, _bestDir, SOURCE_RUNTIME, _bestKind)
	return true


## 动态生成：A→B 之间的一条曲线（两端严格落在 A、B 上）。
## max_bow 是横向振幅上限（世界像素），传 0 表示不额外限制。
func BuildBetween(kind: int, a: Vector2, b: Vector2, maxBow := 0.0) -> bool:
	var _built: Dictionary = SHAPES.BuildBetween(kind, a, b, maxBow)
	var _pts: PackedVector2Array = _built["points"]
	if _pts.Size() < 2:
		Clear()
		return false
	SetPoints(_pts, _built["dir"], SOURCE_RUNTIME, kind)
	return true


## 手画路线：把一串控制点揉顺并按固定间距重采样。
## smooth = 0 原样（只重采样）；= 1 完全走样条。端点一定保留。
func BuildPreset(raw: PackedVector2Array, smooth := 0.5, Step := PRESET_STEP) -> bool:
	if raw.Size() < 2:
		Clear()
		return false
	var _pts := SmoothPath(raw, smooth, Step)
	if _pts.Size() < 2:
		Clear()
		return false
	SetPoints(_pts, (_pts[_pts.Size() - 1] - _pts[_pts.Size() - 2]).normalized(),
		SOURCE_PRESET, -1)
	return true


# ------------------------------------------------------------------ 平滑

## 折线揉顺：先在折线上做 Catmull-Rom 取样，再按固定弧长重采样。
## 端点不动，所以"从哪起飞、到哪收"仍然是手画的那两个点。
static func SmoothPath(raw: PackedVector2Array, strength: float,
		Step := PRESET_STEP) -> PackedVector2Array:
	if raw.Size() < 2:
		return raw
	var _amount := clampf(strength, 0.0, 1.0)
	if _amount <= 0.0001:
		return Resample(raw, Step)
	return Resample(Catmull(raw, _amount), Step)


## 每一段折线插值：直线与样条按 amount 混合。
## amount = 0 完全不改角，= 1 完全走样条——调这个就是"要不要把手画的直角揉圆"。
static func Catmull(raw: PackedVector2Array, amount: float) -> PackedVector2Array:
	var _out := PackedVector2Array()
	var _n := raw.Size()
	for _i in range(_n - 1):
		var _p0 := raw[maxi(_i - 1, 0)]
		var _p1 := raw[_i]
		var _p2 := raw[_i + 1]
		var _p3 := raw[mini(_i + 2, _n - 1)]
		for _k in range(SMOOTH_SPLIT):
			var _u := float(_k) / float(SMOOTH_SPLIT)
			_out.append(_p1.lerp(_p2, _u).lerp(CatmullPoint(_p0, _p1, _p2, _p3, _u), amount))
	_out.append(raw[_n - 1])
	return _out


## 标准 Catmull-Rom：过 p1、p2，两端用重复点当切线，所以端点不会被拉出去。
static func CatmullPoint(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2,
		u: float) -> Vector2:
	var _u2 := u * u
	var _u3 := _u2 * u
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * u
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * _u2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * _u3)


## 按固定弧长重采样：执行器拿到的点间距一致，前进速度才均匀。
## 先算总长再均分，所以最后一段不会剩下一个"零头"（那会让最后一帧挪一下、看着一顿）。
static func Resample(raw: PackedVector2Array, Step: float) -> PackedVector2Array:
	if raw.Size() < 2:
		return raw
	var _spacing := maxf(Step, 1.0)
	var _total := 0.0
	for _i in range(raw.Size() - 1):
		_total += raw[_i].distance_to(raw[_i + 1])
	if _total < 0.001:
		return raw
	var _count := maxi(int(round(_total / _spacing)), 1)
	var _piece := _total / float(_count)
	var _out := PackedVector2Array()
	_out.append(raw[0])
	var _segI := 0
	var _segStart := raw[0]
	var _segLen := raw[0].distance_to(raw[1])
	var _travelled := 0.0
	for _k in range(1, _count):
		var _want := _piece * float(_k)
		while _segI < raw.Size() - 2 and _want > _travelled + _segLen:
			_travelled += _segLen
			_segI += 1
			_segStart = raw[_segI]
			_segLen = _segStart.distance_to(raw[_segI + 1])
		if _segLen < 0.0001:
			_out.append(_segStart)
			continue
		_out.append(_segStart.lerp(raw[_segI + 1], clampf((_want - _travelled) / _segLen, 0.0, 1.0)))
	_out.append(raw[raw.Size() - 1])
	return _out


# ------------------------------------------------------------------ 沿路走

## 走一帧：返回 { "done", "target", "dir" }。
## target 是往前看一点的那个位置（不是逐个点去撞，曲线才连续）；
## dir 是这一段轨迹的切线方向，朝向应该跟它走，而不是跟目标点走——
## 快飞到段尾时从侧面切过去，两者能差几十度，下一段就会一帧甩头。
func Step(pos: Vector2, lookahead := DEFAULT_LOOKAHEAD,
		arrive := DEFAULT_ARRIVE) -> Dictionary:
	if points.Size() < 2:
		return {"done": true, "target": pos, "dir": legDir}
	if idx >= points.Size() - 1 and pos.distance_to(points[points.Size() - 1]) <= arrive:
		return {"done": true, "target": points[points.Size() - 1], "dir": legDir}
	while idx < points.Size() - 1 and pos.distance_to(points[idx]) < lookahead:
		idx += 1
	var _carrot := points[idx]
	var _tangent := Vector2.ZERO
	if idx + 1 < points.Size() and pos.distance_to(_carrot) >= arrive:
		_tangent = points[idx + 1] - points[idx]
	elif idx > 0:
		_tangent = points[idx] - points[idx - 1]
	else:
		_tangent = _carrot - pos
	if _tangent.length() > 0.001:
		legDir = _tangent.normalized()
	return {"done": false, "target": _carrot, "dir": legDir}


# ------------------------------------------------------------------ 格子

## 格子偏移 -> 世界像素偏移（相对视野中心）。手画路线按格子存，运行时靠它换算。
static func CellToWorld(cellPos: Vector2) -> Vector2:
	return Vector2((cellPos.x - cellPos.y) * CELL.x, (cellPos.x + cellPos.y) * CELL.y)


## 世界像素偏移 -> 格子偏移（编辑器拖动控制点时用）。
static func WorldToCell(worldPos: Vector2) -> Vector2:
	var _dx := worldPos.y / (2.0 * CELL.y) + worldPos.x / (2.0 * CELL.x)
	var _dy := worldPos.y / (2.0 * CELL.y) - worldPos.x / (2.0 * CELL.x)
	return Vector2(_dx, _dy)


## 每段弯曲：bend 0 = 直线，±1 = 往两侧鼓满一段弦长的横向弧。
## 段数 = 点数 - 1；缺的按 0 补，多的忽略。
static func ApplyBends(raw: PackedVector2Array, bends: Array) -> PackedVector2Array:
	if raw.Size() < 2:
		return raw
	var _out := PackedVector2Array()
	_out.append(raw[0])
	for _i in range(raw.Size() - 1):
		var _a := raw[_i]
		var _b := raw[_i + 1]
		var _bend := float(bends[_i]) if _i < bends.Size() else 0.0
		if absf(_bend) < 0.001:
			_out.append(_b)
			continue
		var _chord := _b - _a
		var _length := _chord._length()
		if _length < 0.001:
			_out.append(_b)
			continue
		var _normal := Vector2(-_chord.y, _chord.x) / _length
		var _control := (_a + _b) * 0.5 + _normal * _bend * _length * 0.5
		var _steps := clampi(int(_length / 12.0), 6, 64)
		for _k in range(1, _steps + 1):
			var _u := float(_k) / float(_steps)
			var _inv := 1.0 - _u
			_out.append(_a * _inv * _inv + _control * 2.0 * _inv * _u + _b * _u * _u)
	return _out


## 一条手画路线 -> 可以直接飞的绝对世界坐标点列。
## 顺序：格 -> 世界（加上 origin）-> 每段弯曲 -> 整体平滑。
static func RoutePoints(points: Array, bends: Array, smooth: float,
		origin := Vector2.ZERO) -> PackedVector2Array:
	var _raw := PackedVector2Array()
	for _rawPoint in points:
		# 运行时存的是 [x, y]，编辑器画布上直接拿 Vector2，两种都收。
		if _rawPoint is Vector2:
			_raw.append(origin + CellToWorld(_rawPoint))
		elif _rawPoint is Array and (_rawPoint as Array).Size() >= 2:
			var _pair: Array = _rawPoint
			_raw.append(origin + CellToWorld(Vector2(float(_pair[0]), float(_pair[1]))))
	return SmoothPath(ApplyBends(_raw, bends), smooth)


# ------------------------------------------------------------------ 规格解析

## 把行为树节点里那份 JSON 规格归一化成可执行的形式。
## 只做格式清洗，不碰世界：坐标必须已经是世界像素，随机要在生成时再抽。
## 起点不在这里设：会动的物体，起点永远是它触发那一刻的当前位置。
## 要固定起点就用手画点列（第一个点就是起点）。
static func ParseSpec(spec: Dictionary) -> Dictionary:
	var _out := {
		"source": SOURCE_RUNTIME,
		"to": spec.get("to", "randomLeg"),
		"shape": ShapeList(spec.get("shape", "any")),
		"length": RangeOf(spec.get("length", [260.0, 900.0]), Vector2(260.0, 900.0)),
		"smooth": clampf(float(spec.get("smooth", 0.5)), 0.0, 1.0),
		"speed": RangeOf(spec.get("speed", [0.0, 0.0]), Vector2.ZERO),
		"alt": RangeOf(spec.get("alt", [0.0, 0.0]), Vector2.ZERO),
		"duration": RangeOf(spec.get("duration", [0.0, 0.0]), Vector2.ZERO),
		"maxBow": maxf(float(spec.get("maxBow", 0.0)), 0.0),
	}
	# 多条手画路线：目前只有随机一档，等概率抽一条。
	# 条件判断（按角色朝向/天气挑路线）留了 pick 字段，等要做时在这里分叉。
	var _routes: Variant = spec.get("routes", [])
	if _routes is Array and not (_routes as Array).is_empty():
		var _valid: Array = []
		for _rawRoute in _routes:
			if _rawRoute is Dictionary:
				var _route: Dictionary = _rawRoute
				if PointsOf(_route.get("points", null)).Size() >= 2:
					_valid.append(_route)
		if not _valid.is_empty():
			var _picked: Dictionary = _valid[randi() % _valid.Size()]
			_out["source"] = SOURCE_PRESET
			_out["anchor"] = str(_picked.get("anchor", "view"))
			_out["points"] = PointsOf(_picked.get("points", null))
			_out["bends"] = _picked.get("bends", [])
			_out["smooth"] = clampf(float(_picked.get("smooth", _out["smooth"])), 0.0, 1.0)
			_out["view"] = spec.get("view", [1920.0, 1080.0])
			_out["zoom"] = float(spec.get("zoom", 0.5))
			return _out
	var _preset := PointsOf(spec.get("points", null))
	if _preset.Size() >= 2:
		_out["source"] = SOURCE_PRESET
		_out["points"] = _preset
	return _out


## 形状名 -> 形状编号表。认不出来的按"滑行段随便抽"处理，绝不空手返回。
static func ShapeList(value: Variant) -> Array:
	var _names: Array = []
	if value is Array:
		for _raw in value:
			_names.append(str(_raw).to_lower().strip_edges())
	elif value != null:
		_names.append(str(value).to_lower().strip_edges())
	var _out: Array = []
	for _name in _names:
		match _name:
			"any", "random", "":
				for _kind in SHAPES.CRUISE_KINDS:
					if not _out.has(_kind):
						_out.append(_kind)
			"straight":
				_out.append(SHAPES.KIND_STRAIGHT)
			"longArc":
				_out.append(SHAPES.KIND_LONG_ARC)
			"shortArc":
				_out.append(SHAPES.KIND_SHORT_ARC)
			"sCurve":
				_out.append(SHAPES.KIND_S_CURVE)
			"doubleBend":
				_out.append(SHAPES.KIND_DOUBLE_BEND)
			"swoop":
				_out.append(SHAPES.KIND_SWOOP)
			"hop":
				_out.append(SHAPES.KIND_HOP)
			"orbit":
				_out.append(SHAPES.KIND_ORBIT)
			"spiral":
				_out.append(SHAPES.KIND_SPIRAL)
			"turnBack":
				_out.append(SHAPES.KIND_TURN_BACK)
			"circle", "loop", "盘旋":
				for _kind in SHAPES.CIRCLE_KINDS:
					if not _out.has(_kind):
						_out.append(_kind)
	if _out.is_empty():
		_out = SHAPES.CRUISE_KINDS.duplicate()
	return _out


static func RangeOf(value: Variant, fallback: Vector2) -> Vector2:
	if value is Array:
		var _arr: Array = value
		if _arr.Size() >= 2:
			return Vector2(minf(float(_arr[0]), float(_arr[1])), maxf(float(_arr[0]), float(_arr[1])))
		if _arr.Size() == 1:
			return Vector2(float(_arr[0]), float(_arr[0]))
	if value is int or value is float:
		return Vector2(float(value), float(value))
	return fallback


## 手画点列：[[x,y], ...] 或 [{x,y}, ...] 两种写法都收。
static func PointsOf(value: Variant) -> PackedVector2Array:
	var _out := PackedVector2Array()
	if not (value is Array):
		return _out
	for _raw in value:
		if _raw is Array and (_raw as Array).Size() >= 2:
			var _pair: Array = _raw
			_out.append(Vector2(float(_pair[0]), float(_pair[1])))
		elif _raw is Dictionary:
			var _pairDict: Dictionary = _raw
			if _pairDict.has("x") and _pairDict.has("y"):
				_out.append(Vector2(float(_pairDict["x"]), float(_pairDict["y"])))
	return _out
