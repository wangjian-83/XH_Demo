extends Node

## 临时诊断探针（B11）：走真实「跑局快照恢复」路径起 world_view，核对
## ① 城镇范围内怪；② 城内建筑封格/立绘；③ 活跃窗怪是否移动。
## 运行前 world.bin 已备份；本探针退出后由外层脚本按字节还原。

const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")

var view: Node = null
var motionSnapshot: Dictionary = {}
var townCell := Vector2i(41, 41)


func _ready() -> void:
	call_deferred("Run")


func CellAny(raw: Variant) -> Vector2i:
	if raw is Vector2i:
		return raw
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
	if raw is Dictionary:
		return Vector2i(int((raw as Dictionary).get("x", -1)), int((raw as Dictionary).get("y", -1)))
	if raw is String:
		var _text := (raw as String).strip_edges().trim_prefix("(").trim_suffix(")")
		var _parts := _text.split(",")
		if _parts.size() == 2:
			return Vector2i(int(_parts[0].strip_edges()), int(_parts[1].strip_edges()))
	return Vector2i(-1, -1)


func TownRect(town: Dictionary) -> Rect2i:
	var _margin := 3
	var _cell := Vector2i(int(town.get("x", -1)), int(town.get("y", -1)))
	var _mn := _cell
	var _mx := _cell
	var _cluster: Variant = town.get("cluster", [])
	if _cluster is Array:
		for _rawCell in (_cluster as Array):
			var _c := CellAny(_rawCell)
			if _c.x >= 0:
				_mn.x = mini(_mn.x, _c.x)
				_mn.y = mini(_mn.y, _c.y)
				_mx.x = maxi(_mx.x, _c.x)
				_mx.y = maxi(_mx.y, _c.y)
	var _gate := CellAny(town.get("gate", null))
	if _gate.x >= 0:
		_mn.x = mini(_mn.x, _gate.x)
		_mn.y = mini(_mn.y, _gate.y)
		_mx.x = maxi(_mx.x, _gate.x)
		_mx.y = maxi(_mx.y, _gate.y)
	return Rect2i(_mn - Vector2i(_margin, _margin),
		Vector2i(_mx.x - _mn.x + 1 + _margin * 2, _mx.y - _mn.y + 1 + _margin * 2))


func Run() -> void:
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(2)
		return
	# 快照 uid 绑定：不登录的探针必须冒充本账号，否则 take() 会把快照当串号清掉。
	if Kernel.Account != null:
		Kernel.Account.uid = 1000000000001
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 180000
	while Time.get_ticks_msec() < _deadline:
		var _v: Variant = view.get("loaded")
		if _v != null and bool(_v):
			break
		await get_tree().process_frame
	var _v2: Variant = view.get("loaded")
	if _v2 == null or not bool(_v2):
		print("PROBE load timeout")
		get_tree().quit(2)
		return
	var _snapMod = view.get("snapshot")
	# 城锚点从地图数据里动态取（随机图不能写死）
	var _map0: Dictionary = view.get("loader").get("map")
	for _rawTown in (_map0.get("objects", []) as Array):
		if _rawTown is Dictionary and str((_rawTown as Dictionary).get("type", "")) == "town":
			townCell = Vector2i(int((_rawTown as Dictionary).get("x", -1)),
				int((_rawTown as Dictionary).get("y", -1)))
			break
	print("PROBE restored=", _snapMod.IsRestored() if _snapMod != null else "?"
		, " hero=", str(view.call("HeroCellNow")), " town=", townCell,
		" map_size=", str(view.get("loader").get("mapW")), "x", str(view.get("loader").get("mapH")))
	await get_tree().create_timer(1.0).timeout
	DumpState()
	CaptureMotion()
	await get_tree().create_timer(5.0).timeout
	MotionReport()
	# 出生点周围扫描：实心但既不是深水也没有任何立绘覆盖的格（“有障碍没立绘”）
	ScanInvisibleSolids()
	# 传送到测试组村庄：检查组建筑立绘/封格
	await Teleport(Vector2i(122, 303))
	await get_tree().create_timer(3.0).timeout
	DumpGroupArea()
	# 传送到精英怪组：检查 4 只是否移动（先等活跃窗按 0.5s 节拍重建再采样）
	await Teleport(Vector2i(456, 509))
	await get_tree().create_timer(1.5).timeout
	var _simNow = view.get("loader").get("sim")
	var _eliteBrains: Dictionary = _simNow.MonsterBrains()
	for _id in _eliteBrains:
		var _b = _eliteBrains[_id]
		var _c: Vector2i = _b.cell()
		if maxi(absi(_c.x - 456), absi(_c.y - 509)) <= 12:
			print("PROBE elite brain id=%s cell=%s state=%s kind=%s" % [str(_id), str(_c), _b.State(), _b.Kind()])
	CaptureMotion()
	await get_tree().create_timer(6.0).timeout
	print("PROBE elite window:")
	MotionReport()
	print("PROBE DONE")
	get_tree().quit(0)


