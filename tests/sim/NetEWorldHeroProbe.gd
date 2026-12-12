extends Node

## E2-S4 探针：WorldSim 接管 主角/队伍逻辑格 + 寻路命令 后的语义、确定性与夺权守卫。
## 覆盖：200 组随机起终点路径与旧 WorldLogic 相等、点怪接近格/顶怪判定、A 范围 cells/edges、
## hero_step 幂等、control_switch / member_ai / member_step、分帧窗口 A* 与取消、
## 视图无直写守卫、sim 三件源码禁词。
## 不跑世界场景、不 boot Kernel；写好不跑，由主会话统一执行。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/sim/NetEWorldHeroProbe.tscn

const SIM_SCRIPT = preload("res://Assets/Scripts/Adventure/sim/WorldSim.gd")
const MODEL = preload("res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd")
const PROTOCOL = preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")
const WORLD_LOGIC = preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const ADVENTURE_MODEL_DEFINE = preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

const RUN_SEED := 20261119
const MAP_W := 48
const MAP_H := 48
const SPAWN := Vector2i(10, 12)
const MOVE_RANGE := 10
const TILE := Vector2(176.0, 88.0)
const VIEW_PATH := "res://Assets/Scripts/Adventure/WorldView.gd"
const SIM_FILES := [
	"res://Assets/Scripts/Adventure/sim/WorldSim.gd",
	"res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd",
	"res://Assets/Scripts/Adventure/sim/WorldSimCodec.gd",
]
const FORBIDDEN_TOKENS := [
	"Kernel.", "DataMgr.", "QuestMgr.", "AIMgr.", "ClockMgr.", "UIMgr.", "PoolMgr.",
	"Input.", "OS.", "get_tree()", "Node", "add_child",
	"randi(", "randf(", "randomize(",
]

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestStaticGuard()
	TestViewOwnershipGuard()
	TestPathParity200()
	TestMonsterApproachAndBump()
	TestMoveRangeParity()
	TestHeroStepIdempotent()
	TestControlSwitchAndMemberAi()
	TestWindowPathJob()
	TestTeleportAndSettle()
	TestCheckpointHero()
	print("[NETE_WORLD_HERO] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


## ---- 用例 1：sim 源码禁词 ----

func TestStaticGuard() -> void:
	for _path in SIM_FILES:
		var _file := FileAccess.open(_path, FileAccess.READ)
		var _src := ""
		if _file != null:
			_src = _file.get_as_text()
			_file.close()
		Check(not _src.is_empty(), "能读取 " + str(_path))
		var _offenders: Array = []
		for _token in FORBIDDEN_TOKENS:
			if _src.contains(str(_token)):
				_offenders.append(_token)
		Check(_offenders.is_empty(), "%s 无禁词（命中：%s）" % [str(_path).get_file(), str(_offenders)])


## ---- 用例 2：视图夺权守卫（_hero_cell/_member_cells 只读缓存，寻路命令委托 sim） ----

func TestViewOwnershipGuard() -> void:
	var _file := FileAccess.open(VIEW_PATH, FileAccess.READ)
	var _src := ""
	if _file != null:
		_src = _file.get_as_text()
		_file.close()
	Check(not _src.is_empty(), "能读取 WorldView.gd")
	# 寻路任务本体与私写点必须消失：规则只在 sim。
	for _gone in ["var _path_state", "var _path_pending", "var _path_turn_move",
			"var _path_grid_rev", "func _monster_cell_approach"]:
		Check(not _src.contains(str(_gone)), "视图已无 %s" % str(_gone))
	Check(not _src.contains("WorldLogic.WindowSearchBegin("), "视图不再自跑窗口 A*")
	Check(not _src.contains("WorldLogic.WindowSearchStep("), "视图不再自推窗口 A*")
	# 委托点必须存在。
	for _delegated in ["sim.Tick(", "sim.TickInteraction(", "sim.DigLedger(",
			"sim.GameHours("]:
		Check(_src.contains(str(_delegated)), "视图经 %s 委托" % str(_delegated))
	# 缓存唯一写入口：_hero_cell 的赋值只允许出现在装载段（出生格/B4 恢复/sim 回读）
	# 与 _apply_hero_cell 缓存入口本身。
	var _directWrites := 0
	for _line in _src.split("\n"):
		var _text := str(_line).strip_edges()
		if _text.begins_with("_hero_cell = ") or _text.begins_with("_hero_cell="):
			_directWrites += 1
	Check(_directWrites <= 5, "视图 _hero_cell 直写点收敛（%d 处：装载 4 + 缓存入口 1）" % _directWrites)
	var _memberWrites := 0
	var _memberLines: Array = _src.split("\n")
	for _line in _memberLines:
		var _text := str(_line).strip_edges()
		if _text.begins_with("_member_cells[") and _text.contains("] = "):
			_memberWrites += 1
	Check(_memberWrites <= 3, "视图 _member_cells 直写点收敛（%d 处：上报回填 2 + 事件缓存 1）" % _memberWrites)

## ---- 用例 3：200 组随机起终点路径与旧 WorldLogic 相等 ----

func TestPathParity200() -> void:
	var _sim: Variant = MakeSim()
	var _grid := BuildGrid(_sim)
	var _mismatches := 0
	var _walked := 0
	var _rng := RandomNumberGenerator.new()
	_rng.seed = RUN_SEED
	var _checked := 0
	var _tries := 0
	while _checked < 200 and _tries < 5000:
		_tries += 1
		var _from := Vector2i(_rng.randi_range(1, MAP_W - 2), _rng.randi_range(1, MAP_H - 2))
		var _to := Vector2i(_rng.randi_range(1, MAP_W - 2), _rng.randi_range(1, MAP_H - 2))
		if _grid.is_point_solid(_from) or _grid.is_point_solid(_to) or _from == _to:
			continue
		var _legacy := WORLD_LOGIC.FindPath(_from, _to, _grid, _sim.GatePairs(), _sim.WorldMap(),
			MAP_W, MAP_H, TILE)
		var _viaSim: Array = _sim.QueryPath(_from, _to)
		_checked += 1
		if Canon(_legacy) != Canon(_viaSim):
			_mismatches += 1
		if _legacy.size() >= 2:
			_walked += 1
	Check(_checked == 200, "凑满 200 组随机起终点（实际 %d）" % _checked)
	Check(_mismatches == 0, "200 组路径与旧 WorldLogic 逐项相等（不一致 %d）" % _mismatches)
	Check(_walked > 100, "其中多数可达（%d 组有路）" % _walked)


## ---- 用例 4：点怪接近格与顶怪判定 ----

func TestMonsterApproachAndBump() -> void:
	var _sim: Variant = MakeSim()
	var _grid := BuildGrid(_sim)
	var _hero := SPAWN
	_sim.SetHeroCell(_hero)
	# 刷一只怪在英雄右上方 2 格：非怪格原样返回。
	var _freeCell := _hero + Vector2i(4, 0)
	Check(not _grid.is_point_solid(_freeCell), "接近格用例的空地可走")
	Check(_sim.MonsterApproachCell(_freeCell) == _freeCell, "非怪格原样返回")
	Check(bool(_sim.SpawnObject(&"monster", _freeCell, {"enemyId": "白泽", "name": "狼"})),
		"刷一只怪")
	Check(_grid.is_point_solid(_freeCell), "怪格在网格上已封")
	var _approach: Vector2i = _sim.MonsterApproachCell(_freeCell)
	Check(_approach.x >= 0, "点怪格能给出接近格 %s" % str(_approach))
	Check(maxi(absi(_approach.x - _freeCell.x), absi(_approach.y - _freeCell.y)) == 1,
		"接近格是正交 4 邻之一")
	Check(_approach == _freeCell + Vector2i(-1, 0), "接近格取离英雄最近的正交邻（左侧）")
	# 四邻全封死的怪格 → (-1,-1)；同一格若不是怪，仍原样返回。
	var _boxed := Vector2i(20, 20)
	for _dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		_grid.set_point_solid(_boxed + (_dir as Vector2i), true)
	Check(_sim.MonsterApproachCell(_boxed) == _boxed, "非怪格不检四邻（原样返回）")
	_sim.SpawnObject(&"monster", _boxed, {"enemyId": "白泽", "name": "狼"})
	_sim.SetHeroCell(_boxed + Vector2i(3, 0))
	Check(_sim.MonsterApproachCell(_boxed) == Vector2i(-1, -1), "四邻全封死的怪格 → (-1,-1)")
	# 顶怪：刷一只贴在英雄右侧的怪（bump 只看八方邻格），朝右顶得到、朝左顶不到。
	_sim.SetHeroCell(_hero)
	var _bumpCell := _hero + Vector2i(1, 0)
	Check(not _grid.is_point_solid(_bumpCell), "顶怪用例的贴身格可走")
	Check(bool(_sim.SpawnObject(&"monster", _bumpCell, {"enemyId": "白泽", "name": "狼"})),
		"贴身刷一只怪")
	var _storeMonster: Dictionary = _sim.Store().At(_bumpCell)
	var _bumped: Dictionary = _sim.BumpMonster(Vector2(1.0, 0.5))
	Check(not _bumped.is_empty(), "朝怪方向顶得到（%s）" % str(_bumped.get("id", "")))
	Check(str(_bumped.get("id", "")) == str(_storeMonster.get("id", "")),
		"顶到的就是那一格的怪")
	var _farObj: Dictionary = _sim.BumpMonster(Vector2(-1.0, -0.5))
	Check(_farObj.is_empty(), "背对怪时顶不到（点积不过阈值）")


## ---- 用例 5：A 范围 cells/edges 与旧 WorldLogic 相等 ----

func TestMoveRangeParity() -> void:
	var _sim: Variant = MakeSim()
	var _grid := BuildGrid(_sim)
	var _starts: Array = []
	for _i in range(6):
		var _rng := RandomNumberGenerator.new()
		_rng.seed = RUN_SEED + _i * 17
		for _attempt in 400:
			var _cell := Vector2i(_rng.randi_range(2, MAP_W - 3), _rng.randi_range(2, MAP_H - 3))
			if not _grid.is_point_solid(_cell):
				_starts.append(_cell)
				break
	Check(_starts.size() == 6, "挑到 6 个可走起点")
	for _raw in _starts:
		var _start: Vector2i = _raw
		var _legacyCells := WORLD_LOGIC.ComputeMoveRange(_start, _grid, _sim.GatePairs(),
			MAP_W, MAP_H, MOVE_RANGE)
		var _legacyEdges := WORLD_LOGIC.BlockedEdgeCells(_legacyCells, _start, _grid,
			MAP_W, MAP_H, MOVE_RANGE)
		var _result: Dictionary = _sim.QueryMoveRange(_start)
		var _cells: Dictionary = _result.get("cells", {})
		var _edges: Dictionary = _result.get("edges", {})
		Check(SameCells(_cells, _legacyCells), "A 范围 cells 与旧实现相等（%s，%d 格）" % [
			str(_start), _cells.size()])
		Check(SameCells(_edges, _legacyEdges), "A 范围 edges 与旧实现相等（%s，%d 格）" % [
			str(_start), _edges.size()])
	var _cmd: Dictionary = _sim.ApplyCommand({
		"kind": MODEL.WCMD_QUERY_MOVE_RANGE, "start": [SPAWN.x, SPAWN.y],
	})
	Check(bool(_cmd.get("ok", false)) and ((_cmd.get("data", {}) as Dictionary).has("cells")),
		"query_move_range 命令通道返回 cells/edges")
	Check(IsError(_sim.ApplyCommand({"kind": MODEL.WCMD_QUERY_MOVE_RANGE,
		"start": [-5, 0]}), MODEL.ERR_OUT_OF_RANGE), "query_move_range 越界 → out_of_range")


## ---- 用例 6：hero_step 幂等 + hero_settle/hero_teleport 事件 ----

func TestHeroStepIdempotent() -> void:
	var _sim: Variant = MakeSim()
	BuildGrid(_sim)
	_sim.SetHeroCell(SPAWN)
	var _events: Array = CollectEvents(_sim)
	var _target := SPAWN + Vector2i(0, 1)
	var _first: Dictionary = _sim.ApplyCommand({
		"kind": MODEL.WCMD_HERO_STEP, "cell": [_target.x, _target.y],
	})
	Check(bool(_first.get("ok", false)), "hero_step 成功")
	Check(_sim.HeroCellValue() == _target, "hero_step 落格")
	Check(HasEventKind(_events, MODEL.WEVT_HERO_MOVED), "hero_step 发 hero_moved")
	var _rev := int(_first.get("rev", -1))
	var _digestBefore := Digest(_sim.GetState())
	_events.clear()
	var _again: Dictionary = _sim.ApplyCommand({
		"kind": MODEL.WCMD_HERO_STEP, "cell": [_target.x, _target.y],
	})
	Check(bool(_again.get("ok", false)) and int(_again.get("rev", -1)) == _rev,
		"重复 hero_step 幂等（rev 不变）")
	Check(Digest(_sim.GetState()) == _digestBefore, "重复 hero_step 状态不变")
	Check(_events.is_empty(), "重复 hero_step 不发事件")
	Check(IsError(_sim.ApplyCommand({"kind": MODEL.WCMD_HERO_STEP,
		"cell": [-1, 0]}), MODEL.ERR_OUT_OF_RANGE), "hero_step 越界 → out_of_range")
	# settle：落格 + path_finished；同一格重复 settle 不重复发 finished。
	var _settle: Dictionary = _sim.ApplyCommand({
		"kind": MODEL.WCMD_HERO_SETTLE, "cell": [_target.x, _target.y],
	})
	Check(bool(_settle.get("ok", false)), "hero_settle 成功")
	Check(HasEventKind(_events, MODEL.WEVT_HERO_PATH_FINISHED), "hero_settle 发 hero_path_finished")
	_events.clear()
	_sim.ApplyCommand({"kind": MODEL.WCMD_HERO_SETTLE, "cell": [_target.x, _target.y]})
	Check(HasEventKind(_events, MODEL.WEVT_HERO_PATH_FINISHED),
		"重复 settle 仍回 path_finished（视图收尾依赖它）")
	# 传送：落格 + 清意图；发 hero_moved。
	_sim.ApplyCommand({"kind": MODEL.WCMD_HERO_STEP, "cell": [_target.x, _target.y + 1]})
	var _teleportTo := _target + Vector2i(2, 2)
	_events.clear()
	var _tp: Dictionary = _sim.ApplyCommand({
		"kind": MODEL.WCMD_HERO_TELEPORT, "cell": [_teleportTo.x, _teleportTo.y],
	})
	Check(bool(_tp.get("ok", false)) and _sim.HeroCellValue() == _teleportTo, "hero_teleport 落格")
	Check(HasEventKind(_events, MODEL.WEVT_HERO_MOVED), "hero_teleport 发 hero_moved")
	Check(_sim.PendingEncounter().is_empty(), "hero_teleport 清交战意图")


## ---- 用例 7：control_switch / member_ai / member_step ----

func TestControlSwitchAndMemberAi() -> void:
	var _sim: Variant = MakeSim()
	var _grid := BuildGrid(_sim)
	_sim.SetHeroCell(SPAWN)
	var _roster: Array = ["1", "2", "3"]
	var _cells: Dictionary = _sim.AssignMemberCells(_roster)
	Check(_cells.size() == 3, "名单三人各有一格（含主控）")
	Check(_cells.has("2") and _cells.has("3"), "队员 2/3 各有一格")
	Check(_cells.get("2", Vector2i.ZERO) != _cells.get("3", Vector2i.ZERO), "队员格互不相同")
	Check(_cells.get("2", SPAWN) != SPAWN and _cells.get("3", SPAWN) != SPAWN, "队员格不占英雄格")
	for _raw in _cells.values():
		var _cell: Vector2i = _raw
		Check(not _grid.is_point_solid(_cell), "队员格 %s 可走" % str(_cell))
	var _member2: Vector2i = _cells.get("2", SPAWN)
	Check(bool(_sim.ApplyCommand({"kind": MODEL.WCMD_MEMBER_AI,
		"heroId": "2", "mode": "follow"}).get("ok", false)), "member_ai 命令成功")
	Check(str(_sim.MemberAIMap().get("2", "")) == "follow", "member_ai 落账 follow")
	_sim.ApplyCommand({"kind": MODEL.WCMD_MEMBER_AI, "heroId": "2", "mode": "hold"})
	Check(str(_sim.MemberAIMap().get("2", "")) == "hold", "member_ai 落账 hold")
	# member_step：落格并回事件。
	var _events: Array = CollectEvents(_sim)
	var _stepCell := _member2
	for _dir in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
		var _cand: Vector2i = _member2 + (_dir as Vector2i)
		if WORLD_LOGIC.InBounds(_cand, MAP_W, MAP_H) and not _grid.is_point_solid(_cand):
			_stepCell = _cand
			break
	Check(bool(_sim.ApplyCommand({"kind": MODEL.WCMD_MEMBER_STEP,
		"heroId": "2", "cell": [_stepCell.x, _stepCell.y]}).get("ok", false)), "member_step 成功")
	Check(_sim.MemberCellsMap().get("2", Vector2i.ZERO) == _stepCell, "member_step 落格")
	Check(HasEventKind(_events, MODEL.WEVT_MEMBER_MOVED), "member_step 发 member_moved")
	Check(IsError(_sim.ApplyCommand({"kind": MODEL.WCMD_MEMBER_STEP,
		"heroId": "2", "cell": [-1, 0]}), MODEL.ERR_OUT_OF_RANGE), "member_step 越界 → out_of_range")
	# 切队：换 2 号，英雄格落到 2 号格；旧主控保留原格。
	var _switch: Dictionary = _sim.ApplyCommand({
		"kind": MODEL.WCMD_CONTROL_SWITCH, "heroId": "2", "roster": _roster,
	})
	Check(bool(_switch.get("ok", false)), "control_switch 成功")
	Check(_sim.ControlledIdValue() == "2", "controlled_id 换成 2")
	Check(_sim.HeroCellValue() == _stepCell, "英雄格落到 2 号自己的格")
	var _afterCells: Dictionary = _sim.MemberCellsMap()
	Check(_afterCells.get("1", Vector2i.ZERO) == SPAWN, "旧主控 1 号保留原格")
	Check(_afterCells.get("2", Vector2i.ZERO) == _stepCell, "新主控 2 号格与英雄格一致")
	# 名单外的人不能切。
	_sim.ApplyCommand({"kind": MODEL.WCMD_CONTROL_SWITCH, "heroId": "9", "roster": _roster})
	Check(_sim.ControlledIdValue() != "9", "名单外 id 不落账为受控")


## ---- 用例 8：分帧窗口 A*（点击同步/分帧/取消/天灾改网格） ----

func TestWindowPathJob() -> void:
	var _sim: Variant = MakeSim()
	var _grid := BuildGrid(_sim)
	_sim.SetHeroCell(SPAWN)
	# 找一个可达远处目标。
	var _target := Vector2i(-1, -1)
	for _ring in range(8, 20):
		for _dy in range(-_ring, _ring + 1):
			for _dx in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _cand := SPAWN + Vector2i(_dx, _dy)
				if not WORLD_LOGIC.InBounds(_cand, MAP_W, MAP_H):
					continue
				if _grid.is_point_solid(_cand):
					continue
				if _sim.QueryPath(SPAWN, _cand).size() >= 2:
					_target = _cand
					break
			if _target.x >= 0:
				break
		if _target.x >= 0:
			break
	Check(_target.x >= 0, "找到窗口 A* 可达目标 %s" % str(_target))
	if _target.x < 0:
		return
	var _events: Array = CollectEvents(_sim)
	var _window := Rect2i(0, 0, MAP_W, MAP_H)
	var _move: Dictionary = _sim.ApplyCommand({
		"kind": PROTOCOL.CMD_MOVE, "cell": [_target.x, _target.y], "mode": "click",
		"window": _window, "syncBudgetUs": 1,
	})
	Check(bool(_move.get("ok", false)), "move(click) 接受命令")
	var _data: Dictionary = _move.get("data", {})
	var _pending := bool(_data.get("pending", false))
	var _guard := 0
	while _sim.PathPending() and _guard < 4000:
		_sim.TickPathJob(100000)
		_guard += 1
	Check(HasEventKind(_events, MODEL.WEVT_HERO_PATH_STARTED) or not _pending,
		"窗口 A* 算完发 hero_path_started")
	var _startedPath: Array = []
	for _raw in _events:
		if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) == MODEL.WEVT_HERO_PATH_STARTED:
			_startedPath = (_raw as Dictionary).get("path", [])
	Check(_startedPath.size() >= 2, "hero_path_started 带路径（%d 步）" % _startedPath.size())
	Check(_startedPath.size() > 0 and (_startedPath[0] as Array) == [SPAWN.x, SPAWN.y], "路径首格 = 英雄格")
	Check(_startedPath.size() > 0 and (_startedPath[_startedPath.size() - 1] as Array) == [_target.x, _target.y],
		"路径末格 = 点击格")
	# 与全图 A* 同长（同一套迈步规则、同一代价）。
	var _full: Array = _sim.QueryPath(SPAWN, _target)
	var _legacyWindow := WORLD_LOGIC.WindowSearchBegin(SPAWN, _target, _grid, _sim.GatePairs(),
		_sim.WorldMap(), MAP_W, MAP_H, _window, TILE)
	while not bool(_legacyWindow.get("done", false)):
		WORLD_LOGIC.WindowSearchStep(_legacyWindow, 200000)
	var _legacyPath := WORLD_LOGIC.WindowSearchPath(_legacyWindow)
	Check(Canon(_startedPath) == Canon(CellsWire(_legacyPath)),
		"分帧窗口 A* 与旧实现路径逐项相等（%d 步 vs 全图 %d 步）" % [_startedPath.size(), _full.size()])
	# 取消：起一个任务立刻作废，后续 tick 不再发路径。
	_sim.CancelPathJob()
	Check(not _sim.PathPending(), "cancel_path_job 清任务")
	_sim.ApplyCommand({"kind": PROTOCOL.CMD_MOVE, "cell": [_target.x, _target.y],
		"mode": "click", "window": _window, "syncBudgetUs": 1})
	_sim.CancelPathJob()
	var _pendingAfter: bool = _sim.PathPending()
	Check(not _pendingAfter, "取消后不再挂起")


