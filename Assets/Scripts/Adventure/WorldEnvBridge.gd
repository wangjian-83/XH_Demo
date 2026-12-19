extends Node

# 环境桥, 属于 WorldView 模块化第 3 块. 负责天气, 灾害, 鸟, 鱼和世界事件排班的接线, 提供每帧与每秒的更新入口和调试入口.

@warning_ignore("shadowed_global_identifier")
# 世界逻辑脚本, 预加载以便调用格子换算和边界检查
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
@warning_ignore("shadowed_global_identifier")
# 世界事件运行时脚本, 供排班配置加载和类引用
const WORLD_EVENT_RUNTIME := preload("res://Assets/Scripts/Adventure/WorldEventRuntime.gd")
# 天灾层脚本, 预加载用于灾害触发和压暗配色
const DISASTER_LAYER := preload("res://Assets/Scripts/Adventure/DisasterLayer.gd")
# 世界音乐区域层脚本, 预加载用来创建音乐区域节点
const MUSIC_REGION_LAYER := preload("res://Assets/Scripts/Adventure/MusicRegionLayer.gd")

# 雷击定身时长, 按顶部游戏时钟的分钟走 5 格
const LIGHTNING_STUN_GAME_MINUTES := 5
# 雷击定身的判定半径, 以落点格为中心的九宫格
const LIGHTNING_STUN_RADIUS := 1
# 等距地图单格的世界像素尺寸
const TILE := Vector2(176.0, 88.0)
# 英雄立绘的世界像素尺寸, 用来换算脚底位置
const HERO_SIZE := Vector2(150.0, 176.0)

# 天气层节点, 负责下雨, 打雷和云层表现
var WeatherLayer = null
# 天灾层节点, 负责地震, 火山和台风等灾害表现
var DisasterLayer = null
# 鸟层节点, 负责地图上的飞鸟表现
var BirdLayer = null
# 鱼层节点, 负责水面鱼跃表现
var FishLayer = null
# 世界事件运行时实例, 由 sim 创建并持有排班状态
var WorldEvents = null
# 世界音乐区域层, 按地图 musicRegions 段决定当前播放哪首背景音乐, 只在世界域内换曲
var MusicLayer = null

# 宿主提供的回调表, 通过 Call 和 CallArg 调用其中的方法
var host: Dictionary = {}


# 被雷击定身的怪物, 键为格子坐标, 值为定身结束的游戏分钟
var monsterStunUntil: Dictionary = {}

# 淋雨循环雨声的播放句柄, 小于 0 表示当前没有在播
var rainSfxHandle := -1


# 换图或复活时清空怪物定身表, 由装载器调用
func ResetMonsterStuns() -> void:
	monsterStunUntil.clear()


# 装配环境桥, 保存宿主回调并创建世界音乐区域层
func Setup(host: Dictionary) -> void:
	self.host = host
	MusicLayer = MUSIC_REGION_LAYER.new()
	MusicLayer.name = "MusicRegionLayer"
	add_child(MusicLayer)
	MusicLayer.Setup(ConstDefine.MUSIC_WORLD_DEFAULT)


# 拆解环境桥, 天气件已在 ready 阶段提前建好, 这里只收掉天气层和雨声句柄
func Teardown() -> void:
	if WeatherLayer != null and is_instance_valid(WeatherLayer):
		WeatherLayer.Teardown()
	rainSfxHandle = -1


# 接上天气层, 绑定雷击上报和淋雨档位变化信号
func AttachWeather(layer) -> void:
	WeatherLayer = layer
	if WeatherLayer == null:
		return
	if WeatherLayer.has_signal("LightningStrikeRequested"):
		WeatherLayer.LightningStrikeRequested.connect(OnWeatherLightningStrike)
	if WeatherLayer.has_signal("RainStateChanged"):
		WeatherLayer.RainStateChanged.connect(OnRainStateChanged)


