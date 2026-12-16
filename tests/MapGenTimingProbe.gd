extends Node

## A2 计时探针（结构优化清单 7.3(1)「没有 split 不动手」）：
## 1) 地图生成 job 逐步计时 —— 逐个调用公开入口 step()，用 Time.get_ticks_usec() 包住，
##    用 job.phase（只读）标注该步属于哪个阶段，按阶段聚合 总耗时/步数/最大单步。
## 2) 世界搭建分段计时 —— 按 WorldView.LoadWorld 的顺序复刻五段：
##    _setup_ground / _setup_layers / _setup_minimap / 树 specs 预建 / A* 网格。
##    搭建侧能 new 真件的用真件（FogMinimapLayer / ObjectStreamLayer + Kernel.Assets），
##    specs 段绕开 build_objects_staged 的 await 分帧，直接按行调 _collect_tree_row 与
##    collect_map_object，量纯 CPU；像素循环按 WorldView 原样复刻。
## 产品代码零改动；输出 JSON 到 res://tests/mapGenTimingResults.json 供报告引用。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const FOG_LAYER := preload("res://Assets/Scripts/Adventure/FogMinimapLayer.gd")
const STREAM_LAYER := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")

## 与 map_gen_job.P_* 一一对应（0..25），只读 _phase 用它翻译名字。
const PHASE_NAMES := [
	"terrain", "seaSetup", "seaRows", "seaSort", "seaApply", "sink",
	"mountains", "lakes", "connect", "component", "landSet", "seeds",
	"ZoneMap", "playerZone", "playerTowns", "neutralTown", "fallbackTowns",
	"kinds", "roads", "townPaths", "corridors", "pockets", "mines",
	"props", "counts", "finish",
]

## 运行时进世界实际参数：模板 Assets/Resources/MapData/world.json 的 options。
const RUNTIME_OPTIONS := {
	"players": 1,
	"water": 0.27,
	"rock": 0.08,
	"forest": 0.21,
	"sea": 0.05,
	"zoneLandCells": 10000,
}

## 照抄 WorldView.PROP_HEIGHTS（物件 spec 尺寸要用）。
const PROP_HEIGHTS := {
	"treePineLarge": 300.0, "treePine": 250.0, "treePineSmall": 180.0,
	"treeWillow": 260.0, "treeGreen": 240.0, "treePink": 230.0,
	"treeYellow": 240.0, "treeAutumn": 250.0,
	"bushClump": 110.0, "bushCluster": 100.0, "shrubs": 90.0,
	"inn": 320.0, "pavilion": 280.0, "cottage": 260.0, "paifang": 300.0,
	"temple": 240.0, "shrine": 130.0,
	"watchtower": 340.0, "tower": 360.0,
	"rockery": 180.0, "rockFormation": 200.0, "rocksA": 160.0, "bushRock": 130.0,
	"lantern": 110.0, "streetLamp": 140.0, "bonfire": 90.0, "haystack": 110.0,
}

const TILE_W := 176.0
const TILE_H := 88.0
const SHALLOW_WATER_MAX_CELLS := 4
## 照抄 WorldView.ALPHA_GRID：建筑/山石 footprint 的 alpha 采样缓存分辨率。
const ALPHA_GRID := 96

var results := {"job": [], "build": []}
## 照抄 WorldView._alpha_images：贴图实例 id -> 96×96 alpha 缩样图。
var alphaImages := {}


func _ready() -> void:
	Run.call_deferred()


func Run() -> void:
	get_tree().create_timer(540.0).timeout.connect(func() -> void:
		print("WATCHDOG TIMEOUT")
		get_tree().quit(1))
	print("kernel assets ready: ", Kernel.Assets != null)
	# 预热：脚本首次跑有解释器/缓存冷启动，先跑一张 64² 不计入。
	RunJob(64, 64, 7, "warmup", false)
	var _cases := [
		{"label": "256", "w": 256, "h": 256, "seeds": [11, 22]},
		{"label": "512", "w": 512, "h": 512, "seeds": [11, 22]},
		{"label": "runtime-template", "w": 256, "h": 512, "seeds": [11]},
	]
	for _batch in _cases:
		for _genSeed in _batch["seeds"]:
			var _jobRes := RunJob(int(_batch["w"]), int(_batch["h"]), int(_genSeed), str(_batch["label"]), true)
			var _buildRes := RunBuild(_jobRes["map"], "%s w=%d h=%d seed=%d" % [_batch["label"], _batch["w"], _batch["h"], _genSeed])
			results["job"].append(_jobRes["Summary"])
			results["build"].append(_buildRes)
			# 让一帧过去：看门狗定时器与输出 flush 有机会跑。
			await get_tree().process_frame
	var _file := FileAccess.open("res://tests/mapGenTimingResults.json", FileAccess.WRITE)
	if _file != null:
		_file.store_string(JSON.stringify(results, "\t"))
		_file.close()
		print("json written: res://tests/mapGenTimingResults.json")
	print("PROBE DONE")
	get_tree().quit(0)


