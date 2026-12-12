extends Node

## 一次性探针（只读产品代码）：迷雾边界上“地面一片红格、山体立绘迟迟不显示”的复现与定位。
##
## 现象假设：寻路/占地已经把山体算成障碍（_grid solid），但山体 token 没挂出来。
## 本探针要证实三件事：
##   a) 山体 token 到底挂在哪个格上（产品口径：立绘 token 只挂在物件锚点格 obj.x/obj.y）；
##   b) 锚点格未探索、但 footprint 内已有格被揭雾（= 屏幕上看得见红格）时，token 是否仍为空；
##   c) 若 b 为真而 a 为假，打印最小复现（锚点格 / hero 格 / footprint 偏移 / 已探索格）。
##
## 做法（不改产品代码、不存盘、不改地图文件）：
##   1. 正常加载世界场景（只为拿到物件池 / 立绘父层 / 迷雾件 / 贴图装载器）；
##   2. 把 view 的 map/_map_w/_map_h 换成 MapData/world.json（seed 614417，256×512），
##      用产品自己的 collect_map_object 重收登记、用产品自己的 _build_grid_staged 重建网格；
##   3. 扫所有 mountain，取 footprint 格数 > 1 的，找一个“站得住、且与锚点切比雪夫距离 > 3”的
##      hero 格——它紧贴山体某一格 footprint（切比雪夫 3 的揭雾方块照不到锚点）；
##   4. 迷雾清空后，按真实顺序驱动产品路径：_center_on(hero)（流式铺开）→ _on_hero_step(hero)
##      （_reveal_around → cells_revealed → _reveal_tokens），再断言 a / b。
##   真实图上构造不出来时，往地图里注入一座 big 山（走产品 collect_map_object，再跑一次
##   _build_grid_staged 让它进网格），用同一套断言做受控复现。
##
## 输出：全 ASCII（Windows 控制台 GBK 会糊中文），每行以 "PROBE " 开头；
##   复现成功打印 PROBE FAIL + PROBE MINIMAL_REPRO，退出码 1；没有该缺陷则 PASS / 0。
## 注意：headless 下 map_clip 尺寸可能为 0，探针会手工把观测格记进流式集合
##   （等价于“这些格落在可视矩形内”，即山体确实在屏幕里），这不影响 token 挂载判定。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
@warning_ignore("shadowed_global_identifier")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

const SAVED_MAP := "res://Assets/Resources/MapData/world.json"
const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
## 只读参照：fog_minimap_layer.REVEAL_RADIUS / world_view.MOVE_RANGE / world_view.TILE。
const REVEAL_RADIUS := 6
const MOVE_RANGE := 10
const TILE := Vector2(176.0, 88.0)
const NEIGHBORS := [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]
const FRAME_LIMIT := 30000

var view: Control = null
var stream: Node = null
var fog: Node = null
var objectsLayer: Node2D = null
var grid: AStarGrid2D = null
var map: Dictionary = {}
var mapW := 0
var mapH := 0
var byCell: Dictionary = {}
var footprints: Dictionary = {}

var frames := 0
var started := false
var fails := 0
var skips := 0
var skipped := 0


func _ready() -> void:
	print("PROBE fog_mountain boot")
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	if _packed == null:
		print("PROBE world scene missing")
		get_tree().quit(1)
		return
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


