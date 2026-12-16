extends Node

## E2-S2 所有权探针：WorldSim 接管 物件仓库/刷怪/账本/行走网格 后的语义与影子比对。
## 影子：同一张图（同 seed）/同一份 footprint 表，用旧 WorldView 算法算一份 solid 集合，
## 与 sim 的分帧建图逐格比对（solid + 林地权重 + 门缝边表），零差异才算过。
## 不跑世界场景，不 boot Kernel；写好不跑，由主会话统一执行。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/sim/NetEWorldOwnershipProbe.tscn

const SIM_SCRIPT = preload("res://Assets/Scripts/Adventure/sim/WorldSim.gd")
const MODEL = preload("res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd")
const PROTOCOL = preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")
const WORLD_LOGIC = preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const ADVENTURE_MODEL_DEFINE = preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const SHAPE_SCRIPT = preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const GEN = preload("res://Assets/Scripts/Adventure/MapGenerator.gd")

const RUN_SEED := 20261119
const MAP_W := 64
const MAP_H := 64
const SHALLOW_MAX := 4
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
var shapes: Dictionary = {}


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestStaticGuard()
	TestViewDelegationGuard()
	var _map: Dictionary = GEN.Generate({"seed": RUN_SEED, "width": MAP_W, "height": MAP_H})
	Check(not _map.is_empty() and (_map.get("objects", []) as Array).size() > 0,
		"同 seed 地图生成（物件 %d）" % (_map.get("objects", []) as Array).size())
	shapes = SHAPE_SCRIPT.LoadShapes()
	TestAttachIdentity()
	TestGridShadow(_map)
	TestObjectSemantics(_map)
	TestLedger(_map)
	TestDeterminism(_map)
	print("[NETE_WORLD_OWNERSHIP] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


## ---- 用例 1：sim 源码禁词 + S2 API 形状 ----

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
	var _sim: Variant = SIM_SCRIPT.new()
	for _method in ["AttachWorld", "BindObjectEvents", "SetupLedger", "store", "spawner",
			"ledger", "grid", "GatePairs", "SpawnObject", "DespawnObject", "MoveObject",
			"OpenCell", "GridBuildBegin", "GridBuildStep", "teardown"]:
		Check(_sim.has_method(str(_method)), "WorldSim 有 %s" % str(_method))


## ---- 用例 2：视图夺权守卫（不再直接写格/写仓库，只经 sim） ----

func TestViewDelegationGuard() -> void:
	var _file := FileAccess.open(VIEW_PATH, FileAccess.READ)
	var _src := ""
	if _file != null:
		_src = _file.get_as_text()
		_file.close()
	Check(not _src.is_empty(), "能读取 WorldView.gd")
	Check(not _src.contains(".set_point_solid("), "视图无 set_point_solid 直写")
	Check(not _src.contains(".set_point_weight_scale("), "视图无 set_point_weight_scale 直写")
	for _direct in ["_object_store.Add(", "_object_store.RemoveAt(", "_object_store.MoveNpc(",
			"_object_store.LoadFrom(", "_object_store.SetFootprint("]:
		Check(not _src.contains(str(_direct)), "视图无 %s" % str(_direct))
	for _delegated in ["_sim.SpawnObject(", "_sim.DespawnObject(", "_sim.MoveObject(",
			"_sim.OpenCell(", "_sim.BindObjectEvents(", "_sim.EventsOut.connect(",
			"_sim.GridBuildBegin(", "_sim.SetupLedger("]:
		Check(_src.contains(str(_delegated)), "视图经 %s 委托" % str(_delegated))


## ---- 用例 3：装配同引用（B4 零改动前提） ----

func TestAttachIdentity() -> void:
	var _map := TinyMap()
	var _w := int(_map.get("width", 0))
	var _h := int(_map.get("height", 0))
	var _sim: Variant = MakeSim(_map, _w, _h)
	Check(_sim.Store() != null and _sim.Spawner() != null, "仓库/刷怪入口已内建")
	Check(_sim.Ledger() == null, "账本在 setup_ledger 之前为空")
	Check(_sim.Grid() == null, "网格在 grid_build_begin 之前为空")
	Check(_sim.Store().All() == _map.get("objects", []), "仓库 all() 内容就是 map.objects")
	var _before := (_map.get("objects", []) as Array).size()
	var _free := Vector2i(8, 8)
	Check(bool(_sim.SpawnObject(&"monster", _free, {"enemyId": "白泽"})), "刷一只怪")
	Check(int(_sim.Store().Count()) == _before + 1, "仓库计数 +1")
	Check((_map.get("objects", []) as Array).size() == _before + 1, "存档数组同步 +1（同一引用）")
	_map["probeMarker"] = 7
	Check(int(_sim.WorldMap().get("probeMarker", 0)) == 7, "world_map 与视图 map 同一引用")
	var _state: Dictionary = _sim.GetState()
	Check((_state.get(PROTOCOL.STATE_OBJECTS, []) as Array).size() == _before + 1,
		"状态文档 objects 与仓库一致")
	Check((_state.get(MODEL.WKEY_MAP, {}) as Dictionary).get("objects", []) is Array,
		"状态文档 map.objects 形状")
	_sim.SetupLedger()
	Check(_sim.Ledger() != null, "setup_ledger 后账本就位")
	Check(int(_sim.Ledger().Total()) == 2, "账本全量登记现有怪（2）")
	var _hero: Dictionary = _sim.GetState().get(PROTOCOL.STATE_HERO, {})
	var _heroCell := CellFrom(_hero.get("cell", []))
	Check(not bool(_sim.SpawnObject(&"monster", _heroCell, {})), "英雄格拒绝刷")


## ---- 用例 4：同 seed 建图影子比对（sim vs 旧算法 / sim vs sim） ----

func TestGridShadow(map: Dictionary) -> void:
	var _mapA: Dictionary = map.duplicate(true)
	var _mapB: Dictionary = map.duplicate(true)
	var _w := int(_mapA.get("width", 0))
	var _h := int(_mapA.get("height", 0))
	var _simA := MakeSim(_mapA, _w, _h)
	SeedFootprints(_simA.Store())
	var _infoA := BuildGrid(_simA, _mapA, _w, _h)
	Check(bool(_infoA.get("done", false)), "sim 网格建图完成")
	var _oracle := LegacyBuild(_mapA, _simA.Store())
	var _legacySig := GridSignature(_oracle["grid"], _w, _h)
	var _simSig := GridSignature(_simA.Grid(), _w, _h)
	Check(int(_legacySig["solidCount"]) > 0, "旧算法 solid 非空（%d）" % int(_legacySig["solidCount"]))
	Check(str(_simSig["solidDigest"]) == str(_legacySig["solidDigest"]), "solid 集合哈希与旧实现相等")
	Check(str(_simSig["weightDigest"]) == str(_legacySig["weightDigest"]), "林地权重哈希与旧实现相等")
	Check(Canon(_simA.GatePairs()) == Canon(_oracle["gatePairs"]), "门缝边表与旧实现相等")
	Check(_simA.Grid().region == Rect2i(0, 0, _w, _h), "网格 region 对齐")
	Check(_simA.Grid().diagonal_mode == AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES,
		"网格斜走模式不变")
	var _simB := MakeSim(_mapB, _w, _h)
	SeedFootprints(_simB.Store())
	BuildGrid(_simB, _mapB, _w, _h)
	var _againSig := GridSignature(_simB.Grid(), _w, _h)
	Check(str(_againSig["solidDigest"]) == str(_simSig["solidDigest"]), "同 seed 两次建图 solid 哈希相等")
	Check(Canon(_simB.GatePairs()) == Canon(_simA.GatePairs()), "同 seed 两次建图门缝边表相等")


## ---- 用例 5：spawn/despawn/move/footprint 语义 + 事件顺序 ----

func TestObjectSemantics(map: Dictionary) -> void:
	var _mapCopy: Dictionary = map.duplicate(true)
	var _w := int(_mapCopy.get("width", 0))
	var _h := int(_mapCopy.get("height", 0))
	var _sim := MakeSim(_mapCopy, _w, _h)
	SeedFootprints(_sim.Store())
	BuildGrid(_sim, _mapCopy, _w, _h)
	_sim.BindObjectEvents()
	var _events: Array = CollectEvents(_sim)
	var _hero: Dictionary = _sim.GetState().get(PROTOCOL.STATE_HERO, {})
	var _heroCell := CellFrom(_hero.get("cell", []))
	var _cellA := FreeCell(_sim, _mapCopy, _heroCell, true)
	var _cellB := FreeCell(_sim, _mapCopy, _cellA, true, [_cellA])
	var _cellC := FreeCell(_sim, _mapCopy, _cellB, true, [_cellA, _cellB])
	var _cellD := FreeCell(_sim, _mapCopy, _cellC, true, [_cellA, _cellB, _cellC])
	Check(_cellA.x >= 0 and _cellB.x >= 0 and _cellC.x >= 0 and _cellD.x >= 0,
		"找到四个空格 %s %s %s %s" % [str(_cellA), str(_cellB), str(_cellC), str(_cellD)])
	if _cellA.x < 0 or _cellB.x < 0 or _cellC.x < 0 or _cellD.x < 0:
		return
	var _before := int(_sim.Store().Count())
	_events.clear()
	Check(bool(_sim.SpawnObject(&"monster", _cellA,
		{"enemyId": "白泽", "level": 2, "id": "probeWolf"})), "刷怪成功")
	Check(int(_sim.Store().Count()) == _before + 1, "物件数 +1")
	Check((_mapCopy.get("objects", []) as Array).size() == _before + 1, "存档数组 +1")
	Check(str(_sim.Store().At(_cellA).get("id", "")) == "probeWolf", "显式 id 原样落库")
	Check(_sim.Grid().is_point_solid(_cellA), "怪格封死（禁止穿越）")
	Check(EventsEqual(_events, [MODEL.WEVT_OBJECT_ADDED]), "spawn 事件 object_added")
	var _afterSpawn := _events.size()
	Check(not bool(_sim.SpawnObject(&"monster", _cellA, {})), "占格拒绝再刷")
	Check(not bool(_sim.SpawnObject(&"monster", _heroCell, {})), "英雄格拒绝刷")
	Check(_events.size() == _afterSpawn, "被拒刷怪不发事件")

	_events.clear()
	Check(bool(_sim.SpawnObject(&"rock", _cellB, {"variant": "one"})), "刷石头成功")
	Check(not _sim.Grid().is_point_solid(_cellB), "石头未回填 footprint 前不封格")
	Check(EventsEqual(_events, [MODEL.WEVT_OBJECT_ADDED]), "岩石 add 事件")
	_events.clear()
	_sim.Store().SetFootprint(_cellB, [])
	Check(_sim.Grid().is_point_solid(_cellB), "空 footprint 回填 → 锚点封格")
	Check(EventsEqual(_events, [MODEL.WEVT_FOOTPRINT_CHANGED]), "footprint_changed 事件")
	_events.clear()
	Check(bool(_sim.DespawnObject(_cellB)), "拆石头成功")
	Check(not _sim.Grid().is_point_solid(_cellB), "拆后放行")
	Check(EventsEqual(_events, [MODEL.WEVT_OBJECT_REMOVED]), "despawn 事件 object_removed")
	Check(not bool(_sim.DespawnObject(_cellB)), "空格拆件返回 false")

	_events.clear()
	var _wolfObj: Dictionary = _sim.Store().At(_cellA)
	Check(bool(_sim.MoveObject(_wolfObj, _cellA, _cellC, false)), "NPC 口径挪格成功")
	Check(_sim.Store().At(_cellC) == _wolfObj and _sim.Store().At(_cellA).is_empty(), "仓库格索引已挪")
	Check(EventsEqual(_events, [MODEL.WEVT_OBJECT_MOVED]), "move 事件 object_moved")
	Check(not _sim.Grid().is_point_solid(_cellC), "seal=false 不封新格")
	_events.clear()
	Check(bool(_sim.MoveObject(_wolfObj, _cellC, _cellD, true)), "怪口径挪格成功")
	Check(_sim.Grid().is_point_solid(_cellD), "seal=true 封新格")
	Check(not _sim.Grid().is_point_solid(_cellC), "seal=true 解旧格")
	Check(EventsEqual(_events, [MODEL.WEVT_OBJECT_MOVED]), "怪挪格事件")
	_events.clear()
	Check(bool(_sim.MoveObject(_wolfObj, _cellD, _cellA, true,
		func() -> bool: return true)), "keep_old_check 挪格")
	Check(_sim.Grid().is_point_solid(_cellD), "keep_old_check=true 时旧格保持封死")
	_events.clear()
	_sim.OpenCell(_cellD)
	Check(not _sim.Grid().is_point_solid(_cellD), "open_cell 单格放行")
	Check(_events.is_empty(), "open_cell 不发物件事件")
	Check(bool(_sim.MoveObject(_wolfObj, _cellA, _cellC, false)), "挪回示意格")

	# footprint 多格：非塔/非矿/非路 → 整组封
	var _rock2 := FreeCell(_sim, _mapCopy, _cellB, true)
	var _right := _rock2 + Vector2i(1, 0)
	if _rock2.x >= 0 and WORLD_LOGIC.InBounds(_right, _w, _h) \
			and not InAnyInteractArea(_right, true, _sim.Store()):
		Check(bool(_sim.SpawnObject(&"rock", _rock2, {"variant": "one"})), "刷第二块石头")
		_events.clear()
		_sim.Store().SetFootprint(_rock2, [Vector2i.ZERO, Vector2i(1, 0)])
		var _rightTerrain := WORLD_LOGIC.TerrainAt(_mapCopy, _right)
		var _rightRoad := _rightTerrain >= ADVENTURE_MODEL_DEFINE.ROAD \
			and _rightTerrain <= ADVENTURE_MODEL_DEFINE.BRIDGE
		Check(_sim.Grid().is_point_solid(_rock2), "footprint 锚点封格")
		Check(_sim.Grid().is_point_solid(_right) == (not _rightRoad), "footprint 外扩格按路格规则封")
		Check(EventsEqual(_events, [MODEL.WEVT_FOOTPRINT_CHANGED]), "多格 footprint 事件")

	# 命令通道：spawn/despawn 两条（与直接方法同入口）
	var _cmdCell := FreeCell(_sim, _mapCopy, _cellC, true)
	if _cmdCell.x >= 0:
		var _spawned: Dictionary = _sim.ApplyCommand({
			"kind": MODEL.WCMD_SPAWN, "objectKind": "monster",
			"cell": [_cmdCell.x, _cmdCell.y],
		})
		var _spawnedId := str((_spawned.get("data", {}) as Dictionary).get("id", ""))
		Check(bool(_spawned.get("ok", false)) and not _spawnedId.is_empty(), "spawn 命令返回 id")
		var _removed: Dictionary = _sim.ApplyCommand({
			"kind": MODEL.WCMD_DESPAWN, "cell": [_cmdCell.x, _cmdCell.y],
		})
		Check(bool(_removed.get("ok", false)), "despawn 命令成功")
		var _again: Dictionary = _sim.ApplyCommand({
			"kind": MODEL.WCMD_DESPAWN, "cell": [_cmdCell.x, _cmdCell.y],
		})
		Check(not bool(_again.get("ok", true)) and str(_again.get("error", "")) == MODEL.ERR_NO_TARGET,
			"空格 despawn 命令 → no_target")


## ---- 用例 6：账本记死 / 日切补刷 ----

func TestLedger(map: Dictionary) -> void:
	var _mapCopy: Dictionary = map.duplicate(true)
	var _w := int(_mapCopy.get("width", 0))
	var _h := int(_mapCopy.get("height", 0))
	var _day := [3]
	var _dayPort: Callable = func() -> int:
		return int(_day[0])
	var _sim: Variant = SIM_SCRIPT.new()
	_sim.Setup({"seed": RUN_SEED, "map": _mapCopy, "dayMinutes": 4, "nightMinutes": 2},
		{"clockDay": _dayPort})
	_sim.AttachWorld(_mapCopy, _w, _h)
	_sim.SetInteractShapes(shapes)
	SeedFootprints(_sim.Store())
	BuildGrid(_sim, _mapCopy, _w, _h)
	_sim.BindObjectEvents()
	_sim.SetupLedger()
	var _events: Array = CollectEvents(_sim)
	var _hero: Dictionary = _sim.GetState().get(PROTOCOL.STATE_HERO, {})
	var _heroCell := CellFrom(_hero.get("cell", []))
	var _birth := FreeCell(_sim, _mapCopy, _heroCell, true)
	Check(_birth.x >= 0, "找到补刷用空格 %s" % str(_birth))
	if _birth.x < 0:
		return
	var _wolfId := "probeLedgerWolf"
	Check(bool(_sim.SpawnObject(&"monster", _birth, {
		"id": _wolfId, "enemyId": "白泽", "level": 1, "respawnDays": 1,
	})), "账本用怪落场")
	var _slot: Dictionary = _sim.Ledger().Slot(_wolfId)
	Check(not _slot.is_empty() and bool(_slot.get("alive", false)), "账本登记活槽")
	Check(CellFrom(_slot.get("cell", [])) == _birth, "出生格定死")
	Check(int(_slot.get("respawnDays", -1)) == 1, "频率落账")
	_events.clear()
	Check(bool(_sim.Ledger().HandleDeath({"id": _wolfId})), "死亡消息接手")
	Check(not bool(_slot.get("alive", true)) and int(_slot.get("deathDay", -1)) == 3,
		"记死 + 天数走 clock_day 端口")
	Check(_sim.Store().At(_birth).is_empty(), "死亡按 despawn 口径拆件")
	Check(EventsEqual(_events, [MODEL.WEVT_OBJECT_REMOVED]), "死亡拆件事件")
	Check(not bool(_sim.Ledger().HandleDeath({"id": _wolfId})), "重复死亡消息幂等拒绝")
	Check(int(_sim.Ledger().RespawnDue(3)) == 0, "未到期不补刷")
	_day[0] = 4
	_events.clear()
	Check(int(_sim.Ledger().RespawnDue(4)) == 1, "到期补回一只")
	var _back: Dictionary = _sim.Store().At(_birth)
	Check(str(_back.get("id", "")) == _wolfId and str(_back.get("type", "")) == "monster",
		"补刷回出生格，同 id")
	Check(bool(_slot.get("alive", false)) and int(_slot.get("deathDay", 0)) == -1, "槽复活清死亡天")
	Check(EventsEqual(_events, [MODEL.WEVT_OBJECT_ADDED]), "补刷事件 object_added")
	# 出生格被占 → 最近空格
	_sim.Ledger().RecordDeath(_wolfId)
	_sim.DespawnObject(_birth)
	Check(bool(_sim.SpawnObject(&"rock", _birth, {"variant": "one"})), "补刷前把出生格占住")
	_day[0] = 5
	var _spawned := int(_sim.Ledger().RespawnDue(5))
	Check(_spawned == 1, "占格时仍补回（%d）" % _spawned)
	var _movedCell := FindObjectCell(_sim, _wolfId)
	Check(_movedCell.x >= 0 and _movedCell != _birth, "补刷落最近空格 %s" % str(_movedCell))


## ---- 用例 7：同 seed 同命令日志两次运行一致 ----

func TestDeterminism(map: Dictionary) -> void:
	var _runA := Replay(map)
	var _runB := Replay(map)
	Check(str(_runA["digest"]) == str(_runB["digest"]), "同 seed 物件/网格状态哈希相同")
	Check(Canon(_runA["events"]) == Canon(_runB["events"]), "同 seed 物件事件轨迹相同")
	Check(int(_runA["solidCount"]) == int(_runB["solidCount"]), "同 seed solid 数相同")


func Replay(map: Dictionary) -> Dictionary:
	var _mapCopy: Dictionary = map.duplicate(true)
	var _w := int(_mapCopy.get("width", 0))
	var _h := int(_mapCopy.get("height", 0))
	var _sim := MakeSim(_mapCopy, _w, _h)
	SeedFootprints(_sim.Store())
	BuildGrid(_sim, _mapCopy, _w, _h)
	_sim.BindObjectEvents()
	var _events: Array = CollectEvents(_sim)
	var _hero: Dictionary = _sim.GetState().get(PROTOCOL.STATE_HERO, {})
	var _heroCell := CellFrom(_hero.get("cell", []))
	var _cellA := FreeCell(_sim, _mapCopy, _heroCell, true)
	var _cellB := FreeCell(_sim, _mapCopy, _cellA, true)
	if _cellA.x >= 0:
		_sim.SpawnObject(&"monster", _cellA, {"enemyId": "白泽", "id": "detWolf"})
	if _cellB.x >= 0:
		_sim.SpawnObject(&"rock", _cellB, {"variant": "one"})
		_sim.Store().SetFootprint(_cellB, [])
	if _cellA.x >= 0 and _cellB.x >= 0:
		var _wolf: Dictionary = _sim.Store().At(_cellA)
		_sim.MoveObject(_wolf, _cellA, _cellB, false)
		_sim.DespawnObject(_cellB)
	var _sig := GridSignature(_sim.Grid(), _w, _h)
	return {
		"events": _events.duplicate(),
		"digest": Digest({
			"store": StorePositions(_sim.Store()),
			"solid": _sig["solidDigest"],
			"weights": _sig["weightDigest"],
			"gates": _sim.GatePairs(),
		}),
		"solidCount": _sig["solidCount"],
	}


## ---- 旧 WorldView 建图算法（影子参照；照 S2 前源码逐段复刻） ----

func LegacyBuild(map: Dictionary, store: Variant) -> Dictionary:
	var _w := int(map.get("width", 0))
	var _h := int(map.get("height", 0))
	var _grid := AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, _w, _h)
	_grid.cell_size = Vector2(1, 1)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	var _objects: Array = store.All()
	var _footprints: Dictionary = store.Footprints()
	var _deepWater: Dictionary = WORLD_LOGIC.DeepWaterCells(map, _w, _h, SHALLOW_MAX)
	for _y in range(_h):
		for _x in range(_w):
			var _terrainId := WORLD_LOGIC.TerrainAt(map, Vector2i(_x, _y))
			if _terrainId == ADVENTURE_MODEL_DEFINE.WATER and _deepWater.has(Vector2i(_x, _y)):
				_grid.set_point_solid(Vector2i(_x, _y), true)
			elif _terrainId == ADVENTURE_MODEL_DEFINE.FOREST:
				_grid.set_point_weight_scale(Vector2i(_x, _y), 2.0)
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if not LegacyBlocksCell(_obj):
			continue
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _cell.x >= 0 and _cell.y >= 0 and _cell.x < _w and _cell.y < _h:
			if _footprints.has(_cell):
				for _rawOff in _footprints[_cell]:
					var _off: Vector2i = _rawOff
					var _blocked := _cell + _off
					if WORLD_LOGIC.InBounds(_blocked, _w, _h):
						_grid.set_point_solid(_blocked, true)
			else:
				_grid.set_point_solid(_cell, true)
	var _tiles: Array = map.get("tiles", [])
	for _y in range(_h):
		var _row: Array = _tiles[_y] if _y < _tiles.size() else []
		var _rowW := mini(_w, _row.size())
		for _x in range(_rowW):
			var _roadTerrain := int(_row[_x])
			if _roadTerrain >= ADVENTURE_MODEL_DEFINE.ROAD and _roadTerrain <= ADVENTURE_MODEL_DEFINE.BRIDGE:
				_grid.set_point_solid(Vector2i(_x, _y), false)
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _solidObj: Dictionary = _raw
		if not LegacyBlocksCell(_solidObj):
			continue
		var _solidCell := Vector2i(int(_solidObj.get("x", -1)), int(_solidObj.get("y", -1)))
		if not WORLD_LOGIC.InBounds(_solidCell, _w, _h):
			continue
		var _offsets: Array = _footprints.get(_solidCell, [])
		var _tower := (str(_solidObj.get("type", "")) == "prop"
			and str(_solidObj.get("variant", "")) == "watchtower")
		var _mine := str(_solidObj.get("type", "")) == "mine"
		var _building := str(_solidObj.get("type", "")) == "town" \
			or (str(_solidObj.get("type", "")) == "prop"
				and ADVENTURE_MODEL_DEFINE.BUILDING_PROPS.has(str(_solidObj.get("variant", ""))))
		var _manual := LegacyHasManualShape(_solidObj)
		if _offsets.is_empty():
			_grid.set_point_solid(_solidCell, true)
			continue
		for _rawOff in _offsets:
			var _keepOff: Vector2i = _rawOff
			if not _tower and not _mine and not _building and not _manual and _keepOff != Vector2i.ZERO:
				continue
			var _keepCell := _solidCell + _keepOff
			if WORLD_LOGIC.InBounds(_keepCell, _w, _h):
				_grid.set_point_solid(_keepCell, true)
	LegacyReleasePassages(_objects, store, _grid, map, _w, _h)
	for _rawGate in _objects:
		if not (_rawGate is Dictionary):
			continue
		var _gateObj: Dictionary = _rawGate
		if str(_gateObj.get("type", "")) != "prop":
			continue
		var _gateVariant := str(_gateObj.get("variant", ""))
		var _isTowerGate := _gateVariant == "watchtower"
		if not _isTowerGate and not ADVENTURE_MODEL_DEFINE.GATE_PASSABLE_PROPS.has(_gateVariant):
			continue
		var _gateCell := Vector2i(int(_gateObj.get("x", -1)), int(_gateObj.get("y", -1)))
		if LegacyHasManualShape(_gateObj):
			var _gateShape := SHAPE_SCRIPT.ShapeOf(shapes, SHAPE_SCRIPT.KeyOf(_gateObj))
			var _gatePassage: Array = SHAPE_SCRIPT.PassageOf(_gateShape)
			if _gatePassage.has(Vector2i.ZERO) and WORLD_LOGIC.InBounds(_gateCell, _w, _h):
				_grid.set_point_solid(_gateCell, false)
			if _isTowerGate and _gatePassage.has(ADVENTURE_MODEL_DEFINE.WATCHTOWER_PASSAGE):
				var _towerDoor := _gateCell + ADVENTURE_MODEL_DEFINE.WATCHTOWER_PASSAGE
				if WORLD_LOGIC.InBounds(_towerDoor, _w, _h):
					_grid.set_point_solid(_towerDoor, false)
			continue
		if WORLD_LOGIC.InBounds(_gateCell, _w, _h):
			_grid.set_point_solid(_gateCell, false)
		if _isTowerGate:
			var _passageCell := _gateCell + ADVENTURE_MODEL_DEFINE.WATCHTOWER_PASSAGE
			if WORLD_LOGIC.InBounds(_passageCell, _w, _h):
				_grid.set_point_solid(_passageCell, false)
	var _pairs := WORLD_LOGIC.GatePassages(_objects, _grid, _w, _h, ADVENTURE_MODEL_DEFINE.WATCHTOWER_PASSAGE)
	return {"grid": _grid, "gatePairs": _pairs}


