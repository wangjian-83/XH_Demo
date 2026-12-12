class_name WorldEventRuntime
extends RefCounted

## 世界事件运行时（第 1 步：天灾排班）。
## 固定模式照地图里排好的时间轴；随机/完全随机按每种天灾自己的间隔循环。
## 一轮排完从最后一个时刻重新起算；完全随机在每轮结束时重摇参数。
## E2-S3：改为 scene-free 的纯排班件（RefCounted）——不碰场景树、不碰内核任务/性能计点，
## 排班骰子、每游戏小时秒数、落点/落地全部经 setup 端口注入；状态归 WorldSim 持有。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const INDEX_PATH := ConstDefine.MAP_INDEX_PATH
## 世界事件触发时对外喊一声，界面拿去显示在左下角的事件框里。
signal WorldEvent(text: String)

const KIND_NAMES := {
	"quake": "地震", "volcano": "火山", "typhoon": "台风", "thunder": "雷击",
	"lightRain": "小雨", "moderateRain": "中雨", "heavyRain": "大雨",
	"lightWind": "微风", "moderateWind": "中风", "cloud": "云", "fog": "雾", "snow": "雪",
}
const DEFAULT_RADIUS := {"quake": 3, "volcano": 3, "typhoon": 3, "thunder": 2}
## 雷击不是独立天气：它只是雨的附属，排班/随机池里一律剔除这个种类。
## 编辑器里的 thunder 配置只作为数据留着，运行时永远不进 active_weather。
const THUNDER_KIND := "thunder"
## 三档雨：三者的 lightning/thunder 勾选各自独立（见 _config.rain）。
const RAIN_KINDS := ["lightRain", "moderateRain", "heavyRain"]
## 雾：每片雾落地时按 _config.fog 的 density_min~density_max 摇一个浓度，挂在自己身上。
## 面板没这一段（改动之前存的图）用下面这组默认，与面板自带的两格显示值一致。
const FOG_KIND := "fog"
const FOG_DENSITY_MIN_DEFAULT := 0.5
const FOG_DENSITY_MAX_DEFAULT := 0.8
## 台风默认持续 2 游戏小时（默认昼夜下约现实 30 秒）；地图配置里的 duration_hours 可以覆盖。
const TYPHOON_HOURS_DEFAULT := 2.0
## 进世界后第一场事件不要等满随机间隔，固定落在 2 游戏小时（默认昼夜下约现实 30 秒）后。
const FIRST_EVENT_HOURS := 2.0
const MIN_INTERVAL := 5
## 端口没接时钟时的兜底标尺：默认昼夜 4+2 分钟 ⇒ 每游戏小时 15 秒。
const HOUR_SECONDS_FALLBACK := 15.0

## 每游戏小时多少现实秒：由 sim 时钟经端口现取，不在这里留副本。
func SecondsPerGameHour() -> float:
	var _value: Variant = hourSecondsCall.call() if hourSecondsCall.is_valid() else HOUR_SECONDS_FALLBACK
	return maxf(float(_value), 0.001)


func MinutesToHours(minutes: int) -> float:
	return float(minutes) * 60.0 / SecondsPerGameHour()

var pickWeather: Callable
var pickDisaster: Callable
var triggerDisaster: Callable
var hourSecondsCall: Callable
## 排班骰子由 sim 注入（同一局同一 seed 同一条流），本件自己永不播种。
var rng := RandomNumberGenerator.new()
var config: Dictionary = {}
var mode := "fixed"
var nowHour := 0.0
var timeline: Array = []
var timelineIndex := 0
var cycleBase := 0
var periods: Array = []
var roundEnd := 0.0
## 天气：生效中的事件 + 排班（随机模式按每种天气的间隔，固定模式按天气集合）。
var weather: Array = []
var weatherPeriods: Array = []
var weatherSets: Array = []
## 排班第一次 tick 时对齐到当前游戏时间；否则开局会把 0 点以来该发生的事件一次性补放。
var rebaseHour := -1.0