# 记录天灾, 鸟和鱼三个表现层的引用
func AttachLayers(disaster, bird, fish) -> void:
	DisasterLayer = disaster
	BirdLayer = bird
	FishLayer = fish


# 接上调试面板, 绑定天气和飞鸟两个测试按钮
func SetupDebugPanel(panel) -> void:
	if panel == null:
		return
	if panel.has_signal("WeatherRequested"):
		panel.WeatherRequested.connect(OnDebugWeather)
	if panel.has_signal("BirdRequested"):
		panel.BirdRequested.connect(OnDebugBird)


# 装载期配置天灾层并桥接 sim, 顺序与旧代码一致, 物件 configure 在两者之间由视图调用
func ConfigureDisaster(map: Dictionary, mapW: int, mapH: int, mapRoot: Node2D,
		mapClip: Control, objectsByCell: Dictionary, gridFootprints: Dictionary,
		debris: Dictionary, typeImage: Image, typeTexture: ImageTexture, objectStore) -> void:
	if DisasterLayer == null:
		return
	DisasterLayer.ConfigureMap(map, mapW, mapH, mapRoot, mapClip,
		objectsByCell, gridFootprints, debris, typeImage, typeTexture, objectStore)
	# 取 sim 实例并把天灾层交给它, 供运行时查询灾害
	var _sim = Call("sim")
	if _sim != null:
		_sim.SetDisasterBridge(DisasterLayer)


# 装载期配置鸟层和鱼层, 鸟层先拿物件 specs 的活引用, 再灌入飞鸟参数
func ConfigureBirdsFish(map: Dictionary, mapW: int, mapH: int, mapRoot: Node2D,
		mapClip: Control, objectsByCell: Dictionary, objectStream, mapBird: Dictionary) -> void:
	if BirdLayer != null:
		BirdLayer.ConfigureMap(map, mapW, mapH, mapRoot, mapClip,
			objectsByCell, objectStream.Specs())
		BirdLayer.ConfigureFlight(mapBird)
	if FishLayer != null:
		FishLayer.ConfigureMap(map, mapW, mapH, mapRoot, mapClip)


# 装载期灌入音乐区域表, 数据来自地图 JSON 的 musicRegions 段
func ConfigureMusic(regions: Array) -> void:
	if MusicLayer != null:
		MusicLayer.ConfigureRegions(regions)


# 世界读条完成后的背景音乐起播点, 进入世界音频域并按英雄脚下格选第一首
func StartMusic() -> void:
	AudioMgr.EnterZone(ConstDefine.AUDIO_ZONE_WORLD)
	if MusicLayer != null:
		MusicLayer.Start(HeroCell())


# 世界逻辑每秒一拍, 英雄换区就换曲, 跨区域判定在音乐区域层里
func UpdateMusicRegion() -> void:
	if MusicLayer != null:
		MusicLayer.Tick(HeroCell())


# 收到排班事件文本, 转给界面底栏事件框显示
func OnWorldEventText(text: String) -> void:
	CallArg("pushEvent", text)


# 换图时重置鱼, 鸟和天灾三个表现层
func ResetLayers() -> void:
	if is_instance_valid(FishLayer):
		FishLayer.ResetForMap()
	if is_instance_valid(BirdLayer):
		BirdLayer.Reset()
	if is_instance_valid(DisasterLayer):
		DisasterLayer.ResetForMap()


# 装配世界事件运行时, 用地图配置创建排班并交给天气层查询
func SetupWorldEvents(mapWorldEvents: Dictionary) -> Variant:
	# 优先使用地图带的世界事件配置, 为空时读取默认配置
	var _config: Dictionary = mapWorldEvents
	if _config.is_empty():
		_config = WORLD_EVENT_RUNTIME.LoadConfig()
	WorldEvents = null
	# 取 sim 实例并让它创建世界事件运行时
	var _sim = Call("sim")
	if _sim == null:
		return null
	_sim.SetupWorldEvents(_config)
	WorldEvents = _sim.WorldEvents()
	# 排班建好后交给天气层, 它需要查询当前天气与雷击雨旗
	if WeatherLayer != null:
		WeatherLayer.BindWorldEvents(WorldEvents)
	return WorldEvents


