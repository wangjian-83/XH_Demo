extends SceneTree

## Locomotion 模块独立单测：不加载场景、不碰 Kernel。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> --script res://tests/LocomotionUnit.gd

const MODEL := preload("res://Assets/Scripts/Locomotion/LocomotionModel.gd")
const MOVER := preload("res://Assets/Scripts/Locomotion/LocomotionMover.gd")
const CONTROLLER := preload("res://Assets/Scripts/Locomotion/ClickControl.gd")
const JOYSTICK := preload("res://Assets/Scripts/Locomotion/JoystickControl.gd")
const HERO_CONTROL := preload("res://Assets/Scripts/Locomotion/HeroController.gd")
const GROUND := preload("res://Assets/Scripts/Locomotion/MediumGround.gd")
const WATER := preload("res://Assets/Scripts/Locomotion/MediumWater.gd")
const AIR := preload("res://Assets/Scripts/Locomotion/MediumAir.gd")
const UNDERGROUND := preload("res://Assets/Scripts/Locomotion/MediumUnderground.gd")

var passCount := 0
var fail := 0


func _initialize() -> void:
	TestModel()
	TestMover()
	TestMediums()
	TestController()
	TestJoystick()
	TestHub()
	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	quit(0 if fail == 0 else 1)


func Check(ok: bool, label: String, detail := "") -> void:
	if ok:
		passCount += 1
	else:
		fail += 1
	var _mark := "PASS" if ok else "FAIL"
	print("  %s %s%s" % [_mark, label, "" if detail.is_empty() else " | " + detail])


func Grid() -> AStarGrid2D:
	var _grid := AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, 8, 8)
	_grid.cell_size = Vector2(1, 1)
	_grid.update()
	return _grid


func TestModel() -> void:
	var _empty := MODEL.Parse({})
	Check(MODEL.Modes(_empty) == ["ground"], "空数据只有地面")
	Check(MODEL.ActiveMode(_empty) == "ground", "空数据当前是地面")
	Check(is_equal_approx(float(MODEL.Tier(_empty, "ground")["speed"]), 300.0), "空数据速度=300，与接入前一致")
	Check(str(MODEL.Tier(_empty, "ground")["pose"]) == "walk", "空数据姿态=walk")

	var _data := {
		"modes": ["ground", "air"],
		"active": "air",
		"tiers": {"walk": {"speed": 260}, "run": {"speed": 480}},
		"air": {"default": "fly", "tiers": {"fly": {"speed": 520}}},
	}
	var _m := MODEL.Parse(_data)
	Check(MODEL.Modes(_m) == ["ground", "air"], "能力列表按数据声明")
	Check(MODEL.ActiveMode(_m) == "air", "active 生效")
	Check(is_equal_approx(float(MODEL.Tier(_m, "ground", "run")["speed"]), 480.0), "跑档读数据")
	Check(is_equal_approx(float(MODEL.Tier(_m, "air")["speed"]), 520.0), "默认档按介质取")
	Check(is_equal_approx(float(MODEL.Tier(_m, "ground", "sneak")["speed"]), 150.0), "没写的档回落到缺省")
	Check(MODEL.SetActive(_m, "water") == false, "没声明的介质不能切")

	var _declared := MODEL.Parse({"modes": ["ground", "air"]})
	Check(MODEL.Modes(_declared) == ["ground", "air"], "只声明能力、不写参数也能解析")
	Check(is_equal_approx(float(MODEL.Tier(_declared, "air")["speed"]), 420.0), "air 参数全走缺省")

	var _asText := MODEL.Parse("{\"modes\":[\"ground\"],\"tiers\":{\"walk\":{\"speed\":333}}}")
	Check(is_equal_approx(float(MODEL.Tier(_asText, "ground")["speed"]), 333.0), "字符串 JSON 也能解析")


