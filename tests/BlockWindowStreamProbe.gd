extends Node

## 可视窗流式探针：真实生成 128×128 图 + 真实仓库 + 真实流式件。
## 断言：只铺开当前可视矩形 + 8 格边距（不扩张到 96×96 AI 活跃窗），
## token 数与独立复算一致，揭雾只翻可见，跨区域/传送只换可视窗。
## 全程内存，不写任何存档文件。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/BlockWindowStreamProbe.tscn

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const WORLD_STORE := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")
const STREAM_LAYER := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const POOL_MGR := preload("res://Assets/Scripts/Pool/PoolMgr.gd")
const NODE_POOL_SERVICE := preload("res://Assets/Scripts/Pool/NodePoolService.gd")

const MAP_W := 128
const MAP_H := 128

var passCount := 0
var fail := 0
var mapRoot: Node2D = null


class FogStub extends RefCounted:
	var explored: Dictionary = {}
	func IsExplored(cell: Vector2i) -> bool:
		return explored.has(cell)
	func ClearRockCells() -> void:
		pass
	func MarkRockCell(_cell: Vector2i, _variant: String) -> void:
		pass
	func UnmarkRockCell(_cell: Vector2i) -> void:
		pass


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _opts := {
		"width": MAP_W, "height": MAP_H, "players": 1,
		"water": 0.2, "rock": 0.08, "forest": 0.16, "sea": 0.5,
		"zoneLandCells": GEN.ZONE_LAND_CELLS_DEFAULT,
		"seed": 20261114,
		"contentMode": "fixed",
		"monsterRespawnDays": 7,
		"fixedMonsters": [
			{"enemyId": "白泽", "levelMin": 3, "levelMax": 3,
				"countMin": 2, "countMax": 2, "respawnDays": 2},
			{"enemyId": "妖蛮", "levelMin": 3, "levelMax": 3,
				"countMin": 1, "countMax": 1},
		],
	}
	var _map: Dictionary = GEN.Generate(_opts)
	var _store = WORLD_STORE.new()
	_store.LoadFrom(_map.get("objects", []))
	# 无头 boot 不挂 Pool 模块：探针内绑生产池服务（真实类），只影响本探针进程。
	if not POOL_MGR.IsLive():
		POOL_MGR.Bind(NODE_POOL_SERVICE.new())

	var _objectsLayer := Node2D.new()
	add_child(_objectsLayer)
	var _mapRoot := Node2D.new()
	mapRoot = _mapRoot
	add_child(_mapRoot)
	var _mapClip := Control.new()
	_mapClip.size = Vector2(1280, 720)
	add_child(_mapClip)
	var _fog := FogStub.new()

	var _stream = STREAM_LAYER.new()
	add_child(_stream)
	_stream.Setup(_objectsLayer, _fog, POOL_MGR.Instance, 176.0, 88.0, Vector2(176.0, 88.0),
		0.5, 8, {}, Color(0.4, 0.38, 0.36), Vector2(150, 176), 0.8,
		func(_path: String) -> Texture2D: return null,
		func(_icon: String) -> Texture2D: return null,
		func() -> Texture2D: return null,
		func(size: Vector2, _tex: Texture2D, pos: Vector2) -> Rect2: return Rect2(pos, size),
		func(_tex: Texture2D, _drawn: Rect2, _local: Vector2) -> float: return 0.0,
		func(_token: Control) -> void: pass,
		func() -> void: pass)
	_stream.ConfigureMap(_map, MAP_W, MAP_H, _mapRoot, _mapClip,
		_store.ByCell(), _store.Footprints(), {}, {}, _store)
	await _stream.BuildObjectsStaged()

	# 1) 只铺开当前可视矩形 + 8 格边距；未探索格 token 也挂但不可见。
	var _heroA := Vector2i(40, 40)
	CenterView(_heroA)
	_stream.UpdateStreaming(true)
	var _pumpA: Dictionary = await PumpStream(_stream)
	Check(_pumpA["frames"] >= 2, "首次挂窗分帧消化（%d 帧）" % int(_pumpA["frames"]))
	Check(float(_pumpA["maxMs"]) <= 12.0,
		"换窗单帧 ≤ 12ms 预算（最大 %.2fms）" % float(_pumpA["maxMs"]))
	var _winA := VisibleCells(_heroA)
	Check(_stream.StreamCells().size() == _winA.size(),
		"铺开集合 = 可视矩形 + 8 格（实测 %d 格）" % _stream.StreamCells().size())
	Check(_winA.size() < 96 * 96, "不再铺开 96×96 AI 活跃窗（%d 格）" % _winA.size())
	var _tokensA: Dictionary = _stream.CellTokens()
	var _wantA := ExpectTokenCells(_map, _store, _winA)
	Check(SameKeys(_tokensA, _wantA),
		"窗内 token 格与独立复算一致（实测 %d / 期望 %d）" % [_tokensA.size(), _wantA.size()])
	Check(AllInvisible(_tokensA), "未探索格 token 全部不可见（雾只管可见）")
	var _treeToken: Control = null
	for _cell in _wantA:
		if STREAM_LAYER.ForestTreeHash(_map, _cell) >= 0 and (_tokensA[_cell] as Array).size() > 0:
			_treeToken = (_tokensA[_cell] as Array)[0] as Control
			break
	Check(_treeToken != null, "找到树 token 作节点结构标本")
	if _treeToken != null:
		Check(_treeToken.get_node_or_null("Ring") == null \
			and _treeToken.get_node_or_null("Badge") == null \
			and _treeToken.get_node_or_null("Icon") == null,
			"树 token 不建永远隐藏的 Ring/Badge/Icon")
		Check(_treeToken.get_child_count() == 2, "树 token 仅保留 Shadow/Sprite（%d 个子节点）" % _treeToken.get_child_count())

	# 2) 揭雾只翻可见：树格翻雾后 token 变可见并被返回；没东西的格返回空。
	var _treeCell := Vector2i(-1, -1)
	for _cell in _wantA:
		if STREAM_LAYER.ForestTreeHash(_map, _cell) >= 0:
			_treeCell = _cell
			break
	Check(_treeCell.x >= 0, "窗内找到树格作揭雾标本")
	_fog.explored[_treeCell] = true
	var _fresh: Array = _stream.RevealCoverTokens(_treeCell)
	Check(not _fresh.is_empty() and AllVisibleFresh(_fresh), "揭雾 → token 翻可见（%d 张）" % _fresh.size())
	var _bare := _treeCell + Vector2i(1, 0)
	if not _wantA.has(_bare):
		_fog.explored[_bare] = true
		Check(_stream.RevealCoverTokens(_bare).is_empty(), "没东西的格揭雾不翻 token")

	# 3) 跨区域换窗：旧窗外格 token 全回池，新窗按期望重挂。
	var _heroB := Vector2i(104, 104)
	CenterView(_heroB)
	_stream.UpdateStreaming()
	var _pumpB: Dictionary = await PumpStream(_stream)
	Check(_pumpB["frames"] >= 2, "跨区域换窗分帧消化（%d 帧）" % int(_pumpB["frames"]))
	Check(float(_pumpB["maxMs"]) <= 12.0,
		"跨区域单帧 ≤ 12ms 预算（最大 %.2fms）" % float(_pumpB["maxMs"]))
	var _winB := VisibleCells(_heroB)
	var _tokensB: Dictionary = _stream.CellTokens()
	Check(_stream.StreamCells().size() == _winB.size(),
		"换区域后铺开集合 = 新可视窗（实测 %d 格）" % _stream.StreamCells().size())
	var _wantB := ExpectTokenCells(_map, _store, _winB)
	Check(SameKeys(_tokensB, _wantB),
		"新窗 token 与独立复算一致（实测 %d / 期望 %d）" % [_tokensB.size(), _wantB.size()])
	var _goneOk := true
	for _cell in _winA:
		if _winB.has(_cell):
			continue
		if _tokensB.has(_cell):
			_goneOk = false
	Check(_goneOk, "窗外格 token 全部回池（数据保留：仓库 %d 件不变）" % _store.Count())

	# 4) 传送只换窗口：远跳到 (8,8)，同一套差分吃下整窗更换（分帧消化完才算换完）。
	var _heroC := Vector2i(8, 8)
	CenterView(_heroC)
	_stream.UpdateStreaming()
	var _pumpC: Dictionary = await PumpStream(_stream)
	Check(_pumpC["frames"] >= 1, "传送换窗差集消化完成（%d 帧）" % int(_pumpC["frames"]))
	Check(float(_pumpC["maxMs"]) <= 12.0,
		"传送单帧 ≤ 12ms 预算（最大 %.2fms）" % float(_pumpC["maxMs"]))
	var _tokensC: Dictionary = _stream.CellTokens()
	var _winC := VisibleCells(_heroC)
	Check(_stream.StreamCells().size() == _winC.size(),
		"传送后铺开集合 = 新可视窗（实测 %d 格）" % _stream.StreamCells().size())
	Check(SameKeys(_tokensC, ExpectTokenCells(_map, _store, _winC)),
		"传送后 token 与独立复算一致（实测 %d）" % _tokensC.size())
	Check(_store.Count() == _map.get("objects", []).size(), "回池只还节点，仓库数据一件不少")

	# 5) teardown 后窗口状态清零（再装载不被旧块污染）。
	_stream.Teardown()
	Check(_stream.StreamCells().is_empty() and _stream.CellTokens().is_empty(),
		"teardown 清铺开与 token")

	Finish()