func LegacyReleasePassages(objects: Array, store: Variant, grid: AStarGrid2D,
		map: Dictionary, w: int, h: int) -> void:
	if shapes.is_empty():
		return
	var _footprints: Dictionary = store.Footprints()
	var _blocked: Dictionary = {}
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if not LegacyBlocksCell(_obj):
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _anchor.x < 0:
			continue
		var _type := str(_obj.get("type", ""))
		var _shape := SHAPE_SCRIPT.ShapeOf(shapes, SHAPE_SCRIPT.KeyOf(_obj))
		if _shape.is_empty() and (_type == "mountain" or _type == "rock"):
			continue
		var _offsets: Array = _footprints.get(_anchor, []) if not _shape.is_empty() else []
		if _offsets.is_empty():
			_offsets = [Vector2i.ZERO]
		for _rawOff in _offsets:
			var _cell: Vector2i = _anchor + (_rawOff as Vector2i)
			if WORLD_LOGIC.InBounds(_cell, w, h):
				_blocked[_cell] = true
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _shape := SHAPE_SCRIPT.ShapeOf(shapes, SHAPE_SCRIPT.KeyOf(_obj))
		if not SHAPE_SCRIPT.HasPassage(_shape):
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _anchor.x < 0:
			continue
		var _ownBlocked: Dictionary = {}
		for _rawOwn in SHAPE_SCRIPT.BlockedOf(_shape):
			_ownBlocked[_rawOwn] = true
		var _walkOffsets: Array = SHAPE_SCRIPT.PassageOf(_shape)
		for _rawPoint in [SHAPE_SCRIPT.PointOf(_shape), SHAPE_SCRIPT.ClickPointOf(_shape)]:
			if _rawPoint is Vector2:
				var _pointCell: Vector2i = SHAPE_SCRIPT.PointCell(_rawPoint)
				if _ownBlocked.has(_pointCell) or _walkOffsets.has(_pointCell):
					continue
				_walkOffsets.append(_pointCell)
		for _rawOff in _walkOffsets:
			var _cell: Vector2i = _anchor + (_rawOff as Vector2i)
			if not WORLD_LOGIC.InBounds(_cell, w, h):
				continue
			if _blocked.has(_cell):
				continue
			var _terrain := WORLD_LOGIC.TerrainAt(map, _cell)
			if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.LAVA:
				continue
			grid.set_point_solid(_cell, false)


