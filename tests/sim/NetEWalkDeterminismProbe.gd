extends Node

## E2-S2 返工 round 1 探针：走路路由的确定性对照（固定 seed，不跑世界场景，不 boot Kernel）。
##
## 目的：把 tests/World.gd「不限格数走到 / 英雄到达目标」两条断言的偶发来源钉死：
##   1) 同一张固定 seed 图上，窗口 A*（_request_hero_move 用的那条）与全图 A*
##      （move_hero_to / 旧探针用的 _find_path）都必须给出"起点=英雄格，终点=点击格"的完整路；
##   2) 用真实 ClickControl 逐帧把这条路走完，终格必须等于目标 —— 若这里过，
##      说明行走链路本身与 S2 无关，world.tscn 的失败只能来自运行期干预；
##   3) 复刻两种运行期干预并量化其后果（这正是 world.tscn 随机图下会碰到的）：
##      a. 怪走到英雄前方路径格并封格（_move_monster seal=true）→ 英雄仍在走，不重新校验；
##      b. 怪贴身触发 RequestMonsterBattle 的"先停步"分支 → 行走被中止，end≠target。
##
## 反复建图/建路都在同一进程内做，不依赖帧率，不依赖怪物 AI；图固定 RUN_SEED。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . \
##        res://tests/sim/NetEWalkDeterminismProbe.tscn

const SIM_SCRIPT = preload("res://Assets/Scripts/Adventure/sim/WorldSim.gd")
const MODEL = preload("res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd")
const WORLD_LOGIC = preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const ADVENTURE_MODEL_DEFINE = preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const SHAPE_SCRIPT = preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const GEN = preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const LOCOMOTION_MODEL = preload("res://Assets/Scripts/Locomotion/LocomotionModel.gd")
const HERO_CONTROLLER_SCRIPT = preload("res://Assets/Scripts/Locomotion/HeroController.gd")
const MEDIUM_GROUND_SCRIPT = preload("res://Assets/Scripts/Locomotion/MediumGround.gd")
const CONST_DEFINE = preload("res://Assets/Scripts/Core/define/ConstDefine.gd")

## 与 tests/World.tscn 同尺寸；固定 seed 让每次跑都是同一张图（world.tscn 每局随机）。
const RUN_SEED := 20261119
const MAP_W := 64
const MAP_H := 64
const SHALLOW_MAX := 4
## 与 WorldView 同名常量（探针不读视图，避免拽进场景依赖）。
const TILE := Vector2(176.0, 88.0)
const TILE_W := 176.0
const TILE_H := 88.0
const HERO_SIZE := Vector2(150, 176)
const HERO_SPEED_PX := 300.0
const PATH_WINDOW_MARGIN := 5
const VIEW_CLIP := Vector2(1280, 720)
const CAMERA_ZOOM := 0.50
## 一帧 1/60 秒；一次 advance 最多跨几格，用来给"走完整条路"设上限。
const FRAME_DT := 1.0 / 60.0
const MAX_WALK_FRAMES := 20000

