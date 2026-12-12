extends Node

## 一次性探针（只读）：主角点地移动的三条断言。
##   A 打断不回头：走半格时再点新目标 → 角色位置不能往回退。
##   B 速度一致：屏幕上每格的时长与距离成正比（正交步 / 斜步都一样的速度）。
##   C A 键随时可用：移动途中调 _toggle_move_range 必须能开，且圆心在角色当下那一格。

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const FRAME_LIMIT := 20000
const TILE_W := 176.0

var view: Control = null
var frames := 0
var started := false
var passed := 0
var failed := 0


func _ready() -> void:
	print("PROBE hero_move boot")
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	view = _packed.instantiate() as Control
	_host.add_child(view)


func Check(ok: bool, name: String, detail: String) -> void:
	if ok:
		passed += 1
		print("  PASS %s | %s" % [name, detail])
	else:
		failed += 1
		print("  FAIL %s | %s" % [name, detail])


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > FRAME_LIMIT:
			print("PROBE timeout waiting world load")
			get_tree().quit(1)
		return
	started = true
	Run()


func HeroPx() -> Vector2:
	var _token := view.get("heroView").get("_heroToken") as Control
	return _token.position if _token != null else Vector2.ZERO


func WaitMoving() -> void:
	var _deadline := Time.get_ticks_msec() + 15000
	while bool(view.get("heroView").get("_moving")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	await get_tree().process_frame


func Run() -> void:
	await get_tree().process_frame
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _start := PickStart(_grid, _mapW, _mapH)
	if _start.x < 0:
		print("PROBE no open start")
		get_tree().quit(1)
		return
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	await get_tree().process_frame
	print("PROBE start=%s" % str(_start))

	# ---- B 速度一致：正交路线与斜路线各走一遍，按"每帧位移 ÷ 该帧真实耗时"量屏幕速度。
	# 按格定时长时正交步 98px、横向斜步 176px 却一样时长，速度差近一倍；
	# 改成按像素时长后两条路线的速度应当一致，且都等于 HERO_SPEED_PX。
	var _speeds: Array = []
	for _delta in [Vector2i(8, 0), Vector2i(8, 8), Vector2i(0, -8)]:
		var _target := LineTarget(_start, _delta, _grid, _mapW, _mapH)
		print("PROBE line %s -> %s" % [str(_delta), str(_target)])
		if _target.x < 0:
			continue
		view.get("inputView").call("TeleportHero", _start)
		await get_tree().process_frame
		_speeds.append(await WalkSpeed(_target, _start))
	var _okB := not _speeds.is_empty()
	# 期望速度取产品实际生效的档位（地图 tuning 可能覆盖常量，world.json 现在是 600）。
	var _expect := float(view.get("loader").get("heroSpeedPx"))
	if _expect <= 0.0:
		_expect = 300.0
	var _detail := "expect=%.0f " % _expect
	for _raw in _speeds:
		var _entry: Dictionary = _raw
		_detail += "%s:%.0fpx/s(%.0f~%.0f) " % [str(_entry["dir"]),
			float(_entry["mean"]), float(_entry["lo"]), float(_entry["hi"])]
		if float(_entry["mean"]) < _expect * 0.8 or float(_entry["mean"]) > _expect * 1.27:
			_okB = false
	Check(_okB, "B屏幕匀速", _detail.strip_edges())

	# ---- A 打断不回头：走两格的中途改点垂直方向。
	# 若从"出发格"起算新路径，第一步必然往回走、离起点骤降；从脚下格起算就只往侧向走。
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	var _far := LineTarget(_start, Vector2i(6, 0), _grid, _mapW, _mapH)
	var _side := LineTarget(_start, Vector2i(0, 6), _grid, _mapW, _mapH)
	if _far.x >= 0 and _side.x >= 0:
		var _token := view.get("heroView").get("_heroToken") as Control
		var _startPx: Vector2 = view.call("HeroPos", _start)
		view.call("MoveHeroTo", _far)
		for _i in range(40):
			await get_tree().process_frame
		var _before := _token.position
		var _travelled := _before.distance_to(_startPx)
		view.call("MoveHeroTo", _side)
		await get_tree().process_frame
		var _after := _token.position
		Check(_after.distance_to(_before) < 30.0, "A打断不瞬移",
			"travelled=%.1f jump=%.2f" % [_travelled, _after.distance_to(_before)])
		var _noBack := await NoBacktrack(_token, _startPx, _travelled, 45)
		Check(_noBack, "A打断不回头", "travelled=%.1f" % _travelled)
		await WaitMoving()
		view.get("inputView").call("TeleportHero", _start)
		await get_tree().process_frame

	# ---- C A 键随时可用
	var _mid := LineTarget(_start, Vector2i(5, 0), _grid, _mapW, _mapH)
	if _mid.x >= 0:
		view.call("MoveHeroTo", _mid)
		for _i in range(30):
			await get_tree().process_frame
		var _movingNow := bool(view.get("heroView").get("_moving"))
		view.get("inputView").call("ToggleMoveRange")
		var _active := bool(view.get("inputView").get("rangeActive"))
		var _cells: Dictionary = view.get("inputView").get("_rangeCells")
		var _heroCell: Vector2i = view.get("heroView").get("_heroCell")
		var _expected: Dictionary = view.get("inputView").call("ComputeMoveRange", _heroCell)
		Check(_movingNow and _active, "C移动中可开范围",
			"moving=%s active=%s cells=%d" % [str(_movingNow), str(_active), _cells.size()])
		Check(_cells.size() == _expected.size(), "C范围圆心在脚下格",
			"hero_cell=%s got=%d expect=%d" % [str(_heroCell), _cells.size(), _expected.size()])
		await WaitMoving()
		view.get("inputView").call("ToggleMoveRange")

	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


## 打断后不许往回走：离出发格的屏幕距离只能单调不减（容许一帧几十像素的量化抖动）。
func NoBacktrack(token: Control, startPx: Vector2, baseline: float, frames: int) -> bool:
	var _floorD := baseline - 1.0
	for _i in range(frames):
		await get_tree().process_frame
		var _d := token.position.distance_to(startPx)
		if _d < baseline - 60.0:
			print("  .. backtrack at frame %d: d=%.1f base=%.1f" % [_i, _d, baseline])
			return false
		_floorD = minf(_floorD, _d)
	# 侧向改道会斜着走，离起点的欧氏距离会自然缩短一点（约 20px）；留 60px 余量，
	# 仍能抓住"回到上一格里心"的整格回弹（一格 88~176px）。
	return _floorD >= baseline - 60.0


## 找一块空场：半径 10 格全空，八方向走出去都是直线，量速度才不受绕路干扰。
func PickStart(grid: AStarGrid2D, mapW: int, mapH: int) -> Vector2i:
	var _pool: Array = []
	for _y in range(10, mapH - 10):
		for _x in range(10, mapW - 10):
			var _cell := Vector2i(_x, _y)
			var _ok := true
			for _dy in range(-10, 11):
				for _dx in range(-10, 11):
					if grid.is_point_solid(_cell + Vector2i(_dx, _dy)):
						_ok = false
						break
				if not _ok:
					break
			if _ok:
				_pool.append(_cell)
		if _pool.size() > 40:
			break
	if _pool.is_empty():
		return Vector2i(-1, -1)
	return _pool[randi_range(0, _pool.size() - 1)]


## 找一条"纯直线"走的路线：路径每一步方向都一样，否则绕路的时长没法当速度基准。
func LineTarget(from: Vector2i, delta: Vector2i, grid: AStarGrid2D,
		mapW: int, mapH: int) -> Vector2i:
	var _to := from + delta
	if not WorldLogic.InBounds(_to, mapW, mapH) or grid.is_point_solid(_to):
		return Vector2i(-1, -1)
	var _path: Array = WorldLogic.FindPath(from, _to, grid, view.get("loader").get("gatePairs"),
		view.get("loader").get("map"), mapW, mapH)
	if _path.size() < 2:
		return Vector2i(-1, -1)
	var _step: Vector2i = (_path[1] as Vector2i) - (_path[0] as Vector2i)
	for _i in range(1, _path.size()):
		if (_path[_i] as Vector2i) - (_path[_i - 1] as Vector2i) != _step:
			return Vector2i(-1, -1)
	return _to


## 走一条路，按"每帧位移 ÷ 该帧真实耗时"量屏幕速度（像素/秒）。
func WalkSpeed(to: Vector2i, from: Vector2i) -> Dictionary:
	var _token := view.get("heroView").get("_heroToken") as Control
	var _speeds: Array = []
	var _prev := _token.position
	view.call("MoveHeroTo", to)
	var _deadline := Time.get_ticks_msec() + 20000
	while bool(view.get("heroView").get("_moving")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
		var _now := _token.position
		var _dt := get_process_delta_time()
		if _dt > 0.0001:
			_speeds.append(_now.distance_to(_prev) / _dt)
		_prev = _now
	await get_tree().process_frame
	# 头尾各丢两帧（起停那两帧还没到满速）。
	var _body: Array = _speeds.slice(2, maxi(_speeds.size() - 2, 2))
	var _lo := 1.0e9
	var _hi := 0.0
	var _sum := 0.0
	for _raw in _body:
		_lo = minf(_lo, float(_raw))
		_hi = maxf(_hi, float(_raw))
		_sum += float(_raw)
	var _mean := _sum / maxf(float(_body.size()), 1.0)
	return {"dir": to - from, "mean": _mean, "lo": _lo, "hi": _hi, "n": _body.size()}
