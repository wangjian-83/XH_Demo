@tool
class_name AdventureMapGenerator
extends RefCounted

## 冒险地图随机生成器：地形 -> 最大连通陆块 -> 区域 -> 城镇/矿/资源/怪物/宝箱 -> A* 道路。
## 同一 seed 完全可复现；不依赖场景与 Kernel。编辑器插件和游戏内共用同一份 JSON。
## 地形编号与词表、景物/建筑关键字分组见 AdventureModelDefine。
## 预载同名模型类：不依赖编辑器的 global class 缓存。
@warning_ignore("shadowed_global_identifier")
# 常量: 冒险模型定义 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
# 常量: 交互shapes .
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
@warning_ignore("shadowed_global_identifier")
# 常量: 世界逻辑 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 常量: 组路径 .
const GROUPS_PATH := "res://Assets/Resources/MapData/groups.json"
# 常量: NPC路径 .
const NPCS_PATH := "res://Assets/Config/data/npcs.json"
# 常量: enemies路径 .
const ENEMIES_PATH := "res://Assets/Config/data/enemies.json"
# 常量: 英雄路径 .
const HEROES_PATH := "res://Assets/Config/data/heroes.json"
# 落组挑锚点的重试次数,每组实例都要整组落成（成员一个都不能少），, 80 次在大图上足够 .
const GROUP_ANCHOR_ATTEMPTS := 80

# 区域数不再手填，按陆地面积自动摊,这么多格陆地算一个区（面板和游戏共用这一个默认值） .
const ZONE_LAND_CELLS_DEFAULT := 10000
# 再小的图也至少切出这么多个区，免得所有点位挤成一坨 .
const ZONE_MIN := 2
# 常量: minefrontoffsets .
const MINE_FRONT_OFFSETS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(2, 0), Vector2i(0, 2), Vector2i(1, 1)]
# 每区矿洞数,每个区最多刷几座矿（不再乘区缩放） .
const MINE_PER_ZONE_DEFAULT := 1
# 矿洞最小间距（格，切比雪夫）,两座矿的锚点距离小于这个数就不放后一座 .
const MINE_SPACING_DEFAULT := 4
# 山脉缝合间距,两团山最近距离不超过这么多格就补山融成一团 .
const RIDGE_MERGE_GAP_DEFAULT := 4
# 缝合最多扫几轮,每轮把够近的团对补平，补完又可能贴上新团，八轮足够收敛 .
const RIDGE_MERGE_ROUNDS := 8

# 常量: mountainfootprint大 .
const MOUNTAIN_FOOTPRINT_BIG := [
	Vector2i(0, 0), Vector2i(-3, -3), Vector2i(-2, -3), Vector2i(-3, -2),
	Vector2i(-2, -2), Vector2i(-1, -2), Vector2i(-2, -1), Vector2i(-1, -1), Vector2i(0, -1),
]
# 常量: 山占地小 .
const MOUNTAIN_FOOTPRINT_SMALL := [
	Vector2i(0, 0), Vector2i(-1, -1),
]

# 生成期山/石立绘盖住的格（格 -> 压着它的山/石锚点数组） .
static var growMarks := PackedInt32Array()
# growstamp .
static var growStamp := 0
# rockcover .
static var RockCover: Dictionary = {}


# setrockcover .
static func SetRockCover(cover: Dictionary) -> void:
	RockCover = cover


# 数据编辑器「场景物体」表里手画的山石占地（场景物体键 -> 相对锚点的格偏移数组） .
static var manualMassFootprints: Dictionary = {}


# setmanualmassfootprints .
static func SetManualMassFootprints(shapes: Dictionary) -> void:
	manualMassFootprints = {}
	if shapes.is_empty():
		return
	for _key in INTERACT_SHAPES.MASS_ART.keys():
		var _shape := INTERACT_SHAPES.ShapeOf(shapes, str(_key))
		if not INTERACT_SHAPES.HasBlocked(_shape):
			continue
		manualMassFootprints[str(_key)] = INTERACT_SHAPES.BlockedOf(_shape)


# 这一档山石在生成期算几格占地,手画红格优先，没画按常量表（石头原本只封锚点那一格） .
static func MassFootprintOf(type: String, variant: String) -> Array:
	var _manual: Variant = manualMassFootprints.get(
			INTERACT_SHAPES.MassKey(type, variant), null)
	if _manual is Array:
		var _out: Array = (_manual as Array).duplicate()
		if not _out.has(Vector2i.ZERO):
			_out.append(Vector2i.ZERO)
		return _out
	if type == "mountain":
		return MOUNTAIN_FOOTPRINT_BIG if variant == "big" else MOUNTAIN_FOOTPRINT_SMALL
	return [Vector2i.ZERO]

# 同步生成,内部就是分步任务一口气跑完，编辑器插件和测试不用改调用方式 .
static func Generate(options: Dictionary = {}) -> Dictionary:
	var _job: Variant = CreateJob(options)
	while not bool(_job.Done):
		_job.Step()
	return _job.Map


# createjob .
static func CreateJob(options: Dictionary = {}) -> RefCounted:
	return load("res://Assets/Scripts/Adventure/MapGenJob.gd").new(options)


# 保存地图 .
static func SaveMap(map: Dictionary, path: String) -> bool:
	var _dir := path.get_base_dir()
	if not _dir.is_empty() and not DirAccess.dir_exists_absolute(_dir):
		DirAccess.make_dir_recursive_absolute(_dir)
	var _file := FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		push_error("地图写入失败: " + path)
		return false
	_file.store_string(JSON.stringify(map, "\t"))
	_file.close()
	return true


# 加载地图 .
static func LoadMap(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var _text := FileAccess.get_file_as_string(path)
	if _text.is_empty():
		return {}
	var _parser := JSON.new()
	if _parser.parse(_text) != OK or not (_parser.data is Dictionary):
		return {}
	var _map: Dictionary = _parser.data as Dictionary
	var _tiles: Variant = _map.get("tiles", [])
	if _tiles is Array:
		for _y in range((_tiles as Array).size()):
			var _row: Variant = (_tiles as Array)[_y]
			if not (_row is Array):
				continue
			for _x in range((_row as Array).size()):
				(_row as Array)[_x] = int((_row as Array)[_x])
	var _counts: Variant = _map.get("counts", [])
	if _counts is Array:
		for _i in range((_counts as Array).size()):
			(_counts as Array)[_i] = int((_counts as Array)[_i])
	return _map


# summary .
static func Summary(map: Dictionary) -> Dictionary:
	var _objects: Array = map.get("objects", [])
	var _byType: Dictionary = {}
	for _raw in _objects:
		if _raw is Dictionary:
			var _type := str((_raw as Dictionary).get("type", ""))
			_byType[_type] = int(_byType.get(_type, 0)) + 1
	var _counts: Array = map.get("counts", [])
	var _pathCells := 0
	for _terrain in range(ADVENTURE_MODEL_DEFINE.ROAD, ADVENTURE_MODEL_DEFINE.BRIDGE + 1):
		if _counts.size() > _terrain:
			_pathCells += int(_counts[_terrain])
	return {
		"width": int(map.get("width", 0)),
		"height": int(map.get("height", 0)),
		"players": int(map.get("players", 0)),
		"zones": (map.get("zones", []) as Array).size(),
		"objects": _objects.size(),
		"byType": _byType,
		"roads": _pathCells,
		"water": int(_counts[ADVENTURE_MODEL_DEFINE.WATER]) if _counts.size() > ADVENTURE_MODEL_DEFINE.WATER else 0,
		"rock": int(_counts[ADVENTURE_MODEL_DEFINE.ROCK]) if _counts.size() > ADVENTURE_MODEL_DEFINE.ROCK else 0,
	}


# 地形名字 .
static func TerrainName(terrain: int) -> String:
	if terrain >= 0 and terrain < ADVENTURE_MODEL_DEFINE.TERRAIN_NAMES.size():
		return str(ADVENTURE_MODEL_DEFINE.TERRAIN_NAMES[terrain])
	return "未知"


# 所有可走的路地形,野外土路 / 城镇砖石路 / 山口石阶 / 城内石板地 .
static func IsPath(terrain: int) -> bool:
	return terrain >= ADVENTURE_MODEL_DEFINE.ROAD and terrain <= ADVENTURE_MODEL_DEFINE.BRIDGE


# 物件名字 .
static func ObjectName(obj: Dictionary) -> String:
	var _type := str(obj.get("type", ""))
	# 怪的显示名存在物件自己的 name 上（刷怪时按 enemyId 从敌人表取名）；
	# 这里先认它，免得同一只怪在悬停/遭遇里显示成类型统称。
	if _type == "monster" or _type == "npc":
		var _own := str(obj.get("name", "")).strip_edges()
		if not _own.is_empty():
			return _own
	var _resource := str(obj.get("resource", ""))
	if _type == "prop":
		return str(obj.get("name", "景物"))
	if _type == "mine":
		return str(ADVENTURE_MODEL_DEFINE.OBJECT_NAMES["mine"]) + "：" + str(ADVENTURE_MODEL_DEFINE.RESOURCE_NAMES.get(_resource, _resource))
	if _type == "resource":
		return str(ADVENTURE_MODEL_DEFINE.RESOURCE_NAMES.get(_resource, ADVENTURE_MODEL_DEFINE.OBJECT_NAMES["resource"]))
	return str(ADVENTURE_MODEL_DEFINE.OBJECT_NAMES.get(_type, _type))


# ------------------------------------------------------------------ 地形

# newtiles .
static func NewTiles(width: int, height: int) -> Array:
	var _tiles: Array = []
	for _y in range(height):
		var _row: Array = []
		for _x in range(width):
			_row.append(ADVENTURE_MODEL_DEFINE.GRASS)
		_tiles.append(_row)
	return _tiles


# 海岸线,海域滑杆为 0 时用的水圈——最外一圈固定是水，往里按水域密度再随机吃进几圈 .
static func CarveCoastline(tiles: Array, width: int, height: int, rng: RandomNumberGenerator, density: float) -> void:
	var _border := 1 + int(round(maxf(0.0, density) * 6.0))
	for _y in range(height):
		for _x in range(width):
			var _edge: int = mini(mini(_x, _y), mini(width - 1 - _x, height - 1 - _y))
			if _edge == 0:
				SetTile(tiles, width, height, Vector2i(_x, _y), ADVENTURE_MODEL_DEFINE.WATER)
			elif _edge <= _border:
				var _chance := 0.75 - 0.18 * float(_edge)
				if rng.randf() < _chance:
					SetTile(tiles, width, height, Vector2i(_x, _y), ADVENTURE_MODEL_DEFINE.WATER)


# 水域目标格数 .
const LAKE_SMALL_CELLS := 128 * 128
# 常量: lake格perblob .
const LAKE_CELLS_PER_BLOB := 12
# 湖目标格 .
static func LakeTargetCells(width: int, height: int, density: float) -> int:
	density = clampf(density, 0.0, 1.0)
	if width * height > LAKE_SMALL_CELLS:
		return int(round(float(width * height) * density))
	var _scale := clampf(sqrt(float(width * height) / 4096.0), 0.6, 2.4)
	var _count := clampi(int(round(density * 34.0 * _scale)), 0, 60)
	return _count * LAKE_CELLS_PER_BLOB


# 单块湖的预算（格） .
static func LakeBlobBudget(width: int, height: int, rng: RandomNumberGenerator) -> int:
	if width * height <= LAKE_SMALL_CELLS:
		return rng.randi_range(6, 60)
	var _base := clampi(int(round(float(width * height) / 200.0)), 80, 6000)
	var _jitter := maxi(1, int(round(float(_base) * 0.3)))
	return maxi(24, _base + rng.randi_range(-_jitter, _jitter))


# 湖泊,像山岩/森林一样「铺满目标就停」，成本与要铺的格数成正比，与水多水少无关 .
static func CarveLakes(tiles: Array, width: int, height: int, rng: RandomNumberGenerator, density: float) -> void:
	var _target := LakeTargetCells(width, height, density)
	if _target <= 0:
		return
	var _channelBudget := int(round(float(_target) * LAKE_CHANNEL_SHARE))
	var _lakeTarget := _target - _channelBudget
	var _painted := 0
	var _centers: Array = []
	var _misses := 0
	# guard 只是防死循环：连续 200 次找不到干净落点就认为没地方了。
	while _painted < _lakeTarget and _misses < 200:
		var _budget := mini(_lakeTarget - _painted, LakeBlobBudget(width, height, rng))
		var _grown := GrowWater(tiles, width, height, rng, _budget)
		if int(_grown["painted"]) >= 3:
			_centers.append(_grown)
			_painted += int(_grown["painted"])
			_misses = 0
		else:
			_misses += 1
	ConnectNearbyLakes(tiles, width, height, rng, _centers, _channelBudget)

# growwater .
static func GrowWater(tiles: Array, width: int, height: int, rng: RandomNumberGenerator, budget: int) -> Dictionary:
	if budget <= 0:
		return {"painted": 0, "cell": Vector2i(-1, -1)}
	# 小图碎池沿用 3 格起收；大湖至少要铺到预算的八分之一（≥120 格），否则算这一轮没地方。
	@warning_ignore("integer_division")
	var _minAccept := 3 if budget <= 200 else maxi(120, budget / 8)
	var _total := width * height
	if growMarks.size() != _total:
		growMarks.resize(_total)
		growMarks.fill(0)
		growStamp = 0
	# 最多试 8 次起点，都失败就当这一轮没地方。
	for _attempt in range(8):
		var _x := rng.randi_range(3, width - 4)
		var _y := rng.randi_range(3, height - 4)
		if not LakeSpotClean(tiles, width, height, Vector2i(_x, _y)):
			continue
		var _start := Vector2i(_x, _y)
		# 本湖盖章：每轮 +1，邻居查戳即可，不再维护 5000 项的 own 字典。
		growStamp += 1
		var _stamp := growStamp
		var _prevCells := PackedInt32Array()
		var _prevTerrain := PackedInt32Array()
		# 湖形：1 个主芽 + 0~3 个副芽，从多个点随机生长。
		# 旧实现从单点做先进先出的 4 邻泛洪，长出来是曼哈顿菱形；等距投影后正好是一个屏幕方块。
		var _seeds: Array = [_start]
		var _lobeCount := 1 if budget <= 200 else rng.randi_range(2, 4)
		var _lobeRadius := maxi(3, int(round(sqrt(float(budget)) * 0.5)))
		for _li in range(1, _lobeCount):
			var _sx := clampi(_x + rng.randi_range(-_lobeRadius, _lobeRadius), 3, width - 4)
			var _sy := clampi(_y + rng.randi_range(-_lobeRadius, _lobeRadius), 3, height - 4)
			var _extraSeed := Vector2i(_sx, _sy)
			if LakeSpotClean(tiles, width, height, _extraSeed):
				_seeds.append(_extraSeed)
		var _painted := 0
		var _frontier := PackedInt32Array()
		for _rawSeed in _seeds:
			var _seedCell: Vector2i = _rawSeed
			var _seedIndex := _seedCell.y * width + _seedCell.x
			if growMarks[_seedIndex] == _stamp:
				continue
			if int(tiles[_seedCell.y][_seedCell.x]) == ADVENTURE_MODEL_DEFINE.WATER:
				continue
			_prevCells.append(_seedIndex)
			_prevTerrain.append(int(tiles[_seedCell.y][_seedCell.x]))
			tiles[_seedCell.y][_seedCell.x] = ADVENTURE_MODEL_DEFINE.WATER
			growMarks[_seedIndex] = _stamp
			_painted += 1
			_frontier.append(_seedIndex)
		# 随机挑边界格扩张（Eden 生长）：轮廓起毛、带湾和尖角，不再是对称圆/菱形。
		while _frontier.size() > 0 and _painted < budget:
			var _pick := rng.randi_range(0, _frontier.size() - 1)
			var _index := _frontier[_pick]
			_frontier[_pick] = _frontier[_frontier.size() - 1]
			_frontier.resize(_frontier.size() - 1)
			@warning_ignore("integer_division")
			var _cy := _index / width
			var _cx := _index - _cy * width
			var _dirs: Array = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
			# 用传入的 rng 打乱：同种子必须长出同一张图，不能吃全局随机。
			for _k in range(_dirs.size() - 1, 0, -1):
				var _swap := rng.randi_range(0, _k)
				var _tmp: Variant = _dirs[_k]
				_dirs[_k] = _dirs[_swap]
				_dirs[_swap] = _tmp
			for _dir in _dirs:
				if _painted >= budget:
					break
				var _dx: int = (_dir as Vector2i).x
				var _dy: int = (_dir as Vector2i).y
				var _nx: int = _cx + _dx
				var _ny: int = _cy + _dy
				# 等价 LakeCellOk：留 1 格边距，不压山岩/路/已有水。
				if _nx < 1 or _ny < 1 or _nx >= width - 1 or _ny >= height - 1:
					continue
				var _nindex := _ny * width + _nx
				var _nterrain := int(tiles[_ny][_nx])
				if _nterrain == ADVENTURE_MODEL_DEFINE.WATER or _nterrain == ADVENTURE_MODEL_DEFINE.ROCK 						or (_nterrain >= ADVENTURE_MODEL_DEFINE.ROAD and _nterrain <= ADVENTURE_MODEL_DEFINE.BRIDGE):
					continue
				# 等价 TouchesForeignWater：4 邻居里除本湖外不能有别的水平；
				# 1 格边距已保证 4 邻居都在图内。
				if (growMarks[_nindex - 1] != _stamp and int(tiles[_ny][_nx - 1]) == ADVENTURE_MODEL_DEFINE.WATER) 						or (growMarks[_nindex + 1] != _stamp and int(tiles[_ny][_nx + 1]) == ADVENTURE_MODEL_DEFINE.WATER) 						or (growMarks[_nindex - width] != _stamp and int(tiles[_ny - 1][_nx]) == ADVENTURE_MODEL_DEFINE.WATER) 						or (growMarks[_nindex + width] != _stamp and int(tiles[_ny + 1][_nx]) == ADVENTURE_MODEL_DEFINE.WATER):
					continue
				_prevCells.append(_nindex)
				_prevTerrain.append(_nterrain)
				tiles[_ny][_nx] = ADVENTURE_MODEL_DEFINE.WATER
				growMarks[_nindex] = _stamp
				_painted += 1
				_frontier.append(_nindex)
		if _painted < _minAccept:
			for _i in range(_prevCells.size()):
				var _index2 := _prevCells[_i]
				@warning_ignore("integer_division")
				var _ry := _index2 / width
				tiles[_ry][_index2 - _ry * width] = _prevTerrain[_i]
			continue
		var _cells: Dictionary = {}
		for _i in range(_prevCells.size()):
			var _index3 := _prevCells[_i]
			@warning_ignore("integer_division")
			var _cy3 := _index3 / width
			_cells[Vector2i(_index3 - _cy3 * width, _cy3)] = true
		return {"painted": _painted, "cell": _start, "cells": _cells}
	return {"painted": 0, "cell": Vector2i(-1, -1), "cells": {}}


# 候选格 4 邻居里是否有"不属于本湖"的水,图外按水算（湖不贴图边）,海和别的湖都算 .
static func TouchesForeignWater(tiles: Array, width: int, height: int, cell: Vector2i, own: Dictionary) -> bool:
	for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var _probe: Vector2i = cell + (_dir as Vector2i)
		if own.has(_probe):
			continue
		if _probe.x < 0 or _probe.y < 0 or _probe.x >= width or _probe.y >= height:
			return true
		if int(tiles[_probe.y][_probe.x]) == ADVENTURE_MODEL_DEFINE.WATER:
			return true
	return false


# 起点是否干净,本格与 3×3 内不能有山岩（湖不切山脊）,不能贴已有水（湖不并入海） .
static func LakeSpotClean(tiles: Array, width: int, height: int, cell: Vector2i) -> bool:
	for _dy in range(-1, 2):
		for _dx in range(-1, 2):
			var _probe := cell + Vector2i(_dx, _dy)
			var _terrain := TerrainAt(tiles, width, height, _probe)
			if _terrain == ADVENTURE_MODEL_DEFINE.ROCK or _terrain == ADVENTURE_MODEL_DEFINE.WATER or IsPath(_terrain):
				return false
	for _dy in range(-2, 3):
		for _dx in range(-2, 3):
			if TerrainAt(tiles, width, height, cell + Vector2i(_dx, _dy)) == ADVENTURE_MODEL_DEFINE.WATER:
				return false
	return true


# 单个水格是否可铺,不压山岩/路/已有水面，且留 1 格边距不贴海 .
static func LakeCellOk(tiles: Array, width: int, height: int, cell: Vector2i) -> bool:
	if cell.x < 1 or cell.y < 1 or cell.x >= width - 1 or cell.y >= height - 1:
		return false
	var _terrain := int(tiles[cell.y][cell.x])
	if _terrain == ADVENTURE_MODEL_DEFINE.ROCK or _terrain == ADVENTURE_MODEL_DEFINE.WATER or IsPath(_terrain):
		return false
	return true


# channel格ok .
static func ChannelCellOk(tiles: Array, width: int, height: int, cell: Vector2i,
		aWater: Dictionary, bWater: Dictionary) -> bool:
	if aWater.has(cell) or bWater.has(cell):
		return false
	if not LakeCellOk(tiles, width, height, cell):
		return false
	for _dy in range(-1, 2):
		for _dx in range(-1, 2):
			if _dx == 0 and _dy == 0:
				continue
			var _probe: Vector2i = cell + Vector2i(_dx, _dy)
			if aWater.has(_probe) or bWater.has(_probe):
				continue
			if _probe.x < 0 or _probe.y < 0 or _probe.x >= width or _probe.y >= height:
				return false
			if int(tiles[_probe.y][_probe.x]) == ADVENTURE_MODEL_DEFINE.WATER:
				return false
	return true


# 已有水格数（海与湖都算，用来算还差多少额度） .
static func CountWater(tiles: Array, width: int, height: int) -> int:
	var _total := 0
	for _y in range(height):
		var _row: Array = tiles[_y]
		for _x in range(width):
			if int(_row[_x]) == ADVENTURE_MODEL_DEFINE.WATER:
				_total += 1
	return _total


# 常量: lakelinkdist .
const LAKE_LINK_DIST := 14
# 常量: lakelink最大 .
const LAKE_LINK_MAX := 2
# 水道全局条数上限,按地图面积取，1024² 约 20 条 .
const LAKE_LINK_TOTAL_MIN := 4
# 常量: lakelinktotal最大 .
const LAKE_LINK_TOTAL_MAX := 20
# 常量: lakechannelshare .
const LAKE_CHANNEL_SHARE := 0.08
# connectnearbylakes .
static func ConnectNearbyLakes(tiles: Array, width: int, height: int, rng: RandomNumberGenerator, centers: Array, budget: int = 0) -> int:
	if centers.size() < 2:
		return 0
	var _maxLinks := clampi(int(round(sqrt(float(width * height)) / 50.0)), LAKE_LINK_TOTAL_MIN, LAKE_LINK_TOTAL_MAX)
	# 空间分桶：每格只扫自己周围 3×3 桶，总成本跟湖数线性相关，不做全表两两配对。
	var _buckets: Dictionary = {}
	for _i in range(centers.size()):
		var _cell: Vector2i = (centers[_i] as Dictionary)["cell"]
		@warning_ignore("integer_division")
		var _bucket := Vector2i(_cell.x / LAKE_LINK_DIST, _cell.y / LAKE_LINK_DIST)
		if not _buckets.has(_bucket):
			_buckets[_bucket] = []
		(_buckets[_bucket] as Array).append(_i)
	var _linked: Dictionary = {}
	var _carvedTotal := 0
	for _i in range(centers.size()):
		if _linked.size() >= _maxLinks:
			break
		if budget > 0 and _carvedTotal >= budget:
			break
		var _aCell: Vector2i = (centers[_i] as Dictionary)["cell"]
		@warning_ignore("integer_division")
		var _origin := Vector2i(_aCell.x / LAKE_LINK_DIST, _aCell.y / LAKE_LINK_DIST)
		var _candidates: Array = []
		for _by in range(-1, 2):
			for _bx in range(-1, 2):
				var _bucket := _origin + Vector2i(_bx, _by)
				if not _buckets.has(_bucket):
					continue
				for _raw in (_buckets[_bucket] as Array):
					var _j := int(_raw)
					if _j == _i:
						continue
					var _distance := Chebyshev(_aCell, (centers[_j] as Dictionary)["cell"])
					if _distance <= LAKE_LINK_DIST:
						_candidates.append({"j": _j, "d": _distance})
		_candidates.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(x["d"]) < int(y["d"]))
		var _aLinks := 0
		for _candidate in _candidates:
			if _aLinks >= LAKE_LINK_MAX:
				break
			if budget > 0 and _carvedTotal >= budget:
				break
			var _j := int(_candidate["j"])
			var _key := "%d:%d" % [mini(_i, _j), maxi(_i, _j)]
			if _linked.has(_key):
				continue
			var _bCell: Vector2i = (centers[_j] as Dictionary)["cell"]
			var _aWater: Dictionary = (centers[_i] as Dictionary).get("cells", {})
			var _bWater: Dictionary = (centers[_j] as Dictionary).get("cells", {})
			var _remaining := 0 if budget <= 0 else budget - _carvedTotal
			var _carved := CarveChannel(tiles, width, height, rng, _aCell, _bCell, _remaining, _aWater, _bWater)
			if _carved > 0:
				_linked[_key] = true
				_aLinks += 1
				_carvedTotal += _carved
	return _carvedTotal