func LegacyBlocksCell(obj: Dictionary) -> bool:
	var _objectType := str(obj.get("type", ""))
	if _objectType == "prop":
		if ADVENTURE_MODEL_DEFINE.GATE_PASSABLE_PROPS.has(str(obj.get("variant", ""))) \
				and LegacyManualBlocked(obj).is_empty():
			return false
		return bool(obj.get("block", false))
	if _objectType == "resource" or _objectType == "chest":
		return not LegacyManualBlocked(obj).is_empty()
	return _objectType == "mountain" or _objectType == "rock" or _objectType == "town" \
		or _objectType == "mine" or _objectType == "monster"


func LegacyHasManualShape(obj: Dictionary) -> bool:
	if shapes.is_empty():
		return false
	var _shape := SHAPE_SCRIPT.ShapeOf(shapes, SHAPE_SCRIPT.KeyOf(obj))
	return SHAPE_SCRIPT.HasBlocked(_shape)


func LegacyManualBlocked(obj: Dictionary) -> Array:
	if shapes.is_empty():
		return []
	var _key := SHAPE_SCRIPT.KeyOf(obj)
	if not SHAPE_SCRIPT.HasShape(shapes, _key):
		return []
	return SHAPE_SCRIPT.BlockedOf(SHAPE_SCRIPT.ShapeOf(shapes, _key))