## 世界事件跟着地图走：读 current.json 指向的那张图里的 world_events。
static func LoadConfig() -> Dictionary:
	if not FileAccess.file_exists(INDEX_PATH):
		return {}
	var _index: Dictionary = GEN.LoadMap(INDEX_PATH)
	var _path := str(_index.get("path", ""))
	if not _path.begins_with("res://") or not FileAccess.file_exists(_path):
		return {}
	var _full: Dictionary = GEN.LoadMap(_path)
	return _full.get(ConstDefine.FIELD_WORLD_EVENTS, {})


## 端口（S3）：pick_weather / pick_disaster / trigger_disaster 是落点与落地成灾的回叫；
## hour_seconds 每游戏小时现实秒；rng 是 sim 的排班骰子（同 seed 同序列）。
## 端口失效即视为排班停摆，不退回全局随机。
## 兼容旧调用：第二个参数若直接是 Callable，按 S3 前的
## setup(config, pick_weather, pick_disaster, trigger_disaster) 形状收下（探针仍可自建）。
func Setup(config: Dictionary, ports: Variant = null,
		legacyPickDisaster: Variant = null, legacyTrigger: Variant = null) -> void:
	self.config = config
	var _resolved: Dictionary = {}
	if ports is Dictionary:
		_resolved = ports
	elif ports is Callable:
		_resolved = {"pickWeather": ports}
		if legacyPickDisaster is Callable:
			_resolved["pickDisaster"] = legacyPickDisaster
		if legacyTrigger is Callable:
			_resolved["triggerDisaster"] = legacyTrigger
	pickWeather = _resolved.get("pickWeather", Callable())
	pickDisaster = _resolved.get("pickDisaster", Callable())
	triggerDisaster = _resolved.get("triggerDisaster", Callable())
	hourSecondsCall = _resolved.get("HourSeconds", Callable())
	var _rngValue: Variant = _resolved.get("rng", null)
	if _rngValue is RandomNumberGenerator:
		rng = _rngValue as RandomNumberGenerator
	else:
		rng = RandomNumberGenerator.new()
		rng.seed = int(config.get("seed", int(_resolved.get("defaultSeed", 12345))))
	mode = str(config.get("mode", "fixed"))
	# 存档恢复：排班状态由 load_state 灌回，跳过 _build（否则重摇一次会白吃掉骰子）。
	if not bool(_resolved.get("skipBuild", false)):
		Build()


func IsActive() -> bool:
	return not config.is_empty() and pickDisaster.is_valid()


func Build() -> void:
	timeline.clear()
	periods.clear()
	weather.clear()
	weatherPeriods.clear()
	weatherSets.clear()
	timelineIndex = 0
	cycleBase = 0
	roundEnd = 0.0
	rebaseHour = -1.0
	if mode == "fixed":
		var _disaster: Dictionary = config.get("disaster", {})
		for _raw in _disaster.get("timeline", []):
			if _raw is Dictionary:
				timeline.append({
					"day": int((_raw as Dictionary).get("day", 1)),
					"kinds": (_raw as Dictionary).get("kinds", []),
				})
		timeline.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["day"]) < int(b["day"]))
		BuildWeatherSets()
		return
	RollPeriods(0)