# 两湖之间开一条 1~2 格宽水带,沿直线走，每步有概率横偏一格让它弯一点 .
static func CarveChannel(tiles: Array, width: int, height: int, rng: RandomNumberGenerator,
		from: Vector2i, to: Vector2i, limit: int = 0,
		aWater: Dictionary = {}, bWater: Dictionary = {}) -> int:
	var _carved := 0
	var _cell := from
	var _guard := width + height
	while _cell != to and _guard > 0:
		_guard -= 1
		if limit > 0 and _carved >= limit:
			break
		if ChannelCellOk(tiles, width, height, _cell, aWater, bWater):
			SetTile(tiles, width, height, _cell, ADVENTURE_MODEL_DEFINE.WATER)
			_carved += 1
			# 一半概率加宽一格，水带就不是一根死直线；加宽同样不压山/路。
			if rng.randf() < 0.5 and (limit <= 0 or _carved < limit):
				var _side := _cell + Vector2i(0, 1) if rng.randf() < 0.5 else _cell + Vector2i(1, 0)
				if ChannelCellOk(tiles, width, height, _side, aWater, bWater):
					SetTile(tiles, width, height, _side, ADVENTURE_MODEL_DEFINE.WATER)
					_carved += 1
		var _dx := signi(to.x - _cell.x)
		var _dy := signi(to.y - _cell.y)
		# 主方向优先，偶尔走副方向，水带就自然弯。
		if rng.randf() < 0.5:
			if _dx != 0:
				_cell.x += _dx
			elif _dy != 0:
				_cell.y += _dy
		else:
			if _dy != 0:
				_cell.y += _dy
			elif _dx != 0:
				_cell.x += _dx
		if _cell.x < 1 or _cell.y < 1 or _cell.x >= width - 1 or _cell.y >= height - 1:
			return _carved
	return _carved


# carverock .
static func CarveRock(tiles: Array, width: int, height: int, rng: RandomNumberGenerator, density: float) -> void:
	var _target := int(round(float(width * height) * clampf(density, 0.0, 0.85)))
	var _painted := 0
	var _guard := 0
	while _painted < _target and _guard < 8000:
		_guard += 1
		var _cell := Vector2i(rng.randi_range(2, width - 3), rng.randi_range(2, height - 3))
		var _length := rng.randi_range(8, 20)
		for _step in range(_length):
			var _terrain := TerrainAt(tiles, width, height, _cell)
			if _terrain != ADVENTURE_MODEL_DEFINE.WATER and _terrain != ADVENTURE_MODEL_DEFINE.ROCK:
				SetTile(tiles, width, height, _cell, ADVENTURE_MODEL_DEFINE.ROCK)
				_painted += 1
				if rng.randf() < 0.45:
					var _side := _cell + (Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1)))
					var _sideTerrain := TerrainAt(tiles, width, height, _side)
					if _sideTerrain != ADVENTURE_MODEL_DEFINE.WATER and _sideTerrain != ADVENTURE_MODEL_DEFINE.ROCK:
						SetTile(tiles, width, height, _side, ADVENTURE_MODEL_DEFINE.ROCK)
						_painted += 1
			var _dir: Vector2i = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN][rng.randi_range(0, 3)]
			_cell += _dir
			if _cell.x < 1 or _cell.y < 1 or _cell.x >= width - 1 or _cell.y >= height - 1:
				break


# 按面积目标铺森林,大块斑块直到铺满目标格数 .
static func CarveForest(tiles: Array, width: int, height: int, rng: RandomNumberGenerator, density: float) -> void:
	var _target := int(round(float(width * height) * clampf(density, 0.0, 0.85)))
	var _painted := 0
	var _guard := 0
	while _painted < _target and _guard < 8000:
		_guard += 1
		var _center := Vector2i(rng.randi_range(2, width - 3), rng.randi_range(2, height - 3))
		_painted += Blob(tiles, width, height, _center, rng.randi_range(3, 6), ADVENTURE_MODEL_DEFINE.FOREST, rng, 0.8, true)


# carvedirt .
static func CarveDirt(tiles: Array, width: int, height: int, rng: RandomNumberGenerator) -> void:
	@warning_ignore("integer_division")
	var _patches := maxi(2, int(width * height / 500))
	for _i in range(_patches):
		var _center := Vector2i(rng.randi_range(3, width - 4), rng.randi_range(3, height - 4))
		Blob(tiles, width, height, _center, rng.randi_range(3, 5), ADVENTURE_MODEL_DEFINE.DIRT, rng, 0.75, true)


# blob .
static func Blob(tiles: Array, width: int, height: int, center: Vector2i, radius: int, terrain: int, rng: RandomNumberGenerator, chance: float, skipWater: bool) -> int:
	var _painted := 0
	for _dy in range(-radius, radius + 1):
		for _dx in range(-radius, radius + 1):
			if _dx * _dx + _dy * _dy > radius * radius:
				continue
			if rng.randf() > chance:
				continue
			var _cell := Vector2i(center.x + _dx, center.y + _dy)
			if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
				continue
			if skipWater and int(tiles[_cell.y][_cell.x]) in [ADVENTURE_MODEL_DEFINE.WATER, ADVENTURE_MODEL_DEFINE.ROCK]:
				continue
			if int(tiles[_cell.y][_cell.x]) == terrain:
				continue
			SetTile(tiles, width, height, _cell, terrain)
			_painted += 1
	return _painted


# set瓦片 .
static func SetTile(tiles: Array, width: int, height: int, cell: Vector2i, terrain: int) -> void:
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return
	tiles[cell.y][cell.x] = terrain


# terrain在 .
static func TerrainAt(tiles: Array, width: int, height: int, cell: Vector2i) -> int:
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return ADVENTURE_MODEL_DEFINE.WATER
	return int(tiles[cell.y][cell.x])


# walkable .
static func Walkable(terrain: int) -> bool:
	return terrain != ADVENTURE_MODEL_DEFINE.WATER and terrain != ADVENTURE_MODEL_DEFINE.ROCK


# dryaround .
static func DryAround(tiles: Array, width: int, height: int, cell: Vector2i, margin: int) -> bool:
	for _dy in range(-margin, margin + 1):
		for _dx in range(-margin, margin + 1):
			if TerrainAt(tiles, width, height, cell + Vector2i(_dx, _dy)) == ADVENTURE_MODEL_DEFINE.WATER:
				return false
	return true


# 生成期给建筑留的空档，按建筑立绘系数等比例放大,立绘放大多少，建筑之间的缝,, 离水与离出生点的净空就跟着放大多少（否则放大的房子会互相压着画） .
static func ArtGap(cells: int) -> int:
	return int(round(float(cells) * ADVENTURE_MODEL_DEFINE.BUILDING_ART_SCALE))


# 3×3 邻域内没有水（图外不算水，山仍可顶到图边）,山立绘底座比一格宽，邻格是水, 看起来就是山泡在水里 .
static func DryRing(tiles: Array, width: int, height: int, cell: Vector2i) -> bool:
	for _dy in range(-1, 2):
		for _dx in range(-1, 2):
			var _nx: int = cell.x + _dx
			var _ny: int = cell.y + _dy
			if _nx < 0 or _ny < 0 or _nx >= width or _ny >= height:
				continue
			if int(tiles[_ny][_nx]) == ADVENTURE_MODEL_DEFINE.WATER:
				return false
	return true


# dryaroundfield .
static func DryAroundField(dist: PackedInt32Array, width: int, height: int, cell: Vector2i, margin: int) -> bool:
	if cell.x < margin or cell.y < margin or cell.x >= width - margin or cell.y >= height - margin:
		return false
	return dist[cell.y * width + cell.x] > margin


# 移动cost .
static func MoveCost(terrain: int) -> float:
	if terrain == ADVENTURE_MODEL_DEFINE.FOREST:
		return 2.0
	return 1.0


# ------------------------------------------------------------------ 陆块 / 区域

# hash01 .
static func Hash01(x: int, y: int, seedValue: int) -> float:
	var _n: int = x * 374761393 + y * 668265263 + seedValue * 1442695041
	_n = (_n ^ (_n >> 13)) * 1274126177
	_n = _n ^ (_n >> 16)
	return float(absi(_n) % 1000003) / 1000003.0


# value噪声 .
static func ValueNoise(x: float, y: float, seedValue: int) -> float:
	var _xi := floori(x)
	var _yi := floori(y)
	var _xf := x - float(_xi)
	var _yf := y - float(_yi)
	var _u := _xf * _xf * (3.0 - 2.0 * _xf)
	var _v := _yf * _yf * (3.0 - 2.0 * _yf)
	var _a := Hash01(_xi, _yi, seedValue)
	var _b := Hash01(_xi + 1, _yi, seedValue)
	var _c := Hash01(_xi, _yi + 1, seedValue)
	var _d := Hash01(_xi + 1, _yi + 1, seedValue)
	return lerpf(lerpf(_a, _b, _u), lerpf(_c, _d, _u), _v)


# 分形噪声 .
static func Fbm(x: float, y: float, seedValue: int) -> float:
	var _total := 0.0
	var _amp := 0.5
	var _freq := 1.0
	for _i in range(4):
		_total += ValueNoise(x * _freq, y * _freq, seedValue + _i * 101) * _amp
		_freq *= 2.0
		_amp *= 0.5
	return _total




# 填充drypockets .
static func FillDryPockets(tiles: Array, width: int, height: int, fast: bool = false) -> void:
	if fast:
		# >256² 分档：共用 int 索引连通块标注（次序与字典版一致），主块判定与回填规则不变。
		var _labeled := LabelWalkable(tiles, width, height)
		var _fastGroups: Array = _labeled["groups"]
		if _fastGroups.size() <= 1:
			return
		var _fastMain := 0
		for _i in range(_fastGroups.size()):
			if (_fastGroups[_i] as Array).size() > (_fastGroups[_fastMain] as Array).size():
				_fastMain = _i
		for _i in range(_fastGroups.size()):
			if _i == _fastMain:
				continue
			for _cell in _fastGroups[_i]:
				tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.ROCK
		return
	var _seen: Dictionary = {}
	var _groups: Array = []
	for _y in range(height):
		for _x in range(width):
			var _start := Vector2i(_x, _y)
			if _seen.has(_start) or not Walkable(int(tiles[_y][_x])):
				continue
			var _cells: Array = []
			var _queue: Array = [_start]
			var _head := 0
			_seen[_start] = true
			while _head < _queue.size():
				var _cell: Vector2i = _queue[_head]
				_head += 1
				_cells.append(_cell)
				for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var _next: Vector2i = _cell + _dir
					if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
						continue
					if _seen.has(_next) or not Walkable(int(tiles[_next.y][_next.x])):
						continue
					_seen[_next] = true
					_queue.append(_next)
			_groups.append(_cells)
	if _groups.size() <= 1:
		return
	var _main := 0
	for _i in range(_groups.size()):
		if (_groups[_i] as Array).size() > (_groups[_main] as Array).size():
			_main = _i
	for _i in range(_groups.size()):
		if _i == _main:
			continue
		for _cell in _groups[_i]:
			tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.ROCK


# 出生点清场,按立绘系数放大后的半径内山岩改草地，移走会挡路的山/石/景物 .
static func ClearStartArea(tiles: Array, width: int, height: int, starts: Array, objects: Array) -> void:
	if starts.is_empty():
		return
	var _cleared: Dictionary = {}
	for _rawStart in starts:
		if not (_rawStart is Dictionary):
			continue
		var _hero: Dictionary = (_rawStart as Dictionary).get("hero", {})
		var _cx := int(_hero.get("x", -1))
		var _cy := int(_hero.get("y", -1))
		if _cx < 0 or _cy < 0:
			continue
		for _dy in range(-ArtGap(2), ArtGap(2) + 1):
			for _dx in range(-ArtGap(2), ArtGap(2) + 1):
				var _cell := Vector2i(_cx + _dx, _cy + _dy)
				if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
					continue
				_cleared[_cell] = true
				if int(tiles[_cell.y][_cell.x]) == ADVENTURE_MODEL_DEFINE.ROCK:
					tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.GRASS
	if _cleared.is_empty():
		return
	var _kept: Array = []
	for _raw in objects:
		if not (_raw is Dictionary):
			_kept.append(_raw)
			continue
		var _obj: Dictionary = _raw
		var _type := str(_obj.get("type", ""))
		if _type == "town":
			_kept.append(_obj)
			continue
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		var _blocking := _type == "mountain" or _type == "rock" or (_type == "prop" and bool(_obj.get("block", false)))
		if _cleared.has(_cell) and _blocking:
			continue
		_kept.append(_obj)
	objects.clear()
	objects.append_array(_kept)


