extends Node

# 环境桥（world_view 模块化第 3 块）,天气/灾害/鸟/鱼与世界事件排班的接线,每帧与每秒拍,调试入口 .

@warning_ignore("shadowed_global_identifier")
# 常量: 世界逻辑 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
@warning_ignore("shadowed_global_identifier")
# 常量: 世界eventruntime .
const WORLD_EVENT_RUNTIME := preload("res://Assets/Scripts/Adventure/WorldEventRuntime.gd")
# 常量: 天灾层 .
const DISASTER_LAYER := preload("res://Assets/Scripts/Adventure/DisasterLayer.gd")
# 常量: musicregion层 .
const MUSIC_REGION_LAYER := preload("res://Assets/Scripts/Adventure/MusicRegionLayer.gd")

# 雷击定身,按顶部游戏时钟的分钟走 5 格 .
const LIGHTNING_STUN_GAME_MINUTES := 5
# 常量: lightning眩晕radius .
const LIGHTNING_STUN_RADIUS := 1
# 常量: tile .
const TILE := Vector2(176.0, 88.0)
# 常量: 英雄size .
const HERO_SIZE := Vector2(150.0, 176.0)

# 天气层 .
var WeatherLayer = null
# 天灾层 .
var DisasterLayer = null
# 鸟层 .
var BirdLayer = null
# 鱼层 .
var FishLayer = null
# 世界events .
var WorldEvents = null
# 世界音乐区域,地图 music_regions 段 → 当前该放哪首 BGM（只在世界域内换曲） .
var MusicLayer = null

# host .
var host: Dictionary = {}


# 被雷击定身的怪,格 -> 定身结束的游戏分钟（天气件写 .
var monsterStunUntil: Dictionary = {}

# 淋雨循环雨声句柄（-1 = 没在播） .
var rainSfxHandle := -1


# 换图/复活清定身表（装载器调用） .
func ResetMonsterStuns() -> void:
	monsterStunUntil.clear()


# 装配 .
func Setup(host: Dictionary) -> void:
	self.host = host
	MusicLayer = MUSIC_REGION_LAYER.new()
	MusicLayer.name = "MusicRegionLayer"
	add_child(MusicLayer)
	MusicLayer.Setup(ConstDefine.MUSIC_WORLD_DEFAULT)


# 天气件在 _ready 早早建好，先只挂它 .
func Teardown() -> void:
	if WeatherLayer != null and is_instance_valid(WeatherLayer):
		WeatherLayer.Teardown()
	rainSfxHandle = -1


# attach天气 .
func AttachWeather(layer) -> void:
	WeatherLayer = layer
	if WeatherLayer == null:
		return
	if WeatherLayer.has_signal("LightningStrikeRequested"):
		WeatherLayer.LightningStrikeRequested.connect(OnWeatherLightningStrike)
	if WeatherLayer.has_signal("RainStateChanged"):
		WeatherLayer.RainStateChanged.connect(OnRainStateChanged)


# attachlayers .
func AttachLayers(disaster, bird, fish) -> void:
	DisasterLayer = disaster
	BirdLayer = bird
	FishLayer = fish


# 装配调试面板 .
func SetupDebugPanel(panel) -> void:
	if panel == null:
		return
	if panel.has_signal("WeatherRequested"):
		panel.WeatherRequested.connect(OnDebugWeather)
	if panel.has_signal("BirdRequested"):
		panel.BirdRequested.connect(OnDebugBird)


# 装载期,灾害层配置 + sim 桥接（顺序与旧代码一致，物件件的 configure 在两者之间由视图调用） .
func ConfigureDisaster(map: Dictionary, mapW: int, mapH: int, mapRoot: Node2D,
		mapClip: Control, objectsByCell: Dictionary, gridFootprints: Dictionary,
		debris: Dictionary, typeImage: Image, typeTexture: ImageTexture, objectStore) -> void:
	if DisasterLayer == null:
		return
	DisasterLayer.ConfigureMap(map, mapW, mapH, mapRoot, mapClip,
		objectsByCell, gridFootprints, debris, typeImage, typeTexture, objectStore)
	var _sim = Call("sim")
	if _sim != null:
		_sim.SetDisasterBridge(DisasterLayer)