## 随机模式：每种天灾一条自己的间隔（游戏小时），第一次落在 1~interval 小时之间。
func RollPeriods(baseHour: float) -> void:
	periods.clear()
	var _params: Dictionary = config.get("randomParams", {})
	var _pool: Array = _params.get("disasterPool", [])
	var _detail: Dictionary = _params.get("disaster", {})
	var _longest := float(MIN_INTERVAL)
	for _rawKind in _pool:
		var _kind := str(_rawKind)
		# 雷击不排班：它由天气件在雨的闪电事件里按落点上报（见 weather_layer）。
		if _kind == THUNDER_KIND:
			continue
		var _entry: Dictionary = _detail.get(_kind, {})
		# 存档里只留锁死的值；没锁的这里按种子当场摇，保证同一个种子摇出同一套。
		# 频率统一以「现实分钟」存，运行时换算成游戏小时。
		var _intervalHours := float(_entry.get("intervalHours", 0.0))
		var _minutes := int(_entry.get("intervalMinutes", 0))
		if _minutes > 0:
			_intervalHours = MinutesToHours(_minutes)
		elif _intervalHours <= 0.0:
			_intervalHours = float(_entry.get("intervalDays", 0)) * 24.0
		if _intervalHours <= 0.0:
			_intervalHours = MinutesToHours(rng.randi_range(5, 30))
		_intervalHours = maxf(_intervalHours, float(MIN_INTERVAL))
		var _radius := int(_entry.get("radius", 0))
		if _radius <= 0:
			_radius = rng.randi_range(1, 6)
		_longest = maxf(_longest, _intervalHours)
		var _first := minf(MinutesToHours(rng.randi_range(5, 30)), _intervalHours)
		periods.append({
			"kind": _kind,
			"intervalHours": _intervalHours,
			"radius": _radius,
			"nextHour": baseHour + _first,
		})
	roundEnd = baseHour + maxf(_longest, RollWeatherPeriods(baseHour))


## 随机模式：每种天气一条自己的间隔（现实分钟），落下后按持续时间演一段。
func RollWeatherPeriods(baseHour: float) -> float:
	weatherPeriods.clear()
	var _params: Dictionary = config.get("randomParams", {})
	var _pool: Array = _params.get("weatherPool", [])
	var _detail: Dictionary = _params.get("weather", {})
	var _longest := float(MIN_INTERVAL)
	for _rawKind in _pool:
		var _kind := str(_rawKind)
		# 独立雷击天气不再参与随机排班：有雨的档位自己决定闪与劈。
		if _kind == THUNDER_KIND:
			continue
		var _entry: Dictionary = _detail.get(_kind, {})
		var _minutes := int(_entry.get("intervalMinutes", 0))
		var _intervalHours := MinutesToHours(_minutes) if _minutes > 0 \
			else MinutesToHours(rng.randi_range(5, 30))
		_intervalHours = maxf(_intervalHours, 5.0)
		# 这个数值的含义分两种：除雾以外都是游戏小时；雾这一档读的是现实分钟，
		# 折成到期用的等效小时在 _spawn_weather 里做。键名沿用 duration_hours 没换。
		var _duration := float(_entry.get("durationHours", 0))
		if _duration <= 0.0:
			_duration = float(rng.randi_range(1, 24))
		var _radius := int(_entry.get("radius", 0))
		if _radius <= 0:
			_radius = rng.randi_range(41, 100)
		_longest = maxf(_longest, _intervalHours)
		var _first := minf(MinutesToHours(rng.randi_range(5, 30)), _intervalHours)
		weatherPeriods.append({
			"kind": _kind,
			"intervalHours": _intervalHours,
			"durationHours": _duration,
			"radius": _radius,
			"nextHour": baseHour + _first,
		})
	return _longest


## 固定模式：每个天气集合按自己的时间轴（游戏天）或"每 N 天"循环。
func BuildWeatherSets() -> void:
	weatherSets.clear()
	for _raw in config.get("weatherSets", []):
		if not (_raw is Dictionary):
			continue
		var _cfg: Dictionary = _raw
		# members 里混着 thunder 也只保留天气本体的种类：雷击跟着雨走，不单独出场。
		var _members: Array = []
		for _rawKind in _cfg.get("members", []):
			var _kind := str(_rawKind)
			if _kind == THUNDER_KIND or _kind.is_empty() or _members.has(_kind):
				continue
			_members.append(_kind)
		if _members.is_empty():
			continue
		var _setMode := str(_cfg.get("mode", "timeline"))
		var _days: Array = (_cfg.get("timeline", []) as Array).duplicate()
		_days.sort()
		var _entry := {
			"members": _members,
			"mode": _setMode,
			"timeline": _days,
			"repeatDays": maxi(1, int(_cfg.get("repeatDays", 7))),
			"durationHours": float(_cfg.get("durationHours", 6)),
			"radius": int(_cfg.get("radius", 30)),
			"index": 0,
			"baseDay": 0,
			"nextHour": 0.0,
		}
		if _setMode == "timeline" and not _days.is_empty():
			_entry["nextHour"] = float(int(_days[0])) * 24.0
		elif _setMode == "timeline":
			continue
		else:
			_entry["nextHour"] = float(_entry["repeatDays"]) * 24.0
		weatherSets.append(_entry)