# random陆地格 .
static func RandomLandCell(tiles: Array, width: int, height: int, rng: RandomNumberGenerator) -> Vector2i:
	for _attempt in range(80):
		var _x := rng.randi_range(2, width - 3)
		var _y := rng.randi_range(2, height - 3)
		var _terrain := int(tiles[_y][_x])
		if _terrain != ADVENTURE_MODEL_DEFINE.WATER and _terrain != ADVENTURE_MODEL_DEFINE.ROCK:
			return Vector2i(_x, _y)
	return Vector2i(-1, -1)


# 山脉,沿平滑转向的长链连续行走，可侧向加厚,可分支,可在旧链端点续接 .
static func CarveMountains(tiles: Array, width: int, height: int, rng: RandomNumberGenerator) -> Array:
	var _result: Array = []
	var _painted: Dictionary = {}
	var _extent := Vector2(float(width), float(height)).length()
	var _walkableCells := 0
	for _y in range(height):
		for _x in range(width):
			if Walkable(int(tiles[_y][_x])):
				_walkableCells += 1
	var _chainCount := clampi(int(round(float(_walkableCells) / 800.0)), 3, 14)
	var _ends: Array = []
	for _chainIndex in range(_chainCount):
		var _start := RidgeStart(tiles, width, height, rng, _ends)
		if _start.x < 0:
			continue
		var _target := RidgeTarget(_start, width, height, rng, _extent)
		var _end := WalkRidge(tiles, width, height, rng, _result, _painted, _chainIndex, _start, _target, 0)
		if _end.x >= 0:
			_ends.append(_end)
	var _area := width * height
	for _i in range(clampi(int(round(float(_area) / 220.0)), 6, 120)):
		var _cell := RandomLandCell(tiles, width, height, rng)
		if _cell.x < 0:
			continue
		tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.ROCK
		_result.append({
			"id": "rock_%d" % _result.size(),
			"type": "rock",
			"x": _cell.x,
			"y": _cell.y,
			"variant": "group" if rng.randf() < 0.7 else "one",
		})
	# 石堆群：2~4 格连在一起，视觉上更密
	for _cluster in range(clampi(int(round(float(_area) / 1500.0)), 2, 32)):
		var _cursor := RandomLandCell(tiles, width, height, rng)
		if _cursor.x < 0:
			continue
		for _step in range(rng.randi_range(2, 4)):
			if _cursor.x < 1 or _cursor.y < 1 or _cursor.x >= width - 1 or _cursor.y >= height - 1:
				break
			var _terrain := int(tiles[_cursor.y][_cursor.x])
			if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
				break
			tiles[_cursor.y][_cursor.x] = ADVENTURE_MODEL_DEFINE.ROCK
			_result.append({
				"id": "rock_%d" % _result.size(),
				"type": "rock",
				"x": _cursor.x,
				"y": _cursor.y,
				"variant": "group",
			})
			_cursor += Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
	OpenMountainPassages(tiles, width, height, _result)
	return _result


# 孤岛,除最大可行走陆块外，其余可行走小块一律沉成水面，保证世界只有一块连通陆地 .
static func SinkIslands(tiles: Array, width: int, height: int, fast: bool = false) -> void:
	if fast:
		# >256² 分档：可行走连通块与海上孤岩两趟都换 int 索引 BFS，沉岛规则与字典版逐条一致。
		var _labeled := LabelWalkable(tiles, width, height)
		var _groups: Array = _labeled["groups"]
		if _groups.size() > 1:
			var _main := 0
			for _i in range(_groups.size()):
				if (_groups[_i] as Array).size() > (_groups[_main] as Array).size():
					_main = _i
			for _i in range(_groups.size()):
				# 只沉掉 1~7 格的小碎块；成规模的岛屿保留，后面用石桥连起来。
				if _i == _main or (_groups[_i] as Array).size() >= 8:
					continue
				for _cell in _groups[_i]:
					tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.WATER
		# 海上孤岩：整簇 ROCK 都不挨可行走陆地，也沉成水面
		var _total := width * height
		var _visited := PackedByteArray()
		_visited.resize(_total)
		var _queue := PackedInt32Array()
		_queue.resize(_total)
		for _y in range(height):
			for _x in range(width):
				var _start := _y * width + _x
				if _visited[_start] != 0 or int(tiles[_y][_x]) != ADVENTURE_MODEL_DEFINE.ROCK:
					continue
				var _cluster: Array = []
				var _head := 0
				var _tail := 0
				var _touchesLand := false
				_visited[_start] = 1
				_queue[_tail] = _start
				_tail += 1
				while _head < _tail:
					var _index := _queue[_head]
					_head += 1
					@warning_ignore("integer_division")
					var _cy := _index / width
					var _cx := _index - _cy * width
					_cluster.append(Vector2i(_cx, _cy))
					for _dy in range(-1, 2):
						for _dx in range(-1, 2):
							if _dx == 0 and _dy == 0:
								continue
							var _nx := _cx + _dx
							var _ny := _cy + _dy
							if _nx < 0 or _ny < 0 or _nx >= width or _ny >= height:
								continue
							var _terrain := int(tiles[_ny][_nx])
							if _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
								var _nindex := _ny * width + _nx
								if _visited[_nindex] == 0:
									_visited[_nindex] = 1
									_queue[_tail] = _nindex
									_tail += 1
							elif _terrain != ADVENTURE_MODEL_DEFINE.WATER:
								_touchesLand = true
				if not _touchesLand:
					for _cell in _cluster:
						tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.WATER
		return
	var _comp: Dictionary = {}
	var _groups: Array = []
	for _y in range(height):
		for _x in range(width):
			var _start := Vector2i(_x, _y)
			if _comp.has(_start) or not Walkable(int(tiles[_y][_x])):
				continue
			var _cells: Array = []
			var _queue: Array = [_start]
			var _head := 0
			_comp[_start] = _groups.size()
			while _head < _queue.size():
				var _cell: Vector2i = _queue[_head]
				_head += 1
				_cells.append(_cell)
				for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var _next: Vector2i = _cell + _dir
					if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
						continue
					if _comp.has(_next) or not Walkable(int(tiles[_next.y][_next.x])):
						continue
					_comp[_next] = _groups.size()
					_queue.append(_next)
			_groups.append(_cells)
	if _groups.size() <= 1:
		return
	var _main := 0
	for _i in range(_groups.size()):
		if (_groups[_i] as Array).size() > (_groups[_main] as Array).size():
			_main = _i
	for _i in range(_groups.size()):
		# 只沉掉 1~7 格的小碎块；成规模的岛屿保留，后面用石桥连起来。
		if _i == _main or (_groups[_i] as Array).size() >= 8:
			continue
		for _cell in _groups[_i]:
			tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.WATER
	# 海上孤岩：整簇 ROCK 都不挨可行走陆地，也沉成水面
	var _visited: Dictionary = {}
	for _y in range(height):
		for _x in range(width):
			var _start := Vector2i(_x, _y)
			if _visited.has(_start) or int(tiles[_y][_x]) != ADVENTURE_MODEL_DEFINE.ROCK:
				continue
			var _cluster: Array = []
			var _queue: Array = [_start]
			var _head := 0
			var _touchesLand := false
			_visited[_start] = true
			while _head < _queue.size():
				var _cell: Vector2i = _queue[_head]
				_head += 1
				_cluster.append(_cell)
				for _dy in range(-1, 2):
					for _dx in range(-1, 2):
						if _dx == 0 and _dy == 0:
							continue
						var _next := _cell + Vector2i(_dx, _dy)
						if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
							continue
						var _terrain := int(tiles[_next.y][_next.x])
						if _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
							if not _visited.has(_next):
								_visited[_next] = true
								_queue.append(_next)
						elif _terrain != ADVENTURE_MODEL_DEFINE.WATER:
							_touchesLand = true
			if not _touchesLand:
				for _cell in _cluster:
					tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.WATER


# 打开mountainpassages .
static func OpenMountainPassages(tiles: Array, width: int, height: int, objects: Array) -> void:
	var _comp: Dictionary = {}
	var _compCells: Array = []
	for _y in range(height):
		for _x in range(width):
			var _start := Vector2i(_x, _y)
			if _comp.has(_start) or not Walkable(int(tiles[_y][_x])):
				continue
			var _cells: Array = []
			var _queue: Array = [_start]
			var _head := 0
			_comp[_start] = _compCells.size()
			while _head < _queue.size():
				var _cell: Vector2i = _queue[_head]
				_head += 1
				_cells.append(_cell)
				for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var _next: Vector2i = _cell + _dir
					if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
						continue
					if _comp.has(_next) or not Walkable(int(tiles[_next.y][_next.x])):
						continue
					_comp[_next] = _compCells.size()
					_queue.append(_next)
			_compCells.append(_cells)
	if _compCells.size() <= 1:
		return
	var _mainId := 0
	for _i in range(_compCells.size()):
		if (_compCells[_i] as Array).size() > (_compCells[_mainId] as Array).size():
			_mainId = _i
	var _total := width * height
	var _dist: Array = []
	_dist.resize(_total)
	_dist.fill(-1)
	var _parent: Array = []
	_parent.resize(_total)
	_parent.fill(-1)
	var _frontier: Array = []
	for _rawCell in _compCells[_mainId]:
		var _cell: Vector2i = _rawCell
		var _index := _cell.y * width + _cell.x
		_dist[_index] = 0
		_parent[_index] = _index
		_frontier.append(_cell)
	var _nextFrontier: Array = []
	var _head := 0
	var _pocketCell: Dictionary = {}
	while true:
		if _head >= _frontier.size():
			if _nextFrontier.is_empty():
				break
			_frontier = _nextFrontier
			_nextFrontier = []
			_head = 0
		var _cell: Vector2i = _frontier[_head]
		_head += 1
		var _index := _cell.y * width + _cell.x
		var _depth := int(_dist[_index])
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var _next: Vector2i = _cell + _dir
			if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
				continue
			var _nindex := _next.y * width + _next.x
			if _dist[_nindex] >= 0:
				continue
			var _terrain := int(tiles[_next.y][_next.x])
			if _terrain == ADVENTURE_MODEL_DEFINE.WATER:
				continue
			var _rock := _terrain == ADVENTURE_MODEL_DEFINE.ROCK
			_dist[_nindex] = _depth + (1 if _rock else 0)
			_parent[_nindex] = _index
			if _rock:
				_nextFrontier.append(_next)
			else:
				_frontier.append(_next)
			if _rock:
				continue
			var _id := int(_comp.get(_next, -1))
			if _id >= 0 and _id != _mainId and not _pocketCell.has(_id):
				_pocketCell[_id] = _next
	if _pocketCell.is_empty():
		return
	var _cleared: Dictionary = {}
	for _id in _pocketCell.keys():
		var _cell: Vector2i = _pocketCell[_id]
		var _guard := 0
		while _guard < 400:
			var _index := _cell.y * width + _cell.x
			if int(_parent[_index]) == _index:
				break
			if int(tiles[_cell.y][_cell.x]) == ADVENTURE_MODEL_DEFINE.ROCK:
				tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.ROAD
				_cleared[_cell] = true
				# 与走廊清理同一条净空规则：路面 ±2 内不许留 ROCK，否则山口两侧
				# 会留着贴路的山脚（测试按 5×5 判定"道路两侧无山体"）。
				for _dy in range(-2, 3):
					for _dx in range(-2, 3):
						var _side := _cell + Vector2i(_dx, _dy)
						if _side.x < 1 or _side.y < 1 or _side.x >= width - 1 or _side.y >= height - 1:
							continue
						if int(tiles[_side.y][_side.x]) == ADVENTURE_MODEL_DEFINE.ROCK:
							tiles[_side.y][_side.x] = ADVENTURE_MODEL_DEFINE.DIRT
							_cleared[_side] = true
			var _pindex := int(_parent[_index])
			@warning_ignore("integer_division")
			_cell = Vector2i(_pindex % width, _pindex / width)
			_guard += 1
	if _cleared.is_empty():
		return
	# 凿开的格上不许再留着山/石立绘：只按锚点删会漏掉"锚点在旁边、立绘盖住凿口"的山，
	# 运行时路面放行就把那格变成山里的可走格。按 footprint 命中删整座。
	var _kept: Array = []
	for _obj in objects:
		if ObjectCoversCleared(_obj, _cleared):
			continue
		_kept.append(_obj)
	objects.clear()
	objects.append_array(_kept)


# 物件coverscleared .
static func ObjectCoversCleared(obj: Dictionary, cleared: Dictionary) -> bool:
	if not (obj is Dictionary):
		return false
	# 城镇是出生/回城锚点：山口凿路/封路清格命中它也不许删，否则 starts 会指向不存在的城。
	if str(obj.get("type", "")) == "town":
		return false
	var _anchor := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	if cleared.has(_anchor):
		return true
	var _type := str(obj.get("type", ""))
	if _type != "mountain" and _type != "rock":
		return false
	var _offsets: Array = MassFootprintOf(_type,
			str(obj.get("variant", "big" if _type == "mountain" else "one")))
	for _rawOff in _offsets:
		if cleared.has(_anchor + (_rawOff as Vector2i)):
			return true
	return false


# 山脊开始 .
static func RidgeStart(tiles: Array, width: int, height: int, rng: RandomNumberGenerator, ends: Array) -> Vector2i:
	if not ends.is_empty() and rng.randf() < 0.15:
		return ends[rng.randi_range(0, ends.size() - 1)]
	return RandomLandCell(tiles, width, height, rng)


# 山脊目标 .
static func RidgeTarget(start: Vector2i, width: int, height: int, rng: RandomNumberGenerator, extent: float) -> Vector2i:
	var _angle := rng.randf() * TAU
	var _distance := maxf(10.0, extent * rng.randf_range(0.12, 0.22))
	var _target := Vector2(start) + Vector2(cos(_angle), sin(_angle)) * _distance
	return Vector2i(clampi(roundi(_target.x), 2, width - 3), clampi(roundi(_target.y), 2, height - 3))


# ridgecanpaint .
static func RidgeCanPaint(tiles: Array, width: int, height: int, cell: Vector2i) -> bool:
	if cell.x < 1 or cell.y < 1 or cell.x >= width - 1 or cell.y >= height - 1:
		return false
	# 山只画在"本格与 3×3 邻域都无水"的格子上：山立绘（big 360×285）比一格宽，
	# 底座必然压到相邻格，邻格是水就成了"山刷到水里"。石头立绘小，不受这条管。
	return DryRing(tiles, width, height, cell)


# 朝目标点蜿蜒前进,主线按正弦摆动，遇水/图边/已画格侧移一格再试，连续受阻就收尾 .
static func WalkRidge(tiles: Array, width: int, height: int, rng: RandomNumberGenerator, result: Array, painted: Dictionary, chainId: int, start: Vector2i, target: Vector2i, depth: int) -> Vector2i:
	var _cursor := Vector2(start)
	var _phase := rng.randf() * TAU
	var _wobble := rng.randf_range(0.35, 0.6)
	var _lastValid := Vector2i(-1, -1)
	var _limit := int(Vector2(target - start).length() * 1.8) + 8
	for _step in range(_limit):
		var _toTarget := Vector2(target) - _cursor
		var _distance := _toTarget.length()
		if _distance < 2.0:
			break
		var _base := _toTarget / maxf(_distance, 0.001)
		var _perp := Vector2(-_base.y, _base.x)
		var _heading := (_base + _perp * sin(float(_step) * 0.14 + _phase) * _wobble).normalized()
		var _cell := Vector2i(roundi(_cursor.x), roundi(_cursor.y))
		if not RidgeCanPaint(tiles, width, height, _cell) or painted.has(_cell):
			_cursor += _perp
			_cell = Vector2i(roundi(_cursor.x), roundi(_cursor.y))
			if not RidgeCanPaint(tiles, width, height, _cell) or painted.has(_cell):
				break
		_lastValid = _cell
		PaintRidgeCell(tiles, result, painted, chainId, _cell, rng)
		if rng.randf() < 0.15:
			var _side := _cell + Vector2i(roundi(_perp.x), roundi(_perp.y))
			if RidgeCanPaint(tiles, width, height, _side) and not painted.has(_side):
				PaintRidgeCell(tiles, result, painted, chainId, _side, rng)
		if depth < 1 and _step > 8 and _step % 24 == 0 and rng.randf() < 0.35:
			var _sideSign := 1.0 if rng.randf() < 0.5 else -1.0
			var _branchEnd := _cursor + _perp * _sideSign * rng.randf_range(15.0, 35.0) + _base * rng.randf_range(5.0, 20.0)
			var _branchCell := Vector2i(clampi(roundi(_branchEnd.x), 2, width - 3), clampi(roundi(_branchEnd.y), 2, height - 3))
			WalkRidge(tiles, width, height, rng, result, painted, chainId, _cell, _branchCell, depth + 1)
		_cursor += _heading
	return _lastValid


# paintridge格 .
static func PaintRidgeCell(tiles: Array, result: Array, painted: Dictionary, chainId: int, cell: Vector2i, rng: RandomNumberGenerator) -> void:
	painted[cell] = true
	var _variant := "big" if rng.randf() < 0.65 else "hill"
	# 把真实 footprint 覆盖的格都标成 ROCK，不只锚点格。
	var _footprint := MassFootprintOf("mountain", _variant)
	for _offset in _footprint:
		var _covered: Vector2i = cell + _offset
		if _covered.x >= 0 and _covered.y >= 0 and _covered.x < tiles[0].size() and _covered.y < tiles.size():
			tiles[_covered.y][_covered.x] = ADVENTURE_MODEL_DEFINE.ROCK
	result.append({
		"id": "mountain_%d" % result.size(),
		"type": "mountain",
		"x": cell.x,
		"y": cell.y,
		"variant": _variant,
		"range": chainId,
	})


# 山脉缝合,山按 8 连通归团 .
static func MergeMountainGroups(tiles: Array, width: int, height: int, result: Array,
		mergeGap: int, keepClear: Dictionary) -> void:
	if mergeGap < 2:
		return
	for _roundIndex in range(RIDGE_MERGE_ROUNDS):
		var _occupied: Dictionary = {}
		var _mountains: Array = []
		for _raw in result:
			if not (_raw is Dictionary):
				continue
			var _obj: Dictionary = _raw
			var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
			_occupied[_cell] = _obj
			if str(_obj.get("type", "")) == "mountain":
				_mountains.append(_cell)
		if _mountains.size() < 2:
			return
		var _groupOf := MountainGroups(_mountains)
		var _fills: Array = []
		var _used: Dictionary = {}
		for _rawCell in _mountains:
			var _cell: Vector2i = _rawCell
			var _path := MergePath(_cell, int(_groupOf[_cell]), _groupOf, _occupied, keepClear,
				tiles, width, height, mergeGap)
			if _path.is_empty():
				continue
			var _blocked := false
			for _index in range(1, _path.size() - 1):
				if _used.has(_path[_index]):
					_blocked = true
					break
			if _blocked:
				continue
			var _source: Dictionary = _occupied[_cell]
			for _index in range(1, _path.size() - 1):
				var _mid: Vector2i = _path[_index]
				_used[_mid] = true
				_fills.append([_mid, str(_source.get("variant", "big")), int(_source.get("range", -1))])
		if _fills.is_empty():
			return
		for _entry in _fills:
			var _cell: Vector2i = _entry[0]
			var _variant: String = str(_entry[1])
			# 缝合补的山也按真实 footprint 占格，不只锚点。
			var _footprint := MassFootprintOf("mountain", _variant)
			# 占地里只要有一格落在净空区（路面 ±2、出生点 ±2、矿洞门前），整块放弃。
			# 山立绘比一格宽：锚点没进净空、脚印边缘却压到路旁，看起来就是山挤在路上；
			# 而走廊清理排在山缝合之前，清完又被这里弄脏，测试会判"道路两侧有山体"。
			var _blockedByClear := false
			for _offset in _footprint:
				if keepClear.has(_cell + (_offset as Vector2i)):
					_blockedByClear = true
					break
			if _blockedByClear:
				continue
			for _offset in _footprint:
				var _covered: Vector2i = _cell + _offset
				if _covered.x >= 0 and _covered.y >= 0 and _covered.x < width and _covered.y < height:
					tiles[_covered.y][_covered.x] = ADVENTURE_MODEL_DEFINE.ROCK
			var _added := {
				"id": "mountain_%d" % result.size(),
				"type": "mountain",
				"x": _cell.x,
				"y": _cell.y,
				"variant": _variant,
			}
			if int(_entry[2]) >= 0:
				_added["range"] = int(_entry[2])
			result.append(_added)