# ------------------------------------------------------------------ job 侧

func RunJob(w: int, h: int, genSeed: int, label: String, report: bool) -> Dictionary:
	var _options := RUNTIME_OPTIONS.duplicate()
	_options["width"] = w
	_options["height"] = h
	_options["seed"] = genSeed
	var _job: Variant = GEN.CreateJob(_options)
	var _perPhase := {}
	var _topSteps: Array = []
	var _tAll := Time.get_ticks_usec()
	var _guard := 0
	while not bool(_job.Done) and _guard < 500000:
		_guard += 1
		var _phase := int(_job.get("phase"))
		var _t0 := Time.get_ticks_usec()
		_job.Step()
		var _dt := Time.get_ticks_usec() - _t0
		var _key := str(_phase)
		if not _perPhase.has(_key):
			_perPhase[_key] = {"total": 0, "steps": 0, "max": 0}
		var _acc: Dictionary = _perPhase[_key]
		_acc["total"] = int(_acc["total"]) + _dt
		_acc["steps"] = int(_acc["steps"]) + 1
		if _dt > int(_acc["max"]):
			_acc["max"] = _dt
		_topSteps.append({"phase": _phase, "us": _dt})
	var _wall := Time.get_ticks_usec() - _tAll
	_topSteps.sort_custom(func(a, b) -> bool: return int(a["us"]) > int(b["us"]))
	if _topSteps.size() > 12:
		_topSteps.resize(12)
	var _map: Dictionary = _job.Map
	var _objects: Array = _map.get("objects", [])
	var _byType := {}
	for _raw in _objects:
		if _raw is Dictionary:
			var _type := str((_raw as Dictionary).get("type", ""))
			_byType[_type] = int(_byType.get(_type, 0)) + 1
	var _rows: Array = []
	for _phaseKey in _perPhase.keys():
		var _acc: Dictionary = _perPhase[_phaseKey]
		_rows.append({
			"phase": PHASE_NAMES[clampi(int(_phaseKey), 0, PHASE_NAMES.size() - 1)],
			"steps": int(_acc["steps"]),
			"totalMs": float(_acc["total"]) / 1000.0,
			"pct": 100.0 * float(_acc["total"]) / maxf(float(_wall), 1.0),
			"avgMs": float(_acc["total"]) / 1000.0 / maxf(int(_acc["steps"]), 1),
			"maxMs": float(_acc["max"]) / 1000.0,
		})
	_rows.sort_custom(func(a, b) -> bool: return float(a["totalMs"]) > float(b["totalMs"]))
	if report:
		print("")
		print("=== JOB %s %dx%d seed=%d wall=%.1fms steps=%d objects=%d zones=%d" % [
			label, w, h, genSeed, float(_wall) / 1000.0, _guard, _objects.size(),
			(_map.get("zones", []) as Array).size()])
		print("%-16s %6s %10s %6s %8s %8s" % ["phase", "steps", "totalMs", "pct", "avgMs", "maxMs"])
		for _row in _rows:
			print("%-16s %6d %10.1f %5.1f %8.2f %8.1f" % [
				_row["phase"], _row["steps"], _row["totalMs"], _row["pct"], _row["avgMs"], _row["maxMs"]])
		var _topTexts: Array = []
		for _top in _topSteps:
			_topTexts.append("%s %.1fms" % [PHASE_NAMES[clampi(int(_top["phase"]), 0, PHASE_NAMES.size() - 1)], float(_top["us"]) / 1000.0])
		print("top single steps: ", ", ".join(_topTexts))
	return {
		"map": _map,
		"Summary": {
			"label": label, "w": w, "h": h, "seed": genSeed,
			"wallMs": float(_wall) / 1000.0, "steps": _guard,
			"objects": _objects.size(), "byType": _byType,
			"zones": (_map.get("zones", []) as Array).size(),
			"rows": _rows,
		},
	}


# ------------------------------------------------------------------ 搭建侧