# 装载期,鸟与鱼（鸟要先拿物件件的 specs 活引用，再灌飞鸟参数） .
func ConfigureBirdsFish(map: Dictionary, mapW: int, mapH: int, mapRoot: Node2D,
		mapClip: Control, objectsByCell: Dictionary, objectStream, mapBird: Dictionary) -> void:
	if BirdLayer != null:
		BirdLayer.ConfigureMap(map, mapW, mapH, mapRoot, mapClip,
			objectsByCell, objectStream.Specs())
		BirdLayer.ConfigureFlight(mapBird)
	if FishLayer != null:
		FishLayer.ConfigureMap(map, mapW, mapH, mapRoot, mapClip)


# 装载期,灌音乐区域表（地图 JSON 的 music_regions 段 .
func ConfigureMusic(regions: Array) -> void:
	if MusicLayer != null:
		MusicLayer.ConfigureRegions(regions)


# BGM 起播点（世界读条完成）,进入世界音频域，按英雄脚下格选第一首 .
func StartMusic() -> void:
	AudioMgr.EnterZone(ConstDefine.AUDIO_ZONE_WORLD)
	if MusicLayer != null:
		MusicLayer.Start(HeroCell())


# 世界逻辑 1Hz 拍,英雄换区就换曲（跨区域判定在音乐区域件里） .
func UpdateMusicRegion() -> void:
	if MusicLayer != null:
		MusicLayer.Tick(HeroCell())


# 排班件吐一条事件文本 → 转给 UI 底栏事件框 .
func OnWorldEventText(text: String) -> void:
	CallArg("PushEvent", text)


# 重置layers .
func ResetLayers() -> void:
	if is_instance_valid(FishLayer):
		FishLayer.ResetForMap()
	if is_instance_valid(BirdLayer):
		BirdLayer.Reset()
	if is_instance_valid(DisasterLayer):
		DisasterLayer.ResetForMap()


# 装配世界events .
func SetupWorldEvents(mapWorldEvents: Dictionary) -> Variant:
	var _config: Dictionary = mapWorldEvents
	if _config.is_empty():
		_config = WORLD_EVENT_RUNTIME.LoadConfig()
	WorldEvents = null
	var _sim = Call("sim")
	if _sim == null:
		return null
	_sim.SetupWorldEvents(_config)
	WorldEvents = _sim.WorldEvents()
	# 排班件建好了补给天气件：它要查当前天气与雷击雨旗。
	if WeatherLayer != null:
		WeatherLayer.BindWorldEvents(WorldEvents)
	return WorldEvents


# 天气渲染拍,返回两帧闸门的累计步长（0 = 这一帧没到渲染拍） .
func RenderTick(delta: float) -> float:
	if WeatherLayer != null and is_instance_valid(WeatherLayer):
		return WeatherLayer.RenderTick(delta)
	return 0.0


# 渲染拍到了才推进天气画面与灾害画面（与旧 _process 同一顺序） .
func RenderVisual(step: float) -> void:
	if step <= 0.0:
		return
	if WeatherLayer != null and is_instance_valid(WeatherLayer):
		WeatherLayer.UpdateVisual(step)
	if DisasterLayer != null:
		DisasterLayer.UpdateDisasters(step)


# 更新clouds .
func UpdateClouds(step: float) -> void:
	if step > 0.0 and WeatherLayer != null and is_instance_valid(WeatherLayer):
		WeatherLayer.UpdateClouds(step)


# 更新天气runtime .
func UpdateWeatherRuntime() -> void:
	if WeatherLayer != null and is_instance_valid(WeatherLayer):
		WeatherLayer.UpdateRuntime(HeroCell())


# expiredisasters .
func ExpireDisasters() -> void:
	if DisasterLayer != null:
		DisasterLayer.ExpireDisasters()


# 更新台风 .
func UpdateTyphoon(step: float) -> void:
	if DisasterLayer != null:
		DisasterLayer.UpdateTyphoonVisual(step)


# tick鱼 .
func TickFish(delta: float) -> void:
	if is_instance_valid(FishLayer):
		FishLayer.UpdateFishJump(delta)


# tickbirds .
func TickBirds(delta: float) -> void:
	if not is_instance_valid(BirdLayer):
		return
	# 刷鸟取点要用角色当下的脚下位置与朝向（朝向只分左右）：
	# 朝左就从屏幕左侧进、朝右就从右侧进——这样鸟一定从角色面对的那边飞进来。
	var _ground: Vector2 = Call("HeroGroundPoint", Vector2.ZERO)
	var _facing := int(Call("HeroFacing", -1))
	BirdLayer.SetHeroAnchor(_ground, _facing)
	BirdLayer.Tick(delta, HeroCell())