# merge路径 .
static func MergePath(cell: Vector2i, group: int, groupOf: Dictionary, occupied: Dictionary,
		keepClear: Dictionary, tiles: Array, width: int, height: int, mergeGap: int) -> Array:
	var _came: Dictionary = {cell: cell}
	var _depth: Dictionary = {cell: 0}
	var _queue: Array = [cell]
	var _head := 0
	while _head < _queue.size():
		var _current: Vector2i = _queue[_head]
		_head += 1
		var _steps := int(_depth[_current])
		if _steps >= mergeGap:
			continue
		for _dy in range(-1, 2):
			for _dx in range(-1, 2):
				if _dx == 0 and _dy == 0:
					continue
				var _next := _current + Vector2i(_dx, _dy)
				if groupOf.has(_next):
					if int(groupOf[_next]) != group:
						# 目标山不在 BFS 的 came 表里，回溯到当前格再把目标接上
						var _path := PathFrom(_came, cell, _current)
						_path.append(_next)
						return _path
					continue
				if _came.has(_next) or occupied.has(_next) or keepClear.has(_next):
					continue
				if IsPath(int(TerrainAt(tiles, width, height, _next))):
					continue
				if not RidgeCanPaint(tiles, width, height, _next):
					continue
				_came[_next] = _current
				_depth[_next] = _steps + 1
				_queue.append(_next)
	return []


# 路径from .
static func PathFrom(came: Dictionary, cell: Vector2i, target: Vector2i) -> Array:
	var _path: Array = [target]
	var _cursor := target
	while _cursor != cell:
		_cursor = came[_cursor]
		_path.push_front(_cursor)
	return _path


# 山按 8 连通归团,返回 格 -> 团号（团号从 0 起，按落子顺序） .
static func MountainGroups(cells: Array) -> Dictionary:
	var _inSet: Dictionary = {}
	for _raw in cells:
		_inSet[_raw] = true
	var _groupOf: Dictionary = {}
	var _label := 0
	for _raw in cells:
		var _start: Vector2i = _raw
		if _groupOf.has(_start):
			continue
		_groupOf[_start] = _label
		var _queue: Array = [_start]
		var _head := 0
		while _head < _queue.size():
			var _cell: Vector2i = _queue[_head]
			_head += 1
			for _dy in range(-1, 2):
				for _dx in range(-1, 2):
					if _dx == 0 and _dy == 0:
						continue
					var _next := _cell + Vector2i(_dx, _dy)
					if _inSet.has(_next) and not _groupOf.has(_next):
						_groupOf[_next] = _label
						_queue.append(_next)
		_label += 1
	return _groupOf


# 补山不许落在这上面,每一格路的两侧 2 格（"路边不长山"）+ 每个英雄起点 2 格, （清过的开场空地） .
static func RidgeSealKeepClear(tiles: Array, width: int, height: int, starts: Array,
		objects: Array = [], shapes: Dictionary = {}) -> Dictionary:
	var _keep: Dictionary = {}
	for _y in range(height):
		var _row: Array = tiles[_y]
		for _x in range(width):
			if not IsPath(int(_row[_x])):
				continue
			for _dy in range(-2, 3):
				for _dx in range(-2, 3):
					var _cell := Vector2i(_x + _dx, _y + _dy)
					if _cell.x >= 0 and _cell.y >= 0 and _cell.x < width and _cell.y < height:
						_keep[_cell] = true
	for _rawStart in starts:
		if not (_rawStart is Dictionary):
			continue
		var _hero: Dictionary = (_rawStart as Dictionary).get("hero", {})
		var _cx := int(_hero.get("x", -1))
		var _cy := int(_hero.get("y", -1))
		if _cx < 0 or _cy < 0:
			continue
		for _dy in range(-2, 3):
			for _dx in range(-2, 3):
				_keep[Vector2i(_cx + _dx, _cy + _dy)] = true
	# 矿洞净空：矿位本格和门前五格不许被后补的山压住。按反向占地算——
	# 想保护格 P，就不能在 P - offset 落山（offset 取两种山的 footprint）。
	var _protected: Dictionary = {}
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _objCell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		# 所有手画形状的整块占地（红格+蓝格+交互点）都保护：缝合补山不许盖到蓝格上，
		# 否则运行时蓝格最后放行，又会把补上的山开出洞。
		# 山/石只保护蓝格：场景物体表给山石画了红格之后，若连红格也算保护，
		# 每座山周围一圈都成了净空，缝合就永远补不进去（11-05 断档）。红格本来就是山自己，
		# 补到它旁边不算被占；蓝格是他手画的山口，必须留着。
		var _objType := str(_obj.get("type", ""))
		if not shapes.is_empty():
			if _objType == "mountain" or _objType == "rock":
				var _massKey := INTERACT_SHAPES.KeyOf(_obj)
				for _rawOff in PassageOffsets(_massKey, shapes):
					_protected[_objCell + (_rawOff as Vector2i)] = true
			else:
				var _key := INTERACT_SHAPES.KeyOf(_obj)
				for _rawOff in AllShapeOffsets(_key, shapes):
					_protected[_objCell + (_rawOff as Vector2i)] = true
		if _objType != "mine":
			continue
		_protected[_objCell] = true
		for _offset in MINE_FRONT_OFFSETS:
			_protected[_objCell + _offset] = true
	for _rawCell in _protected.keys():
		var _cell: Vector2i = _rawCell
		for _rawVariant in ["big", "hill"]:
			var _variant := str(_rawVariant)
			for _offset in MassFootprintOf("mountain", _variant):
				_keep[_cell - _offset] = true
	return _keep


# randomprop格 .
static func RandomPropCell(tiles: Array, land: Array, occupied: Dictionary, rng: RandomNumberGenerator, dryMargin: int = 0, pathMargin: int = 0, reservedBlocked: Dictionary = {}, reservedWalk: Dictionary = {}, shapeKey: String = "", shapes: Dictionary = {}, blocks := true) -> Vector2i:
	if land.is_empty():
		return Vector2i(-1, -1)
	var _mapH := tiles.size()
	var _mapW := (tiles[0] as Array).size() if _mapH > 0 else 0
	for _attempt in range(220):
		var _cell: Vector2i = land[rng.randi_range(0, land.size() - 1)]
		if occupied.has(_cell) or reservedBlocked.has(_cell):
			continue
		var _terrain := int(tiles[_cell.y][_cell.x])
		if IsPath(_terrain) or _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
			continue
		if dryMargin > 0 and not DryAround(tiles, _mapW, _mapH, _cell, dryMargin):
			continue
		if pathMargin > 0 and not PathClearBehind(tiles, _mapW, _mapH, _cell, pathMargin):
			continue
		# 物件自己画的整块占地也要能落：不许压到别人的障碍/通道，也不许压水。
		if not ShapeFits(tiles, _mapW, _mapH, occupied, reservedBlocked, reservedWalk, _cell, shapeKey, shapes, blocks):
			continue
		return _cell
	return Vector2i(-1, -1)


# carveprops .
static func CarveProps(tiles: Array, land: Array, objects: Array, occupied: Dictionary, rng: RandomNumberGenerator, multiplier: int = 1, reservedBlocked: Dictionary = {}, reservedWalk: Dictionary = {}, shapes: Dictionary = {}) -> void:
	for _def in ADVENTURE_MODEL_DEFINE.PROPS:
		var _key := str(_def.get("key", ""))
		var _shapeKey := "prop:%s" % _key
		var _blocks := bool(_def.get("block", false))
		var _dryMargin := ArtGap(2) if ADVENTURE_MODEL_DEFINE.CITY_BUILDINGS.has(_key) and not ADVENTURE_MODEL_DEFINE.WATER_BUILDING_KEYS.has(_key) else 0
		# 建筑占地整块保封（压在路面上也封），挨着路就把路咬断，落点要离路一个占地进深。
		var _pathMargin := ArtGap(4) if ADVENTURE_MODEL_DEFINE.CITY_BUILDINGS.has(_key) else 0
		var _count := int(_def.get("count", 1)) * multiplier
		for _i in range(_count):
			var _cell := RandomPropCell(tiles, land, occupied, rng, _dryMargin, _pathMargin, reservedBlocked, reservedWalk, _shapeKey, shapes, _blocks)
			if _cell.x < 0:
				continue
			var _obj := {
				"id": "prop_%d" % objects.size(),
				"type": "prop",
				"x": _cell.x,
				"y": _cell.y,
				"variant": str(_def.get("key", "")),
				"name": str(_def.get("name", "景物")),
				"block": bool(_def.get("block", false)),
			}
			objects.append(_obj)
			occupied[_cell] = _obj["id"]
			ReserveShapeCells(reservedBlocked, reservedWalk, _cell, _shapeKey, str(_obj["id"]), shapes, _blocks)


# 水中礁石,落在开阔水面上的石头景物，世界场景会在它脚下画一圈白色水线 .
static func CarveWaterRocks(tiles: Array, width: int, height: int, objects: Array, occupied: Dictionary, rng: RandomNumberGenerator) -> void:
	var _count := clampi(int(round(float(width * height) / 600.0)), 4, 40)
	var _placed := 0
	var _attempts := 0
	while _placed < _count and _attempts < _count * 80:
		_attempts += 1
		var _cell := Vector2i(rng.randi_range(1, width - 2), rng.randi_range(1, height - 2))
		if int(tiles[_cell.y][_cell.x]) != ADVENTURE_MODEL_DEFINE.WATER or occupied.has(_cell):
			continue
		var _waterNeighbors := 0
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var _next: Vector2i = _cell + _dir
			if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
				continue
			if int(tiles[_next.y][_next.x]) == ADVENTURE_MODEL_DEFINE.WATER:
				_waterNeighbors += 1
		if _waterNeighbors < 2:
			continue
		var _key: String = ADVENTURE_MODEL_DEFINE.WATER_ROCKS[rng.randi_range(0, ADVENTURE_MODEL_DEFINE.WATER_ROCKS.size() - 1)]
		var _obj := {
			"id": "prop_%d" % objects.size(),
			"type": "prop",
			"x": _cell.x,
			"y": _cell.y,
			"variant": _key,
			"name": str(ADVENTURE_MODEL_DEFINE.WATER_ROCK_NAMES.get(_key, "礁石")),
			"block": false,
			"reef": true,
		}
		objects.append(_obj)
		occupied[_cell] = _obj["id"]
		_placed += 1


## 可行走连通块标注（int 索引版，C 团生成降耗）：行序扫起点、4 邻 BFS，起扫次序与
## 入队规则和各处旧 Vector2i 字典版完全一致，只是把哈希表换成 PackedInt32Array。
## 返回 {"label": 格→组号（-1=不可走）, "groups": 每组陆格数组（出队序）}。
## 供 >256² 分档的 component/sink/pockets/connect 复用；≤256 仍走各自原实现。
@warning_ignore("integer_division")
# 标签walkable .
static func LabelWalkable(tiles: Array, width: int, height: int) -> Dictionary:
	var _total := width * height
	var _label := PackedInt32Array()
	_label.resize(_total)
	_label.fill(-1)
	var _groups: Array = []
	var _queue := PackedInt32Array()
	_queue.resize(_total)
	for _y in range(height):
		var _row: Array = tiles[_y]
		for _x in range(width):
			var _start := _y * width + _x
			if _label[_start] >= 0 or not Walkable(int(_row[_x])):
				continue
			var _cells: Array = []
			var _gid := _groups.size()
			_label[_start] = _gid
			var _head := 0
			var _tail := 0
			_queue[_tail] = _start
			_tail += 1
			while _head < _tail:
				var _index := _queue[_head]
				_head += 1
				@warning_ignore("integer_division")
				var _cy := _index / width
				var _cx := _index - _cy * width
				_cells.append(Vector2i(_cx, _cy))
				for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var _nx: int = _cx + (_dir as Vector2i).x
					var _ny: int = _cy + (_dir as Vector2i).y
					if _nx < 0 or _ny < 0 or _nx >= width or _ny >= height:
						continue
					var _nindex := _ny * width + _nx
					if _label[_nindex] >= 0:
						continue
					if not Walkable(int(tiles[_ny][_nx])):
						continue
					_label[_nindex] = _gid
					_queue[_tail] = _nindex
					_tail += 1
			_groups.append(_cells)
	return {"label": _label, "groups": _groups}


# largestcomponent .
static func LargestComponent(tiles: Array, width: int, height: int, fast: bool = false) -> Array:
	if fast:
		# >256² 分档：连通块标注换 int 索引版，返回的陆格数组与字典版逐格同序。
		var _labeled := LabelWalkable(tiles, width, height)
		var _best: Array = []
		for _group in _labeled["groups"]:
			if (_group as Array).size() > _best.size():
				_best = _group
		return _best
	var _visited: Dictionary = {}
	var _best: Array = []
	for _y in range(height):
		for _x in range(width):
			var _start := Vector2i(_x, _y)
			if _visited.has(_start) or not Walkable(int(tiles[_y][_x])):
				continue
			var _component: Array = []
			var _queue: Array = [_start]
			_visited[_start] = true
			var _head := 0
			while _head < _queue.size():
				var _cell: Vector2i = _queue[_head]
				_head += 1
				_component.append(_cell)
				for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var _next: Vector2i = _cell + _dir
					if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
						continue
					if _visited.has(_next) or not Walkable(int(tiles[_next.y][_next.x])):
						continue
					_visited[_next] = true
					_queue.append(_next)
			if _component.size() > _best.size():
				_best = _component
	return _best


# pick区域seeds .
static func PickZoneSeeds(land: Array, count: int, rng: RandomNumberGenerator) -> Array:
	var _seeds: Array = []
	if land.is_empty():
		return _seeds
	@warning_ignore("integer_division")
	var _target := mini(count, maxi(1, land.size() / 40))
	_seeds.append(land[rng.randi_range(0, land.size() - 1)])
	while _seeds.size() < _target:
		var _bestCell := Vector2i(-1, -1)
		var _bestDistance := -1
		for _attempt in range(mini(160, land.size())):
			var _candidate: Vector2i = land[rng.randi_range(0, land.size() - 1)]
			var _nearest := 9999
			for _seedCell in _seeds:
				_nearest = mini(_nearest, Chebyshev(_candidate, _seedCell))
			if _nearest > _bestDistance:
				_bestDistance = _nearest
				_bestCell = _candidate
		if _bestCell.x < 0 or _bestDistance <= 3:
			break
		_seeds.append(_bestCell)
	return _seeds


# 区域地图 .
static func ZoneMap(land: Array, seeds: Array) -> Dictionary:
	var _result: Dictionary = {}
	for _cell in land:
		var _best := 0
		var _bestDistance := 999999
		for _i in range(seeds.size()):
			var _dx: int = _cell.x - (seeds[_i] as Vector2i).x
			var _dy: int = _cell.y - (seeds[_i] as Vector2i).y
			var _distance := _dx * _dx + _dy * _dy
			if _distance < _bestDistance:
				_bestDistance = _distance
				_best = _i
		_result[_cell] = _best
	return _result


# ------------------------------------------------------------------ 物件

# shapeoffsets .
static func ShapeOffsets(key: String, shapes: Dictionary) -> Array:
	if shapes.is_empty() or key.is_empty():
		return []
	return INTERACT_SHAPES.FootprintOf(INTERACT_SHAPES.ShapeOf(shapes, key))


# 受阻offsets .
static func BlockedOffsets(key: String, shapes: Dictionary) -> Array:
	if shapes.is_empty() or key.is_empty():
		return []
	return INTERACT_SHAPES.BlockedOf(INTERACT_SHAPES.ShapeOf(shapes, key))


# 可走偏移,通道 + 交互点/点击点 .
static func PassageOffsets(key: String, shapes: Dictionary) -> Array:
	if shapes.is_empty() or key.is_empty():
		return []
	var _shape := INTERACT_SHAPES.ShapeOf(shapes, key)
	var _offsets: Array = INTERACT_SHAPES.PassageOf(_shape)
	var _blockedSet: Dictionary = {}
	for _rawOwn in INTERACT_SHAPES.BlockedOf(_shape):
		_blockedSet[_rawOwn] = true
	for _rawPoint in [INTERACT_SHAPES.PointOf(_shape), INTERACT_SHAPES.ClickPointOf(_shape)]:
		if _rawPoint is Vector2:
			var _pointCell: Vector2i = INTERACT_SHAPES.PointCell(_rawPoint)
			if _blockedSet.has(_pointCell) or _offsets.has(_pointCell):
				continue
			_offsets.append(_pointCell)
	return _offsets


# 物件的整个画格范围,手画障碍 + 手画通道 + 交互点/点击点 .
static func AllShapeOffsets(key: String, shapes: Dictionary) -> Array:
	var _out: Array = ShapeOffsets(key, shapes)
	for _raw in PassageOffsets(key, shapes):
		if not _out.has(_raw):
			_out.append(_raw)
	return _out


# 这个物件的整块占地能不能落,在界内,不是水,没被已占格/预约格压住 .
static func ShapeFits(tiles: Array, width: int, height: int, occupied: Dictionary,
		reservedBlocked: Dictionary, reservedWalk: Dictionary, cell: Vector2i,
		key: String, shapes: Dictionary, blocks := true) -> bool:
	var _offsets: Array = ShapeOffsets(key, shapes)
	if _offsets.is_empty():
		# 没画红/蓝格但画了交互点的物件（树/资源）：交互点格也是蓝格，照样不许压山。
		if not RockCover.is_empty():
			for _raw in AllShapeOffsets(key, shapes):
				if RockCover.has(cell + (_raw as Vector2i)):
					return false
		# 没画形状的封路物件（树/山/石）锚点就是它的占地，同样不许进可走圈。
		return not blocks or not (occupied.has(cell) or reservedBlocked.has(cell) or reservedWalk.has(cell))
	for _raw in AllShapeOffsets(key, shapes):
		var _at: Vector2i = cell + (_raw as Vector2i)
		if _at.x < 0 or _at.y < 0 or _at.x >= width or _at.y >= height:
			return false
		if int(tiles[_at.y][_at.x]) == ADVENTURE_MODEL_DEFINE.WATER:
			return false
		if occupied.has(_at) or reservedBlocked.has(_at):
			return false
		if blocks and reservedWalk.has(_at):
			return false
		# 整块占地（红格+蓝格+交互点）不许压山/石立绘：山石的 footprint 只有锚点在
		# occupied 里，光靠上面那圈检查会漏掉立绘画到的其余格。
		if not RockCover.is_empty() and RockCover.has(_at):
			return false
	return true