func TestMover() -> void:
	var _mover = MOVER.new()
	var _one := PackedVector2Array([Vector2.ZERO])
	Check(_mover.Begin(_one, 100.0) == false, "单点路径不接受")

	var _pts := PackedVector2Array([Vector2(0, 0), Vector2(100, 0), Vector2(100, 100)])
	Check(_mover.Begin(_pts, 100.0), "两点以上开始走")
	var _r1: Dictionary = _mover.Advance(0.5)
	var _p1: Vector2 = _r1["pos"]
	Check(is_equal_approx(_p1.x, 50.0), "半秒走 50 像素", str(_p1))
	Check(int(_r1["Index"]) == 0, "还没到第一个路点")
	Check(is_equal_approx(_mover.SegmentFraction(), 0.5), "当前段进度=0.5")
	var _r2: Dictionary = _mover.Advance(0.5)
	var _p2: Vector2 = _r2["pos"]
	Check(_p2.is_equal_approx(Vector2(100, 0)), "1 秒到第一个路点", str(_p2))
	Check(int(_r2["Index"]) == 1, "路点数 +1")
	var _r3: Dictionary = _mover.Advance(1.0)
	var _p3: Vector2 = _r3["pos"]
	Check(bool(_r3["done"]), "走完")
	Check(_p3.is_equal_approx(Vector2(100, 100)), "落在终点", str(_p3))
	Check(_mover.IsMoving() == false, "走完自动停")

	var _fast = MOVER.new()
	_fast.Begin(PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(20, 0)]), 100.0)
	var _rf: Dictionary = _fast.Advance(0.15)
	var _pf: Vector2 = _rf["pos"]
	Check(is_equal_approx(_pf.x, 15.0), "一帧跨过路点不丢距离", str(_pf))
	Check(int(_rf["Index"]) == 1, "跨过的路点记进 index")

	var _paused = MOVER.new()
	_paused.Begin(PackedVector2Array([Vector2(0, 0), Vector2(100, 0)]), 100.0)
	_paused.Pause()
	var _rp: Dictionary = _paused.Advance(1.0)
	var _pp: Vector2 = _rp["pos"]
	Check(_pp.is_equal_approx(Vector2.ZERO), "暂停时不动")
	_paused.Resume()
	var _rr: Dictionary = _paused.Advance(1.0)
	Check(bool(_rr["done"]), "恢复后走完")


func TestMediums() -> void:
	var _grid := Grid()
	_grid.set_point_solid(Vector2i(2, 2), true)
	var _ground = GROUND.new()
	Check(_ground.Ready() == false, "没绑网格时地面未就绪")
	_ground.Bind(_grid, 8, 8)
	Check(_ground.Ready(), "绑网格后就绪")
	Check(_ground.AllowsCell(Vector2i(1, 1)), "空地可过")
	Check(_ground.AllowsCell(Vector2i(2, 2)) == false, "实心格不可过")
	Check(_ground.AllowsCell(Vector2i(8, 0)) == false, "越界不可过")
	Check(is_equal_approx(_ground.StepCost(Vector2i(1, 1), Vector2i(1, 2)), 1.0), "一步代价=1")

	var _cellsGround = GROUND.new()
	_cellsGround.BindSource(
		func(cell: Vector2i) -> bool: return cell.x < 2,
		func(_from: Vector2i, _to: Vector2i) -> float: return 2.0)
	Check(_cellsGround.Ready(), "注入查询后地面就绪")
	Check(_cellsGround.AllowsCell(Vector2i(1, 0)), "注入通行=真")
	Check(_cellsGround.AllowsCell(Vector2i(2, 0)) == false, "注入通行=假")
	Check(is_equal_approx(_cellsGround.StepCost(Vector2i.ZERO, Vector2i(1, 0)), 2.0), "注入代价生效")

	var _water = WATER.new()
	Check(_water.Ready() == false, "水面未接数据时未就绪")
	_water.Bind(func(cell: Vector2i) -> int: return 3 if cell.x == 0 else 0, [3], 8, 8)
	Check(_water.Ready(), "注入地形查询后就绪")
	Check(_water.AllowsCell(Vector2i(0, 1)), "水地形可过")
	Check(_water.AllowsCell(Vector2i(1, 1)) == false, "非水地形不可过")

	Check(AIR.new().Ready() == false, "空中未接高度轴未就绪")
	Check(UNDERGROUND.new().Ready() == false, "地下未接层数据未就绪")


