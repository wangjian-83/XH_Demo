extends SceneTree

## 怪执行器（monster_brain.gd）冒烟：假世界 + 假 AI 服务，锁"按 JSON 动作执行"这一层——
##   巡（wander 在出生格半径内走）/ 追（chase 贴到英雄身边停，不踩英雄格）/
##   打（engage 贴上只发一次）/ 回家（home 走回出生格）/ 待机（wait 不动）/
##   世界侧闸门（战斗进行中，定身，无落脚点都不动）/ token 按格插值。
## 只跑逻辑，不碰真地图，不读盘；阶段切换另有 _monster_ai_probe 锁。
##
## 用法：Godot_v4.5.2-stable_win64_console.exe --headless --path . --script res://tests/MonsterBrainProbe.gd

const BRAIN := preload("res://Assets/Scripts/Adventure/MonsterBrain.gd")

var passCount := 0
var fail := 0
var firstFail := ""


class FakeService extends RefCounted:
	var reply: Dictionary = {}
	var lastCtx: Dictionary = {}

	func ChooseIntent(_actor: Dictionary, ctx: Dictionary) -> Dictionary:
		lastCtx = ctx.duplicate(true)
		return reply.duplicate(true)


## 一次场景的句柄：brain / service / world / adapter 都是对象，点号访问。
class Spawn extends RefCounted:
	var brain = null
	var service = null
	var world = null
	var adapter = null
	var obj: Dictionary = {}