# 障碍格/可走格分别登记,障碍格谁都别刷 .
static func ReserveShapeCells(reservedBlocked: Dictionary, reservedWalk: Dictionary,
		cell: Vector2i, key: String, id: String, shapes: Dictionary, blocks := true) -> void:
	var _shape := INTERACT_SHAPES.ShapeOf(shapes, key)
	var _blockedOffsets: Array = INTERACT_SHAPES.BlockedOf(_shape)
	# 蓝格 = 通道 + 交互点/点击点；三者在运行时都会最后放行，登记成一整套可走区。
	var _walkOffsets: Array = PassageOffsets(key, shapes)
	for _raw in _walkOffsets:
		var _at: Vector2i = cell + (_raw as Vector2i)
		if not reservedWalk.has(_at):
			reservedWalk[_at] = id
	if not blocks:
		return
	for _raw in _blockedOffsets:
		var _at: Vector2i = cell + (_raw as Vector2i)
		if not reservedBlocked.has(_at):
			reservedBlocked[_at] = id
	if _blockedOffsets.is_empty() and _walkOffsets.is_empty() and not reservedBlocked.has(cell):
		reservedBlocked[cell] = id


# nearestshapefit .
static func NearestShapeFit(tiles: Array, width: int, height: int, occupied: Dictionary,
		reservedBlocked: Dictionary, reservedWalk: Dictionary, center: Vector2i,
		key: String, shapes: Dictionary, maxRing := 12) -> Vector2i:
	for _ring in range(1, maxRing + 1):
		for _dy in range(-_ring, _ring + 1):
			for _dx in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _cand := center + Vector2i(_dx, _dy)
				if ShapeFits(tiles, width, height, occupied, reservedBlocked, reservedWalk,
						_cand, key, shapes):
					return _cand
	return Vector2i(-1, -1)


# placetown .
static func PlaceTown(tiles: Array, width: int, height: int, zoneCells: Dictionary, objects: Array, occupied: Dictionary, zoneIndex: int, owner: String, zoneSeeds: Array, rng: RandomNumberGenerator, forceAtSeed: bool, zoneBuckets: Dictionary = {}, zoneCellPos: Dictionary = {}, reservedBlocked: Dictionary = {}, reservedWalk: Dictionary = {}, shapes: Dictionary = {}) -> Dictionary:
	var _cell := Vector2i(-1, -1)
	# 蓝城/金城各用各的占地与入口；旧表只有 "town" 时继续共用。
	var _townKey := INTERACT_SHAPES.TownKeyForOwner(owner)
	if not INTERACT_SHAPES.HasShape(shapes, _townKey) and INTERACT_SHAPES.HasShape(shapes, "town"):
		_townKey = "town"
	if forceAtSeed and zoneIndex < zoneSeeds.size():
		_cell = zoneSeeds[zoneIndex]
		# 出生城按种子定区，但整块红+蓝必须落在干燥陆地：种子压水时在附近找一格。
		if not ShapeFits(tiles, width, height, occupied, reservedBlocked, reservedWalk,
				_cell, _townKey, shapes):
			_cell = NearestShapeFit(tiles, width, height, occupied, reservedBlocked,
				reservedWalk, _cell, _townKey, shapes)
	if _cell.x < 0:
		# 城堡整块占地放不下就换一格再抽，别因为一条边挨水就整座中立城消失。
		for _attempt in range(8):
			_cell = RandomZoneCell(zoneCells, zoneIndex, zoneSeeds, rng, occupied, zoneBuckets, zoneCellPos)
			if _cell.x < 0 or ShapeFits(tiles, width, height, occupied, reservedBlocked, reservedWalk, _cell, _townKey, shapes):
				break
			_cell = Vector2i(-1, -1)
	if _cell.x < 0:
		return {}
	var _obj := {
		"id": "town_%d" % objects.size(),
		"type": "town",
		"x": _cell.x,
		"y": _cell.y,
		"zone": zoneIndex,
		"owner": owner,
		"name": str(ADVENTURE_MODEL_DEFINE.OWNER_NAMES.get(owner, "城堡")) + "城堡",
	}
	objects.append(_obj)
	occupied[_cell] = _obj["id"]
	# 城堡的整块占地先预约：后面刷的树/资源/矿洞都不会压进来。
	ReserveShapeCells(reservedBlocked, reservedWalk, _cell, _townKey, str(_obj["id"]), shapes)
	var _layout := BuildTownCluster(tiles, width, height, objects, occupied, _cell, rng, reservedBlocked, reservedWalk, shapes)
	_obj["cluster"] = _layout["buildings"]
	_obj["gate"] = _layout["gate"]
	_obj["clusterExpected"] = int(_layout.get("expected", 0))
	return _obj


# 城市 = 一组建筑,城镇主楼 + 3~4 栋配楼，南侧一座牌坊大门,门旁两盏石灯,门附近一座石龛 .
static func BuildTownCluster(tiles: Array, width: int, height: int, objects: Array, occupied: Dictionary, center: Vector2i, rng: RandomNumberGenerator, reservedShapesBlocked: Dictionary = {}, reservedShapesWalk: Dictionary = {}, shapes: Dictionary = {}) -> Dictionary:
	var _spaced: Array = [center]
	var _reserved: Dictionary = {}
	var _gate := ClusterCell(tiles, width, height, center, occupied, rng, ArtGap(2), ArtGap(3), true, _spaced, -1, {}, "", shapes, "prop:paifang", reservedShapesBlocked, reservedShapesWalk)
	if _gate.x < 0:
		_gate = ClusterCell(tiles, width, height, center, occupied, rng, ArtGap(2), ArtGap(4), true, _spaced, -1, {}, "", shapes, "prop:paifang", reservedShapesBlocked, reservedShapesWalk)
	if _gate.x < 0:
		_gate = ClusterCell(tiles, width, height, center, occupied, rng, ArtGap(4), ArtGap(12), true, _spaced, -1, {}, "", shapes, "prop:paifang", reservedShapesBlocked, reservedShapesWalk)
	if _gate.x < 0:
		_gate = ClusterCell(tiles, width, height, center, occupied, rng, ArtGap(2), ArtGap(12), false, _spaced, -1, {}, "", shapes, "prop:paifang", reservedShapesBlocked, reservedShapesWalk)
	if _gate.x < 0:
		_gate = ClusterCell(tiles, width, height, center, occupied, rng, 1, 20, false, [], -1, {}, "", shapes, "prop:paifang", reservedShapesBlocked, reservedShapesWalk)
	if _gate.x >= 0:
		AddClusterProp(objects, occupied, _gate, "paifang", "gate", reservedShapesBlocked, reservedShapesWalk, shapes)
		_spaced.append(_gate)
		# 城中心↔大门的走廊必须一直空着：配楼一落在走廊上，碎石路要么从房子里穿过去，
		# 要么绕不开、直接断在门口（用户 11-04：门被堵住、出不了村）。两种 L 形都预留。
		for _rawCell in LCorridor(center, _gate, 0) + LCorridor(center, _gate, 1):
			var _corridorCell: Vector2i = _rawCell
			_reserved[_corridorCell] = true
		var _lanternSpots: Array = [_gate]
		for _i in range(2):
			var _lanternCell := ClusterCell(tiles, width, height, _gate, occupied, rng,
				ArtGap(1), ArtGap(12), false, _lanternSpots, 0, _reserved,
				"", shapes, "prop:lantern", reservedShapesBlocked, reservedShapesWalk)
			if _lanternCell.x < 0:
				_lanternCell = ClusterCell(tiles, width, height, _gate, occupied, rng, 1, 20, false, [], -1, _reserved, "", shapes, "prop:lantern", reservedShapesBlocked, reservedShapesWalk)
			if _lanternCell.x < 0:
				break
			AddClusterProp(objects, occupied, _lanternCell, "lantern", "lantern", reservedShapesBlocked, reservedShapesWalk, shapes)
			_lanternSpots.append(_lanternCell)
		var _shrineCell := ClusterCell(tiles, width, height, _gate, occupied, rng, ArtGap(1), ArtGap(12), false, _lanternSpots, 0, _reserved, "", shapes, "prop:shrine", reservedShapesBlocked, reservedShapesWalk)
		if _shrineCell.x < 0:
			_shrineCell = ClusterCell(tiles, width, height, _gate, occupied, rng, 1, 20, false, [], -1, _reserved, "", shapes, "prop:shrine", reservedShapesBlocked, reservedShapesWalk)
		if _shrineCell.x >= 0:
			AddClusterProp(objects, occupied, _shrineCell, "shrine", "shrine", reservedShapesBlocked, reservedShapesWalk, shapes)
	var _buildings: Array = []
	var _keys := ADVENTURE_MODEL_DEFINE.CITY_BUILDINGS.duplicate()
	for _i in range(_keys.size() - 1, 0, -1):
		var _j := rng.randi_range(0, _i)
		var _tmp: String = _keys[_i]
		_keys[_i] = _keys[_j]
		_keys[_j] = _tmp
	var _count := rng.randi_range(4, 6)
	for _i in range(_count):
		var _pick := str(_keys[_i % _keys.size()])
		var _cell := ClusterCell(tiles, width, height, center, occupied, rng, ArtGap(3), ArtGap(12), false, _spaced, -1, _reserved, _pick, shapes, "", reservedShapesBlocked, reservedShapesWalk)
		if _cell.x < 0:
			_cell = ClusterCell(tiles, width, height, center, occupied, rng, ArtGap(3), ArtGap(12), false, _spaced, ArtGap(1), _reserved, _pick, shapes, "", reservedShapesBlocked, reservedShapesWalk)
		if _cell.x < 0:
			# 小图/水边实在放不下时，退一步允许留 1 格缝（走廊仍然不许占）
			_cell = ClusterCell(tiles, width, height, center, occupied, rng, ArtGap(1), ArtGap(12), false, [center], ArtGap(1), _reserved, _pick, shapes, "", reservedShapesBlocked, reservedShapesWalk)
		if _cell.x < 0:
			# 数量不能少：最后只放宽"建筑间距"，红/蓝数据约束仍然不放宽。
			_cell = ClusterCell(tiles, width, height, center, occupied, rng, 1, 20, false, [], -1, _reserved, _pick, shapes, "", reservedShapesBlocked, reservedShapesWalk)
		if _cell.x < 0:
			continue
		AddClusterProp(objects, occupied, _cell, _pick, "building", reservedShapesBlocked, reservedShapesWalk, shapes)
		_buildings.append(_cell)
		_spaced.append(_cell)
	return {"buildings": _buildings, "gate": _gate, "expected": _count}


# lcorridor .
static func LCorridor(a: Vector2i, b: Vector2i, order: int) -> Array:
	var _cells: Array = []
	var _cursor := a
	if order == 1:
		while _cursor.y != b.y:
			_cursor.y += signi(b.y - _cursor.y)
			_cells.append(_cursor)
		while _cursor.x != b.x:
			_cursor.x += signi(b.x - _cursor.x)
			_cells.append(_cursor)
		return _cells
	while _cursor.x != b.x:
		_cursor.x += signi(b.x - _cursor.x)
		_cells.append(_cursor)
	while _cursor.y != b.y:
		_cursor.y += signi(b.y - _cursor.y)
		_cells.append(_cursor)
	return _cells


# 从中心逐圈向外找最近的有效点,圈内顺序随机，但绝不跳过更近的圈 .
static func ClusterCell(tiles: Array, width: int, height: int, center: Vector2i, occupied: Dictionary, rng: RandomNumberGenerator, minRadius: int, maxRadius: int, southOnly: bool, spaced: Array, gap: int = -1, reserved: Dictionary = {}, key: String = "", shapes: Dictionary = {}, shapeKey: String = "", reservedBlocked: Dictionary = {}, reservedWalk: Dictionary = {}) -> Vector2i:
	for _radius in range(minRadius, maxRadius + 1):
		var _ring: Array = []
		for _dy in range(-_radius, _radius + 1):
			for _dx in range(-_radius, _radius + 1):
				if maxi(absi(_dx), absi(_dy)) != _radius:
					continue
				var _offset := Vector2i(_dx, _dy)
				if southOnly and _offset.x + _offset.y <= 0:
					continue
				_ring.append(_offset)
		for _i in range(_ring.size() - 1, 0, -1):
			var _j := rng.randi_range(0, _i)
			var _tmp: Vector2i = _ring[_i]
			_ring[_i] = _ring[_j]
			_ring[_j] = _tmp
		for _rawOff in _ring:
			var _cell := center + (_rawOff as Vector2i)
			if ClusterOk(tiles, width, height, _cell, occupied, center, spaced, gap, reserved, key, shapes, shapeKey, reservedBlocked, reservedWalk):
				return _cell
	return Vector2i(-1, -1)


# clusterok .
static func ClusterOk(tiles: Array, width: int, height: int, cell: Vector2i, occupied: Dictionary, center: Vector2i, spaced: Array, gap: int = -1, reserved: Dictionary = {}, key: String = "", shapes: Dictionary = {}, shapeKey: String = "", reservedBlocked: Dictionary = {}, reservedWalk: Dictionary = {}) -> bool:
	# gap 缺省 -1 = 按立绘系数取的建筑缝；显式传 0/1 的（石灯贴门、放不下时退一档）照传的算。
	# 缝的基数 3：两栋建筑的占地（墙身带最远探到身后 3 格多）叠在一起会把城里连成一片红。
	if gap < 0:
		gap = ArtGap(3)
	if reserved.has(cell):
		return false
	if cell.x < 1 or cell.y < 1 or cell.x >= width - 1 or cell.y >= height - 1:
		return false
	if cell == center or occupied.has(cell):
		return false
	for _rawOther in spaced:
		var _other: Vector2i = _rawOther
		if _other == cell:
			continue
		if maxi(absi(_other.x - cell.x), absi(_other.y - cell.y)) <= gap:
			return false
	var _terrain := int(tiles[cell.y][cell.x])
	if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.ROCK or IsPath(_terrain):
		return false
	# 城镇建筑也不许贴着水，立绘会压到水面上。
	if not DryAround(tiles, width, height, cell, ArtGap(2)):
		return false
	# 建筑占地（含压在路面上的格）整块保封，一挨着路就把路咬断几格，
	# 所以落点的"身后那一片"必须没有路面：占地只朝画面左后方铺（实测最远 (-4,-5)），
	# 净空就按那一片量。牌坊（key 为空）是门本身，不适用。
	if key != "" and not PathClearBehind(tiles, width, height, cell, ArtGap(4)):
		return false
	# 候选自己的整块占地也要避水：蓝圈压到水面上，运行时那格永远不可走。
	var _probeKey := shapeKey
	if _probeKey.is_empty() and not key.is_empty():
		_probeKey = "prop:%s" % key
	# 整块占地（红格+蓝格+交互点）不许压山/石立绘：蓝格放置成功后会变成可走，
	# 压在山体 footprint 上等于把山开出洞；山石只有锚点在 occupied 里，这里按 cover 查。
	if not RockCover.is_empty():
		for _rawOff in AllShapeOffsets(_probeKey, shapes):
			if RockCover.has(cell + (_rawOff as Vector2i)):
				return false
	for _rawOff in ShapeOffsets(_probeKey, shapes):
		var _at: Vector2i = cell + (_rawOff as Vector2i)
		if _at.x < 0 or _at.y < 0 or _at.x >= width or _at.y >= height:
			return false
		if int(tiles[_at.y][_at.x]) == ADVENTURE_MODEL_DEFINE.WATER:
			return false
	# 红格不许压进别人蓝格；蓝格也不许压进别人红格。蓝蓝/红红重叠不影响行走。
	for _rawOff in BlockedOffsets(_probeKey, shapes):
		var _blockedAt: Vector2i = cell + (_rawOff as Vector2i)
		if reservedWalk.has(_blockedAt):
			return false
	for _rawOff in PassageOffsets(_probeKey, shapes):
		var _walkAt: Vector2i = cell + (_rawOff as Vector2i)
		if reservedBlocked.has(_walkAt):
			return false
	return true


# 路径clearbehind .
static func PathClearBehind(tiles: Array, width: int, height: int, cell: Vector2i, extent: int) -> bool:
	for _dy in range(-extent, 1):
		for _dx in range(-extent, 1):
			var _at := cell + Vector2i(_dx, _dy)
			if _at.x < 0 or _at.y < 0 or _at.x >= width or _at.y >= height:
				continue
			if IsPath(int(tiles[_at.y][_at.x])):
				return false
	return true


# addclusterprop .
static func AddClusterProp(objects: Array, occupied: Dictionary, cell: Vector2i, key: String, tag: String,
		reservedBlocked: Dictionary = {}, reservedWalk: Dictionary = {}, shapes: Dictionary = {}) -> void:
	var _obj := {
		"id": "prop_%d" % objects.size(),
		"type": "prop",
		"x": cell.x,
		"y": cell.y,
		"variant": key,
		"name": str(ADVENTURE_MODEL_DEFINE.CITY_BUILDING_NAMES.get(key, "建筑")),
		"block": true,
		"city": tag,
	}
	objects.append(_obj)
	occupied[cell] = _obj["id"]
	# 配楼/门/石灯/石龛自己画的整块占地也预约：后面刷的树/资源/矿洞不会压进来。
	ReserveShapeCells(reservedBlocked, reservedWalk, cell, "prop:%s" % key, str(_obj["id"]), shapes)


# ---------------------------------------------------------------- 组（整体刷出的小群落）

