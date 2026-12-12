extends Node

## 树风摆探针（消息驱动版）：真实生成 128×128 图 + 真实仓库 + 真实流式件，
## 走真实消息 Topics.WEATHER_WIND，不加载整个世界。
## 断言：
##  1) 每棵树的相位/摆幅/风强写在自己的实例槽上；相位只由格子+池 key 决定（跨进出视野稳定），
##     平移 MapRoot（模拟镜头跟角色）不会改任何实例参数；
##  2) 风域消息只给圈内的树风强，圈外为 0；包络/快档按消息淡变，到位后停掉 _process；
##  3) 风停消息把在视野里的每棵树风强清零；
##  4) shader 源码里没有 MODEL_MATRIX / 屏幕坐标（防回归）；
##  5) 天气件 update_runtime 发出的真实消息能让流式件里的树起摆/换档/停摆（两端合练）。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> res://tests/TreeWindProbe.tscn

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const WORLD_STORE := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")
const STREAM_LAYER := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const WEATHER_LAYER_SCRIPT := preload("res://Assets/Scripts/Adventure/WeatherLayer.gd")
const POOL_MGR := preload("res://Assets/Scripts/Pool/PoolMgr.gd")
const NODE_POOL_SERVICE := preload("res://Assets/Scripts/Pool/NodePoolService.gd")

const MAP_W := 128
const MAP_H := 128
const TILE := Vector2(176.0, 88.0)
const WIND_RADIUS_CELLS := 6.0
const CELL_DIAGONAL := 98.39

var passCount := 0
var fail := 0
var stream = null
var mapRoot: Node2D = null