## 假世界：格坐标 + 封格/占位表，挪格跟真世界同口径（旧的放开，新的封上）。
## 可变值放 state 字典里（lambda 捕获同一个引用，计数/日志跨调用都看得到）。
class FakeWorld extends RefCounted:
	const WORLD_LOGIC_REF := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
	const MONSTER_WORLD_REF := preload("res://Assets/Scripts/Adventure/MonsterWorld.gd")

	var state := {
		"mapW": 40, "mapH": 24,
		"solid": {}, "occupied": {},
		"hero": Vector2i(36, 12),
		"battleCalls": 0, "WorkPoint": Vector2i(-1, -1),
		"consumeCalls": 0, "battleOn": false, "stunned": false,
		"moves": [],
	}
	var token: Control = null

	func Build(obj: Dictionary) -> Variant:
		var _w = MONSTER_WORLD_REF.new()
		_w.PosOf = func(cell: Vector2i, size: Vector2) -> Vector2:
			return WORLD_LOGIC_REF.ObjectPos(cell, size, "monster",
				int(state["mapH"]), WORLD_LOGIC_REF.DEFAULT_TILE)
		_w.HeroCell = func() -> Vector2i:
			var _hero: Vector2i = state["hero"]
			return _hero
		_w.TargetCell = func(_o: Dictionary) -> Vector2i:
			var _hero: Vector2i = state["hero"]
			return _hero
		_w.CellFree = func(cell: Vector2i) -> bool:
			if cell.x < 0 or cell.y < 0 \
					or cell.x >= int(state["mapW"]) or cell.y >= int(state["mapH"]):
				return false
			if cell == state["hero"]:
				return false
			if (state["solid"] as Dictionary).has(cell):
				return false
			if (state["occupied"] as Dictionary).has(cell):
				return false
			return true
		_w.path = func(fromCell: Vector2i, toCell: Vector2i) -> Array:
			var _grid := AStarGrid2D.new()
			_grid.region = Rect2i(0, 0, int(state["mapW"]), int(state["mapH"]))
			_grid.cell_size = Vector2(1, 1)
			_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
			_grid.update()
			for _rawCell in state["solid"]:
				_grid.set_point_solid(_rawCell, true)
			return WORLD_LOGIC_REF.FindPath(fromCell, toCell, _grid, [], {"tiles": []},
				int(state["mapW"]), int(state["mapH"]), WORLD_LOGIC_REF.DEFAULT_TILE)
		_w.TokenAt = func(_cell: Vector2i) -> Control:
			return token
		_w.move = func(o: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> bool:
			if (state["occupied"] as Dictionary).has(newCell):
				return false
			(state["occupied"] as Dictionary).erase(oldCell)
			(state["occupied"] as Dictionary)[newCell] = true
			(state["solid"] as Dictionary).erase(oldCell)
			(state["solid"] as Dictionary)[newCell] = true
			o["x"] = newCell.x
			o["y"] = newCell.y
			(state["moves"] as Array).append(newCell)
			return true
		_w.WorkPoint = func(_o: Dictionary) -> Vector2i:
			return state["WorkPoint"]
		_w.ConsumeResource = func(_o: Dictionary) -> bool:
			state["consumeCalls"] = int(state["consumeCalls"]) + 1
			return true
		_w.stunned = func(_cell: Vector2i) -> bool:
			return bool(state["stunned"])
		_w.StepPixels = func(fromCell: Vector2i, toCell: Vector2i) -> float:
			return WORLD_LOGIC_REF.StepPixels(toCell - fromCell, WORLD_LOGIC_REF.DEFAULT_TILE)
		_w.BattleActive = func() -> bool:
			return bool(state["battleOn"])
		return _w

	func Occupy(cell: Vector2i) -> void:
		(state["occupied"] as Dictionary)[cell] = true
		(state["solid"] as Dictionary)[cell] = true

	func Seal(cell: Vector2i) -> void:
		(state["solid"] as Dictionary)[cell] = true


func _initialize() -> void:
	Run()


func Run() -> void:
	TestWander()
	TestChase()
	TestEngageOnce()
	TestHeroSight()
	TestHome()
	TestChaseOrigin()
	TestGoto()
	TestFlee()
	TestFollow()
	TestPatrolRoute()
	TestGuardPoint()
	TestTimedActions()
	TestWorkConsumes()
	TestWorkVisual()
	TestWaitAndGates()
	TestBlocked()
	TestTokenSlide()
	Finish()


## 闲逛：20 秒里至少挪 3 格，且每格都落在出生格切比雪夫半径 2 内。
func TestWander() -> void:
	var _world := FakeWorld.new()
	var _s := CreateSpawn(_world, Vector2i(10, 10), Vector2i(10, 10))
	_s.service.reply = {"state": "patrol", "action": {
		"action": "wander", "radius": 2, "pause": [0.2, 0.2], "speed": 200}}
	Tick(_s.brain, 20.0)
	var _moves: Array = _world.state["moves"]
	Check(_moves.size() >= 3, "wander: 20 秒内至少走 3 格（%d 格）" % _moves.size())
	var _inRadius := true
	for _raw in _moves:
		var _cell: Vector2i = _raw
		if maxi(absi(_cell.x - 10), absi(_cell.y - 10)) > 2:
			_inRadius = false
			break
	Check(_inRadius, "wander: 每一步都在出生格半径 2 内")
	Check(_s.brain.Cell() != Vector2i(10, 10) or _moves.size() > 0, "wander: 确实离开过出生格")


## 追踪：主角 10 格外 -> 走到贴身圈停下；一步都没踩到英雄格；ctx 距离按格给。
func TestChase() -> void:
	var _world := FakeWorld.new()
	_world.state["hero"] = Vector2i(20, 10)
	var _s := CreateSpawn(_world, Vector2i(10, 10), Vector2i(10, 10))
	_s.service.reply = {"state": "chase", "action": {
		"action": "chase", "speed": 200, "repath": 0.3, "stop": 1.6, "leash": 14}}
	Tick(_s.brain, 15.0)
	var _cell: Vector2i = _s.brain.Cell()
	var _cheb := maxi(absi(_cell.x - 20), absi(_cell.y - 10))
	Check(_cheb <= 1 and _cell != Vector2i(20, 10),
		"chase: 停在英雄贴身圈（%s，切比雪夫 %d）" % [str(_cell), _cheb])
	var _touchedHero := false
	for _raw in _world.state["moves"]:
		if _raw == Vector2i(20, 10):
			_touchedHero = true
			break
	Check(not _touchedHero, "chase: 没踩过英雄格")
	var _ctx: Dictionary = _s.service.lastCtx
	Check(is_equal_approx(float(_ctx.get("homeDist", -1.0)),
		Vector2(_cell - Vector2i(10, 10)).length()), "chase: ctx.homeDist 按格给")
	Check(float(_ctx.get("actorDist", 9999.0)) < 8.0, "chase: ctx.actorDist 跟着靠近变小")


## 交战：AI 只追到贴身圈停步，不判/不发起玩家战斗（交给玩家角色身上的遭遇模块）。
func TestEngageOnce() -> void:
	var _world := FakeWorld.new()
	_world.state["hero"] = Vector2i(11, 10)
	var _s := CreateSpawn(_world, Vector2i(10, 10), Vector2i(10, 10))
	_s.service.reply = {"state": "engage", "action": {"action": "engage", "speed": 200}}
	Tick(_s.brain, 3.0)
	Check(int(_world.state["battleCalls"]) == 0, "engage: AI 不发起玩家战斗（%d）"
		% int(_world.state["battleCalls"]))
	var _cell: Vector2i = _s.brain.Cell()
	Check(absi(_cell.x - 11) + absi(_cell.y - 10) <= 1 and _cell != Vector2i(11, 10),
		"engage: 停在玩家贴边格等模块判定（%s）" % str(_cell))
	Tick(_s.brain, 3.0)
	Check(int(_world.state["battleCalls"]) == 0, "engage: 站着不动也不发起战斗")


## 视野事件：英雄进入半径发 enter，离开（带滞回）发 exit，不驱动 AI。
func TestHeroSight() -> void:
	var _world := FakeWorld.new()
	_world.state["hero"] = Vector2i(11, 10)
	var _s := CreateSpawn(_world, Vector2i(10, 10), Vector2i(10, 10))
	var _events: Array = []
	_s.adapter.SightRadius = func() -> float: return 8.0
	_s.adapter.SightChanged = func(_obj: Dictionary, entered: bool, _brain: Variant) -> void:
		_events.append(entered)
	_s.brain.TickHeroSight()
	Check(_events == [true], "sight: 进视野发 enter（%s）" % str(_events))
	_world.state["hero"] = Vector2i(30, 10)
	_s.brain.TickHeroSight()
	Check(_events == [true, false], "sight: 出视野发 exit（%s）" % str(_events))


## 非玩家目标：交给无头战斗插座，不再被“只能打玩家”的守卫挡住。
## 回家：从离出生格 2 格走回去，到了站住。
func TestHome() -> void:
	var _world := FakeWorld.new()
	var _s := CreateSpawn(_world, Vector2i(12, 10), Vector2i(10, 10))
	_s.service.reply = {"state": "return", "action": {"action": "home", "speed": 200}}
	Tick(_s.brain, 6.0)
	Check(_s.brain.Cell() == Vector2i(10, 10), "home: 走回出生格（%s）" % str(_s.brain.Cell()))
	var _movesBefore: int = (_world.state["moves"] as Array).size()
	Tick(_s.brain, 3.0)
	Check((_world.state["moves"] as Array).size() == _movesBefore, "home: 到家后不再乱走")


## 追逐起点：不在出生格起追时，回家先回起点；出圈回传回起点，起点被占则就近空格。
func TestChaseOrigin() -> void:
	var _world := FakeWorld.new()
	_world.state["hero"] = Vector2i(22, 10)
	var _s := CreateSpawn(_world, Vector2i(10, 10), Vector2i(10, 10))
	# 先走离出生格，再开始追：起点应该记在这里，而不是出生格。
	_s.service.reply = {"state": "go", "action": {
		"action": "goto", "x": 14, "y": 10, "speed": 200, "arrive": 0.5}}
	Tick(_s.brain, 5.0)
	var _origin: Vector2i = _s.brain.Cell()
	Check(_origin != Vector2i(10, 10), "chase_origin: 起点不在出生格（%s）" % str(_origin))
	_s.service.reply = {"state": "chase", "action": {"action": "chase", "speed": 200,
		"repath": 0.2, "stop": 1.6, "leash": 14}}
	Tick(_s.brain, 4.0)
	var _recorded: Vector2i = _s.brain.DebugState().get("chaseOrigin", Vector2i(-1, -1))
	Check(_recorded == _origin, "chase_origin: 记录本轮追逐起点（%s）" % str(_recorded))
	Check(is_equal_approx(float(_s.service.lastCtx.get("chaseDist", -1.0)),
		Vector2(Vector2i(22, 10) - _origin).length()),
		"chase_origin: ctx.chaseDist 按起点到目标给")
	Check(_s.brain.Cell() != _origin, "chase_origin: 追出去后离开起点（%s）"
		% str(_s.brain.Cell()))
	# 回家先回追逐起点，不是出生格。
	_s.service.reply = {"state": "return", "action": {"action": "home", "speed": 200}}
	Tick(_s.brain, 10.0)
	Check(_s.brain.Cell() == _origin, "chase_origin: 回家先回本次起点（%s）"
		% str(_s.brain.Cell()))
	# 再起一轮追逐，模拟出圈回收：回传到起点。
	_s.service.reply = {"state": "chase", "action": {"action": "chase", "speed": 200,
		"repath": 0.2, "stop": 1.6, "leash": 14}}
	Tick(_s.brain, 2.0)
	Check(_s.brain.Cell() != _origin, "chase_origin: 第二轮追出去（%s）"
		% str(_s.brain.Cell()))
	var _moved := bool(_s.brain.RecallBeforeDrop())
	Check(_moved and _s.brain.Cell() == _origin, "chase_origin: 出圈回传回起点（%s）"
		% str(_s.brain.Cell()))
	# 起点被占：回传落到起点旁边的空格。
	_s.service.reply = {"state": "chase", "action": {"action": "chase", "speed": 200,
		"repath": 0.2, "stop": 1.6, "leash": 14}}
	Tick(_s.brain, 2.0)
	Check(_s.brain.Cell() != _origin, "chase_origin: 第三轮离开起点（%s）"
		% str(_s.brain.Cell()))
	_world.Occupy(_origin)
	var _recalled := bool(_s.brain.RecallBeforeDrop())
	var _recalledCell: Vector2i = _s.brain.Cell()
	Check(_recalled and _recalledCell != _origin \
		and maxi(absi(_recalledCell.x - _origin.x), absi(_recalledCell.y - _origin.y)) == 1,
		"chase_origin: 起点被占则就近空格（%s）" % str(_recalledCell))


## 定点走位：走到 props 指定的格子，进了到达半径就站住。
func TestGoto() -> void:
	var _world := FakeWorld.new()
	_world.state["hero"] = Vector2i(35, 12)
	var _s := CreateSpawn(_world, Vector2i(10, 10), Vector2i(10, 10))
	_s.service.reply = {"state": "go", "action": {
		"action": "goto", "x": 15, "y": 10, "speed": 200, "arrive": 1}}
	Tick(_s.brain, 12.0)
	var _cell: Vector2i = _s.brain.Cell()
	var _dist := Vector2(_cell - Vector2i(15, 10)).length()
	Check(_dist <= 1.5, "goto: 走到目标点附近（%s，距 %.2f）" % [str(_cell), _dist])
	var _movesBefore: int = (_world.state["moves"] as Array).size()
	Tick(_s.brain, 2.0)
	Check((_world.state["moves"] as Array).size() == _movesBefore, "goto: 到点后站住")


## 逃跑：离主角更远，且一步都没踩到主角格。
func TestFlee() -> void:
	var _world := FakeWorld.new()
	_world.state["hero"] = Vector2i(16, 10)
	var _s := CreateSpawn(_world, Vector2i(12, 10), Vector2i(12, 10))
	var _startDist := Vector2(Vector2i(16, 10) - Vector2i(12, 10)).length()
	_s.service.reply = {"state": "run", "action": {"action": "flee", "speed": 200}}
	Tick(_s.brain, 10.0)
	var _cell: Vector2i = _s.brain.Cell()
	var _dist := Vector2(Vector2i(16, 10) - _cell).length()
	Check(_dist > _startDist + 2.0, "flee: 离主角更远（%.1f → %.1f）" % [_startDist, _dist])
	var _touchedHero := false
	for _raw in _world.state["moves"]:
		if _raw == Vector2i(16, 10):
			_touchedHero = true
			break
	Check(not _touchedHero, "flee: 没踩过主角格")


## 跟随：跟到主角身边保持距离，不往身上挤，不开战。
func TestFollow() -> void:
	var _world := FakeWorld.new()
	_world.state["hero"] = Vector2i(20, 10)
	var _s := CreateSpawn(_world, Vector2i(10, 10), Vector2i(10, 10))
	_s.service.reply = {"state": "escort", "action": {
		"action": "follow", "target": "actor", "stop": 2.0, "speed": 200}}
	Tick(_s.brain, 15.0)
	var _cell: Vector2i = _s.brain.Cell()
	var _dist := Vector2(Vector2i(20, 10) - _cell).length()
	Check(_dist >= 1.0 and _dist <= 2.5, "follow: 保持贴身距离（%s，距 %.2f）" % [str(_cell), _dist])
	Check(int(_world.state["battleCalls"]) == 0, "follow: 不触发战斗")


## 多点巡逻：两个点都走到，按点列循环。
func TestPatrolRoute() -> void:
	var _world := FakeWorld.new()
	_world.state["hero"] = Vector2i(35, 20)
	var _s := CreateSpawn(_world, Vector2i(10, 10), Vector2i(10, 10))
	_s.service.reply = {"state": "patrol", "action": {
		"action": "patrolRoute", "points": [[12, 10], [14, 12]],
		"wait": [0.1, 0.1], "speed": 200}}
	Tick(_s.brain, 15.0)
	var _nearA := false
	var _nearB := false
	for _raw in _world.state["moves"]:
		var _cell: Vector2i = _raw
		if Vector2(_cell - Vector2i(12, 10)).length() <= 1.0:
			_nearA = true
		if Vector2(_cell - Vector2i(14, 12)).length() <= 1.0:
			_nearB = true
	Check(_nearA and _nearB, "patrolRoute: 两个巡逻点都走到（%s / %s）"
		% [str(_nearA), str(_nearB)])


## 驻点：走到指定点位站住，不再乱走。
func TestGuardPoint() -> void:
	var _world := FakeWorld.new()
	_world.state["hero"] = Vector2i(20, 10)
	var _s := CreateSpawn(_world, Vector2i(10, 10), Vector2i(10, 10))
	_s.service.reply = {"state": "guard", "action": {
		"action": "guardPoint", "x": 14, "y": 10, "alert": 20, "speed": 200}}
	Tick(_s.brain, 10.0)
	var _cell: Vector2i = _s.brain.Cell()
	Check(Vector2(_cell - Vector2i(14, 10)).length() <= 1.0,
		"guardPoint: 走到驻点（%s）" % str(_cell))
	var _before: int = (_world.state["moves"] as Array).size()
	Tick(_s.brain, 2.0)
	Check((_world.state["moves"] as Array).size() == _before, "guardPoint: 到点后站住")


## 定时生活动作（坐下/睡觉/工作/吃/用物件）：站住计时，不乱走。
func TestTimedActions() -> void:
	var _world := FakeWorld.new()
	_world.state["hero"] = Vector2i(35, 20)
	var _s := CreateSpawn(_world, Vector2i(10, 10), Vector2i(10, 10))
	for _kind in ["sit", "sleep", "work", "eat", "useObject"]:
		_world.state["moves"].clear()
		_s.service.reply = {"state": _kind, "action": {"action": _kind, "duration": [0.2, 0.2]}}
		Tick(_s.brain, 1.0)
		Check((_world.state["moves"] as Array).is_empty(), "%s: 原地站住计时不挪格" % _kind)


## 精英工作：走到资源旁，计时结束消耗一次，不发玩家奖励。
func TestWorkConsumes() -> void:
	var _world := FakeWorld.new()
	_world.state["hero"] = Vector2i(35, 20)
	_world.state["WorkPoint"] = Vector2i(11, 10)
	var _s := CreateSpawn(_world, Vector2i(10, 10), Vector2i(10, 10))
	_s.obj["teamKind"] = "elite"
	_s.service.reply = {"state": "work", "action": {"action": "work", "duration": 0.2}}
	Tick(_s.brain, 2.0)
	Check(maxi(absi(_s.brain.Cell().x - 11), absi(_s.brain.Cell().y - 10)) <= 1,
		"工作先走到资源旁")
	Check(int(_world.state["consumeCalls"]) == 1, "工作计时结束消耗资源一次")


## 工作表现：头顶标记 + 单图摆动；离开工作恢复贴图，池化不残留。
func TestWorkVisual() -> void:
	var _world := FakeWorld.new()
	_world.state["hero"] = Vector2i(35, 20)
	var _token := Control.new()
	_token.size = Vector2(80, 80)
	var _sprite := TextureRect.new()
	_sprite.name = "Sprite"
	_sprite.position = Vector2(3, 4)
	_sprite.rotation = 0.1
	_token.add_child(_sprite)
	_world.token = _token
	var _s := CreateSpawn(_world, Vector2i(10, 10), Vector2i(10, 10))
	_s.obj["teamKind"] = "elite"
	_s.service.reply = {"state": "work", "action": {"action": "work", "duration": 10}}
	Tick(_s.brain, 0.4)
	var _mark := _token.get_node_or_null("MonsterWorkMark") as Label
	Check(_mark != null and _mark.text == "工", "工作状态显示头顶动作标记")
	Check(not is_equal_approx(_sprite.rotation, 0.1) or _sprite.position != Vector2(3, 4),
		"工作状态驱动单图可见摆动")
	_s.service.reply = {"state": "guard", "action": {"action": "wait"}}
	Tick(_s.brain, 0.2)
	Check(is_equal_approx(_sprite.rotation, 0.1) and _sprite.position == Vector2(3, 4),
		"离开工作恢复贴图变换")
	Check(_mark != null and is_instance_valid(_mark) and _mark.is_queued_for_deletion(),
		"离开工作清理动作标记")
	_token.free()
	_world.token = null


## 待机 / 战斗让位 / 定身：都不许挪格。
func TestWaitAndGates() -> void:
	var _world := FakeWorld.new()
	_world.state["hero"] = Vector2i(15, 10)
	var _s := CreateSpawn(_world, Vector2i(10, 10), Vector2i(10, 10))
	_s.service.reply = {"state": "guard", "action": {"action": "wait"}}
	Tick(_s.brain, 2.0)
	Check((_world.state["moves"] as Array).is_empty(), "wait: 原地不动")
	_s.service.reply = {"state": "chase", "action": {"action": "chase", "speed": 200}}
	_world.state["battleOn"] = true
	Tick(_s.brain, 2.0)
	Check((_world.state["moves"] as Array).is_empty(), "战斗进行中: 不动")
	_world.state["battleOn"] = false
	_world.state["stunned"] = true
	Tick(_s.brain, 2.0)
	Check((_world.state["moves"] as Array).is_empty(), "定身: 不动")
	_world.state["stunned"] = false
	Tick(_s.brain, 8.0)
	Check(not (_world.state["moves"] as Array).is_empty(), "闸门放开: 恢复追人")


## 英雄贴身一圈全封死：挑不到落脚点就当没路，不乱撞。
func TestBlocked() -> void:
	var _world := FakeWorld.new()
	_world.state["hero"] = Vector2i(20, 10)
	for _offset: Vector2i in [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
	]:
		_world.Seal(Vector2i(20, 10) + _offset)
	var _s := CreateSpawn(_world, Vector2i(10, 10), Vector2i(10, 10))
	_s.service.reply = {"state": "chase", "action": {
		"action": "chase", "speed": 200, "repath": 0.2, "stop": 1.6, "leash": 14}}
	Tick(_s.brain, 6.0)
	Check((_world.state["moves"] as Array).is_empty(), "无落脚点: 不走（不往人堆里挤）")


## token 插值：迈步途中位置在两格之间，不是一格一格瞬移。
func TestTokenSlide() -> void:
	var _world := FakeWorld.new()
	_world.state["hero"] = Vector2i(35, 12)
	_world.token = Control.new()
	_world.token.size = Vector2(80, 80)
	var _s := CreateSpawn(_world, Vector2i(10, 10), Vector2i(10, 10))
	_s.service.reply = {"state": "patrol", "action": {
		"action": "wander", "radius": 3, "pause": [0.1, 0.1], "speed": 200}}
	_s.brain.Tick(0.05)
	_s.brain.Tick(0.05)
	var _anchor: Vector2 = _s.adapter.PosOf.call(Vector2i(10, 10), _world.token.size)
	Check(_world.token.position.distance_to(_anchor) > 0.5, "token: 迈步途中离开了格心（插值在走）")
	_world.token.free()
	_world.token = null


func CreateSpawn(world: FakeWorld, cell: Vector2i, home: Vector2i) -> Spawn:
	world.Occupy(cell)
	var _obj := {
		"id": "monster1", "type": "monster", "x": cell.x, "y": cell.y,
		"enemyId": "白泽", "name": "测试怪",
	}
	var _out := Spawn.new()
	_out.world = world
	_out.obj = _obj
	_out.adapter = world.Build(_obj)
	_out.brain = BRAIN.new()
	_out.service = FakeService.new()
	_out.brain.Setup(_out.adapter, _obj, "monsterGuard", "probe:brain:1", home, _out.service)
	return _out


func Tick(brain, seconds: float) -> void:
	var _elapsed := 0.0
	while _elapsed < seconds:
		brain.Tick(0.1)
		_elapsed += 0.1


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS  " + label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("  FAIL  " + label)


func Finish() -> void:
	print("")
	if not firstFail.is_empty():
		print("first_fail: " + firstFail)
	var _total := passCount + fail
	if fail == 0:
		print("RESULT: ALL PASS (%d/%d)" % [passCount, _total])
		quit(0)
	else:
		print("RESULT: FAIL (%d failed / %d checks)" % [fail, _total])
		quit(1)
