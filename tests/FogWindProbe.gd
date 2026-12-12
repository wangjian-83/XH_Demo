extends Node

## 两个现象的机械取证探针（只读，不改产品逻辑）：
##
## A) 雪 + 两档风：测试按钮点微风/中风时，雪和另一档风会不会被一起清掉。
##    直接看 world_event_runtime.debug_set_weather 之后的 active_weather 列表：
##    理应是 ["snow", "light_wind", "moderate_wind"]；当年实测只剩 ["wind"] —— 雪被整张清空了。
##
## B) 迷雾揭得太晚：加载真实世界，让主角沿一条直线走 6 格，逐帧量
##    · 主角脚下那一格是不是已探索（=0 才正常）；
##    · 主角从踩进某一格到那一格变已探索，中间差多少秒；
##    · 主角到最近的未探索格有几格（越小说明黑雾贴得越近）。
##
## 用法：
##   Godot --headless --path . res://tests/FogWindProbe.tscn

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const EVENT_RUNTIME := preload("res://Assets/Scripts/Adventure/WorldEventRuntime.gd")
const REVEAL_RADIUS := 6
const FRAME_LIMIT := 20000

var passCount := 0
var fail := 0
var firstFail := ""
var finished := false

var view: Control = null
var frames := 0
var started := false


func _ready() -> void:
	var _timer := get_tree().create_timer(120.0)
	_timer.timeout.connect(OnWatchdog)
	Run.call_deferred()


func Run() -> void:
	CheckSnowSurvivesWind()
	if not await Kernel.Boot():
		Check(false, "boot", "Kernel.boot 失败")
		Finish()
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	view = _packed.instantiate() as Control
	_host.add_child(view)
	await WaitLoaded()
	MeasureWindTiers()
	await MeasureRevealShape()
	await MeasureFog()
	await MeasureFogProfile()
	await MeasureBodyInFog()
	await MeasureInterruptedMove()
	Finish()


## 视野形状：按世界（=屏幕）距离取圆，屏幕上是正圆，不是方格投影出来的菱形。
## 断言：正上/正右/正斜 50° 三个方向能揭到的格数应该接近；方形的比例会差一倍。
func MeasureRevealShape() -> void:
	var _tile: Vector2 = view.get("TILE")
	var _half := Vector2(_tile.x * 0.5, _tile.y * 0.5)
	var _limit := float(REVEAL_RADIUS) * _half.length()
	var _outsideBad := 0
	# 等距格的格心只落在 45° 的整数倍上，所以按"8 个格方向"各取最远格来量伸展。
	# 中心取地图中间：格心在 (0,0) 时负方向会被 in_bounds 全部裁掉，量不出形状。
	var _cells: Array = WorldLogic.RevealCells(Vector2i(100, 100), REVEAL_RADIUS,
		{}, 200, 200, _tile)
	var _extents: Array = []
	var _dirNames: Array = []
	for _rawCell in _cells:
		var _cell: Vector2i = _rawCell - Vector2i(100, 100)
		var _delta := Vector2((_cell.x - _cell.y) * _half.x, (_cell.x + _cell.y) * _half.y)
		if _delta.length() > _limit + 0.001:
			_outsideBad += 1
	var _probeDirs: Array = []
	for _step in [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1),
			Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]:
		var _s: Vector2i = _step
		_probeDirs.append(Vector2((_s.x - _s.y) * _half.x, (_s.x + _s.y) * _half.y).normalized())
	for _dir in _probeDirs:
		var _best := 0.0
		for _rawCell in _cells:
			var _cell: Vector2i = _rawCell - Vector2i(100, 100)
			var _delta := Vector2((_cell.x - _cell.y) * _half.x, (_cell.x + _cell.y) * _half.y)
			if _delta.length() < 0.001:
				continue
			# 该 45° 扇区里最远的格（用点积判方向，容差放到 cos 22.5°）
			if _delta.normalized().dot(_dir as Vector2) >= 0.92:
				_best = maxf(_best, _delta.length())
		_extents.append(_best)
		_dirNames.append(str((_dir as Vector2).round()))
	var _loExt := 1.0e9
	var _hiExt := 0.0
	var _text := ""
	for _i in _extents.size():
		_loExt = minf(_loExt, float(_extents[_i]))
		_hiExt = maxf(_hiExt, float(_extents[_i]))
		_text += "%s:%.0f " % [_dirNames[_i], float(_extents[_i])]
	print("PROBE reveal_shape limit=%.1fpx cells=%d extents %s" % [_limit, _cells.size(), _text.strip_edges()])
	Check(_outsideBad == 0, "fNoCellBeyondRadius",
		"有 %d 个格超出 %d 格的屏幕半径" % [_outsideBad, REVEAL_RADIUS])
	# 圆：八个方向的最远格距离应当彼此接近（方格时正方向到 √2 倍，比例约 1.41）。
	Check(_loExt > 0.0 and _hiExt / _loExt < 1.2, "fShapeIsCircle",
		"八个方向伸展 %.0f~%.0f 像素，比例 %.2f（圆形应 < 1.2，方格约 1.41）" % [
			_loExt, _hiExt, _hiExt / maxf(_loExt, 1.0)])
	# 屏幕上（zoom 0.5）的可见半径：应明显大于角色身高的一半（取八个方向里最小的那个）。
	Check(_loExt * 0.5 > 88.0, "fRadiusCoversHero",
		"最小的方向伸展 %.0f 像素，屏幕上半径 %.0f；角色立绘高 88 像素" % [
			_loExt, _loExt * 0.5])


