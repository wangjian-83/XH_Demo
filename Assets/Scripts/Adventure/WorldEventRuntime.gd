class_name WorldEventRuntime
extends RefCounted

# 世界事件运行时, 第 1 步负责天灾排班

# 地图生成脚本, 用来读取地图索引和地图内容
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
# 地图索引文件路径
const INDEX_PATH := ConstDefine.MAP_INDEX_PATH
# 世界事件触发时发出的信号, 界面拿去显示在左下角的事件框里
signal WorldEvent(text: String)

# 各种灾害和天气的内部名到中文显示名的对照表
const KIND_NAMES := {
	"quake": "地震", "volcano": "火山", "typhoon": "台风", "thunder": "雷击",
	"lightRain": "小雨", "moderateRain": "中雨", "heavyRain": "大雨",
	"lightWind": "微风", "moderateWind": "中风", "cloud": "云", "fog": "雾", "snow": "雪",
}
# 各类天灾的默认影响半径
const DEFAULT_RADIUS := {"quake": 3, "volcano": 3, "typhoon": 3, "thunder": 2}
# 雷击不是独立天气, 它只是雨的附属, 排班和随机池里一律剔除这个种类
const THUNDER_KIND := "thunder"
# 三档雨, 每档的闪电和打雷勾选各自独立, 配在配置的 rain 段
const RAIN_KINDS := ["lightRain", "moderateRain", "heavyRain"]
# 雾, 每片雾落地时按配置 fog 段的浓度下限到上限摇一个浓度, 挂在自己身上
const FOG_KIND := "fog"
# 雾的默认最低浓度
const FOG_DENSITY_MIN_DEFAULT := 0.5
# 雾的默认最高浓度
const FOG_DENSITY_MAX_DEFAULT := 0.8
# 台风默认持续 2 游戏小时, 默认昼夜下约现实 30 秒
const TYPHOON_HOURS_DEFAULT := 2.0
# 进世界后第一场事件不要等满随机间隔, 固定落在 2 游戏小时后, 默认昼夜下约现实 30 秒
const FIRST_EVENT_HOURS := 2.0
# 随机排班的最小间隔, 单位是游戏小时
const MIN_INTERVAL := 5
# 端口没接时钟时的兜底换算, 默认昼夜 4 加 2 分钟, 每游戏小时 15 秒
const HOUR_SECONDS_FALLBACK := 15.0

# 每游戏小时多少现实秒, 由 sim 时钟经端口现取, 不在这里留副本
func SecondsPerGameHour() -> float:
	# 优先从端口取每游戏小时的现实秒数, 端口无效时用兜底值
	var _value: Variant = hourSecondsCall.call() if hourSecondsCall.is_valid() else HOUR_SECONDS_FALLBACK
	return maxf(float(_value), 0.001)


# 把现实分钟换算成游戏小时
func MinutesToHours(minutes: int) -> float:
	return float(minutes) * 60.0 / SecondsPerGameHour()

# 回调, 给天气排班挑一个落点格
var pickWeather: Callable
# 回调, 给天灾排班挑一个落点格
var pickDisaster: Callable
# 回调, 在指定格触发天灾
var triggerDisaster: Callable
# 回调, 取每游戏小时对应的现实秒数
var hourSecondsCall: Callable
# 排班骰子由 sim 注入, 同一局同一 seed 同一条随机流, 本件自己永不播种
var rng := RandomNumberGenerator.new()
# 世界事件配置, 来自地图 worldEvents 段
var config: Dictionary = {}
# 排班模式, fixed 或 random 或 fullRandom
var mode := "fixed"
# 当前游戏时间, 单位是小时
var NowHour := 0.0
# 固定模式的灾害时间轴, 每项含天数与种类列表
var timeline: Array = []
# 当前走到时间轴的第几项
var timelineIndex := 0
# 时间轴循环时的天数基准
var cycleBase := 0
# 随机模式各天灾的下一次触发排班
var periods: Array = []
# 当前随机轮次的结束时间, 单位是游戏小时
var roundEnd := 0.0
# 生效中的天气事件列表, 配合随机间隔排班或固定天气集合使用
var weather: Array = []
# 随机模式各天气的下一次触发排班
var weatherPeriods: Array = []
# 固定模式的天气集合排班
var weatherSets: Array = []
# 排班第一次 tick 时对齐到当前游戏时间, 小于 0 表示尚未对齐
var rebaseHour := -1.0