func TickWeather(hour: float) -> void:
	for _i in range(weather.size() - 1, -1, -1):
		if hour >= float(weather[_i]["until"]):
			weather.remove_at(_i)
	if mode == "fixed":
		TickWeatherSets(hour)
	else:
		TickWeatherPeriods(hour)


func TickWeatherSets(hour: float) -> void:
	var _guard := 0
	while _guard < 32:
		_guard += 1
		var _fired := false
		for _raw in weatherSets:
			var _entry: Dictionary = _raw
			if hour < float(_entry["nextHour"]):
				continue
			SpawnSet(_entry, hour)
			_fired = true
			if str(_entry["mode"]) == "timeline":
				var _days: Array = _entry["timeline"]
				_entry["index"] = int(_entry["index"]) + 1
				if int(_entry["index"]) >= _days.size():
					_entry["index"] = 0
					_entry["baseDay"] = int(_days[_days.size() - 1])
				_entry["nextHour"] = float(int(_entry["baseDay"])
					+ int(_days[int(_entry["index"])])) * 24.0
			else:
				_entry["nextHour"] = float(_entry["nextHour"]) \
					+ float(_entry["repeatDays"]) * 24.0
		if not _fired:
			break


func SpawnSet(entry: Dictionary, hour: float) -> void:
	var _cell: Vector2i = pickWeather.call(rng)
	if _cell.x < 0:
		return
	for _rawKind in entry["members"]:
		SpawnWeather(str(_rawKind), _cell, int(entry["radius"]),
			float(entry["durationHours"]), hour)


func TickWeatherPeriods(hour: float) -> void:
	var _guard := 0
	while _guard < 32:
		_guard += 1
		var _fired := false
		for _raw in weatherPeriods:
			var _entry: Dictionary = _raw
			# 排班列表理论上已经剔过；这里再挡一次，thunder 永远不落地成天气。
			if str(_entry["kind"]) == THUNDER_KIND:
				continue
			if hour < float(_entry["nextHour"]):
				continue
			var _cell: Vector2i = pickWeather.call(rng)
			if _cell.x >= 0:
				var _duration := float(_entry["durationHours"])
				# 风是独立通道：吹的时间最多占间隔的一半，保证两阵风之间一定有停的时候。
				if ConstDefine.WIND_KINDS.has(str(_entry["kind"])):
					_duration = minf(_duration, float(_entry["intervalHours"]) * 0.5)
				SpawnWeather(str(_entry["kind"]), _cell, int(_entry["radius"]),
					_duration, hour)
			_entry["nextHour"] = float(_entry["nextHour"]) + float(_entry["intervalHours"])
			_fired = true
		if not _fired:
			break