func ScanInvisibleSolids() -> void:
	var _loader = view.get("loader")
	var _sim = _loader.get("sim")
	var _store = _loader.get("objectStore")
	var _stream = _loader.get("objectStream")
	var _covered: Dictionary = _stream.CoverAnchors()
	var _hero: Vector2i = view.call("HeroCellNow")
	var _invisible: Array = []
	var _solidTotal := 0
	for _dy in range(-40, 41):
		for _dx in range(-40, 41):
			var _cell := _hero + Vector2i(_dx, _dy)
			if _cell.x < 0 or _cell.y < 0 or _cell.x >= 1024 or _cell.y >= 1024:
				continue
			if not _sim.grid().is_point_solid(_cell):
				continue
			_solidTotal += 1
			if _covered.has(_cell):
				continue
			if _store.has(_cell):
				continue
			# 山石锚点格（anchor 自身在 covered 里；已覆盖）。剩下的就是可疑格。
			if _invisible.size() < 25:
				_invisible.append(str(_cell))
	print("PROBE invisible_solid around hero solid=%d uncovered=%d %s" % [
		_solidTotal, _invisible.size(), str(_invisible)])


func Teleport(cell: Vector2i) -> void:
	var _sim = view.get("loader").get("sim")
	var _reply: Dictionary = _sim.ApplyCommand({"kind": "heroTeleport", "cell": [cell.x, cell.y]})
	print("PROBE teleport ", cell, " -> ", str(_reply.get("ok", false)))


func DumpGroupArea() -> void:
	var _loader = view.get("loader")
	var _store = _loader.get("objectStore")
	var _stream = _loader.get("objectStream")
	var _shapes: Dictionary = _loader.get("interactShapes")
	var _shown := 0
	for _raw in _store.all():
		if not (_raw is Dictionary):
			continue
		var _o: Dictionary = _raw
		var _gid := str(_o.get("group", ""))
		if _gid != "grp_test_npc" and _gid != "grp_ai_test3":
			continue
		if str(_o.get("type", "")) != "prop":
			continue
		_shown += 1
		var _anchor := Vector2i(int(_o.get("x", -1)), int(_o.get("y", -1)))
		var _key := INTERACT_SHAPES.KeyOf(_o)
		var _shape: Dictionary = INTERACT_SHAPES.ShapeOf(_shapes, _key)
		var _blocked: Array = INTERACT_SHAPES.BlockedOf(_shape)
		var _solid := 0
		for _rawOff in _blocked:
			if not bool(view.call("InteractionCellWalkable", _anchor + (_rawOff as Vector2i))):
				_solid += 1
		print("PROBE grp bld %s %s@(%d,%d) blocked=%d solid=%d fp=%d tokens=%s" % [
			_gid, str(_o.get("variant", "")), _anchor.x, _anchor.y, _blocked.size(), _solid,
			(_store.FootprintAt(_anchor) as Array).size(), str(CellTokensStr(_stream, _anchor))])
		if _shown >= 12:
			break