# 世界事件跟着地图走, 读 current.json 指向的那张图里的 worldEvents 段
static func LoadConfig() -> Dictionary:
	if not FileAccess.file_exists(INDEX_PATH):
		return {}
	# 读取地图索引文件
	var _index: Dictionary = GEN.LoadMap(INDEX_PATH)
	# 当前地图路径, 必须指向 res 目录下的文件
	var _path := str(_index.get("path", ""))
	if not _path.begins_with("res://") or not FileAccess.file_exists(_path):
		return {}
	# 读取当前地图内容, 取出世界事件配置
	var _full: Dictionary = GEN.LoadMap(_path)
	return _full.get(ConstDefine.FIELD_WORLD_EVENTS, {})


# 端口装配, pickWeather 和 pickDisaster 和 triggerDisaster 是落点与落地成灾的回调
func Setup(config: Dictionary, ports: Variant = null,
		legacyPickDisaster: Variant = null, legacyTrigger: Variant = null) -> void:
	self.config = config
	# 解析传入的端口参数, 支持字典或旧式回调写法
	var _resolved: Dictionary = {}
	if ports is Dictionary:
		_resolved = ports
	elif ports is Callable:
		_resolved = {"pickWeather": ports}
		if legacyPickDisaster is Callable:
			_resolved["pickDisaster"] = legacyPickDisaster
		if legacyTrigger is Callable:
			_resolved["triggerDisaster"] = legacyTrigger
	# 从解析结果绑定各个回调, 没给的端口用空回调占位
	pickWeather = _resolved.get("pickWeather", Callable())
	pickDisaster = _resolved.get("pickDisaster", Callable())
	triggerDisaster = _resolved.get("triggerDisaster", Callable())
	hourSecondsCall = _resolved.get("hourSeconds", Callable())
	# 取注入的随机数生成器, 没注入时按种子新建
	var _rngValue: Variant = _resolved.get("rng", null)
	if _rngValue is RandomNumberGenerator:
		rng = _rngValue as RandomNumberGenerator
	else:
		rng = RandomNumberGenerator.new()
		rng.seed = int(self.config.get("seed", int(_resolved.get("defaultSeed", 12345))))
	mode = str(self.config.get("mode", "fixed"))
	# 存档恢复, 排班状态由 LoadState 灌回, 这里跳过构建, 否则重摇一次会白白消耗骰子
	if not bool(_resolved.get("skipBuild", false)):
		Build()


# 判断排班是否激活, 需要配置非空且天灾落点回调有效
func IsActive() -> bool:
	return not config.is_empty() and pickDisaster.is_valid()


# 按当前模式和配置重建排班数据
func Build() -> void:
	timeline.clear()
	periods.clear()
	weather.clear()
	weatherPeriods.clear()
	weatherSets.clear()
	# 各项排班已清空, 这里把序号, 循环基准和轮次结束时间复位
	timelineIndex = 0
	cycleBase = 0
	roundEnd = 0.0
	rebaseHour = -1.0
	if mode == "fixed":
		# 固定模式的天灾配置段
		var _disaster: Dictionary = config.get("disaster", {})
		# 复制时间轴里的每一项, 只保留天数与种类列表
		for _raw in _disaster.get("timeline", []):
			if _raw is Dictionary:
				timeline.append({
					"day": int((_raw as Dictionary).get("day", 1)),
					"kinds": (_raw as Dictionary).get("kinds", []),
				})
		# 时间轴按天排序, 固定模式再把天气集合建好
		timeline.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["day"]) < int(b["day"]))
		BuildWeatherSets()
		return
	RollPeriods(0)