func SpawnWeather(kind: String, cell: Vector2i, radius: int,
		durationHours: float, hour: float) -> void:
	# 最后一道闸：无论配置从哪条路把 thunder 送进来，都不让它成为 active weather。
	if kind == THUNDER_KIND:
		return
	for _i in range(weather.size() - 1, -1, -1):
		if str(weather[_i]["kind"]) == kind:
			weather.remove_at(_i)
	# 雾这一档的"持续"按现实分钟读（11-04 用户口径：雾的时间不跟昼夜长短挂钩）。
	# 到期判定走的是游戏钟，所以这里把现实分钟折成当前时钟下的等效小时数：
	# 默认白天 4 分 / 夜晚 2 分（1 游戏小时 = 15 现实秒）时，14 现实分钟 = 56 游戏小时。
	var _hours := durationHours
	if kind == FOG_KIND:
		var _hourSeconds := SecondsPerGameHour()
		if _hourSeconds > 0.0:
			_hours = durationHours * 60.0 / _hourSeconds
	var _patch := {
		"kind": kind, "cell": cell, "radius": radius,
		"until": hour + _hours,
	}
	# 浓度是每片雾自己的一份：同屏两片雾可以一浓一淡。摇值用排班这把骰子，
	# 同一个种子重开这张图，这片雾还是原来那个浓淡。
	if kind == FOG_KIND:
		_patch["density"] = RollFogDensity()
	weather.append(_patch)
	WorldEvent.emit("第 %d 天 · %s落在 (%d, %d)" % [
		int(hour / 24.0) + 1, str(KIND_NAMES.get(kind, kind)), cell.x + 1, cell.y + 1])


## 一片雾的浓度（0~1）：在 Editor 的 fog 段填的最小~最大之间摇一个落点，摇完不回写面板。
## 两个数填反了这里自己对调；缺段用与面板默认一致的那组，超过 0~1 的读数一律钳掉。
func RollFogDensity() -> float:
	var _section: Dictionary = config.get(ConstDefine.FIELD_FOG, {})
	var _lo := float(_section.get(ConstDefine.FIELD_FOG_DENSITY_MIN, FOG_DENSITY_MIN_DEFAULT))
	var _hi := float(_section.get(ConstDefine.FIELD_FOG_DENSITY_MAX, FOG_DENSITY_MAX_DEFAULT))
	if _hi < _lo:
		var _swap := _lo
		_lo = _hi
		_hi = _swap
	return clampf(rng.randf_range(_lo, _hi), 0.0, 1.0)


func ActiveWeather() -> Array:
	return weather


## 测试面板：把一种天气立刻钉在指定格。默认替换现有全部天气（测试要的是确定性，不做叠加）；
## 风例外（微风/中风两档同此）：风是独立通道，点风只换风，别把正在下的雪/雨一起清掉（11-02 用户报"风一出来雪就没了"）。
## 两档风之间是覆盖关系：点中风就把正在吹的微风撤掉、点微风就把中风撤掉，同一时刻只吹一档。
## 不看排班是否激活：地图没配 world_events 时也照样能钉，方便空图测画面。
## thunder 不进天气——雷是雨的附属，测试直接走 weather_layer.debug_strike_lightning。
func DebugSetWeather(kind: String, cell: Vector2i, radius: int = 60,
		durationHours: float = 6.0) -> void:
	if kind == THUNDER_KIND:
		return
	if not ConstDefine.WIND_KINDS.has(kind):
		weather.clear()
	else:
		for _i in range(weather.size() - 1, -1, -1):
			if ConstDefine.WIND_KINDS.has(str(weather[_i]["kind"])):
				weather.remove_at(_i)
	SpawnWeather(kind, cell, maxi(radius, 1), maxf(durationHours, 0.5), nowHour)


## 某一档雨在 Editor 里的勾选：{"lightning": bool, "thunder": bool}。没配给空字典。
## 雷击不是独立天气：运行时只认玩家当前淋的那一档雨。
func RainFlags(kind: String) -> Dictionary:
	var _rain: Dictionary = config.get("rain", {})
	var _entry: Variant = _rain.get(kind, {})
	if _entry is Dictionary:
		return _entry
	return {}


## 这档雨允不允许画闪电。
func RainAllowsLightning(kind: String) -> bool:
	return bool(RainFlags(kind).get("lightning", false))


## 这档雨允不允许真的劈下去。
func RainAllowsThunder(kind: String) -> bool:
	return bool(RainFlags(kind).get("thunder", false))


