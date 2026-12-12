extends Node

## 山脉/挖掘点运行时探针（只读）：进真实世界后统计山脉对象与 token、挖掘账本与光晕。
## 运行：Godot --headless --path <项目> res://tests/MountainDigProbe.tscn --quit-after 8000

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const FRAME_LIMIT := 40000

var view: Control = null
var frames := 0
var started := false
var passCount := 0
var fail := 0


func _ready() -> void:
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


func Run() -> void:
	await get_tree().process_frame
	var _map: Dictionary = view.get("loader").get("map")
	var _objects: Array = _map.get("objects", [])

	# 山脉 token：先把主角传送到一片山脉旁，等流式铺开再统计。
	var _mountains: Array = []
	for _raw in _objects:
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "mountain":
			_mountains.append(_raw)
	Check(not _mountains.is_empty(), "地图数据里有山脉（%d）" % _mountains.size())

	var _anchor: Dictionary = DenseMountainAnchor(_mountains)
	Check(not _anchor.is_empty(), "找到山脉密集点 %s" % str(_anchor.get("cell", "")))
	var _streamMod = view.get("loader").get("objectStream")
	if not _anchor.is_empty():
		var _target: Vector2i = _anchor["cell"]
		view.get("inputView").call("TeleportHero", _target)
		await WaitStream()
		var _nearMountainTokens := 0
		var _specs: Dictionary = {}
		if _streamMod != null:
			var _rawSpecs: Variant = _streamMod.get("objectSpecs")
			if _rawSpecs is Dictionary:
				_specs = _rawSpecs
		for _cell in _specs.keys():
			var _spec: Dictionary = _specs[_cell]
			if str(_spec.get("type", "")) == "mountain" and _spec.get("texture") != null:
				_nearMountainTokens += 1
		Check(_nearMountainTokens > 0, "传送后山脉规格与贴图已建（%d）" % _nearMountainTokens)

	# 山脉对象是否都进了物件仓库（仓库里没有 = 装载阶段被剔除）。
	var _store = view.get("loader").get("objectStore")
	var _inStore := 0
	if _store != null:
		for _raw in _store.All():
			if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "mountain":
				_inStore += 1
	Check(_inStore > 0, "山脉进了物件仓库（%d）" % _inStore)

	# 山脉 token：进视野后对象池挂出来的节点（token 挂在 grp_<type> 容器里）。
	var _objectsLayer: Node2D = view.get("ObjectsLayer")
	var _tokenMountains := 0
	var _tokenTotal := 0
	if _objectsLayer != null and _streamMod != null and _streamMod.has_method("OrderChildren"):
		_tokenTotal = (_streamMod.call("OrderChildren") as Array).size()
		for _group in _objectsLayer.get_children():
			if str(_group.name) == "grp_mountain":
				_tokenMountains = (_group as Node).get_child_count()

	# 规格里贴图是否为空（贴图缺失就画不出来）。
	var _specBad := 0
	var _specMountain := 0
	var _specs: Dictionary = {}
	if _streamMod != null:
		var _rawSpecs: Variant = _streamMod.get("objectSpecs")
		if _rawSpecs is Dictionary:
			_specs = _rawSpecs
	if not _specs.is_empty():
		for _cell in _specs.keys():
			var _spec: Dictionary = _specs[_cell]
			if str(_spec.get("type", "")) != "mountain":
				continue
			_specMountain += 1
			if _spec.get("texture") == null:
				_specBad += 1
	Check(_specMountain > 0, "山脉规格已建（%d）" % _specMountain)
	Check(_specBad == 0, "山脉规格都有贴图（缺 %d）" % _specBad)
	print("PROBE tokens total=%d mountain=%d" % [_tokenTotal, _tokenMountains])

	# 挖掘账本 + 光晕
	var _sim = view.get("loader").get("_sim")
	var _ledger = _sim.DigLedger() if _sim != null else null
	var _goods: Dictionary = _ledger.GoodsCells() if _ledger != null else {}
	Check(_ledger != null, "挖掘账本存在")
	if _ledger != null:
		Check(not _goods.is_empty(), "有货格已入账（%d）" % _goods.size())
	var _glow = view.get("DigGlow")
	Check(_glow != null, "光晕层存在")
	if _glow != null and not _goods.is_empty():
		Check(not bool(_glow.visible), "未开透视时光晕不可见")
		Check(int(_glow.call("GlowCount")) == 0, "未开透视时没有光晕节点")
		# 直接开一次，确认开着时能建节点（不依赖符箓，仅验证渲染链路）。
		_glow.call("Setup", Vector2(176, 88), int(view.get("loader").get("_mapH")))
		var _sampleCell: Vector2i = _goods.keys()[0]
		_glow.call("SetGoods", GlowCells(_ledger, _sampleCell, 0))
		_glow.call("SetReveal", true)
		Check(int(_glow.call("GlowCount")) == 1, "开透视后只建样本格光晕节点 %d" % int(_glow.call("GlowCount")))
		_glow.call("SetReveal", false)

	# 起点附近（玩家开局实际能看到的范围）有多少山脉和有货格——用户看不到多半是这里为 0。
	var _hero: Vector2i = view.get("heroView").get("_heroCell")
	var _nearMountain := 0
	var _reach := 20
	for _raw in _mountains:
		var _m: Dictionary = _raw
		var _cell := Vector2i(int(_m.get("x", 0)), int(_m.get("y", 0)))
		if absi(_cell.x - _hero.x) <= _reach and absi(_cell.y - _hero.y) <= _reach:
			_nearMountain += 1
	print("PROBE hero=%s near_mountain(±%d)=%d" % [str(_hero), _reach, _nearMountain])
	Check(_nearMountain > 0, "开局附近有山脉（%d）" % _nearMountain)

	if _ledger != null:
		var _nearGoods := 0
		for _cell in _ledger.GoodsCells().keys():
			var _c: Vector2i = _cell
			if absi(_c.x - _hero.x) <= 30 and absi(_c.y - _hero.y) <= 30:
				_nearGoods += 1
		print("PROBE hero=%s near_goods(±30)=%d" % [str(_hero), _nearGoods])

	Finish()