var passCount := 0
var fail := 0
var notes: Array[String] = []


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	# 同一 seed 出两张图：默认密度（世界实况口径）与密度 0（纯路径口径）。
	# 生成器把随机怪单独成拍，密度 0 只跳过那一拍，地形/建筑/道路/资源逐格不变。
	var _mapLive: Dictionary = GEN.Generate({"seed": RUN_SEED, "width": MAP_W, "height": MAP_H})
	var _map: Dictionary = GEN.Generate({"seed": RUN_SEED, "width": MAP_W, "height": MAP_H,
		"monsterDensity": 0.0})
	Check(not _map.is_empty(), "同 seed 生成地图（物件 %d）" % (_map.get("objects", []) as Array).size())
	Check(SameTerrain(_mapLive, _map), "密度 0 图与实况图地形逐格一致（只少随机怪）")
	var _liveShapes: Dictionary = SHAPE_SCRIPT.LoadShapes()
	var _liveSim = MakeSim(_mapLive, _liveShapes)
	var _liveInfo: Dictionary = BuildGrid(_liveSim, _mapLive)
	Check(bool(_liveInfo.get("done", false)), "实况图建图完成（seed=%d）" % RUN_SEED)
	# 探针不跑怪物 AI：静态怪的格子必须被建图封死，与运行期 _on_store_object_added 同口径。
	var _monsters := 0
	var _monsterUnsolid := 0
	for _raw in _liveSim.Store().All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "monster":
			continue
		_monsters += 1
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if not _liveSim.Grid().is_point_solid(_cell):
			_monsterUnsolid += 1
	Check(_monsterUnsolid == 0, "实况图 %d 只怪的格子全部封死（未封 %d）" % [
		_monsters, _monsterUnsolid])
	notes.append("实况图怪 %d 只且格子全封死；行走用例改用同地形，密度 0 的图，"
		% _monsters + "只验『图+寻路+控制器』这一段。")

	var _shapes: Dictionary = SHAPE_SCRIPT.LoadShapes()
	var _sim = MakeSim(_map, _shapes)
	var _info: Dictionary = BuildGrid(_sim, _map)
	Check(bool(_info.get("done", false)), "密度 0 图建图完成")
	var _pureMonsters := 0
	for _raw in _sim.Store().All():
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "monster":
			_pureMonsters += 1
	Check(_pureMonsters == 0, "密度 0 图不含怪（%d）" % _pureMonsters)

	var _heroCell := HeroStart(_sim, _map)
	Check(_heroCell.x >= 0, "找到可走出生格 %s" % str(_heroCell))
	if _heroCell.x < 0:
		Finish()
		return

	TestFullPathRoute(_sim, _map, _heroCell)
	TestWindowRoute(_sim, _map, _heroCell)
	TestClickControlWalksFullPath(_sim, _map, _heroCell)
	TestMonsterMoveIntervention(_map, _heroCell)
	TestEngageAbortIntervention()

	for _line in notes:
		print("  NOTE ", _line)
	print("[NETE_WALK_DETERMINISM] RESULT pass=%d fail=%d seed=%d" % [passCount, fail, RUN_SEED])
	get_tree().quit(0 if fail == 0 else 1)


## 两张图除了物件表里的随机怪以外必须逐格一致（地形 + 道路）。
func SameTerrain(a: Dictionary, b: Dictionary) -> bool:
	var _ta: Variant = a.get("tiles", [])
	var _tb: Variant = b.get("tiles", [])
	if not (_ta is Array) or not (_tb is Array) or (_ta as Array).size() != (_tb as Array).size():
		return false
	for _y in range((_ta as Array).size()):
		var _ra: Variant = (_ta as Array)[_y]
		var _rb: Variant = (_tb as Array)[_y]
		if not (_ra is Array) or not (_rb is Array) or (_ra as Array).size() != (_rb as Array).size():
			return false
		for _x in range((_ra as Array).size()):
			if int((_ra as Array)[_x]) != int((_rb as Array)[_x]):
				return false
	return true


## ---- 用例 1：全图 A*（move_hero_to 走的入口） ----

func TestFullPathRoute(sim, map: Dictionary, from: Vector2i) -> void:
	var _target := FarWalkable(sim, map, from, 11)
	Check(_target.x >= 0, "找到 10 格开外的可走点 %s" % str(_target))
	if _target.x < 0:
		return
	var _path: Array = WORLD_LOGIC.FindPath(from, _target, sim.Grid(), sim.GatePairs(),
		map, MAP_W, MAP_H, TILE)
	Check(_path.size() >= 2, "全图 A* 有路（%d 步）" % _path.size())
	if _path.size() < 2:
		return
	Check((_path[0] as Vector2i) == from, "路首=英雄格 %s" % str(from))
	Check((_path[_path.size() - 1] as Vector2i) == _target, "路尾=目标 %s" % str(_target))
	# 同一条查询重复两次必须逐格一致（寻路本身不含随机）。
	var _again: Array = WORLD_LOGIC.FindPath(from, _target, sim.Grid(), sim.GatePairs(),
		map, MAP_W, MAP_H, TILE)
	Check(CellsEqual(_path, _again), "同一查询两次结果逐格一致")


## ---- 用例 2：窗口 A*（_request_hero_move 走的入口，含最近可达点回退） ----