# 随机模式, 每种天灾有自己的间隔, 单位是游戏小时, 第一次触发落在 1 到 interval 小时之间
func RollPeriods(baseHour: float) -> void:
	periods.clear()
	# 随机模式的参数段
	var _params: Dictionary = config.get("randomParams", {})
	# 参与排班的天灾种类池
	var _pool: Array = _params.get("disasterPool", [])
	# 各种天灾自己的间隔与半径配置
	var _detail: Dictionary = _params.get("disaster", {})
	# 记录最长的间隔, 用来算整个随机轮次的结束时间
	var _longest := float(MIN_INTERVAL)
	# 逐个天灾种类建立排班项
	for _rawKind in _pool:
		# 当前天灾种类的内部名
		var _kind := str(_rawKind)
		# 雷击不排班, 它由天气层在雨的闪电事件里按落点上报, 见 WeatherLayer
		if _kind == THUNDER_KIND:
			continue
		# 当前天灾的单独配置, 没有时用空表
		var _entry: Dictionary = _detail.get(_kind, {})
		# 存档里只留锁死的值, 没锁的这里按种子当场摇, 保证同一个种子摇出同一套
		# 频率统一以现实分钟存, 运行时换算成游戏小时
		var _intervalHours := float(_entry.get("intervalHours", 0.0))
		# 配置里按现实分钟存的间隔
		var _minutes := int(_entry.get("intervalMinutes", 0))
		if _minutes > 0:
			_intervalHours = MinutesToHours(_minutes)
		elif _intervalHours <= 0.0:
			_intervalHours = float(_entry.get("intervalDays", 0)) * 24.0
		if _intervalHours <= 0.0:
			_intervalHours = MinutesToHours(rng.randi_range(5, 30))
		_intervalHours = maxf(_intervalHours, float(MIN_INTERVAL))
		# 配置里锁定的影响半径, 没锁时随机摇一个
		var _radius := int(_entry.get("radius", 0))
		if _radius <= 0:
			_radius = rng.randi_range(1, 6)
		_longest = maxf(_longest, _intervalHours)
		# 第一次触发时间不超过自身间隔
		var _first := minf(MinutesToHours(rng.randi_range(5, 30)), _intervalHours)
		periods.append({
			"kind": _kind,
			"intervalHours": _intervalHours,
			"radius": _radius,
			"nextHour": baseHour + _first,
		})
	roundEnd = baseHour + maxf(_longest, RollWeatherPeriods(baseHour))


# 随机模式, 每种天气有自己的间隔, 单位是现实分钟, 落下后按持续时间演一段
func RollWeatherPeriods(baseHour: float) -> float:
	weatherPeriods.clear()
	# 随机模式的参数段
	var _params: Dictionary = config.get("randomParams", {})
	# 参与排班的天气种类池
	var _pool: Array = _params.get("weatherPool", [])
	# 各种天气自己的间隔, 持续时间与半径配置
	var _detail: Dictionary = _params.get("weather", {})
	# 记录最长的天气间隔, 用来算整个随机轮次的结束时间
	var _longest := float(MIN_INTERVAL)
	# 逐个天气种类建立排班项
	for _rawKind in _pool:
		# 当前天气种类的内部名
		var _kind := str(_rawKind)
		# 独立雷击天气不再参与随机排班, 有雨的档位自己决定闪与劈
		if _kind == THUNDER_KIND:
			continue
		# 当前天气的单独配置, 没有时用空表
		var _entry: Dictionary = _detail.get(_kind, {})
		# 配置里按现实分钟存的间隔
		var _minutes := int(_entry.get("intervalMinutes", 0))
		# 有配置就用配置换算, 否则在 5 到 30 分钟之间摇一个间隔
		var _intervalHours := MinutesToHours(_minutes) if _minutes > 0 \
			else MinutesToHours(rng.randi_range(5, 30))
		_intervalHours = maxf(_intervalHours, 5.0)
		# 这个数值的含义分两种, 除雾以外都是游戏小时, 雾这一档读的是现实分钟,
		# 折成到期用的等效小时在 SpawnWeather 里做
		var _duration := float(_entry.get("durationHours", 0))
		if _duration <= 0.0:
			_duration = float(rng.randi_range(1, 24))
		# 配置里锁定的半径, 没锁时随机摇一个
		var _radius := int(_entry.get("radius", 0))
		if _radius <= 0:
			_radius = rng.randi_range(41, 100)
		_longest = maxf(_longest, _intervalHours)
		# 第一次触发时间不超过自身间隔
		var _first := minf(MinutesToHours(rng.randi_range(5, 30)), _intervalHours)
		weatherPeriods.append({
			"kind": _kind,
			"intervalHours": _intervalHours,
			"durationHours": _duration,
			"radius": _radius,
			"nextHour": baseHour + _first,
		})
	return _longest