func DumpState() -> void:
	var _loader = view.get("loader")
	var _sim = _loader.get("sim")
	var _store = _loader.get("objectStore")
	var _stream = _loader.get("objectStream")
	print("PROBE battle_active=", view.get("battle").get("battleActive"),
		" world_frozen=", view.get("worldFrozen"))
	print("PROBE grid_ready=", _sim.get("gridReady"), " stage=", _sim.get("gridStage"),
		" settlement_cells=", (_loader.get("settlementCells") as Dictionary).size(),
		" map_groups=", (_loader.get("mapGroups") as Array).size())
	print("PROBE ledger alive=", _sim.ledger().AliveCount() if _sim.ledger() != null else -1,
		" brains=", _sim.MonsterBrains().size())
	var _hero := view.call("HeroCellNow")
	# 城镇矩形（快照里的字符串坐标在这里按真实读法算——CellOfAny 认不出，模拟运行时口径）
	var _map: Dictionary = _loader.get("map")
	var _townRects: Array = []
	for _raw in (_map.get("objects", []) as Array):
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "town":
			_townRects.append(TownRect(_raw))
	print("PROBE town_rects=", _townRects)
	# 城镇内怪（用真解析口径与运行口径各算一遍）
	var _engineInside := 0
	var _realInside := 0
	for _raw in _store.all():
		var _o: Dictionary = _raw
		if str(_o.get("type", "")) != "monster":
			continue
		var _cell := Vector2i(int(_o.get("x", -1)), int(_o.get("y", -1)))
		for _r in _townRects:
			if (_r as Rect2i).has_point(_cell):
				_realInside += 1
				break
		for _r2 in GEN.SettlementRects(_map, _loader.get("mapGroups"), _loader.get("interactShapes")):
			if (_r2 as Rect2i).has_point(_cell):
				_engineInside += 1
				break
	print("PROBE monsters_inside_town real_parse=%d engine_parse=%d" % [_realInside, _engineInside])
	# 他出生城附近的建筑：封格 + 立绘
	var _shapes: Dictionary = _loader.get("interactShapes")
	var _shown := 0
	for _raw in _store.all():
		if _shown >= 10:
			break
		var _o: Dictionary = _raw
		if str(_o.get("type", "")) != "prop":
			continue
		var _variant := str(_o.get("variant", ""))
		if not MODEL_DEFINE.CITY_BUILDINGS.has(_variant):
			continue
		var _anchor := Vector2i(int(_o.get("x", -1)), int(_o.get("y", -1)))
		if maxi(absi(_anchor.x - townCell.x), absi(_anchor.y - townCell.y)) > 30:
			continue
		_shown += 1
		var _key := INTERACT_SHAPES.KeyOf(_o)
		var _shape: Dictionary = INTERACT_SHAPES.ShapeOf(_shapes, _key)
		var _blocked: Array = INTERACT_SHAPES.BlockedOf(_shape)
		var _solid := 0
		for _rawOff in _blocked:
			if not bool(view.call("InteractionCellWalkable", _anchor + (_rawOff as Vector2i))):
				_solid += 1
		var _tokens: Array = []
		if _stream != null:
			_tokens = _stream.CellTokens().get(_anchor, [])
		var _tokenKinds: Array = []
		for _rawT in _tokens:
			if _rawT != null and is_instance_valid(_rawT):
				_tokenKinds.append(str(_rawT.get_meta("poolKey", "")))
		var _footprint: Array = _store.FootprintAt(_anchor)
		print("PROBE bld %s@(%d,%d) blocked=%d solid=%d fp=%d tokens=%s" % [
			_variant, _anchor.x, _anchor.y, _blocked.size(), _solid, _footprint.size(), str(_tokenKinds)])
	# 城本体：按 town:blue 手画红格逐格核对（锚点格不在红格里，是城堡门口广场）
	var _townShape: Dictionary = INTERACT_SHAPES.ShapeOf(_shapes, "town:blue")
	var _townBlocked: Array = INTERACT_SHAPES.BlockedOf(_townShape)
	var _townSolid := 0
	for _rawOff in _townBlocked:
		if not bool(view.call("InteractionCellWalkable", townCell + (_rawOff as Vector2i))):
			_townSolid += 1
	print("PROBE castle blocked=%d solid=%d tokens=%s gate_walkable=%s" % [
		_townBlocked.size(), _townSolid, str(CellTokensStr(_stream, townCell)),
		str(bool(view.call("InteractionCellWalkable", Vector2i(42, 46))))])
	# 怪样本
	var _brains: Dictionary = _sim.MonsterBrains()
	var _n := 0
	for _id in _brains:
		if _n >= 8:
			break
		_n += 1
		var _b = _brains[_id]
		print("PROBE brain id=%s cell=%s state=%s kind=%s" % [str(_id), str(_b.Cell()), _b.State(), _b.Kind()])


func CellTokensStr(stream, cell: Vector2i) -> Array:
	if stream == null:
		return []
	var _out: Array = []
	for _rawT in stream.CellTokens().get(cell, []):
		if _rawT != null and is_instance_valid(_rawT):
			_out.append(str(_rawT.get_meta("poolKey", "")))
	return _out


func CaptureMotion() -> void:
	var _sim = view.get("loader").get("sim")
	motionSnapshot.clear()
	var _brains: Dictionary = _sim.MonsterBrains()
	for _id in _brains:
		motionSnapshot[str(_id)] = _brains[_id].cell()


func MotionReport() -> void:
	var _sim = view.get("loader").get("sim")
	var _brains: Dictionary = _sim.MonsterBrains()
	var _moved := 0
	var _still := 0
	for _rawId in motionSnapshot.keys():
		var _id := str(_rawId)
		if not _brains.has(_id):
			continue
		if _brains[_id].cell() != motionSnapshot[_rawId]:
			_moved += 1
		else:
			_still += 1
	print("PROBE motion brains=%d moved=%d still=%d battle_active=%s frozen=%s" % [
		motionSnapshot.size(), _moved, _still, str(view.get("battle").get("battleActive")),
		str(view.get("worldFrozen"))])
	var _shown := 0
	for _rawId in motionSnapshot.keys():
		if _shown >= 8:
			break
		var _id := str(_rawId)
		if not _brains.has(_id):
			continue
		_shown += 1
		print("PROBE motion %s %s -> %s state=%s kind=%s" % [_id, str(motionSnapshot[_rawId]),
			str(_brains[_id].cell()), _brains[_id].state(), _brains[_id].kind()])
