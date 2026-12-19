extends RefCounted

# 地图存档文件读写。读 current.json 指向的地图存档，整理后给出生成参数和怪物清单。
# 全局常量脚本,提供地图索引路径与字段名 .
const CONST_DEFINE := preload("res://Assets/Scripts/Core/define/ConstDefine.gd")
# 地图生成器脚本,负责读取地图文件 .
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
@warning_ignore("shadowed_global_identifier")
# 冒险地图模型定义脚本,提供怪物扩展字段复制工具 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

# 运行时场景档目录,角色选择页进场只写尺寸,内容字段这一份里没有 .
const SCENE_DIR := "user://scenes/"

# 怪物生成三档,随机 / 部分随机 / 固定 .
const MODE_RANDOM := "random"
# 部分随机生成模式 .
const MODE_PARTIAL := "partial"
# 固定生成模式 .
const MODE_FIXED := "fixed"

# 地图索引文件路径,默认用全局常量里的路径 .
var indexPath := CONST_DEFINE.MAP_INDEX_PATH
# 当前地图存档路径 .
var mapPath := ""
# 当前地图的完整数据字典 .
var Map: Dictionary = {}
# 怪物生成模式,默认随机 .
var ContentMode := MODE_RANDOM
# 固定必刷怪清单,每项含怪物 id/等级区间/数量区间 .
var FixedMonsters: Array = []
# 随机怪密度倍率,1 为原公式,0 只留必刷清单 .
var MonsterDensity := 1.0
# 允许出现的怪物清单,等级和数量按区间配置 .
var MonsterRoster: Array = []
# 默认刷新频率(天),怪死之后隔几天补回出生点 .
var MonsterRespawnDays := 0
# 单区公式怪基数(只/区),每区数量按 基数 * 区缩放 * 总量倍率 计算 .
var MonsterBase := 2
# 遭遇回合上限,走进怪的攻击范围触发的战斗最多打几回合 .
var MonsterBattleRounds := 0
# 动态等级,怪等级跟着所有上阵角色(主队和分离队)的最高等级上下浮动 .
var MonsterDynamicLevel := false
# 动态等级浮动值(默认 2),以基准为中心上下浮动该值 .
var MonsterDynamicSpread := 2
# 刷出的怪物最低等级 .
var MonsterLevelMin := 1
# 刷出的怪物最高等级 .
var MonsterLevelMax := 65535
# 地图等级上限,对玩家角色生效,英雄等级封顶,到顶后不再获得经验 .
var MapLevelCap := 65535
# 是否启用角色成长,默认开启 .
var GrowthEnabled := true
# 敌人经验开关 .
var EnemyExpEnabled := true
# 矿洞,每区座数(不乘区缩放)与最小间距(格) .
var MinePerZone := GEN.MINE_PER_ZONE_DEFAULT
# 矿洞之间的最小间距,单位格 .
var MineSpacing := GEN.MINE_SPACING_DEFAULT
# 地图分组列表,原样保留存档里的结构 .
var Groups: Array = []
# 洞（副本FB）列表,原样保留存档里的结构 .
var Caves: Array = []
# 可交互物件表,按存档里的交互字段读取 .
var Interactables: Dictionary = {}
# 挖掘,这张图启用的类型以及固定数量和密度设置 .
var Dig: Dictionary = {}


# 打开索引与它指向的存档 .
func Open(path: String = "") -> bool:
	indexPath = path if not path.is_empty() else CONST_DEFINE.MAP_INDEX_PATH
	Reset()
	if not FileAccess.file_exists(indexPath):
		return false
	# 读取索引文件,从中取出它指向的地图路径 .
	var _index: Dictionary = GEN.LoadMap(indexPath)
	# 索引里记录的地图存档路径 .
	var _indexed := str(_index.get("path", ""))
	if not _indexed.begins_with("res://") or not FileAccess.file_exists(_indexed):
		return false
	return LoadMap(_indexed)


# 打开地图 .
func OpenMap(path: String) -> bool:
	Reset()
	if not (path.begins_with("res://") or path.begins_with("user://")) or not FileAccess.file_exists(path):
		return false
	if path.begins_with(SCENE_DIR):
		return LoadSceneConfig(path)
	return LoadMap(path)


# 加载运行时场景档,缺字段时用索引指向的模板地图补齐 .
func LoadSceneConfig(path: String) -> bool:
	# 读取场景档自身内容 .
	var _scene: Dictionary = GEN.LoadMap(path)
	if _scene.is_empty():
		return false
	# 读取地图索引,准备找模板地图 .
	var _index: Dictionary = GEN.LoadMap(indexPath)
	# 索引指向的模板地图路径 .
	var _templatePath := str(_index.get("path", ""))
	if _templatePath.is_empty() or not FileAccess.file_exists(_templatePath):
		return ApplyMap(path, _scene)
	# 读取模板地图内容,失败时只用场景档 .
	var _template: Dictionary = GEN.LoadMap(_templatePath)
	if _template.is_empty():
		return ApplyMap(path, _scene)
	# 用场景档里的字段覆盖模板里的同名字段 .
	for _key in _scene.keys():
		_template[_key] = _scene[_key]
	return ApplyMap(path, _template)