## ---- 用例 9：传送/收心/点怪交接意图 ----

func TestTeleportAndSettle() -> void:
	var _sim: Variant = MakeSim()
	var _grid := BuildGrid(_sim)
	_sim.SetHeroCell(SPAWN)
	# 刷一只怪，点它：不再记交战意图，路径终点直接是怪格（踩进去同格才由玩家模块开战）。
	var _monsterCell := SPAWN + Vector2i(3, 0)
	_sim.SpawnObject(&"monster", _monsterCell, {"enemyId": "白泽", "name": "狼"})
	var _move: Dictionary = _sim.ApplyCommand({
		"kind": PROTOCOL.CMD_MOVE, "cell": [_monsterCell.x, _monsterCell.y], "mode": "walk",
	})
	Check(bool(_move.get("ok", false)), "点怪格 move 成功（走进怪格）")
	Check(_sim.PendingEncounter().is_empty(), "点怪不再记交战意图")
	var _moveData: Dictionary = _move.get("data", {})
	var _path: Array = _moveData.get("path", [])
	Check(_path.size() >= 2, "点怪给出走进怪格的路径")
	Check((_path[_path.size() - 1] as Array) == [_monsterCell.x, _monsterCell.y],
		"路径终点就是怪格本身")
	# 落进怪格：settle 正常收尾，不带交战意图。
	var _land: Array = _path[_path.size() - 1] as Array
	var _settle: Dictionary = _sim.ApplyCommand({
		"kind": MODEL.WCMD_HERO_SETTLE, "cell": [int(_land[0]), int(_land[1])],
	})
	var _encounter := str((_settle.get("data", {}) as Dictionary).get("encounter", ""))
	Check(_encounter.is_empty(), "settle 不再结算交战意图")
	Check(_sim.PendingEncounter().is_empty(), "意图始终为空")
	# 传送到别处：落格。
	var _far := SPAWN + Vector2i(-6, 0)
	_sim.ApplyCommand({"kind": MODEL.WCMD_HERO_TELEPORT, "cell": [_far.x, _far.y]})
	Check(_sim.PendingEncounter().is_empty(), "传送后意图仍为空")
	Check(_sim.HeroCellValue() == _far, "传送落格")
	# 从远处再点同一只怪：路径终点仍是怪格。
	var _again: Dictionary = _sim.ApplyCommand({
		"kind": PROTOCOL.CMD_MOVE, "cell": [_monsterCell.x, _monsterCell.y],
	})
	var _againPath: Array = (_again.get("data", {}) as Dictionary).get("path", [])
	Check(_againPath.size() >= 2
		and (_againPath[_againPath.size() - 1] as Array) == [_monsterCell.x, _monsterCell.y],
		"再点怪路径终点仍是怪格")