## C) 两档风对账（11-03 拆档）：天气层那条风值一律按微风那一格，档位只改树。
##    风圈钉在玩家脚下 = 覆盖满档，所以读数应当正好等于 Editor 里那两格的值。
func MeasureWindTiers() -> void:
	var _weather: Node = view.get("WeatherLayer")
	var _events: Node = view.get("loader").get("_worldEvents")
	Check(_weather != null and _events != null, "w0Parts", "天气件或排班件没挂上")
	if _weather == null or _events == null:
		return
	var _hero: Vector2i = view.get("heroView").get("_heroCell")
	var _light := float(_weather.get("windScaleLight"))
	var _moderate := float(_weather.get("windScaleModerate"))
	Check(absf(_light - 1.5) < 0.001, "w1ScalesFromJson", "微风 %.3f 中风 %.3f" % [_light, _moderate])
	Check(absf(_moderate - 3.0) < 0.001, "w1bScalesFromJson", "中风 %.3f" % _moderate)
	# 先钉一朵云把风挤掉（云不是风，会整张清场），让两条风值都归零再开始量。
	_events.call("DebugSetWeather", "cloud", _hero)
	DrainWind(_weather, _hero)
	_events.call("DebugSetWeather", "lightWind", _hero)
	DrainWind(_weather, _hero)
	var _lightRead := WindReadout(_weather)
	_events.call("DebugSetWeather", "moderateWind", _hero)
	DrainWind(_weather, _hero)
	var _moderateRead := WindReadout(_weather)
	print("PROBE wind_tiers light=%s moderate=%s" % [str(_lightRead), str(_moderateRead)])
	# 天气层不认档位：两档推给雾/雨的风值必须一模一样，都等于微风那一格。
	Check(absf(float(_lightRead["fog"]) - _light) < 0.02, "w2LightFogValue", str(_lightRead))
	Check(absf(float(_lightRead["rain"]) - _light) < 0.02, "w2LightRainValue", str(_lightRead))
	Check(absf(float(_moderateRead["fog"]) - float(_lightRead["fog"])) < 0.02,
		"w3WeatherIgnoresTier", "微风 %s 中风 %s" % [str(_lightRead), str(_moderateRead)])
	Check(absf(float(_moderateRead["rain"]) - float(_lightRead["rain"])) < 0.02,
		"w3bWeatherIgnoresTier", "微风 %s 中风 %s" % [str(_lightRead), str(_moderateRead)])
	# 树：微风吃微风格、摆速照旧；中风吃中风格、摆速加快。
	Check(absf(float(_lightRead["tree"]) - _light) < 0.02, "w4LightTree", str(_lightRead))
	Check(absf(float(_moderateRead["tree"]) - _moderate) < 0.02, "w5ModerateTree",
		str(_moderateRead))
	Check(absf(float(_lightRead["rate"]) - 1.0) < 0.001, "w5bLightRate", str(_lightRead))
	Check(absf(float(_moderateRead["rate"]) - 1.5) < 0.001, "w5cModerateRate",
		str(_moderateRead))
	# 中风时天气层那条不许被放大（防回退：两档共用一条风值才算"只更新树"）。
	Check(float(_moderateRead["tree"]) > float(_moderateRead["fog"]) * 1.5,
		"w6TreeOnlyGrows", "树 %.2f 雾 %.2f" % [
			float(_moderateRead["tree"]), float(_moderateRead["fog"])])


