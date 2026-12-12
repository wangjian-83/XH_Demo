extends RefCounted

# 地图文档,读 current.json 指向的地图存档，归一化后给出生成参数与怪物清单 .
# 常量: constdefine .
const CONST_DEFINE := preload("res://Assets/Scripts/Core/define/ConstDefine.gd")
# 常量: 生成 .
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
@warning_ignore("shadowed_global_identifier")
# 常量: 冒险模型定义 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

# 运行时场景档目录,角色选择页进场只写尺寸，内容字段这一份里没有 .
const SCENE_DIR := "user://scenes/"

# 怪物生成三档,随机 / 部分随机 / 固定 .
const MODE_RANDOM := "random"
# 常量: modepartial .
const MODE_PARTIAL := "partial"
# 常量: 模式固定 .
const MODE_FIXED := "fixed"

# 索引路径 .
var indexPath := CONST_DEFINE.MAP_INDEX_PATH
# 地图路径 .
var mapPath := ""
# 地图 .
var Map: Dictionary = {}
# 内容模式 .
var ContentMode := MODE_RANDOM
# fixedmonsters .
var FixedMonsters: Array = []
# 随机怪密度倍率,1 为原公式，0 只留必刷清单 .
var MonsterDensity := 1.0
# 怪物roster .
var MonsterRoster: Array = []
# 默认刷新频率（天）,怪死之后隔几天补回出生点 .
var MonsterRespawnDays := 0
# 单区公式怪基数（只/区）,每区数量 = 基数 × 区缩放 × 总量倍率 .
var MonsterBase := 2
# 遭遇回合上限,走进怪的攻击范围触发的战斗最多打几回合 .
var MonsterBattleRounds := 0
# 动态等级,怪等级跟着所有上阵角色（主队 + 分离队）的最高等级 ± 浮动值 .
var MonsterDynamicLevel := false
# 动态等级浮动值（默认 2）,基准 ± 该值 .
var MonsterDynamicSpread := 2
# 怪物level最小 .
var MonsterLevelMin := 1
# 怪物等级最大 .
var MonsterLevelMax := 65535
# 地图等级上限,对玩家角色生效，英雄等级封顶,到顶后不再获得经验 .
var MapLevelCap := 65535
# growthenabled .
var GrowthEnabled := true
# 敌人经验开关 .
var EnemyExpEnabled := true
# 矿洞,每区座数（不乘区缩放）与最小间距（格） .
var MinePerZone := GEN.MINE_PER_ZONE_DEFAULT
# 矿间距 .
var MineSpacing := GEN.MINE_SPACING_DEFAULT
# 组 .
var Groups: Array = []
# interactables .
var Interactables: Dictionary = {}
# 挖掘,这张图启用的类型与固定/密度口径 .
var Dig: Dictionary = {}


# 打开索引与它指向的存档 .
func Open(path: String = "") -> bool:
	indexPath = path if not path.is_empty() else CONST_DEFINE.MAP_INDEX_PATH
	Reset()
	if not FileAccess.file_exists(indexPath):
		return false
	var _index: Dictionary = GEN.LoadMap(indexPath)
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


# load场景config .
func LoadSceneConfig(path: String) -> bool:
	var _scene: Dictionary = GEN.LoadMap(path)
	if _scene.is_empty():
		return false
	var _index: Dictionary = GEN.LoadMap(indexPath)
	var _templatePath := str(_index.get("path", ""))
	if _templatePath.is_empty() or not FileAccess.file_exists(_templatePath):
		return ApplyMap(path, _scene)
	var _template: Dictionary = GEN.LoadMap(_templatePath)
	if _template.is_empty():
		return ApplyMap(path, _scene)
	for _key in _scene.keys():
		_template[_key] = _scene[_key]
	return ApplyMap(path, _template)


# 重置 .
func Reset() -> void:
	mapPath = ""
	Map = {}
	ContentMode = MODE_RANDOM
	FixedMonsters = []
	MonsterDensity = 1.0
	MonsterRoster = []
	MonsterRespawnDays = 0
	MonsterBase = 2
	MonsterBattleRounds = 0
	MonsterDynamicLevel = false
	MonsterDynamicSpread = 2
	MonsterLevelMin = 1
	MonsterLevelMax = 65535
	MapLevelCap = 65535
	GrowthEnabled = true
	EnemyExpEnabled = true
	MinePerZone = GEN.MINE_PER_ZONE_DEFAULT
	MineSpacing = GEN.MINE_SPACING_DEFAULT
	Groups = []
	Interactables = {}
	Dig = {}


# 加载地图 .
func LoadMap(path: String) -> bool:
	var _loaded: Dictionary = GEN.LoadMap(path)
	if _loaded.is_empty():
		return false
	return ApplyMap(path, _loaded)