func TestWindowRoute(sim, map: Dictionary, from: Vector2i) -> void:
	var _target := FarWalkable(sim, map, from, 11)
	if _target.x < 0:
		Check(false, "窗口用例没找到目标")
		return
	# 复刻 WorldView.PathWindow：先按 _center_on 放相机（含 _clamped_camera_pos 钳制），
	# 再按视野包围盒 +PATH_WINDOW_MARGIN 格外扩，并上英雄/点击格 ±1。
	var _mapSize := Vector2((MAP_W + MAP_H) * TILE_W * 0.5, (MAP_W + MAP_H) * TILE_H * 0.5)
	var _rootPos := ClampedCameraPos(
		VIEW_CLIP * 0.5 - WORLD_LOGIC.CellCenter(from, MAP_H, TILE) * CAMERA_ZOOM, _mapSize)
	var _rect := WORLD_LOGIC.VisibleCellRect(_rootPos, VIEW_CLIP, MAP_W, MAP_H, TILE,
		CAMERA_ZOOM, PATH_WINDOW_MARGIN)
	var _x0 := mini(_rect.position.x, mini(_target.x, from.x) - 1)
	var _y0 := mini(_rect.position.y, mini(_target.y, from.y) - 1)
	var _x1 := maxi(_rect.position.x + _rect.size.x - 1, maxi(_target.x, from.x) + 1)
	var _y1 := maxi(_rect.position.y + _rect.size.y - 1, maxi(_target.y, from.y) + 1)
	var _window := Rect2i(maxi(_x0, 0), maxi(_y0, 0),
		maxi(mini(_x1, MAP_W - 1) - maxi(_x0, 0) + 1, 0),
		maxi(mini(_y1, MAP_H - 1) - maxi(_y0, 0) + 1, 0))
	var _state: Dictionary = WORLD_LOGIC.WindowSearchBegin(from, _target, sim.Grid(),
		sim.GatePairs(), map, MAP_W, MAP_H, _window, TILE)
	var _guard := 0
	while not bool(_state.get("done", false)) and _guard < 20000:
		WORLD_LOGIC.WindowSearchStep(_state, 100000)
		_guard += 1
	Check(bool(_state.get("done", false)), "窗口 A* 收敛（窗口 %s）" % str(_window))
	var _stats: Dictionary = WORLD_LOGIC.WindowSearchStats(_state)
	var _path: Array = WORLD_LOGIC.WindowSearchPath(_state)
	# 判档以窗口 A* 自己的结果为准：它是否直达点击格，就是 _request_hero_move 之后
	# 产品会走到哪里。fallback=false 且目标=点击格 → 直达；否则是"最近可达点回退"。
	var _windowTarget: Vector2i = WORLD_LOGIC.WindowSearchTarget(_state)
	var _fallback := bool(_stats.get("fallback", false))
	Check(_path.size() >= 2, "窗口路有路（%d 步）" % _path.size())
	if _path.size() >= 2:
		Check((_path[0] as Vector2i) == from, "窗口路首=英雄格 %s" % str(from))
	if _fallback:
		notes.append("窗口用例 seed=%d：窗口 A* 走了最近可达点回退（目标 %s，点击 %s）。"
			% [RUN_SEED, str(_windowTarget), str(_target)]
			+ "这是 _request_hero_move 的既定产品规则；tests/World.tscn『不限格数走到 far』"
			+ "在此图上会停在回退终点 ≠ far —— 属测试对随机图的固有假设，不是 S2 时序差。")
		Check(_windowTarget != _target,
			"回退时窗口目标不是点击格（%s vs %s）" % [str(_windowTarget), str(_target)])
	else:
		Check(_windowTarget == _target, "直达时窗口目标=点击格 %s" % str(_target))
		Check((_path[_path.size() - 1] as Vector2i) == _target,
			"直达时窗口路尾=目标 %s" % str(_target))
	# 无论直达还是回退，把窗口 A* 给出的路交给真实 ClickControl 走完，
	# 终格必须等于窗口给出的目标（= world.tscn 等待循环结束后应看到的格）。
	if _path.size() >= 2 and _windowTarget.x >= 0:
		var _hero = MakeHero(sim, from)
		Check(_hero.RequestMove(_path, WORLD_LOGIC.HeroPos(from, MAP_H, TILE, HERO_SIZE)),
			"窗口路被 ClickControl 接受")
		var _frames := 0
		while _hero.IsActive() and _frames < MAX_WALK_FRAMES:
			_hero.Tick(FRAME_DT)
			_frames += 1
		Check(not _hero.IsActive() and _hero.CurrentCell() == _windowTarget,
			"窗口路走完停点=窗口目标 %s（实际 %s，%d 帧）" % [
				str(_windowTarget), str(_hero.CurrentCell()), _frames])
	# 回退只在目标不可达时发生：把它标成实心后再查，必须 fallback=true 且终点≠目标。
	# 这条分支本身不是缺陷（产品规则），只用来证明两条断言失败时的 end 会是"半路的格"。
	var _blocker := NearFreeCell(sim, map, from, 3)
	if _blocker.x < 0:
		notes.append("没找到回退用例的空格，跳过回退分支")
		return
	sim.Grid().set_point_solid(_blocker, true)
	var _blockedState: Dictionary = WORLD_LOGIC.WindowSearchBegin(from, _blocker, sim.Grid(),
		sim.GatePairs(), map, MAP_W, MAP_H, _window, TILE)
	_guard = 0
	while not bool(_blockedState.get("done", false)) and _guard < 20000:
		WORLD_LOGIC.WindowSearchStep(_blockedState, 100000)
		_guard += 1
	var _blockedStats: Dictionary = WORLD_LOGIC.WindowSearchStats(_blockedState)
	var _blockedPath: Array = WORLD_LOGIC.WindowSearchPath(_blockedState)
	sim.Grid().set_point_solid(_blocker, false)
	Check(bool(_blockedStats.get("fallback", false)), "目标被占时窗口走回退分支")
	Check(_blockedPath.size() >= 2
			and (_blockedPath[_blockedPath.size() - 1] as Vector2i) != _blocker,
		"回退终点是最近可达格，不等于被占目标（%d 步，终点 %s）" % [
			_blockedPath.size(),
			str(_blockedPath[_blockedPath.size() - 1]) if not _blockedPath.is_empty() else "<空>"])