# 固定模式, 每个天气集合按自己的时间轴或每隔 N 天循环
func BuildWeatherSets() -> void:
	weatherSets.clear()
	# 遍历配置里的每个固定天气集合
	for _raw in config.get("weatherSets", []):
		if not (_raw is Dictionary):
			continue
		# 当前天气集合的配置
		var _cfg: Dictionary = _raw
		# members 里混着 thunder 也只保留天气本体的种类, 雷击跟着雨走, 不单独出场
		var _members: Array = []
		# 过滤集合成员, 去掉雷击, 空名和重复项
		for _rawKind in _cfg.get("members", []):
			# 当前成员的内部名
			var _kind := str(_rawKind)
			if _kind == THUNDER_KIND or _kind.is_empty() or _members.has(_kind):
				continue
			_members.append(_kind)
		if _members.is_empty():
			continue
		# 集合的排班方式, 默认按时间轴
		var _setMode := str(_cfg.get("mode", "timeline"))
		# 时间轴天数列表, 复制一份避免改动原配置
		var _days: Array = (_cfg.get("timeline", []) as Array).duplicate()
		_days.sort()
		# 该天气集合的运行时排班项
		var _entry := {
			"members": _members,
			"mode": _setMode,
			"timeline": _days,
			# 集合的循环天数, 持续时间, 半径以及运行时游标
			"repeatDays": maxi(1, int(_cfg.get("repeatDays", 7))),
			"durationHours": float(_cfg.get("durationHours", 6)),
			"radius": int(_cfg.get("radius", 30)),
			"index": 0,
			"baseDay": 0,
			"nextHour": 0.0,
		}
		# 时间轴模式按第一个天数算首次触发, 循环模式按重复天数算
		if _setMode == "timeline" and not _days.is_empty():
			_entry["nextHour"] = float(int(_days[0])) * 24.0
		elif _setMode == "timeline":
			continue
		else:
			_entry["nextHour"] = float(_entry["repeatDays"]) * 24.0
		weatherSets.append(_entry)


# 推进天气排班, 先清掉到期天气再按模式触发新天气
func TickWeather(hour: float) -> void:
	# 倒序遍历生效天气, 移除已经到期的项
	for _i in range(weather.size() - 1, -1, -1):
		if hour >= float(weather[_i]["until"]):
			weather.remove_at(_i)
	if mode == "fixed":
		TickWeatherSets(hour)
	else:
		TickWeatherPeriods(hour)


# 推进固定模式的天气集合排班
func TickWeatherSets(hour: float) -> void:
	# 本次 tick 的循环保护计数
	var _guard := 0
	while _guard < 32:
		_guard += 1
		# 这一次是否有集合触发过。
		var _fired := false
		# 遍历所有天气集合, 到点就生成
		for _raw in weatherSets:
			# 当前天气集合的排班项
			var _entry: Dictionary = _raw
			if hour < float(_entry["nextHour"]):
				continue
			SpawnSet(_entry, hour)
			_fired = true
			if str(_entry["mode"]) == "timeline":
				# 时间轴模式, 取天数列表推进下一项
				var _days: Array = _entry["timeline"]
				_entry["index"] = int(_entry["index"]) + 1
				if int(_entry["index"]) >= _days.size():
					_entry["index"] = 0
					_entry["baseDay"] = int(_days[_days.size() - 1])
				# 时间轴模式算出下一项的到期小时, 循环模式按重复天数顺延
				_entry["nextHour"] = float(int(_entry["baseDay"])
					+ int(_days[int(_entry["index"])])) * 24.0
			else:
				_entry["nextHour"] = float(_entry["nextHour"]) \
					+ float(_entry["repeatDays"]) * 24.0
		if not _fired:
			break


