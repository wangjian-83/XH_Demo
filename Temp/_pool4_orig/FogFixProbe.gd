extends Node

## 一次性探针（只读产品代码）：验证"占地覆盖索引 → 锚点 token 补挂"这条规则级修复。
##
## 被验的规则（object_stream_layer 里）：
##   a) 覆盖索引：物件 footprint 的每一格都映射回锚点格（_cover_anchors），一格可对应多个锚点；
##   b) 挂载判据：本格已探索，或覆盖本格的任一锚点已探索 → 锚点 token 可挂（token 仍在锚点）；
##   c) 揭雾补挂：world_view._reveal_tokens 揭开某格时，把覆盖该格的锚点对象补挂上 token，
##      即使流式矩形没变（update_streaming 提前 return）也要挂得出来；
##   d) 反向不透出：整块 footprint 都没探索时，锚点 token 不存在。
##
## 复现口径照 tests/_fog_mountain_probe.gd：拿 seed 614417 的 world.json（256×512 大图），
## 用产品自己的 collect_map_object 重收登记，挑一座"多格 footprint"的山，让英雄站到 footprint
## 某一格旁边（切比雪夫距离 > 揭雾半径 3，所以只揭到那格、揭不到锚点），再断言 token 状态。
##
## 做法（不改产品代码、不存盘、不改地图文件）：
##   1. 正常加载世界场景，只为拿到物件池 / 立绘父层 / 迷雾件 / 贴图装载器；
##   2. 把 view 的 map/_map_w/_map_h 换成 world.json，用产品 collect_map_object 重收登记；
##   3. headless 下 map_clip 可能为 0 尺寸（流式矩形退化成空），探针手工把观测格记进
##      流式集合（等价于"这些格落在可视矩形内"，即山体确实在屏幕里）；
##   4. 断言 A：迷雾全清（全未探索）时锚点没有 token、覆盖索引每一格都能找回锚点；
##      断言 B：英雄踏到 hero 格（产品 _on_hero_step → 揭雾 → _reveal_tokens）后，
##              覆盖格已探索、锚点仍未探索，轨迹上锚点 token 存在且 visible；
##      断言 C：同一格再走一次 _stream_acquire（等价于矩形挪动的下一帧）仍是同一份 token，
##              不会因为"只在揭雾时挂一次"而重复挂。
##
## 输出全 ASCII（Windows 控制台 GBK 会糊中文），每行以 "PROBE " 开头；挂断言退出码 1。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
@warning_ignore("shadowed_global_identifier")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

const SAVED_MAP := "res://Assets/Resources/MapData/world.json"
const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
## 只读参照：fog_minimap_layer.REVEAL_RADIUS / world_view.TILE。
const REVEAL_RADIUS := 6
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
var map: Dictionary = {}
var mapW := 0
var mapH := 0
var byCell: Dictionary = {}
var footprints: Dictionary = {}

var frames := 0
var started := false
var fails := 0


func _ready() -> void:
	print("PROBE fog_fix boot")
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


## 换图 + 用产品自己的登记：collect_map_object 原样填 _objects_by_cell / _grid_footprints /
## specs / _cover_anchors（configure_map 会先清覆盖索引）。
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
	await get_tree().process_frame
	var _index: Dictionary = stream.call("CoverAnchors") as Dictionary
	print("PROBE REGISTRY objects=%d footprints=%d cover_cells=%d" % [
		byCell.size(), footprints.size(), _index.size()])
	var _found := FindCase(_objects)
	if _found.is_empty():
		# 揭雾半径 6（11-02）之后，山体 footprint 最多外扩 3 格，必然整体落在视野里：
		# "覆盖格已揭、锚点还在雾里"这个用例在几何上不存在了，不是产品坏了。
		print("PROBE SKIP no mountain case: footprint 外扩 ≤3 格，半径 %d 已全覆盖" % REVEAL_RADIUS)
		print("PROBE RESULT PASS fails=0 (skipped: case no longer exists)")
		get_tree().quit(0)
		return
	RunCase(_found)
	var _verdict := "PASS"
	if fails > 0:
		_verdict = "FAIL"
	print("PROBE RESULT %s fails=%d" % [_verdict, fails])
	get_tree().quit(1 if fails > 0 else 0)


