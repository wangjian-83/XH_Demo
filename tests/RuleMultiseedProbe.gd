extends Node

## 多 seed 地图生成规则探针（只读产品代码；只查规则，不写修复、不存盘、不跑世界视图）。
##
## 目的：用户 11-02 强调“地图是随机生成的”，矿洞/山体修复必须落在生成规则上，
## 不能只对 seed 614417 或某一张图调参。本探针只走公开入口
## AdventureMapGenerator.Generate(options)，在同一进程里重生成多 seed × 多尺寸，
## 逐张图全量扫 mine / mountain / rock。
##
## 运行（headless；主代理统一跑，默认 12 张图约 50~90 秒）：
##   "$GODOT" --headless --path <项目> res://tests/RuleMultiseedProbe.tscn
##   可选参数（-- 之后）：--seeds=614417,11,22 --sizes=256x512,512x512
##   每张图打印 PASS/FAIL 与第一个失败项；最后 "RESULT: n passed, m failed"；
##   任一失败退出码 1，全过 0。
##
## 生成参数：一律取模板 Assets/Resources/MapData/world.json 的 options（players 取模板根），
## 只覆盖 width/height/seed。模板缺失直接退出——避免探针悄悄换一套参数“验过”。
## 默认矩阵：6 个 seed（614417/11/22/33/44/55）× {256×512（游戏实际）, 512×512}。
##
## —— 能机械证明的规则级断言（FAIL 判据，逐 mine 全量扫）——
##   a) mine 对象所在格在 tiles 里必须是 ROCK；按对象列表该格只能有一个 mine。
##   b) 矿洞“正前方两排”偏移 [(1,0),(0,1),(2,0),(0,2),(1,1)] 内：
##      · 不得有 mountain / rock 对象；
##      · 不得有裸 ROCK 地形（无立绘也会被寻路/红格当障碍）。
##   c) 每个矿洞至少有一个紧邻（8 邻）的非水非岩格，且该格没有阻挡对象（粗判“门口有路”）。
##      阻挡口径同 WorldView.BuildGridStaged：prop 且 block=true（牌坊除外）/ mountain /
##      rock / town / mine；monster / resource / chest 不算阻挡。
##   另加两条防“空集通过”的硬判据：generate 必须返回非空且尺寸正确的 map；每张图 mine 数 > 0。
##
## —— 只能靠运行时世界视图补测、本探针刻意不做的项 ——
##   · 立绘 alpha 覆盖出来的红格：_mass_footprint / _mine_footprint 要采样纹理（object_stream_layer），
##     所以“矿洞山体画面是否封路”“别家山体立绘是否压住矿洞门口”必须由世界视图探针另验；
##     本探针只证明数据层的锚点/前排规则。
##   · 浅水（≤4 格连通水洼）运行时算可走，本探针把任何 WATER 都当不可走——口径偏保守；
##     若这里报“门口无路”而实机能走，先按世界视图复核再改规则。
##   · 英雄能否真的从门口绕到山体另一侧（A* 全局连通）、红/绿格观感、立绘遮挡与 z 序、迷雾/小地图。
##   · 山体 3×3 有水、山/石对象格不是 ROCK、同格叠两件山石等只打印 WARN（不计 PASS/FAIL）；
##     其中按 11-01 规则“山体 3×3 无水”应恒为 0，出现就按规则回归处理。
##
## 本探针不引用 map_gen_job / map_generator 的私有辅助（对方代理可能正在改），
## 只用 generate() 与 AdventureModelDefine 的公开常量。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
@warning_ignore("shadowed_global_identifier")
const MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

const TEMPLATE_MAP := "res://Assets/Resources/MapData/world.json"
const DEFAULT_SEEDS := [614417, 11, 22, 33, 44, 55]
const DEFAULT_SIZES := "256x512,512x512"
## 生成规则里“矿洞正前方两排”的五个偏移（与 _collect_ridge_mine_spots 同款）。
const FRONT_OFFSETS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(2, 0), Vector2i(0, 2), Vector2i(1, 1)]
const NEIGHBOR_OFFSETS := [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
	Vector2i(-1, 0), Vector2i(1, 0),
	Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
]
## 日志里不用中文地形名：Windows 控制台/采集端可能按 GBK 显示成乱码。
const TERRAIN_TAGS := [
	"grass", "dirt", "forest", "water", "rock", "road",
	"CITYROAD", "stairs", "plaza", "bridge", "ruin", "lava",
]
const MAX_PRINT_ISSUES := 5
const MAX_PRINT_SUSPECTS := 6
const WATCHDOG_SEC := 1500.0

