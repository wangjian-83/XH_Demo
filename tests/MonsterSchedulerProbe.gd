extends SceneTree

## 怪物统一分帧调度探针（2026-11-15 主管定案）：
##   1) 列表统一遍历：移动每帧全跑，思考按时间预算轮转，游标不饿死；
##   2) 预算 0 也至少跑一只；空/坏脑子不炸；
##   3) 真 MonsterBrain 拆分：tick_motion 不问 AI，tick_think 才问；
##      被跳过帧的时间攒进 _think_delta，LOD 询问节拍不丢。
## 纯单元：假脑子 + 假门面，不读图/不写盘。
## 运行：godot --headless --path . --script res://tests/MonsterSchedulerProbe.gd

const MONSTER_BRAIN := preload("res://Assets/Scripts/Adventure/MonsterBrain.gd")
const MONSTER_WORLD_SCRIPT := preload("res://Assets/Scripts/Adventure/MonsterWorld.gd")
const SCHEDULER_SCRIPT := preload("res://Assets/Scripts/Adventure/MonsterScheduler.gd")

var ok := 0
var bad := 0


class FakeBrain:
	var motionCount := 0
	var thinkCount := 0
	var thinkCostUsec := 0

	func TickMotion(_delta: float) -> void:
		motionCount += 1

	func TickThink() -> void:
		thinkCount += 1
		if thinkCostUsec > 0:
			OS.delay_usec(thinkCostUsec)


class CountService:
	var count := 0

	func ChooseIntent(_actor: Dictionary, _ctx: Dictionary) -> Dictionary:
		count += 1
		return {"state": "wait", "action": {"action": "wait"}}


func _initialize() -> void:
	TestRoundRobin()
	TestBudgetZeroAndNull()
	TestRealBrainSplit()
	if bad == 0:
		print("RESULT: ALL PASS (%d)" % ok)
	else:
		print("RESULT: %d passed, %d failed" % [ok, bad])
	quit(0 if bad == 0 else 1)


## 预算 1ms + 每次思考 5ms：一帧只轮到一只；5 帧后全员各想一次，移动每帧全员都跑。
func TestRoundRobin() -> void:
	var _scheduler = SCHEDULER_SCRIPT.new()
	var _brains: Array = []
	for _i in range(5):
		var _brain := FakeBrain.new()
		_brain.thinkCostUsec = 5000
		_brains.append(_brain)
	_scheduler.SetBrains(_brains)
	_scheduler.SetBudgetMs(1.0)
	_scheduler.Tick(0.016)
	Check(MotionAll(_brains, 1), "一帧：5 只全部跑了移动")
	Check(ThinkTotal(_brains) == 1, "预算 1ms / 思考 5ms：一帧只想了 1 只（实际 %d）"
		% ThinkTotal(_brains))
	Check(_scheduler.LastProcessed() == 1, "上一帧实际处理 1 只")
	for _i in range(4):
		_scheduler.Tick(0.016)
	Check(ThinkTotal(_brains) == 5, "5 帧后全员各想一次（实际 %d）" % ThinkTotal(_brains))
	Check(MotionAll(_brains, 5), "5 帧后每只都移动了 5 次")
	Check(EachThinkOnce(_brains), "轮转均匀：每只恰好想 1 次，没有饿死/重复")


## 预算 0 仍必须跑一只；列表里有 null 不崩；大预算把便宜脑一次轮完。
func TestBudgetZeroAndNull() -> void:
	var _scheduler = SCHEDULER_SCRIPT.new()
	var _cheap: Array = [FakeBrain.new(), FakeBrain.new(), FakeBrain.new()]
	_scheduler.SetBrains(_cheap)
	_scheduler.SetBudgetMs(0.0)
	_scheduler.Tick(0.016)
	Check(ThinkTotal(_cheap) == 1, "预算 0：仍至少想 1 只（实际 %d）" % ThinkTotal(_cheap))
	_scheduler.SetBudgetMs(100.0)
	_scheduler.Tick(0.016)
	Check(ThinkTotal(_cheap) == 4, "大预算 + 零成本：一轮把剩下 3 只想完（实际 %d）"
		% ThinkTotal(_cheap))
	var _withNull: Array = [null, FakeBrain.new(), null]
	var _scheduler2 = SCHEDULER_SCRIPT.new()
	_scheduler2.SetBrains(_withNull)
	_scheduler2.SetBudgetMs(100.0)
	_scheduler2.Tick(0.016)
	Check(_scheduler2.Size() == 3 and (_withNull[1] as FakeBrain).thinkCount == 1,
		"列表含 null：空位跳过，真脑子照想")
	# 重建列表游标取模，不清零。
	var _scheduler3 = SCHEDULER_SCRIPT.new()
	var _first: Array = [FakeBrain.new(), FakeBrain.new()]
	_scheduler3.SetBrains(_first)
	_scheduler3.SetBudgetMs(0.0)
	_scheduler3.Tick(0.016)
	_scheduler3.SetBrains([FakeBrain.new(), FakeBrain.new(), FakeBrain.new()])
	Check(_scheduler3.Size() == 3, "重建列表允许扩容")