# trigger天灾 .
func TriggerDisaster(kind: StringName) -> void:
	if DisasterLayer == null:
		return
	TriggerDisasterAt(kind, HeroCell(), DisasterLayer.DISASTER_TEST_RADIUS)


# center 是落点,测试按钮打玩家脚下，运行时用排班挑出来的随机格 .
func TriggerDisasterAt(kind: StringName, center: Vector2i, radius: int,
		durationHours := 0.0) -> void:
	if not bool(Call("loaded", false)) or (Call("map", {}) as Dictionary).is_empty():
		return
	if DisasterLayer == null:
		return
	DisasterLayer.TriggerDisasterAt(kind, center, radius, durationHours)
	# 雷击只压暗立绘、不动地面：落点九宫格里的角色还会被定身。
	if kind == &"thunder":
		ApplyLightningStun(center)
	Call("CancelPathJob")


# disasters .
func Disasters() -> Array:
	return DisasterLayer.Disasters() if DisasterLayer != null else []


# 是否windliftable .
func IsWindLiftable(obj: Dictionary) -> bool:
	return DisasterLayer != null and DisasterLayer.IsWindLiftable(obj)


# 给排班挑落点（规则在 WorldSim） .
func PickDisasterCell(rng: RandomNumberGenerator, disasterKind := "") -> Vector2i:
	var _sim = Call("sim")
	if _sim == null:
		return Vector2i(-1, -1)
	var _picked: Variant = _sim.PickDisasterCell(rng, disasterKind)
	return _picked if _picked is Vector2i else Vector2i(-1, -1)


# pick天气格 .
func PickWeatherCell(rng: RandomNumberGenerator) -> Vector2i:
	return WeatherLayer.PickWeatherCell(rng)


# 设置天气 .
func SetWeather(kind: StringName) -> void:
	if WeatherLayer != null:
		WeatherLayer.SetWeather(kind)


# 切换云阴影 .
func ToggleCloudShadow() -> void:
	if WeatherLayer != null:
		WeatherLayer.ToggleCloudShadow()


# 切换wind .
func ToggleWind() -> void:
	if WeatherLayer != null:
		WeatherLayer.ToggleWind()


# 天气按钮,把该天气立刻钉在玩家位置，替换现有全部天气 .
func OnDebugWeather(kind: String) -> void:
	if not bool(Call("loaded", false)):
		return
	if kind == "typhoon":
		DebugTriggerTyphoon()
		return
	if WorldEvents == null:
		return
	if kind == "thunder":
		DebugStrikeNow()
		return
	var _sim = Call("sim")
	var _hero := HeroCell()
	if _sim != null:
		_sim.DebugSetWeather(kind, _hero)
	elif WorldEvents != null:
		WorldEvents.DebugSetWeather(kind, _hero)
	WeatherLayer.UpdateRuntime(_hero)
	WeatherLayer.UpdateVisual(0.016)
	if kind == "cloud":
		# 面板的"云"是测试按钮：清掉当前一波立刻重开，不用等自然节奏。
		WeatherLayer.DebugRestartClouds()


# 雷击按钮,没雨先补一场大雨钉在玩家位置，再立刻劈一次（绕开勾选与概率，链路照旧） .
func DebugStrikeNow() -> void:
	var _hasRain := false
	for _entry in WorldEvents.ActiveWeather():
		if str(_entry.get("kind", "")) in ["lightRain", "moderateRain", "heavyRain"]:
			_hasRain = true
			break
	var _hero := HeroCell()
	if not _hasRain:
		var _sim = Call("sim")
		if _sim != null:
			_sim.DebugSetWeather("heavyRain", _hero)
		else:
			WorldEvents.DebugSetWeather("heavyRain", _hero)
	WeatherLayer.UpdateRuntime(_hero)
	WeatherLayer.UpdateVisual(0.016)
	var _cell := _hero + Vector2i(randi_range(-3, 3), randi_range(-3, 3))
	WeatherLayer.DebugStrikeLightning(
		_cell if WORLD_LOGIC.InBounds(_cell, MapW(), MapH()) else _hero)


# 飓风按钮,在玩家脚下起一场台风 .
func DebugTriggerTyphoon() -> void:
	if DisasterLayer == null:
		return
	TriggerDisasterAt(&"typhoon", HeroCell(), DisasterLayer.DISASTER_TEST_RADIUS)