func RunBuild(map: Dictionary, label: String) -> Dictionary:
	var _w := int(map.get("width", 0))
	var _h := int(map.get("height", 0))
	var _tiles: Array = map.get("tiles", [])
	var _objects: Array = map.get("objects", [])
	var _out := {"label": label, "w": _w, "h": _h, "objects": _objects.size()}
	var _mapSize := Vector2(float(_w + _h) * TILE_W * 0.5, float(_w + _h) * TILE_H * 0.5)

	# —— _setup_ground：云影 configure_map 是几条参数赋值，略；量像素循环 + 纹理 + shader 参数。
	var _material := ShaderMaterial.new()
	var _t0 := Time.get_ticks_usec()
	var _image := Image.create(_w, _h, false, Image.FORMAT_RGBA8)
	for _y in range(_h):
		var _row: Array = _tiles[_y] if _y < _tiles.size() else []
		for _x in range(_w):
			var _terrainId := int(_row[_x]) if _x < _row.size() else 0
			_image.set_pixel(_x, _y, Color(float(_terrainId) / 255.0, 0.0, 0.0, 1.0))
	var _groundPixels := Time.get_ticks_usec() - _t0
	var _t1 := Time.get_ticks_usec()
	var _typeTexture := ImageTexture.create_from_image(_image)
	var _groundTexture := Time.get_ticks_usec() - _t1
	_material.set_shader_parameter("typeMap", _typeTexture)
	_material.set_shader_parameter("map_size", Vector2(_w, _h))
	_material.set_shader_parameter("rectSize", _mapSize)
	_material.set_shader_parameter("origin_offset", Vector2(float(_h) * TILE_W * 0.5, TILE_H * 0.5))
	_material.set_shader_parameter("halfW", TILE_W * 0.5)
	_material.set_shader_parameter("halfH", TILE_H * 0.5)
	_material.set_shader_parameter("regionSeed", 1.0)
	_out["groundPixelsMs"] = Ms(_groundPixels)
	_out["groundTextureMs"] = Ms(_groundTexture)
	_out["groundTotalMs"] = Ms(Time.get_ticks_usec() - _t0)

	# —— 真迷雾件：_setup_layers 的图部分（configure_fog + 范围图）与 _setup_minimap。
	# 哑节点统一挂 scratch，收尾一次 free，不漏 ObjectDB。
	var _scratch := Node.new()
	var _fog: FOG_LAYER = FOG_LAYER.new()
	var _fogMinimap := DummyControl()
	var _fogMiniTexture := DummyTextureRect()
	var _fogMiniHero := DummyPanel()
	var _fogBigImage := DummyTextureRect()
	var _fogBigHero := DummyPanel()
	var _fogBigTitle := DummyLabel()
	var _fogBigAspect := DummyAspect()
	_scratch.add_child(_fog)
	for _node in [_fogMinimap, _fogMiniTexture, _fogMiniHero, _fogBigImage, _fogBigHero, _fogBigTitle, _fogBigAspect]:
		_scratch.add_child(_node)
	_fog.Setup(_fogMinimap, _fogMiniTexture, _fogMiniHero,
		_fogBigImage, _fogBigHero, _fogBigTitle, _fogBigAspect,
		Vector2(TILE_W, TILE_H), {}, Kernel.Assets.LoadTexture)
	_t0 = Time.get_ticks_usec()
	_fog.ConfigureFog(_w, _h)
	var _fogConfigure := Time.get_ticks_usec() - _t0
	_t0 = Time.get_ticks_usec()
	var _rangeImage := Image.create(_w, _h, false, Image.FORMAT_RGBA8)
	_rangeImage.fill(Color(0, 0, 0, 0))
	var _rangeTexture := ImageTexture.create_from_image(_rangeImage)
	var _rangeImageMs := Time.get_ticks_usec() - _t0
	_out["layersFogConfigureMs"] = Ms(_fogConfigure)
	_out["layersRangeImageMs"] = Ms(_rangeImageMs)
	_out["layersTotalMs"] = Ms(_fogConfigure + _rangeImageMs)

	_t0 = Time.get_ticks_usec()
	_fog.SetupMinimap(_tiles)
	var _minimapMs := Time.get_ticks_usec() - _t0
	_out["minimapTotalMs"] = Ms(_minimapMs)

	# —— specs 预建：真物件件；按行直接调 _collect_tree_row / collect_map_object，
	#    绕开 build_objects_staged 的 await 分帧（分帧只影响墙钟分布，不改 CPU 总量）。
	var _mapRoot := Node2D.new()
	var _mapClip := Control.new()
	var _objectsLayer := Node2D.new()
	_scratch.add_child(_mapRoot)
	_scratch.add_child(_mapClip)
	_scratch.add_child(_objectsLayer)
	var _objectsByCell := {}
	var _gridFootprints := {}
	var _debris := {}
	var _scorched := {}
	var _stream: STREAM_LAYER = STREAM_LAYER.new()
	_scratch.add_child(_stream)
	_stream.Setup(_objectsLayer, _fog, PoolMgr.Instance, TILE_W, TILE_H, Vector2(TILE_W, TILE_H),
		0.5, 8, PROP_HEIGHTS.duplicate(), Color(0.40, 0.38, 0.36), Vector2(150, 176), 0.8,
		Kernel.Assets.LoadTexture, Kernel.Assets.LoadIcon,
		NoopSoftShadow, WORLD_LOGIC.FitTexture, ProbeAlphaAt,
		NoopApplyAlpha, NoopResort)
	_stream.ConfigureMap(map, _w, _h, _mapRoot, _mapClip, _objectsByCell, _gridFootprints, _debris, _scorched)
	var _treeSpecs := 0
	_t0 = Time.get_ticks_usec()
	var _rowMs: Array = []
	for _y in range(_h):
		var _tRow := Time.get_ticks_usec()
		_stream.CollectTreeRow(_y)
		_rowMs.append(Time.get_ticks_usec() - _tRow)
	var _specsTreeMs := Time.get_ticks_usec() - _t0
	_rowMs.sort()
	_treeSpecs = SpecCountOfType(_stream, "tree")
	_t0 = Time.get_ticks_usec()
	for _raw in _objects:
		if _raw is Dictionary:
			_stream.CollectMapObject(_raw)
	var _specsObjectsMs := Time.get_ticks_usec() - _t0
	var _specsAll: Dictionary = _stream.Specs()
	var _specCells := _specsAll.size()
	var _specTotal := 0
	for _cellKey in _specsAll.keys():
		_specTotal += (_specsAll[_cellKey] as Array).size()
	_out["specsTreeRowsMs"] = Ms(_specsTreeMs)
	_out["specsTreeRowMaxMs"] = Ms(_rowMs[_rowMs.size() - 1] if not _rowMs.is_empty() else 0)
	_out["specsObjectsMs"] = Ms(_specsObjectsMs)
	_out["specsTotalMs"] = Ms(_specsTreeMs + _specsObjectsMs)
	_out["specsCells"] = _specCells
	_out["specsCount"] = _specTotal
	_out["specsTrees"] = _treeSpecs
	_out["specsFootprints"] = _gridFootprints.size()

	# —— A* 网格（_build_grid_staged 等价，产品顺序在 specs 之后，footprint 已登记）。
	var _grid := AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, _w, _h)
	_grid.cell_size = Vector2(1, 1)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_t0 = Time.get_ticks_usec()
	_grid.update()
	var _gridUpdate := Time.get_ticks_usec() - _t0
	_t0 = Time.get_ticks_usec()
	var _deepWater := WORLD_LOGIC.DeepWaterCells(map, _w, _h, SHALLOW_WATER_MAX_CELLS)
	var _gridDeep := Time.get_ticks_usec() - _t0
	_t0 = Time.get_ticks_usec()
	for _y in range(_h):
		for _x in range(_w):
			var _cell := Vector2i(_x, _y)
			var _terrainId := WORLD_LOGIC.TerrainAt(map, _cell)
			if _terrainId == MODEL_DEFINE.WATER and _deepWater.has(_cell):
				_grid.set_point_solid(_cell, true)
			elif _terrainId == MODEL_DEFINE.FOREST:
				_grid.set_point_weight_scale(_cell, 2.0)
	var _gridCells := Time.get_ticks_usec() - _t0
	_t0 = Time.get_ticks_usec()
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _objectType := str(_obj.get("type", ""))
		if _objectType == "prop":
			if MODEL_DEFINE.GATE_PASSABLE_PROPS.has(str(_obj.get("variant", ""))):
				continue
			if not bool(_obj.get("block", false)):
				continue
		elif _objectType != "mountain" and _objectType != "rock" and _objectType != "town" and _objectType != "mine":
			continue
		var _objCell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _objCell.x >= 0 and _objCell.y >= 0 and _objCell.x < _w and _objCell.y < _h:
			if _gridFootprints.has(_objCell):
				for _rawOff in _gridFootprints[_objCell]:
					var _off: Vector2i = _rawOff
					var _blocked := _objCell + _off
					if WORLD_LOGIC.InBounds(_blocked, _w, _h):
						_grid.set_point_solid(_blocked, true)
			else:
				_grid.set_point_solid(_objCell, true)
	var _gridObjects := Time.get_ticks_usec() - _t0
	_t0 = Time.get_ticks_usec()
	WORLD_LOGIC.GatePassages(_objects, _grid, _w, _h, Vector2i(-1, -1))
	var _gridGates := Time.get_ticks_usec() - _t0
	_out["gridUpdateMs"] = Ms(_gridUpdate)
	_out["gridDeepWaterMs"] = Ms(_gridDeep)
	_out["gridCellsMs"] = Ms(_gridCells)
	_out["gridObjectsMs"] = Ms(_gridObjects)
	_out["gridGatesMs"] = Ms(_gridGates)
	_out["gridTotalMs"] = Ms(_gridUpdate + _gridDeep + _gridCells + _gridObjects + _gridGates)

	_scratch.free()

	var _total := float(_out["groundTotalMs"]) + float(_out["layersTotalMs"]) \
		+ float(_out["minimapTotalMs"]) + float(_out["specsTotalMs"]) + float(_out["gridTotalMs"])
	_out["buildTotalMs"] = _total
	print("")
	print("=== BUILD %s objects=%d specs=%d(cells %d) footprints=%d" % [
		label, _objects.size(), _specTotal, _specCells, _gridFootprints.size()])
	print("ground  pixels %.1fms + texture %.1fms = %.1fms" % [
		_out["groundPixelsMs"], _out["groundTextureMs"], _out["groundTotalMs"]])
	print("layers  fog %.1fms + range %.1fms = %.1fms" % [
		_out["layersFogConfigureMs"], _out["layersRangeImageMs"], _out["layersTotalMs"]])
	print("minimap %.1fms" % float(_out["minimapTotalMs"]))
	print("specs   trees %.1fms(max row %.2fms) + objects %.1fms = %.1fms" % [
		_out["specsTreeRowsMs"], _out["specsTreeRowMaxMs"],
		_out["specsObjectsMs"], _out["specsTotalMs"]])
	print("grid    update %.1f + deep %.1f + cells %.1f + objects %.1f + gates %.1f = %.1fms" % [
		_out["gridUpdateMs"], _out["gridDeepWaterMs"], _out["gridCellsMs"],
		_out["gridObjectsMs"], _out["gridGatesMs"], _out["gridTotalMs"]])
	print("build total %.1fms" % _total)
	return _out