# 应用地图 .
func ApplyMap(path: String, loaded: Dictionary) -> bool:
	mapPath = path
	Map = loaded
	ContentMode = NormalizeMode(str(Map.get("ContentMode", MODE_RANDOM)))
	FixedMonsters = NormalizeFixed(Map.get("FixedMonsters", []))
	MonsterDensity = NormalizeDensity(Map.get("MonsterDensity", 1.0))
	MonsterRoster = NormalizeRoster(Map.get("MonsterRoster", []))
	MonsterRespawnDays = NormalizeRespawnDays(Map.get("MonsterRespawnDays", 0))
	MonsterBase = NormalizeBase(Map.get("MonsterBase", 2))
	MonsterBattleRounds = NormalizeBattleRounds(Map.get("MonsterBattleRounds", 0))
	MonsterDynamicLevel = bool(Map.get("MonsterDynamicLevel", false))
	MonsterDynamicSpread = clampi(int(Map.get("MonsterDynamicSpread", 2)), 0, 20)
	MonsterLevelMin = clampi(int(Map.get("MonsterLevelMin", 1)), 1, 65535)
	MonsterLevelMax = clampi(int(Map.get("MonsterLevelMax", 65535)), MonsterLevelMin, 65535)
	MapLevelCap = clampi(int(Map.get("MapLevelCap", 65535)), 1, 65535)
	GrowthEnabled = bool((Map.get("options", {}) as Dictionary).get("GrowthEnabled", true))
	EnemyExpEnabled = bool(Map.get("EnemyExpEnabled", true))
	MinePerZone = NormalizeMineCount(Map.get("MinePerZone", GEN.MINE_PER_ZONE_DEFAULT))
	MineSpacing = NormalizeMineSpacing(Map.get("MineSpacing", GEN.MINE_SPACING_DEFAULT))
	var _rawGroups: Variant = Map.get("groups", [])
	Groups = _rawGroups if _rawGroups is Array else []
	var _rawInteractables: Variant = Map.get(CONST_DEFINE.FIELD_INTERACTABLES, {})
	if _rawInteractables is Dictionary:
		Interactables = _rawInteractables
	var _rawDig: Variant = Map.get("dig", {})
	if _rawDig is Dictionary:
		Dig = _rawDig
	return true


# 生成参数,默认值与存档值合并 .
func Options() -> Dictionary:
	var _options := {
		"width": 64, "height": 64, "players": 1,
		"water": 0.2, "rock": 0.08, "forest": 0.16, "sea": 0.5,
		"zoneLandCells": GEN.ZONE_LAND_CELLS_DEFAULT,
		"showWeatherDebug": true,
		"GrowthEnabled": GrowthEnabled,
		"EnemyExpEnabled": EnemyExpEnabled,
	}
	if Map.is_empty():
		return _options
	_options["width"] = int(Map.get("width", 64))
	_options["height"] = int(Map.get("height", 64))
	_options["players"] = int(Map.get("players", 1))
	var _saved: Dictionary = Map.get("options", {})
	_options["water"] = float(_saved.get("water", 0.2))
	_options["rock"] = float(_saved.get("rock", 0.08))
	_options["forest"] = float(_saved.get("forest", 0.16))
	_options["sea"] = float(_saved.get("sea", 0.5))
	_options["zoneLandCells"] = int(_saved.get("zoneLandCells", GEN.ZONE_LAND_CELLS_DEFAULT))
	# 左侧天气测试面板开关：老图没有这个键时按显示处理，保持原样。
	_options["showWeatherDebug"] = bool(_saved.get("showWeatherDebug", true))
	# 组随模板走：缺这个键的旧模板视为"没有组"，不再回退全局 groups.json。
	_options["groups"] = Groups
	# 默认刷新频率（天）：旧模板缺键 = 0 = 不补。
	_options["MonsterRespawnDays"] = MonsterRespawnDays
	# 单区基数：旧模板缺键 = 2（公式原口径）。
	_options["MonsterBase"] = MonsterBase
	# 随机怪队伍人数：旧模板缺键 = 2~4。
	# 遭遇回合上限：旧模板缺键 = 0 = 不限。
	_options["MonsterBattleRounds"] = MonsterBattleRounds
	_options["MonsterDynamicLevel"] = MonsterDynamicLevel
	_options["MonsterDynamicSpread"] = MonsterDynamicSpread
	_options["MonsterLevelMin"] = MonsterLevelMin
	_options["MonsterLevelMax"] = MonsterLevelMax
	_options["MapLevelCap"] = MapLevelCap
	# 矿洞：旧模板缺键 = 按常量默认（每区 1 × 区缩放、间距 4）。
	_options["MinePerZone"] = MinePerZone
	_options["MineSpacing"] = MineSpacing
	# 挖掘：整段传给生成器；空字典 = 不出挖掘点。
	_options["dig"] = Dig
	return _options


# 时钟 .
func Clock() -> Dictionary:
	return Map.get("clock", {})


# world事件 .
func WorldEvents() -> Dictionary:
	var _raw: Variant = Map.get(CONST_DEFINE.FIELD_WORLD_EVENTS, {})
	return _raw if _raw is Dictionary else {}


# 调参 .
func Tuning() -> Dictionary:
	return Map.get(CONST_DEFINE.FIELD_TUNING, {})