## ---- 用例 10：B4 恢复英雄格（load_checkpoint 先 sim，视图再读） ----

func TestCheckpointHero() -> void:
	var _sim: Variant = MakeSim()
	BuildGrid(_sim)
	_sim.SetHeroCell(SPAWN + Vector2i(2, 1))
	_sim.AssignMemberCells(["1", "2"])
	_sim.ApplyCommand({"kind": MODEL.WCMD_CONTROL_SWITCH, "heroId": "1", "roster": ["1", "2"]})
	var _state: Dictionary = _sim.GetState()
	var _restored: Variant = MakeSim()
	Check(bool(_restored.LoadCheckpoint(_state)), "load_checkpoint 成功")
	Check(_restored.HeroCellValue() == _sim.HeroCellValue(), "恢复后英雄格原样")
	Check(_restored.ControlledIdValue() == _sim.ControlledIdValue(), "恢复后控制权原样")
	Check(Canon(_restored.MemberCellsMap()) == Canon(_sim.MemberCellsMap()),
		"恢复后队伍格原样")
	var _heroState: Dictionary = _restored.GetState().get(PROTOCOL.STATE_HERO, {})
	Check((_heroState.get("path", [1]) as Array).is_empty(), "恢复后路径清空")
	var _bad := _state.duplicate(true)
	_bad.erase(PROTOCOL.STATE_HERO)
	var _keep: Variant = SIM_SCRIPT.new()
	Check(not bool(_keep.LoadCheckpoint(_bad)), "缺 hero 键的档被拒")