# 把所有字段恢复成默认值 .
func Reset() -> void:
	mapPath = ""
	Map = {}
	ContentMode = MODE_RANDOM
	FixedMonsters = []
	MonsterDensity = 1.0
	# 重置怪物清单和刷新相关参数 .
	MonsterRoster = []
	MonsterRespawnDays = 0
	MonsterBase = 2
	MonsterBattleRounds = 0
	MonsterDynamicLevel = false
	MonsterDynamicSpread = 2
	MonsterLevelMin = 1
	MonsterLevelMax = 65535
	MapLevelCap = 65535
	# 重置成长/经验/矿洞/分组/交互/挖掘等字段 .
	GrowthEnabled = true
	EnemyExpEnabled = true
	MinePerZone = GEN.MINE_PER_ZONE_DEFAULT
	MineSpacing = GEN.MINE_SPACING_DEFAULT
	Groups = []
	Caves = []
	Interactables = {}
	Dig = {}


# 读取地图文件并应用,读不到返回 false .
func LoadMap(path: String) -> bool:
	# 从磁盘读取地图文件 .
	var _loaded: Dictionary = GEN.LoadMap(path)
	if _loaded.is_empty():
		return false
	return ApplyMap(path, _loaded)


# 把已读出的地图数据整理后写入各字段,成功返回 true .
func ApplyMap(path: String, loaded: Dictionary) -> bool:
	mapPath = path
	Map = loaded
	ContentMode = NormalizeMode(str(Map.get("contentMode", MODE_RANDOM)))
	# 整理必刷怪/密度/清单/刷新/基数等怪物相关参数 .
	FixedMonsters = NormalizeFixed(Map.get("fixedMonsters", []))
	MonsterDensity = NormalizeDensity(Map.get("monsterDensity", 1.0))
	MonsterRoster = NormalizeRoster(Map.get("monsterRoster", []))
	MonsterRespawnDays = NormalizeRespawnDays(Map.get("monsterRespawnDays", 0))
	MonsterBase = NormalizeBase(Map.get("monsterBase", 2))
	MonsterBattleRounds = NormalizeBattleRounds(Map.get("monsterBattleRounds", 0))
	# 整理动态等级/等级区间/地图等级上限/成长与矿洞参数 .
	MonsterDynamicLevel = bool(Map.get("monsterDynamicLevel", false))
	MonsterDynamicSpread = clampi(int(Map.get("monsterDynamicSpread", 2)), 0, 20)
	MonsterLevelMin = clampi(int(Map.get("monsterLevelMin", 1)), 1, 65535)
	MonsterLevelMax = clampi(int(Map.get("monsterLevelMax", 65535)), MonsterLevelMin, 65535)
	MapLevelCap = clampi(int(Map.get("mapLevelCap", 65535)), 1, 65535)
	GrowthEnabled = bool((Map.get("options", {}) as Dictionary).get("growthEnabled", true))
	EnemyExpEnabled = bool(Map.get("enemyExpEnabled", true))
	MinePerZone = NormalizeMineCount(Map.get("minePerZone", GEN.MINE_PER_ZONE_DEFAULT))
	# 整理矿洞最小间距 .
	MineSpacing = NormalizeMineSpacing(Map.get("mineSpacing", GEN.MINE_SPACING_DEFAULT))
	# 存档里的分组列表,类型不对时当空数组 .
	var _rawGroups: Variant = Map.get("groups", [])
	Groups = _rawGroups if _rawGroups is Array else []
	# 存档里的洞列表,类型不对时当空数组 .
	var _rawCaves: Variant = Map.get("caves", [])
	Caves = _rawCaves if _rawCaves is Array else []
	# 存档里的可交互物件表,只接受字典类型 .
	var _rawInteractables: Variant = Map.get(CONST_DEFINE.FIELD_INTERACTABLES, {})
	if _rawInteractables is Dictionary:
		Interactables = _rawInteractables
	# 存档里的挖掘配置,只接受字典类型 .
	var _rawDig: Variant = Map.get("dig", {})
	if _rawDig is Dictionary:
		Dig = _rawDig
	return true