# 飞鸟按钮,立刻飞进一只 .
func OnDebugBird() -> void:
	if not bool(Call("loaded", false)) or BirdLayer == null:
		return
	var _error := str(BirdLayer.DebugSpawnBird())
	CallArg("PushEvent", "测试：一只鸟飞进来了" if _error.is_empty() else "测试：" + _error)


# 天气件命中雷击往上报,落地成灾走灾害链 .
func OnWeatherLightningStrike(cell: Vector2i) -> void:
	TriggerDisasterAt(&"thunder", cell, 2)


# 淋雨档位变化,有雨就循环播雨声，并把雨区中心作为声源位置交给声音模块 .
func OnRainStateChanged(kind: String) -> void:
	if kind.is_empty():
		FadeOutRainSfx()
		return
	var _volumeDb := -12.0
	match kind:
		"lightRain":
			_volumeDb = -14.0
		"moderateRain":
			_volumeDb = -9.0
		"heavyRain":
			_volumeDb = -4.0
	var _center := Vector2.ZERO
	var _radius := 600.0
	if WeatherLayer != null and is_instance_valid(WeatherLayer):
		var _area: Dictionary = WeatherLayer.RainArea()
		if not _area.is_empty():
			_center = _area["center"]
			_radius = maxf(float(_area["radius"]), 1.0)
	var _handle := rainSfxHandle
	if _handle >= 0 and AudioMgr.IsHandlePlaying(_handle):
		# 档位/雨区变了：只更新基准音量和声源位置，不重播（避免雨声断一下）。
		AudioMgr.SetHandleVolumeDb(_handle, _volumeDb)
		AudioMgr.SetHandlePosition(_handle, _center)
		return
	var _newHandle := AudioMgr.PlaySfx("sfxRain", {
		"loop": true,
		"volume_db": _volumeDb,
		"channel": "rain",
		"position": _center,             # 声源 = 雨区中心
		"unit_size": 1.0,               # 中心满音量
		"max_distance": _radius,         # 走到雨区边缘 → 最轻
		"falloffDb": 18.0,
	})
	rainSfxHandle = _newHandle


# 雨声渐隐后停，句柄归 -1 .
func FadeOutRainSfx() -> void:
	var _handle := rainSfxHandle
	if _handle < 0:
		return
	rainSfxHandle = -1
	AudioMgr.StopFade(_handle, 0.8)


# 雷击定身,天气系统控制，视图只负责压暗/暂停这些显示动作（host 回调） .
func ApplyLightningStun(center: Vector2i) -> void:
	if not ClockMgr.IsLive() or Call("clock", null) == null:
		return
	var _until := ClockGameMinute() + LIGHTNING_STUN_GAME_MINUTES
	var _hero: Vector2i = Call("HeroCell", Vector2i.ZERO)
	if bool(Call("moving", false)) and Call("HeroToken", null) != null:
		# 走路补间走到半格时逻辑格还停在出发格：按脚下像素现算，命中判定才不错位。
		var _live := WORLD_LOGIC.CellAt(Call("HeroGroundPoint", Vector2.ZERO),
			MapW(), MapH(), Call("tile", TILE))
		if _live.x >= 0:
			_hero = _live
	if IsInStunBox(_hero, center):
		StartHeroStun(_until, _hero)
	for _dy in range(-LIGHTNING_STUN_RADIUS, LIGHTNING_STUN_RADIUS + 1):
		for _dx in range(-LIGHTNING_STUN_RADIUS, LIGHTNING_STUN_RADIUS + 1):
			var _cell := center + Vector2i(_dx, _dy)
			if not WORLD_LOGIC.InBounds(_cell, MapW(), MapH()):
				continue
			var _byCell: Dictionary = Call("ObjectsByCell", {})
			var _obj: Dictionary = _byCell.get(_cell, {})
			if not _obj.is_empty() and str(_obj.get("type", "")) == "monster":
				var _stun: Dictionary = monsterStunUntil
				_stun[_cell] = _until


# 是否in眩晕box .
func IsInStunBox(cell: Vector2i, center: Vector2i) -> bool:
	return absi(cell.x - center.x) <= LIGHTNING_STUN_RADIUS \
		and absi(cell.y - center.y) <= LIGHTNING_STUN_RADIUS