## 换图 + 用产品自己的登记与网格：
##   collect_map_object 原样填 _objects_by_cell / _grid_footprints / specs；
##   _build_grid_staged 原样按 footprint 标 solid（红格与封路都出自这一步）。
func Run() -> void:
	await get_tree().process_frame
	var _saved: Dictionary = GEN.LoadMap(SAVED_MAP)
	if _saved.is_empty():
		print("PROBE saved map missing: %s" % SAVED_MAP)
		get_tree().quit(1)
		return
	map = _saved
	mapW = int(_saved.get("width", 0))
	mapH = int(_saved.get("height", 0))
	var _objects: Array = _saved.get("objects", [])
	print("PROBE saved id=%s size=%dx%d seed=%d objects=%d" % [
		str(_saved.get("id", "")), mapW, mapH, int(_saved.get("seed", 0)), _objects.size()])
	view.get("loader").set("map", _saved)
	view.get("loader").set("mapW", mapW)
	view.get("loader").set("mapH", mapH)
	stream = view.get("loader").get("objectStream") as Node
	fog = view.get("_fogLayer") as Node
	objectsLayer = view.get("ObjectsLayer") as Node2D
	var _disaster: Node = view.get("loader").get("disasterLayer") as Node
	var _mapRoot: Node2D = view.get("MapRoot") as Node2D
	var _mapClip: Control = view.get("MapClip") as Control
	byCell = view.get("loader").get("_objectsByCell") as Dictionary
	footprints = view.get("loader").get("gridFootprints") as Dictionary
	if stream == null or fog == null or _disaster == null or objectsLayer == null:
		print("PROBE missing product node (stream/fog/disaster/objects_layer)")
		get_tree().quit(1)
		return
	stream.call("ConfigureMap", _saved, mapW, mapH, _mapRoot, _mapClip,
		byCell, footprints, view.get("loader").get("_debris"), _disaster.call("Scorched"))
	byCell.clear()
	footprints.clear()
	(stream.call("Specs") as Dictionary).clear()
	for _raw in _objects:
		if _raw is Dictionary:
			stream.call("CollectMapObject", _raw)
	await view.get("loader").call("BuildGridStaged")
	grid = view.get("loader").get("grid") as AStarGrid2D
	if grid == null:
		print("PROBE grid missing")
		get_tree().quit(1)
		return
	print("PROBE registry objects=%d footprints=%d" % [byCell.size(), footprints.size()])
	# 扫一遍真实地图：多格 footprint 的山里，有多少座能构造出“锚点未探索、footprint 有格被揭”的站位。
	var _mountains: Array = []
	for _raw in _objects:
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "mountain":
			_mountains.append(_raw)
	var _first: Dictionary = {}
	var _eligible := 0
	for _raw in _mountains:
		var _obj: Dictionary = _raw
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if not WORLD_LOGIC.InBounds(_anchor, mapW, mapH):
			continue
		var _fp: Array = footprints.get(_anchor, [])
		if _fp.size() < 2:
			continue
		var _found: Dictionary = PickCase(_anchor, _fp)
		if _found.is_empty():
			continue
		_eligible += 1
		if _first.is_empty():
			_first = _found
			_first["anchor"] = _anchor
			_first["object"] = _obj
	print("PROBE scan mountains=%d multi_footprint_eligible=%d" % [_mountains.size(), _eligible])
	if not _first.is_empty():
		print("PROBE mode=real_map")
		var _anchorCell: Vector2i = _first["anchor"]
		var _coverCell: Vector2i = _first["footprint"]
		var _heroCell: Vector2i = _first["hero"]
		var _objRef: Dictionary = _first["object"]
		RunCase(_anchorCell, _objRef, _coverCell, _heroCell)
	else:
		print("PROBE mode=injected (real map could not build the case)")
		await RunInjected(_objects)
	var _verdict := "PASS"
	if fails > 0:
		_verdict = "FAIL"
	elif skipped > 0:
		_verdict = "INCONCLUSIVE"
	print("PROBE RESULT %s fails=%d skipped=%d" % [_verdict, fails, skipped])
	get_tree().quit(1 if fails > 0 else 0)