# 生成参数,默认值与存档值合并 .
func Options() -> Dictionary:
	# 先生成一份默认参数,缺存档或字段时直接使用 .
	var _options := {
		"width": 64, "height": 64, "players": 1,
		"water": 0.2, "rock": 0.08, "forest": 0.16, "sea": 0.5,
		"zoneLandCells": GEN.ZONE_LAND_CELLS_DEFAULT,
		"showWeatherDebug": true,
		"growthEnabled": GrowthEnabled,
		"enemyExpEnabled": EnemyExpEnabled,
	}
	# 地图为空时直接返回默认参数 .
	if Map.is_empty():
		return _options
	_options["width"] = int(Map.get("width", 64))
	_options["height"] = int(Map.get("height", 64))
	_options["players"] = int(Map.get("players", 1))
	# 存档里保存的生成参数 .
	var _saved: Dictionary = Map.get("options", {})
	_options["water"] = float(_saved.get("water", 0.2))
	_options["rock"] = float(_saved.get("rock", 0.08))
	_options["forest"] = float(_saved.get("forest", 0.16))
	_options["sea"] = float(_saved.get("sea", 0.5))
	_options["zoneLandCells"] = int(_saved.get("zoneLandCells", GEN.ZONE_LAND_CELLS_DEFAULT))
	# 山脉缝合间距, 旧模板缺这个键时按常量默认.
	_options["ridgeMergeGap"] = int(_saved.get("ridgeMergeGap", GEN.RIDGE_MERGE_GAP_DEFAULT))
	# 左侧天气测试面板开关,老图没有这个键时按显示处理,保持原样 .
	_options["showWeatherDebug"] = bool(_saved.get("showWeatherDebug", true))
	# 组随模板走,缺这个键的旧模板视为没有组,不再回退全局 groups.json .
	_options["groups"] = Groups
	# 洞（副本FB）随模板走,缺这个键的旧模板视为没有洞 .
	_options["caves"] = Caves
	# 默认刷新频率(天),旧模板缺键时取 0 表示不补 .
	_options["monsterRespawnDays"] = MonsterRespawnDays
	# 单区基数,旧模板缺键时取 2,与原公式一致 .
	_options["monsterBase"] = MonsterBase
	# 随机怪队伍人数,旧模板缺键时取 2 到 4 .
	# 遭遇回合上限,旧模板缺键时取 0 表示不限 .
	_options["monsterBattleRounds"] = MonsterBattleRounds
	_options["monsterDynamicLevel"] = MonsterDynamicLevel
	_options["monsterDynamicSpread"] = MonsterDynamicSpread
	_options["monsterLevelMin"] = MonsterLevelMin
	_options["monsterLevelMax"] = MonsterLevelMax
	_options["mapLevelCap"] = MapLevelCap
	# 矿洞,旧模板缺键时按常量默认,每区 1 座并按区缩放,间距 4 .
	_options["minePerZone"] = MinePerZone
	_options["mineSpacing"] = MineSpacing
	# 挖掘,整段传给生成器,空字典表示不出挖掘点 .
	_options["dig"] = Dig
	return _options


# 地图时钟数据 .
func Clock() -> Dictionary:
	return Map.get("clock", {})


# 世界事件表,没有或类型不对时返回空字典 .
func WorldEvents() -> Dictionary:
	# 读取世界事件字段并确认是字典 .
	var _raw: Variant = Map.get(CONST_DEFINE.FIELD_WORLD_EVENTS, {})
	return _raw if _raw is Dictionary else {}


# 数值调参表 .
func Tuning() -> Dictionary:
	return Map.get(CONST_DEFINE.FIELD_TUNING, {})


# 背景音乐分区列表,没有或类型不对时返回空数组 .
func MusicRegions() -> Array:
	# 读取音乐分区字段并确认是数组 .
	var _raw: Variant = Map.get(CONST_DEFINE.FIELD_MUSIC_REGIONS, [])
	return _raw if _raw is Array else []


# 鸟类巡游配置,从世界事件里取出 .
func Bird() -> Dictionary:
	# 先取出世界事件容器 .
	var _worldEvents: Variant = Map.get(CONST_DEFINE.FIELD_WORLD_EVENTS, {})
	if _worldEvents is Dictionary:
		return (_worldEvents as Dictionary).get(CONST_DEFINE.FIELD_BIRD, {})
	return {}


# 整理怪物生成模式,不认识的取值回退到随机模式 .
static func NormalizeMode(raw: String) -> String:
	match raw:
		MODE_PARTIAL, MODE_FIXED, MODE_RANDOM:
			return raw
		_:
			return MODE_RANDOM


