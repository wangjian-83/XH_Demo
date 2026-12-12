extends Node

## 雷只认玩家脚下的雨（口径 2026-11-10，撤销 11-03 的"雷跟雨走、不跟玩家走"）：
## 1) 直接调灾害件 trigger_disaster_at(&"thunder", 可见陆地格, 2)：
##    地面烧成焦土（tiles 变 RUIN、type_image/小地图跟着变）、落点立绘压暗；
##    但 5×5 可走性一格不动——雷击效果要留，雷击区域必须能走（11-10 用户口径）；
##    把 token 收回再取回，重进视野也要是暗的。
##    另验火山：岩浆格必须全部封路（不在岩浆上的格子保持原样）。
## 2) 晴天（排班里一片雨都没有、勾全 false）：flash 层 visible=false、area_on=0、
##    _bolt_timer 归零、一次不 emit、地图上不多出一格焦土。
## 3) 玩家淋着雨 + 该档勾 lightning / 不勾 thunder：flash 层可见、屏幕照闪，但一次都不劈
##    （0 焦土），且 bolt_x=-1——闪屏是全屏白闪，天上不出现任何白光（11-02 用户口径）。
##    遮罩钉在玩家正淋着的那片雨上（半径=那片雨、圆心跟着镜头），雨没覆盖的地方不亮。
## 4) 玩家淋着雨 + 勾 thunder：闪电事件里按 Editor 的"触发几率"摇一次，摇中就在玩家
##    这片雨的圈内落一格，但一次闪电最多产出一个雷击效果。
##    · 几率 1.0：第一次闪电就劈，白光画在同一格、镜头移动时仍贴住那一格；
##    · 几率 0.0：连闪几十次一刀不劈，但屏幕仍在闪（闪不依赖雷）；
##    · 几率 0.25：多次闪电的命中率落在二项分布的合理带内（不是"必劈"也不是"零劈"）。
##    落点只要求在雨圈内 + 在地图内，屏外照劈（11-03 撤掉"必须在屏内"那条）。
## 5) 雨 + 两个勾选都 false：flash 不可见、area_on=0、计时 0、0 出手、0 焦土。
##    只勾 thunder 不勾 lightning 也算 false——没有闪电就没有摇骰时机。
## 6) 排班：weather_pool / weather_sets / 随机周期里都不再生成独立 thunder 天气；
##    _spawn_weather("thunder") 与 _fire("thunder") 也一次都不落灾，其余灾害照发。
##    另：thunder_chance() 必须读 random_params.thunder.chance，没配时 8%。
## 7) 玩家在干地、雨在地图另一头：不闪、不劈、不报世界事件、闪层整层关；
##    同一片雨挪到玩家脚下：闪与劈当场恢复。两片雨同时在时只有玩家淋着的那片有资格，
##    远处那片即使勾满也不参与摇骰；每次闪电仍然最多一格、只报一条。
## 任何一条不过都打印 FIRST DIFF 并以退出码 1 结束。

const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const DISASTER_LAYER := preload("res://Assets/Scripts/Adventure/DisasterLayer.gd")
const WEATHER_LAYER := preload("res://Assets/Scripts/Adventure/WeatherLayer.gd")
const EVENT_RUNTIME := preload("res://Assets/Scripts/Adventure/WorldEventRuntime.gd")

## 几率 1.0 时第一次闪电就该劈；给几次余量防止候选为空。
const STRIKE_ATTEMPTS := 50
## 天气节拍：每次推 6 秒，正好一个闪电周期。
const TICK_SECONDS := 6.0
## 不下雨的观察拍数：够走完几十个闪电周期。
const IDLE_TICKS := 40
## 几率 0.25 的统计段：闪电次数与允许的命中区间。
const STAT_EVENTS := 400
const STAT_CHANCE := 0.25
const STAT_LOW := 0.15
const STAT_HIGH := 0.37

var view: Node = null
var frames := 0
var started := false
var failures: Array[String] = []
var strikeHits := 0
var strikeCells: Array[Vector2i] = []


## 排班件替身：weather = 正在下的每一片雨（kind/cell/radius），雷的雨片名单从这里来；
## rain = 三档雨各自的闪电/雷击勾选，chance = Editor 的雷击触发几率。
class StubEvents:
	var rain: Dictionary = {}
	var weather: Array = []
	var chance := 0.08
	var reported: Array[String] = []

	func ActiveWeather() -> Array:
		return weather

	func ThunderChance() -> float:
		return chance

	func ReportDisaster(kind: String, _cell: Vector2i, _radius: int = 0) -> void:
		reported.append(kind)

	func RainFlags(kind: String) -> Dictionary:
		return rain.get(kind, {})

	func RainAllowsLightning(kind: String) -> bool:
		var _entry: Dictionary = rain.get(kind, {})
		return bool(_entry.get("lightning", false))

	func RainAllowsThunder(kind: String) -> bool:
		var _entry: Dictionary = rain.get(kind, {})
		return bool(_entry.get("thunder", false))


## 独立排班件用的记录器：落点固定给测试格，触发只记种类。
class Recorder:
	var at := Vector2i.ZERO
	var fired: Array = []

	func PickWeather(_rng: RandomNumberGenerator) -> Vector2i:
		return at

	func PickDisaster(_rng: RandomNumberGenerator, _kind: String) -> Vector2i:
		return at

	func Trigger(kind: StringName, _cell: Vector2i, _radius: int, _hours: float) -> void:
		fired.append(String(kind))


func _ready() -> void:
	# 底座先起，再装世界（与 _disaster_probe 同一入口）。
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > 20000:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Check(ok: bool, label: String, detail: String) -> void:
	if ok:
		print("PASS %s" % label)
		return
	failures.append("%s | %s" % [label, detail])
	print("FAIL %s | %s" % [label, detail])


func ShaderFloat(layer: ColorRect, param: String) -> float:
	if layer == null:
		return INF
	var _material := layer._material as ShaderMaterial
	if _material == null:
		return INF
	var _value: Variant = _material.get_shader_parameter(param)
	if _value == null:
		return INF
	return float(_value)


func OnStrike(cell: Vector2i) -> void:
	strikeHits += 1
	strikeCells.append(cell)


## 造一片正在下的雨（和排班件 active_weather 里同形状）：cell = 雨圈中心格，cells = 半径格数。
func Patch(kind: String, cell: Vector2i, cells: int) -> Dictionary:
	return {"kind": kind, "cell": cell, "radius": cells, "until": 9999.0, "power": 1.0}


## 把"正在下的雨片"喂给天气件并刷一次名单，再把闪层的门与遮罩推一拍。
## 雷的资格如今只看玩家脚下：update_runtime 会从 hero 位置重算名单，所以每换一次用例都要重刷。
func Prime(weather: Node, stub: StubEvents, patches: Array, hero: Vector2i) -> void:
	stub.weather = patches
	weather.call("UpdateRuntime", hero)
	weather.call("RefreshFlashArea")


