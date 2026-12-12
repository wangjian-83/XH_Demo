extends Node

## 临时诊断探针（B11 回归排查）：真起一个 world_view，装载后核对
## ① 怪 AI 是否建脑、是否挪格；② 建筑是否封格、立绘 token 是否存在。
## 走 tests/ 场景 → world_snapshot 自动禁用，不读不写玩家跑局快照。

const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")

var view: Node = null


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(2)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < _deadline:
		var _loadedValue: Variant = view.get("loaded")
		if _loadedValue != null and bool(_loadedValue):
			break
		await get_tree().process_frame
	var _loadedValue2: Variant = view.get("loaded")
	if _loadedValue2 == null or not bool(_loadedValue2):
		print("PROBE world load timeout")
		get_tree().quit(2)
		return
	await get_tree().create_timer(1.0).timeout
	ProbeAll()
	await get_tree().create_timer(5.0).timeout
	ProbeMotion()
	print("PROBE DONE")
	get_tree().quit(0)


func ProbeAll() -> void:
	var _heroView = view.get("HeroView")
	print("PROBE hero_token=", _heroView.HeroToken if _heroView != null else "no hero_view",
		" map_root=", view.get("MapRoot"), " map_clip=", view.get("MapClip"))
	var _loader = view.get("loader")
	var _sim = _loader.get("sim")
	var _store = _loader.get("ObjectStore")
	var _stream = _loader.get("ObjectStream")
	var _grid = _sim.Grid() if _sim != null else null
	print("PROBE sim=", _sim != null, " store=", _store != null, " grid=", _grid != null,
		" grid_ready=", _sim.get("gridReady") if _sim != null else "?",
		" grid_stage=", _sim.get("gridStage") if _sim != null else "?",
		" gate_pairs=", (_sim.GatePairs() as Array).size() if _sim != null else -1)
	if _sim != null:
		print("PROBE ledger=", _sim.Ledger() != null,
			" brains=", _sim.MonsterBrains().size(),
			" scheduler=", _sim.MonsterScheduler() != null)
		if _sim.Ledger() != null:
			print("PROBE ledger alive=", _sim.Ledger().AliveCount(), " total=", _sim.Ledger().Total())
	# 英雄格
	var _heroCell: Vector2i = view.call("HeroCellNow")
	print("PROBE hero_cell=", _heroCell)
	CaptureMotion()
	# 建筑封格核对：抓前 8 栋城内建筑
	var _shapes: Dictionary = _loader.get("interactShapes")
	var _checked := 0
	for _raw in _store.All():
		if _checked >= 8:
			break
		var _o: Dictionary = _raw
		if str(_o.get("type", "")) != "prop":
			continue
		var _variant := str(_o.get("variant", ""))
		if not MODEL_DEFINE.CITY_BUILDINGS.has(_variant):
			continue
		_checked += 1
		var _anchor := Vector2i(int(_o.get("x", -1)), int(_o.get("y", -1)))
		var _key := INTERACT_SHAPES.KeyOf(_o)
		var _shape: Dictionary = INTERACT_SHAPES.ShapeOf(_shapes, _key)
		var _blocked: Array = INTERACT_SHAPES.BlockedOf(_shape)
		var _solid := 0
		for _rawOff in _blocked:
			var _cell := _anchor + (_rawOff as Vector2i)
			var _walkable := bool(view.call("InteractionCellWalkable", _cell))
			if not _walkable:
				_solid += 1
		# 立绘 token
		var _tokens: Array = []
		if _stream != null:
			_tokens = _stream.CellTokens().get(_anchor, [])
		var _tokenKinds: Array = []
		for _rawT in _tokens:
			var _t = _rawT
			if _t != null and is_instance_valid(_t):
				_tokenKinds.append(str(_t.get_meta("poolKey", "")))
		print("PROBE building %s@(%d,%d) blocked=%d solid=%d tokens=%s" % [
			_variant, _anchor.x, _anchor.y, _blocked.size(), _solid, str(_tokenKinds)])
	# 怪样本
	if _sim != null:
		var _brains: Dictionary = _sim.MonsterBrains()
		var _count := 0
		for _id in _brains:
			if _count >= 6:
				break
			_count += 1
			var _b = _brains[_id]
			print("PROBE brain id=%s cell=%s state=%s kind=%s moving=%s" % [
				str(_id), str(_b._cell()), _b.state(), _b.kind(), str(_b.IsMoving())])
		if _brains.is_empty():
			print("PROBE brains EMPTY")


func ProbeMotion() -> void:
	var _loader = view.get("loader")
	var _sim = _loader.get("sim")
	if _sim == null:
		return
	var _brains: Dictionary = _sim.MonsterBrains()
	var _keys: Array = motionSnapshot._keys()
	var _moved := 0
	var _still := 0
	var _missing := 0
	for _rawId in _keys:
		var _id := str(_rawId)
		if not _brains.has(_id):
			_missing += 1
			continue
		var _cell: Vector2i = _brains[_id]._cell()
		var _before: Vector2i = motionSnapshot[_rawId]
		if _cell != _before:
			_moved += 1
		else:
			_still += 1
	print("PROBE motion window=5s brains=%d moved=%d still=%d missing=%d" % [
		_keys.size(), _moved, _still, _missing])
	var _shown := 0
	for _rawId in _keys:
		if _shown >= 8:
			break
		var _id := str(_rawId)
		if not _brains.has(_id):
			continue
		_shown += 1
		print("PROBE motion %s %s -> %s state=%s kind=%s" % [_id,
			str(motionSnapshot[_rawId]), str(_brains[_id]._cell()),
			_brains[_id].state(), _brains[_id].kind()])


var motionSnapshot: Dictionary = {}


func CaptureMotion() -> void:
	var _loader = view.get("loader")
	var _sim = _loader.get("sim")
	if _sim == null:
		return
	var _brains: Dictionary = _sim.MonsterBrains()
	motionSnapshot.clear()
	for _id in _brains:
		motionSnapshot[str(_id)] = _brains[_id].cell()