var args := {}
var passCount := 0
var fail := 0
var totalMines := 0
var totalFrontBare := 0
var totalSuspects := 0


func _ready() -> void:
	ParseArgs()
	Run.call_deferred()


func Run() -> void:
	get_tree().create_timer(WATCHDOG_SEC).timeout.connect(OnWatchdog)
	var _base := LoadTemplateOptions()
	if _base.is_empty():
		print("PROBE ERROR template options missing: %s" % TEMPLATE_MAP)
		fail = 1
		print("RESULT: %d passed, %d failed" % [passCount, fail])
		get_tree().quit(1)
		return
	print("PROBE rule_multiseed start template=%s players=%d water=%s rock=%s forest=%s sea=%s zone_land_cells=%s" % [
		TEMPLATE_MAP, int(_base.get("players", 2)),
		str(_base.get("water", "")), str(_base.get("rock", "")), str(_base.get("forest", "")),
		str(_base.get("sea", "")), str(_base.get("zoneLandCells", ""))])
	var _cases := BuildCases()
	print("PROBE cases=%d" % _cases.size())
	var _currentSeed := -1
	var _seedPass := 0
	var _seedFail := 0
	for _item in _cases:
		var _genSeed := int(_item["seed"])
		if _genSeed != _currentSeed:
			if _currentSeed >= 0:
				PrintSeedSummary(_currentSeed, _seedPass, _seedFail)
			_currentSeed = _genSeed
			_seedPass = 0
			_seedFail = 0
		var _failBefore := fail
		RunCase(int(_item["w"]), int(_item["h"]), _genSeed, _base)
		if fail > _failBefore:
			_seedFail += 1
		else:
			_seedPass += 1
		await get_tree().process_frame
	if _currentSeed >= 0:
		PrintSeedSummary(_currentSeed, _seedPass, _seedFail)
	print("")
	print("TOTALS mines_checked=%d front_bare_rock_cells=%d mountain_rock_suspects=%d" % [
		totalMines, totalFrontBare, totalSuspects])
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


func OnWatchdog() -> void:
	print("PROBE TIMEOUT after %.0fs" % WATCHDOG_SEC)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(1)


func PrintSeedSummary(genSeed: int, passCount: int, failCount: int) -> void:
	var _verdict: String = "PASS" if failCount == 0 else "FAIL"
	print("SEED %d: %s (pass=%d fail=%d)" % [genSeed, _verdict, passCount, failCount])


# ------------------------------------------------------------------ 参数与模板

func ParseArgs() -> void:
	for _raw in OS.get_cmdline_user_args():
		var _arg := str(_raw)
		if not _arg.begins_with("--"):
			continue
		var _body := _arg.substr(2)
		var _eq := _body.find("=")
		if _eq >= 0:
			args[_body.substr(0, _eq)] = _body.substr(_eq + 1)
		else:
			args[_body] = true


## 模板 options 原样取用（模板是生成器的最终产物，参数口径就是游戏实际口径）。
func LoadTemplateOptions() -> Dictionary:
	if not FileAccess.file_exists(TEMPLATE_MAP):
		return {}
	var _text := FileAccess.get_file_as_string(TEMPLATE_MAP)
	if _text.is_empty():
		return {}
	var _data: Variant = JSON.parse_string(_text)
	if not (_data is Dictionary):
		return {}
	var _root: Dictionary = _data
	var _options: Variant = _root.get("options", {})
	if not (_options is Dictionary) or (_options as Dictionary).is_empty():
		return {}
	var _out: Dictionary = (_options as Dictionary).duplicate()
	_out["players"] = int(_root.get("players", _out.get("players", 2)))
	return _out