## ---- 装配 ----

func MakeSim() -> Variant:
	var _map := TinyMap()
	var _sim: Variant = SIM_SCRIPT.new()
	_sim.Setup({
		"seed": RUN_SEED,
		"runId": "runProbe",
		"authority": PROTOCOL.AUTH_LOCAL,
		"heroCell": [SPAWN.x, SPAWN.y],
		"dayMinutes": 4,
		"nightMinutes": 2,
		"map": _map,
	}, {"tile": TILE})
	_sim.AttachWorld(_map, MAP_W, MAP_H)
	_sim.BindObjectEvents()
	return _sim


func BuildGrid(sim: Variant) -> AStarGrid2D:
	sim.GridBuildBegin(sim.WorldMap(), MAP_W, MAP_H, 4)
	var _info: Dictionary = sim.GridBuildStep(10000000)
	var _guard := 0
	while not bool(_info.get("done", false)) and _guard < 4000:
		_info = sim.GridBuildStep(10000000)
		_guard += 1
	Check(bool(_info.get("done", false)), "网格建完（%d 拍）" % _guard)
	return sim.Grid()


## 48×48 平地：对角一条水带、右侧一带山体封格，用来让路径有绕行。
func TinyMap() -> Dictionary:
	var _tiles: Array = []
	for _y in range(MAP_H):
		var _row: Array = []
		for _x in range(MAP_W):
			_row.append(ADVENTURE_MODEL_DEFINE.WATER if _x == _y else ADVENTURE_MODEL_DEFINE.GRASS)
		_tiles.append(_row)
	var _objects: Array = []
	for _y in range(6, 14):
		_objects.append({"type": "mountain", "x": 30, "y": _y, "name": "山脉"})
	return {
		"width": MAP_W, "height": MAP_H, "tiles": _tiles,
		"starts": [{"owner": "blue", "hero": {"x": SPAWN.x, "y": SPAWN.y}}],
		"objects": _objects,
	}


## ---- 工具 ----

func CollectEvents(sim: Variant) -> Array:
	var _out: Array = []
	sim.EventsOut.connect(func(events: Array) -> void: _out.append_array(events))
	return _out


func HasEventKind(events: Array, kind: String) -> bool:
	for _raw in events:
		if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) == kind:
			return true
	return false


func SameCells(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for _key in a.keys():
		var _cell: Vector2i = _key
		if not b.has(_cell):
			return false
	return true


func CellsWire(cells: Array) -> Array:
	var _out: Array = []
	for _raw in cells:
		if _raw is Vector2i:
			var _cell: Vector2i = _raw
			_out.append([_cell.x, _cell.y])
	return _out


func IsError(result: Dictionary, expected: String) -> bool:
	return not bool(result.get("ok", true)) and str(result.get("error", "")) == expected


func Digest(value: Variant) -> String:
	var _ctx := HashingContext.new()
	_ctx.start(HashingContext.HASH_SHA256)
	_ctx.update(var_to_str(value).to_utf8_buffer())
	return _ctx.finish().hex_encode().substr(0, 16)


func Canon(value: Variant) -> String:
	return var_to_str(value)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