func CountKind(entries: Array, kind: String) -> int:
	var _count := 0
	for _raw in entries:
		if str((_raw as Dictionary).get("kind", "")) == kind:
			_count += 1
	return _count


func Run() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var _sim = view.get("loader").get("sim")
	var _map: Dictionary = _sim.WorldMap()
	if _map.is_empty():
		print("FAIL map_empty")
		get_tree().quit(1)
		return
	var _w: int = int(_sim.get("MapW"))
	var _h: int = int(_sim.get("MapH"))
	var _hero: Vector2i = view.get("HeroView").get("HeroCell")
	var _disaster: Node = view.get("loader").get("DISASTER_LAYER")
	var _weather: Node = view.get("WEATHER_LAYER")
	var _stream: Node = view.get("loader").get("ObjectStream")
	var _root: Node2D = view.get("MapRoot")
	var _clip: Control = view.get("MapClip")
	if _disaster == null or _weather == null or _stream == null or _root == null or _clip == null:
		print("FAIL layer_missing disaster=%s weather=%s stream=%s root=%s clip=%s" % [
			str(_disaster), str(_weather), str(_stream), str(_root), str(_clip)])
		get_tree().quit(1)
		return

	var _tile: Vector2 = _weather.get("tile")
	var _zoom: float = float(_weather.get("CameraZoom"))
	var _visible := WORLD_LOGIC.VisibleCellRect(_root.position, _clip.size, _w, _h, _tile, _zoom, 0)
	print("PROBE map=%dx%d hero=%s clip=%s visible=%s" % [_w, _h, str(_hero), str(_clip.size), str(_visible)])

	# —— 1) 落灾：挑一个屏幕内的陆地格，最好有立绘（被击物体要能当场断言）——
	var _tokens: Dictionary = _stream.call("CellTokens")
	var _target := Vector2i(-1, -1)
	var _best := 1 << 30
	for _rawCell in _tokens.keys():
		var _cell: Vector2i = _rawCell
		if not _visible.has_point(_cell):
			continue
		var _terrain := WORLD_LOGIC.TerrainAt(_map, _cell)
		if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.RUIN:
			continue
		var _d := absi(_cell.x - _hero.x) + absi(_cell.y - _hero.y)
		if _d < _best:
			_best = _d
			_target = _cell
	if _target.x < 0:
		# 视野里一件立绘都没有（空图/全水）：退化成任意可见陆地格，压暗那两条标 SKIP。
		for _y in range(_visible.position.y, _visible.position.y + _visible.size.y):
			for _x in range(_visible.position.x, _visible.position.x + _visible.size.x):
				var _cell := Vector2i(_x, _y)
				var _terrain := WORLD_LOGIC.TerrainAt(_map, _cell)
				if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.RUIN:
					continue
				var _d := absi(_cell.x - _hero.x) + absi(_cell.y - _hero.y)
				if _d < _best:
					_best = _d
					_target = _cell
	if _target.x < 0:
		print("FAIL no_land_cell visible=%s" % str(_visible))
		get_tree().quit(1)
		return

	var _image: Image = _disaster.get("typeImage")
	var _typeTexture: ImageTexture = _disaster.get("typeTexture")
	var _miniTexture: TextureRect = view.get("HudView").get("MiniTexture")
	var _ground: ColorRect = view.get("ground")
	if _image == null:
		print("FAIL type_image_null")
		get_tree().quit(1)
		return
	var _rows: Array = _map.get("tiles", [])
	var _row: Array = _rows[_target.y]
	var _terrainBefore := int(_row[_target.x])
	var _pixelBefore := _image.get_pixel(_target.x, _target.y)
	var _hasTokensBefore := not (_tokens.get(_target, []) as Array).is_empty()
	print("PROBE target=%s terrain_before=%d pixel_before=%s tokens=%d visible=%s" % [
		str(_target), _terrainBefore, str(_pixelBefore),
		(_tokens.get(_target, []) as Array).size(), str(_visible)])

	# 雷击前的可走性快照（5×5，雷击震区半径 2）：雷击只加附加效果，可走性一格不许变。
	var _grid: AStarGrid2D = view.get("loader").get("grid")
	var _solidBefore: Dictionary = {}
	for _dy in range(-2, 3):
		for _dx in range(-2, 3):
			var _snap := _target + Vector2i(_dx, _dy)
			if WORLD_LOGIC.InBounds(_snap, _w, _h):
				_solidBefore[_snap] = _grid.is_point_solid(_snap)

	_disaster.call("TriggerDisasterAt", &"thunder", _target, 2)

	var _terrainAfter := WORLD_LOGIC.TerrainAt(_map, _target)
	var _scorched: Dictionary = _disaster.get("scorched")
	var _pixelAfter := _image.get_pixel(_target.x, _target.y)
	var _newlySolid := 0
	for _rawCell in _solidBefore.keys():
		var _snap: Vector2i = _rawCell
		if not bool(_solidBefore[_snap]) and _grid.is_point_solid(_snap):
			_newlySolid += 1
	print("PROBE after terrain=%d pixel=%s scorched_cells=%d has_target=%s newly_solid=%d" % [
		_terrainAfter, str(_pixelAfter), _scorched.size(), str(_scorched.has(_target)), _newlySolid])
	# 雷击效果要留：地面换成焦土（废墟）；但可走性一格不动（11-10 用户口径）。
	Check(_terrainAfter == ADVENTURE_MODEL_DEFINE.RUIN, "tilesRuin",
		"terrain=%d expected=%d（雷击地面要变焦土）" % [
			_terrainAfter, ADVENTURE_MODEL_DEFINE.RUIN])
	Check(_scorched.has(_target), "scorchedRecord", "scorched_cells=%d" % _scorched.size())
	Check(absf(_pixelAfter.r - 10.0 / 255.0) < 0.002 and _pixelAfter.g < 0.01
		and _pixelAfter.b < 0.01, "typeImagePixel",
		"after=%s expected_r=%.4f" % [str(_pixelAfter), 10.0 / 255.0])
	Check(_pixelAfter != _pixelBefore, "typeImageChanged",
		"before=%s after=%s" % [str(_pixelBefore), str(_pixelAfter)])
	Check(_newlySolid == 0, "thunderKeepsWalkable",
		"%d 格被雷击后从可走变成实心（雷击不许改可走性）" % _newlySolid)
	# 贴图回读在 headless 下拿不到像素（dummy 渲染器），读到空图只打 SKIP，
	# 硬断言留在 _type_image（灾件自己写的那份）上。
	if _typeTexture != null:
		var _texImage := _typeTexture.get_image()
		if _texImage != null and _texImage.get_width() > 0:
			print("INFO type_texture_pixel=%s" % str(_texImage.get_pixel(_target.x, _target.y)))
		else:
			print("SKIP type_texture_pixel: 贴图回读为空（headless）")
	else:
		Check(false, "typeTexturePixel", "type_texture is null")

	# 小地图色表：10 号 = 废墟（fog_minimap_layer.SetupMinimap 的 colors 第 11 项）。
	var _fogText := FileAccess.get_file_as_string(
		"res://Assets/Scripts/Adventure/FogMinimapLayer.gd")
	Check(_fogText.contains("Color(\"787068\")"), "minimapColorTable",
		"Color(\"787068\") missing for terrain 10")
	var _miniMaterial: ShaderMaterial = null
	if _miniTexture != null:
		_miniMaterial = _miniTexture.material as ShaderMaterial
	var _miniBase: Texture2D = null
	if _miniMaterial != null:
		_miniBase = _miniMaterial.get_shader_parameter("base_map") as Texture2D
	if _miniBase != null:
		var _miniImage := _miniBase.get_image()
		if _miniImage != null and _miniImage.get_width() > 0:
			# 雷击地面变焦土：小地图底图（shader 的 base_map）这一格要同步成废墟色。
			var _miniPx := _miniImage.get_pixel(_target.x, _target.y)
			var _ruinPx := Color("787068")
			Check(absf(_miniPx.r - _ruinPx.r) < 0.01 and absf(_miniPx.g - _ruinPx.g) < 0.01
					and absf(_miniPx.b - _ruinPx.b) < 0.01, "minimapRuinColor",
				"minimap_pixel=%s expected=%s" % [str(_miniPx), str(_ruinPx)])
		else:
			print("SKIP minimap_ruin_color: 贴图回读为空（headless）")
	else:
		Check(false, "minimapColor", "mini_texture.material/base_map is null")

	# 地面 shader 的废墟贴图必须真的挂上（雷击/地震换地表时用）。
	var _groundMaterial: ShaderMaterial = null
	if _ground != null:
		_groundMaterial = _ground.material as ShaderMaterial
	var _ruinTex: Variant = null
	if _groundMaterial != null:
		_ruinTex = _groundMaterial.get_shader_parameter("tex_ruin")
	Check(_ruinTex is Texture2D, "groundTexRuin", "tex_ruin=%s" % str(_ruinTex))
	# 地形号 10 必须真的走到废墟分支，别落到 else 的泥土兜底。
	var _shaderText := FileAccess.get_file_as_string(
		"res://Assets/Resources/Shaders/IsoGround.gdshader")
	Check(_shaderText.contains("t == 10") and _shaderText.contains("tex_ruin"),
		"shaderRuinBranch", "t==10/tex_ruin missing")

	# —— 火山：岩浆格必须封路（11-10 用户口径）；不在岩浆上的格子保持原样 ——
	var _lavaCenter := Vector2i(-1, -1)
	var _lavaBest := 1 << 30
	for _y in range(_visible.position.y, _visible.position.y + _visible.size.y):
		for _x in range(_visible.position.x, _visible.position.x + _visible.size.x):
			var _c := Vector2i(_x, _y)
			var _t := WORLD_LOGIC.TerrainAt(_map, _c)
			if _t == ADVENTURE_MODEL_DEFINE.WATER or _t == ADVENTURE_MODEL_DEFINE.RUIN \
					or _t == ADVENTURE_MODEL_DEFINE.LAVA:
				continue
			var _d := absi(_c.x - _hero.x) + absi(_c.y - _hero.y)
			if _d >= 7 and _d < _lavaBest:
				_lavaBest = _d
				_lavaCenter = _c
	if _lavaCenter.x >= 0:
		_disaster.call("TriggerDisasterAt", &"volcano", _lavaCenter, 3)
		var _lavaTotal := 0
		var _lavaWalkable := 0
		for _dy in range(-3, 4):
			for _dx in range(-3, 4):
				var _c := _lavaCenter + Vector2i(_dx, _dy)
				if not WORLD_LOGIC.InBounds(_c, _w, _h):
					continue
				if WORLD_LOGIC.TerrainAt(_map, _c) != ADVENTURE_MODEL_DEFINE.LAVA:
					continue
				_lavaTotal += 1
				if not _grid.is_point_solid(_c):
					_lavaWalkable += 1
		print("PROBE volcano center=%s lava=%d walkable=%d" % [
			str(_lavaCenter), _lavaTotal, _lavaWalkable])
		Check(_lavaTotal > 0 and _lavaWalkable == 0, "volcanoLavaSolid",
			"lava=%d walkable=%d（岩浆格必须全部封路）" % [_lavaTotal, _lavaWalkable])
	else:
		print("SKIP volcano_lava_solid: 视野里找不到离英雄 7 格外的陆地格")

	# —— 立绘压暗：落点当场暗，收回 token 后再取回还是暗（_scorched 保障重进视野）——
	var _liveTokens: Array = (_stream.call("CellTokens") as Dictionary).get(_target, [])
	var _tintOk := not _liveTokens.is_empty()
	var _tintDetail := "tokens=%d" % _liveTokens.size()
	for _rawToken in _liveTokens:
		if not (_rawToken is Control) or not is_instance_valid(_rawToken):
			_tintOk = false
			_tintDetail += " invalid"
			continue
		var _mod: Color = (_rawToken as Control).modulate
		_tintDetail += " modulate=%s" % str(_mod)
		if absf(_mod.r - DISASTER_LAYER.SCORCHED_TINT.r) > 0.01 \
				or absf(_mod.g - DISASTER_LAYER.SCORCHED_TINT.g) > 0.01 \
				or absf(_mod.b - DISASTER_LAYER.SCORCHED_TINT.b) > 0.01:
			_tintOk = false
	if _hasTokensBefore:
		Check(_tintOk, "darkenLive", _tintDetail)
		_stream.call("ReleaseCell", _target)
		var _released: Dictionary = _stream.call("CellTokens")
		Check(not _released.has(_target), "darkenRelease", "still_has_tokens=%s" % str(_released.has(_target)))
		_stream.call("AcquireCell", _target)
		var _again: Dictionary = _stream.call("CellTokens")
		var _againTokens: Array = _again.get(_target, [])
		var _againOk := not _againTokens.is_empty()
		var _againDetail := "tokens=%d" % _againTokens.size()
		for _rawToken in _againTokens:
			if not (_rawToken is Control) or not is_instance_valid(_rawToken):
				_againOk = false
				continue
			var _mod: Color = (_rawToken as Control).modulate
			_againDetail += " modulate=%s" % str(_mod)
			if absf(_mod.r - DISASTER_LAYER.SCORCHED_TINT.r) > 0.01 \
					or absf(_mod.g - DISASTER_LAYER.SCORCHED_TINT.g) > 0.01 \
					or absf(_mod.b - DISASTER_LAYER.SCORCHED_TINT.b) > 0.01:
				_againOk = false
		Check(_againOk, "darkenReentry", _againDetail)
	else:
		print("SKIP darken_live/darken_reentry: target has no token (idle cell)")

	# —— 天气侧：闪与劈都从"玩家所在那档雨"自己的勾选来 ——
	var _flash: ColorRect = _weather.get("WeatherFlash")
	var _rainRect: ColorRect = _weather.get("WeatherRain")
	var _stub := StubEvents.new()
	_weather.set("worldEvents", _stub)
	strikeHits = 0
	strikeCells.clear()
	if not _weather.is_connected("LightningStrikeRequested", Callable(self, "OnStrike")):
		_weather.connect("LightningStrikeRequested", OnStrike)

	# 雨圈中心钉在英雄脚下、半径盖满整屏：只测门与链路，不测落点远近。
	var _circleCenter := WORLD_LOGIC.CellCenter(_hero, _h, _tile)
	var _circleRadius := 60.0 * WEATHER_LAYER.CELL_DIAGONAL
	var _wetEffect := {
		"center": _circleCenter,
		"radius": _circleRadius,
		"soft": 120.0,
		"strength": 1.0,
		"cell": _hero,
		"cells": 60,
		"power": 1.0,
	}
	var _wetKind := "moderateRain"
	var _allOff := {
		"lightRain": {"lightning": false, "thunder": false},
		"moderateRain": {"lightning": false, "thunder": false},
		"heavyRain": {"lightning": false, "thunder": false},
	}

	# —— 2) 晴天：排班里一片雨都没有 → 闪层关、不攒计时、不劈、不多焦土 ——
	_stub.rain = _allOff
	var _scorchedBefore := (_disaster.get("scorched") as Dictionary).size()
	var _thunderOnly := {"thunder": _wetEffect}
	_weather.set("weatherEffects", _thunderOnly)
	_weather.call("ApplyWeatherEffects", _thunderOnly)
	Prime(_weather, _stub, [], _hero)
	_weather.set("boltTimer", 0.0)
	var _clearVisible: bool = _flash != null and _flash.visible
	var _clearArea := ShaderFloat(_flash, "area_on")
	var _clearKind := str(_weather.get("rainKind"))
	for _i in IDLE_TICKS:
		_weather.call("UpdateWeatherFrame", TICK_SECONDS)
	var _clearTimer := float(_weather.get("boltTimer"))
	var _scorchedClear := (_disaster.get("scorched") as Dictionary).size()
	print("PROBE clear visible=%s area=%.3f kind=%s timer=%.2f strikes=%d scorched=%d->%d" % [
		str(_clearVisible), _clearArea, _clearKind, _clearTimer, strikeHits,
		_scorchedBefore, _scorchedClear])
	Check(_clearKind.is_empty(), "clearNoRainKind", "rain_kind=%s" % _clearKind)
	Check(not _clearVisible, "clearFlashHidden",
		"flash.visible=%s expected=false" % str(_clearVisible))
	Check(_clearArea <= 0.001, "clearFlashAreaOff",
		"area_on=%.3f expected 0" % _clearArea)
	Check(_clearTimer == 0.0, "clearNoTimer",
		"bolt_timer=%.2f expected=0" % _clearTimer)
	Check(strikeHits == 0, "clearNoStrike", "strikes=%d expected=0" % strikeHits)
	Check(_scorchedClear == _scorchedBefore, "clearNoDisaster",
		"scorched %d->%d" % [_scorchedBefore, _scorchedClear])
	Check(_stub.reported.is_empty(), "clearNoWorldEvent",
		"world_event=%s expected empty" % str(_stub.reported))

	# —— 3) 雨 + lightning=true / thunder=false：只闪不劈 ——
	var _flashOnly: Dictionary = _allOff.duplicate(true)
	_flashOnly[_wetKind] = {"lightning": true, "thunder": false}
	_stub.rain = _flashOnly
	var _wet := {}
	_wet[_wetKind] = _wetEffect
	_weather.set("weatherEffects", _wet)
	_weather.call("ApplyWeatherEffects", _wet)
	Prime(_weather, _stub, [Patch(_wetKind, _hero, 60)], _hero)
	_weather.set("boltTimer", 0.0)
	var _wetRainKind := str(_weather.get("rainKind"))
	var _wetStrikesBefore := strikeHits
	var _scorchedWet := (_disaster.get("scorched") as Dictionary).size()
	# 先直接起一次闪电-only 事件：屏幕要闪，但天上不许出现白光；再跑一段确认不劈。
	# 闪层的门在事件里才定（宿主雨片），所以可见性要在起事件之后读。
	_stub.reported.clear()
	_weather.call("StartLightningEvent")
	_weather.call("PushFlashEvent")
	var _wetVisible: bool = _flash != null and _flash.visible
	var _wetArea := ShaderFloat(_flash, "area_on")
	var _flashOnlyCell: Vector2i = _weather.get("boltCell")
	var _flashOnlyBolt := ShaderFloat(_flash, "boltX")
	var _flashOnlyStrikeTime := ShaderFloat(_flash, "strikeTime")
	_root.position.x += 64.0
	_weather.call("PushFlashEvent")
	var _movedBolt := ShaderFloat(_flash, "boltX")
	_root.position.x -= 64.0
	_weather.call("PushFlashEvent")
	for _i in IDLE_TICKS:
		_weather.call("UpdateWeatherFrame", TICK_SECONDS)
	var _flashOnlyStrikes := strikeHits - _wetStrikesBefore
	var _scorchedFlashOnly := (_disaster.get("scorched") as Dictionary).size()
	print("PROBE flash_only visible=%s area=%.3f kind=%s strikes=%d strike_time=%.3f bolt_x=%.3f cell=%s scorched=%d->%d" % [
		str(_wetVisible), _wetArea, _wetRainKind, _flashOnlyStrikes,
		_flashOnlyStrikeTime, _flashOnlyBolt, str(_flashOnlyCell),
		_scorchedWet, _scorchedFlashOnly])
	Check(_wetRainKind == _wetKind, "rainKindRecorded",
		"rain_kind=%s expected=%s" % [_wetRainKind, _wetKind])
	Check(_wetVisible, "rainFlashVisible", "flash.visible=false with rain+lightning")
	Check(_wetArea > 0.5, "rainFlashAreaOn", "area_on=%.3f expected 1" % _wetArea)
	# 闪层钉在这次闪电的宿主雨片上：遮罩半径 = 那片雨的半径（换算到屏幕像素），
	# 雨没覆盖的屏幕区域不许亮（11-03 口径）。
	var _wantRadius := 60.0 * WEATHER_LAYER.CELL_DIAGONAL * _zoom
	var _wantCenter := (_root.position
		+ WORLD_LOGIC.CellCenter(_hero, _h, _tile) * _zoom)
	var _flashCenter: Variant = (_flash.material as ShaderMaterial).get_shader_parameter("area_center")
	var _centerOk := _flashCenter is Vector2 and (_flashCenter as Vector2).distance_to(_wantCenter) < 0.5
	Check(absf(ShaderFloat(_flash, "area_radius") - _wantRadius) < 0.5 and _centerOk,
		"rainFlashMaskInRainCircle",
		"radius=%.1f expected %.1f center=%s expected %s（闪只能亮在雨圈里）" % [
			ShaderFloat(_flash, "area_radius"), _wantRadius, str(_flashCenter), str(_wantCenter)])
	# 雨门只管闪层：雨本身的显示不许被这一门连带关掉。
	Check(_rainRect != null and _rainRect.visible, "rainLayerVisible",
		"rain.visible=false with rain effect")
	Check(_flashOnlyStrikes == 0, "flashOnlyNoStrike",
		"strikes=%d expected=0 with thunder=false" % _flashOnlyStrikes)
	Check(_scorchedFlashOnly == _scorchedWet, "flashOnlyNoScorched",
		"scorched %d->%d" % [_scorchedWet, _scorchedFlashOnly])
	Check(_stub.reported.is_empty(), "flashOnlyNoWorldEvent",
		"world_event=%s expected empty" % str(_stub.reported))
	# 闪电-only：屏幕在闪（strike_time 有效），但白光必须关掉（bolt_x=-1）。
	Check(_flashOnlyStrikeTime >= 0.0, "flashOnlyStillFlashes",
		"strike_time=%.3f expected >=0（闪电是屏幕闪烁，不依赖雷）" % _flashOnlyStrikeTime)
	Check(_flashOnlyCell.x < 0, "flashOnlyNoCell",
		"bolt_cell=%s 应为空（只闪不劈不选落点）" % str(_flashOnlyCell))
	Check(_flashOnlyBolt < 0.0, "flashOnlyNoBolt",
		"bolt_x=%.3f 应为 -1（闪电不许画白光，白光是落雷）" % _flashOnlyBolt)
	Check(_movedBolt < 0.0, "flashOnlyBoltStaysOff",
		"镜头移动后 bolt_x=%.3f 仍应为 -1" % _movedBolt)

	# —— 4) 雨 + thunder=true：闪电事件里逐片摇几率，摇中的那片在自己圈内落一格 ——
	var _bothOn: Dictionary = _allOff.duplicate(true)
	_bothOn[_wetKind] = {"lightning": true, "thunder": true}
	_stub.rain = _bothOn
	_stub.chance = 1.0
	_stub.reported.clear()
	_weather.set("weatherEffects", _wet)
	_weather.call("ApplyWeatherEffects", _wet)
	Prime(_weather, _stub, [Patch(_wetKind, _hero, 60)], _hero)
	_weather.set("boltTimer", 0.0)
	strikeHits = 0
	strikeCells.clear()
	var _attempts := 0
	while strikeHits == 0 and _attempts < STRIKE_ATTEMPTS:
		_attempts += 1
		_weather.call("UpdateWeatherFrame", TICK_SECONDS)
	var _strikeVisible: bool = _flash != null and _flash.visible
	var _strikeTime := ShaderFloat(_flash, "strikeTime")
	var _boltX := ShaderFloat(_flash, "boltX")
	var _boltCell: Vector2i = _weather.get("boltCell")
	print("PROBE rain_strike chance=1.0 attempts=%d strikes=%d cells=%s bolt_cell=%s strike_time=%.3f bolt_x=%.4f" % [
		_attempts, strikeHits, str(strikeCells), str(_boltCell), _strikeTime, _boltX])
	Check(strikeHits > 0, "rainStrikeEmits", "attempts=%d strikes=0" % _attempts)
	Check(_attempts == 1, "rainStrikeFirstBolt",
		"attempts=%d expected 1 (几率 1.0 时第一道闪电就该劈)" % _attempts)
	Check(_strikeVisible, "rainStrikeFlashVisible", "flash.visible=false with rain+thunder")
	Check(_strikeTime >= 0.0, "rainStrikeSameEvent",
		"strike_time=%.3f expected>=0 (闪与劈必须同一次事件)" % _strikeTime)
	Check(strikeHits > 0 and strikeCells[0] == _boltCell, "strikeCellMatchesBolt",
		"strike=%s bolt_cell=%s (白光必须画在落灾那一格)" % [
			str(strikeCells[0]) if strikeHits > 0 else "none", str(_boltCell)])
	Check(_stub.reported.size() == 1 and _stub.reported[0] == "thunder",
		"strikeReportsWorldEventOnce",
		"world_event=%s expected [thunder]" % str(_stub.reported))
	if strikeHits > 0:
		var _hit: Vector2i = strikeCells[0]
		var _hitCenter := WORLD_LOGIC.CellCenter(_hit, _h, _tile)
		var _hitScorched: Dictionary = _disaster.get("scorched")
		var _hitTerrain := WORLD_LOGIC.TerrainAt(_map, _hit)
		print("PROBE hit=%s in_view=%s in_circle=%s terrain=%d scorched=%s" % [
			str(_hit), str(_visible.has_point(_hit)),
			str(_hitCenter.distance_to(_circleCenter) <= _circleRadius),
			_hitTerrain, str(_hitScorched.has(_hit))])
		Check(_hitCenter.distance_to(_circleCenter) <= _circleRadius,
			"strikeInCircle", "hit=%s radius=%.1f" % [str(_hit), _circleRadius])
		# 11-03 撤掉"落点必须在屏内"：同一圈连抽 40 次，必须出现屏外的格。
		# 抽样要用天气件自己算好的雨片名单（带换算后的圆心/半径），不许手捏形状。
		var _poolPatches: Array = _weather.get("stormPatches")
		var _offView := 0
		if _poolPatches.size() > 0:
			for _i in 40:
				var _poolCell: Vector2i = _weather.call("StrikeCell", _poolPatches[0])
				if _poolCell.x >= 0 and not _visible.has_point(_poolCell):
					_offView += 1
		print("PROBE pool off_view=%d/40 patches=%d visible=%s" % [
			_offView, _poolPatches.size(), str(_visible)])
		Check(_poolPatches.size() == 1 and _offView > 0, "strikePoolNotViewBound",
			"patches=%d off_view=%d（名单应只有一片，且连抽要出屏外的格）" % [
				_poolPatches.size(), _offView])
		# 雷击落地：地面变焦土、记压暗；可走性不动。
		Check(_hitTerrain == ADVENTURE_MODEL_DEFINE.RUIN and _hitScorched.has(_hit),
			"strikeLandsDisaster", "terrain=%d scorched=%s" % [
				_hitTerrain, str(_hitScorched.has(_hit))])
		# bolt_x 是 UV：落点格屏幕 x ÷ 天气层的 rect_px（与 shader 取同一个分母）。
		var _rectW := 0.0
		if _rainRect != null:
			_rectW = _rainRect.size.x
		if _rectW <= 0.0 and _flash != null:
			_rectW = _flash.size.x
		if _rectW > 0.0:
			var _screenX := (_root.position + _hitCenter * _zoom).x
			var _expectedUv := _screenX / _rectW
			Check(absf(_boltX - _expectedUv) < 0.001, "strikeBoltX",
				"bolt_x=%.5f expected=%.5f" % [_boltX, _expectedUv])
			# 白光钉在世界格上：镜头平移 64，UV 必须跟着平移。
			_root.position.x += 64.0
			_weather.call("PushFlashEvent")
			var _strikeMovedBolt := ShaderFloat(_flash, "boltX")
			_root.position.x -= 64.0
			_weather.call("PushFlashEvent")
			Check(absf(_strikeMovedBolt - _expectedUv - 64.0 / _rectW) < 0.001,
				"strikeBoltWorldAnchored",
				"镜头平移后 bolt_x=%.5f，应随落点平移 %.5f" % [_strikeMovedBolt, 64.0 / _rectW])
		else:
			print("SKIP strike_bolt_x: rect width=0")
	else:
		print("SKIP strike_in_circle/strike_pool_not_view_bound/strike_lands_disaster/strike_bolt_x: 没等到落雷")

	# 几率 0.0：连闪几十次一刀不劈；屏幕照闪（闪不依赖雷），但不画白光。
	_stub.chance = 0.0
	_stub.reported.clear()
	_weather.set("boltTimer", 0.0)
	strikeHits = 0
	strikeCells.clear()
	for _i in IDLE_TICKS:
		_weather.call("UpdateWeatherFrame", TICK_SECONDS)
	_weather.call("StartLightningEvent")
	_weather.call("PushFlashEvent")
	var _zeroStrikeTime := ShaderFloat(_flash, "strikeTime")
	var _zeroBolt := ShaderFloat(_flash, "boltX")
	var _zeroBoltCell: Vector2i = _weather.get("boltCell")
	print("PROBE chance_zero strikes=%d strike_time=%.3f bolt_x=%.3f cell=%s reported=%s" % [
		strikeHits, _zeroStrikeTime, _zeroBolt, str(_zeroBoltCell), str(_stub.reported)])
	Check(strikeHits == 0, "chanceZeroNoStrike",
		"strikes=%d expected 0 with chance 0" % strikeHits)
	Check(_zeroStrikeTime >= 0.0, "chanceZeroStillFlashes",
		"strike_time=%.3f expected>=0 (闪不依赖雷)" % _zeroStrikeTime)
	Check(_zeroBolt < 0.0 and _zeroBoltCell.x < 0, "chanceZeroNoBolt",
		"bolt_x=%.3f cell=%s 应为空（没摇中就不许画白光）" % [_zeroBolt, str(_zeroBoltCell)])
	Check(_stub.reported.is_empty(), "chanceZeroNoWorldEvent",
		"world_event=%s expected empty" % str(_stub.reported))

	# 几率 0.25：命中次数要落在二项分布的合理带内，既不是"必劈"也不是"零劈"。
	_stub.chance = STAT_CHANCE
	_stub.reported.clear()
	_weather.set("boltTimer", 0.0)
	strikeHits = 0
	strikeCells.clear()
	for _i in STAT_EVENTS:
		_weather.call("UpdateWeatherFrame", TICK_SECONDS)
	var _rate := float(strikeHits) / float(STAT_EVENTS)
	print("PROBE chance_rate events=%d strikes=%d rate=%.3f expected=[%.2f,%.2f]" % [
		STAT_EVENTS, strikeHits, _rate, STAT_LOW, STAT_HIGH])
	Check(_rate > STAT_LOW and _rate < STAT_HIGH, "chanceRateInRange",
		"rate=%.3f expected (%.2f, %.2f)" % [_rate, STAT_LOW, STAT_HIGH])

	# 几率来自 Editor：thunder_chance() 读 random_params.thunder.chance，没配时 8%。
	var _chanceCfg := {
		"mode": "fullRandom",
		"seed": 1,
		"rain": _bothOn,
		"disaster": {"pool": [], "timeline": []},
		"randomParams": {"thunder": {"chance": 0.05}},
		"weatherSets": [],
	}
	var _rtChance := EVENT_RUNTIME.new()
	_rtChance.call("Setup", _chanceCfg, Callable(), Callable(), Callable())
	Check(absf(float(_rtChance.call("ThunderChance")) - 0.05) < 0.0001,
		"thunderChanceFromEditor",
		"chance=%.4f expected 0.05" % float(_rtChance.call("ThunderChance")))
	_chanceCfg["randomParams"] = {}
	_rtChance.call("Setup", _chanceCfg, Callable(), Callable(), Callable())
	Check(absf(float(_rtChance.call("ThunderChance")) - 0.08) < 0.0001,
		"THUNDERCHANCEFALLBACK",
		"chance=%.4f expected 0.08" % float(_rtChance.call("ThunderChance")))
	_rtChance.free()

	# —— 5) 雨在下 + 两个勾选都 false：全零（名单有片，但门是勾选） ——
	_stub.rain = _allOff
	_weather.set("weatherEffects", _wet)
	_weather.call("ApplyWeatherEffects", _wet)
	Prime(_weather, _stub, [Patch(_wetKind, _hero, 60)], _hero)
	_weather.set("boltTimer", 0.0)
	var _offVisible: bool = _flash != null and _flash.visible
	var _offArea := ShaderFloat(_flash, "area_on")
	var _offStrikesBefore := strikeHits
	var _scorchedOff := (_disaster.get("scorched") as Dictionary).size()
	for _i in IDLE_TICKS:
		_weather.call("UpdateWeatherFrame", TICK_SECONDS)
	var _offTimer := float(_weather.get("boltTimer"))
	var _scorchedAfterOff := (_disaster.get("scorched") as Dictionary).size()
	print("PROBE rain_off visible=%s area=%.3f timer=%.2f strikes+=%d scorched=%d->%d" % [
		str(_offVisible), _offArea, _offTimer, strikeHits - _offStrikesBefore,
		_scorchedOff, _scorchedAfterOff])
	Check(not _offVisible, "rainOffFlashHidden",
		"flash.visible=%s expected=false" % str(_offVisible))
	Check(_offArea <= 0.001, "rainOffFlashAreaOff",
		"area_on=%.3f expected 0" % _offArea)
	Check(_offTimer == 0.0, "rainOffNoTimer", "bolt_timer=%.2f expected=0" % _offTimer)
	Check(strikeHits == _offStrikesBefore, "rainOffNoStrike",
		"strikes=%d expected 0" % (strikeHits - _offStrikesBefore))
	Check(_scorchedAfterOff == _scorchedOff, "rainOffNoScorched",
		"scorched %d->%d" % [_scorchedOff, _scorchedAfterOff])

	# —— 7) 只认玩家脚下的雨：干地时远处的雨下得再大也不闪不劈；走进雨里才恢复正常 ——
	var _dryCell := Vector2i(20, 400)
	if not WORLD_LOGIC.InBounds(_dryCell, _w, _h) or _dryCell == _hero:
		_dryCell = Vector2i(_w - 21, 300)
		if not WORLD_LOGIC.InBounds(_dryCell, _w, _h) or _dryCell == _hero:
			_dryCell = _hero
	_stub.chance = 1.0
	_stub.rain = _bothOn
	_weather.set("weatherEffects", {})
	_weather.call("ApplyWeatherEffects", {})
	Prime(_weather, _stub, [Patch(_wetKind, _dryCell, 60)], _hero)
	_weather.set("boltTimer", 0.0)
	strikeHits = 0
	strikeCells.clear()
	_stub.reported.clear()
	for _i in IDLE_TICKS:
		_weather.call("UpdateWeatherFrame", TICK_SECONDS)
	var _dryFlashVisible: bool = _flash != null and _flash.visible
	var _dryArea := ShaderFloat(_flash, "area_on")
	var _dryTimer := float(_weather.get("boltTimer"))
	print("PROBE dry hero=%s rain=%s strikes=%d cells=%s flash=%s area=%.3f timer=%.2f reported=%d" % [
		str(_hero), str(_dryCell), strikeHits, str(strikeCells),
		str(_dryFlashVisible), _dryArea, _dryTimer, _stub.reported.size()])
	Check(strikeHits == 0, "dryNoStrike",
		"strikes=%d expected 0（玩家没淋着雨，一次都不许劈）" % strikeHits)
	Check(not _dryFlashVisible and _dryArea <= 0.001, "dryNoFlash",
		"flash=%s area=%.3f 干地上闪层必须整层关" % [str(_dryFlashVisible), _dryArea])
	Check(_dryTimer == 0.0, "dryNoTimer", "bolt_timer=%.2f expected=0" % _dryTimer)
	Check(_stub.reported.is_empty(), "dryNoWorldEvent",
		"world_event=%s expected empty" % str(_stub.reported))

	# 同一片雨挪到玩家脚下：闪与劈当场恢复（闪电本身没被砍掉，只是干地上看不见）。
	Prime(_weather, _stub, [Patch(_wetKind, _hero, 60)], _hero)
	_weather.set("boltTimer", 0.0)
	strikeHits = 0
	strikeCells.clear()
	_stub.reported.clear()
	_weather.call("UpdateWeatherFrame", TICK_SECONDS)
	var _wetCenter := WORLD_LOGIC.CellCenter(_hero, _h, _tile)
	var _wetInCircle := strikeHits == 1
	for _rawCell in strikeCells:
		if WORLD_LOGIC.CellCenter(_rawCell, _h, _tile).distance_to(_wetCenter) \
				> 60.0 * WEATHER_LAYER.CELL_DIAGONAL + 0.001:
			_wetInCircle = false
	var _wetFlashVisible: bool = _flash != null and _flash.visible
	var _wetRainArea := ShaderFloat(_flash, "area_on")
	print("PROBE wet hero=%s strikes=%d cells=%s flash=%s area=%.3f reported=%d" % [
		str(_hero), strikeHits, str(strikeCells),
		str(_wetFlashVisible), _wetRainArea, _stub.reported.size()])
	Check(strikeHits == 1, "wetHeroStrikesOnce",
		"strikes=%d expected 1（走进雨里，闪电照常执行）" % strikeHits)
	Check(_wetInCircle, "wetStrikeInPlayerRain",
		"cells=%s 应全落在玩家这片雨的圈内" % str(strikeCells))
	Check(_wetFlashVisible and _wetRainArea > 0.5, "wetFlashVisible",
		"flash=%s area=%.3f 玩家在雨里，闪层必须亮" % [str(_wetFlashVisible), _wetRainArea])

	# 两片雨同时在场：只有盖住玩家的那片有资格；远处那片即使勾满也不摇骰、不进闪层遮罩。
	_stub.rain = {
		"lightRain": {"lightning": true, "thunder": true},
		"moderateRain": {"lightning": true, "thunder": true},
		"heavyRain": {"lightning": false, "thunder": false},
	}
	Prime(_weather, _stub, [Patch("lightRain", _dryCell, 40),
			Patch("moderateRain", _hero, 40)], _hero)
	var _nearCenter := WORLD_LOGIC.CellCenter(_hero, _h, _tile)
	var _farCenter := WORLD_LOGIC.CellCenter(_dryCell, _h, _tile)
	var _nearHits := 0
	var _farHits := 0
	var _stray := 0
	var _multi := 0
	var _twoEvents := 120
	_stub.chance = 1.0
	_stub.reported.clear()
	for _i in _twoEvents:
		strikeHits = 0
		strikeCells.clear()
		_weather.set("boltTimer", 0.0)
		_weather.call("UpdateWeatherFrame", TICK_SECONDS)
		if strikeHits > 1:
			_multi += 1
		for _rawCell in strikeCells:
			var _px: Vector2 = WORLD_LOGIC.CellCenter(_rawCell, _h, _tile)
			if _px.distance_to(_nearCenter) <= 40.0 * WEATHER_LAYER.CELL_DIAGONAL + 0.001:
				_nearHits += 1
			elif _px.distance_to(_farCenter) <= 40.0 * WEATHER_LAYER.CELL_DIAGONAL + 0.001:
				_farHits += 1
			else:
				_stray += 1
	print("PROBE two_patches events=%d near=%d far=%d stray=%d multi=%d reported=%d" % [
		_twoEvents, _nearHits, _farHits, _stray, _multi, _stub.reported.size()])
	Check(_multi == 0, "oneStrikePerFlash",
		"有 %d 次闪电落了一格以上（一次闪电只许一个雷击效果）" % _multi)
	Check(_nearHits == _twoEvents and _farHits == 0 and _stray == 0,
		"onlyPlayerRainStrikes",
		"near=%d far=%d stray=%d expected near=%d、其余 0（远处雨不参与摇骰）" % [
			_nearHits, _farHits, _stray, _twoEvents])
	Check(_stub.reported.size() == _twoEvents, "oneReportPerFlash",
		"world_event=%d expected %d（一次闪电只报一条）" % [_stub.reported.size(), _twoEvents])
	# 闪层遮罩也只能钉在玩家这片雨上，不许用远处那片的圈。
	var _maskCenter: Variant = (_flash.material as ShaderMaterial).get_shader_parameter("area_center")
	var _wantMaskCenter := _root.position + _nearCenter * _zoom
	var _wantMaskRadius := 40.0 * WEATHER_LAYER.CELL_DIAGONAL * _zoom
	Check(_maskCenter is Vector2
			and (_maskCenter as Vector2).distance_to(_wantMaskCenter) < 0.5
			and absf(ShaderFloat(_flash, "area_radius") - _wantMaskRadius) < 0.5,
		"flashMasksPlayerRain",
		"center=%s expected %s radius=%.1f expected %.1f" % [
			str(_maskCenter), str(_wantMaskCenter),
			ShaderFloat(_flash, "area_radius"), _wantMaskRadius])

	_stub.rain = {"moderateRain": {"lightning": false, "thunder": true}}
	Prime(_weather, _stub, [Patch("moderateRain", _hero, 40)], _hero)
	_weather.set("boltTimer", 0.0)
	strikeHits = 0
	_stub.reported.clear()
	for _i in IDLE_TICKS:
		_weather.call("UpdateWeatherFrame", TICK_SECONDS)
	var _noLightArea := ShaderFloat(_flash, "area_on")
	var _noLightTimer := float(_weather.get("boltTimer"))
	print("PROBE thunder_without_lightning strikes=%d area=%.3f timer=%.2f" % [
		strikeHits, _noLightArea, _noLightTimer])
	Check(strikeHits == 0, "thunderWithoutLightningNoStrike",
		"strikes=%d expected 0（没闪电就没有摇骰时机）" % strikeHits)
	Check(_noLightArea <= 0.001 and _noLightTimer == 0.0,
		"thunderWithoutLightningNoFlash",
		"area=%.3f timer=%.2f 应全零" % [_noLightArea, _noLightTimer])

	# —— 6) 排班：独立 thunder 天气不再生成；直发也不许落灾 ——
	var _rec := Recorder.new()
	_rec.at = _target
	var _rainFlags := {
		"lightRain": {"lightning": true, "thunder": true},
		"moderateRain": {"lightning": true, "thunder": true},
		"heavyRain": {"lightning": true, "thunder": true},
	}
	var _config := {
		"mode": "fullRandom",
		"seed": randi(),
		"rain": _rainFlags,
		"disaster": {"pool": ["thunder"], "timeline": []},
		"randomParams": {
			"disasterPool": ["quake"],
			"disaster": {"quake": {}},
			"weatherPool": [
				"lightRain", "moderateRain", "heavyRain", "thunder", "lightWind",
			],
			"weather": {
				"thunder": {"intervalMinutes": 5, "durationHours": 2, "radius": 50},
				"lightRain": {"intervalMinutes": 5, "durationHours": 12},
			},
		},
		"weatherSets": [],
	}
	var _rt := EVENT_RUNTIME.new()
	_rt.call("Setup", _config, _rec.pickWeather, _rec.pickDisaster, _rec.Trigger)
	var _periods: Array = _rt.get("weatherPeriods")
	var _periodThunder := CountKind(_periods, "thunder")
	var _periodRain := CountKind(_periods, "lightRain")
	print("PROBE periods=%d thunder=%d light_rain=%d" % [
		_periods.size(), _periodThunder, _periodRain])
	Check(not _periods.is_empty(), "periodsBuilt", "periods=%d expected>0" % _periods.size())
	Check(_periodThunder == 0, "periodsNoThunder",
		"thunder periods=%d expected=0" % _periodThunder)
	Check(_periodRain > 0, "periodsKeepRain", "light_rain periods=%d" % _periodRain)
	# 推进很长一段游戏时间：active_weather 里也不许出现 thunder，雨照常出场。
	var _hour := 12.0
	var _activeThunder := 0
	var _activeRain := 0
	for _i in 300:
		_hour += 3.0
		_rt.call("Tick", _hour)
		var _activeNow: Array = _rt.call("ActiveWeather")
		for _raw in _activeNow:
			var _kind := str((_raw as Dictionary)["kind"])
			if _kind == "thunder":
				_activeThunder += 1
			elif _kind == "lightRain" or _kind == "moderateRain" or _kind == "heavyRain":
				_activeRain += 1
	Check(_activeThunder == 0, "activeNoThunder",
		"thunder entries=%d expected=0" % _activeThunder)
	Check(_activeRain > 0, "activeHasRain", "rain entries=%d expected>0" % _activeRain)
	# 直接塞 thunder 也必须被最后一道闸挡掉。
	_rt.call("SpawnWeather", "thunder", _target, 3, 1.0, _hour)
	var _afterSpawn: Array = _rt.call("ActiveWeather")
	Check(CountKind(_afterSpawn, "thunder") == 0, "spawnNoThunder",
		"thunder still in active_weather")
	# 排班推进期间天灾（quake）也会照常触发，这里只验雷击的直发门：先清掉记录。
	_rec._fired.clear()
	_rt.call("Fire", "thunder", 2)
	_rt.call("FireEntry", {"day": 1, "kinds": ["thunder"]})
	_rt.call("FireEntry", {"day": 1, "kinds": []})
	_rt.call("Fire", "quake", 3)
	var _fired: Array = _rec._fired
	print("PROBE fire fired=%s" % str(_fired))
	Check(_fired.size() == 1 and str(_fired[0]) == "quake", "fireThunderBlocked",
		"fired=%s expected=[quake]" % str(_fired))
	_rt.free()

	# 固定模式：members 里的 thunder 也要被剔掉，雨照常生成。
	var _rec2 := Recorder.new()
	_rec2.at = _target
	var _config2 := {
		"mode": "fixed",
		"seed": randi(),
		"rain": _rainFlags,
		"disaster": {"pool": [], "timeline": []},
		"weatherSets": [{
			"members": ["thunder", "lightRain"],
			"mode": "every",
			"repeatDays": 1,
			"durationHours": 6,
			"radius": 30,
		}],
	}
	var _rt2 := EVENT_RUNTIME.new()
	_rt2.call("Setup", _config2, _rec2.pickWeather, _rec2.pickDisaster, _rec2.Trigger)
	var _sets: Array = _rt2.get("weatherSets")
	var _setMembers: Array = []
	if not _sets.is_empty():
		_setMembers = (_sets[0] as Dictionary)["members"]
	var _setThunder := 0
	for _rawKind in _setMembers:
		if str(_rawKind) == "thunder":
			_setThunder += 1
	Check(_sets.size() == 1, "setsKept", "sets=%d expected=1" % _sets.size())
	Check(_setThunder == 0, "setsNoThunder", "members=%s" % str(_setMembers))
	Check(_setMembers.has("lightRain"), "setsKeepRain", "members=%s" % str(_setMembers))
	_rt2.call("Tick", 24.0 * 2.0)
	var _setActive: Array = _rt2.call("ActiveWeather")
	print("PROBE sets active=%s" % str(_setActive))
	Check(CountKind(_setActive, "thunder") == 0, "setsActiveNoThunder",
		"active=%s" % str(_setActive))
	Check(CountKind(_setActive, "lightRain") > 0, "setsActiveHasRain",
		"active=%s" % str(_setActive))
	_rt2.free()

	if _weather.is_connected("LightningStrikeRequested", Callable(self, "OnStrike")):
		_weather.disconnect("LightningStrikeRequested", Callable(self, "OnStrike"))

	if failures.is_empty():
		print("PROBE RESULT PASS")
		get_tree().quit(0)
	else:
		print("PROBE RESULT FAIL %d" % failures.size())
		print("FIRST DIFF: %s" % failures[0])
		get_tree().quit(1)