# 玩家被雷击,立绘压暗,走路暂停 .
func StartHeroStun(until: int, liveCell: Vector2i) -> void:
	if int(Call("heroStunUntil", 0)) > 0:
		CallArg("setHeroStunUntil", until)
		return
	CallArg("setHeroStunUntil", until)
	var _sim = Call("sim")
	if _sim != null:
		_sim.SetHeroCell(liveCell)
	CallArg("ApplyHeroCell", liveCell)
	CallArg("set_hint", "雷击定身 · %d 游戏分钟" % LIGHTNING_STUN_GAME_MINUTES)
	print("HERO_STUN until=%d now=%d cell=%s" % [until, ClockGameMinute(), str(liveCell)])
	Call("CancelPathJob")
	var _token = Call("HeroToken", null)
	if _token != null and is_instance_valid(_token):
		CallArg("setHeroStunTint", _token.modulate)
		_token.modulate = Color(DISASTER_LAYER.SCORCHED_TINT.r,
			DISASTER_LAYER.SCORCHED_TINT.g, DISASTER_LAYER.SCORCHED_TINT.b, _token.modulate.a)
	var _controller = Call("HeroController", null)
	if _controller != null:
		if _controller.ActiveKind() == ConstDefine.MOVE_MODE_DIRECT:
			# 直走没有可恢复的路径：收掉手势和方向，定身结束不自己走。
			CallArg("setDirectWalking", false)
			CallArg("setFreeBlocked", false)
			Call("CancelFloatingStick")
			_controller.abort()
			CallArg("SetMoving", false)
		elif bool(Call("moving", false)):
			_controller.pause()


# 顶部时钟跨过一分钟,到点就恢复立绘/继续走路 .
func OnClockMinuteChanged(_hours: float) -> void:
	var _until := int(Call("heroStunUntil", 0))
	var _monsterStun: Dictionary = monsterStunUntil
	if _until <= 0 and _monsterStun.is_empty():
		return
	var _now := ClockGameMinute()
	if _until > 0 and _now >= _until:
		EndHeroStun()
	if _monsterStun.is_empty():
		return
	for _rawCell in _monsterStun.keys():
		if _now >= int(_monsterStun[_rawCell]):
			_monsterStun.erase(_rawCell)


# end英雄眩晕 .
func EndHeroStun() -> void:
	CallArg("setHeroStunUntil", 0)
	CallArg("set_hint", "定身结束")
	var _token = Call("HeroToken", null)
	if _token != null and is_instance_valid(_token):
		_token.modulate = Call("HeroStunTint", Color.WHITE)
	var _controller = Call("HeroController", null)
	if _controller != null:
		_controller.resume()


# 世界单位定身查询,玩家/怪同一条规则（天气系统持有） .
func IsWorldUnitStunned(cell: Vector2i) -> bool:
	if cell == HeroCell() and int(Call("heroStunUntil", 0)) > 0:
		return true
	var _monsterStun: Dictionary = monsterStunUntil
	return _monsterStun.has(cell)


# 顶部时钟走到第几个游戏分钟（从第 0 天 00:00 起算） .
func ClockGameMinute() -> int:
	var _sim = Call("sim")
	return int(_sim.GameMinute()) if _sim != null else 0


# 英雄格 .
func HeroCell() -> Vector2i:
	var _raw: Variant = Call("HeroCell", Vector2i.ZERO)
	return _raw if _raw is Vector2i else Vector2i.ZERO


# 地图w .
func MapW() -> int:
	return int(Call("MapW", 0))


# 地图h .
func MapH() -> int:
	return int(Call("MapH", 0))


# call .
func Call(name: String, fallback: Variant = null) -> Variant:
	var _fn: Variant = host.get(name, null)
	if _fn is Callable and (_fn as Callable).is_valid():
		return (_fn as Callable).call()
	return fallback


# callarg .
func CallArg(name: String, arg: Variant, fallback: Variant = null) -> Variant:
	var _fn: Variant = host.get(name, null)
	if _fn is Callable and (_fn as Callable).is_valid():
		return (_fn as Callable).call(arg)
	return fallback




# 格in雨 .
func CellInRain(cell: Vector2i) -> bool:
	if WeatherLayer == null:
		return false
	var _area: Dictionary = WeatherLayer.RainArea()
	if _area.is_empty():
		return false
	var _heroPos: Vector2 = CallArg("HeroPos", cell, Vector2.ZERO)
	var _ground: Vector2 = _heroPos + Vector2(HERO_SIZE.x * 0.5, HERO_SIZE.y - 6.0)
	return _ground.distance_to(_area["center"]) <= float(_area["radius"])


## 角色脚下那一点（立绘底边中心），刷鸟取进场高度用。走动时取真实像素位置，
## 不然补间中途脚点和画面上的人会差一格。