func TestController() -> void:
	var _grid := Grid()
	var _ground = GROUND.new()
	_ground.Bind(_grid, 8, 8)
	var _model := MODEL.Parse({})
	var _ctl = CONTROLLER.new()
	_ctl.Setup(_model, {"ground": _ground}, Vector2i.ZERO,
		func(cell: Vector2i) -> Vector2: return Vector2(cell.x * 100.0, cell.y * 100.0))
	var _steps: Array = []
	var _fin: Array = []
	var _denied: Array = []
	_ctl.StepReached.connect(func(cell: Vector2i) -> void: _steps.append(cell))
	_ctl.Finished.connect(func(cell: Vector2i) -> void: _fin.append(cell))
	_ctl.Blocked.connect(func(reason: String) -> void: _denied.append(reason))

	var _path := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]
	Check(_ctl.RequestMove(_path, Vector2.ZERO), "请求移动成功")
	var _seg0: Dictionary = _ctl.SegmentCells()
	Check(_seg0["from"] == Vector2i(0, 0) and _seg0["to"] == Vector2i(1, 0), "镜头段=出发格到下一格")
	Check(is_equal_approx(float(_seg0["t"]), 0.0), "刚出发时段进度=0")
	_ctl.Tick(0.1)
	Check(_steps.is_empty(), "没到格不发 step")
	Check(is_equal_approx(float(_ctl.SegmentCells()["t"]), 0.3), "走了 30/100 像素，段进度=0.3")
	_ctl.Tick(0.4)
	Check(_steps.size() == 1 and _steps[0] == Vector2i(1, 0), "跨过第一格发一次")
	_ctl.Tick(0.4)
	Check(_steps.size() == 2 and _steps[1] == Vector2i(2, 0), "第二格再发一次")
	Check(_fin.size() == 1 and _fin[0] == Vector2i(2, 0), "走完发 finished")
	Check(_ctl.CurrentCell() == Vector2i(2, 0), "脚下格更新")
	Check(_ctl.IsMoving() == false, "走完回 idle")
	Check(is_equal_approx(float(_ctl.Tier()["speed"]), 300.0), "控制器速度来自模型")

	_steps.clear()
	_fin.clear()
	Check(_ctl.RequestMove([Vector2i(2, 0), Vector2i(3, 0)], Vector2(200, 0)), "再次请求移动")
	_ctl.Tick(0.1)
	_ctl.Pause()
	var _before: Vector2 = _ctl.Position()
	_ctl.Tick(1.0)
	Check(_ctl.Position().is_equal_approx(_before), "暂停期间不动")
	_ctl.Resume()
	_ctl.Tick(1.0)
	Check(_fin.size() == 1 and _fin[0] == Vector2i(3, 0), "恢复后走完")

	_grid.set_point_solid(Vector2i(4, 0), true)
	_steps.clear()
	_fin.clear()
	_denied.clear()
	Check(_ctl.RequestMove([Vector2i(3, 0), Vector2i(4, 0)], Vector2(300, 0)) == false, "实心格拒绝")
	Check(_denied.size() == 1 and _denied[0] == "cell", "拒绝原因=cell")

	_steps.clear()
	_fin.clear()
	_ctl.RequestMove([Vector2i(3, 0), Vector2i(2, 0)], Vector2(300, 0))
	_ctl.Tick(0.05)
	_ctl.Abort()
	Check(_ctl.IsMoving() == false, "中止回 idle")
	Check(_fin.is_empty(), "中止不发 finished")

	var _airModel := MODEL.Parse({"modes": ["ground", "air"], "active": "air"})
	var _airCtl = CONTROLLER.new()
	_airCtl.Setup(_airModel, {"ground": _ground}, Vector2i.ZERO,
		func(cell: Vector2i) -> Vector2: return Vector2(cell.x * 100.0, cell.y * 100.0))
	var _airDenied: Array = []
	_airCtl.Blocked.connect(func(reason: String) -> void: _airDenied.append(reason))
	Check(_airCtl.CanMove() == false, "没有可用介质时不能动")
	Check(_airCtl.RequestMove([Vector2i(0, 0), Vector2i(1, 0)], Vector2.ZERO) == false, "未接入介质拒绝移动")
	Check(_airDenied.size() == 1 and _airDenied[0] == "mode", "拒绝原因=mode")
	Check(_airCtl.SetMode("ground"), "能切回有介质的档")
	Check(_ctl.SetMode("water") == false, "数据没声明的介质切不过去")