## 真执行器：移动相位不问 AI；思考相位才问；被跳过的帧时间攒着给 LOD 节拍。
func TestRealBrainSplit() -> void:
	var _world = MakeWorld()
	var _service := CountService.new()
	var _brain = MONSTER_BRAIN.new()
	_brain.Setup(_world, {"id": "m1", "x": 50, "y": 50, "enemyId": "e"},
		"test", "probe:m1", Vector2i(50, 50), _service)
	_brain.TickMotion(0.5)
	Check(_service.count == 0, "tick_motion：不问 AI（询问 %d 次）" % _service.count)
	Check(str(_brain.State()) == "", "tick_motion：不产生状态")
	_brain.TickThink()
	Check(_service.count == 1, "tick_think：真问一次 AI（%d）" % _service.count)
	Check(str(_brain.State()) == "wait", "tick_think：状态落地 wait")
	_brain.Tick(0.5)
	Check(_service.count == 2, "tick 兼容入口：移动+思考各一次（%d）" % _service.count)

	# LOD 询问间隔 1 秒：先攒 0.6 秒不问，再攒 0.5 秒（跨帧累计）→ 问一次。
	var _world2 = MakeWorld()
	var _service2 := CountService.new()
	var _brain2 = MONSTER_BRAIN.new()
	_brain2.Setup(_world2, {"id": "m2", "x": 50, "y": 50, "enemyId": "e"},
		"test", "probe:m2", Vector2i(50, 50), _service2)
	_brain2.ApplySettings({
		"enabled": true,
		"nearDecisionInterval": 1.0,
		"farDecisionInterval": 1.0,
		"viewHysteresisCells": 2,
		"perceiveRadiusCells": 8,
		"modulation": {
			"angerSpeedBonus": 0.5,
			"fearSpeedBonus": -0.2,
			"angerWanderRadiusBonus": 1.0,
		},
	})
	_brain2.TickMotion(0.6)
	_brain2.TickThink()
	Check(_service2.count == 0, "分帧累计：0.6s 未到 1s 询问间隔 → 不问（%d）" % _service2.count)
	_brain2.TickMotion(0.5)
	_brain2.TickThink()
	Check(_service2.count == 1, "分帧累计：再攒 0.5s（总 1.1s）→ 问一次（%d）" % _service2.count)


func MakeWorld():
	var _world = MONSTER_WORLD_SCRIPT.new()
	_world.HeroCell = func() -> Vector2i: return Vector2i(80, 80)
	_world.CellFree = func(_cell: Vector2i) -> bool: return true
	_world.path = func(fromCell: Vector2i, toCell: Vector2i) -> Array: return [fromCell, toCell]
	_world.PosOf = func(_cell: Vector2i, _size: Vector2) -> Vector2: return Vector2.ZERO
	_world.TokenAt = func(_cell: Vector2i) -> Control: return null
	_world.move = func(_obj: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> bool: return true
	_world.stunned = func(_cell: Vector2i) -> bool: return false
	_world.StepPixels = func(_from: Vector2i, _to: Vector2i) -> float: return 1.0
	_world.BattleActive = func() -> bool: return false
	_world.items = func() -> Dictionary: return {}
	_world.quests = func() -> Dictionary: return {}
	_world.gold = func() -> int: return 0
	_world.NowHour = func() -> float: return 12.0
	_world.IsDay = func() -> bool: return true
	_world.ViewTier = func(_cell: Vector2i, wasNear: bool) -> int: return 0
	return _world


func MotionAll(brains: Array, expected: int) -> bool:
	for _raw in brains:
		if (_raw as FakeBrain).motionCount != expected:
			return false
	return true


func ThinkTotal(brains: Array) -> int:
	var _total := 0
	for _raw in brains:
		_total += (_raw as FakeBrain).thinkCount
	return _total


func EachThinkOnce(brains: Array) -> bool:
	for _raw in brains:
		if (_raw as FakeBrain).thinkCount != 1:
			return false
	return true


func Check(cond: bool, label: String) -> void:
	if cond:
		ok += 1
		print("PASS %02d: %s" % [ok, label])
	else:
		bad += 1
		printerr("FAIL: %s" % label)