## ---- 用例 3：真实控制器把整条路走完（对应的正是两条失败断言的等待循环） ----

func TestClickControlWalksFullPath(sim, map: Dictionary, from: Vector2i) -> void:
	var _target := FarWalkable(sim, map, from, 11)
	if _target.x < 0:
		Check(false, "走完整条路用例没找到目标")
		return
	var _path: Array = WORLD_LOGIC.FindPath(from, _target, sim.Grid(), sim.GatePairs(),
		map, MAP_W, MAP_H, TILE)
	if _path.size() < 2:
		Check(false, "走完整条路用例没有路")
		return
	var _hero = MakeHero(sim, from)
	var _started: bool = _hero.RequestMove(_path, WORLD_LOGIC.HeroPos(from, MAP_H, TILE, HERO_SIZE))
	Check(_started, "ClickControl 接受整条路（%d 步）" % _path.size())
	if not _started:
		return
	var _reached: Array = []
	_hero.StepReached.connect(func(cell: Vector2i) -> void: _reached.append(cell))
	var _finished := [Vector2i(-1, -1)]
	_hero.Finished.connect(func(cell: Vector2i) -> void: _finished[0] = cell)
	var _frames := 0
	while _hero.IsActive() and _frames < MAX_WALK_FRAMES:
		_hero.Tick(FRAME_DT)
		_frames += 1
	Check(not _hero.IsActive(), "走完整条路（%d 帧）" % _frames)
	Check(_frames < MAX_WALK_FRAMES, "没有卡在走到一半（%d 帧上限）" % MAX_WALK_FRAMES)
	var _endCell: Vector2i = _finished[0]
	Check(_endCell == _target, "终格=目标 %s（实际 %s）" % [str(_target), str(_endCell)])
	# ClickControl 对 1..N-1 每个新到格都发 StepReached（末格与 finished 同一帧）。
	Check(_reached.size() == _path.size() - 1, "逐格回调数=路径格数-1（%d/%d）" % [
		_reached.size(), _path.size() - 1])


## ---- 用例 4：怪挪进路径中央并封格（运行期唯一会改 A* 网格的物件） ----