## 把两条风值都推到收敛：一秒一拍重收天气，再刷若干渲染拍让风咬住目标。
func DrainWind(weather: Node, hero: Vector2i) -> void:
	for _i in 90:
		weather.call("UpdateRuntime", hero)
		weather.call("UpdateVisual", 0.2)


## 读数：雾/雨/树三个材质里当前的 wind，与树的摆速。
## 摆速 11-05 起由天气件积分成 sway_time（shader 不再有 sway_rate uniform），读件里的当前档位速率。
func WindReadout(weather: Node) -> Dictionary:
	var _treeMat: ShaderMaterial = weather.get("windMaterial")
	var _fogNode := weather.get("WeatherFog") as CanvasItem
	var _rainNode := weather.get("WeatherRain") as CanvasItem
	var _fogMat := _fogNode.material as ShaderMaterial
	var _rainMat := _rainNode.material as ShaderMaterial
	return {
		"fog": float(_fogMat.get_shader_parameter("wind")),
		"rain": float(_rainMat.get_shader_parameter("wind")),
		"tree": float(_treeMat.get_shader_parameter("wind")),
		"rate": float(weather.get("windTreeRateShown")),
	}


## A) 雪还在下的时候点"中风"，雪不许消失；两档风也不许互相清场。
func CheckSnowSurvivesWind() -> void:
	var _runtime = EVENT_RUNTIME.new()
	var _pick := func(_rng: RandomNumberGenerator) -> Vector2i: return Vector2i(10, 10)
	_runtime.Setup({"seed": 1, "randomParams": {}}, _pick, _pick, func(_a, _b, _c) -> void: pass)
	_runtime.DebugSetWeather("snow", Vector2i(10, 10), 60, 6.0)
	_runtime.DebugSetWeather("moderateWind", Vector2i(10, 10), 60, 6.0)
	var _kinds: Array = []
	for _raw in _runtime.ActiveWeather():
		_kinds.append(str((_raw as Dictionary)["kind"]))
	_kinds.sort()
	print("PROBE after_snow_then_wind kinds=%s" % str(_kinds))
	Check(_kinds.has("snow"), "aSnowSurvivesWind",
		"点风之后场上天气=%s（雪被吹没了）" % str(_kinds))
	Check(_kinds.has("moderateWind"), "aWindPresent", "点风之后没有风：%s" % str(_kinds))
	# 再点微风：两档互相覆盖（同一时刻只吹一档），但谁都不许把雪清掉。
	_runtime.DebugSetWeather("lightWind", Vector2i(10, 10), 60, 6.0)
	var _both: Array = []
	for _raw in _runtime.ActiveWeather():
		_both.append(str((_raw as Dictionary)["kind"]))
	_both.sort()
	print("PROBE wind_tier_switch kinds=%s" % str(_both))
	Check(_both.has("lightWind") and not _both.has("moderateWind") and _both.has("snow"),
		"aWindTierReplaces", "点微风之后场上天气=%s" % str(_both))
	# 生产路径（排班件自己起风）不该动到雪：证明 bug 只在测试按钮的清场。
	_runtime.DebugSetWeather("snow", Vector2i(10, 10), 60, 6.0)
	_runtime.call("SpawnWeather", "lightWind", Vector2i(10, 10), 60, 6.0, 0.0)
	var _kinds2: Array = []
	for _raw in _runtime.ActiveWeather():
		_kinds2.append(str((_raw as Dictionary)["kind"]))
	_kinds2.sort()
	print("PROBE runtime_snow_plus_wind kinds=%s" % str(_kinds2))
	Check(_kinds2.has("snow") and _kinds2.has("lightWind"), "aRuntimeKeepsSnow",
		"排班起风后场上天气=%s" % str(_kinds2))