## 分帧消化推进：反复调 update_streaming 直到差集清空，记录帧数与单帧最大耗时。
func PumpStream(stream) -> Dictionary:
	var _frames := 0
	var _maxMs := 0.0
	while bool(stream.call("IsStreaming")) and _frames < 600:
		var _started := Time.get_ticks_usec()
		stream.call("UpdateStreaming")
		_maxMs = maxf(_maxMs, float(Time.get_ticks_usec() - _started) / 1000.0)
		_frames += 1
		await get_tree().process_frame
	return {"frames": _frames, "maxMs": _maxMs}


## 把镜头中心放到指定格。
func CenterView(center: Vector2i) -> void:
	mapRoot.position = CameraPosition(center)


func CameraPosition(center: Vector2i) -> Vector2:
	return Vector2(640, 360) - WORLD_LOGIC.CellCenter(center, MAP_H, Vector2(176, 88)) * 0.5


## 当前镜头实际覆盖的可视格矩形 + 8 格边距。
func VisibleCells(center: Vector2i) -> Dictionary:
	var _rect := WORLD_LOGIC.VisibleCellRect(
		CameraPosition(center), Vector2(1280, 720), MAP_W, MAP_H,
		Vector2(176, 88), 0.5, 8)
	var _out: Dictionary = {}
	for _y in range(_rect.position.y, _rect.position.y + _rect.size.y):
		for _x in range(_rect.position.x, _rect.position.x + _rect.size.x):
			_out[Vector2i(_x, _y)] = true
	return _out