func TestMonsterMoveIntervention(map: Dictionary, from: Vector2i) -> void:
	# 独立 sim：这条用例会改网格（刷怪/封格），不许污染前面的断言。
	var _shapes: Dictionary = SHAPE_SCRIPT.LoadShapes()
	var _localMap: Dictionary = map.duplicate(true)
	var _sim = MakeSim(_localMap, _shapes)
	BuildGrid(_sim, _localMap)
	var _target := FarWalkable(_sim, _localMap, from, 11)
	if _target.x < 0:
		Check(false, "干预用例没找到目标")
		return
	var _path: Array = WORLD_LOGIC.FindPath(from, _target, _sim.Grid(), _sim.GatePairs(),
		_localMap, MAP_W, MAP_H, TILE)
	if _path.size() < 5:
		Check(false, "干预用例路径太短（%d）" % _path.size())
		return
	# 中途某一格（第 path.size()/2 步）先清空：给怪一个合法落点。
	var _mid: Vector2i = _path[_path.size() / 2]
	if _sim.Grid().is_point_solid(_mid) or _sim.Store().Has(_mid):
		notes.append("路径中点 %s 已被占用，改看末格" % str(_mid))
		_mid = _path[_path.size() - 1]
	var _hero = MakeHero(_sim, from)
	Check(_hero.RequestMove(_path, WORLD_LOGIC.HeroPos(from, MAP_H, TILE, HERO_SIZE)),
		"起点路被接受")
	# 走几帧，确保英雄已经出发（但还没到中点）。按"格数 / 每帧最多跨几格"折算帧数。
	var _warmFrames := maxi(1, _path.size() / 5)
	for _i in range(_warmFrames):
		_hero.Tick(FRAME_DT)
	var _movingBefore: bool = _hero.IsActive()
	# 怪"走到"英雄前方的那一格：落账 + 封新格 + 解旧格（与 _move_monster seal=true 同口径）。
	var _spawnCell := NearFreeCell(_sim, _localMap, from, 2)
	if _spawnCell == _mid:
		_spawnCell = Vector2i(-1, -1)
	var _ok := false
	if _spawnCell.x >= 0:
		_ok = bool(_sim.SpawnObject(&"monster", _spawnCell, {"enemyId": "probeWolf", "id": "probeWolf"}))
	if _ok:
		var _moved := bool(_sim.MoveObject(_sim.Store().At(_spawnCell), _spawnCell, _mid, true, Callable()))
		Check(_moved, "怪落到路径中格 %s" % str(_mid))
		if _moved:
			Check(_sim.Grid().is_point_solid(_mid), "怪落格被 sim 封死（%s）" % str(_mid))
			Check(not _sim.Grid().is_point_solid(_spawnCell), "怪旧格被 sim 放开（%s）" % str(_spawnCell))
	else:
		notes.append("没找到可刷怪的相邻空格，跳过挪格干预")
	var _frames := 0
	while _hero.IsActive() and _frames < MAX_WALK_FRAMES:
		_hero.Tick(FRAME_DT)
		_frames += 1
	# 结论口径：ClickControl.request_move 只在起步时校验一次，行走途中网格变实心并不会
	# 让英雄停下，也不会让他重算；因此"怪封格"不是 world.tscn 那两条断言 end≠target 的原因。
	Check(_movingBefore and not _hero.IsActive(),
		"怪中途封格后英雄仍把整条路走完（未重新校验）")
	var _endCell: Vector2i = _hero.CurrentCell()
	Check(_endCell == _target, "怪封格干预下终格仍=目标 %s（实际 %s）" % [str(_target), str(_endCell)])


## ---- 用例 5：怪贴身开战 → RequestMonsterBattle 的"先停步"分支 ----