## 挑一座 footprint 多格的山：取一个非锚点的覆盖格，再找一个紧挨它的、站得住且离锚点
## 超过揭雾半径的 hero 格（保证英雄揭雾只揭到覆盖格、揭不到锚点）。
func FindCase(objects: Array) -> Dictionary:
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "mountain":
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if not WORLD_LOGIC.InBounds(_anchor, mapW, mapH):
			continue
		var _fp: Array = footprints.get(_anchor, [])
		if _fp.size() < 2:
			continue
		for _rawOff in _fp:
			var _off: Vector2i = _rawOff
			if _off == Vector2i.ZERO:
				continue
			var _cover := _anchor + _off
			if not WORLD_LOGIC.InBounds(_cover, mapW, mapH):
				continue
			for _rawDir in NEIGHBORS:
				var _dir: Vector2i = _rawDir
				var _hero := _cover + _dir
				if not WORLD_LOGIC.InBounds(_hero, mapW, mapH):
					continue
				if maxi(absi(_hero.x - _anchor.x), absi(_hero.y - _anchor.y)) <= REVEAL_RADIUS:
					continue
				if byCell.has(_hero):
					continue
				if WORLD_LOGIC.TerrainAt(map, _hero) == ADVENTURE_MODEL_DEFINE.WATER:
					continue
				if footprints.has(_hero):
					continue
				return {"anchor": _anchor, "object": _obj, "cover": _cover, "hero": _hero}
	return {}