# 天气渲染拍, 返回两帧闸门累计步长, 返回 0 表示这一帧没到渲染拍
func RenderTick(delta: float) -> float:
	if WeatherLayer != null and is_instance_valid(WeatherLayer):
		return WeatherLayer.RenderTick(delta)
	return 0.0


# 渲染拍到达后推进天气画面与灾害画面, 顺序与旧的处理流程一致
func RenderVisual(step: float) -> void:
	if step <= 0.0:
		return
	if WeatherLayer != null and is_instance_valid(WeatherLayer):
		WeatherLayer.UpdateVisual(step)
	if DisasterLayer != null:
		DisasterLayer.UpdateDisasters(step)


# 推进云层飘动画面
func UpdateClouds(step: float) -> void:
	if step > 0.0 and WeatherLayer != null and is_instance_valid(WeatherLayer):
		WeatherLayer.UpdateClouds(step)


# 推进天气运行时, 按英雄所在格更新当前天气效果
func UpdateWeatherRuntime() -> void:
	if WeatherLayer != null and is_instance_valid(WeatherLayer):
		WeatherLayer.UpdateRuntime(HeroCell())


# 清理已经到期的天灾
func ExpireDisasters() -> void:
	if DisasterLayer != null:
		DisasterLayer.ExpireDisasters()


# 推进台风画面
func UpdateTyphoon(step: float) -> void:
	if DisasterLayer != null:
		DisasterLayer.UpdateTyphoonVisual(step)


# 推进鱼跃动画
func TickFish(delta: float) -> void:
	if is_instance_valid(FishLayer):
		FishLayer.UpdateFishJump(delta)


# 推进飞鸟动画, 并把英雄脚下位置和朝向告诉鸟层
func TickBirds(delta: float) -> void:
	if not is_instance_valid(BirdLayer):
		return
	# 刷鸟取点要用角色当下的脚下位置与朝向, 朝向只分左右
	# 朝左就从屏幕左侧进, 朝右就从右侧进, 这样鸟一定从角色面对的那边飞进来
	var _ground: Vector2 = Call("heroGroundPoint", Vector2.ZERO)
	# 取英雄朝向, 朝向只分左右, 供鸟层决定从哪侧进场
	var _facing := int(Call("heroFacing", -1))
	BirdLayer.SetHeroAnchor(_ground, _facing)
	BirdLayer.Tick(delta, HeroCell())


# 在英雄所在格触发一场指定类型的测试天灾
func TriggerDisaster(kind: StringName) -> void:
	if DisasterLayer == null:
		return
	TriggerDisasterAt(kind, HeroCell(), DisasterLayer.DISASTER_TEST_RADIUS)


# center 是落点, 测试按钮打玩家脚下, 运行时用排班挑出来的随机格
func TriggerDisasterAt(kind: StringName, center: Vector2i, radius: int,
		durationHours := 0.0) -> void:
	if not bool(Call("loaded", false)) or (Call("map", {}) as Dictionary).is_empty():
		return
	if DisasterLayer == null:
		return
	DisasterLayer.TriggerDisasterAt(kind, center, radius, durationHours)
	# 雷击不改变地形，落点九宫格里的角色仍会被定身。
	if kind == &"thunder":
		ApplyLightningStun(center)
	else:
		Call("cancelPathJob")


# 当前生效中的天灾列表
func Disasters() -> Array:
	return DisasterLayer.Disasters() if DisasterLayer != null else []


# 判断物件能否被台风吹起
func IsWindLiftable(obj: Dictionary) -> bool:
	return DisasterLayer != null and DisasterLayer.IsWindLiftable(obj)


