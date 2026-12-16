extends Node

## 地图尺寸内存探针：真实 WorldView 进图，一进程一尺寸。
## 运行（窗口模式，量贴图显存）：
##   Godot_v4.5.2-stable_win64_console.exe --path . res://tests/MapMemProbe.tscn -- --size=256 --seed=20261112
## 输出：
##   tests/mapMem<size><seed>.json；控制台一行 MEMPROBE 汇总。
## 说明：
##   - 地图走正常进图链路：写一张临时地图文档（只有尺寸/种子/密度）→ AdventureMgr.pending_map
##     → 实例化 WorldView.tscn → 生成器现场生成 → 完整搭建。
##   - 临时地图文档写在 res://tests/tmpMem<size>.json，跑完删除；不碰任何存档/数据表。
##   - 基线 = Kernel.boot 完成，世界场景还没实例化；世界侧 UI/贴图属于进图成本，一并计入。

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const OUT_FMT := "res://tests/mapMem%d_%d.json"
const TMP_MAP_FMT := "res://tests/tmpMem%d_%d.json"
const MON := 1048576.0

var size := 64
var seed := 20261112


func _ready() -> void:
	ParseArgs()
	call_deferred("Run")


func ParseArgs() -> void:
	for _arg in OS.get_cmdline_user_args():
		var _text := str(_arg)
		if _text.begins_with("--size="):
			size = maxi(16, int(_text.trim_prefix("--size=")))
		elif _text.begins_with("--seed="):
			seed = int(_text.trim_prefix("--seed="))


func Run() -> void:
	get_tree().create_timer(420.0).timeout.connect(func() -> void:
		print("MEMPROBE WATCHDOG TIMEOUT")
		get_tree().quit(1))
	var _tAll := Time.get_ticks_msec()
	# —— 底座：与 tests/World.gd 同一套（独立存档槽，不碰正式存档）。
	var _slot := "memProbe"
	var _savePath := "user://saves/%s.json" % _slot
	if FileAccess.file_exists(_savePath):
		DirAccess.remove_absolute(_savePath)
	Kernel.Saves.SlotId = _slot
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	var _bootOk: bool = await Kernel.Boot()
	print("MEMPROBE boot=", _bootOk, " size=", size, " seed=", seed,
		" display=", DisplayServer.get_name())
	await get_tree().process_frame
	await get_tree().process_frame
	var _baseline := Snapshot("baseline")
	print("MEMPROBE baseline static=%.1fMB tex=%.1fMB rss=%.1fMB nodes=%d" % [
		_baseline["staticMb"], _baseline["texMb"], _baseline["rssMb"], _baseline["nodes"]])

	# —— 临时地图文档：只给尺寸/种子/与当前 world.json 相同的密度参数。
	var _tmpMap := TMP_MAP_FMT % [size, seed]
	if not WriteTempMap(_tmpMap):
		print("MEMPROBE FAIL write temp map")
		get_tree().quit(1)
		return
	AdventureMgr.Instance.SetPendingMapPath(_tmpMap)

	# —— 实例化世界场景（与 tests/World.gd 相同的宿主）。
	var _packed := load(WORLD_SCENE) as PackedScene
	if _packed == null:
		print("MEMPROBE FAIL world scene load")
		get_tree().quit(1)
		return
	var _host := Control.new()
	_host.name = "MemProbeHost"
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view: Node = _packed.instantiate()
	_host.add_child(_view)

	# —— 等读条：逐帧采样静态内存/贴图显存峰值。读条本身分帧，墙钟就是真实进图耗时。
	var _tLoad := Time.get_ticks_msec()
	var _peakStatic := 0.0
	var _peakTex := 0.0
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() - _tLoad < 300000:
		await get_tree().process_frame
		_peakStatic = maxf(_peakStatic, Performance.get_monitor(Performance.MEMORY_STATIC))
		_peakTex = maxf(_peakTex, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED))
	var _loadMs := Time.get_ticks_msec() - _tLoad
	var _loaded := bool(_view.get("loaded"))
	# 进图后再放几帧/一小段，等流式物件，天气，排班都落定。
	for _i in range(45):
		await get_tree().process_frame
	await get_tree().create_timer(1.0).timeout
	var _settled := Snapshot("settled")

	# —— 地图内容统计（只读）。
	var _map: Dictionary = _view.get("loader").get("map")
	var _specs: Dictionary = (_view.get("loader").get("objectStream") as Object).call("Specs")
	var _specTotal := 0
	for _cellKey in _specs.keys():
		_specTotal += (_specs[_cellKey] as Array).size()
	var _tokens := 0
	var _tokenCells: Dictionary = (_view.get("loader").get("objectStream") as Object).call("CellTokens")
	for _cellKey in _tokenCells.keys():
		_tokens += (_tokenCells[_cellKey] as Array).size()
	var _grid: AStarGrid2D = _view.get("loader").get("_grid")
	var _gridCells := _grid.region.size.x * _grid.region.size.y if _grid != null else 0
	var _objects: Array = _map.get("objects", [])
	var _zones: Array = _map.get("zones", [])
	var _mapStats := {
		"width": int(_map.get("width", 0)),
		"height": int(_map.get("height", 0)),
		"objects": _objects.size(),
		"zones": _zones.size(),
		"specsCells": _specs.size(),
		"specsCount": _specTotal,
		"tokens": _tokens,
		"gridCells": _gridCells,
	}

	var _result := {
		"size": size, "seed": seed,
		"bootOk": _bootOk,
		"loadMs": _loadMs,
		"totalMs": Time.get_ticks_msec() - _tAll,
		"baseline": _baseline,
		"settled": _settled,
		"peakStaticMb": _peakStatic / MON,
		"peakTexMb": _peakTex / MON,
		"staticMaxAtSettledMb": float(Performance.get_monitor(Performance.MEMORY_STATIC_MAX)) / MON,
		"delta": {
			"staticMb": float(_settled["staticMb"]) - float(_baseline["staticMb"]),
			"texMb": float(_settled["texMb"]) - float(_baseline["texMb"]),
			"bufferMb": float(_settled["bufferMb"]) - float(_baseline["bufferMb"]),
			"rssMb": float(_settled["rssMb"]) - float(_baseline["rssMb"]),
			"nodes": int(_settled["nodes"]) - int(_baseline["nodes"]),
			"resources": int(_settled["resources"]) - int(_baseline["resources"]),
		},
		"map": _mapStats,
		"theoreticalPixelsMb": {
			"groundRgba8": float(size * size * 4) / MON,
			"fogRgba8": float(size * size * 4) / MON,
			"rangeRgba8": float(size * size * 4) / MON,
			"minimapBaseRgba8": float(size * size * 4) / MON,
		},
	}
	var _outPath := OUT_FMT % [size, seed]
	var _file := FileAccess.open(_outPath, FileAccess.WRITE)
	if _file != null:
		_file.store_string(JSON.stringify(_result, "\t"))
		_file.close()
	print("MEMPROBE DONE %d seed=%d load=%.1fs static=%.1fMB (delta %.1f) tex=%.1fMB (delta %.1f) rss=%.1fMB nodes=%d objects=%d specs=%d tokens=%d grid=%d json=%s" % [
		size, seed, float(_loadMs) / 1000.0,
		_settled["staticMb"], _result["delta"]["staticMb"],
		_settled["texMb"], _result["delta"]["texMb"],
		_settled["rssMb"], _settled["nodes"],
		_mapStats["objects"], _mapStats["specsCount"], _mapStats["tokens"], _gridCells, _outPath])
	if FileAccess.file_exists(_tmpMap):
		DirAccess.remove_absolute(_tmpMap)
	get_tree().quit(0)