# jsonrows .
static func JsonRows(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return _parsed if _parsed is Array else []


# load组 .
static func LoadGroups() -> Array:
	return JsonRows(GROUPS_PATH)


# 本地extentside .
static func LocalExtentSide(x: int, y: int, key: String, shapes: Dictionary) -> int:
	var _hi := Vector2i.ZERO
	var _lo := Vector2i.ZERO
	for _raw in ShapeOffsets(key, shapes):
		var _off: Vector2i = _raw
		_hi.x = maxi(_hi.x, _off.x)
		_hi.y = maxi(_hi.y, _off.y)
		_lo.x = mini(_lo.x, _off.x)
		_lo.y = mini(_lo.y, _off.y)
	return maxi(maxi(x + _hi.x + 1, x - _lo.x), maxi(y + _hi.y + 1, y - _lo.y))


# 常量: 村落townmargin .
const SETTLEMENT_TOWN_MARGIN := 3


# 组is村落 .
static func GroupIsSettlement(def: Dictionary) -> bool:
	return GroupMajorBuildingCount(def) >= 3


# 村庄禁区（生成期与运行期同口径）,已落组的村庄组盒 + 城镇中心簇外扩 3 格 .
static func SettlementRects(map: Dictionary, groups: Array, shapes: Dictionary = {}) -> Array:
	var _rects: Array = []
	var _defs := {}
	for _raw in groups:
		if _raw is Dictionary:
			_defs[str((_raw as Dictionary).get("id", ""))] = _raw
	var _anchors := {}
	for _raw in (map.get("objects", []) as Array):
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _gid := str(_obj.get("group", ""))
		if _gid.is_empty() or _anchors.has(_gid):
			continue
		var _anchor := CellOfAny(_obj.get("groupAnchor", null))
		if _anchor.x >= 0:
			_anchors[_gid] = _anchor
	for _gid in _anchors.keys():
		var _def: Variant = _defs.get(_gid, null)
		if not (_def is Dictionary) or not GroupIsSettlement(_def):
			continue
		var _box := Rect2i(_anchors[_gid], GroupBoxSize(_def, shapes))
		_rects.append(_box.grow(SETTLEMENT_TOWN_MARGIN))
	for _raw in (map.get("objects", []) as Array):
		if not (_raw is Dictionary):
			continue
		var _town: Dictionary = _raw
		if str(_town.get("type", "")) != "town":
			continue
		var _cell := Vector2i(int(_town.get("x", -1)), int(_town.get("y", -1)))
		if _cell.x < 0:
			continue
		var _minCell := _cell
		var _maxCell := _cell
		var _cluster: Variant = _town.get("cluster", [])
		if _cluster is Array:
			for _rawCell in (_cluster as Array):
				var _c := CellOfAny(_rawCell)
				if _c.x >= 0:
					_minCell.x = mini(_minCell.x, _c.x)
					_minCell.y = mini(_minCell.y, _c.y)
					_maxCell.x = maxi(_maxCell.x, _c.x)
					_maxCell.y = maxi(_maxCell.y, _c.y)
		var _gate := CellOfAny(_town.get("gate", null))
		if _gate.x >= 0:
			_minCell.x = mini(_minCell.x, _gate.x)
			_minCell.y = mini(_minCell.y, _gate.y)
			_maxCell.x = maxi(_maxCell.x, _gate.x)
			_maxCell.y = maxi(_maxCell.y, _gate.y)
		_rects.append(Rect2i(
			Vector2i(_minCell.x - SETTLEMENT_TOWN_MARGIN, _minCell.y - SETTLEMENT_TOWN_MARGIN),
			Vector2i(_maxCell.x - _minCell.x + 1 + SETTLEMENT_TOWN_MARGIN * 2,
				_maxCell.y - _minCell.y + 1 + SETTLEMENT_TOWN_MARGIN * 2)))
	return _rects


# 格的any .
static func CellOfAny(raw: Variant) -> Vector2i:
	if raw is Vector2i:
		return raw
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
	if raw is Dictionary:
		return Vector2i(int((raw as Dictionary).get("x", -1)), int((raw as Dictionary).get("y", -1)))
	# 存档读回的城格是 Vector2i 经 JSON 往返后的 "(x, y)" 字符串（RunSnapshot 口径）：
	# 不认字符串会让城簇包围盒塌回锚点，村镇禁区形同虚设。
	if raw is String:
		var _text := (raw as String).strip_edges()
		if _text.begins_with("(") and _text.ends_with(")"):
			var _parts := _text.substr(1, _text.length() - 2).split(",")
			if _parts.size() >= 2 and _parts[0].strip_edges().is_valid_int() \
					and _parts[1].strip_edges().is_valid_int():
				return Vector2i(int(_parts[0].strip_edges()), int(_parts[1].strip_edges()))
	return Vector2i(-1, -1)


# 组majorbuildingcount .
static func GroupMajorBuildingCount(def: Dictionary) -> int:
	var _count := 0
	var _elements: Variant = def.get("elements", [])
	if not (_elements is Array):
		return 0
	for _raw in _elements:
		if not (_raw is Dictionary):
			continue
		var _element: Dictionary = _raw
		if str(_element.get("kind", "building")) != "building":
			continue
		var _variant := str(_element.get("variant", ""))
		if ADVENTURE_MODEL_DEFINE.CITY_BUILDINGS.has(_variant):
			_count += 1
	return _count


# 盒子自动尺寸,组装什么决定多大——成员越多盒子越大，正方形，人不用填宽高 .
static func GroupBoxSize(def: Dictionary, shapes: Dictionary = {}) -> Vector2i:
	var _needed := 0
	var _extent := 0
	var _elements: Variant = def.get("elements", [])
	if _elements is Array:
		for _raw in _elements:
			if not (_raw is Dictionary):
				continue
			var _element: Dictionary = _raw
			var _isBuilding := str(_element.get("kind", "building")) == "building"
			if not _isBuilding:
				_needed += 1
			else:
				var _key := str(_element.get("variant", ""))
				var _footprint := ShapeOffsets("prop:%s" % _key, shapes).size() if not _key.is_empty() else 0
				_needed += 1 + (_footprint if _footprint > 0 else 3)
				# 建筑可附加 NPC（生成时刷在建筑旁）：多占一格。
				if not str(_element.get("npc", "")).is_empty():
					_needed += 1
			# 局部定位成员（组框内刚性坐标）：盒子必须罩住它和它的整块画格。
			if _element.has("x") and _element.has("y"):
				var _localKey := "prop:%s" % str(_element.get("variant", "")) if _isBuilding else ""
				_extent = maxi(_extent, LocalExtentSide(int(_element.get("x", 0)),
					int(_element.get("y", 0)), _localKey, shapes))
			# 附加NPC自带局部定位（npcX/npcY）：同样罩进盒（附加是 1 格的人）。
			if _isBuilding and _element.has("npcX") and _element.has("npcY"):
				_extent = maxi(_extent, LocalExtentSide(int(_element.get("npcX", 0)),
					int(_element.get("npcY", 0)), "", shapes))
	var _autoSide := clampi(ceili(sqrt(float(maxi(_needed, 1)) * 1.5)), 2, 30)
	var _side := clampi(maxi(_autoSide, _extent), 2, 64)
	return Vector2i(_side, _side)


# loadNPC .
static func LoadNpcs() -> Array:
	return JsonRows(NPCS_PATH)


# loadenemies .
static func LoadEnemies() -> Array:
	var _teams := JsonRows(ENEMIES_PATH)
	var _characters := JsonRows(HEROES_PATH)
	if _characters.is_empty():
		return _teams
	var _byTag := {}
	for _raw in _characters:
		if _raw is Dictionary:
			var _character: Dictionary = _raw
			var _key := str(_character.get("tag", "")).strip_edges()
			if _key.is_empty():
				_key = str(_character.get("name", "")).strip_edges()
			if _key.is_empty():
				_key = str(_character.get("id", ""))
			_byTag[_key] = _character
	var _out: Array = []
	for _raw in _teams:
		if not (_raw is Dictionary):
			continue
		var _team: Dictionary = _raw
		var _leader := str(_team.get("leader", "")).strip_edges()
		if _leader.is_empty():
			_out.append(_team)
			continue
		var _row: Variant = _byTag.get(_leader)
		if _row is Dictionary:
			var _merged: Dictionary = (_row as Dictionary).duplicate()
			_merged["team"] = _team
			_out.append(_merged)
	return _out


# 敌人的 .
static func EnemyOf(enemies: Array, enemyId: String) -> Dictionary:
	for _raw in enemies:
		if _raw is Dictionary:
			var _row: Dictionary = _raw
			for _key in ["tag", "name", "id"]:
				if str(_row.get(_key, "")) == enemyId:
					return _row
	# 队伍表里没有这个身份时，退回角色表：精英队的成员/队长可以是任意角色，
	# 不要求它同时是某支随机队伍的队长（固定精英组直接按角色行刷）。
	for _raw in JsonRows(HEROES_PATH):
		if _raw is Dictionary:
			var _character: Dictionary = _raw
			for _key in ["tag", "name", "id"]:
				if str(_character.get(_key, "")) == enemyId:
					return _character
	return {}


# enemy队伍的 .
static func EnemyTeamOf(enemies: Array, teamId: String) -> Dictionary:
	for _raw in enemies:
		if not (_raw is Dictionary):
			continue
		var _team: Variant = (_raw as Dictionary).get("team", {})
		if not (_team is Dictionary):
			continue
		for _key in ["tag", "name", "id"]:
			if str((_team as Dictionary).get(_key, "")) == teamId:
				return _team
	return {}


# runtime队伍config .
static func RuntimeTeamConfig(team: Dictionary, fallbackId: String) -> Dictionary:
	return {
		"id": str(team.get("tag", team.get("name", team.get("id", fallbackId)))),
		"members": team.get("members", []),
		"mode": str(team.get("memberMode", "fixed")),
		"min": int(team.get("memberMin", 1)),
		"max": int(team.get("memberMax", 1)),
		"waves": team.get("waves", []),
	}


# enemy名字 .
static func EnemyName(enemies: Array, enemyId: String) -> String:
	var _fallback := str(ADVENTURE_MODEL_DEFINE.OBJECT_NAMES.get("monster", "怪物"))
	if enemyId.is_empty():
		return _fallback
	var _name := str(EnemyOf(enemies, enemyId).get("name", "")).strip_edges()
	return _name if not _name.is_empty() else _fallback


# randomenemykey .
static func RandomEnemyKey(enemies: Array, rng: RandomNumberGenerator) -> String:
	var _ids: Array = []
	for _raw in enemies:
		if _raw is Dictionary:
			var _row: Dictionary = _raw
			var _id := str(_row.get("tag", "")).strip_edges()
			if _id.is_empty():
				_id = str(_row.get("name", "")).strip_edges()
			if _id.is_empty():
				_id = str(_row.get("id", ""))
			if not _id.is_empty():
				_ids.append(_id)
	if _ids.is_empty():
		return ""
	return str(_ids[rng.randi_range(0, _ids.size() - 1)])


# 组的 .
static func GroupOf(groups: Array, groupId: String) -> Dictionary:
	for _raw in groups:
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == groupId:
			return _raw
	return {}


# NPC的 .
static func NpcOf(npcs: Array, npcId: String) -> Dictionary:
	for _raw in npcs:
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == npcId:
			return _raw
	return {}


# 组成员"任意建筑",从景物全表随机挑一个键（和编辑器对象下拉同一份数据） .
static func RandomPropKey(rng: RandomNumberGenerator) -> String:
	var _keys: Array = []
	for _def in ADVENTURE_MODEL_DEFINE.PROPS:
		if _def is Dictionary and not str(_def.get("key", "")).is_empty():
			_keys.append(str(_def.get("key", "")))
	if _keys.is_empty():
		return ""
	return str(_keys[rng.randi_range(0, _keys.size() - 1)])


# randomNPCkey .
static func RandomNpcKey(npcs: Array, rng: RandomNumberGenerator) -> String:
	var _ids: Array = []
	for _raw in npcs:
		if _raw is Dictionary and not str(_raw.get("id", "")).is_empty():
			_ids.append(str(_raw.get("id", "")))
	if _ids.is_empty():
		return ""
	return str(_ids[rng.randi_range(0, _ids.size() - 1)])


# place组 .
static func PlaceGroups(tiles: Array, width: int, height: int, objects: Array, occupied: Dictionary,
		reservedBlocked: Dictionary, reservedWalk: Dictionary, shapes: Dictionary,
		rng: RandomNumberGenerator, groups: Array, monsterRespawnDays: int = 0,
		monsterArtBlocked: Dictionary = {}) -> int:
	var _npcs := LoadNpcs()
	var _placed := 0
	for _defRaw in groups:
		if not (_defRaw is Dictionary) or not bool((_defRaw as Dictionary).get("fixed", false)):
			continue
		if PlaceFixedGroup(tiles, width, height, objects, occupied,
				reservedBlocked, reservedWalk, shapes, rng, _defRaw, _npcs,
				monsterRespawnDays, monsterArtBlocked):
			_placed += 1
	for _defRaw in groups:
		if not (_defRaw is Dictionary) or bool((_defRaw as Dictionary).get("fixed", false)):
			continue
		if PlaceGroupInstance(tiles, width, height, objects, occupied,
				reservedBlocked, reservedWalk, shapes, rng, _defRaw, _npcs,
				Vector2i(-1, -1), monsterRespawnDays, monsterArtBlocked):
			_placed += 1
	# 临时调试：组落位坐标打到控制台（1 基），方便进图后用 /m 传送；不要时删掉这段。
	for _raw in objects:
		if _raw is Dictionary and not str((_raw as Dictionary).get("group", "")).is_empty():
			var _obj: Dictionary = _raw
			print("GROUP_OBJ %s %s group=%s (%d,%d)" % [
				str(_obj.get("type", "")), str(_obj.get("variant", "")),
				str(_obj.get("group", "")),
				int(_obj.get("x", -1)) + 1, int(_obj.get("y", -1)) + 1])
	return _placed


# 固定位置组,先清场再落位 .
static func PlaceFixedGroup(tiles: Array, width: int, height: int, objects: Array,
		occupied: Dictionary, reservedBlocked: Dictionary, reservedWalk: Dictionary,
		shapes: Dictionary, rng: RandomNumberGenerator, def: Dictionary, npcs: Array,
		monsterRespawnDays: int = 0, monsterArtBlocked: Dictionary = {}) -> bool:
	var _box := GroupBoxSize(def, shapes)
	var _anchor := Vector2i(int(def.get("x", -1)), int(def.get("y", -1)))
	if _anchor.x < 1 or _anchor.y < 1 or _anchor.x + _box.x > width - 1 or _anchor.y + _box.y > height - 1:
		return false
	var _rect := Rect2i(_anchor, _box).intersection(Rect2i(0, 0, width, height))
	var _keep: Array = []
	for _raw in objects:
		var _obj: Dictionary = _raw
		var _objType := str(_obj.get("type", ""))
		if _objType == "mountain" or _objType == "mine" or _objType == "town":
			_keep.append(_obj)
			continue
		if _rect.has_point(Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))):
			continue
		_keep.append(_obj)
	objects.clear()
	objects.append_array(_keep)
	for _y in range(_rect.position.y, _rect.end.y):
		for _x in range(_rect.position.x, _rect.end.x):
			tiles[_y][_x] = ADVENTURE_MODEL_DEFINE.GRASS
			var _clearCell := Vector2i(_x, _y)
			occupied.erase(_clearCell)
			reservedBlocked.erase(_clearCell)
			reservedWalk.erase(_clearCell)
	if not PlaceGroupInstance(tiles, width, height, objects, occupied,
			reservedBlocked, reservedWalk, shapes, rng, def, npcs, _anchor,
			monsterRespawnDays, monsterArtBlocked):
		return false
	# 整盒预约成红格：后面的随机组/物件查重时全避让（生成期口径，不进存档）。
	for _y in range(_rect.position.y, _rect.end.y):
		for _x in range(_rect.position.x, _rect.end.x):
			var _reserveCell := Vector2i(_x, _y)
			if not occupied.has(_reserveCell):
				reservedBlocked[_reserveCell] = "fixed:" + str(def.get("id", ""))
	return true


# 落一个组实例（盒子语义）,组框整体挑锚点落位 .
static func PlaceGroupInstance(tiles: Array, width: int, height: int, objects: Array, occupied: Dictionary,
		reservedBlocked: Dictionary, reservedWalk: Dictionary, shapes: Dictionary,
		rng: RandomNumberGenerator, def: Dictionary, npcs: Array,
		fixedAnchor: Vector2i = Vector2i(-1, -1), monsterRespawnDays: int = 0,
		monsterArtBlocked: Dictionary = {}) -> bool:
	var _groupId := str(def.get("id", ""))
	# 盒子尺寸自动算（组装什么决定多大），数据里的旧 width/height 不再看。
	var _box := GroupBoxSize(def, shapes)
	var _boxW := _box.x
	var _boxH := _box.y
	var _elements: Variant = def.get("elements", [])
	if not (_elements is Array) or (_elements as Array).is_empty():
		return false
	# 有效成员：对象留空（null）= 只定种类，生成时在同表里随机挑一个；
	# 具体对象必须在表里（表里查不到的丢弃，防止坏数据）。
	# 成员可带局部坐标（element.x/y，组框内 0 基）：落位 = 组锚点 + 局部坐标，刚性布局；
	# 不带的成员盒内随机。建筑元素可带附加NPC（element.npc）：没定位贴在建筑旁，
	# 带 npcX/npcY 就按组框内固定位置刷；表里查不到就只丢附加，房子照刷。
	var _members: Array = []
	var _enemies := LoadEnemies()
	# 村庄 = ≥3 栋主建筑；村庄里的“怪物成员”不是单体建筑附加怪，不落。
	# 单体野外建筑（1 栋主建筑）的组仍可带怪物成员，作为建筑附加怪。
	var _villageGroup := GroupIsSettlement(def)
	for _raw in _elements:
		if not (_raw is Dictionary):
			continue
		var _element: Dictionary = _raw
		var _kind := str(_element.get("kind", "building"))
		var _isNpc := _kind == "npc"
		var _isMonster := _kind == "monster"
		var _isBuilding := _kind == "building"
		if _isMonster and _villageGroup:
			continue
		var _key := ""
		var _teamCfg: Dictionary = {}
		if _isNpc:
			_key = str(_element.get("npc", ""))
			if _key.is_empty():
				_key = RandomNpcKey(npcs, rng)
				if _key.is_empty():
					continue
			elif NpcOf(npcs, _key).is_empty():
				continue
		elif _isMonster:
			# 怪物成员：enemy 键 = 队伍 tag/name/id；留空 = 生成时从敌人表随机挑一种。
			_key = str(_element.get("enemy", "")).strip_edges()
			if _key.is_empty():
				_key = RandomEnemyKey(_enemies, rng)
				if _key.is_empty():
					continue
			_teamCfg = EnemyTeamOf(_enemies, _key)
			if not _teamCfg.is_empty():
				_key = str(_teamCfg.get("leader", "")).strip_edges()
			if _key.is_empty() or EnemyOf(_enemies, _key).is_empty():
				continue
		else:
			_key = str(_element.get("variant", ""))
			if _key.is_empty():
				_key = RandomPropKey(rng)
				if _key.is_empty():
					continue
		var _attach := ""
		var _attachLocal := Vector2i(-1, -1)
		if _isBuilding:
			_attach = str(_element.get("npc", ""))
			if not _attach.is_empty() and NpcOf(npcs, _attach).is_empty():
				_attach = ""
			if _element.has("npcX") and _element.has("npcY"):
				_attachLocal = Vector2i(maxi(0, int(_element.get("npcX", 0))),
					maxi(0, int(_element.get("npcY", 0))))
		var _local := Vector2i(-1, -1)
		if _element.has("x") and _element.has("y"):
			_local = Vector2i(maxi(0, int(_element.get("x", 0))), maxi(0, int(_element.get("y", 0))))
		# 覆盖字段：不填 = 运行时读对应表行（角色数据）；填了 = 抄到物件上覆盖表行。
		var _ai := str(_element.get("ai", "")) if _isNpc else ""
		var _dialogue := str(_element.get("dialogue", "")) if _isNpc else ""
		var _sceneId := str(_element.get("sceneId", "")) if _isBuilding else ""
		var _member := {"npc": _isNpc, "monster": _isMonster, "key": _key,
			"attach": _attach, "attachLocal": _attachLocal,
			"local": _local, "ai": _ai, "dialogue": _dialogue, "sceneId": _sceneId,
			"level": maxi(1, int(_element.get("level", 1))),
			# 成员级刷新频率覆盖：0/缺省 = 跟随模板默认（落子时再取有效值）。
			"respawnDays": maxi(0, int(_element.get("respawnDays", 0)))}
		if _isMonster:
			ADVENTURE_MODEL_DEFINE.CopyMonsterMeta(_member, _element)
			if not _teamCfg.is_empty():
				_member["team"] = RuntimeTeamConfig(_teamCfg, _key)
				_member["teamLeader"] = true
		_members.append(_member)
	_members = SamplePartyMembers(_members, def, rng)
	if _members.is_empty() or _members.size() > _boxW * _boxH:
		return false
	# 排序：带局部坐标的成员先落（刚性布局先圈地），同类里建筑在前（占地大，先挑好挑）。
	_members.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var _aLocal := (a.get("local", Vector2i(-1, -1)) as Vector2i).x >= 0
		var _bLocal := (b.get("local", Vector2i(-1, -1)) as Vector2i).x >= 0
		if _aLocal != _bLocal:
			return _aLocal
		var _aOne := bool(a.get("npc", false)) or bool(a.get("monster", false))
		var _bOne := bool(b.get("npc", false)) or bool(b.get("monster", false))
		return not _aOne and _bOne)
	if fixedAnchor.x >= 0:
		return TryGroupAtAnchor(tiles, width, height, objects, occupied,
				reservedBlocked, reservedWalk, shapes, rng, fixedAnchor, _boxW, _boxH,
				_groupId, _members, npcs, _enemies, true, monsterRespawnDays, monsterArtBlocked)
	for _attempt in range(GROUP_ANCHOR_ATTEMPTS):
		var _anchor := Vector2i(
			rng.randi_range(2, maxi(2, width - _boxW - 3)),
			rng.randi_range(2, maxi(2, height - _boxH - 3)))
		if TryGroupAtAnchor(tiles, width, height, objects, occupied,
				reservedBlocked, reservedWalk, shapes, rng, _anchor, _boxW, _boxH,
				_groupId, _members, npcs, _enemies, false, monsterRespawnDays, monsterArtBlocked):
			return true
	return false


