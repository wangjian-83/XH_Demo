extends Node

## 一次性复现探针（只读）：为什么"直接点地"时迷雾会跟不上。
## 对照两种真实操作，都走同一个鼠标入口 _try_player_move：
##   · 连点：移动途中每 ~0.1 秒再点一次前方格子（玩家常见的"点着走"）；
##   · 单点：点一次，等角色走完。
## 量三件事：走完时角色脚下格是否已探索、途中多少帧人在雾里、走过的格有多少没揭开。
##
## 用法：Godot --headless --path . res://tests/FogClickReproProbe.tscn

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const FRAME_LIMIT := 40000

var view: Control = null
var fog = null
var frames := 0
var started := false
var bursts: Array = []


func _ready() -> void:
	print("PROBE fog_click_repro boot")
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


func OnRevealed(cells: Array, _animate: bool) -> void:
	bursts.append({
		"n": cells.size(),
		"center": view.get("heroView").get("_heroCell"),
		"explored": (fog.get("Explored") as Dictionary).size(),
	})


func HeroCellNow() -> Vector2i:
	var _token := view.get("heroView").get("_heroToken") as Control
	if _token == null:
		return Vector2i(-1, -1)
	var _heroSize: Vector2 = view.get("HERO_SIZE")
	var _tile: Vector2 = view.get("TILE")
	var _center := _token.position + Vector2(_heroSize.x * 0.5, _heroSize.y - 6.0)
	return WorldLogic.CellAt(_center, int(view.get("loader").get("_mapW")), int(view.get("loader").get("_mapH")), _tile)


func Explored(cell: Vector2i) -> bool:
	if cell.x < 0:
		return false
	return bool(fog.call("IsExplored", cell))


func ExploredCount() -> int:
	return (fog.get("Explored") as Dictionary).size()


func Run() -> void:
	await get_tree().process_frame
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	fog = view.get("_fogLayer")
	var _mapDict: Dictionary = view.get("loader").get("map")
	print("PROBE map=%dx%d seed=%d radius=%d step=%d" % [
		_mapW, _mapH, int(_mapDict.get("seed", 0)), int(fog.call("RevealRadius")),
		int(view.get("revealEvery"))])
	# 开局那一次的半径：清雾 → reveal_start → 只该有 4 格圆的 61 格。
	fog.call("ConfigureFog", _mapW, _mapH)
	var _hero: Vector2i = view.get("heroView").get("_heroCell")
	fog.call("RevealStart", _hero)
	print("CASE 开局揭雾格数=%d（期望 61 = 4 格圆）" % ExploredCount())
	var _start := PickStart(_grid, _mapW, _mapH)
	if _start.x < 0:
		print("PROBE no open start")
		get_tree().quit(1)
		return
	var _spam := await RunCase(_start, true)
	var _single := await RunCase(_start, false)
	Report("连点", _spam)
	Report("单点", _single)
	print("RESULT: %s" % ("SPAM_LOSES_FOG" if int(_spam["unexplored"]) > int(_single["unexplored"])
		else "NO_DIFF"))
	get_tree().quit(0)


func Report(label: String, data: Dictionary) -> void:
	print("CASE %s steps=%d bursts=%s fog_frames=%d/%d visited=%d unexplored=%d end=%s" % [
		label, int(data["steps"]), BurstText(data["bursts"]), int(data["fogFrames"]),
		int(data["frames"]), int(data["visited"]), int(data["unexplored"]),
		str(data["endCell"])])
	print("     visited=%s" % str(data["visitedCells"]))


func BurstText(bursts: Array) -> String:
	var _parts: Array = []
	for _raw in bursts:
		var _burst: Dictionary = _raw
		_parts.append("%d@%s/%d" % [int(_burst["n"]), str(_burst["center"]), int(_burst["explored"])])
	return "[" + ",".join(_parts) + "]"