## Editor 的雷击触发几率（0..1）：每起一次闪电摇一次骰，摇中才真的劈下来。
## 雷击是低概率天灾，没配时按 8%。
func ThunderChance() -> float:
	var _params: Dictionary = config.get("randomParams", {})
	var _entry: Dictionary = _params.get("thunder", {})
	if not _entry.has("chance"):
		return 0.08
	return clampf(float(_entry.get("chance", 0.08)), 0.0, 1.0)


## 落雷命中后写一条天灾事件；闪电-only/未命中不走这里，也不写任何世界事件。
func ReportDisaster(kind: String, cell: Vector2i, _radius: int = 0) -> void:
	WorldEvent.emit("第 %d 天 · %s在 (%d, %d) 爆发" % [
		int(nowHour / 24.0) + 1, str(KIND_NAMES.get(kind, kind)),
		cell.x + 1, cell.y + 1])


func Tick(hour: float) -> void:
	if not IsActive():
		return
	# 随机/完全随机：第一次 tick 把排班整体挪到当前游戏时间，
	# 事件从"进世界之后"开始，而不是把 0 点以来该发生的事件一次补放。
	if mode != "fixed" and rebaseHour < 0.0:
		rebaseHour = hour
		for _raw in periods:
			var _entry: Dictionary = _raw
			_entry["nextHour"] = float(_entry["nextHour"]) + hour
		for _raw in weatherPeriods:
			var _entry: Dictionary = _raw
			_entry["nextHour"] = float(_entry["nextHour"]) + hour
		roundEnd += hour
		# 首场别让玩家干等 5~30 分钟：把最早的一条拉到 2 游戏小时（约 30 秒）后，
		# 其余排班跟着整体前移同样的量，之后仍按各自间隔走。
		var _earliest := INF
		for _raw in periods:
			_earliest = minf(_earliest, float((_raw as Dictionary)["nextHour"]))
		for _raw in weatherPeriods:
			_earliest = minf(_earliest, float((_raw as Dictionary)["nextHour"]))
		if is_finite(_earliest):
			var _pull := _earliest - hour - FIRST_EVENT_HOURS
			if _pull > 0.0:
				for _raw in periods:
					var _entry: Dictionary = _raw
					_entry["nextHour"] = float(_entry["nextHour"]) - _pull
				for _raw in weatherPeriods:
					var _entry: Dictionary = _raw
					_entry["nextHour"] = float(_entry["nextHour"]) - _pull
				roundEnd -= _pull
	nowHour = hour
	TickWeather(hour)
	if mode == "fixed":
		TickTimeline(hour)
	else:
		TickPeriods(hour)


func TickTimeline(hour: float) -> void:
	if timeline.is_empty():
		return
	var _guard := 0
	while _guard < 64:
		_guard += 1
		var _entry: Dictionary = timeline[timelineIndex]
		var _due := float(cycleBase + int(_entry["day"])) * 24.0
		if hour < _due:
			return
		FireEntry(_entry)
		timelineIndex += 1
		if timelineIndex >= timeline.size():
			timelineIndex = 0
			cycleBase += int(timeline[timeline.size() - 1]["day"])


func TickPeriods(hour: float) -> void:
	var _guard := 0
	while _guard < 64:
		_guard += 1
		var _fired := false
		for _raw in periods:
			var _entry: Dictionary = _raw
			if hour >= float(_entry["nextHour"]):
				DispatchFire(str(_entry["kind"]), int(_entry["radius"]))
				_entry["nextHour"] = float(_entry["nextHour"]) + float(_entry["intervalHours"])
				_fired = true
		if not _fired:
			break
	if mode == "fullRandom" and hour >= roundEnd:
		RollPeriods(hour)


