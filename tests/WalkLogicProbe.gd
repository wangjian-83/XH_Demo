extends SceneTree

## 共用走格件 WalkLogic 探针（wander 试点，2026-11-16）：
## 采样规则（半径/16 次/跳过原地）与歇息时长，和两个执行器改造前的实现逐项对账。
## 只跑纯函数，不碰节点/世界。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/WalkLogicProbe.gd
const WALK_LOGIC := preload("res://Assets/Scripts/Adventure/WalkLogic.gd")

var passCount := 0
var fail := 0


func _initialize() -> void:
	TestPickEquivalence()
	TestPauseEquivalence()
	print("RESULT: %d pass / %d fail" % [passCount, fail])
	quit(0 if fail == 0 else 1)


func TestPickEquivalence() -> void:
	# 1) 怪物口径（半径含负/零、全可站/部分可站/全不可站）
	for _radius in [1, 3, 4, 0]:
		var _a := OldMonsterPick(_radius, 1234)
		var _b := NewPick(_radius, 1234)
		Check(_a == _b, "怪物口径 radius=%d 采样一致（旧 %s / 新 %s）" % [_radius, _a, _b])
	# 2) 确定性：同 seed 同结果
	Check(NewPick(3, 99) == NewPick(3, 99), "同 seed 结果一致")
	# 3) 只放行一部分格：命中的格必须满足谓词，且 200 个 seed 里至少命中一次
	#    （单次 16 采样的命中是概率事件，不能拿单个 seed 当断言）。
	var _allowed := 0
	var _allValid := true
	for _seedValue in range(200):
		var _picked := WALK_LOGIC.PickWanderCell(Rng(_seedValue), Vector2i(5, 5), 3,
			func(cell: Vector2i) -> bool: return cell.x >= 6)
		if _picked == Vector2i(-1, -1):
			continue
		_allowed += 1
		if _picked.x < 6 or maxi(absi(_picked.x - 5), absi(_picked.y - 5)) > 3:
			_allValid = false
	Check(_allowed > 0 and _allValid, "命中必满足谓词且在半径内（200 seed 命中 %d 次）" % _allowed)
	# 4) 全不可站：16 次后返回 (-1,-1)
	var _none := WALK_LOGIC.PickWanderCell(Rng(6), Vector2i(5, 5), 3,
		func(_cell: Vector2i) -> bool: return false)
	Check(_none == Vector2i(-1, -1), "全不可站返回 (-1,-1)（实际 %s）" % _none)
	# 5) 零偏移必须跳过：200 个 seed 都不许把原地当目标。
	var _originSkipped := true
	for _seedValue in range(200):
		var _picked := WALK_LOGIC.PickWanderCell(Rng(_seedValue), Vector2i(5, 5), 2,
			func(_cell: Vector2i) -> bool: return true)
		if _picked == Vector2i(5, 5):
			_originSkipped = false
			break
	Check(_originSkipped, "不把原地当闲逛目标（200 seed）")


func TestPauseEquivalence() -> void:
	# 怪物旧实现 _duration("pause")：数字原样、数组 randf_range、缺省 randf_range
	for _action in [{"pause": 0.0}, {"pause": 1.5}, {"pause": [1.2, 3.2]}, {}]:
		var _a := OldMonsterPause(_action, 4242)
		var _b := WALK_LOGIC.PauseSeconds(Rng(4242), _action, Vector2(1.2, 3.2), 0.0)
		Check(is_equal_approx(_a, _b), "怪物 pause %s 一致（旧 %.4f / 新 %.4f）" % [str(_action), _a, _b])
	# NPC 旧实现 _npc_pause_of：显式值抬到 0.1
	for _action in [{"pause": 0.0}, {"pause": 0.05}, {"pause": 2.0}, {"pause": [0.0, 0.05]}, {}]:
		var _a := OldNpcPause(_action, 777)
		var _b := WALK_LOGIC.PauseSeconds(Rng(777), _action, Vector2(1.2, 3.2), 0.1)
		Check(is_equal_approx(_a, _b), "NPC pause %s 一致（旧 %.4f / 新 %.4f）" % [str(_action), _a, _b])


func Rng(seedValue: int) -> RandomNumberGenerator:
	var _rng := RandomNumberGenerator.new()
	_rng.seed = seedValue
	return _rng


func NewPick(radius: int, seedValue: int) -> Vector2i:
	var _freeAll := func(_cell: Vector2i) -> bool: return true
	return WALK_LOGIC.PickWanderCell(Rng(seedValue), Vector2i(5, 5), radius, _freeAll)


## 旧怪物实现逐字复刻（半径、16 次、跳过零偏移、rng 调用顺序都一致）。
func OldMonsterPick(radius: int, seedValue: int) -> Vector2i:
	var _rng := Rng(seedValue)
	for _attempt in range(16):
		var _off := Vector2i(_rng.randi_range(-radius, radius), _rng.randi_range(-radius, radius))
		if _off == Vector2i.ZERO:
			continue
		return Vector2i(5, 5) + _off
	return Vector2i(-1, -1)


func OldMonsterPause(action: Dictionary, seedValue: int) -> float:
	var _rng := Rng(seedValue)
	var _raw: Variant = action.get("pause", null)
	if _raw is Array and (_raw as Array).size() >= 2:
		return _rng.randf_range(float((_raw as Array)[0]), float((_raw as Array)[1]))
	if _raw is int or _raw is float:
		return float(_raw)
	return _rng.randf_range(1.2, 3.2)


func OldNpcPause(action: Dictionary, seedValue: int) -> float:
	var _rng := Rng(seedValue)
	var _raw: Variant = action.get("pause", null)
	if _raw is int or _raw is float:
		return maxf(float(_raw), 0.1)
	if _raw is Array and (_raw as Array).size() >= 2:
		return maxf(_rng.randf_range(float((_raw as Array)[0]), float((_raw as Array)[1])), 0.1)
	return _rng.randf_range(1.2, 3.2)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		print("  FAIL  " + label)