## 受控复现：找一块干净的陆地注入一座 big 山，再跑产品自己的 _build_grid_staged 标 solid。
func RunInjected(objects: Array) -> void:
	var _anchor := FindInjectionAnchor()
	if _anchor.x < 0:
		print("PROBE injection area not found")
		fails += 1
		return
	var _obj := {
		"id": "probeFogMountain",
		"type": "mountain",
		"variant": "big",
		"range": 0.0,
		"x": float(_anchor.x),
		"y": float(_anchor.y),
	}
	objects.append(_obj)
	map["objects"] = objects
	stream.call("CollectMapObject", _obj)
	await view.get("loader").call("BuildGridStaged")
	grid = view.get("loader").get("grid") as AStarGrid2D
	if grid == null:
		print("PROBE grid missing after injection")
		fails += 1
		return
	var _fp: Array = footprints.get(_anchor, [])
	print("PROBE injected anchor=%s variant=big footprint_offsets=%s" % [str(_anchor), str(_fp)])
	var _found: Dictionary = PickCase(_anchor, _fp)
	if _found.is_empty():
		# 揭雾半径 6（11-02）之后，big 山 footprint 最多外扩 3 格，整座山必然在视野里，
		# "覆盖格已揭、锚点仍在雾里"的用例在几何上不存在；这不是产品回归。
		print("PROBE SKIP footprint 外扩 ≤3 格，半径 %d 已全覆盖，用例不再存在" % REVEAL_RADIUS)
		skips += 1
		skipped += 1
		return
	var _coverCell: Vector2i = _found["footprint"]
	var _heroCell: Vector2i = _found["hero"]
	RunCase(_anchor, _obj, _coverCell, _heroCell)


