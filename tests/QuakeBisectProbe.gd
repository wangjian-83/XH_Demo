extends Node

## 地震"封路"段逐项计时（临时件）：形状 / 换地表 / 通道 / 网格循环 / 清障，各量一遍。
## 判据：哪一步是真凶，就在那一步里改；无头与带窗口各跑一次，看差异落哪一项。

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/worldSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "worldSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		print("BISECT boot_failed")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view := _packed.instantiate()
	_host.add_child(_view)
	var _deadline := Time.get_ticks_msec() + 60000
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if not bool(_view.get("loaded")):
		print("BISECT load_failed")
		get_tree().quit(1)
		return
	for _i in range(10):
		await get_tree().process_frame
	var _hero: Vector2i = _view.call("HeroCellNow")
	CheckCap(_view, _hero)
	await Bisect(_view, _hero + Vector2i(8, 5), 3)
	await Bisect(_view, _hero + Vector2i(-9, 6), 5)
	print("BISECT done")
	get_tree().quit(0)


## 截断版 BFS 与整块版逐格等价：不够 cap 时必须完全相同，够 cap 时必须正好收到 cap。
func CheckCap(view: Node, hero: Vector2i) -> void:
	var _dl: Variant = view.get("loader").get("disasterLayer")
	var _grid: AStarGrid2D = _dl.get("_grid")
	var _gates: Array = view.get("loader").get("gatePairs")
	var _w := int(view.get("loader").get("_mapW"))
	var _h := int(view.get("loader").get("_mapH"))
	var _full: Dictionary = WorldLogic.ComputeMoveRange(hero, _grid, _gates, _w, _h, 4096)
	for _cap in [10, 50, 200]:
		var _cut: Dictionary = WorldLogic.ComputeMoveRange(hero, _grid, _gates, _w, _h, 4096, _cap)
		var _ok: bool = false
		if _full.size() >= _cap:
			_ok = _cut.size() == _cap
		else:
			_ok = _cut.size() == _full.size() and _cut == _full
		print("BISECT cap=%d full=%d cut=%d %s" % [_cap, _full.size(), _cut.size(), "PASS" if _ok else "FAIL"])


func Bisect(view: Node, center: Vector2i, radius: int) -> void:
	var _dl: Variant = view.get("loader").get("disasterLayer")
	var _t := Time.get_ticks_usec()
	var _doomed: Dictionary = _dl.call("DisasterCells", center, radius)
	print("BISECT r=%d 形状 cells=%d cost_ms=%.2f" % [radius, _doomed.size(), Ms(_t)])
	_t = Time.get_ticks_usec()
	var _lane: Dictionary = _dl.call("QuakeLane", center, _doomed, radius)
	print("BISECT r=%d 通道 cells=%d cost_ms=%.2f" % [radius, _lane.size(), Ms(_t)])
	var _grid: AStarGrid2D = _dl.get("_grid")
	_t = Time.get_ticks_usec()
	for _rawCell in _doomed.keys():
		if _lane.has(_rawCell):
			continue
		_grid.set_point_solid(Vector2i(_rawCell), true)
	print("BISECT r=%d 网格封格 x%d cost_ms=%.2f" % [radius, _doomed.size(), Ms(_t)])
	_t = Time.get_ticks_usec()
	_dl.call("ScarTerrain", _doomed, AdventureModelDefine.RUIN)
	print("BISECT r=%d 换地表 cost_ms=%.2f" % [radius, Ms(_t)])
	_t = Time.get_ticks_usec()
	_dl.call("ClearLane", _lane)
	print("BISECT r=%d 清障 cost_ms=%.2f" % [radius, Ms(_t)])
	_t = Time.get_ticks_usec()
	_dl.call("CollapseBuildings", _doomed)
	print("BISECT r=%d 塌楼 cost_ms=%.2f" % [radius, Ms(_t)])
	_t = Time.get_ticks_usec()
	view.get("loader").get("objectStream").call("ScatterDebris", _doomed, _lane, center)
	print("BISECT r=%d 撒碎石 cost_ms=%.2f" % [radius, Ms(_t)])
	_t = Time.get_ticks_usec()
	_dl.call("EnsureDisasterExit", _doomed)
	print("BISECT r=%d 兜底出口(全图BFS) cost_ms=%.2f" % [radius, Ms(_t)])
	_t = Time.get_ticks_usec()
	view.get("hudView").call("SetupMinimap")
	print("BISECT r=%d 重建小地图底图 cost_ms=%.2f" % [radius, Ms(_t)])
	_t = Time.get_ticks_usec()
	view.get("hudView").call("UpdateMinimap")
	print("BISECT r=%d 刷新小地图 cost_ms=%.2f" % [radius, Ms(_t)])
	_t = Time.get_ticks_usec()
	view.get("hudView").call("ShowCellInfo", center)
	print("BISECT r=%d 格信息 cost_ms=%.2f" % [radius, Ms(_t)])
	await get_tree().process_frame


func Ms(started: int) -> float:
	return float(Time.get_ticks_usec() - started) / 1000.0