func TestJoystick() -> void:
	var _ground = GROUND.new()
	_ground.BindSource(func(_cell: Vector2i) -> bool: return true)
	var _model := MODEL.Parse({})
	var _j = JOYSTICK.new()
	_j.Setup(_model, {"ground": _ground}, Vector2i.ZERO,
		func(cell: Vector2i) -> Vector2: return Vector2(cell.x * 100.0, cell.y * 100.0),
		Vector2.ZERO,
		func(_pos: Vector2) -> Vector2i: return Vector2i.ZERO)
	var _finished: Array = []
	_j.Finished.connect(func(cell: Vector2i) -> void: _finished.append(cell))
	for _angle in [7.5, 11.0, 12.0, 33.3]:
		_j.Abort()
		_j.Adopt(Vector2.ZERO, Vector2i.ZERO)
		_j.SetDirection(Vector2.from_angle(deg_to_rad(_angle)))
		_j.Tick(1.0)
		var _p: Vector2 = _j.Position()
		var _actual := rad_to_deg(atan2(_p.y, _p.x))
		Check(is_equal_approx(_p.length(), 300.0), "摇杆 %.1f° 一秒走 300 像素" % _angle, str(_p))
		Check(absf(AngleDifference(deg_to_rad(_actual), deg_to_rad(_angle))) < deg_to_rad(0.05),
			"摇杆 %.1f° 不吸附八方向（实际 %.2f°）" % [_angle, _actual])
	_j.SetDirection(Vector2.ZERO)
	Check(_j.IsMoving() == false, "摇杆松手回 idle")
	Check(not _finished.is_empty(), "摇杆松手发 finished")
	# 跨格上报：摇杆走路期间也要把脚下格变化发出去（遭遇判定/怪物视野都读这个格） .
	var _steps: Array = []
	var _walk = JOYSTICK.new()
	_walk.Setup(_model, {"ground": _ground}, Vector2i.ZERO,
		func(cell: Vector2i) -> Vector2: return Vector2(cell.x * 100.0, cell.y * 100.0),
		Vector2.ZERO,
		func(pos: Vector2) -> Vector2i:
			return Vector2i(int(floor(pos.x / 100.0)), int(floor(pos.y / 100.0))))
	_walk.StepReached.connect(func(cell: Vector2i) -> void: _steps.append(cell))
	_walk.SetDirection(Vector2(1.0, 0.0))
	for _i in range(5):
		_walk.Tick(0.1)
	Check(_steps == [Vector2i(1, 0)], "摇杆跨格发一次 step（%s）" % str(_steps))


func TestHub() -> void:
	var _ground = GROUND.new()
	_ground.BindSource(func(_cell: Vector2i) -> bool: return true)
	var _model := MODEL.Parse({})
	var _hub = HERO_CONTROL.new()
	_hub.Setup(_model, {"ground": _ground}, Vector2i.ZERO,
		func(cell: Vector2i) -> Vector2: return Vector2(cell.x * 100.0, cell.y * 100.0),
		Vector2.ZERO,
		func(_pos: Vector2) -> Vector2i: return Vector2i.ZERO)
	Check(_hub.ActiveKind() == "click", "中控默认点击实现")
	Check(_hub.RequestMove([Vector2i(0, 0), Vector2i(1, 0)], Vector2.ZERO), "中控点击路径可走")
	_hub.Tick(0.2)
	Check(is_equal_approx(_hub.Position().x, 60.0), "中控点击实现推进")
	var _before: Vector2 = _hub.Position()
	_hub.SetStrategy("direct")
	Check(_hub.ActiveKind() == "direct", "中控切摇杆实现")
	Check(_hub.Position().is_equal_approx(_before), "切换保留当前位置")
	Check(_hub.RequestMove([Vector2i(0, 0), Vector2i(1, 0)], _hub.Position()) == false,
		"摇杆实现不接受点击路径")
	_hub.SetDirection(Vector2.from_angle(deg_to_rad(12.0)))
	_hub.Tick(1.0)
	var _moved: Vector2 = _hub.Position() - _before
	var _actual := rad_to_deg(atan2(_moved.y, _moved.x))
	Check(absf(AngleDifference(deg_to_rad(_actual), deg_to_rad(12.0))) < deg_to_rad(0.05),
		"中控摇杆任意角度（实际 %.2f°）" % _actual)
	_hub.SetStrategy("click")
	Check(_hub.ActiveKind() == "click", "中控切回点击实现")
	Check(_hub.ModeId() == "ground", "公共介质档一致")
	_hub.Teardown()


func AngleDifference(a: float, b: float) -> float:
	return atan2(sin(a - b), cos(a - b))