# 给排班挑一个天灾落点, 具体规则在 WorldSim 里
func PickDisasterCell(rng: RandomNumberGenerator, disasterKind := "") -> Vector2i:
	# 取 sim 实例, 没有 sim 时返回无效落点
	var _sim = Call("sim")
	if _sim == null:
		return Vector2i(-1, -1)
	# 让 WorldSim 按规则挑落点, 只接受格子坐标结果
	var _picked: Variant = _sim.PickDisasterCell(rng, disasterKind)
	return _picked if _picked is Vector2i else Vector2i(-1, -1)


# 给排班挑一个天气落点格
func PickWeatherCell(rng: RandomNumberGenerator) -> Vector2i:
	return WeatherLayer.PickWeatherCell(rng)


# 设置当前天气类型
func SetWeather(kind: StringName) -> void:
	if WeatherLayer != null:
		WeatherLayer.SetWeather(kind)


# 切换云阴影开关
func ToggleCloudShadow() -> void:
	if WeatherLayer != null:
		WeatherLayer.ToggleCloudShadow()


# 切换风力开关
func ToggleWind() -> void:
	if WeatherLayer != null:
		WeatherLayer.ToggleWind()


# 调试面板的天气按钮, 把指定天气立刻钉在玩家位置并替换现有天气
func OnDebugWeather(kind: String) -> void:
	if not bool(Call("loaded", false)):
		return
	if kind == "typhoon":
		DebugTriggerTyphoon()
		return
	if WorldEvents == null:
		return
	# 雷击按钮走独立流程, 直接补雨并落雷
	if kind == "thunder":
		DebugStrikeNow()
		return
	# 取 sim 实例, 让运行时把天气钉到英雄所在格
	var _sim = Call("sim")
	# 英雄当前所在格, 作为测试天气的落点
	var _hero := HeroCell()
	if _sim != null:
		_sim.DebugSetWeather(kind, _hero)
	elif WorldEvents != null:
		WorldEvents.DebugSetWeather(kind, _hero)
	WeatherLayer.UpdateRuntime(_hero)
	WeatherLayer.UpdateVisual(0.016)
	if kind == "cloud":
		# 面板里的云是测试按钮, 清掉当前一波立刻重开, 不用等自然节奏
		WeatherLayer.DebugRestartClouds()


# 雷击按钮。没下雨就先在玩家位置补一场大雨，然后立刻劈一次。绕开勾选和概率，流程照旧。
func DebugStrikeNow() -> void:
	# 标记当前是否已经有生效中的雨
	var _hasRain := false
	# 遍历生效中的天气, 查找有没有雨
	for _entry in WorldEvents.ActiveWeather():
		if str(_entry.get("kind", "")) in ["lightRain", "moderateRain", "heavyRain"]:
			_hasRain = true
			break
	# 英雄当前所在格, 作为补雨和落雷的参考位置
	var _hero := HeroCell()
	if not _hasRain:
		# 取 sim 实例, 没雨时先补一场大雨
		var _sim = Call("sim")
		if _sim != null:
			_sim.DebugSetWeather("heavyRain", _hero)
		else:
			WorldEvents.DebugSetWeather("heavyRain", _hero)
	WeatherLayer.UpdateRuntime(_hero)
	WeatherLayer.UpdateVisual(0.016)
	# 在英雄附近随机偏移三格内挑一个落雷格
	var _cell := _hero + Vector2i(randi_range(-3, 3), randi_range(-3, 3))
	WeatherLayer.DebugStrikeLightning(
		_cell if WORLD_LOGIC.InBounds(_cell, MapW(), MapH()) else _hero)


# 台风按钮, 在玩家脚下触发一场台风
func DebugTriggerTyphoon() -> void:
	if DisasterLayer == null:
		return
	TriggerDisasterAt(&"typhoon", HeroCell(), DisasterLayer.DISASTER_TEST_RADIUS)