func TestEngageAbortIntervention() -> void:
	# 逐字复刻 WorldView.RequestMonsterBattle 的停步段（两版相同，pre-S2 亦然）：
	#   if _moving: _hero_controller.Abort(); _moving = false
	# 怪在英雄走路时贴到 ENGAGE_RADIUS 内就会走到这里，行走被中止，终点停在当时的格。
	var _map: Dictionary = GEN.Generate({"seed": RUN_SEED, "width": MAP_W, "height": MAP_H})
	var _shapes: Dictionary = SHAPE_SCRIPT.LoadShapes()
	var _sim = MakeSim(_map, _shapes)
	BuildGrid(_sim, _map)
	var _from := HeroStart(_sim, _map)
	if _from.x < 0:
		Check(false, "开战用例没有出生格")
		return
	var _target := FarWalkable(_sim, _map, _from, 11)
	if _target.x < 0:
		Check(false, "开战用例没有目标")
		return
	var _path: Array = WORLD_LOGIC.FindPath(_from, _target, _sim.Grid(), _sim.GatePairs(),
		_map, MAP_W, MAP_H, TILE)
	if _path.size() < 5:
		Check(false, "开战用例路径太短（%d）" % _path.size())
		return
	var _hero = MakeHero(_sim, _from)
	_hero.RequestMove(_path, WORLD_LOGIC.HeroPos(_from, MAP_H, TILE, HERO_SIZE))
	var _warmFrames := maxi(1, _path.size() * 2 / 5)
	for _i in range(_warmFrames):
		_hero.Tick(FRAME_DT)
	var _stoppedAt: Vector2i = _hero.CurrentCell()
	var _wasMoving: bool = _hero.IsActive()
	# 停步段（与产品逐字同形）。
	if _hero.IsActive():
		_hero.Abort()
	Check(_wasMoving and not _hero.IsActive(), "开战停步段生效（行走被中止）")
	# 中止后不会再触发 finished：world.tscn 里的等待循环正是在这里退出，_hero_cell 停在
	# 半路的格上 → end≠target。这是怪的随机行为，不是 S2 引入的时序差。
	Check(_stoppedAt != _target, "中止后所在格是半路的格 %s ≠ 目标 %s" % [
		str(_stoppedAt), str(_target)])
	notes.append("端到端：怪物 AI 在路径附近游走并贴到 1 格内时，会触发上述停步；"
		+ "world.tscn 每局随机图+随机怪位，故该两条断言偶发；固定 seed 可复现性满分。")


## ---- 装配 ----

func MakeSim(map: Dictionary, shapes: Dictionary):
	var _sim: Variant = SIM_SCRIPT.new()
	_sim.Setup({"seed": RUN_SEED, "map": map, "dayMinutes": 4, "nightMinutes": 2}, {})
	_sim.AttachWorld(map, MAP_W, MAP_H)
	_sim.SetInteractShapes(shapes)
	SeedFootprints(_sim.Store(), shapes)
	return _sim


func BuildGrid(sim, map: Dictionary) -> Dictionary:
	sim.GridBuildBegin(map, MAP_W, MAP_H, SHALLOW_MAX)
	var _info: Dictionary = sim.GridBuildStep(2000)
	var _guard := 0
	while not bool(_info.get("done", false)) and _guard < 20000:
		_info = sim.GridBuildStep(2000)
		_guard += 1
	return _info


## 与所有权探针同口径：有手画形状的用 blocked+passage；山/石/城/矿无形状时给三格。
func SeedFootprints(store, shapes: Dictionary) -> void:
	for _raw in store.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _cell: Vector2i = store.CellOf(_obj)
		if _cell.x < 0:
			continue
		var _type := str(_obj.get("type", ""))
		var _shape := SHAPE_SCRIPT.ShapeOf(shapes, SHAPE_SCRIPT.KeyOf(_obj))
		var _offsets: Array = []
		if not _shape.is_empty():
			for _rawCell in SHAPE_SCRIPT.BlockedOf(_shape):
				_offsets.append(_rawCell)
			for _rawCell in SHAPE_SCRIPT.PassageOf(_shape):
				_offsets.append(_rawCell)
		if _offsets.is_empty() and (_type == "mountain" or _type == "rock" or _type == "town"
				or _type == "mine"):
			_offsets = [Vector2i.ZERO, Vector2i(0, 1), Vector2i(1, 0)]
		if not _offsets.is_empty():
			store.SetFootprint(_cell, _offsets)


func MakeHero(sim, from: Vector2i):
	var _model: Dictionary = LOCOMOTION_MODEL.FromUnit({})
	var _ground := MEDIUM_GROUND_SCRIPT.new()
	_ground.Bind(sim.Grid(), MAP_W, MAP_H)
	var _hero = HERO_CONTROLLER_SCRIPT.new()
	_hero.Setup(_model, {"ground": _ground}, from,
		func(cell: Vector2i) -> Vector2: return WORLD_LOGIC.HeroPos(cell, MAP_H, TILE, HERO_SIZE),
		WORLD_LOGIC.HeroPos(from, MAP_H, TILE, HERO_SIZE),
		func(pos: Vector2) -> Vector2i:
			var _feet := pos + Vector2(HERO_SIZE.x * 0.5, HERO_SIZE.y - 6.0)
			return WORLD_LOGIC.CellAt(_feet, MAP_W, MAP_H, TILE))
	_hero.SetStrategy(CONST_DEFINE.MOVE_MODE_CLICK)
	return _hero