# 在指定格生成一个天气集合里的全部成员
func SpawnSet(entry: Dictionary, hour: float) -> void:
	# 给整个集合挑一个落点格
	var _cell: Vector2i = pickWeather.call(rng)
	if _cell.x < 0:
		return
	# 在同一个落点格生成集合里的所有天气
	for _rawKind in entry["members"]:
		SpawnWeather(str(_rawKind), _cell, int(entry["radius"]),
			float(entry["durationHours"]), hour)


# 推进随机模式的天气间隔排班
func TickWeatherPeriods(hour: float) -> void:
	# 本次 tick 的循环保护计数
	var _guard := 0
	while _guard < 32:
		_guard += 1
		# 这一次是否有天气触发过。
		var _fired := false
		# 遍历所有天气排班项, 到点就生成
		for _raw in weatherPeriods:
			# 当前天气的排班项
			var _entry: Dictionary = _raw
			# 排班列表理论上已经剔过, 这里再挡一次, thunder 永远不落地成天气
			if str(_entry["kind"]) == THUNDER_KIND:
				continue
			if hour < float(_entry["nextHour"]):
				continue
			# 给这次天气挑一个落点格
			var _cell: Vector2i = pickWeather.call(rng)
			if _cell.x >= 0:
				# 这次天气的持续时间
				var _duration := float(_entry["durationHours"])
				# 风是独立通道, 吹的时间最多占间隔的一半, 保证两阵风之间一定有停的时候
				if ConstDefine.WIND_KINDS.has(str(_entry["kind"])):
					_duration = minf(_duration, float(_entry["intervalHours"]) * 0.5)
				SpawnWeather(str(_entry["kind"]), _cell, int(_entry["radius"]),
					_duration, hour)
			_entry["nextHour"] = float(_entry["nextHour"]) + float(_entry["intervalHours"])
			_fired = true
		if not _fired:
			break


# 生成一段天气, 替换同种类的现有天气并广播事件文本
func SpawnWeather(kind: String, cell: Vector2i, radius: int,
		durationHours: float, hour: float) -> void:
	# 最后一道闸, 无论配置从哪条路把 thunder 送进来, 都不让它成为生效天气
	if kind == THUNDER_KIND:
		return
	# 倒序遍历, 先移除同种类的旧天气
	for _i in range(weather.size() - 1, -1, -1):
		if str(weather[_i]["kind"]) == kind:
			weather.remove_at(_i)
	# 雾这一档的持续时间按现实分钟读, 雾的时间不跟昼夜长短挂钩
	# 到期判定走的是游戏钟, 所以这里把现实分钟折成当前时钟下的等效小时数
	# 默认白天 4 分 夜晚 2 分, 1 游戏小时等于 15 现实秒时, 14 现实分钟等于 56 游戏小时
	var _hours := durationHours
	if kind == FOG_KIND:
		# 当前每游戏小时对应的现实秒数
		var _hourSeconds := SecondsPerGameHour()
		if _hourSeconds > 0.0:
			_hours = durationHours * 60.0 / _hourSeconds
	# 组装这段天气的生效数据
	var _patch := {
		"kind": kind, "cell": cell, "radius": radius,
		"until": hour + _hours,
	}
	# 浓度是每片雾自己的一份, 同屏两片雾可以一浓一淡. 摇值用排班这把骰子,
	# 同一个种子重开这张图, 这片雾还是原来那个浓淡
	if kind == FOG_KIND:
		_patch["density"] = RollFogDensity()
	weather.append(_patch)
	WorldEvent.emit("第 %d 天 · %s落在 (%d, %d)" % [
		int(hour / 24.0) + 1, str(KIND_NAMES.get(kind, kind)), cell.x + 1, cell.y + 1])