# 飞鸟按钮, 立刻让一只鸟飞进来
func OnDebugBird() -> void:
	if not bool(Call("loaded", false)) or BirdLayer == null:
		return
	# 让鸟层立刻生成一只鸟, 返回空串表示成功
	var _error := str(BirdLayer.DebugSpawnBird())
	CallArg("pushEvent", "测试：一只鸟飞进来了" if _error.is_empty() else "测试：" + _error)


# 天气层命中雷击后往上报, 在这里落地成灾走灾害链
func OnWeatherLightningStrike(cell: Vector2i) -> void:
	TriggerDisasterAt(&"thunder", cell, 2)


# 淋雨档位变化, 有雨就循环播放雨声, 并把雨区中心作为声源位置交给声音模块
func OnRainStateChanged(kind: String) -> void:
	if kind.is_empty():
		FadeOutRainSfx()
		return
	# 雨声基准音量, 默认按中等雨量处理
	var _volumeDb := -12.0
	match kind:
		"lightRain":
			_volumeDb = -14.0
		"moderateRain":
			_volumeDb = -9.0
		"heavyRain":
			_volumeDb = -4.0
	# 雨区中心位置, 没取到雨区时用默认值
	var _center := Vector2.ZERO
	# 雨区半径, 没取到雨区时用默认值
	var _radius := 600.0
	if WeatherLayer != null and is_instance_valid(WeatherLayer):
		# 读取当前雨区数据, 拿中心点和半径
		var _area: Dictionary = WeatherLayer.RainArea()
		if not _area.is_empty():
			_center = _area["center"]
			_radius = maxf(float(_area["radius"]), 1.0)
	# 当前雨声句柄, 用来判断能否复用现有循环
	var _handle := rainSfxHandle
	if _handle >= 0 and AudioMgr.IsHandlePlaying(_handle):
		# 档位或雨区变了, 只更新基准音量和声源位置, 不重播以免雨声断开一下
		AudioMgr.SetHandleVolumeDb(_handle, _volumeDb)
		AudioMgr.SetHandlePosition(_handle, _center)
		return
	# 播放循环雨声并记录新句柄, 之后档位变化只改参数
	var _newHandle := AudioMgr.PlaySfx("sfxRain", {
		# 雨声参数, 循环播放, 音量按当前雨势档位, 声源放在雨区中心
		"loop": true,
		"volumeDb": _volumeDb,
		"channel": "rain",
		"position": _center,             # 声源放在雨区中心
		"unitSize": 1.0,               # 中心满音量
		"maxDistance": _radius,         # 走到雨区边缘时最轻
		"falloffDb": 18.0,
	})
	rainSfxHandle = _newHandle


# 雨声渐隐后停止播放, 句柄恢复为空值
func FadeOutRainSfx() -> void:
	# 取当前雨声句柄, 小于 0 说明没有在播
	var _handle := rainSfxHandle
	if _handle < 0:
		return
	rainSfxHandle = -1
	AudioMgr.StopFade(_handle, 0.8)