# 队伍人数由组配置区间抽取 .
static func SamplePartyMembers(members: Array, def: Dictionary, rng: RandomNumberGenerator) -> Array:
	if not def.has("battleCountMin") and not def.has("battleCountMax"):
		return members
	var _leaders: Array = []
	var _monsters: Array = []
	var _others: Array = []
	for _raw in members:
		if not (_raw is Dictionary):
			continue
		var _member: Dictionary = _raw
		if not bool(_member.get("monster", false)):
			_others.append(_member)
		elif bool(_member.get("teamLeader", false)):
			_leaders.append(_member)
		else:
			_monsters.append(_member)
	if _leaders.is_empty() and _monsters.is_empty():
		return members
	var _minCount := maxi(1, int(def.get("battleCountMin", _leaders.size() + _monsters.size())))
	var _maxCount := maxi(_minCount, int(def.get("battleCountMax", _minCount)))
	var _available := _leaders.size() + _monsters.size()
	_minCount = mini(_minCount, _available)
	_maxCount = mini(_maxCount, _available)
	var _count := rng.randi_range(_minCount, _maxCount)
	var _picked: Array = _leaders.duplicate()
	for _i in range(_monsters.size() - 1, 0, -1):
		var _j := rng.randi_range(0, _i)
		var _tmp: Dictionary = _monsters[_i]
		_monsters[_i] = _monsters[_j]
		_monsters[_j] = _tmp
	for _member in _monsters:
		if _picked.size() >= _count:
			break
		_picked.append(_member)
	_others.append_array(_picked)
	return _others


# try组在anchor .
static func TryGroupAtAnchor(tiles: Array, width: int, height: int, objects: Array,
		occupied: Dictionary, reservedBlocked: Dictionary, reservedWalk: Dictionary,
		shapes: Dictionary, rng: RandomNumberGenerator, anchor: Vector2i,
		boxW: int, boxH: int, groupId: String, members: Array, npcs: Array,
		enemies: Array, fixed: bool = false, monsterRespawnDays: int = 0,
		monsterArtBlocked: Dictionary = {}) -> bool:
	var _cells: Array = []
	for _gy in range(boxH):
		for _gx in range(boxW):
			_cells.append(anchor + Vector2i(_gx, _gy))
	# 用生成器自己的 rng 洗牌（Fisher-Yates），同种子同结果；洗牌序就是成员的掷格序。
	for _i in range(_cells.size() - 1, 0, -1):
		var _j := rng.randi_range(0, _i)
		var _tmp: Variant = _cells[_i]
		_cells[_i] = _cells[_j]
		_cells[_j] = _tmp
	var _taken: Dictionary = {}
	var _plan: Array = []
	var _pendingAttaches: Array = []
	for _rawMember in members:
		var _member: Dictionary = _rawMember
		var _isNpc := bool(_member.get("npc", false))
		var _isMonster := bool(_member.get("monster", false))
		var _isBuilding := not _isNpc and not _isMonster
		var _key := str(_member.get("key", ""))
		var _local: Vector2i = _member.get("local", Vector2i(-1, -1))
		var _cell := Vector2i(-1, -1)
		if _local.x >= 0:
			# 局部定位成员：格 = 组锚点 + 局部坐标（组内刚性布局）。
			# 格被组内成员占了（数据冲突）→ 宽容降级为盒内随机；
			# 地形/预约过不去 → 这个锚点摆不下这个布局，整组换锚点。
			var _want := anchor + _local
			if not _taken.has(_want):
				if GroupCellOk(tiles, width, height, occupied, reservedBlocked,
						reservedWalk, shapes, _want, _key, _isBuilding, fixed, _isMonster,
						monsterArtBlocked):
					_cell = _want
				else:
					return false
		if _cell.x < 0:
			for _rawCell in _cells:
				var _candidate: Vector2i = _rawCell
				if _taken.has(_candidate):
					continue
				if not GroupCellOk(tiles, width, height, occupied, reservedBlocked,
						reservedWalk, shapes, _candidate, _key, _isBuilding, fixed, _isMonster,
						monsterArtBlocked):
					continue
				_cell = _candidate
				break
		if _cell.x < 0:
			return false
		_taken[_cell] = true
		if _isBuilding:
			# 建筑把脚下占地一起占掉：同组后面的成员不许落进这栋楼的脚印。
			for _rawOff in ShapeOffsets("prop:%s" % _key, shapes):
				_taken[_cell + (_rawOff as Vector2i)] = true
			# 附加NPC排到建筑全部落定后再挑位：先落的人不会被后落配楼的红格压住，
			# 挑位时也自然避开所有建筑的整块占地（红格+蓝格）。
			var _attach := str(_member.get("attach", ""))
			if not _attach.is_empty():
				_pendingAttaches.append({"key": _attach, "buildCell": _cell, "buildKey": _key,
					"local": _member.get("attachLocal", Vector2i(-1, -1))})
		var _item := {
			"npc": _isNpc, "monster": _isMonster, "key": _key, "cell": _cell,
			"ai": str(_member.get("ai", "")), "dialogue": str(_member.get("dialogue", "")),
			"sceneId": str(_member.get("sceneId", "")), "level": int(_member.get("level", 1)),
			"respawnDays": int(_member.get("respawnDays", 0)),
		}
		if _isMonster:
			ADVENTURE_MODEL_DEFINE.CopyMonsterMeta(_item, _member)
			if _member.has("team"):
				_item["team"] = _member["team"]
		_plan.append(_item)
	# 附加NPC：建筑全部落定后挑位。带局部定位（element.npcX/npcY）→ 按组框内固定位置刚性刷
	# （地形过不去换锚点；被组内成员占了降级贴建筑）；没定位 → 先贴着建筑脚印挑
	# （切比雪夫距离 ≤ 1），贴不下再退全盒任一空格；都没有就整组换锚点。
	# 红格（建筑 footprint）已在 taken 里，所以附加NPC不会刷到任何建筑的红格上。
	for _rawAttach in _pendingAttaches:
		var _attachDef: Dictionary = _rawAttach
		var _attach := str(_attachDef.get("key", ""))
		var _buildCell: Vector2i = _attachDef.get("buildCell", Vector2i(-1, -1))
		var _buildKey := str(_attachDef.get("buildKey", ""))
		var _attachLocal: Vector2i = _attachDef.get("local", Vector2i(-1, -1))
		var _attachCell := Vector2i(-1, -1)
		if _attachLocal.x >= 0:
			var _wantAttach := anchor + _attachLocal
			if not _taken.has(_wantAttach):
				if GroupCellOk(tiles, width, height, occupied, reservedBlocked,
						reservedWalk, shapes, _wantAttach, _attach, false, fixed):
					_attachCell = _wantAttach
				else:
					return false
		if _attachCell.x < 0:
			for _wantNear in [true, false]:
				for _rawAttachCell in _cells:
					var _attachCandidate: Vector2i = _rawAttachCell
					if _taken.has(_attachCandidate):
						continue
					if _wantNear and not NearShape(_attachCandidate, _buildCell, _buildKey, shapes):
						continue
					if not GroupCellOk(tiles, width, height, occupied, reservedBlocked,
							reservedWalk, shapes, _attachCandidate, _attach, false, fixed):
						continue
					_attachCell = _attachCandidate
					break
				if _attachCell.x >= 0:
					break
		if _attachCell.x < 0:
			return false
		_taken[_attachCell] = true
		_plan.append({"npc": true, "key": _attach, "cell": _attachCell})
	# 全员分到位：按计划落子（物件 id / 占地预约都走原有入口）。
	for _rawItem in _plan:
		var _item: Dictionary = _rawItem
		var _cell: Vector2i = _item["cell"]
		if bool(_item.get("npc", false)):
			var _row := NpcOf(npcs, str(_item.get("key", "")))
			var _obj := {
				"id": UniqueObjectId(objects, "npc"),
				"type": "npc",
				"x": _cell.x,
				"y": _cell.y,
				"variant": str(_row.get("id", "")),
				"name": str(_row.get("name", "人物")),
				"portrait": str(_row.get("portrait", "")),
				"group": groupId,
				"groupAnchor": [anchor.x, anchor.y],
			}
			# 组元素上附加的覆盖字段：填了才带上，运行时优先于 NPC 表该行（角色数据）。
			if not str(_item.get("ai", "")).is_empty():
				_obj["ai"] = str(_item.get("ai", ""))
			if not str(_item.get("dialogue", "")).is_empty():
				_obj["dialogue"] = str(_item.get("dialogue", ""))
			objects.append(_obj)
			# 只占生成期查重这一格；运行时不封路（npc 站着不挡道）。
			occupied[_cell] = str(_obj["id"])
		elif bool(_item.get("monster", false)):
			var _row := EnemyOf(enemies, str(_item.get("key", "")))
			# 有效刷新频率：成员覆盖 >0 用覆盖，否则用模板默认（0 = 不补）。
			var _respawn := maxi(0, int(_item.get("respawnDays", 0)))
			if _respawn <= 0:
				_respawn = monsterRespawnDays
			var _obj := {
				"id": UniqueObjectId(objects, "monster"),
				"type": "monster",
				"x": _cell.x,
				"y": _cell.y,
				"name": str(_row.get("name", "怪物")),
				"enemyId": str(_item.get("key", "")),
				"level": maxi(1, int(_item.get("level", 1))),
				"respawnDays": _respawn,
				"group": groupId,
				"groupAnchor": [anchor.x, anchor.y],
			}
			var _teamCfg: Dictionary = _item.get("team", {})
			if not _teamCfg.is_empty():
				_obj["team"] = _teamCfg
				if str(_item.get("teamId", "")).is_empty():
					_obj["teamId"] = "group_%s_%s" % [groupId, str(_obj["id"])]
				_obj["teamKind"] = str(_item.get("teamKind", "enemy"))
				_obj["teamLeader"] = true
			ADVENTURE_MODEL_DEFINE.CopyMonsterMeta(_obj, _item)
			objects.append(_obj)
			# 与其它怪同口径：只占生成期查重格，运行时不封路。
			occupied[_cell] = str(_obj["id"])
		else:
			AddClusterProp(objects, occupied, _cell, str(_item.get("key", "")),
				"group:" + groupId, reservedBlocked, reservedWalk, shapes)
			var _placedObj: Dictionary = objects[objects.size() - 1]
			_placedObj["group"] = groupId
			_placedObj["groupAnchor"] = [anchor.x, anchor.y]
			# 组元素上定义的进入房间：填了才带上，运行时优先于建筑数据/interactables。
			if not str(_item.get("sceneId", "")).is_empty():
				_placedObj["sceneId"] = str(_item.get("sceneId", ""))
	return true


# nearshape .
static func NearShape(cell: Vector2i, base: Vector2i, key: String, shapes: Dictionary) -> bool:
	for _rawOff in ShapeOffsets("prop:%s" % key, shapes):
		var _part: Vector2i = base + (_rawOff as Vector2i)
		if absi(cell.x - _part.x) <= 1 and absi(cell.y - _part.y) <= 1:
			return true
	return false


# 组元素格检查,不压路/水/岩，不压已占格 .
static func GroupCellOk(tiles: Array, width: int, height: int, occupied: Dictionary,
		reservedBlocked: Dictionary, reservedWalk: Dictionary, shapes: Dictionary,
		cell: Vector2i, key: String, isBuilding: bool, relaxed: bool = false,
		noTree: bool = false, extraBlocked: Dictionary = {}) -> bool:
	if cell.x < 1 or cell.y < 1 or cell.x >= width - 1 or cell.y >= height - 1:
		return false
	var _terrain := int(tiles[cell.y][cell.x])
	if IsPath(_terrain) or _terrain == ADVENTURE_MODEL_DEFINE.WATER \
			or _terrain == ADVENTURE_MODEL_DEFINE.ROCK or _terrain == ADVENTURE_MODEL_DEFINE.LAVA:
		return false
	# 组内怪物成员：森林树格与山石立绘足迹上不落（2026-11-14 他要求，和随机怪同口径）。
	if noTree and (WORLD_LOGIC.ForestTreeHashOf(_terrain, cell) >= 0 or extraBlocked.has(cell)):
		return false
	if occupied.has(cell) or reservedBlocked.has(cell):
		return false
	if not isBuilding:
		return true
	if relaxed:
		return true
	if reservedWalk.has(cell):
		return false
	if not ShapeFits(tiles, width, height, occupied, reservedBlocked, reservedWalk,
			cell, "prop:%s" % key, shapes, true):
		return false
	var _dryMargin := ArtGap(2) if ADVENTURE_MODEL_DEFINE.CITY_BUILDINGS.has(key) else 0
	if _dryMargin > 0 and not DryAround(tiles, width, height, cell, _dryMargin):
		return false
	var _pathMargin := ArtGap(4) if ADVENTURE_MODEL_DEFINE.CITY_BUILDINGS.has(key) else 0
	if _pathMargin > 0 and not PathClearBehind(tiles, width, height, cell, _pathMargin):
		return false
	return true


# placekind .
static func PlaceKind(tiles: Array, _width: int, _height: int, zoneCells: Dictionary, objects: Array, occupied: Dictionary, zoneIndex: int, zoneSeeds: Array, rng: RandomNumberGenerator, type: String, count: int, zoneBuckets: Dictionary = {}, zoneCellPos: Dictionary = {}, reservedBlocked: Dictionary = {}, extraBlocked: Dictionary = {}, avoidForestTrees := false) -> void:
	for _i in range(count):
		var _cell := Vector2i(-1, -1)
		for _attempt in range(8):
			_cell = RandomZoneCell(zoneCells, zoneIndex, zoneSeeds, rng, occupied, zoneBuckets, zoneCellPos)
			if _cell.x < 0:
				return
			# 红格（物件本体）里不刷资源点与宝箱；蓝格可走圈允许。
			if reservedBlocked.has(_cell) or extraBlocked.has(_cell):
				_cell = Vector2i(-1, -1)
				continue
			# 怪：森林树格上不落（树不在物件仓库，靠树哈希判；2026-11-14 他要求）。
			if avoidForestTrees and WORLD_LOGIC.ForestTreeHashOf(int(tiles[_cell.y][_cell.x]), _cell) >= 0:
				_cell = Vector2i(-1, -1)
				continue
			break
		if _cell.x < 0:
			continue
		var _obj := {
			"id": "%s_%d" % [type, objects.size()],
			"type": type,
			"x": _cell.x,
			"y": _cell.y,
			"zone": zoneIndex,
			"name": str(ADVENTURE_MODEL_DEFINE.OBJECT_NAMES.get(type, type)),
		}
		if type == "resource":
			var _resourcePool := ["gold", "sawmill", "ore", "herb"]
			var _resource: String = str(_resourcePool[rng.randi_range(0, _resourcePool.size() - 1)])
			_obj["resource"] = _resource
			_obj["name"] = str(ADVENTURE_MODEL_DEFINE.RESOURCE_NAMES.get(_resource, _resource))
		objects.append(_obj)
		occupied[_cell] = _obj["id"]


# 山脊里的矿位,用山体格本身 .
static func CollectRidgeMineSpots(zoneCells: Dictionary, mountainByCell: Dictionary, tiles: Array, width: int, height: int, artBlocked: Dictionary) -> Dictionary:
	var _spots: Dictionary = {}
	# 山体真实占地索引：格 -> 压着它的山锚点（按 footprint 表，不只锚点格）。
	# 矿位判定要用它：立绘比锚点大一圈，只按锚点判会出现"矿洞门口被山图盖住"。
	var _artIndex := MountainArtIndex(mountainByCell)
	for _rawCell in mountainByCell.keys():
		var _cell: Vector2i = _rawCell
		if not DryAround(tiles, width, height, _cell, ArtGap(2)):
			continue
		var _frontBlocked := false
		for _offset in MINE_FRONT_OFFSETS:
			if _artIndex.has(_cell + _offset) or artBlocked.has(_cell + _offset):
				_frontBlocked = true
				break
		if _frontBlocked:
			continue
		# 别的山的立绘也不许盖住矿位本格：矿洞要压在山上，不能被山压。
		# 这两条合起来就是"矿洞不许夹在纵向山体中间"：门前（屏幕下方）和本格
		# 都不能有山图，只允许背后（屏幕上方）有山 = 站在纵向山体底部；
		# 左右有山、上下无山 = 横向山体中间，同样允许。
		if MountainArtCoversOther(_artIndex, _cell):
			continue
		var _ridgeLinks := 0
		for _dy in range(-1, 2):
			for _dx in range(-1, 2):
				if _dx == 0 and _dy == 0:
					continue
				if mountainByCell.has(_cell + Vector2i(_dx, _dy)):
					_ridgeLinks += 1
		if _ridgeLinks == 0:
			continue
		var _zone := -1
		var _south := false
		for _radius in range(1, 5):
			for _dy in range(-_radius, _radius + 1):
				for _dx in range(-_radius, _radius + 1):
					if maxi(absi(_dx), absi(_dy)) != _radius:
						continue
					var _neighbor := _cell + Vector2i(_dx, _dy)
					if zoneCells.has(_neighbor):
						_zone = int(zoneCells[_neighbor])
						_south = _dx + _dy > 0
						break
				if _zone >= 0:
					break
			if _zone >= 0:
				break
		if _zone < 0:
			if not _spots.has(-1):
				_spots[-1] = {"south": [], "any": []}
			((_spots[-1] as Dictionary)["any"] as Array).append(_cell)
			continue
		if not _spots.has(_zone):
			_spots[_zone] = {"south": [], "any": []}
		var _bucket: Dictionary = _spots[_zone]
		(_bucket["any"] as Array).append(_cell)
		if _south:
			(_bucket["south"] as Array).append(_cell)
	return _spots