## 一次对照：连点则边走边点前方，单点则只点一次。
func RunCase(start: Vector2i, spam: bool) -> Dictionary:
	fog.call("ConfigureFog", int(view.get("loader").get("_mapW")), int(view.get("loader").get("_mapH")))
	view.get("inputView").call("TeleportHero", start)
	await get_tree().process_frame
	await get_tree().process_frame
	print("PROBE case spam=%s baseline=%d hero=%s" % [
		str(spam), (fog.get("Explored") as Dictionary).size(), str(view.get("heroView").get("_heroCell"))])
	bursts.clear()
	fog.CellsRevealed.connect(OnRevealed)
	var _visited: Dictionary = {}
	var _fogFrames := 0
	var _frames := 0
	var _clicks := 0
	var _began := Time.get_ticks_msec()
	var _lastClick := -9999
	var _dir := Vector2i(1, 0)
	var _spamUntil := _began + 9000
	while Time.get_ticks_msec() - _began < 20000:
		await get_tree().process_frame
		_frames += 1
		var _now := Time.get_ticks_msec()
		var _cell := HeroCellNow()
		if not _visited.has(_cell):
			_visited[_cell] = true
		if not Explored(_cell):
			_fogFrames += 1
		var _moving := bool(view.get("heroView").get("_moving"))
		if spam:
			# 跳着点：每 100 毫秒点当前格往前 3 格，和玩家"点着走"同一个入口。
			if _now < _spamUntil and _now - _lastClick >= 100:
				var _target := _cell + _dir * 3
				if WorldLogic.InBounds(_target, int(view.get("loader").get("_mapW")), int(view.get("loader").get("_mapH"))):
					_lastClick = _now
					_clicks += 1
					view.call("TryPlayerMove", _target)
		elif _clicks == 0:
			var _target := LineTarget(start, Vector2i(9, 0), view.get("loader").get("_grid"),
				int(view.get("loader").get("_mapW")), int(view.get("loader").get("_mapH")))
			if _target.x >= 0:
				_clicks += 1
				view.call("TryPlayerMove", _target)
		if not _moving and _frames > 3 and (not spam or _clicks > 0) and _now - _lastClick > 400:
			break
	fog.CellsRevealed.disconnect(OnRevealed)
	await get_tree().process_frame
	var _unexplored := 0
	for _raw in _visited.keys():
		var _cell: Vector2i = _raw
		if not Explored(_cell):
			_unexplored += 1
	return {
		"steps": _visited.size(),
		"bursts": bursts.duplicate(),
		"fogFrames": _fogFrames,
		"frames": _frames,
		"visited": _visited.size(),
		"visitedCells": _visited.keys(),
		"unexplored": _unexplored,
		"endCell": HeroCellNow(),
		"clicks": _clicks,
	}


func PickStart(grid: AStarGrid2D, mapW: int, mapH: int) -> Vector2i:
	for _margin in [20, 14, 10]:
		for _y in range(_margin, mapH - _margin):
			for _x in range(_margin, mapW - _margin):
				var _cell := Vector2i(_x, _y)
				var _ok := true
				for _dy in range(-6, 7):
					for _dx in range(-6, _margin):
						if grid.is_point_solid(_cell + Vector2i(_dx, _dy)):
							_ok = false
							break
					if not _ok:
						break
				if _ok:
					return _cell
	return Vector2i(-1, -1)


func LineTarget(from: Vector2i, delta: Vector2i, grid: AStarGrid2D,
		mapW: int, mapH: int) -> Vector2i:
	var _step := Vector2i(signi(delta.x), signi(delta.y))
	var _last := from
	for _i in range(1, maxi(absi(delta.x), absi(delta.y)) + 1):
		var _cell := from + _step * _i
		if not WorldLogic.InBounds(_cell, mapW, mapH) or grid.is_point_solid(_cell):
			break
		_last = _cell
	if _last == from:
		return Vector2i(-1, -1)
	return _last