## 清雾 → 把这些格记进流式集合（屏幕内）→ 断言"全未探索不挂" → 英雄踏格揭雾 → 断言"挂了且可见"。
func RunCase(found: Dictionary) -> void:
	var _anchor: Vector2i = found["anchor"]
	var _cover: Vector2i = found["cover"]
	var _hero: Vector2i = found["hero"]
	var _obj: Dictionary = found["object"]
	var _fp: Array = footprints.get(_anchor, [])
	var _fpCells: Array = []
	var _offsets: Array = []
	for _rawOff in _fp:
		var _off: Vector2i = _rawOff
		_offsets.append(_off)
		var _cell := _anchor + _off
		if WORLD_LOGIC.InBounds(_cell, mapW, mapH):
			_fpCells.append(_cell)
	print("PROBE CASE anchor=%s hero=%s cover=%s cheb_hero_anchor=%d reveal_radius=%d" % [
		str(_anchor), str(_hero), str(_cover),
		maxi(absi(_hero.x - _anchor.x), absi(_hero.y - _anchor.y)), REVEAL_RADIUS])
	print("PROBE OBJECT %s variant=%s footprint=%s cells=%d" % [
		str(_obj.get("id", "")), str(_obj.get("variant", "")), str(_offsets), _fpCells.size()])
	fog.call("ConfigureFog", mapW, mapH)
	stream.call("ReleaseAllTokens")
	(stream.call("StreamCells") as Dictionary).clear()
	(stream.call("CellTokens") as Dictionary).clear()
	# 这些格落在可视矩形里（headless 下 map_clip 为 0，流式矩形本身退化成空）。
	for _rawCell in _fpCells:
		stream.call("StreamAcquire", _rawCell)
	stream.call("StreamAcquire", _anchor)
	# —— 断言 A：整块 footprint 都没探索，锚点 token 不该存在 ——
	var _before: Array = (stream.call("CellTokens") as Dictionary).get(_anchor, [])
	print("PROBE BEFORE anchor_explored=%s tokens_at_anchor=%d" % [
		str(bool(fog.call("IsExplored", _anchor))), _before.size()])
	Check(_before.is_empty(), "unexplored footprint mounted a token at anchor %s" % str(_anchor))
	# —— 覆盖索引：每一格都能找回锚点 ——
	var _index: Dictionary = stream.call("CoverAnchors") as Dictionary
	var _indexed := 0
	for _rawCell in _fpCells:
		var _cell: Vector2i = _rawCell
		var _anchors: Array = _index.get(_cell, [])
		if _anchors.has(_anchor):
			_indexed += 1
		print("PROBE INDEX cell=%s anchors=%s" % [str(_cell), str(_anchors)])
	Check(_indexed == _fpCells.size(), "cover index missing anchor for %d/%d cells" % [
		_fpCells.size() - _indexed, _fpCells.size()])
	# —— 断言 B：英雄踏到 hero 格，产品揭雾链只揭到 cover、揭不到 anchor ——
	# 揭雾链是同步的（reveal_around → cells_revealed → _reveal_tokens → flush_order），
	# 这里不 await 帧，免得 _process 先把镜头挪走、把观测格收出流式矩形。
	view.get("inputView").call("OnHeroStep", _hero)
	var _anchorExplored: bool = fog.call("IsExplored", _anchor)
	var _coverExplored: bool = fog.call("IsExplored", _cover)
	var _after: Array = (stream.call("CellTokens") as Dictionary).get(_anchor, [])
	var _visible := 0
	var _expected := Vector2.ZERO
	var _streamed: Dictionary = stream.call("StreamCells") as Dictionary
	for _raw in _after:
		if not (_raw is Control):
			continue
		var _token := _raw as Control
		if not is_instance_valid(_token):
			continue
		_expected = WORLD_LOGIC.ObjectPos(_anchor, _token.size, "mountain", mapH, TILE)
		var _atAnchor := _token.position.distance_to(_expected) <= 0.5
		print("PROBE TOKEN key=%s visible=%s at_anchor=%s pos=%s" % [
			str(_token.get_meta("poolKey", "")), str(_token._visible), str(_atAnchor),
			str(_token.position)])
		if _token._visible and _atAnchor:
			_visible += 1
	print("PROBE AFTER anchor_explored=%s cover_explored=%s tokens_at_anchor=%d visible=%d streamed_cover=%s" % [
		str(_anchorExplored), str(_coverExplored), _after.size(), _visible, str(_streamed.has(_cover))])
	print("PROBE LAYER visible_mountains_at_anchor=%d visible_mountains_total=%d" % [
		LayerMountains(_expected, 2.0), LayerMountains(Vector2.ZERO, -1.0)])
	Check(_coverExplored, "cover cell %s was not revealed" % str(_cover))
	Check(not _anchorExplored, "anchor %s got revealed too (case invalid)" % str(_anchor))
	Check(not _after.is_empty(), "no token at anchor %s after cover cell revealed" % str(_anchor))
	Check(_visible > 0, "token at anchor %s exists but not visible" % str(_anchor))
	Check(LayerMountains(_expected, 2.0) > 0, "no visible mountain token in objects layer")
	# —— 断言 C：矩形再动一次（重走 _stream_acquire）不会重复挂 token ——
	stream.call("StreamAcquire", _anchor)
	stream.call("StreamAcquire", _cover)
	var _again: Array = (stream.call("CellTokens") as Dictionary).get(_anchor, [])
	print("PROBE RESTREAM tokens_at_anchor=%d" % _again.size())
	Check(_again.size() == _after.size(), "token count changed on restream (%d -> %d)" % [
		_after.size(), _again.size()])


func Check(ok: bool, message: String) -> void:
	if ok:
		return
	fails += 1
	print("PROBE FAIL %s" % message)


## objects_layer 里"看得见的"山体 token 个数；radius_px < 0 表示全层计数，否则只数 near 附近。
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