func FireEntry(entry: Dictionary) -> void:
	var _kinds: Array = entry.get("kinds", [])
	if _kinds.is_empty():
		var _pool: Array = (config.get("disaster", {}) as Dictionary).get("pool", [])
		if _pool.is_empty():
			return
		_kinds = [_pool[rng.randi_range(0, _pool.size() - 1)]]
	for _rawKind in _kinds:
		var _kind := str(_rawKind)
		DispatchFire(_kind, int(DEFAULT_RADIUS.get(_kind, 3)))


## 到点的天灾当场爆（原分帧预算归排班外：预算只许降载，不许改结果）。
func DispatchFire(kind: String, radius: int) -> void:
	Fire(kind, radius)


func Fire(kind: String, radius: int) -> void:
	# 雷击不走天灾排班：它只由天气件起——玩家正淋着、且该档勾了"闪电"的雨才闪；
	# 闪的那一刻按 Editor 的触发几率摇一次，摇中就在玩家这片雨的圈内落一格，
	# 再经 lightning_strike_requested 上报（视图落成灾害）。这条直发路径不许抢在天气链前面排雷。
	if kind == THUNDER_KIND:
		return
	if not IsActive():
		return
	var _cell: Vector2i = pickDisaster.call(rng, kind)
	if _cell.x < 0:
		return
	triggerDisaster.call(StringName(kind), _cell, radius,
		DisasterDuration(kind))
	WorldEvent.emit("第 %d 天 · %s在 (%d, %d) 爆发" % [
		int(nowHour / 24.0) + 1, str(KIND_NAMES.get(kind, kind)), _cell.x + 1, _cell.y + 1])


## 只有台风有持续期：配置里锁了 duration_hours 就用它，否则用默认值。
func DisasterDuration(kind: String) -> float:
	if kind != "typhoon":
		return 0.0
	var _params: Dictionary = config.get("randomParams", {})
	var _detail: Dictionary = _params.get("disaster", {})
	var _entry: Dictionary = _detail.get(kind, {})
	var _hours := float(_entry.get("durationHours", 0.0))
	return _hours if _hours > 0.0 else TYPHOON_HOURS_DEFAULT


# ------------------------------------------------------------------ 排班状态（WorldSim 持有）

## 排班状态的只读快照：sim 把它挂进状态文档，checkpoint 往返用同一形状。
func StateDoc() -> Dictionary:
	return {
		"nowHour": nowHour,
		"timelineIndex": timelineIndex,
		"cycleBase": cycleBase,
		"periods": periods.duplicate(true),
		"weatherPeriods": weatherPeriods.duplicate(true),
		"weatherSets": weatherSets.duplicate(true),
		"weather": weather.duplicate(true),
		"timeline": timeline.duplicate(true),
		"roundEnd": roundEnd,
		"rebaseHour": rebaseHour,
	}


## 恢复排班状态（旧档缺键时保留当前值）；rng 状态由 sim 的流单独恢复。
func LoadState(doc: Dictionary) -> void:
	if doc.is_empty():
		return
	if doc.has("nowHour"):
		nowHour = float(doc.get("nowHour", 0.0))
	if doc.has("timelineIndex"):
		timelineIndex = int(doc.get("timelineIndex", 0))
	if doc.has("cycleBase"):
		cycleBase = int(doc.get("cycleBase", 0))
	if doc.has("periods"):
		periods = DocArray(doc.get("periods", []))
	if doc.has("weatherPeriods"):
		weatherPeriods = DocArray(doc.get("weatherPeriods", []))
	if doc.has("weatherSets"):
		weatherSets = DocArray(doc.get("weatherSets", []))
	if doc.has("weather"):
		weather = DocArray(doc.get("weather", []))
	if doc.has("timeline"):
		timeline = DocArray(doc.get("timeline", []))
	if doc.has("roundEnd"):
		roundEnd = float(doc.get("roundEnd", 0.0))
	if doc.has("rebaseHour"):
		rebaseHour = float(doc.get("rebaseHour", -1.0))


func DocArray(value: Variant) -> Array:
	if value is Array:
		return (value as Array).duplicate(true)
	return []