# 雷击定身, 由天气系统控制, 视图只负责压暗和暂停这些显示动作, 通过 host 回调
func ApplyLightningStun(center: Vector2i) -> void:
	if not ClockMgr.IsLive() or Call("clock", null) == null:
		return
	# 计算定身结束的游戏分钟, 当前分钟加固定时长
	var _until := ClockGameMinute() + LIGHTNING_STUN_GAME_MINUTES
	# 英雄所在格, 默认取逻辑格
	var _hero: Vector2i = Call("heroCell", Vector2i.ZERO)
	if bool(Call("moving", false)) and Call("heroToken", null) != null:
		# 走路补间走到半格时逻辑格还停在出发格, 按脚下像素现算, 命中判定才不错位
		var _live := WORLD_LOGIC.CellAt(Call("heroGroundPoint", Vector2.ZERO),
			MapW(), MapH(), Call("tile", TILE))
		if _live.x >= 0:
			_hero = _live
	if IsInStunBox(_hero, center):
		StartHeroStun(_until, _hero)
	# 遍历雷击落点上下各一格
	for _dy in range(-LIGHTNING_STUN_RADIUS, LIGHTNING_STUN_RADIUS + 1):
		# 遍历雷击落点左右各一格, 形成九宫格
		for _dx in range(-LIGHTNING_STUN_RADIUS, LIGHTNING_STUN_RADIUS + 1):
			# 当前要检查的九宫格坐标
			var _cell := center + Vector2i(_dx, _dy)
			if not WORLD_LOGIC.InBounds(_cell, MapW(), MapH()):
				continue
			# 取地图物件索引, 按格子查有没有怪物
			var _byCell: Dictionary = Call("objectsByCell", {})
			# 当前格上的物件数据, 没有时为空
			var _obj: Dictionary = _byCell.get(_cell, {})
			if not _obj.is_empty() and str(_obj.get("type", "")) == "monster":
				# 怪物定身表, 记录这格怪物定身到哪个游戏分钟
				var _stun: Dictionary = monsterStunUntil
				_stun[_cell] = _until


# 判断格子是否在雷击定身的九宫格范围内
func IsInStunBox(cell: Vector2i, center: Vector2i) -> bool:
	return absi(cell.x - center.x) <= LIGHTNING_STUN_RADIUS \
		and absi(cell.y - center.y) <= LIGHTNING_STUN_RADIUS


# 玩家被雷击后开始定身, 立绘压暗并暂停走路
func StartHeroStun(until: int, liveCell: Vector2i) -> void:
	if int(Call("heroStunUntil", 0)) > 0:
		CallArg("setHeroStunUntil", until)
		return
	CallArg("setHeroStunUntil", until)
	# 取 sim 实例, 把英雄逻辑格同步到实际所在一格
	var _sim = Call("sim")
	if _sim != null:
		_sim.SetHeroCell(liveCell)
	CallArg("applyHeroCell", liveCell)
	CallArg("setHint", "雷击定身 · %d 游戏分钟" % LIGHTNING_STUN_GAME_MINUTES)
	print("HERO_STUN until=%d now=%d cell=%s" % [until, ClockGameMinute(), str(liveCell)])
	Call("cancelPathJob")
	# 取英雄立绘节点, 定身前保存原色
	var _token = Call("heroToken", null)
	if _token != null and is_instance_valid(_token):
		CallArg("setHeroStunTint", _token.modulate)
		_token.modulate = Color(DISASTER_LAYER.SCORCHED_TINT.r,
			DISASTER_LAYER.SCORCHED_TINT.g, DISASTER_LAYER.SCORCHED_TINT.b, _token.modulate.a)
	# 取英雄移动控制器, 按当前移动方式暂停
	var _controller = Call("heroController", null)
	if _controller != null:
		if _controller.ActiveKind() == ConstDefine.MOVE_MODE_DIRECT:
			# 直走没有可恢复的路径, 收掉手势和方向, 定身后不会自己继续走
			CallArg("setDirectWalking", false)
			CallArg("setFreeBlocked", false)
			Call("cancelFloatingStick")
			_controller.Abort()
			CallArg("setMoving", false)
		elif bool(Call("moving", false)):
			_controller.Pause()