class WindEventsStub extends RefCounted:
	var zones: Array = []
	func ActiveWeather() -> Array:
		return zones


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
	Check(WEATHER_LAYER_SCRIPT != null, "weather_layer.gd 编译通过")
	var _opts := {
		"width": MAP_W, "height": MAP_H, "players": 1,
		"water": 0.2, "rock": 0.08, "forest": 0.16, "sea": 0.5,
		"zoneLandCells": GEN.ZONE_LAND_CELLS_DEFAULT,
		"seed": 20261114,
		"contentMode": "fixed",
		"monsterRespawnDays": 7,
		"fixedMonsters": [],
	}
	var _map: Dictionary = GEN.Generate(_opts)
	var _store = WORLD_STORE.new()
	_store.LoadFrom(_map.get("objects", []))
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

	stream = STREAM_LAYER.new()
	add_child(stream)
	stream.Setup(_objectsLayer, _fog, POOL_MGR.Instance, TILE.x, TILE.y, TILE,
		0.5, 8, {}, Color(0.4, 0.38, 0.36), Vector2(150, 176), 0.8,
		func(_path: String) -> Texture2D: return null,
		func(_icon: String) -> Texture2D: return null,
		func() -> Texture2D: return null,
		func(size: Vector2, _tex: Texture2D, pos: Vector2) -> Rect2: return Rect2(pos, size),
		func(_tex: Texture2D, _drawn: Rect2, _local: Vector2) -> float: return 0.0,
		func(_token: Control) -> void: pass,
		func() -> void: pass)
	stream.ConfigureMap(_map, MAP_W, MAP_H, _mapRoot, _mapClip,
		_store.ByCell(), _store.Footprints(), {}, {}, _store)
	await stream.BuildObjectsStaged()

	_mapRoot.scale = Vector2(0.5, 0.5)
	_mapRoot.position = Vector2(640.0, 360.0) - WORLD_LOGIC.CellCenter(Vector2i(64, 64), MAP_H, TILE) * 0.5
	stream.UpdateStreaming(true)
	await PumpStream()
	for _cell in stream.CellTokens().keys():
		_fog.explored[_cell] = true

	var _mat: ShaderMaterial = stream.get("windMaterial")
	Check(_mat != null, "流式件自建风摆材质")

	# —— 1) 找两棵相距足够远的树 ——
	var _treeCells: Array = []
	for _rawCell in stream.CellTokens().keys():
		var _cell: Vector2i = _rawCell
		if STREAM_LAYER.ForestTreeHash(_map, _cell) >= 0:
			var _token := (stream.CellTokens()[_cell] as Array)[0] as Control
			if _token != null and _token.get_node_or_null("Sprite") != null:
				_treeCells.append(_cell)
	Check(_treeCells.size() >= 2, "可视窗里至少两棵树（实测 %d）" % _treeCells.size())
	if _treeCells.size() < 2:
		Finish()
		return
	var _nearCell: Vector2i = _treeCells[0]
	var _nearPx := WORLD_LOGIC.CellCenter(_nearCell, MAP_H, TILE)
	var _farCell: Vector2i = _treeCells[0]
	var _farDist := 0.0
	for _rawCell in _treeCells:
		var _cell: Vector2i = _rawCell
		var _d := WORLD_LOGIC.CellCenter(_cell, MAP_H, TILE).distance_to(_nearPx)
		if _d > _farDist:
			_farDist = _d
			_farCell = _cell
	Check(_farDist > WIND_RADIUS_CELLS * CELL_DIAGONAL * 2.0,
		"标本两树距离足够（%.0f 像素）" % _farDist)

	var _nearSprite := SpriteAt(_nearCell)
	var _farSprite := SpriteAt(_farCell)
	Check(_nearSprite != null and _farSprite != null, "两棵树都拿到 Sprite")
	if _nearSprite == null or _farSprite == null:
		Finish()
		return
	Check(_nearSprite.material == _mat, "树挂着共享风摆材质")
	var _pxNear: float = _nearSprite.get_instance_shader_parameter("sway_px")
	var _phaseNear: float = _nearSprite.get_instance_shader_parameter("sway_phase")
	var _phaseFar: float = _farSprite.get_instance_shader_parameter("sway_phase")
	Check(_pxNear > 0.0, "每棵树有摆幅（%.1f 像素）" % _pxNear)
	Check(absf(_phaseNear - _phaseFar) > 0.05, "两棵树相位不同步（%.2f / %.2f）" % [_phaseNear, _phaseFar])

	var _expectPhase := PhaseFor(_nearCell, StringName((stream.Specs()[_nearCell][0] as Dictionary).get("key", &"")))
	Check(is_equal_approx(_phaseNear, _expectPhase),
		"相位 = 格子+树种散列（%.4f / 期望 %.4f）" % [_phaseNear, _expectPhase])

	# —— 2) 平移 MapRoot（角色移动 → 镜头跟随）不改任何实例参数 ——
	_mapRoot.position += Vector2(53.0, -21.0)
	await get_tree().process_frame
	Check(is_equal_approx(_nearSprite.get_instance_shader_parameter("sway_phase"), _phaseNear)
			and is_equal_approx(_nearSprite.get_instance_shader_parameter("sway_px"), _pxNear),
		"平移镜头后树的相位/摆幅不变")

	# —— 3) 风域消息：只给圈内树风强 ——
	var _center := WORLD_LOGIC.CellCenter(_nearCell, MAP_H, TILE)
	var _radiusPx := WIND_RADIUS_CELLS * CELL_DIAGONAL
	Kernel.Events.Dispatch(Topics.WEATHER_WIND, {
		"zones": [{"center": _center, "radius": _radiusPx, "soft": _radiusPx * 0.22, "amplitude": 1.5}],
		"moderate": false, "dir": 1.0,
	})
	var _nearStrength: float = _nearSprite.get_instance_shader_parameter("sway_strength")
	var _farStrength: float = _farSprite.get_instance_shader_parameter("sway_strength")
	Check(is_equal_approx(_nearStrength, 1.5), "圈内树风强 = 档位倍率（%.2f）" % _nearStrength)
	Check(is_zero_approx(_farStrength), "圈外树风强 = 0（%.2f）" % _farStrength)
	Check(is_equal_approx(float(_mat.get_shader_parameter("wind_dir")), 1.0), "消息里的风向落进材质")

	# 包络淡入：直接推进 _process（无头帧率不可控，按秒喂最稳）。
	for _i in 20:
		stream._process(0.25)
	var _env: float = _mat.get_shader_parameter("wind")
	Check(is_equal_approx(_env, 1.0), "包络淡到满档（%.2f）" % _env)
	Check(not stream.is_processing(), "包络到位后停掉逐帧推进")
	var _fastOff: float = _mat.get_shader_parameter("wind_fast")
	Check(is_zero_approx(_fastOff), "微风档快档混合权重 = 0（%.2f）" % _fastOff)

	# 中风 → 快档权重淡到 1；风停 → 包络落回 0 且风强清零。
	Kernel.Events.Dispatch(Topics.WEATHER_WIND, {
		"zones": [{"center": _center, "radius": _radiusPx, "soft": _radiusPx * 0.22, "amplitude": 3.0}],
		"moderate": true, "dir": -1.0,
	})
	for _i in 10:
		stream._process(0.25)
	Check(is_equal_approx(float(_mat.get_shader_parameter("wind_fast")), 1.0), "中风快档权重淡到 1")
	Check(is_equal_approx(float(_nearSprite.get_instance_shader_parameter("sway_strength")), 3.0),
		"中风消息把圈内树风强换成 3.0")

	Kernel.Events.Dispatch(Topics.WEATHER_WIND, {"zones": [], "moderate": false, "dir": -1.0})
	# 停风按最后一档的满档时长收（中风 3.0 → 0.4/3.0 每秒，7.5 秒收完）。
	for _i in 40:
		stream._process(0.25)
	Check(is_zero_approx(float(_mat.get_shader_parameter("wind"))), "风停包络落回 0")
	Check(is_zero_approx(float(_nearSprite.get_instance_shader_parameter("sway_strength"))),
		"风停把在视野里的树风强清零")

	# —— 4) 相位跨进出视野稳定（同一格同一棵树，回池再挂相位不变） ——
	stream.ReleaseCell(_nearCell)
	stream.AcquireCell(_nearCell)
	var _again := SpriteAt(_nearCell)
	Check(_again != null and is_equal_approx(_again.get_instance_shader_parameter("sway_phase"), _phaseNear),
		"同一格重新挂 token 相位不变")

	# —— 5) shader 不再读屏幕坐标 ——
	var _shaderSrc := FileAccess.get_file_as_string("res://Assets/Resources/Shaders/WeatherWind.gdshader")
	Check(not _shaderSrc.contains("MODEL_MATRIX["), "风摆 shader 不读 MODEL_MATRIX（屏幕坐标）")
	Check(_shaderSrc.contains("instance uniform float sway_phase"),
		"相位走每棵树的实例槽")

	# —— 6) 两端合练：天气件 update_runtime 发真实消息，流式件里的树跟着变 ——
	var _events := WindEventsStub.new()
	_events.zones = [{"kind": "lightWind", "cell": _nearCell, "radius": 6, "until": 999999.0}]
	var _weather = WEATHER_LAYER_SCRIPT.new()
	_weather.set("mapW", MAP_W)
	_weather.set("mapH", MAP_H)
	_weather.set("tile", TILE)
	_weather.set("worldEvents", _events)
	_weather.call("UpdateRuntime", Vector2i(64, 64))
	Check(is_equal_approx(float(_again.get_instance_shader_parameter("sway_strength")), 1.5),
		"天气件消息 → 圈内树风强（微风 1.5）")
	_events.zones = [{"kind": "moderateWind", "cell": _nearCell, "radius": 6, "until": 999999.0}]
	_weather.call("UpdateRuntime", Vector2i(64, 64))
	for _i in 10:
		stream._process(0.25)
	Check(is_equal_approx(float(_again.get_instance_shader_parameter("sway_strength")), 3.0),
		"换中风 → 圈内树风强 3.0")
	Check(is_equal_approx(float(_mat.get_shader_parameter("wind_fast")), 1.0),
		"换中风 → 快档权重淡到 1")
	_events.zones = []
	_weather.call("UpdateRuntime", Vector2i(64, 64))
	for _i in 40:
		stream._process(0.25)
	Check(is_zero_approx(float(_again.get_instance_shader_parameter("sway_strength"))),
		"排班风停 → 圈内树风强清零")
	Check(is_zero_approx(float(_mat.get_shader_parameter("wind"))), "排班风停 → 包络落回 0")
	_weather.free()

	stream.Teardown()
	Check(stream.CellTokens().is_empty(), "teardown 清 token")
	Finish()


func SpriteAt(cell: Vector2i) -> TextureRect:
	var _tokens: Array = stream.CellTokens().get(cell, [])
	for _raw in _tokens:
		var _token := _raw as Control
		if _token == null or not is_instance_valid(_token):
			continue
		var _sprite := _token.get_node_or_null("Sprite") as TextureRect
		if _sprite != null:
			return _sprite
	return null


## 与流式件同一口径：fposmod(sin(x*12.9898+y*78.233+key*0.137)*43758.5453, 1) * TAU
func PhaseFor(cell: Vector2i, key: StringName) -> float:
	var _seed := float(cell.x) * 12.9898 + float(cell.y) * 78.233 + float(hash(key) % 997) * 0.137
	return fposmod(sin(_seed) * 43758.5453, 1.0) * TAU


func PumpStream() -> void:
	var _deadline := Time.get_ticks_msec() + 20000
	while stream.IsStreaming() and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
		stream.UpdateStreaming()


func Check(ok: bool, text: String) -> void:
	if ok:
		passCount += 1
		print("PASS ", text)
	else:
		fail += 1
		print("FAIL ", text)


func Finish() -> void:
	print("TREE_WIND_PROBE done pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)