## 默认矩阵：6 个 seed × 2 个尺寸 = 12 张图（seed 在前，同一个 seed 的两种尺寸连跑，便于按 seed 判读）。
func BuildCases() -> Array:
	var _seeds: Array = []
	for _rawSeed in str(args.get("seeds", "")).split(",", false):
		_seeds.append(int(_rawSeed))
	if _seeds.is_empty():
		_seeds = DEFAULT_SEEDS.duplicate()
	var _sizes: Array = []
	for _rawSize in str(args.get("sizes", DEFAULT_SIZES)).split(",", false):
		var _parts := str(_rawSize).split("x", false)
		if _parts.size() != 2:
			continue
		_sizes.append({"w": int(_parts[0]), "h": int(_parts[1])})
	var _cases: Array = []
	for _rawSeed in _seeds:
		for _size in _sizes:
			_cases.append({"w": int(_size["w"]), "h": int(_size["h"]), "seed": int(_rawSeed)})
	return _cases


# ------------------------------------------------------------------ 单张图

func RunCase(w: int, h: int, genSeed: int, base: Dictionary) -> void:
	var _label := "%dx%d seed=%d" % [w, h, genSeed]
	print("CASE %s ..." % _label)
	var _options: Dictionary = base.duplicate()
	_options["width"] = w
	_options["height"] = h
	_options["seed"] = genSeed
	var _t0 := Time.get_ticks_usec()
	var _map: Dictionary = GEN.Generate(_options)
	var _wallMs := float(Time.get_ticks_usec() - _t0) / 1000.0
	var _issues: Array = []
	var _suspects: Array = []
	var _stats := Inspect(_map, w, h, _issues, _suspects)
	totalMines += int(_stats["mines"])
	totalFrontBare += int(_stats["frontBare"])
	totalSuspects += _suspects.size()
	if _issues.is_empty():
		passCount += 1
		print("  PASS %s wall=%.0fms objects=%d mines=%d mountains=%d rocks=%d front_bare=0" % [
			_label, _wallMs, int(_stats["objects"]), int(_stats["mines"]),
			int(_stats["mountains"]), int(_stats["rocks"])])
	else:
		fail += 1
		print("  FAIL %s wall=%.0fms objects=%d mines=%d mountains=%d rocks=%d front_bare=%d issues=%d" % [
			_label, _wallMs, int(_stats["objects"]), int(_stats["mines"]),
			int(_stats["mountains"]), int(_stats["rocks"]), int(_stats["frontBare"]), _issues.size()])
		print("  FAIL first: %s" % str(_issues[0]))
		for _i in range(1, mini(_issues.size(), MAX_PRINT_ISSUES)):
			print("  FAIL more: %s" % str(_issues[_i]))
		if _issues.size() > MAX_PRINT_ISSUES:
			print("  FAIL suppressed=%d" % (_issues.size() - MAX_PRINT_ISSUES))
	if not _suspects.is_empty():
		print("  WARN suspects=%d (warn-only, not a PASS/FAIL criterion; see header)" % _suspects.size())
		for _i in range(mini(_suspects.size(), MAX_PRINT_SUSPECTS)):
			print("  WARN %s" % str(_suspects[_i]))
		if _suspects.size() > MAX_PRINT_SUSPECTS:
			print("  WARN suppressed=%d" % (_suspects.size() - MAX_PRINT_SUSPECTS))


# ------------------------------------------------------------------ 规则检查