# 顶部时钟跨过一分钟, 到点就恢复英雄立绘并继续走路, 同时清理到期的怪物定身
func OnClockMinuteChanged(_hours: float) -> void:
	# 英雄定身结束的游戏分钟, 0 表示未定身
	var _until := int(Call("heroStunUntil", 0))
	# 怪物定身表, 按格子记录结束分钟
	var _monsterStun: Dictionary = monsterStunUntil
	if _until <= 0 and _monsterStun.is_empty():
		return
	# 当前游戏分钟, 用来判断哪些定身已经到期
	var _now := ClockGameMinute()
	if _until > 0 and _now >= _until:
		EndHeroStun()
	if _monsterStun.is_empty():
		return
	# 遍历怪物定身表, 清掉已经到期的格子
	for _rawCell in _monsterStun.keys():
		if _now >= int(_monsterStun[_rawCell]):
			_monsterStun.erase(_rawCell)


# 结束英雄定身, 恢复立绘颜色并继续之前的移动
func EndHeroStun() -> void:
	CallArg("setHeroStunUntil", 0)
	CallArg("setHint", "定身结束")
	# 取英雄立绘节点, 恢复定身前保存的颜色
	var _token = Call("heroToken", null)
	if _token != null and is_instance_valid(_token):
		_token.modulate = Call("heroStunTint", Color.WHITE)
	# 取英雄移动控制器, 恢复之前的移动
	var _controller = Call("heroController", null)
	if _controller != null:
		_controller.Resume()


# 世界单位定身查询, 玩家和怪物同一条规则, 定身状态由天气系统持有
func IsWorldUnitStunned(cell: Vector2i) -> bool:
	if cell == HeroCell() and int(Call("heroStunUntil", 0)) > 0:
		return true
	# 怪物定身表, 直接按格子查询
	var _monsterStun: Dictionary = monsterStunUntil
	return _monsterStun.has(cell)


# 顶部时钟走到第几个游戏分钟, 从第 0 天 0 点起算
func ClockGameMinute() -> int:
	# 取 sim 实例, 从游戏时钟读当前分钟
	var _sim = Call("sim")
	return int(_sim.GameMinute()) if _sim != null else 0


# 英雄当前所在的逻辑格子
func HeroCell() -> Vector2i:
	# 从宿主取英雄格, 结果不是格子坐标时退回原点
	var _raw: Variant = Call("heroCell", Vector2i.ZERO)
	return _raw if _raw is Vector2i else Vector2i.ZERO


# 地图宽度, 单位是格子
func MapW() -> int:
	return int(Call("mapW", 0))


# 地图高度, 单位是格子
func MapH() -> int:
	return int(Call("mapH", 0))


# 调用宿主提供的无参回调, 没有命中时返回备选值
func Call(name: String, fallback: Variant = null) -> Variant:
	# 从宿主回调表里按名字取方法
	var _fn: Variant = host.get(name, null)
	if _fn is Callable and (_fn as Callable).is_valid():
		return (_fn as Callable).call()
	return fallback


# 调用宿主提供的单参回调, 没有命中时返回备选值
func CallArg(name: String, arg: Variant, fallback: Variant = null) -> Variant:
	# 从宿主回调表里按名字取方法
	var _fn: Variant = host.get(name, null)
	if _fn is Callable and (_fn as Callable).is_valid():
		return (_fn as Callable).call(arg)
	return fallback




# 判断格子对应的角色脚下位置是否落在当前雨区
func CellInRain(cell: Vector2i) -> bool:
	if WeatherLayer == null:
		return false
	# 读取当前雨区数据, 空雨区直接判定不在雨中
	var _area: Dictionary = WeatherLayer.RainArea()
	if _area.is_empty():
		return false
	# 取格子对应的角色世界位置, 失败时用原点
	var _heroPos: Vector2 = CallArg("heroPos", cell, Vector2.ZERO)
	# 把角色位置换算成脚下地面点
	var _ground: Vector2 = _heroPos + Vector2(HERO_SIZE.x * 0.5, HERO_SIZE.y - 6.0)
	return _ground.distance_to(_area["center"]) <= float(_area["radius"])


## 角色脚下那一点, 也就是立绘底边中心, 刷鸟时用来取进场高度. 走动时取真实像素位置,
## 不然补间中途脚点和画面上的人会差一格