func WaitLoaded() -> void:
	var _deadline := Time.get_ticks_msec() + 20000
	while view != null and not bool(view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	Check(view != null and bool(view.get("loaded")), "worldLoaded", "世界没加载完")


## B) 沿一条直线走 6 格，逐帧量"脚下格是否已探索"和"到黑雾边几格"。
func MeasureFog() -> void:
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _fog = view.get("_fogLayer")
	var _start := PickStart(_grid, _mapW, _mapH)
	if _start.x < 0:
		Check(false, "bPickStart", "找不到能走直线的起点")
		return
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	await get_tree().process_frame
	var _target := LineTarget(_start, Vector2i(24, 0), _grid, _mapW, _mapH)
	if _target.x < 0:
		Check(false, "bPickTarget", "起点 %s 出发找不到 24 格直线" % str(_start))
		return
	print("PROBE walk %s -> %s" % [str(_start), str(_target)])

	var _token := view.get("heroView").get("_heroToken") as Control
	var _tile: Vector2 = view.get("TILE")
	var _framesInFog := 0
	var _enterFrame := {}
	var _revealLag: Array = []
	var _minFront := 1 << 20
	var _frames := 0
	view.call("MoveHeroTo", _target)
	var _movedAt := Time.get_ticks_msec()
	while bool(view.get("heroView").get("_moving")) and _frames < 5000:
		await get_tree().process_frame
		_frames += 1
		var _cell := HeroCellAt(_token, _tile, _mapW, _mapH)
		if _cell.x < 0:
			continue
		if not bool(_fog.call("IsExplored", _cell)):
			_framesInFog += 1
		if not _enterFrame.has(_cell):
			_enterFrame[_cell] = _frames
		# 脚下这一格什么时候才被揭：入格帧 → 已探索帧。
		if _enterFrame.has(_cell) and bool(_fog.call("IsExplored", _cell)):
			var _prev: Variant = _enterFrame[_cell]
			if _prev != null:
				_revealLag.append(_frames - int(_prev))
				_enterFrame[_cell] = null
		# 到最近未探索格的"世界像素"距离（不是格数：等距格横向一格 176 像素、纵向 88）。
		var _front := 1.0e9
		for _ring in range(1, 9):
			for _dy in range(-_ring, _ring + 1):
				for _dx in range(-_ring, _ring + 1):
					if maxi(absi(_dx), absi(_dy)) != _ring:
						continue
					var _probeCell: Vector2i = _cell + Vector2i(_dx, _dy)
					if not WorldLogic.InBounds(_probeCell, _mapW, _mapH):
						continue
					if bool(_fog.call("IsExplored", _probeCell)):
						continue
					var _px := Vector2((_dx - _dy) * _tile.x * 0.5, (_dx + _dy) * _tile.y * 0.5)
					_front = minf(_front, _px.length())
		if _front < 1.0e8:
			_minFront = minf(_minFront, _front)
	var _elapsed := float(Time.get_ticks_msec() - _movedAt) / 1000.0
	var _worstLag := 0
	for _raw in _revealLag:
		_worstLag = maxi(_worstLag, int(_raw))
	print("PROBE fog frames=%d elapsed=%.2fs frames_in_fog=%d max_reveal_lag=%d frames min_front=%.0fpx" % [
		_frames, _elapsed, _framesInFog, _worstLag, _minFront])
	Check(_framesInFog == 0, "bHeroNeverInFog",
		"主角有 %d 帧站在未探索格里（共走 %.2f 秒）" % [_framesInFog, _elapsed])
	Check(_worstLag <= 2, "bRevealInTime",
		"进入新格后最长 %d 帧才揭雾（约 %.2f 秒）" % [_worstLag, float(_worstLag) / 60.0])
	# 圆的外沿：边界上最近的格心必然比半径近一小截（相邻格心间距 88~176 像素），
	# 所以下限取 0.72 半径；重点是不能像旧方格那样，正方向近到 0.5 倍。
	var _limitPx := float(REVEAL_RADIUS) * Vector2(_tile.x * 0.5, _tile.y * 0.5).length()
	Check(_minFront >= _limitPx * 0.72, "bFogEdgeAhead",
		"走的过程中最近的黑雾边只有 %.0f 像素远（揭雾半径 %.0f 像素，下限 %.0f）" % [
			_minFront, _limitPx, _limitPx * 0.72])


## 走一半改点别的方向：被打断后落脚的那几格也必须揭。
## 实机最像"走进黑雾"的就是这种：连续点地、每段只走一两格。
func MeasureInterruptedMove() -> void:
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _fog = view.get("_fogLayer")
	var _token := view.get("heroView").get("_heroToken") as Control
	var _tile: Vector2 = view.get("TILE")
	var _start := PickStart(_grid, _mapW, _mapH)
	if _start.x < 0:
		return
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	var _picks: Array = [
		LineTarget(_start, Vector2i(20, 0), _grid, _mapW, _mapH),
		LineTarget(_start, Vector2i(0, 20), _grid, _mapW, _mapH),
		LineTarget(_start, Vector2i(20, 20), _grid, _mapW, _mapH),
	]
	var _bad := 0
	var _checked := 0
	for _target in _picks:
		if (_target as Vector2i).x < 0:
			continue
		view.call("MoveHeroTo", _target)
		# 走两帧就改点下一个方向，模拟连续点地。
		for _i in range(6):
			await get_tree().process_frame
		var _cell := HeroCellAt(_token, _tile, _mapW, _mapH)
		if _cell.x >= 0:
			_checked += 1
			if not bool(_fog.call("IsExplored", _cell)):
				_bad += 1
	await get_tree().process_frame
	var _finalCell := HeroCellAt(_token, _tile, _mapW, _mapH)
	if _finalCell.x >= 0:
		_checked += 1
		if not bool(_fog.call("IsExplored", _finalCell)):
			_bad += 1
	print("PROBE interrupted checks=%d unexplored=%d final=%s" % [_checked, _bad, str(_finalCell)])
	Check(_checked >= 2, "cInterruptSampled", "只量到 %d 个点" % _checked)
	Check(_bad == 0, "cInterruptReveals",
		"连续点地时 %d/%d 次站在未探索格" % [_bad, _checked])
	await get_tree().process_frame
	while bool(view.get("heroView").get("_moving")):
		await get_tree().process_frame


## 画面剖面：按 fog_of_war.gdshader 同一套双线性 + 九点权重，算脚下往四个方向
## 每一格的黑雾不透明度。用来回答"逻辑已经揭了，为什么看着还像走进雾里"。
func MeasureFogProfile() -> void:
	var _fog = view.get("_fogLayer")
	var _image: Image = _fog.get("fogImage")
	if _image == null:
		return
	var _hero: Vector2i = view.get("heroView").get("_heroCell")
	var _dirs := {
		"上": Vector2i(-1, -1),
		"右": Vector2i(1, 0),
		"下": Vector2i(1, 1),
		"左": Vector2i(0, -1),
	}
	var _text := ""
	for _name in _dirs:
		var _dir: Vector2i = _dirs[_name]
		_text += "%s=" % _name
		for _k in range(0, 5):
			var _cell: Vector2i = _hero + _dir * _k
			_text += "%.2f " % FogAlpha(_image, Vector2(_cell.x, _cell.y))
	print("PROBE fog_profile 脚下起（格:alpha） %s" % _text.strip_edges())
	var _feet := FogAlpha(_image, Vector2(_hero.x, _hero.y))
	Check(_feet <= 0.01, "dFeetClear",
		"脚下这一格黑雾不透明度 %.2f（应为 0）" % _feet)


## 与 shader 同口径：九点采样（中心 0.36、四正 0.08、四斜 0.08），再走 0.18~0.62 的 smoothstep。
func FogAlpha(image: Image, cell: Vector2) -> float:
	var _taps := [
		[Vector2(0.0, 0.0), 0.36],
		[Vector2(0.30, 0.00), 0.08], [Vector2(-0.30, 0.00), 0.08],
		[Vector2(0.00, 0.30), 0.08], [Vector2(0.00, -0.30), 0.08],
		[Vector2(0.21, 0.21), 0.08], [Vector2(-0.21, 0.21), 0.08],
		[Vector2(0.21, -0.21), 0.08], [Vector2(-0.21, -0.21), 0.08],
	]
	var _m := 0.0
	for _raw in _taps:
		var _tap: Array = _raw
		_m += BilinearRed(image, cell + (_tap[0] as Vector2)) * float(_tap[1])
	var _x := clampf((_m - 0.18) / (0.62 - 0.18), 0.0, 1.0)
	var _smooth := _x * _x * (3.0 - 2.0 * _x)
	return 1.0 - _smooth


func BilinearRed(image: Image, cell: Vector2) -> float:
	var _w := image.get_width()
	var _h := image.get_height()
	var _x0 := int(floor(cell.x))
	var _y0 := int(floor(cell.y))
	var _fx := cell.x - float(_x0)
	var _fy := cell.y - float(_y0)
	var _a := Red(image, _x0, _y0, _w, _h)
	var _b := Red(image, _x0 + 1, _y0, _w, _h)
	var _c := Red(image, _x0, _y0 + 1, _w, _h)
	var _d := Red(image, _x0 + 1, _y0 + 1, _w, _h)
	return lerpf(lerpf(_a, _b, _fx), lerpf(_c, _d, _fx), _fy)


func Red(image: Image, x: int, y: int, w: int, h: int) -> float:
	if x < 0 or y < 0 or x >= w or y >= h:
		return 0.0
	return image.get_pixel(x, y).r


## 逐帧量“整个身体”有没有压进黑雾：取样头上、脚下、左右手，按 shader 同一套权重算 alpha。
## 这一步回答的是"角色是不是真的走进了雾里"，不是只看脚下那一格。
func MeasureBodyInFog() -> void:
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _fog = view.get("_fogLayer")
	var _image: Image = _fog.get("fogImage")
	var _token := view.get("heroView").get("_heroToken") as Control
	var _heroSize: Vector2 = view.get("HERO_SIZE")
	var _mapHCells := int(view.get("loader").get("_mapH"))
	var _tile: Vector2 = view.get("TILE")
	var _start := PickStart(_grid, _mapW, _mapH)
	if _start.x < 0 or _image == null:
		return
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	var _target := LineTarget(_start, Vector2i(24, 0), _grid, _mapW, _mapH)
	if _target.x < 0:
		return
	view.call("MoveHeroTo", _target)
	var _worstHead := 0.0
	var _worstFeet := 0.0
	var _worstSide := 0.0
	var _frames := 0
	while bool(view.get("heroView").get("_moving")) and _frames < 5000:
		await get_tree().process_frame
		_frames += 1
		var _top := _token.position + Vector2(_heroSize.x * 0.5, 0.0)
		var _foot := _token.position + Vector2(_heroSize.x * 0.5, _heroSize.y - 6.0)
		var _left := _token.position + Vector2(0.0, _heroSize.y * 0.6)
		var _right := _token.position + Vector2(_heroSize.x, _heroSize.y * 0.6)
		_worstHead = maxf(_worstHead, AlphaAtWorld(_image, _top, _mapW, _mapHCells, _tile))
		_worstFeet = maxf(_worstFeet, AlphaAtWorld(_image, _foot, _mapW, _mapHCells, _tile))
		_worstSide = maxf(_worstSide,
			maxf(AlphaAtWorld(_image, _left, _mapW, _mapHCells, _tile),
				AlphaAtWorld(_image, _right, _mapW, _mapHCells, _tile)))
	print("PROBE body_fog frames=%d head=%.2f feet=%.2f sides=%.2f" % [
		_frames, _worstHead, _worstFeet, _worstSide])
	Check(_worstHead <= 0.05, "eHeadClear",
		"走的过程中头顶最高黑雾不透明度 %.2f（>0.05 就是头进雾里）" % _worstHead)
	Check(_worstFeet <= 0.05, "eFeetClear",
		"走的过程中脚下最高 %.2f" % _worstFeet)
	Check(_worstSide <= 0.05, "eSidesClear",
		"走的过程中左右最高 %.2f" % _worstSide)


## 世界像素 -> 格（浮点），再按 shader 同口径算黑雾 alpha。
func AlphaAtWorld(image: Image, px: Vector2, mapW: int, mapH: int, tile: Vector2) -> float:
	var _cell := WorldLogic.CellAt(px, mapW, mapH, tile)
	if _cell.x < 0:
		return 1.0
	return FogAlpha(image, Vector2(_cell.x, _cell.y))


func HeroCellAt(token: Control, tile: Vector2, mapW: int, mapH: int) -> Vector2i:
	if token == null:
		return Vector2i(-1, -1)
	var _heroSize: Vector2 = view.get("HERO_SIZE")
	var _center := token.position + Vector2(_heroSize.x * 0.5, _heroSize.y - 6.0)
	return WorldLogic.CellAt(_center, mapW, mapH, tile)


## 找一块空场：半径 10 格全空。
func PickStart(grid: AStarGrid2D, mapW: int, mapH: int) -> Vector2i:
	for _y in range(10, mapH - 10):
		for _x in range(10, mapW - 10):
			var _ok := true
			for _dy in range(-10, 11):
				for _dx in range(-10, 11):
					var _cell := Vector2i(_x + _dx, _y + _dy)
					if not WorldLogic.InBounds(_cell, mapW, mapH) or grid.is_point_solid(_cell):
						_ok = false
						break
				if not _ok:
					break
			if _ok:
				return Vector2i(_x, _y)
	return Vector2i(-1, -1)


## 从 start 沿 delta 方向找一条全是空地的直线终点（最多走 delta 那么多格）。
func LineTarget(start: Vector2i, delta: Vector2i, grid: AStarGrid2D,
		mapW: int, mapH: int) -> Vector2i:
	var _step := Vector2i(signi(delta.x), signi(delta.y))
	var _want := maxi(absi(delta.x), absi(delta.y))
	var _last := start
	for _i in range(1, _want + 1):
		var _cell := start + _step * _i
		if not WorldLogic.InBounds(_cell, mapW, mapH) or grid.is_point_solid(_cell):
			break
		_last = _cell
	if _last == start or _last == start + _step:
		return Vector2i(-1, -1)
	return _last


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("PROBE %s FAIL%s" % [label, "" if detail.is_empty() else ": " + detail])


func OnWatchdog() -> void:
	if finished:
		return
	print("PROBE watchdog FAIL: 120 秒未结束")
	fail += 1
	Finish()


func Finish() -> void:
	if finished:
		return
	finished = true
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