# 一片雾的浓度, 范围 0 到 1, 在编辑器 fog 段填的最小到最大之间摇一个落点, 摇完不回写面板
func RollFogDensity() -> float:
	# 读取配置里的雾段
	var _section: Dictionary = config.get(ConstDefine.FIELD_FOG, {})
	# 雾浓度下限, 没填时用默认值
	var _lo := float(_section.get(ConstDefine.FIELD_FOG_DENSITY_MIN, FOG_DENSITY_MIN_DEFAULT))
	# 雾浓度上限, 没填时用默认值
	var _hi := float(_section.get(ConstDefine.FIELD_FOG_DENSITY_MAX, FOG_DENSITY_MAX_DEFAULT))
	if _hi < _lo:
		# 上下限写反时交换一次
		var _swap := _lo
		_lo = _hi
		_hi = _swap
	return clampf(rng.randf_range(_lo, _hi), 0.0, 1.0)


# 返回当前生效中的天气列表
func ActiveWeather() -> Array:
	return weather


# 测试面板入口, 把一种天气立刻钉在指定格
func DebugSetWeather(kind: String, cell: Vector2i, radius: int = 60,
		durationHours: float = 6.0) -> void:
	if kind == THUNDER_KIND:
		return
	if not ConstDefine.WIND_KINDS.has(kind):
		weather.clear()
	else:
		# 倒序遍历, 移除旧的同通道天气
		for _i in range(weather.size() - 1, -1, -1):
			if ConstDefine.WIND_KINDS.has(str(weather[_i]["kind"])):
				weather.remove_at(_i)
	SpawnWeather(kind, cell, maxi(radius, 1), maxf(durationHours, 0.5), NowHour)


# 某一档雨在编辑器里的勾选, 包含 lightning 与 thunder 两个布尔项
func RainFlags(kind: String) -> Dictionary:
	# 读取配置里的雨档位段
	var _rain: Dictionary = config.get("rain", {})
	# 取这一档雨的勾选配置
	var _entry: Variant = _rain.get(kind, {})
	if _entry is Dictionary:
		return _entry
	return {}


# 判断这档雨允不允许画闪电
func RainAllowsLightning(kind: String) -> bool:
	return bool(RainFlags(kind).get("lightning", false))


# 判断这档雨允不允许真的劈下去
func RainAllowsThunder(kind: String) -> bool:
	return bool(RainFlags(kind).get("thunder", false))


# 编辑器里的雷击触发几率, 范围 0 到 1, 每起一次闪电摇一次骰, 摇中才真的劈下来
func ThunderChance() -> float:
	# 随机模式的参数段
	var _params: Dictionary = config.get("randomParams", {})
	# 雷击的单独配置
	var _entry: Dictionary = _params.get("thunder", {})
	if not _entry.has("chance"):
		return 0.08
	return clampf(float(_entry.get("chance", 0.08)), 0.0, 1.0)


# 落雷命中后写一条天灾事件文本
func ReportDisaster(kind: String, cell: Vector2i, _radius: int = 0) -> void:
	WorldEvent.emit("第 %d 天 · %s在 (%d, %d) 爆发" % [
		int(NowHour / 24.0) + 1, str(KIND_NAMES.get(kind, kind)),
		cell.x + 1, cell.y + 1])