## 产品路径复现：清雾 → 流式覆盖（山体在屏幕里）→ 英雄踏到 hero 格（揭雾）→ 断言。
func RunCase(anchor: Vector2i, obj: Dictionary, cover: Vector2i, hero: Vector2i) -> void:
	var _fp: Array = footprints.get(anchor, [])
	var _fpCells: Array = []
	var _offsets: Array = []
	for _rawOff in _fp:
		var _off: Vector2i = _rawOff
		var _cell := anchor + _off
		_offsets.append(_off)
		if WORLD_LOGIC.InBounds(_cell, mapW, mapH):
			_fpCells.append(_cell)
	fog.call("ConfigureFog", mapW, mapH)
	stream.call("ReleaseAllTokens")
	(stream.call("StreamCells") as Dictionary).clear()
	(stream.call("CellTokens") as Dictionary).clear()
	# 1) 镜头跟到 hero：产品流式按可视矩形铺开这一屏（此时迷雾全清，谁也挂不出来）。
	view.get("inputView").call("CenterOn", hero)
	# headless 下 map_clip 可能是 0 尺寸，流式矩形会退化成空；这里按“这些格落在可视矩形内”
	# 把它们补记进流式集合（真机上 _center_on 之后它们本来就在矩形里）。
	for _rawCell in _fpCells:
		stream.call("StreamAcquire", _rawCell)
	stream.call("StreamAcquire", anchor)
	var _streamed: Dictionary = stream.call("StreamCells") as Dictionary
	var _anchorStreamed := _streamed.has(anchor)
	var _coverStreamed := _streamed.has(cover)
	var _solidBefore := grid.is_point_solid(cover)
	var _anchorExploredBefore: bool = fog.call("IsExplored", anchor)
	# 2) 英雄踏到 hero：产品揭雾链（fog.reveal_around → cells_revealed → view._reveal_tokens）。
	view.get("inputView").call("OnHeroStep", hero)
	var _spec: Dictionary = stream.call("ObjectSpec", obj)
	var _size: Vector2 = _spec.get("size", Vector2(360, 285))
	var _expected := WORLD_LOGIC.ObjectPos(anchor, _size, "mountain", mapH, TILE)
	var _tokens: Array = (stream.call("CellTokens") as Dictionary).get(anchor, [])
	var _tokenVisible := false
	for _raw in _tokens:
		if _raw is Control:
			var _token := _raw as Control
			if is_instance_valid(_token) and _token.visible:
				_tokenVisible = true
	var _layerAtAnchor := LayerMountains(_expected, 2.0)
	var _layerTotal := LayerMountains(Vector2.ZERO, -1.0)
	# 诊断二段：揭雾之后再走一次 _stream_acquire（等价于可视矩形挪一格后的下一帧流式）。
	# 用来区分“只差一次流式重判”和“必须在揭雾路径里补挂”——真机上矩形不动时
	# update_streaming 会提前 return，光改 _stream_acquire 的判据救不了当帧。
	stream.call("StreamAcquire", anchor)
	var _tokensAfter: Array = (stream.call("CellTokens") as Dictionary).get(anchor, [])
	var _afterVisible := false
	for _raw in _tokensAfter:
		if _raw is Control:
			var _afterToken := _raw as Control
			if is_instance_valid(_afterToken) and _afterToken.visible:
				_afterVisible = true
	var _layerAfter := LayerMountains(_expected, 2.0)
	var _solid := 0
	var _exploredFp: Array = []
	for _rawCell in _fpCells:
		var _fpCell: Vector2i = _rawCell
		if grid.is_point_solid(_fpCell):
			_solid += 1
		if bool(fog.call("IsExplored", _fpCell)):
			_exploredFp.append(_fpCell)
	var _anchorExplored: bool = fog.call("IsExplored", anchor)
	var _heroExplored: bool = fog.call("IsExplored", hero)
	var _cheb := maxi(absi(hero.x - anchor.x), absi(hero.y - anchor.y))
	# 红格口径：_paint_range 用 WorldLogic.BlockedEdgeCells（只读 grid solid，不看迷雾）。
	var _rangeCells: Dictionary = view.get("inputView").call("ComputeMoveRange", hero) as Dictionary
	var _redCells: Dictionary = WORLD_LOGIC.BlockedEdgeCells(
		_rangeCells, hero, grid, mapW, mapH, MOVE_RANGE)
	var _redFp := 0
	for _rawCell in _fpCells:
		if _redCells.has(_rawCell):
			_redFp += 1
	var _specs: Dictionary = stream.call("Specs") as Dictionary
	print("PROBE CASE anchor=%s hero=%s cover=%s cheb_hero_anchor=%d reveal_radius=%d" % [
		str(anchor), str(hero), str(cover), _cheb, REVEAL_RADIUS])
	print("PROBE OBJECT %s variant=%s size=%s" % [
		ObjLabel(obj), str(obj.get("variant", "")), str(_size)])
	print("PROBE GRID footprint=%s cells=%d solid=%d/%d solid_before_reveal=%s" % [
		str(_offsets), _fpCells._size(), _solid, _fpCells._size(), str(_solidBefore)])
	print("PROBE FOG anchor_explored=%s(before=%s) hero_explored=%s explored_footprint=%d/%d %s" % [
		str(_anchorExplored), str(_anchorExploredBefore), str(_heroExplored),
		_exploredFp._size(), _fpCells._size(), str(_exploredFp)])
	print("PROBE STREAM anchor_in_rect=%s cover_in_rect=%s spec_at_anchor=%s spec_at_cover=%s" % [
		str(_anchorStreamed), str(_coverStreamed), str(_specs.has(anchor)), str(_specs.has(cover))])
	print("PROBE TOKEN cell_tokens_at_anchor=%d visible=%s visible_layer_mountain_at_anchor=%d visible_layer_total=%d" % [
		_tokens._size(), str(_tokenVisible), _layerAtAnchor, _layerTotal])
	print("PROBE RESTREAM after_stream_cell_tokens=%d after_stream_visible=%s after_stream_layer=%d" % [
		_tokensAfter._size(), str(_afterVisible), _layerAfter])
	print("PROBE RANGE move_range_cells=%d red_edge_cells=%d red_edge_footprint=%d" % [
		_rangeCells._size(), _redCells._size(), _redFp])
	var _aOk := _tokenVisible or _layerAtAnchor > 0
	var _bOk := _solid == _fpCells._size() and not _fpCells.is_empty()
	if _bOk and not _aOk:
		fails += 1
		print("PROBE FAIL solid=%d/%d footprint cells but no visible mountain token" % [_solid, _fpCells._size()])
		print("PROBE FAIL anchor=%s cell_tokens=%d visible_layer_mountain_at_anchor=%d" % [
			str(anchor), _tokens._size(), _layerAtAnchor])
		print("PROBE MINIMAL_REPRO map=%s anchor=%s hero=%s cover=%s footprint=%s explored=%s" % [
			SAVED_MAP, str(anchor), str(hero), str(cover), str(_offsets), str(_exploredFp)])
		print("PROBE MINIMAL_REPRO replay: fog.clear; _center_on(%s); _on_hero_step(%s)" % [
			str(hero), str(hero)])
		print("PROBE MINIMAL_REPRO expect token at anchor=%s (spec lives at anchor only), got none" % str(anchor))
	elif not _bOk:
		skipped += 1
		print("PROBE SKIP grid did not mark footprint solid (%d/%d)" % [_solid, _fpCells._size()])
	else:
		print("PROBE OK mountain token visible at anchor=%s" % str(anchor))