func SpecCountOfType(stream: STREAM_LAYER, type: String) -> int:
	var _count := 0
	var _specs: Dictionary = stream.Specs()
	for _cellKey in _specs.keys():
		for _rawSpec in _specs[_cellKey]:
			if str((_rawSpec as Dictionary).get("type", "")) == type:
				_count += 1
	return _count


func Ms(us: int) -> float:
	return float(us) / 1000.0


func DummyControl() -> Control:
	return Control.new()


func DummyTextureRect() -> TextureRect:
	return TextureRect.new()


func DummyPanel() -> Panel:
	return Panel.new()


func DummyLabel() -> Label:
	return Label.new()


func DummyAspect() -> AspectRatioContainer:
	return AspectRatioContainer.new()


## 照抄 WorldView._alpha_image：首见贴图取原图，解压，缩到 96×96 后按实例 id 缓存。
func ProbeAlphaImage(texture: Texture2D) -> Image:
	var _key := texture.get_instance_id()
	if alphaImages.has(_key):
		return alphaImages[_key]
	var _source := texture.get_image()
	var _image: Image = null
	if _source != null and not _source.is_empty():
		_image = _source.duplicate()
		if _image.is_compressed():
			_image.decompress()
		_image.resize(ALPHA_GRID, ALPHA_GRID, Image.INTERPOLATE_BILINEAR)
	alphaImages[_key] = _image
	return _image


## 照抄 WorldView._alpha_at：物件件算建筑/山石 footprint 时的 alpha 采样回调。
func ProbeAlphaAt(texture: Texture2D, drawn: Rect2, local: Vector2) -> float:
	if texture == null or drawn.size.x <= 0.0 or drawn.size.y <= 0.0:
		return 1.0
	if not drawn.has_point(local):
		return 0.0
	var _image := ProbeAlphaImage(texture)
	if _image == null or _image.is_empty():
		return 1.0
	var _uv := (local - drawn.position) / drawn.size
	var _px := clampi(int(_uv.x * float(_image.get_width())), 0, _image.get_width() - 1)
	var _py := clampi(int(_uv.y * float(_image.get_height())), 0, _image.get_height() - 1)
	return _image.get_pixel(_px, _py).a


func NoopSoftShadow(_a: Variant = null, _b: Variant = null, _c: Variant = null) -> GradientTexture2D:
	return GradientTexture2D.new()


func NoopApplyAlpha(_a: Variant = null, _b: Variant = null) -> void:
	pass


func NoopResort(_a: Variant = null) -> void:
	pass