# 推进世界事件运行时, 对齐排班并更新天气与天灾时间轴
func Tick(hour: float) -> void:
	if not IsActive():
		return
	# 随机或完全随机模式, 第一次 tick 把排班整体挪到当前游戏时间,
	# 事件从进世界之后开始, 而不是把 0 点以来该发生的事件一次补放
	if mode != "fixed" and rebaseHour < 0.0:
		rebaseHour = hour
		# 把天灾排班的首次触发时间整体挪到当前时间之后
		for _raw in periods:
			# 当前天灾排班项
			var _entry: Dictionary = _raw
			_entry["nextHour"] = float(_entry["nextHour"]) + hour
		# 把天气排班的首次触发时间也整体挪到当前时间之后
		for _raw in weatherPeriods:
			# 当前天气排班项
			var _entry: Dictionary = _raw
			_entry["nextHour"] = float(_entry["nextHour"]) + hour
		roundEnd += hour
		# 首场别让玩家干等 5 到 30 分钟, 把最早的一条拉到 2 游戏小时后, 约 30 秒,
		# 其余排班跟着整体前移同样的量, 之后仍按各自间隔走
		var _earliest := INF
		# 找出所有天灾排班里最早的一次触发
		for _raw in periods:
			_earliest = minf(_earliest, float((_raw as Dictionary)["nextHour"]))
		# 再和所有天气排班的最早触发比较
		for _raw in weatherPeriods:
			_earliest = minf(_earliest, float((_raw as Dictionary)["nextHour"]))
		if is_finite(_earliest):
			# 计算需要整体前移的小时数, 不超过零就不动
			var _pull := _earliest - hour - FIRST_EVENT_HOURS
			if _pull > 0.0:
				# 天灾排班整体前移同样的量
				for _raw in periods:
					# 当前天灾排班项
					var _entry: Dictionary = _raw
					_entry["nextHour"] = float(_entry["nextHour"]) - _pull
				# 天气排班整体前移同样的量
				for _raw in weatherPeriods:
					# 当前天气排班项
					var _entry: Dictionary = _raw
					_entry["nextHour"] = float(_entry["nextHour"]) - _pull
				roundEnd -= _pull
	NowHour = hour
	TickWeather(hour)
	if mode == "fixed":
		TickTimeline(hour)
	else:
		TickPeriods(hour)


# 推进固定模式的天灾时间轴
func TickTimeline(hour: float) -> void:
	if timeline.is_empty():
		return
	# 本次 tick 的循环保护计数
	var _guard := 0
	while _guard < 64:
		_guard += 1
		# 取当前时间轴项
		var _entry: Dictionary = timeline[timelineIndex]
		# 这一项的到期游戏小时
		var _due := float(cycleBase + int(_entry["day"])) * 24.0
		if hour < _due:
			return
		FireEntry(_entry)
		timelineIndex += 1
		if timelineIndex >= timeline.size():
			timelineIndex = 0
			cycleBase += int(timeline[timeline.size() - 1]["day"])


# 推进随机模式的天灾间隔排班, 完全随机模式到轮次末尾会重摇
func TickPeriods(hour: float) -> void:
	# 本次 tick 的循环保护计数
	var _guard := 0
	while _guard < 64:
		_guard += 1
		# 这一次是否有天灾触发过。
		var _fired := false
		# 遍历所有天灾排班项, 到点就触发
		for _raw in periods:
			# 当前天灾排班项
			var _entry: Dictionary = _raw
			if hour >= float(_entry["nextHour"]):
				DispatchFire(str(_entry["kind"]), int(_entry["radius"]))
				_entry["nextHour"] = float(_entry["nextHour"]) + float(_entry["intervalHours"])
				_fired = true
		if not _fired:
			break
	if mode == "fullRandom" and hour >= roundEnd:
		RollPeriods(hour)


# 触发时间轴里的一项天灾, 没写种类时从池子里随机挑
func FireEntry(entry: Dictionary) -> void:
	# 取这一项配置的天灾种类列表
	var _kinds: Array = entry.get("kinds", [])
	if _kinds.is_empty():
		# 没写种类时从固定模式的灾害池里随机挑
		var _pool: Array = (config.get("disaster", {}) as Dictionary).get("pool", [])
		if _pool.is_empty():
			return
		_kinds = [_pool[rng.randi_range(0, _pool.size() - 1)]]
	# 逐个触发这一项里的天灾
	for _rawKind in _kinds:
		# 当前天灾种类的内部名
		var _kind := str(_rawKind)
		DispatchFire(_kind, int(DEFAULT_RADIUS.get(_kind, 3)))