## 山脉最密的一格：按 24×24 邻域统计，取最多的中心点。
func DenseMountainAnchor(mountains: Array) -> Dictionary:
	var _counts: Dictionary = {}
	for _raw in mountains:
		var _m: Dictionary = _raw
		var _cell := Vector2i(int(_m.get("x", 0)), int(_m.get("y", 0)))
		_counts[Vector2i(_cell.x / 24, _cell.y / 24)] = int(_counts.get(Vector2i(_cell.x / 24, _cell.y / 24), 0)) + 1
	var _bestKey := Vector2i(-1, -1)
	var _best := 0
	for _key in _counts.keys():
		if int(_counts[_key]) > _best:
			_best = int(_counts[_key])
			_bestKey = _key
	if _bestKey.x < 0:
		return {}
	return {"cell": _bestKey * 24 + Vector2i(12, 12), "count": _best}


## 等流式任务跑完（换窗差集分帧）。
func WaitStream() -> void:
	var _deadline := Time.get_ticks_msec() + 20000
	var _objectsMod = view.get("loader").get("objectStream")
	while Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
		if _objectsMod != null and not bool(_objectsMod.call("IsStreaming")):
			# 再给两帧让 token 真正挂上
			await get_tree().process_frame
			await get_tree().process_frame
			return


func GlowCells(ledger, center: Vector2i, radius: int) -> Dictionary:
	var _out: Dictionary = {}
	if ledger == null:
		return _out
	for _rawCell in ledger.GoodsWithin(center, radius).keys():
		var _cell: Vector2i = _rawCell
		var _info: Dictionary = ledger.GoodsAt(_cell)
		if not _info.is_empty():
			_out[_cell] = {"type": _info.get("type", ""), "level": _info.get("level", 1),
				"glowColor": _info.get("glowColor", "ffffff")}
	return _out


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("\nRESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