func Inspect(map: Dictionary, w: int, h: int, issues: Array, suspects: Array) -> Dictionary:
	var _stats := {"mines": 0, "mountains": 0, "rocks": 0, "frontBare": 0, "objects": 0}
	if map.is_empty():
		issues.append("generate returned empty map")
		return _stats
	var _tiles: Array = map.get("tiles", [])
	var _objects: Array = map.get("objects", [])
	_stats["objects"] = _objects.size()
	var _mw := int(map.get("width", 0))
	var _mh := int(map.get("height", 0))
	if _mw != w or _mh != h:
		issues.append("map size mismatch: %dx%d expected %dx%d" % [_mw, _mh, w, h])
	if _tiles.size() != _mh:
		issues.append("tiles rows mismatch: %d vs %d" % [_tiles.size(), _mh])
		return _stats
	# 格 → 对象列表（同格可叠多件，不能只留最后一件）。
	var _byCell: Dictionary = {}
	# 格 → 山/石对象件数（footprint 叠放的可疑项）。
	var _artCell: Dictionary = {}
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _cell.x < 0 or _cell.y < 0:
			suspects.append("object out of range: %s" % ObjLabel(_obj))
			continue
		if not _byCell.has(_cell):
			_byCell[_cell] = []
		(_byCell[_cell] as Array).append(_obj)
		var _type := str(_obj.get("type", ""))
		if _type == "mountain" or _type == "rock":
			_artCell[_cell] = int(_artCell.get(_cell, 0)) + 1

	var _mineCellCount: Dictionary = {}
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "mine":
			continue
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		_mineCellCount[_cell] = int(_mineCellCount.get(_cell, 0)) + 1

	var _dupReported: Dictionary = {}
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _mine: Dictionary = _raw
		if str(_mine.get("type", "")) != "mine":
			continue
		_stats["mines"] = int(_stats["mines"]) + 1
		var _cell := Vector2i(int(_mine.get("x", -1)), int(_mine.get("y", -1)))
		var _mineLabel := "%s@%s" % [str(_mine.get("id", "?")), str(_cell)]
		# a) 地形必须是 ROCK；同格只能有一个 mine。
		var _here := Tile(_tiles, _cell)
		if _here != MODEL_DEFINE.ROCK:
			issues.append("(a) mine %s terrain=%s not ROCK" % [_mineLabel, Tag(_here)])
		var _same := int(_mineCellCount.get(_cell, 0))
		if _same > 1 and not _dupReported.has(_cell):
			_dupReported[_cell] = true
			issues.append("(a) mine %s cell holds %d mine objects" % [_mineLabel, _same])
		if int(_artCell.get(_cell, 0)) > 0:
			suspects.append("mine %s shares cell with mountain/rock" % _mineLabel)
		# b) 正前方两排：不许山/石对象，也不许裸 ROCK（ROCK 但该格没有任何山/石立绘）。
		var _frontRock: Array = []
		var _frontArt: Array = []
		var _frontArtCells: Dictionary = {}
		for _rawOff in FRONT_OFFSETS:
			var _off: Vector2i = _rawOff
			var _front := _cell + _off
			if not InMap(_front, _mw, _mh):
				continue
			if Tile(_tiles, _front) == MODEL_DEFINE.ROCK:
				_frontRock.append(_front)
			for _rawObj in _byCell.get(_front, []):
				var _other: Dictionary = _rawObj
				var _otherType := str(_other.get("type", ""))
				if _otherType == "mountain" or _otherType == "rock":
					_frontArt.append("%s %s" % [str(_front), ObjLabel(_other)])
					_frontArtCells[_front] = true
					break
		var _frontBare: Array = []
		for _rawFront in _frontRock:
			var _bareCell: Vector2i = _rawFront
			if not _frontArtCells.has(_bareCell):
				_frontBare.append(_bareCell)
		if not _frontArt.is_empty():
			issues.append("(b) mine %s front has mountain/rock object: %s" % [
				_mineLabel, ", ".join(_frontArt)])
		if not _frontBare.is_empty():
			_stats["frontBare"] = int(_stats["frontBare"]) + _frontBare.size()
			issues.append("(b) mine %s front has bare ROCK: %s" % [
				_mineLabel, CellsText(_frontBare)])
		# c) 门口有路：至少一个紧邻格非水非岩且无阻挡对象。
		var _doorOk := false
		var _neighDetail: Array = []
		for _rawOff in NEIGHBOR_OFFSETS:
			var _neighbor := _cell + (_rawOff as Vector2i)
			if not InMap(_neighbor, _mw, _mh):
				continue
			var _terrain := Tile(_tiles, _neighbor)
			var _blockers := BlockingObjects(_byCell.get(_neighbor, []))
			if _terrain != MODEL_DEFINE.WATER and _terrain != MODEL_DEFINE.ROCK and _blockers.is_empty():
				_doorOk = true
				break
			var _blockerText: String = "-" if _blockers.is_empty() else ", ".join(_blockers)
			_neighDetail.append("%s tile=%s obj=%s" % [str(_neighbor), Tag(_terrain), _blockerText])
		if not _doorOk:
			issues.append("(c) mine %s no free adjacent cell; neighbours: %s" % [
				_mineLabel, "; ".join(_neighDetail)])

	if int(_stats["mines"]) == 0:
		issues.append("no mine objects generated: mine rules unverified on this map")

	# mountain / rock 全量扫描：数量 + footprint 可疑项（只 WARN，不判 PASS/FAIL）。
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _type := str(_obj.get("type", ""))
		if _type != "mountain" and _type != "rock":
			continue
		if _type == "mountain":
			_stats["mountains"] = int(_stats["mountains"]) + 1
		else:
			_stats["rocks"] = int(_stats["rocks"]) + 1
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if not InMap(_cell, _mw, _mh):
			suspects.append("%s %s out of map" % [_type, ObjLabel(_obj)])
			continue
		var _terrain := Tile(_tiles, _cell)
		if _terrain != MODEL_DEFINE.ROCK:
			suspects.append("%s %s cell terrain=%s not ROCK" % [_type, ObjLabel(_obj), Tag(_terrain)])
		if _type == "mountain" and RingHasWater(_tiles, _cell, _mw, _mh):
			suspects.append("mountain %s 3x3 has WATER" % ObjLabel(_obj))
	for _rawCell in _artCell.keys():
		if int(_artCell[_rawCell]) > 1:
			suspects.append("cell %s holds %d mountain/rock objects" % [
				str(_rawCell), int(_artCell[_rawCell])])
	return _stats