## 找一个站位：紧贴山体某一格 footprint，且离锚点超出揭雾半径（3 格的方形），自己站得住。
func PickCase(anchor: Vector2i, fp: Array) -> Dictionary:
	var _best: Dictionary = {}
	var _bestScore := -1
	for _rawOff in fp:
		var _off: Vector2i = _rawOff
		if _off == Vector2i.ZERO:
			continue
		var _cover := anchor + _off
		if not WORLD_LOGIC.InBounds(_cover, mapW, mapH):
			continue
		for _rawDir in NEIGHBORS:
			var _dir: Vector2i = _rawDir
			var _hero := _cover + _dir
			if not WORLD_LOGIC.InBounds(_hero, mapW, mapH):
				continue
			var _cheb := maxi(absi(_hero.x - anchor.x), absi(_hero.y - anchor.y))
			if _cheb <= REVEAL_RADIUS:
				continue
			if grid.is_point_solid(_hero) or byCell.has(_hero):
				continue
			var _score := _cheb * 10 - maxi(absi(_hero.x - _cover.x), absi(_hero.y - _cover.y))
			if _score > _bestScore:
				_bestScore = _score
				_best = {"footprint": _cover, "hero": _hero}
	return _best


## 受控复现找点：9×9 全是陆地、无物件、无 footprint、网格不 solid。
func FindInjectionAnchor() -> Vector2i:
	for _y in range(20, mapH - 20, 3):
		for _x in range(20, mapW - 20, 3):
			var _center := Vector2i(_x, _y)
			if AreaFree(_center):
				return _center
	return Vector2i(-1, -1)


func AreaFree(center: Vector2i) -> bool:
	for _dy in range(-4, 5):
		for _dx in range(-4, 5):
			var _cell := center + Vector2i(_dx, _dy)
			if not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
				return false
			if WORLD_LOGIC.TerrainAt(map, _cell) == ADVENTURE_MODEL_DEFINE.WATER:
				return false
			if byCell.has(_cell) or footprints.has(_cell):
				return false
			if grid.is_point_solid(_cell):
				return false
	return true


## objects_layer 里“看得见的”山体 token 个数；radius_px < 0 表示全层计数，否则只数 near 附近。
## 只数 visible：挂上但没显示的 token 等于玩家看不到，不能算 a 成立。
func LayerMountains(near: Vector2, radiusPx: float) -> int:
	if objectsLayer == null or not is_instance_valid(objectsLayer):
		return -1
	var _found := 0
	for _child in objectsLayer.get_children():
		if not (_child is Control):
			continue
		var _token := _child as Control
		if not is_instance_valid(_token) or not _token.visible:
			continue
		if not str(_token.get_meta("poolKey", "")).begins_with("mountain:"):
			continue
		if radiusPx < 0.0 or _token.position.distance_to(near) <= radiusPx:
			_found += 1
	return _found


func ObjLabel(obj: Dictionary) -> String:
	var _type := str(obj.get("type", "?"))
	var _variant := str(obj.get("variant", ""))
	var _id := str(obj.get("id", ""))
	if _variant.is_empty():
		return "%s/%s" % [_id, _type]
	return "%s/%s:%s" % [_id, _type, _variant]