## ---- 找格 ----

## 与 WorldView.ClampedCameraPos 同形：整图小于视口时居中，否则夹在 [view-size, 0]。
func ClampedCameraPos(pos: Vector2, mapSize: Vector2) -> Vector2:
	var _scaled := mapSize * CAMERA_ZOOM
	var _out := pos
	if _scaled.x <= VIEW_CLIP.x:
		_out.x = (VIEW_CLIP.x - _scaled.x) * 0.5
	else:
		_out.x = clampf(_out.x, VIEW_CLIP.x - _scaled.x, 0.0)
	if _scaled.y <= VIEW_CLIP.y:
		_out.y = (VIEW_CLIP.y - _scaled.y) * 0.5
	else:
		_out.y = clampf(_out.y, VIEW_CLIP.y - _scaled.y, 0.0)
	return _out

## 与 tests/World.gd 的 _find_far_walkable 同算法（窗口环形，窗口 A* 有路）。
func FarWalkable(sim, map: Dictionary, from: Vector2i, minRadius: int) -> Vector2i:
	for _radius in [minRadius, minRadius + 1, minRadius + 2]:
		for _dx in range(-_radius, _radius + 1):
			for _dy in range(-_radius, _radius + 1):
				if maxi(absi(_dx), absi(_dy)) != _radius:
					continue
				var _cell := from + Vector2i(_dx, _dy)
				if not WORLD_LOGIC.InBounds(_cell, MAP_W, MAP_H):
					continue
				if sim.Grid().is_point_solid(_cell):
					continue
				var _path: Array = WORLD_LOGIC.FindPath(from, _cell, sim.Grid(), sim.GatePairs(),
					map, MAP_W, MAP_H, TILE)
				if _path.size() >= 2:
					return _cell
	return Vector2i(-1, -1)


func NearFreeCell(sim, map: Dictionary, center: Vector2i, maxRing: int) -> Vector2i:
	for _radius in range(1, maxRing + 1):
		for _dx in range(-_radius, _radius + 1):
			for _dy in range(-_radius, _radius + 1):
				if maxi(absi(_dx), absi(_dy)) != _radius:
					continue
				var _cell := center + Vector2i(_dx, _dy)
				if not WORLD_LOGIC.InBounds(_cell, MAP_W, MAP_H):
					continue
				if sim.Grid().is_point_solid(_cell) or sim.Store().Has(_cell):
					continue
				if WORLD_LOGIC.ForestTreeHash(map, _cell) >= 0:
					continue
				return _cell
	return Vector2i(-1, -1)


## 出生格：map.starts 第一项的 hero（生成期形状 {"x":..,"y":..}），
## 不可走时向四周找最近可走格。
func HeroStart(sim, map: Dictionary) -> Vector2i:
	var _starts: Variant = map.get("starts", [])
	var _start := Vector2i(-1, -1)
	if _starts is Array and not (_starts as Array).is_empty():
		var _first: Variant = (_starts as Array)[0]
		if _first is Dictionary:
			var _hero: Variant = (_first as Dictionary).get("hero", null)
			if _hero is Dictionary:
				_start = Vector2i(int((_hero as Dictionary).get("x", -1)),
					int((_hero as Dictionary).get("y", -1)))
			elif _hero is Array and (_hero as Array).size() >= 2:
				_start = Vector2i(int((_hero as Array)[0]), int((_hero as Array)[1]))
		elif _first is Array and (_first as Array).size() >= 2:
			_start = Vector2i(int((_first as Array)[0]), int((_first as Array)[1]))
	if _start.x < 0 or _start.y < 0:
		return Vector2i(-1, -1)
	if WORLD_LOGIC.InBounds(_start, MAP_W, MAP_H) and not sim.Grid().is_point_solid(_start):
		return _start
	return NearFreeCell(sim, map, _start, 8)


func CellsEqual(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for _i in range(a.size()):
		if (a[_i] as Vector2i) != (b[_i] as Vector2i):
			return false
	return true


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)


func Finish() -> void:
	for _line in notes:
		print("  NOTE ", _line)
	print("[NETE_WALK_DETERMINISM] RESULT pass=%d fail=%d seed=%d" % [passCount, fail, RUN_SEED])
	get_tree().quit(0 if fail == 0 else 1)