func WriteTempMap(path: String) -> bool:
	# 密度参数照抄当前 world.json 的 options；不写 tiles/objects —— 进图本来就会按 seed 重生成。
	var _doc := {
		"version": 1,
		"width": size, "height": size, "players": 1, "seed": seed,
		"contentMode": "random",
		"options": {
			"water": 0.27, "rock": 0.06, "forest": 0.19, "sea": 0.03,
			"zoneLandCells": 10000, "ridgeMergeGap": 2,
			"showWeatherDebug": false,
		},
		"clock": {}, "worldEvents": {}, "interactables": {},
		"monsterDensity": 1.0, "monsterRoster": [], "fixedMonsters": [],
		"tiles": [], "objects": [], "starts": [], "zones": [], "counts": [],
	}
	var _file := FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		return false
	_file.store_string(JSON.stringify(_doc))
	_file.close()
	return true


func Snapshot(label: String) -> Dictionary:
	return {
		"label": label,
		"staticMb": Performance.get_monitor(Performance.MEMORY_STATIC) / MON,
		"texMb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / MON,
		"bufferMb": Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / MON,
		"videoMb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / MON,
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"rssMb": RssMb(),
	}


## 进程工作集：Godot 自己只给引擎分配器口径，RSS 走 PowerShell 读当前 PID。
func RssMb() -> float:
	var _out: Array = []
	var _code := OS.execute("powershell.exe", [
		"-NoProfile", "-Command",
		"(Get-Process -Id %d).WorkingSet64" % OS.get_process_id()], _out, true)
	if _code != 0 or _out.is_empty():
		return -1.0
	return float(str(_out[0]).strip_edges()) / MON