# ------------------------------------------------------------------ 小工具

func Tile(tiles: Array, cell: Vector2i) -> int:
	if cell.y < 0 or cell.y >= tiles.size():
		return -1
	var _row: Array = tiles[cell.y]
	if cell.x < 0 or cell.x >= _row.size():
		return -1
	return int(_row[cell.x])


func InMap(cell: Vector2i, w: int, h: int) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < w and cell.y < h


func Tag(terrain: int) -> String:
	if terrain >= 0 and terrain < TERRAIN_TAGS.size():
		return str(TERRAIN_TAGS[terrain])
	return "t%d" % terrain


func ObjLabel(obj: Dictionary) -> String:
	var _type := str(obj.get("type", "?"))
	var _variant := str(obj.get("variant", ""))
	var _id := str(obj.get("id", "?"))
	if _variant.is_empty():
		return "%s:%s" % [_type, _id]
	return "%s:%s:%s" % [_type, _variant, _id]


## 与 WorldView.BuildGridStaged 同一口径：哪些对象会把格子的 A* 点设成 solid。
func BlockingObjects(list: Array) -> Array:
	var _out: Array = []
	for _raw in list:
		var _obj: Dictionary = _raw
		var _type := str(_obj.get("type", ""))
		if _type == "prop":
			if MODEL_DEFINE.GATE_PASSABLE_PROPS.has(str(_obj.get("variant", ""))):
				continue
			if not bool(_obj.get("block", false)):
				continue
			_out.append(ObjLabel(_obj))
			continue
		if _type == "mountain" or _type == "rock" or _type == "town" or _type == "mine":
			_out.append(ObjLabel(_obj))
	return _out


## 山体 3×3 不许有水（图外不算水，与 _dry_ring 同口径，但不引用私有函数）。
func RingHasWater(tiles: Array, cell: Vector2i, w: int, h: int) -> bool:
	for _dy in range(-1, 2):
		for _dx in range(-1, 2):
			var _probe := cell + Vector2i(_dx, _dy)
			if not InMap(_probe, w, h):
				continue
			if Tile(tiles, _probe) == MODEL_DEFINE.WATER:
				return true
	return false


func CellsText(cells: Array) -> String:
	var _parts: Array = []
	for _raw in cells:
		_parts.append(str(_raw))
	return ", ".join(_parts)