## ---- 装配 / 工具 ----

func TinyMap() -> Dictionary:
	var _w := 12
	var _h := 12
	var _tiles: Array = []
	for _y in range(_h):
		var _row: Array = []
		for _x in range(_w):
			_row.append(ADVENTURE_MODEL_DEFINE.GRASS)
		_tiles.append(_row)
	var _objects: Array = [
		{"id": "tinyRock", "type": "rock", "variant": "one", "x": 3, "y": 3},
		{"id": "tinyWolf", "type": "monster", "enemyId": "白泽", "level": 1, "x": 5, "y": 5},
	]
	return {
		"width": _w, "height": _h, "tiles": _tiles, "objects": _objects,
		"starts": [{"owner": "blue", "hero": {"x": 2, "y": 2}}],
	}


func MakeSim(map: Dictionary, w: int, h: int) -> Variant:
	var _sim: Variant = SIM_SCRIPT.new()
	_sim.Setup({"seed": RUN_SEED, "map": map, "dayMinutes": 4, "nightMinutes": 2}, {})
	_sim.AttachWorld(map, w, h)
	_sim.SetInteractShapes(shapes)
	return _sim


func BuildGrid(sim: Variant, map: Dictionary, w: int, h: int) -> Dictionary:
	sim.GridBuildBegin(map, w, h, SHALLOW_MAX)
	var _info: Dictionary = sim.GridBuildStep(2000)
	var _guard := 0
	while not bool(_info.get("done", false)) and _guard < 20000:
		_info = sim.GridBuildStep(2000)
		_guard += 1
	if _guard >= 20000:
		return {"done": false}
	return _info