# 到点的天灾当场爆发, 原来的分帧预算放在排班外面, 预算只许降载不许改结果
func DispatchFire(kind: String, radius: int) -> void:
	Fire(kind, radius)


# 触发一场天灾, 挑好落点后调用回调并广播事件文本
func Fire(kind: String, radius: int) -> void:
	# 雷击不走天灾排班, 它只由天气层起, 玩家正淋着且该档勾了闪电的雨才闪,
	# 闪的那一刻按编辑器里的触发几率摇一次, 摇中就在玩家这片雨的圈内落一格,
	# 再经 LightningStrikeRequested 上报, 由视图落成灾害. 这条直发路径不许抢在天气链前面排雷
	if kind == THUNDER_KIND:
		return
	if not IsActive():
		return
	# 让落点回调挑一个天灾落点格
	var _cell: Vector2i = pickDisaster.call(rng, kind)
	if _cell.x < 0:
		return
	triggerDisaster.call(StringName(kind), _cell, radius,
		DisasterDuration(kind))
	WorldEvent.emit("第 %d 天 · %s在 (%d, %d) 爆发" % [
		int(NowHour / 24.0) + 1, str(KIND_NAMES.get(kind, kind)), _cell.x + 1, _cell.y + 1])


# 只有台风有持续期, 配置里锁了 durationHours 就用它, 否则用默认值
func DisasterDuration(kind: String) -> float:
	if kind != "typhoon":
		return 0.0
	# 随机模式的参数段
	var _params: Dictionary = config.get("randomParams", {})
	# 天灾的单独配置段
	var _detail: Dictionary = _params.get("disaster", {})
	# 当前天灾的配置, 没有时用空表
	var _entry: Dictionary = _detail.get(kind, {})
	# 配置里锁定的持续小时数
	var _hours := float(_entry.get("durationHours", 0.0))
	return _hours if _hours > 0.0 else TYPHOON_HOURS_DEFAULT


# 排班状态, 由 WorldSim 持有

# 排班状态的只读快照，sim 会把它挂进状态数据，checkpoint 来回用同一结构。
func StateDoc() -> Dictionary:
	return {
		"nowHour": NowHour,
		"timelineIndex": timelineIndex,
		"cycleBase": cycleBase,
		# 排班数组要深拷贝，避免外部改状态数据时改到当前运行时。
		"periods": periods.duplicate(true),
		"weatherPeriods": weatherPeriods.duplicate(true),
		"weatherSets": weatherSets.duplicate(true),
		"weather": weather.duplicate(true),
		"timeline": timeline.duplicate(true),
		"roundEnd": roundEnd,
		"rebaseHour": rebaseHour,
	}


# 恢复排班状态, 旧档缺键时保留当前值
func LoadState(doc: Dictionary) -> void:
	if doc.is_empty():
		return
	if doc.has("nowHour"):
		NowHour = float(doc.get("nowHour", 0.0))
	if doc.has("timelineIndex"):
		timelineIndex = int(doc.get("timelineIndex", 0))
	if doc.has("cycleBase"):
		cycleBase = int(doc.get("cycleBase", 0))
	# 恢复各类排班数组, 用 DocArray 转成副本
	if doc.has("periods"):
		periods = DocArray(doc.get("periods", []))
	if doc.has("weatherPeriods"):
		weatherPeriods = DocArray(doc.get("weatherPeriods", []))
	if doc.has("weatherSets"):
		weatherSets = DocArray(doc.get("weatherSets", []))
	# 恢复生效天气, 时间轴和轮次相关字段
	if doc.has("weather"):
		weather = DocArray(doc.get("weather", []))
	if doc.has("timeline"):
		timeline = DocArray(doc.get("timeline", []))
	if doc.has("roundEnd"):
		roundEnd = float(doc.get("roundEnd", 0.0))
	if doc.has("rebaseHour"):
		rebaseHour = float(doc.get("rebaseHour", -1.0))


# 把配置里的值转成数组副本，不是数组就返回空数组。
func DocArray(value: Variant) -> Array:
	if value is Array:
		return (value as Array).duplicate(true)
	return []