# 必刷怪清单,只留合法项 .
static func NormalizeFixed(raw: Variant) -> Array:
	# 整理后的必刷怪清单 .
	var _result: Array = []
	if not (raw is Array):
		return _result
	# 逐条检查原始记录,只处理字典 .
	for _entry in raw:
		if not (_entry is Dictionary):
			continue
		# 当前记录转成字典 .
		var _row: Dictionary = _entry
		# 怪物 id,去掉首尾空白后不能为空 .
		var _enemyId := str(_row.get("enemyId", "")).strip_edges()
		if _enemyId.is_empty():
			continue
		# 最低等级,缺省时兼容旧字段 level .
		var _levelMin := maxi(1, int(_row.get("levelMin", _row.get("level", 1))))
		# 最高等级,不能低于最低等级 .
		var _levelMax := maxi(_levelMin, int(_row.get("levelMax", _row.get("level", _levelMin))))
		# 最少数量,缺省时兼容旧字段 count .
		var _countMin := maxi(1, int(_row.get("countMin", _row.get("count", 1))))
		# 最多数量,不能低于最少数量 .
		var _countMax := maxi(_countMin, int(_row.get("countMax", _row.get("count", _countMin))))
		# 整理后的单条记录 .
		var _normalized := {
			"enemyId": _enemyId,
			"levelMin": _levelMin,
			"levelMax": _levelMax,
			"countMin": _countMin,
			"countMax": _countMax,
			# 行级刷新频率覆盖,0 或缺省表示跟随模板默认 .
			"respawnDays": NormalizeRespawnDays(_row.get("respawnDays", 0)),
		}
		ADVENTURE_MODEL_DEFINE.CopyMonsterMeta(_normalized, _row)
		_result.append(_normalized)
	return _result


# 密度倍率,0 表示不出随机怪,上限 4 防手滑写大数 .
static func NormalizeDensity(raw: Variant) -> float:
	if typeof(raw) != TYPE_FLOAT and typeof(raw) != TYPE_INT:
		return 1.0
	return clampf(float(raw), 0.0, 4.0)


# 默认刷新频率(天),非法值或负数一律按 0 处理,表示不补 .
static func NormalizeRespawnDays(raw: Variant) -> int:
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return 0
	return maxi(0, int(raw))


# 单区公式怪基数(只/区),非法按默认 2 .
static func NormalizeBase(raw: Variant) -> int:
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return 2
	return maxi(0, int(raw))


# 遭遇回合上限,非法值或负数一律按 0 处理,表示不限 .
static func NormalizeBattleRounds(raw: Variant) -> int:
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return 0
	return maxi(0, int(raw))


# 每区矿洞座数,非法按默认常量 .
static func NormalizeMineCount(raw: Variant) -> int:
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return GEN.MINE_PER_ZONE_DEFAULT
	return maxi(0, int(raw))


# 矿洞最小间距(格),非法按默认常量 .
static func NormalizeMineSpacing(raw: Variant) -> int:
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return GEN.MINE_SPACING_DEFAULT
	return maxi(0, int(raw))


# 允许怪清单,等级和数量同样是区间 .
static func NormalizeRoster(raw: Variant) -> Array:
	# 整理后的允许怪清单 .
	var _result: Array = []
	if not (raw is Array):
		return _result
	# 已出现过的去重键集合 .
	var _seen: Dictionary = {}
	# 逐条检查原始记录,只处理字典 .
	for _entry in raw:
		if not (_entry is Dictionary):
			continue
		# 当前记录转成字典 .
		var _row: Dictionary = _entry
		# 怪物 id,去掉首尾空白后不能为空 .
		var _enemyId := str(_row.get("enemyId", "")).strip_edges()
		if _enemyId.is_empty():
			continue
		# 去重键带上 teamId,同一种怪可以出现在不同队伍里,没有 teamId 时与旧行为一致 .
		var _teamKey := str(_row.get("teamId", "")).strip_edges()
		# 用怪物 id 和队伍 id 拼去重键 .
		var _seenKey := _enemyId + "|" + _teamKey
		if _seen.has(_seenKey):
			continue
		_seen[_seenKey] = true
		# 最低等级,缺省时兼容旧字段 level .
		var _levelMin := maxi(1, int(_row.get("levelMin", _row.get("level", 1))))
		# 最高等级,不能低于最低等级 .
		var _levelMax := maxi(_levelMin, int(_row.get("levelMax", _row.get("level", _levelMin))))
		# 最少数量,缺省时兼容旧字段 count .
		var _countMin := maxi(1, int(_row.get("countMin", _row.get("count", 1))))
		# 最多数量,不能低于最少数量 .
		var _countMax := maxi(_countMin, int(_row.get("countMax", _row.get("count", _countMin))))
		# 整理后的单条记录 .
		var _normalized := {
			"enemyId": _enemyId,
			"levelMin": _levelMin,
			"levelMax": _levelMax,
			"countMin": _countMin,
			"countMax": _countMax,
			# 行级刷新频率覆盖,0 或缺省表示跟随模板默认 .
			"respawnDays": NormalizeRespawnDays(_row.get("respawnDays", 0)),
		}
		ADVENTURE_MODEL_DEFINE.CopyMonsterMeta(_normalized, _row)
		_result.append(_normalized)
	return _result