# 山体真实占地索引,格 -> 压着它的山锚点数组（同一格可能被多座山压着） .
static func MountainArtIndex(mountainByCell: Dictionary) -> Dictionary:
	var _index: Dictionary = {}
	for _rawCell in mountainByCell.keys():
		var _anchor: Vector2i = _rawCell
		var _variant := str((mountainByCell[_anchor] as Dictionary).get("variant", "big"))
		var _footprint: Array = MassFootprintOf("mountain", _variant)
		for _rawOff in _footprint:
			var _covered: Vector2i = _anchor + _rawOff
			var _bucket: Array = _index.get(_covered, [])
			_bucket.append(_anchor)
			_index[_covered] = _bucket
	return _index


# mountainartcovers其他 .
static func MountainArtCoversOther(index: Dictionary, cell: Vector2i) -> bool:
	for _rawAnchor in index.get(cell, []):
		if (_rawAnchor as Vector2i) != cell:
			return true
	return false


# pickridgemine格 .
static func PickRidgeMineCell(spots: Dictionary, zoneIndex: int, mountainByCell: Dictionary, placed: Array, rng: RandomNumberGenerator, minSpacing: int = 0, chainCounts: Dictionary = {}, perChainCap: int = 2) -> Vector2i:
	for _localOnly in [true, false]:
		for _band in ["south", "any"]:
			var _buckets: Array = []
			if _localOnly and spots.has(zoneIndex):
				_buckets.append(spots[zoneIndex])
			elif not _localOnly:
				for _zoneKey in spots.keys():
					_buckets.append(spots[_zoneKey])
			for _bucket in _buckets:
				var _pool: Array = (_bucket as Dictionary)[_band]
				while not _pool.is_empty():
					var _index := rng.randi_range(0, _pool.size() - 1)
					var _cell: Vector2i = _pool[_index]
					_pool.remove_at(_index)
					if not mountainByCell.has(_cell):
						continue
					# 同一条山链限制矿数（默认 2 口）：不排成门排，也不至于一条链只有一口。
					var _chainId := int((mountainByCell[_cell] as Dictionary).get("range", -1))
					if _chainId >= 0 and int(chainCounts.get(_chainId, 0)) >= perChainCap:
						continue
					if RidgeLinks(_cell, mountainByCell) == 0:
						continue
					# 间距：和前一座矿的锚点太近就不选它——否则两张大矿图在等距视角下
					# 上下叠着，看起来是一片山脉而不是两个矿（用户 11-xx 报的）。
					if minSpacing > 0 and TooCloseToMine(_cell, placed, minSpacing):
						continue
					if WouldOrphanMine(_cell, placed, mountainByCell):
						continue
					((_bucket as Dictionary)["south"] as Array).erase(_cell)
					((_bucket as Dictionary)["any"] as Array).erase(_cell)
					return _cell
	return Vector2i(-1, -1)


# tooclosetomine .
static func TooCloseToMine(cell: Vector2i, placed: Array, spacing: int) -> bool:
	for _raw in placed:
		var _mineCell: Vector2i = _raw
		var _dx := absi(cell.x - _mineCell.x)
		var _dy := absi(cell.y - _mineCell.y)
		if maxi(_dx, _dy) < spacing:
			return true
	return false


# 把这一格换成矿之后，已经放好的矿里会不会有哪座失去全部山体邻居 .
static func WouldOrphanMine(cell: Vector2i, placed: Array, mountainByCell: Dictionary) -> bool:
	for _raw in placed:
		var _mineCell: Vector2i = _raw
		var _links := 0
		for _dy in range(-1, 2):
			for _dx in range(-1, 2):
				if _dx == 0 and _dy == 0:
					continue
				var _neighbor := _mineCell + Vector2i(_dx, _dy)
				if _neighbor == cell:
					continue
				if mountainByCell.has(_neighbor):
					_links += 1
		if _links == 0:
			return true
	return false


# ridgelinks .
static func RidgeLinks(cell: Vector2i, mountainByCell: Dictionary) -> int:
	var _links := 0
	for _dy in range(-1, 2):
		for _dx in range(-1, 2):
			if _dx == 0 and _dy == 0:
				continue
			if mountainByCell.has(cell + Vector2i(_dx, _dy)):
				_links += 1
	return _links


# 常量: 区域位置spanbits .
const ZONE_POS_SPAN_BITS := 21
# 常量: 区域位置span .
const ZONE_POS_SPAN := 1 << ZONE_POS_SPAN_BITS


# build区域buckets .
static func BuildZoneBuckets(zoneCells: Dictionary) -> Dictionary:
	var _cellsByZone: Dictionary = {}
	var _aliveByZone: Dictionary = {}
	var _pos: Dictionary = {}
	for _rawCell in zoneCells.keys():
		var _cell: Vector2i = _rawCell
		var _zone := int(zoneCells[_cell])
		var _cells: Array = _cellsByZone.get(_zone, [])
		if _cells.is_empty():
			_cells = []
			_cellsByZone[_zone] = _cells
			_aliveByZone[_zone] = []
		(_cells as Array).append(_cell)
		(_aliveByZone[_zone] as Array).append(1)
		_pos[_cell] = _zone * ZONE_POS_SPAN + (_cells as Array).size() - 1
	var _buckets: Dictionary = {}
	for _zone in _cellsByZone.keys():
		var _cells: Array = _cellsByZone[_zone]
		var _alive := PackedByteArray()
		_alive.resize(_cells.size())
		_alive.fill(1)
		_buckets[_zone] = {"cells": _cells, "alive": _alive, "count": _cells.size()}
	return {"buckets": _buckets, "pos": _pos}


# 把不经过桶落子的占格（城门/配楼/守卫/英雄等）同步进桶,相关槽位记死,候选数递减 .
static func SyncZoneBuckets(buckets: Dictionary, pos: Dictionary, occupied: Dictionary) -> void:
	for _rawCell in occupied.keys():
		var _code := int(pos.get(_rawCell, -1))
		if _code < 0:
			continue
		var _bucket: Variant = buckets.get(_code >> ZONE_POS_SPAN_BITS)
		if _bucket == null:
			continue
		var _slot := _code & (ZONE_POS_SPAN - 1)
		var _alive: PackedByteArray = _bucket["alive"]
		if _alive[_slot] != 0:
			_alive[_slot] = 0
			_bucket["alive"] = _alive
			_bucket["count"] = int(_bucket["count"]) - 1


# random区域格bucketed .
static func RandomZoneCellBucketed(buckets: Dictionary, pos: Dictionary, zoneIndex: int, rng: RandomNumberGenerator, occupied: Dictionary) -> Vector2i:
	var _bucket: Variant = buckets.get(zoneIndex)
	if _bucket == null:
		return Vector2i(-1, -1)
	SyncZoneBuckets(buckets, pos, occupied)
	var _count := int(_bucket["count"])
	if _count <= 0:
		return Vector2i(-1, -1)
	var _index := rng.randi_range(0, _count - 1)
	var _cells: Array = _bucket["cells"]
	var _alive: PackedByteArray = _bucket["alive"]
	var _seen := -1
	for _i in range(_cells.size()):
		if _alive[_i] == 0:
			continue
		_seen += 1
		if _seen == _index:
			_alive[_i] = 0
			_bucket["alive"] = _alive
			_bucket["count"] = _count - 1
			return _cells[_i]
	return Vector2i(-1, -1)


# random区域格 .
static func RandomZoneCell(zoneCells: Dictionary, zoneIndex: int, _zoneSeeds: Array, rng: RandomNumberGenerator, occupied: Dictionary, zoneBuckets: Dictionary = {}, zoneCellPos: Dictionary = {}) -> Vector2i:
	if not zoneBuckets.is_empty():
		return RandomZoneCellBucketed(zoneBuckets, zoneCellPos, zoneIndex, rng, occupied)
	var _candidates: Array = []
	for _cell in zoneCells.keys():
		if int(zoneCells[_cell]) == zoneIndex and not occupied.has(_cell):
			_candidates.append(_cell)
	if _candidates.is_empty():
		return Vector2i(-1, -1)
	return _candidates[rng.randi_range(0, _candidates.size() - 1)]


# freeneighbor .
static func FreeNeighbor(x: int, y: int, width: int, height: int, landCells: Dictionary, occupied: Dictionary) -> Vector2i:
	var _options: Array = []
	for _rawDir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
		var _dir: Vector2i = _rawDir
		var _cell: Vector2i = Vector2i(x, y) + _dir
		if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
			continue
		if landCells.has(_cell) and not occupied.has(_cell):
			_options.append(_cell)
	if _options.is_empty():
		return Vector2i(-1, -1)
	return _options[0]


# ------------------------------------------------------------------ 道路

# connectroads .
static func ConnectRoads(tiles: Array, width: int, height: int, starts: Array, objects: Array, zoneSeeds: Array) -> void:
	if starts.is_empty():
		return
	var _grid := AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, width, height)
	_grid.cell_size = Vector2(1, 1)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for _y in range(height):
		for _x in range(width):
			var _terrain := int(tiles[_y][_x])
			if not Walkable(_terrain):
				_grid.set_point_solid(Vector2i(_x, _y), true)
			elif _terrain == ADVENTURE_MODEL_DEFINE.FOREST:
				_grid.set_point_weight_scale(Vector2i(_x, _y), 2.0)
	# 已放好的阻挡建筑（城内配楼/城门等）也不让道路穿过
	for _obj in objects:
		if str((_obj as Dictionary).get("type", "")) != "prop":
			continue
		if not bool((_obj as Dictionary).get("block", false)):
			continue
		var _cell := Vector2i(int((_obj as Dictionary)["x"]), int((_obj as Dictionary)["y"]))
		if _cell.x >= 0 and _cell.y >= 0 and _cell.x < width and _cell.y < height:
			_grid.set_point_solid(_cell, true)
	var _anchors: Array = []
	for _start in starts:
		var _town := ObjectById(objects, str((_start as Dictionary).get("town", "")))
		if not _town.is_empty():
			_anchors.append(Vector2i(int(_town["x"]), int(_town["y"])))
	for _seedCell in zoneSeeds:
		_anchors.append(_seedCell)
	for _obj in objects:
		if str((_obj as Dictionary).get("type", "")) == "town":
			var _cell := Vector2i(int(_obj["x"]), int(_obj["y"]))
			if not _anchors.has(_cell):
				_anchors.append(_cell)
	var _linked: Dictionary = {}
	for _start in starts:
		var _town := ObjectById(objects, str((_start as Dictionary).get("town", "")))
		if not _town.is_empty():
			_linked[Vector2i(int(_town["x"]), int(_town["y"]))] = true
	if _linked.is_empty() and not _anchors.is_empty():
		_linked[_anchors[0]] = true
	while _linked.size() < _anchors.size():
		var _from := Vector2i(-1, -1)
		var _to := Vector2i(-1, -1)
		var _best := 999999
		for _anchor in _anchors:
			if _linked.has(_anchor):
				continue
			for _hub in _linked.keys():
				var _d: int = Chebyshev(_anchor, _hub)
				if _d < _best:
					_best = _d
					_from = _hub
					_to = _anchor
		if _to.x < 0:
			break
		var _path := _grid.get_id_path(_from, _to)
		if _path.size() < 2:
			_linked[_to] = true
			continue
		for _i in range(1, _path.size()):
			var _cell: Vector2i = _path[_i]
			var _terrain := int(tiles[_cell.y][_cell.x])
			if Walkable(_terrain):
				tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.ROAD
		_linked[_to] = true


# drawtownpaths .
static func DrawTownPaths(tiles: Array, width: int, height: int, objects: Array) -> void:
	var _towns: Array = []
	for _obj in objects:
		if str((_obj as Dictionary).get("type", "")) == "town":
			_towns.append(_obj)
	if _towns.is_empty():
		return
	# 建筑本体所在格不铺碎石路：路铺到门口那格为止。视图里房子脚下那格必封，
	# 路要铺过去就等于画一条直通屋里的路（还会把别的房子底下也铺上路）。
	var _houseCells: Dictionary = {}
	for _rawObj in objects:
		var _solid: Dictionary = _rawObj
		var _solidType := str(_solid.get("type", ""))
		if _solidType == "town":
			continue
		if _solidType == "mine":
			_houseCells[Vector2i(int(_solid.get("x", -1)), int(_solid.get("y", -1)))] = true
			continue
		if _solidType != "prop" or not bool(_solid.get("block", false)):
			continue
		if ADVENTURE_MODEL_DEFINE.GATE_PASSABLE_PROPS.has(str(_solid.get("variant", ""))):
			continue
		_houseCells[Vector2i(int(_solid.get("x", -1)), int(_solid.get("y", -1)))] = true
	for _rawTown in _towns:
		var _town: Dictionary = _rawTown
		var _center := Vector2i(int(_town["x"]), int(_town["y"]))
		for _rawCell in _town.get("cluster", []):
			var _buildingCell: Vector2i = _rawCell
			PaveCityPath(tiles, width, height, _center, _buildingCell, _houseCells)
		var _gate: Vector2i = _town.get("gate", Vector2i(-1, -1))
		if _gate.x >= 0:
			PaveCityPath(tiles, width, height, _center, _gate, _houseCells)
	for _y in range(height):
		for _x in range(width):
			if int(tiles[_y][_x]) != ADVENTURE_MODEL_DEFINE.ROAD:
				continue
			var _cell := Vector2i(_x, _y)
			for _rawTown in _towns:
				var _town: Dictionary = _rawTown
				if absi(_cell.x - int(_town["x"])) + absi(_cell.y - int(_town["y"])) <= ArtGap(5):
					tiles[_y][_x] = ADVENTURE_MODEL_DEFINE.CITY_ROAD
					break


# pavecity路径 .
static func PaveCityPath(tiles: Array, width: int, height: int, from: Vector2i, to: Vector2i, blocked: Dictionary = {}) -> void:
	# 两种 L 形都摆出来挑：先要既不过水/山、也不从别的建筑格上穿过的；
	# 只剩穿过建筑的就不管了（小图放不下），但绝不铺进建筑格本体。
	var _fallback: Array = []
	for _order in [0, 1]:
		var _cells: Array = LCorridor(from, to, _order)
		var _crossesBuilding := false
		var _blockedTerrain := false
		for _rawCell in _cells:
			var _cell: Vector2i = _rawCell
			if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
				_blockedTerrain = true
				break
			var _terrain := int(tiles[_cell.y][_cell.x])
			if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
				_blockedTerrain = true
				break
			if _cell != to and blocked.has(_cell):
				_crossesBuilding = true
		if _blockedTerrain:
			continue
		if not _crossesBuilding:
			for _rawCell in _cells:
				var _paveTarget: Vector2i = _rawCell
				if blocked.has(_paveTarget):
					continue
				PaveCell(tiles, width, height, _paveTarget)
			return
		if _fallback.is_empty():
			_fallback = _cells
	if _fallback.is_empty():
		return
	for _rawCell in _fallback:
		var _cell: Vector2i = _rawCell
		if blocked.has(_cell):
			continue
		PaveCell(tiles, width, height, _cell)


# pave格 .
static func PaveCell(tiles: Array, width: int, height: int, cell: Vector2i) -> void:
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return
	var _terrain := int(tiles[cell.y][cell.x])
	if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
		return
	tiles[cell.y][cell.x] = ADVENTURE_MODEL_DEFINE.CITY_ROAD


# 道路走廊,每格路两侧 2 格内的山体清成土路并删掉对应山/石物件，, 保证路穿过山区时前后都是空地,画面上能看出是一条路，而不是钻进山体 .
static func OpenRoadCorridors(tiles: Array, width: int, height: int, objects: Array) -> void:
	var _cleared: Dictionary = {}
	for _y in range(height):
		for _x in range(width):
			if not IsPath(int(tiles[_y][_x])):
				continue
			for _dy in range(-2, 3):
				for _dx in range(-2, 3):
					var _cell := Vector2i(_x + _dx, _y + _dy)
					if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
						continue
					if int(tiles[_cell.y][_cell.x]) == ADVENTURE_MODEL_DEFINE.ROCK:
						tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.DIRT
						_cleared[_cell] = true
	if _cleared.is_empty():
		return
	# 清出来但四周只被水隔开的碎块会变成孤岛：改回水面，避免多出一块可行走陆地。
	var _visited: Dictionary = {}
	for _raw in _cleared.keys():
		var _start: Vector2i = _raw
		if _visited.has(_start):
			continue
		var _group: Array = []
		var _touchesLand := false
		var _queue: Array = [_start]
		_visited[_start] = true
		var _head := 0
		while _head < _queue.size():
			var _cell: Vector2i = _queue[_head]
			_head += 1
			_group.append(_cell)
			for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var _next: Vector2i = _cell + _dir
				if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
					continue
				if _cleared.has(_next):
					if not _visited.has(_next):
						_visited[_next] = true
						_queue.append(_next)
					continue
				if Walkable(int(tiles[_next.y][_next.x])):
					_touchesLand = true
		if not _touchesLand:
			for _cell in _group:
				tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.WATER
	var _kept: Array = []
	for _obj in objects:
		# 城镇是出生/回城锚点：清走廊时落点压到岩格也不许删（删了 starts 会指向不存在的城）。
		if str((_obj as Dictionary).get("type", "")) == "town":
			_kept.append(_obj)
			continue
		if _cleared.has(Vector2i(int((_obj as Dictionary)["x"]), int((_obj as Dictionary)["y"]))):
			continue
		_kept.append(_obj)
	objects.clear()
	objects.append_array(_kept)


# 物件按编号 .
static func ObjectById(objects: Array, id: String) -> Dictionary:
	if id.is_empty():
		return {}
	for _raw in objects:
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == id:
			return _raw
	return {}


# unique物件编号 .
static func UniqueObjectId(objects: Array, prefix: String) -> String:
	var _used := {}
	for _raw in objects:
		if _raw is Dictionary:
			_used[str((_raw as Dictionary).get("id", ""))] = true
	var _index := objects.size()
	var _id := "%s_%d" % [prefix, _index]
	while _used.has(_id):
		_index += 1
		_id = "%s_%d" % [prefix, _index]
	return _id


# chebyshev .
static func Chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))