# musicregions .
func MusicRegions() -> Array:
	var _raw: Variant = Map.get(CONST_DEFINE.FIELD_MUSIC_REGIONS, [])
	return _raw if _raw is Array else []


# 鸟 .
func Bird() -> Dictionary:
	var _worldEvents: Variant = Map.get(CONST_DEFINE.FIELD_WORLD_EVENTS, {})
	if _worldEvents is Dictionary:
		return (_worldEvents as Dictionary).get(CONST_DEFINE.FIELD_BIRD, {})
	return {}


# normalizemode .
static func NormalizeMode(raw: String) -> String:
	match raw:
		MODE_PARTIAL, MODE_FIXED, MODE_RANDOM:
			return raw
		_:
			return MODE_RANDOM


# 必刷怪清单,只留合法项 .
static func NormalizeFixed(raw: Variant) -> Array:
	var _result: Array = []
	if not (raw is Array):
		return _result
	for _entry in raw:
		if not (_entry is Dictionary):
			continue
		var _row: Dictionary = _entry
		var _enemyId := str(_row.get("enemyId", "")).strip_edges()
		if _enemyId.is_empty():
			continue
		var _levelMin := maxi(1, int(_row.get("levelMin", _row.get("level", 1))))
		var _levelMax := maxi(_levelMin, int(_row.get("levelMax", _row.get("level", _levelMin))))
		var _countMin := maxi(1, int(_row.get("countMin", _row.get("count", 1))))
		var _countMax := maxi(_countMin, int(_row.get("countMax", _row.get("count", _countMin))))
		var _normalized := {
			"enemyId": _enemyId,
			"levelMin": _levelMin,
			"levelMax": _levelMax,
			"countMin": _countMin,
			"countMax": _countMax,
			# 行级刷新频率覆盖：0/缺省 = 跟随模板默认。
			"respawnDays": NormalizeRespawnDays(_row.get("respawnDays", 0)),
		}
		ADVENTURE_MODEL_DEFINE.CopyMonsterMeta(_normalized, _row)
		_result.append(_normalized)
	return _result


# 密度倍率,0 表示不出随机怪，上限 4 防手滑写大数 .
static func NormalizeDensity(raw: Variant) -> float:
	if typeof(raw) != TYPE_FLOAT and typeof(raw) != TYPE_INT:
		return 1.0
	return clampf(float(raw), 0.0, 4.0)


# 默认刷新频率（天）,非法/负数一律按 0 = 不补 .
static func NormalizeRespawnDays(raw: Variant) -> int:
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return 0
	return maxi(0, int(raw))


# 单区公式怪基数（只/区）,非法按默认 2 .
static func NormalizeBase(raw: Variant) -> int:
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return 2
	return maxi(0, int(raw))


# 遭遇回合上限,非法/负数一律 0 = 不限 .
static func NormalizeBattleRounds(raw: Variant) -> int:
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return 0
	return maxi(0, int(raw))


# 每区矿洞座数,非法按默认常量 .
static func NormalizeMineCount(raw: Variant) -> int:
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return GEN.MINE_PER_ZONE_DEFAULT
	return maxi(0, int(raw))


# 矿洞最小间距（格）,非法按默认常量 .
static func NormalizeMineSpacing(raw: Variant) -> int:
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return GEN.MINE_SPACING_DEFAULT
	return maxi(0, int(raw))


# 允许怪清单,等级和数量同样是区间 .
static func NormalizeRoster(raw: Variant) -> Array:
	var _result: Array = []
	if not (raw is Array):
		return _result
	var _seen: Dictionary = {}
	for _entry in raw:
		if not (_entry is Dictionary):
			continue
		var _row: Dictionary = _entry
		var _enemyId := str(_row.get("enemyId", "")).strip_edges()
		if _enemyId.is_empty():
			continue
		# 去重键带上 team_id：同一种怪可以出现在不同队伍里；没有 team_id 时与旧行为一致。
		var _teamKey := str(_row.get("teamId", "")).strip_edges()
		var _seenKey := _enemyId + "|" + _teamKey
		if _seen.has(_seenKey):
			continue
		_seen[_seenKey] = true
		var _levelMin := maxi(1, int(_row.get("levelMin", _row.get("level", 1))))
		var _levelMax := maxi(_levelMin, int(_row.get("levelMax", _row.get("level", _levelMin))))
		var _countMin := maxi(1, int(_row.get("countMin", _row.get("count", 1))))
		var _countMax := maxi(_countMin, int(_row.get("countMax", _row.get("count", _countMin))))
		var _normalized := {
			"enemyId": _enemyId,
			"levelMin": _levelMin,
			"levelMax": _levelMax,
			"countMin": _countMin,
			"countMax": _countMax,
			# 行级刷新频率覆盖：0/缺省 = 跟随模板默认。
			"respawnDays": NormalizeRespawnDays(_row.get("respawnDays", 0)),
		}
		ADVENTURE_MODEL_DEFINE.CopyMonsterMeta(_normalized, _row)
		_result.append(_normalized)
	return _result