## 确定性 footprint 表：有手画形状的用 blocked+passage；山石/城镇/矿洞无形状时给三格。
func SeedFootprints(store: Variant) -> void:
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


func CollectEvents(sim: Variant) -> Array:
	var _events: Array = []
	sim.EventsOut.connect(func(list: Array) -> void:
		for _raw in list:
			if _raw is Dictionary and not str((_raw as Dictionary).get("kind", "")).is_empty():
				_events.append(str((_raw as Dictionary).get("kind", ""))))
	return _events


func EventsEqual(actual: Array, expected: Array) -> bool:
	return Canon(actual) == Canon(expected)


func GridSignature(grid: AStarGrid2D, w: int, h: int) -> Dictionary:
	var _solids: Array = []
	var _weights: Array = []
	for _y in range(h):
		for _x in range(w):
			var _cell := Vector2i(_x, _y)
			if grid.is_point_solid(_cell):
				_solids.append("%d,%d" % [_x, _y])
			var _scale := grid.get_point_weight_scale(_cell)
			if not is_equal_approx(_scale, 1.0):
				_weights.append("%d,%d=%.2f" % [_x, _y, _scale])
	return {
		"solidCount": _solids.size(),
		"solidDigest": Digest(_solids),
		"weightDigest": Digest(_weights),
	}