## 独立复算：窗内会挂 token 的格 = 树格（流式件静态树哈希）+ 仓库物件锚点格（NPC 不画）。
func ExpectTokenCells(map: Dictionary, store, windowCells: Dictionary) -> Dictionary:
	var _out: Dictionary = {}
	for _rawCell in windowCells:
		var _cell: Vector2i = _rawCell
		if STREAM_LAYER.ForestTreeHash(map, _cell) >= 0:
			_out[_cell] = true
			continue
		if store.Has(_cell) and str((store.At(_cell) as Dictionary).get("type", "")) != "npc":
			_out[_cell] = true
	return _out


func SameKeys(tokens: Dictionary, want: Dictionary) -> bool:
	if tokens.size() != want.size():
		return false
	for _key in want:
		if not tokens.has(_key):
			return false
	return true


func AllInvisible(tokens: Dictionary) -> bool:
	for _rawList in tokens.values():
		for _rawToken in _rawList as Array:
			var _token := _rawToken as Control
			if _token != null and _token.visible:
				return false
	return true


func AllVisibleFresh(fresh: Array) -> bool:
	for _raw in fresh:
		var _token := _raw as Control
		if _token == null or not _token.visible:
			return false
	return true


func Check(ok: bool, label: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)


func Finish() -> void:
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