func FreeCell(sim: Variant, map: Dictionary, from: Vector2i, farFromShapes: bool,
		avoid: Array = []) -> Vector2i:
	var _w := int(map.get("width", 0))
	var _h := int(map.get("height", 0))
	var _store = sim.Store()
	var _grid: AStarGrid2D = sim.Grid()
	for _r in range(1, 48):
		for _dy in range(-_r, _r + 1):
			for _dx in range(-_r, _r + 1):
				if maxi(absi(_dx), absi(_dy)) != _r:
					continue
				var _cell := from + Vector2i(_dx, _dy)
				if not WORLD_LOGIC.InBounds(_cell, _w, _h) or _cell == from or avoid.has(_cell):
					continue
				if _store.Has(_cell) or _store.HasFootprint(_cell):
					continue
				if _grid != null and _grid.is_point_solid(_cell):
					continue
				var _terrain := WORLD_LOGIC.TerrainAt(map, _cell)
				if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.LAVA \
						or _terrain == ADVENTURE_MODEL_DEFINE.FOREST:
					continue
				if farFromShapes and InAnyInteractArea(_cell, true, _store):
					continue
				return _cell
	return Vector2i(-1, -1)


func InAnyInteractArea(cell: Vector2i, includePassage: bool, store: Variant) -> bool:
	if shapes.is_empty():
		return false
	for _raw in store.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _shape := SHAPE_SCRIPT.ShapeOf(shapes, SHAPE_SCRIPT.KeyOf(_obj))
		if _shape.is_empty():
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _anchor.x < 0:
			continue
		for _rawOff in SHAPE_SCRIPT.BlockedOf(_shape):
			if _anchor + (_rawOff as Vector2i) == cell:
				return true
		if not includePassage:
			continue
		for _rawOff in SHAPE_SCRIPT.PassageOf(_shape):
			if _anchor + (_rawOff as Vector2i) == cell:
				return true
	return false


func FindObjectCell(sim: Variant, id: String) -> Vector2i:
	for _raw in sim.Store().All():
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == id:
			var _obj: Dictionary = _raw
			return Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
	return Vector2i(-1, -1)


func StorePositions(store: Variant) -> Array:
	var _out: Array = []
	for _raw in store.All():
		if _raw is Dictionary:
			var _obj: Dictionary = _raw
			_out.append("%s:%d,%d" % [str(_obj.get("id", "")), int(_obj.get("x", -1)),
				int(_obj.get("y", -1))])
	_out.sort()
	return _out


func CellFrom(raw: Variant) -> Vector2i:
	if raw is Vector2i:
		return raw
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
	return Vector2i(-1, -1)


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