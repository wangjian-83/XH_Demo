@tool
class_name AdventureMapGenerator
extends RefCounted

## 冒险地图随机生成器 , 按地形 , 最大连通陆块 , 区域 , 城镇与矿点及资源 , 怪物 , 宝箱的顺序生成 , 最后用 A* 生成道路 .
## 同一 seed 完全可复现；不依赖场景与 Kernel。编辑器插件和游戏内共用同一份 JSON。
## 地形编号与词表，景物/建筑关键字分组见 AdventureModelDefine。
## 预载同名模型类：不依赖编辑器的 global class 缓存。
@warning_ignore("shadowed_global_identifier")
# 预载冒险模型定义脚本, 提供地形编号和各类词表
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
# 预载交互形状脚本, 读取物件手画的红格蓝格
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
@warning_ignore("shadowed_global_identifier")
# 预载世界逻辑脚本, 用于树哈希等判断
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 独立布置组的纯规则脚本（编辑器窗口与生成器共用） .
const GROUP_LAYOUT := preload("res://Assets/Scripts/Adventure/GroupLayoutPlanner.gd")

# 组配置数据的 JSON 路径
const GROUPS_PATH := "res://Assets/Resources/MapData/groups.json"
# NPC 配置表的 JSON 路径
const NPCS_PATH := "res://Assets/Config/data/npcs.json"
# 敌人队伍配置表的 JSON 路径
const ENEMIES_PATH := "res://Assets/Config/data/enemies.json"
# 英雄角色配置表的 JSON 路径
const HEROES_PATH := "res://Assets/Config/data/heroes.json"
# 落组时换锚点的最大尝试次数, 每组都要整组落成, 80 次在大图上够用
const GROUP_ANCHOR_ATTEMPTS := 80

# 多少格陆地划成一个区域, 区域数不手填, 按面积自动摊
const ZONE_LAND_CELLS_DEFAULT := 10000
# 再小的图也至少切出两个区, 免得所有点位挤成一堆
const ZONE_MIN := 2
# 矿洞门前五格的偏移, 矿位需要这片空地
const MINE_FRONT_OFFSETS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(2, 0), Vector2i(0, 2), Vector2i(1, 1)]
# 每个区默认最多刷几座矿
const MINE_PER_ZONE_DEFAULT := 1
# 两座矿锚点的最小切比雪夫间距, 小于它就不放后一座
const MINE_SPACING_DEFAULT := 4
# 两团山最近距离不超过这么多格就补山融成一团
const RIDGE_MERGE_GAP_DEFAULT := 4
# 山脉缝合最多扫几轮, 每轮把够近的团对补平, 八轮足够收敛
const RIDGE_MERGE_ROUNDS := 8

# 大山占地的格偏移表, 除锚点外还盖住左上方一片
const MOUNTAIN_FOOTPRINT_BIG := [
	Vector2i(0, 0), Vector2i(-3, -3), Vector2i(-2, -3), Vector2i(-3, -2),
	Vector2i(-2, -2), Vector2i(-1, -2), Vector2i(-2, -1), Vector2i(-1, -1), Vector2i(0, -1),
]
# 小山占地的格偏移表, 只盖锚点和左上一格
const MOUNTAIN_FOOTPRINT_SMALL := [
	Vector2i(0, 0), Vector2i(-1, -1),
]

# 生成期山石立绘盖住的格, 键是格, 值是压着它的山石锚点数组
static var growMarks := PackedInt32Array()
# 水域盖章用的全局递增编号
static var growStamp := 0
# 山石立绘覆盖表, 键是格, 值是压着它的山石锚点数据
static var RockCover: Dictionary = {}


# 注入山石立绘覆盖表, 由外部在生成前调用
static func SetRockCover(cover: Dictionary) -> void:
	RockCover = cover


# 数据编辑器场景物体表里手画的山石占地, 键是场景物体键, 值是相对锚点的格偏移数组
static var manualMassFootprints: Dictionary = {}


# 注入手画的山石占地, 按物体类别逐个取障碍格
static func SetManualMassFootprints(shapes: Dictionary) -> void:
	manualMassFootprints = {}
	if shapes.is_empty():
		return
	# 遍历所有山石类别, 逐类读取手画的占地
	for _key in INTERACT_SHAPES.MASS_ART.keys():
		# 取出该类别当前的手画形状数据
		var _shape := INTERACT_SHAPES.ShapeOf(shapes, str(_key))
		if not INTERACT_SHAPES.HasBlocked(_shape):
			continue
		manualMassFootprints[str(_key)] = INTERACT_SHAPES.BlockedOf(_shape)


# 这一档山石在生成期算几格占地, 手画红格优先, 没画按常量表, 石头只封锚点那一格
static func MassFootprintOf(type: String, variant: String) -> Array:
	# 优先查手画占地, 找不到再走内置常量表
	var _manual: Variant = manualMassFootprints.get(
			INTERACT_SHAPES.MassKey(type, variant), null)
	if _manual is Array:
		# 复制一份手画偏移数组, 避免调用方改到缓存
		var _out: Array = (_manual as Array).duplicate()
		if not _out.has(Vector2i.ZERO):
			_out.append(Vector2i.ZERO)
		return _out
	if type == "mountain":
		return MOUNTAIN_FOOTPRINT_BIG if variant == "big" else MOUNTAIN_FOOTPRINT_SMALL
	return [Vector2i.ZERO]

# 同步生成入口, 内部把分步任务一口气跑完, 编辑器插件和测试不用改调用方式
static func Generate(options: Dictionary = {}) -> Dictionary:
	# 建一个分步生成任务, 同步循环把每一步跑完
	var _job: Variant = CreateJob(options)
	while not bool(_job.Done):
		_job.Step()
	return _job.Map


# 创建分步生成任务对象
static func CreateJob(options: Dictionary = {}) -> RefCounted:
	return load("res://Assets/Scripts/Adventure/MapGenJob.gd").new(options)


# 把地图写成 JSON 文件, 成功返回 true
static func SaveMap(map: Dictionary, path: String) -> bool:
	# 目标目录不存在时先递归建好
	var _dir := path.get_base_dir()
	if not _dir.is_empty() and not DirAccess.dir_exists_absolute(_dir):
		DirAccess.make_dir_recursive_absolute(_dir)
	# 打开目标文件准备写入地图 JSON
	var _file := FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		push_error("地图写入失败: " + path)
		return false
	_file.store_string(JSON.stringify(map, "\t"))
	_file.close()
	return true


# 从 JSON 文件读回地图, 顺手把地形和计数转成整数
static func LoadMap(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	# 整份读入 JSON 文本, 空内容直接当失败
	var _text := FileAccess.get_file_as_string(path)
	if _text.is_empty():
		return {}
	# 用 JSON 解析器读文本
	var _parser := JSON.new()
	if _parser.parse(_text) != OK or not (_parser.data is Dictionary):
		return {}
	# 解析结果不是字典也当失败
	var _map: Dictionary = _parser.data as Dictionary
	# 取出地形二维表并逐格转回整数
	var _tiles: Variant = _map.get("tiles", [])
	if _tiles is Array:
		# 逐行遍历地形表
		for _y in range((_tiles as Array).size()):
			# 当前行不是数组就跳过
			var _row: Variant = (_tiles as Array)[_y]
			if not (_row is Array):
				continue
			# 逐格遍历当前行
			for _x in range((_row as Array).size()):
				(_row as Array)[_x] = int((_row as Array)[_x])
	# 取出地形计数表并逐项转回整数
	var _counts: Variant = _map.get("counts", [])
	if _counts is Array:
		# 逐项把计数转换成整数
		for _i in range((_counts as Array).size()):
			(_counts as Array)[_i] = int((_counts as Array)[_i])
	return _map


# 统计地图概要, 包括尺寸, 区域数, 物件数和各类地形格数
static func Summary(map: Dictionary) -> Dictionary:
	# 取出地图里的全部物件
	var _objects: Array = map.get("objects", [])
	# 统计每种物件类型的数量
	var _byType: Dictionary = {}
	# 遍历物件并累加各类型计数
	for _raw in _objects:
		if _raw is Dictionary:
			# 读物件类型, 缺省记为空串
			var _type := str((_raw as Dictionary).get("type", ""))
			_byType[_type] = int(_byType.get(_type, 0)) + 1
	# 取出地形计数表
	var _counts: Array = map.get("counts", [])
	# 累计道路类地形的总格数
	var _pathCells := 0
	# 获得五种路地形各自的格数, 合计成道路总长
	for _terrain in range(ADVENTURE_MODEL_DEFINE.ROAD, ADVENTURE_MODEL_DEFINE.BRIDGE + 1):
		if _counts.size() > _terrain:
			_pathCells += int(_counts[_terrain])
	# 把尺寸, 人数, 区域数, 物件数和道路格数整理成摘要字典
	return {
		"width": int(map.get("width", 0)),
		"height": int(map.get("height", 0)),
		"players": int(map.get("players", 0)),
		# 再补上区域数, 物件数, 类型分布, 道路数和水岩格数
		"zones": (map.get("zones", []) as Array).size(),
		"objects": _objects.size(),
		"byType": _byType,
		"roads": _pathCells,
		"water": int(_counts[ADVENTURE_MODEL_DEFINE.WATER]) if _counts.size() > ADVENTURE_MODEL_DEFINE.WATER else 0,
		"rock": int(_counts[ADVENTURE_MODEL_DEFINE.ROCK]) if _counts.size() > ADVENTURE_MODEL_DEFINE.ROCK else 0,
	}


# 把地形编号转成中文名字, 越界时返回未知
static func TerrainName(terrain: int) -> String:
	if terrain >= 0 and terrain < ADVENTURE_MODEL_DEFINE.TERRAIN_NAMES.size():
		return str(ADVENTURE_MODEL_DEFINE.TERRAIN_NAMES[terrain])
	return "未知"


# 判断地形是不是可走的路, 包括土路, 砖石路, 石阶和城内石板地
static func IsPath(terrain: int) -> bool:
	return terrain >= ADVENTURE_MODEL_DEFINE.ROAD and terrain <= ADVENTURE_MODEL_DEFINE.BRIDGE


# 取物件的显示名字, 按类型走不同规则
static func ObjectName(obj: Dictionary) -> String:
	# 先看物件类型
	var _type := str(obj.get("type", ""))
	# 怪的显示名存在物件自己的 name 上（刷怪时按 enemyId 从敌人表取名）；
	# 这里先认它，免得同一只怪在悬停/遭遇里显示成类型统称。
	if _type == "monster" or _type == "npc":
		# 怪物和人物优先用物件自己存的名字
		var _own := str(obj.get("name", "")).strip_edges()
		if not _own.is_empty():
			return _own
	# 资源类物件按资源键取显示名
	var _resource := str(obj.get("resource", ""))
	if _type == "prop":
		return str(obj.get("name", "景物"))
	if _type == "cave":
		var _caveName := str(obj.get("name", "")).strip_edges()
		return _caveName if not _caveName.is_empty() else str(ADVENTURE_MODEL_DEFINE.OBJECT_NAMES["cave"])
	if _type == "mine":
		return str(ADVENTURE_MODEL_DEFINE.OBJECT_NAMES["mine"]) + "：" + str(ADVENTURE_MODEL_DEFINE.RESOURCE_NAMES.get(_resource, _resource))
	if _type == "resource":
		return str(ADVENTURE_MODEL_DEFINE.RESOURCE_NAMES.get(_resource, ADVENTURE_MODEL_DEFINE.OBJECT_NAMES["resource"]))
	return str(ADVENTURE_MODEL_DEFINE.OBJECT_NAMES.get(_type, _type))


# ------------------------------------------------------------------ 地形

# 新建一张全草地的空地形表
static func NewTiles(width: int, height: int) -> Array:
	# 新建空的二维地形表
	var _tiles: Array = []
	# 逐行铺草地
	for _y in range(height):
		# 当前行先建成空数组
		var _row: Array = []
		# 逐列补一个草地格
		for _x in range(width):
			_row.append(ADVENTURE_MODEL_DEFINE.GRASS)
		_tiles.append(_row)
	return _tiles


# 沿海岸线画一圈水, 最外圈固定是水, 往里按水域密度随机再吃进几圈
static func CarveCoastline(tiles: Array, width: int, height: int, rng: RandomNumberGenerator, density: float) -> void:
	# 离图边越近水域概率越高, 水域密度决定吃进几圈
	var _border := 1 + int(round(maxf(0.0, density) * 6.0))
	# 逐行扫描地图
	for _y in range(height):
		# 逐列扫描地图
		for _x in range(width):
			# 到图边的最小距离, 最外圈是 0
			var _edge: int = mini(mini(_x, _y), mini(width - 1 - _x, height - 1 - _y))
			if _edge == 0:
				SetTile(tiles, width, height, Vector2i(_x, _y), ADVENTURE_MODEL_DEFINE.WATER)
			elif _edge <= _border:
				# 往内每深一圈落水概率递减
				var _chance := 0.75 - 0.18 * float(_edge)
				if rng.randf() < _chance:
					SetTile(tiles, width, height, Vector2i(_x, _y), ADVENTURE_MODEL_DEFINE.WATER)


# 按水域密度算出整张图的目标水格数
const LAKE_SMALL_CELLS := 128 * 128
# 小图每块湖折算的水格数
const LAKE_CELLS_PER_BLOB := 12
# 按尺寸和水域密度算湖泊目标总格数
static func LakeTargetCells(width: int, height: int, density: float) -> int:
	density = clampf(density, 0.0, 1.0)
	if width * height > LAKE_SMALL_CELLS:
		return int(round(float(width * height) * density))
	# 小图按面积缩放湖泊规模, 限制在 0.6 到 2.4 倍
	var _scale := clampf(sqrt(float(width * height) / 4096.0), 0.6, 2.4)
	# 湖泊团数随密度变化, 最多 60 团
	var _count := clampi(int(round(density * 34.0 * _scale)), 0, 60)
	return _count * LAKE_CELLS_PER_BLOB


# 单块湖最多铺多少格, 大图按面积算并带随机浮动
static func LakeBlobBudget(width: int, height: int, rng: RandomNumberGenerator) -> int:
	if width * height <= LAKE_SMALL_CELLS:
		return rng.randi_range(6, 60)
	# 大图单湖预算跟面积成正比, 限制在 80 到 6000 格
	var _base := clampi(int(round(float(width * height) / 200.0)), 80, 6000)
	# 预算上下浮动三成, 湖大小不完全一样
	var _jitter := maxi(1, int(round(float(_base) * 0.3)))
	return maxi(24, _base + rng.randi_range(-_jitter, _jitter))


# 按目标水格数铺湖, 铺满就停, 成本只和要铺的格数有关
static func CarveLakes(tiles: Array, width: int, height: int, rng: RandomNumberGenerator, density: float) -> void:
	# 算出整张图要铺多少水格
	var _target := LakeTargetCells(width, height, density)
	if _target <= 0:
		return
	# 预留一部分水格用来挖连通湖的水道
	var _channelBudget := int(round(float(_target) * LAKE_CHANNEL_SHARE))
	# 剩下的是湖泊本体要铺的格数
	var _lakeTarget := _target - _channelBudget
	# 已铺好的湖格数
	var _painted := 0
	# 记录每块成功长出的湖, 后面连水道用
	var _centers: Array = []
	# 连续找不到干净起点的次数
	var _misses := 0
	# guard 只是防死循环：连续 200 次找不到干净落点就认为没地方了。
	while _painted < _lakeTarget and _misses < 200:
		# 本块湖最多铺这么多格, 同时别超过剩余目标
		var _budget := mini(_lakeTarget - _painted, LakeBlobBudget(width, height, rng))
		# 从随机起点长出一块湖
		var _grown := GrowWater(tiles, width, height, rng, _budget)
		if int(_grown["painted"]) >= 3:
			_centers.append(_grown)
			_painted += int(_grown["painted"])
			_misses = 0
		else:
			_misses += 1
	ConnectNearbyLakes(tiles, width, height, rng, _centers, _channelBudget)

# 从随机起点长出一块湖, 返回铺出的格数和湖格集合
static func GrowWater(tiles: Array, width: int, height: int, rng: RandomNumberGenerator, budget: int) -> Dictionary:
	if budget <= 0:
		return {"painted": 0, "cell": Vector2i(-1, -1)}
	# 小水洼从 3 格起算，大湖至少要铺到预算的八分之一（>=120 格），不然这次算没位置。
	@warning_ignore("integer_division")
	# 太小的湖不要, 大图单湖至少铺到预算的八分之一
	var _minAccept := 3 if budget <= 200 else maxi(120, budget / 8)
	# 地图总格数, 用作盖章数组长度
	var _total := width * height
	if growMarks.size() != _total:
		growMarks.resize(_total)
		growMarks.fill(0)
		growStamp = 0
	# 起点最多试 8 次，都不行就算这次没位置。
	for _attempt in range(8):
		# 随机挑一个离图边至少 3 格的起点横坐标
		var _x := rng.randi_range(3, width - 4)
		# 随机挑一个离图边至少 3 格的起点纵坐标
		var _y := rng.randi_range(3, height - 4)
		if not LakeSpotClean(tiles, width, height, Vector2i(_x, _y)):
			continue
		# 记录本湖起点, 成功时带回去
		var _start := Vector2i(_x, _y)
		# 本湖盖章 , 每轮编号加 1 , 邻居查戳即可 , 不再维护 5000 项的 own 字典 .
		growStamp += 1
		# 这一轮用的盖章编号。
		var _stamp := growStamp
		# 记录本湖改动的格, 不够大时回滚
		var _prevCells := PackedInt32Array()
		# 记录这些格原来的地形
		var _prevTerrain := PackedInt32Array()
		# 湖形由 1 个主芽和 0 到 3 个副芽组成 , 从多个点随机生长 .
		# 旧实现从单点做先进先出的 4 邻泛洪，长出来是曼哈顿菱形；等距投影后正好是一个屏幕方块。
		var _seeds: Array = [_start]
		# 小图只长一个主芽, 大图再撒 1 到 3 个副芽
		var _lobeCount := 1 if budget <= 200 else rng.randi_range(2, 4)
		# 副芽撒在主芽周围多大范围内
		var _lobeRadius := maxi(3, int(round(sqrt(float(budget)) * 0.5)))
		# 逐个生成副芽
		for _li in range(1, _lobeCount):
			# 副芽横坐标在主芽附近随机, 不超出边距
			var _sx := clampi(_x + rng.randi_range(-_lobeRadius, _lobeRadius), 3, width - 4)
			# 副芽纵坐标在主芽附近随机, 不超出边距
			var _sy := clampi(_y + rng.randi_range(-_lobeRadius, _lobeRadius), 3, height - 4)
			# 副芽落点格
			var _extraSeed := Vector2i(_sx, _sy)
			if LakeSpotClean(tiles, width, height, _extraSeed):
				_seeds.append(_extraSeed)
		# 本湖已经铺出的水格数
		var _painted := 0
		# 待扩张的边界格队列
		var _frontier := PackedInt32Array()
		# 先把主芽和副芽都落成水格
		for _rawSeed in _seeds:
			# 当前芽的位置
			var _seedCell: Vector2i = _rawSeed
			# 转成一维编号, 用来查盖章
			var _seedIndex := _seedCell.y * width + _seedCell.x
			if growMarks[_seedIndex] == _stamp:
				continue
			if int(tiles[_seedCell.y][_seedCell.x]) == ADVENTURE_MODEL_DEFINE.WATER:
				continue
			_prevCells.append(_seedIndex)
			# 把这些格记进回滚表并改成水, 同时盖章并推入边界队列
			_prevTerrain.append(int(tiles[_seedCell.y][_seedCell.x]))
			tiles[_seedCell.y][_seedCell.x] = ADVENTURE_MODEL_DEFINE.WATER
			growMarks[_seedIndex] = _stamp
			_painted += 1
			_frontier.append(_seedIndex)
		# 随机挑边界格扩张（Eden 生长）：轮廓起毛，带湾和尖角，不再是对称圆/菱形。
		while _frontier.size() > 0 and _painted < budget:
			# 随机挑一个边界格来扩张
			var _pick := rng.randi_range(0, _frontier.size() - 1)
			# 取出该边界格的一维编号
			var _index := _frontier[_pick]
			_frontier[_pick] = _frontier[_frontier.size() - 1]
			_frontier.resize(_frontier.size() - 1)
			@warning_ignore("integer_division")
			# 还原成二维纵坐标
			var _cy := _index / width
			# 还原成二维横坐标
			var _cx := _index - _cy * width
			# 四个可扩张方向, 下一步会打乱顺序
			var _dirs: Array = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
			# 用传入的 rng 打乱：同种子必须长出同一张图，不能吃全局随机。
			for _k in range(_dirs.size() - 1, 0, -1):
				# 随机选一个交换位置, 洗出随机方向序
				var _swap := rng.randi_range(0, _k)
				# 临时变量用于交换
				var _tmp: Variant = _dirs[_k]
				_dirs[_k] = _dirs[_swap]
				_dirs[_swap] = _tmp
			# 四个方向逐个尝试扩张
			for _dir in _dirs:
				if _painted >= budget:
					break
				# 方向横分量
				var _dx: int = (_dir as Vector2i).x
				# 方向纵分量
				var _dy: int = (_dir as Vector2i).y
				# 邻格横坐标
				var _nx: int = _cx + _dx
				# 邻格纵坐标
				var _ny: int = _cy + _dy
				# 等价 LakeCellOk：留 1 格边距，不压山岩/路/已有水。
				if _nx < 1 or _ny < 1 or _nx >= width - 1 or _ny >= height - 1:
					continue
				# 邻格的一维编号
				var _nindex := _ny * width + _nx
				# 邻格当前地形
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
			# 本湖太小, 把改过的格恢复原样
			for _i in range(_prevCells.size()):
				# 取出要回滚的格编号
				var _index2 := _prevCells[_i]
				@warning_ignore("integer_division")
				# 还原回滚格的纵坐标
				var _ry := _index2 / width
				tiles[_ry][_index2 - _ry * width] = _prevTerrain[_i]
			continue
		# 收集本湖所有格, 供水道检测判断归属
		var _cells: Dictionary = {}
		# 把本湖铺过的格登记成集合
		for _i in range(_prevCells.size()):
			# 取出当前格编号
			var _index3 := _prevCells[_i]
			@warning_ignore("integer_division")
			# 还原当前格纵坐标
			var _cy3 := _index3 / width
			_cells[Vector2i(_index3 - _cy3 * width, _cy3)] = true
		return {"painted": _painted, "cell": _start, "cells": _cells}
	return {"painted": 0, "cell": Vector2i(-1, -1), "cells": {}}


# 候选格四邻里有没有不属于本湖的水, 图外按水算, 海和别的湖都算
static func TouchesForeignWater(tiles: Array, width: int, height: int, cell: Vector2i, own: Dictionary) -> bool:
	# 检查四个相邻方向
	for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		# 相邻格的坐标
		var _probe: Vector2i = cell + (_dir as Vector2i)
		if own.has(_probe):
			continue
		if _probe.x < 0 or _probe.y < 0 or _probe.x >= width or _probe.y >= height:
			return true
		if int(tiles[_probe.y][_probe.x]) == ADVENTURE_MODEL_DEFINE.WATER:
			return true
	return false


# 起点是否干净, 本格与 3x3 内不能有山岩, 也不能贴已有水
static func LakeSpotClean(tiles: Array, width: int, height: int, cell: Vector2i) -> bool:
	# 先查起点周围 3x3 内有没有山岩, 水或路
	for _dy in range(-1, 2):
		# 逐列扫过 3x3 范围
		for _dx in range(-1, 2):
			# 当前检查的格
			var _probe := cell + Vector2i(_dx, _dy)
			# 取该格地形
			var _terrain := TerrainAt(tiles, width, height, _probe)
			if _terrain == ADVENTURE_MODEL_DEFINE.ROCK or _terrain == ADVENTURE_MODEL_DEFINE.WATER or IsPath(_terrain):
				return false
	# 再查 5x5 范围内有没有已有水面
	for _dy in range(-2, 3):
		# 逐列扫过 5x5 范围
		for _dx in range(-2, 3):
			if TerrainAt(tiles, width, height, cell + Vector2i(_dx, _dy)) == ADVENTURE_MODEL_DEFINE.WATER:
				return false
	return true


# 单个水格是否可铺, 不压山岩, 路和已有水面, 且留 1 格边距不贴海
static func LakeCellOk(tiles: Array, width: int, height: int, cell: Vector2i) -> bool:
	if cell.x < 1 or cell.y < 1 or cell.x >= width - 1 or cell.y >= height - 1:
		return false
	# 取目标格地形
	var _terrain := int(tiles[cell.y][cell.x])
	if _terrain == ADVENTURE_MODEL_DEFINE.ROCK or _terrain == ADVENTURE_MODEL_DEFINE.WATER or IsPath(_terrain):
		return false
	return true


# 判断水道候选格能不能挖, 不贴已有水也不压山和路
static func ChannelCellOk(tiles: Array, width: int, height: int, cell: Vector2i,
		aWater: Dictionary, bWater: Dictionary) -> bool:
	if aWater.has(cell) or bWater.has(cell):
		return false
	if not LakeCellOk(tiles, width, height, cell):
		return false
	# 检查 3x3 邻域
	for _dy in range(-1, 2):
		# 逐列扫过 3x3
		for _dx in range(-1, 2):
			if _dx == 0 and _dy == 0:
				continue
			# 邻格坐标
			var _probe: Vector2i = cell + Vector2i(_dx, _dy)
			if aWater.has(_probe) or bWater.has(_probe):
				continue
			if _probe.x < 0 or _probe.y < 0 or _probe.x >= width or _probe.y >= height:
				return false
			if int(tiles[_probe.y][_probe.x]) == ADVENTURE_MODEL_DEFINE.WATER:
				return false
	return true


# 统计地图上已有的水格数, 海和湖都算
static func CountWater(tiles: Array, width: int, height: int) -> int:
	# 水格计数器
	var _total := 0
	# 逐行扫描
	for _y in range(height):
		# 当前行地形
		var _row: Array = tiles[_y]
		# 逐格判断是不是水
		for _x in range(width):
			if int(_row[_x]) == ADVENTURE_MODEL_DEFINE.WATER:
				_total += 1
	return _total


# 两湖之间允许连水道的最大切比雪夫距离
const LAKE_LINK_DIST := 14
# 单块湖最多连出几条水道
const LAKE_LINK_MAX := 2
# 水道条数下限, 实际上限按地图面积在上下限之间取
const LAKE_LINK_TOTAL_MIN := 4
# 水道条数上限, 按地图面积取, 1024 见方约 20 条
const LAKE_LINK_TOTAL_MAX := 20
# 挖水道的预算占总水格的比例
const LAKE_CHANNEL_SHARE := 0.08
# 把距离够近的湖两两用窄水道连起来
static func ConnectNearbyLakes(tiles: Array, width: int, height: int, rng: RandomNumberGenerator, centers: Array, budget: int = 0) -> int:
	if centers.size() < 2:
		return 0
	# 水道总条数上限随地图尺寸变化
	var _maxLinks := clampi(int(round(sqrt(float(width * height)) / 50.0)), LAKE_LINK_TOTAL_MIN, LAKE_LINK_TOTAL_MAX)
	# 空间分桶：每格只扫自己周围 3×3 桶，总成本跟湖数线性相关，不做全表两两配对。
	var _buckets: Dictionary = {}
	# 先把每块湖按所在格分进空间桶
	for _i in range(centers.size()):
		# 当前湖的起点格
		var _cell: Vector2i = (centers[_i] as Dictionary)["cell"]
		@warning_ignore("integer_division")
		# 它属于哪个桶, 桶边长按湖间距算
		var _bucket := Vector2i(_cell.x / LAKE_LINK_DIST, _cell.y / LAKE_LINK_DIST)
		if not _buckets.has(_bucket):
			_buckets[_bucket] = []
		(_buckets[_bucket] as Array).append(_i)
	# 已经连过水道的湖对
	var _linked: Dictionary = {}
	# 已经挖出的水道格数
	var _carvedTotal := 0
	# 逐块湖尝试和附近的湖连水道
	for _i in range(centers.size()):
		if _linked.size() >= _maxLinks:
			break
		if budget > 0 and _carvedTotal >= budget:
			break
		# 当前湖的起点格
		var _aCell: Vector2i = (centers[_i] as Dictionary)["cell"]
		@warning_ignore("integer_division")
		# 当前湖所在的桶坐标
		var _origin := Vector2i(_aCell.x / LAKE_LINK_DIST, _aCell.y / LAKE_LINK_DIST)
		# 收集附近能连的湖
		var _candidates: Array = []
		# 扫上下三行桶
		for _by in range(-1, 2):
			# 扫左右三列桶
			for _bx in range(-1, 2):
				# 当前要查的桶
				var _bucket := _origin + Vector2i(_bx, _by)
				if not _buckets.has(_bucket):
					continue
				# 桶里每块湖都算距离
				for _raw in (_buckets[_bucket] as Array):
					# 对方的湖序号
					var _j := int(_raw)
					if _j == _i:
						continue
					# 两湖起点的切比雪夫距离
					var _distance := Chebyshev(_aCell, (centers[_j] as Dictionary)["cell"])
					if _distance <= LAKE_LINK_DIST:
						_candidates.append({"j": _j, "d": _distance})
		_candidates.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(x["d"]) < int(y["d"]))
		# 当前湖已经连出的水道数
		var _aLinks := 0
		# 按距离从近到远尝试连线
		for _candidate in _candidates:
			if _aLinks >= LAKE_LINK_MAX:
				break
			if budget > 0 and _carvedTotal >= budget:
				break
			# 对方湖序号
			var _j := int(_candidate["j"])
			# 湖对的唯一键, 小的在前
			var _key := "%d:%d" % [mini(_i, _j), maxi(_i, _j)]
			if _linked.has(_key):
				continue
			# 对方湖的起点格
			var _bCell: Vector2i = (centers[_j] as Dictionary)["cell"]
			# 当前湖的格集合
			var _aWater: Dictionary = (centers[_i] as Dictionary).get("cells", {})
			# 对方湖的格集合
			var _bWater: Dictionary = (centers[_j] as Dictionary).get("cells", {})
			# 还能挖多少格水道
			var _remaining := 0 if budget <= 0 else budget - _carvedTotal
			# 真正挖出的水道格数
			var _carved := CarveChannel(tiles, width, height, rng, _aCell, _bCell, _remaining, _aWater, _bWater)
			if _carved > 0:
				_linked[_key] = true
				_aLinks += 1
				_carvedTotal += _carved
	return _carvedTotal


# 两湖之间挖一条 1 到 2 格宽的水道, 沿直线走并带点弯曲
static func CarveChannel(tiles: Array, width: int, height: int, rng: RandomNumberGenerator,
		from: Vector2i, to: Vector2i, limit: int = 0,
		aWater: Dictionary = {}, bWater: Dictionary = {}) -> int:
	# 已挖出的水道格数
	var _carved := 0
	# 当前推进到的格
	var _cell := from
	# 步数上限, 防止走不出去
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
				# 随机选下侧或右侧加宽一格
				var _side := _cell + Vector2i(0, 1) if rng.randf() < 0.5 else _cell + Vector2i(1, 0)
				if ChannelCellOk(tiles, width, height, _side, aWater, bWater):
					SetTile(tiles, width, height, _side, ADVENTURE_MODEL_DEFINE.WATER)
					_carved += 1
		# 横坐标往目标走的方向
		var _dx := signi(to.x - _cell.x)
		# 纵坐标往目标走的方向
		var _dy := signi(to.y - _cell.y)
		# 主方向优先，偶尔走副方向，水带就自然弯。
		if rng.randf() < 0.5:
			if _dx != 0:
				_cell.x += _dx
			elif _dy != 0:
				_cell.y += _dy
		else:
			# 副方向优先, 先动纵坐标再动横坐标
			if _dy != 0:
				_cell.y += _dy
			elif _dx != 0:
				_cell.x += _dx
		if _cell.x < 1 or _cell.y < 1 or _cell.x >= width - 1 or _cell.y >= height - 1:
			return _carved
	return _carved


# 按密度铺山岩, 一条条随机游走的岩链, 可加厚
static func CarveRock(tiles: Array, width: int, height: int, rng: RandomNumberGenerator, density: float) -> void:
	# 山岩目标格数, 占地图面积按密度取
	var _target := int(round(float(width * height) * clampf(density, 0.0, 0.85)))
	# 已铺山岩格数
	var _painted := 0
	# 防止死循环的尝试计数
	var _guard := 0
	while _painted < _target and _guard < 8000:
		_guard += 1
		# 每段山岩链的随机起点
		var _cell := Vector2i(rng.randi_range(2, width - 3), rng.randi_range(2, height - 3))
		# 这条链连续走多少步
		var _length := rng.randi_range(8, 20)
		# 沿链逐步铺山岩
		for _step in range(_length):
			# 当前格地形
			var _terrain := TerrainAt(tiles, width, height, _cell)
			if _terrain != ADVENTURE_MODEL_DEFINE.WATER and _terrain != ADVENTURE_MODEL_DEFINE.ROCK:
				SetTile(tiles, width, height, _cell, ADVENTURE_MODEL_DEFINE.ROCK)
				_painted += 1
				if rng.randf() < 0.45:
					# 随机往旁边加厚一格
					var _side := _cell + (Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1)))
					# 旁边格的地形
					var _sideTerrain := TerrainAt(tiles, width, height, _side)
					if _sideTerrain != ADVENTURE_MODEL_DEFINE.WATER and _sideTerrain != ADVENTURE_MODEL_DEFINE.ROCK:
						SetTile(tiles, width, height, _side, ADVENTURE_MODEL_DEFINE.ROCK)
						_painted += 1
			# 随机选一个方向继续走
			var _dir: Vector2i = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN][rng.randi_range(0, 3)]
			_cell += _dir
			if _cell.x < 1 or _cell.y < 1 or _cell.x >= width - 1 or _cell.y >= height - 1:
				break


# 按密度铺森林, 用圆形斑块铺满目标格数
static func CarveForest(tiles: Array, width: int, height: int, rng: RandomNumberGenerator, density: float) -> void:
	# 森林目标格数, 按面积和密度算
	var _target := int(round(float(width * height) * clampf(density, 0.0, 0.85)))
	# 已铺森林格数
	var _painted := 0
	# 防止死循环的尝试计数
	var _guard := 0
	while _painted < _target and _guard < 8000:
		_guard += 1
		# 每块森林斑块的随机中心
		var _center := Vector2i(rng.randi_range(2, width - 3), rng.randi_range(2, height - 3))
		_painted += Blob(tiles, width, height, _center, rng.randi_range(3, 6), ADVENTURE_MODEL_DEFINE.FOREST, rng, 0.8, true)


# 撒几片小土块, 数量随地图面积增加
static func CarveDirt(tiles: Array, width: int, height: int, rng: RandomNumberGenerator) -> void:
	@warning_ignore("integer_division")
	# 土块数量随地图面积增加, 至少 2 块
	var _patches := maxi(2, int(width * height / 500))
	# 每块土放一小片
	for _i in range(_patches):
		# 土块随机中心
		var _center := Vector2i(rng.randi_range(3, width - 4), rng.randi_range(3, height - 4))
		Blob(tiles, width, height, _center, rng.randi_range(3, 5), ADVENTURE_MODEL_DEFINE.DIRT, rng, 0.75, true)


# 在指定中心画一块圆形斑块, 返回改动格数
static func Blob(tiles: Array, width: int, height: int, center: Vector2i, radius: int, terrain: int, rng: RandomNumberGenerator, chance: float, skipWater: bool) -> int:
	# 已铺格数
	var _painted := 0
	# 纵向扫过圆形范围
	for _dy in range(-radius, radius + 1):
		# 横向扫过圆形范围
		for _dx in range(-radius, radius + 1):
			if _dx * _dx + _dy * _dy > radius * radius:
				continue
			if rng.randf() > chance:
				continue
			# 当前要判断的格
			var _cell := Vector2i(center.x + _dx, center.y + _dy)
			if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
				continue
			if skipWater and int(tiles[_cell.y][_cell.x]) in [ADVENTURE_MODEL_DEFINE.WATER, ADVENTURE_MODEL_DEFINE.ROCK]:
				continue
			# 已经是目标地形就跳过, 否则写入并计数
			if int(tiles[_cell.y][_cell.x]) == terrain:
				continue
			SetTile(tiles, width, height, _cell, terrain)
			_painted += 1
	return _painted


# 往地形表写一格地形, 越界就忽略
static func SetTile(tiles: Array, width: int, height: int, cell: Vector2i, terrain: int) -> void:
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return
	tiles[cell.y][cell.x] = terrain


# 读某格地形, 越界按水处理
static func TerrainAt(tiles: Array, width: int, height: int, cell: Vector2i) -> int:
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return ADVENTURE_MODEL_DEFINE.WATER
	return int(tiles[cell.y][cell.x])


# 判断地形是不是可行走, 水和山岩不可走
static func Walkable(terrain: int) -> bool:
	return terrain != ADVENTURE_MODEL_DEFINE.WATER and terrain != ADVENTURE_MODEL_DEFINE.ROCK


# 判断某格周围指定边距内是否都没有水
static func DryAround(tiles: Array, width: int, height: int, cell: Vector2i, margin: int) -> bool:
	# 纵向扫过以目标格为中心的正方形
	for _dy in range(-margin, margin + 1):
		# 横向扫过正方形
		for _dx in range(-margin, margin + 1):
			if TerrainAt(tiles, width, height, cell + Vector2i(_dx, _dy)) == ADVENTURE_MODEL_DEFINE.WATER:
				return false
	return true


# 生成期给建筑留的空档, 按建筑立绘系数等比例放大, 离水和离出生点的净空也跟着放大, 否则放大的房子会互相压着
static func ArtGap(cells: int) -> int:
	return int(round(float(cells) * ADVENTURE_MODEL_DEFINE.BUILDING_ART_SCALE))


# 判断某格 3x3 邻域内有没有水, 图外不算水
static func DryRing(tiles: Array, width: int, height: int, cell: Vector2i) -> bool:
	# 纵向扫 3x3
	for _dy in range(-1, 2):
		# 横向扫 3x3
		for _dx in range(-1, 2):
			# 邻格横坐标
			var _nx: int = cell.x + _dx
			# 邻格纵坐标
			var _ny: int = cell.y + _dy
			if _nx < 0 or _ny < 0 or _nx >= width or _ny >= height:
				continue
			if int(tiles[_ny][_nx]) == ADVENTURE_MODEL_DEFINE.WATER:
				return false
	return true


# 用距离场判断某格周围指定边距内是否都没有水
static func DryAroundField(dist: PackedInt32Array, width: int, height: int, cell: Vector2i, margin: int) -> bool:
	if cell.x < margin or cell.y < margin or cell.x >= width - margin or cell.y >= height - margin:
		return false
	return dist[cell.y * width + cell.x] > margin


# 走路消耗, 森林算 2, 其余算 1
static func MoveCost(terrain: int) -> float:
	if terrain == ADVENTURE_MODEL_DEFINE.FOREST:
		return 2.0
	return 1.0


# ------------------------------------------------------------------ 陆块 / 区域

# 把两个整数坐标和种子混成一个 0 到 1 之间的伪随机数
static func Hash01(x: int, y: int, seedValue: int) -> float:
	# 三个坐标合成一个整数种子
	var _n: int = x * 374761393 + y * 668265263 + seedValue * 1442695041
	_n = (_n ^ (_n >> 13)) * 1274126177
	_n = _n ^ (_n >> 16)
	return float(absi(_n) % 1000003) / 1000003.0


# 二维值噪声, 用四次平滑插值
static func ValueNoise(x: float, y: float, seedValue: int) -> float:
	# 网格左下角横坐标
	var _xi := floori(x)
	# 网格左下角纵坐标
	var _yi := floori(y)
	# 横坐标小数部分
	var _xf := x - float(_xi)
	# 纵坐标小数部分
	var _yf := y - float(_yi)
	# 平滑曲线把小数横坐标变成插值权重
	var _u := _xf * _xf * (3.0 - 2.0 * _xf)
	# 平滑曲线把小数纵坐标变成插值权重
	var _v := _yf * _yf * (3.0 - 2.0 * _yf)
	# 左下角随机值
	var _a := Hash01(_xi, _yi, seedValue)
	# 右下角随机值
	var _b := Hash01(_xi + 1, _yi, seedValue)
	# 左上角随机值
	var _c := Hash01(_xi, _yi + 1, seedValue)
	# 右上角随机值
	var _d := Hash01(_xi + 1, _yi + 1, seedValue)
	return lerpf(lerpf(_a, _b, _u), lerpf(_c, _d, _u), _v)


# 分形噪声, 叠四层值噪声
static func Fbm(x: float, y: float, seedValue: int) -> float:
	# 累加各层噪声
	var _total := 0.0
	# 第一层振幅
	var _amp := 0.5
	# 第一层频率
	var _freq := 1.0
	# 叠四层噪声, 每层频率翻倍振幅减半
	for _i in range(4):
		_total += ValueNoise(x * _freq, y * _freq, seedValue + _i * 101) * _amp
		_freq *= 2.0
		_amp *= 0.5
	return _total




# 填掉被山岩围住的小块可行走区域
static func FillDryPockets(tiles: Array, width: int, height: int, fast: bool = false) -> void:
	if fast:
		# >256² 分档：共用 int 索引连通块标注（次序与字典版一致），主块判定与回填规则不变。
		var _labeled := LabelWalkable(tiles, width, height)
		# 取连通块列表
		var _fastGroups: Array = _labeled["groups"]
		if _fastGroups.size() <= 1:
			return
		# 找最大的连通块
		var _fastMain := 0
		# 逐块比较大小
		for _i in range(_fastGroups.size()):
			if (_fastGroups[_i] as Array).size() > (_fastGroups[_fastMain] as Array).size():
				_fastMain = _i
		# 除最大块外全填成山岩
		for _i in range(_fastGroups.size()):
			if _i == _fastMain:
				continue
			# 这块里的格改成山岩
			for _cell in _fastGroups[_i]:
				tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.ROCK
		return
	# 记录哪些格已经扫过
	var _seen: Dictionary = {}
	# 收集所有可行走连通块
	var _groups: Array = []
	# 逐行扫描地图
	for _y in range(height):
		# 逐列扫描地图
		for _x in range(width):
			# 当前格坐标
			var _start := Vector2i(_x, _y)
			if _seen.has(_start) or not Walkable(int(tiles[_y][_x])):
				continue
			# 当前连通块包含的格
			var _cells: Array = []
			# 广度优先搜索队列
			var _queue: Array = [_start]
			# 队列读取位置
			var _head := 0
			_seen[_start] = true
			while _head < _queue.size():
				# 队首格
				var _cell: Vector2i = _queue[_head]
				_head += 1
				_cells.append(_cell)
				# 向四个相邻方向扩散
				for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					# 邻格坐标
					var _next: Vector2i = _cell + _dir
					if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
						continue
					if _seen.has(_next) or not Walkable(int(tiles[_next.y][_next.x])):
						continue
					# 没走过的可走邻格标记已访问并入队
					_seen[_next] = true
					_queue.append(_next)
			_groups.append(_cells)
	if _groups.size() <= 1:
		return
	# 最大连通块的序号
	var _main := 0
	# 逐块比较大小找出主块
	for _i in range(_groups.size()):
		if (_groups[_i] as Array).size() > (_groups[_main] as Array).size():
			_main = _i
	# 其余小连通块全部填成山岩
	for _i in range(_groups.size()):
		if _i == _main:
			continue
		# 小碎块里的格改成山岩
		for _cell in _groups[_i]:
			tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.ROCK


# 清空英雄出生点周围, 山岩改草地, 移走挡路的山石景物
static func ClearStartArea(tiles: Array, width: int, height: int, starts: Array, objects: Array) -> void:
	if starts.is_empty():
		return
	# 记录已清空的格
	var _cleared: Dictionary = {}
	# 遍历每个英雄起点
	for _rawStart in starts:
		if not (_rawStart is Dictionary):
			continue
		# 取起点里的英雄信息
		var _hero: Dictionary = (_rawStart as Dictionary).get("hero", {})
		# 英雄落点横坐标
		var _cx := int(_hero.get("x", -1))
		# 英雄落点纵坐标
		var _cy := int(_hero.get("y", -1))
		if _cx < 0 or _cy < 0:
			continue
		# 纵向扫过清场半径
		for _dy in range(-ArtGap(2), ArtGap(2) + 1):
			# 横向扫过清场半径
			for _dx in range(-ArtGap(2), ArtGap(2) + 1):
				# 当前清场格
				var _cell := Vector2i(_cx + _dx, _cy + _dy)
				if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
					continue
				_cleared[_cell] = true
				if int(tiles[_cell.y][_cell.x]) == ADVENTURE_MODEL_DEFINE.ROCK:
					tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.GRASS
	if _cleared.is_empty():
		return
	# 过滤后保留的物件
	var _kept: Array = []
	# 逐个检查物件要不要移走
	for _raw in objects:
		if not (_raw is Dictionary):
			_kept.append(_raw)
			continue
		# 当前物件
		var _obj: Dictionary = _raw
		# 物件类型
		var _type := str(_obj.get("type", ""))
		if _type == "town":
			_kept.append(_obj)
			continue
		# 物件所在格
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		# 会挡路的物件类型
		var _blocking := _type == "mountain" or _type == "rock" or (_type == "prop" and bool(_obj.get("block", false)))
		if _cleared.has(_cell) and _blocking:
			continue
		_kept.append(_obj)
	objects.clear()
	objects.append_array(_kept)


# 随机挑一个可行走的陆地格, 找不到返回负坐标
static func RandomLandCell(tiles: Array, width: int, height: int, rng: RandomNumberGenerator) -> Vector2i:
	# 最多随机试 80 次找陆地格
	for _attempt in range(80):
		# 随机横坐标, 避开图边 2 格
		var _x := rng.randi_range(2, width - 3)
		# 随机纵坐标, 避开图边 2 格
		var _y := rng.randi_range(2, height - 3)
		# 该格地形
		var _terrain := int(tiles[_y][_x])
		if _terrain != ADVENTURE_MODEL_DEFINE.WATER and _terrain != ADVENTURE_MODEL_DEFINE.ROCK:
			return Vector2i(_x, _y)
	return Vector2i(-1, -1)


# 挖山脉, 沿平滑转向的长链行走, 可加厚, 可分支, 可在旧链端点续接
static func CarveMountains(tiles: Array, width: int, height: int, rng: RandomNumberGenerator) -> Array:
	# 生成的山和石物件列表
	var _result: Array = []
	# 已画过的山锚点, 防止重复落子
	var _painted: Dictionary = {}
	# 地图对角线长度, 用来定山链长度
	var _extent := Vector2(float(width), float(height)).length()
	# 统计可行走陆地总格数
	var _walkableCells := 0
	# 逐行扫描
	for _y in range(height):
		# 逐格判断是否可行走
		for _x in range(width):
			if Walkable(int(tiles[_y][_x])):
				_walkableCells += 1
	# 山链条数随陆地面积变多, 限制在 3 到 14 条
	var _chainCount := clampi(int(round(float(_walkableCells) / 800.0)), 3, 14)
	# 记录已画山链的端点, 后面可在端点旁续画
	var _ends: Array = []
	# 一条条画山链
	for _chainIndex in range(_chainCount):
		# 本次山链起点
		var _start := RidgeStart(tiles, width, height, rng, _ends)
		if _start.x < 0:
			continue
		# 本次山链的远处目标点
		var _target := RidgeTarget(_start, width, height, rng, _extent)
		# 画完整条链, 返回末端格
		var _end := WalkRidge(tiles, width, height, rng, _result, _painted, _chainIndex, _start, _target, 0)
		if _end.x >= 0:
			_ends.append(_end)
	# 地图面积
	var _area := width * height
	# 随机撒一些孤立石块, 数量随面积增加
	for _i in range(clampi(int(round(float(_area) / 220.0)), 6, 120)):
		# 落石随机格, 找不到陆地就跳过
		var _cell := RandomLandCell(tiles, width, height, rng)
		if _cell.x < 0:
			continue
		tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.ROCK
		# 记一条孤立石物件, 七成用石堆群外观
		_result.append({
			"id": "rock_%d" % _result.size(),
			"type": "rock",
			"x": _cell.x,
			"y": _cell.y,
			"variant": "group" if rng.randf() < 0.7 else "one",
		})
	# 石堆群由 2 到 4 个格子连在一起 , 视觉上更密 .
	for _cluster in range(clampi(int(round(float(_area) / 1500.0)), 2, 32)):
		# 石堆群的起点格
		var _cursor := RandomLandCell(tiles, width, height, rng)
		if _cursor.x < 0:
			continue
		# 石堆由 2 到 4 格相连的石块组成
		for _step in range(rng.randi_range(2, 4)):
			if _cursor.x < 1 or _cursor.y < 1 or _cursor.x >= width - 1 or _cursor.y >= height - 1:
				break
			# 当前格地形
			var _terrain := int(tiles[_cursor.y][_cursor.x])
			if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
				break
			tiles[_cursor.y][_cursor.x] = ADVENTURE_MODEL_DEFINE.ROCK
			# 把这格改成山岩并记一条石堆石块
			_result.append({
				"id": "rock_%d" % _result.size(),
				"type": "rock",
				"x": _cursor.x,
				"y": _cursor.y,
				"variant": "group",
			})
			# 随机往 8 邻挪一格继续堆下一块
			_cursor += Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
	OpenMountainPassages(tiles, width, height, _result)
	return _result


# 沉掉孤立小陆块和海上孤岩, 保证只有一块连通陆地
static func SinkIslands(tiles: Array, width: int, height: int, fast: bool = false) -> void:
	if fast:
		# >256² 分档：可行走连通块与海上孤岩两趟都换 int 索引 BFS，沉岛规则与字典版逐条一致。
		var _labeled := LabelWalkable(tiles, width, height)
		# 取可行走连通块列表
		var _groups: Array = _labeled["groups"]
		if _groups.size() > 1:
			# 最大连通块的序号
			var _main := 0
			# 逐块比较大小
			for _i in range(_groups.size()):
				if (_groups[_i] as Array).size() > (_groups[_main] as Array).size():
					_main = _i
			# 其余小碎块沉到水里
			for _i in range(_groups.size()):
				# 只沉掉 1 到 7 格的小碎块 , 成规模的岛屿保留 , 后面用石桥连起来 .
				if _i == _main or (_groups[_i] as Array).size() >= 8:
					continue
				# 碎块里的格改成水
				for _cell in _groups[_i]:
					tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.WATER
		# 海上孤岩：整簇 ROCK 都不挨可行走陆地，也沉成水面
		var _total := width * height
		# 记录孤岩簇是否扫过, 按一维编号存
		var _visited := PackedByteArray()
		_visited.resize(_total)
		# 广度优先队列, 容量等于地图格数
		var _queue := PackedInt32Array()
		_queue.resize(_total)
		# 逐行找海上孤岩的起点
		for _y in range(height):
			# 逐列找海上孤岩的起点
			for _x in range(width):
				# 起点的编号
				var _start := _y * width + _x
				if _visited[_start] != 0 or int(tiles[_y][_x]) != ADVENTURE_MODEL_DEFINE.ROCK:
					continue
				# 当前这簇孤岩包含的格
				var _cluster: Array = []
				# 队列读取位置
				var _head := 0
				# 队列写入位置
				var _tail := 0
				# 这簇孤岩有没有挨着可行走陆地
				var _touchesLand := false
				_visited[_start] = 1
				_queue[_tail] = _start
				_tail += 1
				while _head < _tail:
					# 队首的一维编号
					var _index := _queue[_head]
					_head += 1
					@warning_ignore("integer_division")
					# 还原纵坐标
					var _cy := _index / width
					# 还原横坐标
					var _cx := _index - _cy * width
					_cluster.append(Vector2i(_cx, _cy))
					# 孤岩按 8 邻域扩簇
					for _dy in range(-1, 2):
						# 逐列检查 8 邻域
						for _dx in range(-1, 2):
							if _dx == 0 and _dy == 0:
								continue
							# 邻格横坐标
							var _nx := _cx + _dx
							# 邻格纵坐标
							var _ny := _cy + _dy
							if _nx < 0 or _ny < 0 or _nx >= width or _ny >= height:
								continue
							# 邻格地形
							var _terrain := int(tiles[_ny][_nx])
							if _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
								# 邻格一维编号
								var _nindex := _ny * width + _nx
								if _visited[_nindex] == 0:
									_visited[_nindex] = 1
									_queue[_tail] = _nindex
									_tail += 1
							elif _terrain != ADVENTURE_MODEL_DEFINE.WATER:
								_touchesLand = true
				if not _touchesLand:
					# 整簇孤岩都沉成水
					for _cell in _cluster:
						tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.WATER
		return
	# 记录哪些格已归入连通块
	var _comp: Dictionary = {}
	# 收集全部可行走连通块
	var _groups: Array = []
	# 逐行扫描
	for _y in range(height):
		# 逐列扫描
		for _x in range(width):
			# 当前格坐标
			var _start := Vector2i(_x, _y)
			if _comp.has(_start) or not Walkable(int(tiles[_y][_x])):
				continue
			# 当前连通块包含的格
			var _cells: Array = []
			# 广度优先搜索队列
			var _queue: Array = [_start]
			# 队列读取位置
			var _head := 0
			_comp[_start] = _groups.size()
			while _head < _queue.size():
				# 队首格
				var _cell: Vector2i = _queue[_head]
				_head += 1
				_cells.append(_cell)
				# 向四个相邻方向扩散
				for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					# 邻格坐标
					var _next: Vector2i = _cell + _dir
					if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
						continue
					if _comp.has(_next) or not Walkable(int(tiles[_next.y][_next.x])):
						continue
					# 给未访问的可走邻格记上组号并入队
					_comp[_next] = _groups.size()
					_queue.append(_next)
			_groups.append(_cells)
	if _groups.size() <= 1:
		return
	# 最大连通块的序号
	var _main := 0
	# 逐块比较大小找出主块
	for _i in range(_groups.size()):
		if (_groups[_i] as Array).size() > (_groups[_main] as Array).size():
			_main = _i
	# 除主块外其余小碎块沉水
	for _i in range(_groups.size()):
		# 只沉掉 1 到 7 格的小碎块 , 成规模的岛屿保留 , 后面用石桥连起来 .
		if _i == _main or (_groups[_i] as Array).size() >= 8:
			continue
		# 这块里的格改成水
		for _cell in _groups[_i]:
			tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.WATER
	# 海上孤岩：整簇 ROCK 都不挨可行走陆地，也沉成水面
	var _visited: Dictionary = {}
	# 逐行扫描, 处理海上孤岩
	for _y in range(height):
		# 逐列扫描, 处理海上孤岩
		for _x in range(width):
			# 当前扫描格
			var _start := Vector2i(_x, _y)
			if _visited.has(_start) or int(tiles[_y][_x]) != ADVENTURE_MODEL_DEFINE.ROCK:
				continue
			# 当前孤岩簇的格
			var _cluster: Array = []
			# 广度优先队列
			var _queue: Array = [_start]
			# 队列读取位置
			var _head := 0
			# 这一簇是否挨着可行走陆地
			var _touchesLand := false
			_visited[_start] = true
			while _head < _queue.size():
				# 队首格
				var _cell: Vector2i = _queue[_head]
				_head += 1
				_cluster.append(_cell)
				# 按 8 邻域扩散孤岩簇
				for _dy in range(-1, 2):
					# 逐列检查 8 邻域
					for _dx in range(-1, 2):
						if _dx == 0 and _dy == 0:
							continue
						# 邻格坐标
						var _next := _cell + Vector2i(_dx, _dy)
						if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
							continue
						# 邻格地形
						var _terrain := int(tiles[_next.y][_next.x])
						if _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
							if not _visited.has(_next):
								_visited[_next] = true
								_queue.append(_next)
						elif _terrain != ADVENTURE_MODEL_DEFINE.WATER:
							_touchesLand = true
			if not _touchesLand:
				# 整簇孤岩沉成水
				for _cell in _cluster:
					tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.WATER


# 凿开连向主陆块的山口, 让小连通块也能走过去
static func OpenMountainPassages(tiles: Array, width: int, height: int, objects: Array) -> void:
	# 记录每格属于哪个连通块
	var _comp: Dictionary = {}
	# 各连通块的格列表
	var _compCells: Array = []
	# 逐行扫描
	for _y in range(height):
		# 逐列扫描
		for _x in range(width):
			# 当前格坐标
			var _start := Vector2i(_x, _y)
			if _comp.has(_start) or not Walkable(int(tiles[_y][_x])):
				continue
			# 当前连通块的格列表
			var _cells: Array = []
			# 广度优先队列
			var _queue: Array = [_start]
			# 队列读取位置
			var _head := 0
			_comp[_start] = _compCells.size()
			while _head < _queue.size():
				# 队首格
				var _cell: Vector2i = _queue[_head]
				_head += 1
				_cells.append(_cell)
				# 向四个相邻方向扩散
				for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					# 邻格坐标
					var _next: Vector2i = _cell + _dir
					if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
						continue
					if _comp.has(_next) or not Walkable(int(tiles[_next.y][_next.x])):
						continue
					# 邻格记入当前连通块并入队
					_comp[_next] = _compCells.size()
					_queue.append(_next)
			_compCells.append(_cells)
	if _compCells.size() <= 1:
		return
	# 最大连通块的序号
	var _mainId := 0
	# 逐块比较大小找出主陆块
	for _i in range(_compCells.size()):
		if (_compCells[_i] as Array).size() > (_compCells[_mainId] as Array).size():
			_mainId = _i
	# 地图总格数
	var _total := width * height
	# 每格到主陆块要穿过的山格数
	var _dist: Array = []
	_dist.resize(_total)
	_dist.fill(-1)
	# 每格在开路路径上的前驱格编号
	var _parent: Array = []
	_parent.resize(_total)
	_parent.fill(-1)
	# 当前层的搜索前沿
	var _frontier: Array = []
	# 主陆块所有格作为第 0 层起点
	for _rawCell in _compCells[_mainId]:
		# 主陆块的格
		var _cell: Vector2i = _rawCell
		# 该格一维编号
		var _index := _cell.y * width + _cell.x
		_dist[_index] = 0
		_parent[_index] = _index
		_frontier.append(_cell)
	# 下一层要处理的格
	var _nextFrontier: Array = []
	# 当前层读取位置
	var _head := 0
	# 主陆块以外每个小连通块找一个入口格
	var _pocketCell: Dictionary = {}
	while true:
		if _head >= _frontier.size():
			if _nextFrontier.is_empty():
				break
			_frontier = _nextFrontier
			_nextFrontier = []
			_head = 0
		# 队首格
		var _cell: Vector2i = _frontier[_head]
		_head += 1
		# 队首格一维编号
		var _index := _cell.y * width + _cell.x
		# 到主陆块已经穿过的山格数
		var _depth := int(_dist[_index])
		# 四个方向尝试前进
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			# 邻格坐标
			var _next: Vector2i = _cell + _dir
			if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
				continue
			# 邻格一维编号
			var _nindex := _next.y * width + _next.x
			if _dist[_nindex] >= 0:
				continue
			# 邻格地形
			var _terrain := int(tiles[_next.y][_next.x])
			if _terrain == ADVENTURE_MODEL_DEFINE.WATER:
				continue
			# 邻格是不是山岩, 进山要计代价
			var _rock := _terrain == ADVENTURE_MODEL_DEFINE.ROCK
			_dist[_nindex] = _depth + (1 if _rock else 0)
			_parent[_nindex] = _index
			if _rock:
				_nextFrontier.append(_next)
			else:
				_frontier.append(_next)
			if _rock:
				continue
			# 邻格属于哪个连通块
			var _id := int(_comp.get(_next, -1))
			if _id >= 0 and _id != _mainId and not _pocketCell.has(_id):
				_pocketCell[_id] = _next
	if _pocketCell.is_empty():
		return
	# 记录凿开的格
	var _cleared: Dictionary = {}
	# 为每个孤立小块开一条通向主陆块的山口
	for _id in _pocketCell.keys():
		# 该小块的入口格
		var _cell: Vector2i = _pocketCell[_id]
		# 回溯步数保险
		var _guard := 0
		while _guard < 400:
			# 当前格一维编号
			var _index := _cell.y * width + _cell.x
			if int(_parent[_index]) == _index:
				break
			if int(tiles[_cell.y][_cell.x]) == ADVENTURE_MODEL_DEFINE.ROCK:
				tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.ROAD
				_cleared[_cell] = true
				# 与走廊清理同一条净空规则：路面 ±2 内不许留 ROCK，否则山口两侧
				# 会留着贴路的山脚（测试按 5×5 判定"道路两侧无山体"）。
				for _dy in range(-2, 3):
					# 横向扫过路面两侧 2 格净空
					for _dx in range(-2, 3):
						# 净空范围内的格
						var _side := _cell + Vector2i(_dx, _dy)
						if _side.x < 1 or _side.y < 1 or _side.x >= width - 1 or _side.y >= height - 1:
							continue
						if int(tiles[_side.y][_side.x]) == ADVENTURE_MODEL_DEFINE.ROCK:
							tiles[_side.y][_side.x] = ADVENTURE_MODEL_DEFINE.DIRT
							_cleared[_side] = true
			# 前驱格一维编号
			var _pindex := int(_parent[_index])
			@warning_ignore("integer_division")
			_cell = Vector2i(_pindex % width, _pindex / width)
			_guard += 1
	if _cleared.is_empty():
		return
	# 凿开的格上不许再留着山/石立绘：只按锚点删会漏掉"锚点在旁边，立绘盖住凿口"的山，
	# 运行时路面放行就把那格变成山里的可走格。按 footprint 命中删整座。
	var _kept: Array = []
	# 过滤物件, 丢掉盖住凿开格的
	for _obj in objects:
		if ObjectCoversCleared(_obj, _cleared):
			continue
		_kept.append(_obj)
	objects.clear()
	objects.append_array(_kept)


# 判断物件是否盖住被清空的格, 按锚点和山石占地算
static func ObjectCoversCleared(obj: Dictionary, cleared: Dictionary) -> bool:
	if not (obj is Dictionary):
		return false
	# 城镇是出生/回城锚点：山口凿路/封路清格命中它也不许删，否则 starts 会指向不存在的城。
	if str(obj.get("type", "")) == "town":
		return false
	# 物件锚点格
	var _anchor := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	if cleared.has(_anchor):
		return true
	# 物件类型
	var _type := str(obj.get("type", ""))
	if _type != "mountain" and _type != "rock":
		return false
	# 山和石取真实占地偏移
	var _offsets: Array = MassFootprintOf(_type,
			str(obj.get("variant", "big" if _type == "mountain" else "one")))
	# 占地里有一格被凿到就算命中
	for _rawOff in _offsets:
		if cleared.has(_anchor + (_rawOff as Vector2i)):
			return true
	return false


# 给山链挑起点, 小概率从旧链端点续接
static func RidgeStart(tiles: Array, width: int, height: int, rng: RandomNumberGenerator, ends: Array) -> Vector2i:
	if not ends.is_empty() and rng.randf() < 0.15:
		return ends[rng.randi_range(0, ends.size() - 1)]
	return RandomLandCell(tiles, width, height, rng)


# 给山链算一个远处的目标点
static func RidgeTarget(start: Vector2i, width: int, height: int, rng: RandomNumberGenerator, extent: float) -> Vector2i:
	# 随机选一个延伸方向
	var _angle := rng.randf() * TAU
	# 山链长度随地图对角线变化
	var _distance := maxf(10.0, extent * rng.randf_range(0.12, 0.22))
	# 沿方向算出目标点
	var _target := Vector2(start) + Vector2(cos(_angle), sin(_angle)) * _distance
	return Vector2i(clampi(roundi(_target.x), 2, width - 3), clampi(roundi(_target.y), 2, height - 3))


# 判断某格能不能落山, 要求 3x3 邻域没有水
static func RidgeCanPaint(tiles: Array, width: int, height: int, cell: Vector2i) -> bool:
	if cell.x < 1 or cell.y < 1 or cell.x >= width - 1 or cell.y >= height - 1:
		return false
	# 山只画在"本格与 3×3 邻域都无水"的格子上：山立绘（big 360×285）比一格宽，
	# 底座必然压到相邻格，邻格是水就成了"山刷到水里"。石头立绘小，不受这条管。
	return DryRing(tiles, width, height, cell)


# 朝目标点蜿蜒画山链, 遇水或已画格就侧移, 连续受阻就收尾
static func WalkRidge(tiles: Array, width: int, height: int, rng: RandomNumberGenerator, result: Array, painted: Dictionary, chainId: int, start: Vector2i, target: Vector2i, depth: int) -> Vector2i:
	# 当前行进位置, 用浮点坐标
	var _cursor := Vector2(start)
	# 正弦摆动相位
	var _phase := rng.randf() * TAU
	# 摆动幅度
	var _wobble := rng.randf_range(0.35, 0.6)
	# 最近一次成功落子的格
	var _lastValid := Vector2i(-1, -1)
	# 步数上限, 防止绕圈
	var _limit := int(Vector2(target - start).length() * 1.8) + 8
	# 一步步朝目标前进
	for _step in range(_limit):
		# 当前位置指向目标的向量
		var _toTarget := Vector2(target) - _cursor
		# 到目标的距离
		var _distance := _toTarget.length()
		if _distance < 2.0:
			break
		# 指向目标方向的单位向量
		var _base := _toTarget / maxf(_distance, 0.001)
		# 与前进方向垂直的向量
		var _perp := Vector2(-_base.y, _base.x)
		# 基础方向加上正弦摆动后的前进方向
		var _heading := (_base + _perp * sin(float(_step) * 0.14 + _phase) * _wobble).normalized()
		# 当前浮点位置对应的格
		var _cell := Vector2i(roundi(_cursor.x), roundi(_cursor.y))
		if not RidgeCanPaint(tiles, width, height, _cell) or painted.has(_cell):
			_cursor += _perp
			_cell = Vector2i(roundi(_cursor.x), roundi(_cursor.y))
			if not RidgeCanPaint(tiles, width, height, _cell) or painted.has(_cell):
				break
		_lastValid = _cell
		PaintRidgeCell(tiles, result, painted, chainId, _cell, rng)
		if rng.randf() < 0.15:
			# 偶尔往侧面加厚一格
			var _side := _cell + Vector2i(roundi(_perp.x), roundi(_perp.y))
			if RidgeCanPaint(tiles, width, height, _side) and not painted.has(_side):
				PaintRidgeCell(tiles, result, painted, chainId, _side, rng)
		if depth < 1 and _step > 8 and _step % 24 == 0 and rng.randf() < 0.35:
			# 随机选分支往左还是往右
			var _sideSign := 1.0 if rng.randf() < 0.5 else -1.0
			# 分支终点在侧前方随机距离
			var _branchEnd := _cursor + _perp * _sideSign * rng.randf_range(15.0, 35.0) + _base * rng.randf_range(5.0, 20.0)
			# 分支终点格, 限制在图内
			var _branchCell := Vector2i(clampi(roundi(_branchEnd.x), 2, width - 3), clampi(roundi(_branchEnd.y), 2, height - 3))
			WalkRidge(tiles, width, height, rng, result, painted, chainId, _cell, _branchCell, depth + 1)
		_cursor += _heading
	return _lastValid


# 在格上落一座山, 按占地标山岩并记进物件列表
static func PaintRidgeCell(tiles: Array, result: Array, painted: Dictionary, chainId: int, cell: Vector2i, rng: RandomNumberGenerator) -> void:
	painted[cell] = true
	# 六成多概率落大山, 否则落小山
	var _variant := "big" if rng.randf() < 0.65 else "hill"
	# 把真实 footprint 覆盖的格都标成 ROCK，不只锚点格。
	var _footprint := MassFootprintOf("mountain", _variant)
	# 把占地偏移覆盖到的格都标成山岩
	for _offset in _footprint:
		# 当前覆盖到的格
		var _covered: Vector2i = cell + _offset
		if _covered.x >= 0 and _covered.y >= 0 and _covered.x < tiles[0].size() and _covered.y < tiles.size():
			tiles[_covered.y][_covered.x] = ADVENTURE_MODEL_DEFINE.ROCK
	# 按占地铺完山岩后记一条山物件, 带链号
	result.append({
		"id": "mountain_%d" % result.size(),
		"type": "mountain",
		"x": cell.x,
		"y": cell.y,
		"variant": _variant,
		"range": chainId,
	})


# 缝合距离过近的山团, 按 8 连通归团后互相补山
static func MergeMountainGroups(tiles: Array, width: int, height: int, result: Array,
		mergeGap: int, keepClear: Dictionary) -> void:
	if mergeGap < 2:
		return
	# 多轮缝合, 每轮把够近的山团补平
	for _roundIndex in range(RIDGE_MERGE_ROUNDS):
		# 已有物件按锚点建的索引
		var _occupied: Dictionary = {}
		# 收集全部山的锚点格
		var _mountains: Array = []
		# 遍历现有物件, 找山并建锚点索引
		for _raw in result:
			if not (_raw is Dictionary):
				continue
			# 当前物件字典
			var _obj: Dictionary = _raw
			# 物件锚点格
			var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
			_occupied[_cell] = _obj
			if str(_obj.get("type", "")) == "mountain":
				_mountains.append(_cell)
		if _mountains.size() < 2:
			return
		# 山按 8 连通归团
		var _groupOf := MountainGroups(_mountains)
		# 这一轮准备补上的山格列表。
		var _fills: Array = []
		# 这一轮已经占用的补山格，防止两座山补到同一格。
		var _used: Dictionary = {}
		# 从每座山出发找最近的其他团
		for _rawCell in _mountains:
			# 出发的山锚点
			var _cell: Vector2i = _rawCell
			# 找到的补山路径, 不经过净空区
			var _path := MergePath(_cell, int(_groupOf[_cell]), _groupOf, _occupied, keepClear,
				tiles, width, height, mergeGap)
			if _path.is_empty():
				continue
			# 路径中段有没有被别的补山占用
			var _blocked := false
			# 检查路径中间格是否已被占用
			for _index in range(1, _path.size() - 1):
				if _used.has(_path[_index]):
					_blocked = true
					break
			if _blocked:
				continue
			# 出发山的物件数据, 沿用它的变体和链号
			var _source: Dictionary = _occupied[_cell]
			# 把路径中间格记成待补山
			for _index in range(1, _path.size() - 1):
				# 路径中间格坐标
				var _mid: Vector2i = _path[_index]
				_used[_mid] = true
				_fills.append([_mid, str(_source.get("variant", "big")), int(_source.get("range", -1))])
		if _fills.is_empty():
			return
		# 逐格把补山落进地图
		for _entry in _fills:
			# 补山锚点格
			var _cell: Vector2i = _entry[0]
			# 沿用出发山的变体
			var _variant: String = str(_entry[1])
			# 缝合补的山也按真实 footprint 占格，不只锚点。
			var _footprint := MassFootprintOf("mountain", _variant)
			# 占地里只要有一格落在净空区（路面 ±2，出生点 ±2，矿洞门前），整块放弃。
			# 山立绘比一格宽：锚点没进净空，脚印边缘却压到路旁，看起来就是山挤在路上；
			# 而走廊清理排在山缝合之前，清完又被这里弄脏，测试会判"道路两侧有山体"。
			var _blockedByClear := false
			# 先检查占地有没有压到净空区
			for _offset in _footprint:
				if keepClear.has(_cell + (_offset as Vector2i)):
					_blockedByClear = true
					break
			if _blockedByClear:
				continue
			# 占地压到界内的格都改成山岩
			for _offset in _footprint:
				# 当前覆盖到的格
				var _covered: Vector2i = _cell + _offset
				if _covered.x >= 0 and _covered.y >= 0 and _covered.x < width and _covered.y < height:
					tiles[_covered.y][_covered.x] = ADVENTURE_MODEL_DEFINE.ROCK
			# 新补的山物件
			var _added := {
				"id": "mountain_%d" % result.size(),
				"type": "mountain",
				"x": _cell.x,
				"y": _cell.y,
				"variant": _variant,
			}
			# 出发山带链号时也写进新山物件
			if int(_entry[2]) >= 0:
				_added["range"] = int(_entry[2])
			result.append(_added)


# 用广度优先搜两团山之间的补山路径
static func MergePath(cell: Vector2i, group: int, groupOf: Dictionary, occupied: Dictionary,
		keepClear: Dictionary, tiles: Array, width: int, height: int, mergeGap: int) -> Array:
	# 记录每格从哪来, 用于回溯路径
	var _came: Dictionary = {cell: cell}
	# 记录每格已经走了几步
	var _depth: Dictionary = {cell: 0}
	# 广度优先队列
	var _queue: Array = [cell]
	# 队列读取位置
	var _head := 0
	while _head < _queue.size():
		# 队首格
		var _current: Vector2i = _queue[_head]
		_head += 1
		# 当前已经走的步数
		var _steps := int(_depth[_current])
		if _steps >= mergeGap:
			continue
		# 按 8 邻域向外搜
		for _dy in range(-1, 2):
			# 逐列检查 8 邻域
			for _dx in range(-1, 2):
				if _dx == 0 and _dy == 0:
					continue
				# 邻格坐标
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
					# 候选格必须能落山, 不能是路或贴水
					continue
				if not RidgeCanPaint(tiles, width, height, _next):
					continue
				_came[_next] = _current
				_depth[_next] = _steps + 1
				_queue.append(_next)
	return []


# 从记录表回溯出起点到终点的路径
static func PathFrom(came: Dictionary, cell: Vector2i, target: Vector2i) -> Array:
	# 从终点往回收集路径
	var _path: Array = [target]
	# 回溯游标, 从终点开始
	var _cursor := target
	while _cursor != cell:
		_cursor = came[_cursor]
		_path.push_front(_cursor)
	return _path


# 把山锚点按 8 连通归团, 返回每个锚点对应的团号
static func MountainGroups(cells: Array) -> Dictionary:
	# 所有山锚点的集合
	var _inSet: Dictionary = {}
	# 把山锚点逐个放进集合
	for _raw in cells:
		_inSet[_raw] = true
	# 每座山对应的团号
	var _groupOf: Dictionary = {}
	# 当前团号, 从 0 开始
	var _label := 0
	# 逐个山锚点做广度优先归团
	for _raw in cells:
		# 当前山锚点
		var _start: Vector2i = _raw
		if _groupOf.has(_start):
			continue
		_groupOf[_start] = _label
		# 广度优先队列
		var _queue: Array = [_start]
		# 队列读取位置
		var _head := 0
		while _head < _queue.size():
			# 队首格
			var _cell: Vector2i = _queue[_head]
			_head += 1
			# 按 8 邻域找同团的山
			for _dy in range(-1, 2):
				# 逐列检查 8 邻域
				for _dx in range(-1, 2):
					if _dx == 0 and _dy == 0:
						continue
					# 邻格坐标
					var _next := _cell + Vector2i(_dx, _dy)
					if _inSet.has(_next) and not _groupOf.has(_next):
						_groupOf[_next] = _label
						_queue.append(_next)
		_label += 1
	return _groupOf


# 算补山净空区, 包括路两侧 2 格和英雄起点周围 2 格, 以及物件手画形状和矿洞门前
static func RidgeSealKeepClear(tiles: Array, width: int, height: int, starts: Array,
		objects: Array = [], shapes: Dictionary = {}) -> Dictionary:
	# 净空格集合, 补山不许落在这里
	var _keep: Dictionary = {}
	# 逐行扫路
	for _y in range(height):
		# 当前行地形
		var _row: Array = tiles[_y]
		# 逐格判断是不是路
		for _x in range(width):
			if not IsPath(int(_row[_x])):
				continue
			# 路两侧各扩 2 格
			for _dy in range(-2, 3):
				# 横向扩 2 格
				for _dx in range(-2, 3):
					# 净空范围内的格
					var _cell := Vector2i(_x + _dx, _y + _dy)
					if _cell.x >= 0 and _cell.y >= 0 and _cell.x < width and _cell.y < height:
						_keep[_cell] = true
	# 英雄起点周围 2 格也要留空
	for _rawStart in starts:
		if not (_rawStart is Dictionary):
			continue
		# 起点里的英雄信息
		var _hero: Dictionary = (_rawStart as Dictionary).get("hero", {})
		# 英雄落点横坐标
		var _cx := int(_hero.get("x", -1))
		# 英雄落点纵坐标
		var _cy := int(_hero.get("y", -1))
		if _cx < 0 or _cy < 0:
			continue
		# 纵向扫起点周围 2 格
		for _dy in range(-2, 3):
			# 横向扫起点周围 2 格
			for _dx in range(-2, 3):
				_keep[Vector2i(_cx + _dx, _cy + _dy)] = true
	# 矿洞净空：矿位本格和门前五格不许被后补的山压住。按反向占地算——
	# 想保护格子 P , 就不能在 P 减去 offset 的位置落山 , offset 取两种山的占地范围 .
	var _protected: Dictionary = {}
	# 物件的手画形状和矿洞也要保护
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		# 当前物件
		var _obj: Dictionary = _raw
		# 物件锚点格
		var _objCell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		# 所有手画形状的整块占地 , 包括红格 , 蓝格和交互点 , 都受保护 , 缝合补山不许盖到蓝格上 .
		# 否则运行时蓝格最后放行，又会把补上的山开出洞。
		# 山/石只保护蓝格：场景物体表给山石画了红格之后，若连红格也算保护，
		# 每座山周围一圈都成了净空 , 缝合就永远补不进去 , 11 月 5 日那次就是这样断档的 . 红格本来就是山自己 .
		# 补到它旁边不算被占；蓝格是他手画的山口，必须留着。
		var _objType := str(_obj.get("type", ""))
		if not shapes.is_empty():
			if _objType == "mountain" or _objType == "rock":
				# 山石的手画形状键
				var _massKey := INTERACT_SHAPES.KeyOf(_obj)
				# 山石只保护可走的蓝格
				for _rawOff in PassageOffsets(_massKey, shapes):
					_protected[_objCell + (_rawOff as Vector2i)] = true
			else:
				# 普通物件的手画形状键
				var _key := INTERACT_SHAPES.KeyOf(_obj)
				# 普通物件整块占地都保护
				for _rawOff in AllShapeOffsets(_key, shapes):
					_protected[_objCell + (_rawOff as Vector2i)] = true
		if _objType != "mine":
			continue
		_protected[_objCell] = true
		# 矿洞门前五格也保护
		for _offset in MINE_FRONT_OFFSETS:
			_protected[_objCell + _offset] = true
	# 把保护格换算成不许落山的锚点格
	for _rawCell in _protected.keys():
		# 当前要保护的格
		var _cell: Vector2i = _rawCell
		# 两种山变体的占地都要避让
		for _rawVariant in ["big", "hill"]:
			# 当前山变体名
			var _variant := str(_rawVariant)
			# 按反向占地把可能压到的锚点都标成净空
			for _offset in MassFootprintOf("mountain", _variant):
				_keep[_cell - _offset] = true
	return _keep


# 随机找景物落点, 检查地形, 离水离路距离和整块占地
static func RandomPropCell(tiles: Array, land: Array, occupied: Dictionary, rng: RandomNumberGenerator, dryMargin: int = 0, pathMargin: int = 0, reservedBlocked: Dictionary = {}, reservedWalk: Dictionary = {}, shapeKey: String = "", shapes: Dictionary = {}, blocks := true) -> Vector2i:
	if land.is_empty():
		return Vector2i(-1, -1)
	# 地图行数
	var _mapH := tiles.size()
	# 地图列数, 空图时为 0
	var _mapW := (tiles[0] as Array).size() if _mapH > 0 else 0
	# 最多随机试 220 次找落点
	for _attempt in range(220):
		# 从可用陆地格中随机挑一格
		var _cell: Vector2i = land[rng.randi_range(0, land.size() - 1)]
		if occupied.has(_cell) or reservedBlocked.has(_cell):
			continue
		# 该格地形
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


# 按景物配置表刷出各类景物
static func CarveProps(tiles: Array, land: Array, objects: Array, occupied: Dictionary, rng: RandomNumberGenerator, multiplier: int = 1, reservedBlocked: Dictionary = {}, reservedWalk: Dictionary = {}, shapes: Dictionary = {}) -> void:
	# 遍历景物配置表, 逐类刷出景物
	for _def in ADVENTURE_MODEL_DEFINE.PROPS:
		# 景物键
		var _key := str(_def.get("key", ""))
		# 形状表里用的完整键
		var _shapeKey := "prop:%s" % _key
		# 这个景物是否挡路
		var _blocks := bool(_def.get("block", false))
		# 陆地建筑要离水, 水上建筑不用
		var _dryMargin := ArtGap(2) if ADVENTURE_MODEL_DEFINE.CITY_BUILDINGS.has(_key) and not ADVENTURE_MODEL_DEFINE.WATER_BUILDING_KEYS.has(_key) else 0
		# 建筑占地整块保封（压在路面上也封），挨着路就把路咬断，落点要离路一个占地进深。
		var _pathMargin := ArtGap(4) if ADVENTURE_MODEL_DEFINE.CITY_BUILDINGS.has(_key) else 0
		# 该类景物要刷几个, 乘上倍率
		var _count := int(_def.get("count", 1)) * multiplier
		# 逐个挑位置落景物
		for _i in range(_count):
			# 随机找一块能放下的格
			var _cell := RandomPropCell(tiles, land, occupied, rng, _dryMargin, _pathMargin, reservedBlocked, reservedWalk, _shapeKey, shapes, _blocks)
			if _cell.x < 0:
				continue
			# 新建景物物件
			var _obj := {
				"id": "prop_%d" % objects.size(),
				"type": "prop",
				"x": _cell.x,
				"y": _cell.y,
				"variant": str(_def.get("key", "")),
				"name": str(_def.get("name", "景物")),
				"block": bool(_def.get("block", false)),
			}
			# 物件进表占住该格, 并预约它的形状格
			objects.append(_obj)
			occupied[_cell] = _obj["id"]
			ReserveShapeCells(reservedBlocked, reservedWalk, _cell, _shapeKey, str(_obj["id"]), shapes, _blocks)


# 在开阔水面上撒礁石景物, 不挡路
static func CarveWaterRocks(tiles: Array, width: int, height: int, objects: Array, occupied: Dictionary, rng: RandomNumberGenerator) -> void:
	# 礁石数按面积取, 限制在 4 到 40 块
	var _count := clampi(int(round(float(width * height) / 600.0)), 4, 40)
	# 已落下的礁石数
	var _placed := 0
	# 已尝试次数, 防死循环
	var _attempts := 0
	while _placed < _count and _attempts < _count * 80:
		_attempts += 1
		# 随机挑一格水面
		var _cell := Vector2i(rng.randi_range(1, width - 2), rng.randi_range(1, height - 2))
		if int(tiles[_cell.y][_cell.x]) != ADVENTURE_MODEL_DEFINE.WATER or occupied.has(_cell):
			continue
		# 数一数四邻有几格是水
		var _waterNeighbors := 0
		# 检查四个相邻方向
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			# 邻格坐标
			var _next: Vector2i = _cell + _dir
			if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
				continue
			if int(tiles[_next.y][_next.x]) == ADVENTURE_MODEL_DEFINE.WATER:
				_waterNeighbors += 1
		if _waterNeighbors < 2:
			continue
		# 从礁石外观表随机挑一种
		var _key: String = ADVENTURE_MODEL_DEFINE.WATER_ROCKS[rng.randi_range(0, ADVENTURE_MODEL_DEFINE.WATER_ROCKS.size() - 1)]
		# 新建礁石物件, 不挡路且带礁石标记
		var _obj := {
			"id": "prop_%d" % objects.size(),
			"type": "prop",
			"x": _cell.x,
			"y": _cell.y,
			"variant": _key,
			"name": str(ADVENTURE_MODEL_DEFINE.WATER_ROCK_NAMES.get(_key, "礁石")),
			# 礁石不挡路, 挂上礁石标记方便世界场景画水线
			"block": false,
			"reef": true,
		}
		objects.append(_obj)
		occupied[_cell] = _obj["id"]
		_placed += 1


## 可行走连通块标注（int 索引版，C 团生成降耗）：行序扫起点，4 邻 BFS，起扫次序与
## 入队规则和各处旧 Vector2i 字典版完全一致，只是把哈希表换成 PackedInt32Array。
## 返回 label 为每个格子到组号的映射 , 不可走为负一 , groups 为每组陆格数组 , 按出队顺序 .
## 供 >256² 分档的 component/sink/pockets/connect 复用；≤256 仍走各自原实现。
@warning_ignore("integer_division")
# 给每格标注可行走连通块编号, 用整数索引提高大图速度
static func LabelWalkable(tiles: Array, width: int, height: int) -> Dictionary:
	# 地图总格数
	var _total := width * height
	# 每格所属连通块编号, 负值表示不可走
	var _label := PackedInt32Array()
	_label.resize(_total)
	_label.fill(-1)
	# 各连通块包含的格列表
	var _groups: Array = []
	# 广度优先队列, 容量等于总格数
	var _queue := PackedInt32Array()
	_queue.resize(_total)
	# 按行序扫描起点
	for _y in range(height):
		# 当前行地形
		var _row: Array = tiles[_y]
		# 按列序扫描起点
		for _x in range(width):
			# 起点一维编号
			var _start := _y * width + _x
			if _label[_start] >= 0 or not Walkable(int(_row[_x])):
				continue
			# 当前连通块包含的格
			var _cells: Array = []
			# 当前连通块编号
			var _gid := _groups.size()
			_label[_start] = _gid
			# 队列读取位置
			var _head := 0
			# 队列写入位置
			var _tail := 0
			_queue[_tail] = _start
			_tail += 1
			while _head < _tail:
				# 队首格一维编号
				var _index := _queue[_head]
				_head += 1
				@warning_ignore("integer_division")
				# 还原纵坐标
				var _cy := _index / width
				# 还原横坐标
				var _cx := _index - _cy * width
				_cells.append(Vector2i(_cx, _cy))
				# 四个相邻方向扩散
				for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					# 邻格横坐标
					var _nx: int = _cx + (_dir as Vector2i).x
					# 邻格纵坐标
					var _ny: int = _cy + (_dir as Vector2i).y
					if _nx < 0 or _ny < 0 or _nx >= width or _ny >= height:
						continue
					# 邻格一维编号
					var _nindex := _ny * width + _nx
					if _label[_nindex] >= 0:
						continue
					if not Walkable(int(tiles[_ny][_nx])):
						continue
					# 给未标注的可走邻格写上组号并入队
					_label[_nindex] = _gid
					_queue[_tail] = _nindex
					_tail += 1
			_groups.append(_cells)
	return {"label": _label, "groups": _groups}


# 找最大的可行走连通块并返回它的格列表
static func LargestComponent(tiles: Array, width: int, height: int, fast: bool = false) -> Array:
	if fast:
		# >256² 分档：连通块标注换 int 索引版，返回的陆格数组与字典版逐格同序。
		var _labeled := LabelWalkable(tiles, width, height)
		# 当前最大的连通块
		var _best: Array = []
		# 逐块比较大小挑最大的
		for _group in _labeled["groups"]:
			if (_group as Array).size() > _best.size():
				_best = _group
		return _best
	# 记录哪些格已访问
	var _visited: Dictionary = {}
	# 当前最大的连通块
	var _best: Array = []
	# 逐行扫描
	for _y in range(height):
		# 逐列扫描
		for _x in range(width):
			# 当前格坐标
			var _start := Vector2i(_x, _y)
			if _visited.has(_start) or not Walkable(int(tiles[_y][_x])):
				continue
			# 当前连通块包含的格
			var _component: Array = []
			# 广度优先队列
			var _queue: Array = [_start]
			_visited[_start] = true
			# 队列读取位置
			var _head := 0
			while _head < _queue.size():
				# 队首格
				var _cell: Vector2i = _queue[_head]
				_head += 1
				_component.append(_cell)
				# 向四个相邻方向扩散
				for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					# 邻格坐标
					var _next: Vector2i = _cell + _dir
					if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
						continue
					if _visited.has(_next) or not Walkable(int(tiles[_next.y][_next.x])):
						continue
					# 邻格标记已访问并入队
					_visited[_next] = true
					_queue.append(_next)
			if _component.size() > _best.size():
				_best = _component
	return _best


# 挑选区域中心格, 尽量彼此远离
static func PickZoneSeeds(land: Array, count: int, rng: RandomNumberGenerator) -> Array:
	# 选出的区域中心格
	var _seeds: Array = []
	if land.is_empty():
		return _seeds
	@warning_ignore("integer_division")
	# 区域中心最多这么多个, 每 40 格陆地一个
	var _target := mini(count, maxi(1, land.size() / 40))
	_seeds.append(land[rng.randi_range(0, land.size() - 1)])
	while _seeds.size() < _target:
		# 这一轮找到的离已有中心最远的格。
		var _bestCell := Vector2i(-1, -1)
		# 上述最远距离
		var _bestDistance := -1
		# 随机抽查 160 个候选格
		for _attempt in range(mini(160, land.size())):
			# 随机候选格
			var _candidate: Vector2i = land[rng.randi_range(0, land.size() - 1)]
			# 候选格到最近中心的距离
			var _nearest := 9999
			# 和已有中心逐个比距离
			for _seedCell in _seeds:
				_nearest = mini(_nearest, Chebyshev(_candidate, _seedCell))
			if _nearest > _bestDistance:
				_bestDistance = _nearest
				_bestCell = _candidate
		if _bestCell.x < 0 or _bestDistance <= 3:
			break
		_seeds.append(_bestCell)
	return _seeds


# 把每个陆地格归到最近的区域中心, 返回格到区域号的映射
static func ZoneMap(land: Array, seeds: Array) -> Dictionary:
	# 每格对应的区域编号
	var _result: Dictionary = {}
	# 遍历每个陆地格, 归到最近的区域中心
	for _cell in land:
		# 最近的区域中心序号
		var _best := 0
		# 当前最近距离平方
		var _bestDistance := 999999
		# 和每个中心算距离平方
		for _i in range(seeds.size()):
			# 横坐标差
			var _dx: int = _cell.x - (seeds[_i] as Vector2i).x
			# 纵坐标差
			var _dy: int = _cell.y - (seeds[_i] as Vector2i).y
			# 距离平方, 省去开方
			var _distance := _dx * _dx + _dy * _dy
			if _distance < _bestDistance:
				_bestDistance = _distance
				_best = _i
		_result[_cell] = _best
	return _result


# ------------------------------------------------------------------ 物件

# 取某物件手画形状的障碍偏移
static func ShapeOffsets(key: String, shapes: Dictionary) -> Array:
	if shapes.is_empty() or key.is_empty():
		return []
	return INTERACT_SHAPES.FootprintOf(INTERACT_SHAPES.ShapeOf(shapes, key))


# 取某物件手画形状里标红的障碍格偏移
static func BlockedOffsets(key: String, shapes: Dictionary) -> Array:
	if shapes.is_empty() or key.is_empty():
		return []
	return INTERACT_SHAPES.BlockedOf(INTERACT_SHAPES.ShapeOf(shapes, key))


# 取物件可走格偏移, 包括通道和交互点
static func PassageOffsets(key: String, shapes: Dictionary) -> Array:
	if shapes.is_empty() or key.is_empty():
		return []
	# 取出该物件的形状数据
	var _shape := INTERACT_SHAPES.ShapeOf(shapes, key)
	# 先拿手画的通道格
	var _offsets: Array = INTERACT_SHAPES.PassageOf(_shape)
	# 障碍格集合, 避免交互点和障碍重复
	var _blockedSet: Dictionary = {}
	# 把障碍偏移记进集合
	for _rawOwn in INTERACT_SHAPES.BlockedOf(_shape):
		_blockedSet[_rawOwn] = true
	# 交互点和点击点也算可走格
	for _rawPoint in [INTERACT_SHAPES.PointOf(_shape), INTERACT_SHAPES.ClickPointOf(_shape)]:
		if _rawPoint is Vector2:
			# 把浮点交互点换算成格
			var _pointCell: Vector2i = INTERACT_SHAPES.PointCell(_rawPoint)
			if _blockedSet.has(_pointCell) or _offsets.has(_pointCell):
				continue
			_offsets.append(_pointCell)
	return _offsets


# 取物件整块画格偏移, 包括障碍, 通道和交互点
static func AllShapeOffsets(key: String, shapes: Dictionary) -> Array:
	# 从手画障碍格开始收集
	var _out: Array = ShapeOffsets(key, shapes)
	# 再把可走通道和交互点并进来
	for _raw in PassageOffsets(key, shapes):
		if not _out.has(_raw):
			_out.append(_raw)
	return _out


# 判断物件整块占地能不能落在某格
static func ShapeFits(tiles: Array, width: int, height: int, occupied: Dictionary,
		reservedBlocked: Dictionary, reservedWalk: Dictionary, cell: Vector2i,
		key: String, shapes: Dictionary, blocks := true) -> bool:
	# 取手画障碍格
	var _offsets: Array = ShapeOffsets(key, shapes)
	if _offsets.is_empty():
		# 没画红/蓝格但画了交互点的物件（树/资源）：交互点格也是蓝格，照样不许压山。
		if not RockCover.is_empty():
			# 没画障碍时查全部影子格有没有压到山上
			for _raw in AllShapeOffsets(key, shapes):
				if RockCover.has(cell + (_raw as Vector2i)):
					return false
		# 没画形状的封路物件（树/山/石）锚点就是它的占地，同样不许进可走圈。
		return not blocks or not (occupied.has(cell) or reservedBlocked.has(cell) or reservedWalk.has(cell))
	# 逐格检查整块占地
	for _raw in AllShapeOffsets(key, shapes):
		# 占地里当前要检查的格
		var _at: Vector2i = cell + (_raw as Vector2i)
		if _at.x < 0 or _at.y < 0 or _at.x >= width or _at.y >= height:
			return false
		if int(tiles[_at.y][_at.x]) == ADVENTURE_MODEL_DEFINE.WATER:
			return false
		if occupied.has(_at) or reservedBlocked.has(_at):
			return false
		if blocks and reservedWalk.has(_at):
			return false
		# 整块占地 , 包括红格 , 蓝格和交互点 , 不允许压住山石立绘 .
		# occupied 里，光靠上面那圈检查会漏掉立绘画到的其余格。
		if not RockCover.is_empty() and RockCover.has(_at):
			return false
	return true


# 把物件的可走格和障碍格登记进预约表
static func ReserveShapeCells(reservedBlocked: Dictionary, reservedWalk: Dictionary,
		cell: Vector2i, key: String, id: String, shapes: Dictionary, blocks := true) -> void:
	# 取形状数据
	var _shape := INTERACT_SHAPES.ShapeOf(shapes, key)
	# 先取手画障碍格
	var _blockedOffsets: Array = INTERACT_SHAPES.BlockedOf(_shape)
	# 蓝格包括通道 , 交互点和点击点 , 三者在运行时都会放行 , 登记成一整套可走区 .
	var _walkOffsets: Array = PassageOffsets(key, shapes)
	# 登记可走格, 已有登记的保留原主
	for _raw in _walkOffsets:
		# 可走格坐标
		var _at: Vector2i = cell + (_raw as Vector2i)
		if not reservedWalk.has(_at):
			reservedWalk[_at] = id
	if not blocks:
		return
	# 挡路时再登记障碍格
	for _raw in _blockedOffsets:
		# 障碍格坐标
		var _at: Vector2i = cell + (_raw as Vector2i)
		if not reservedBlocked.has(_at):
			reservedBlocked[_at] = id
	if _blockedOffsets.is_empty() and _walkOffsets.is_empty() and not reservedBlocked.has(cell):
		reservedBlocked[cell] = id


# 从中心逐圈向外找最近一个能放下物件的位置
static func NearestShapeFit(tiles: Array, width: int, height: int, occupied: Dictionary,
		reservedBlocked: Dictionary, reservedWalk: Dictionary, center: Vector2i,
		key: String, shapes: Dictionary, maxRing := 12) -> Vector2i:
	# 从近到远一圈圈找
	for _ring in range(1, maxRing + 1):
		# 纵向扫过这一圈
		for _dy in range(-_ring, _ring + 1):
			# 横向扫过这一圈
			for _dx in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				# 当前候选落点
				var _cand := center + Vector2i(_dx, _dy)
				if ShapeFits(tiles, width, height, occupied, reservedBlocked, reservedWalk,
						_cand, key, shapes):
					return _cand
	return Vector2i(-1, -1)


# 在区域内放一座城堡并招配楼
static func PlaceTown(tiles: Array, width: int, height: int, zoneCells: Dictionary, objects: Array, occupied: Dictionary, zoneIndex: int, owner: String, zoneSeeds: Array, rng: RandomNumberGenerator, forceAtSeed: bool, zoneBuckets: Dictionary = {}, zoneCellPos: Dictionary = {}, reservedBlocked: Dictionary = {}, reservedWalk: Dictionary = {}, shapes: Dictionary = {}) -> Dictionary:
	# 最终落点, 默认失败
	var _cell := Vector2i(-1, -1)
	# 蓝城/金城各用各的占地与入口；旧表只有 "town" 时继续共用。
	var _townKey := INTERACT_SHAPES.TownKeyForOwner(owner)
	if not INTERACT_SHAPES.HasShape(shapes, _townKey) and INTERACT_SHAPES.HasShape(shapes, "town"):
		_townKey = "town"
	if forceAtSeed and zoneIndex < zoneSeeds.size():
		_cell = zoneSeeds[zoneIndex]
		# 出生城按种子选区域 , 但整块红格和蓝格必须落在干燥陆地 , 种子压到水面时在附近找一格 .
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
	# 新建城堡物件
	var _obj := {
		"id": "town_%d" % objects.size(),
		"type": "town",
		"x": _cell.x,
		"y": _cell.y,
		"zone": zoneIndex,
		# 记录所属区域和归属势力, 名字按归属取城堡名
		"owner": owner,
		"name": str(ADVENTURE_MODEL_DEFINE.OWNER_NAMES.get(owner, "城堡")) + "城堡",
	}
	objects.append(_obj)
	occupied[_cell] = _obj["id"]
	# 城堡的整块占地先预约：后面刷的树/资源/矿洞都不会压进来。
	ReserveShapeCells(reservedBlocked, reservedWalk, _cell, _townKey, str(_obj["id"]), shapes)
	# 在城堡周围摆大门, 石灯和配楼
	var _layout := BuildTownCluster(tiles, width, height, objects, occupied, _cell, rng, reservedBlocked, reservedWalk, shapes)
	_obj["cluster"] = _layout["buildings"]
	_obj["gate"] = _layout["gate"]
	_obj["clusterExpected"] = int(_layout.get("expected", 0))
	return _obj


# 在城堡周围摆主楼, 配楼, 牌坊大门, 石灯和石龛
static func BuildTownCluster(tiles: Array, width: int, height: int, objects: Array, occupied: Dictionary, center: Vector2i, rng: RandomNumberGenerator, reservedShapesBlocked: Dictionary = {}, reservedShapesWalk: Dictionary = {}, shapes: Dictionary = {}) -> Dictionary:
	# 已占位点列表, 先放城堡中心
	var _spaced: Array = [center]
	# 大门到城中心的走廊格, 配楼不许占
	var _reserved: Dictionary = {}
	# 先在南侧找牌坊大门的落点
	var _gate := ClusterCell(tiles, width, height, center, occupied, rng, ArtGap(2), ArtGap(3), true, _spaced, -1, {}, "", shapes, "prop:paifang", reservedShapesBlocked, reservedShapesWalk)
	if _gate.x < 0:
		_gate = ClusterCell(tiles, width, height, center, occupied, rng, ArtGap(2), ArtGap(4), true, _spaced, -1, {}, "", shapes, "prop:paifang", reservedShapesBlocked, reservedShapesWalk)
	if _gate.x < 0:
		_gate = ClusterCell(tiles, width, height, center, occupied, rng, ArtGap(4), ArtGap(12), true, _spaced, -1, {}, "", shapes, "prop:paifang", reservedShapesBlocked, reservedShapesWalk)
	if _gate.x < 0:
		# 前面几步都不成时逐步放宽南侧限制和间距
		_gate = ClusterCell(tiles, width, height, center, occupied, rng, ArtGap(2), ArtGap(12), false, _spaced, -1, {}, "", shapes, "prop:paifang", reservedShapesBlocked, reservedShapesWalk)
	if _gate.x < 0:
		_gate = ClusterCell(tiles, width, height, center, occupied, rng, 1, 20, false, [], -1, {}, "", shapes, "prop:paifang", reservedShapesBlocked, reservedShapesWalk)
	if _gate.x >= 0:
		AddClusterProp(objects, occupied, _gate, "paifang", "gate", reservedShapesBlocked, reservedShapesWalk, shapes)
		_spaced.append(_gate)
		# 城中心↔大门的走廊必须一直空着：配楼一落在走廊上，碎石路要么从房子里穿过去，
		# 否则可能绕不开 , 直接断在门口 , 用户 11 月 4 日反馈门被堵住出不了村 . 两种 L 形都预留 .
		for _rawCell in LCorridor(center, _gate, 0) + LCorridor(center, _gate, 1):
			# 走廊上的格
			var _corridorCell: Vector2i = _rawCell
			_reserved[_corridorCell] = true
		# 两盏石灯围着大门放
		var _lanternSpots: Array = [_gate]
		# 逐盏放石灯
		for _i in range(2):
			# 石灯候选格, 优先挨着大门
			var _lanternCell := ClusterCell(tiles, width, height, _gate, occupied, rng,
				ArtGap(1), ArtGap(12), false, _lanternSpots, 0, _reserved,
				"", shapes, "prop:lantern", reservedShapesBlocked, reservedShapesWalk)
			if _lanternCell.x < 0:
				_lanternCell = ClusterCell(tiles, width, height, _gate, occupied, rng, 1, 20, false, [], -1, _reserved, "", shapes, "prop:lantern", reservedShapesBlocked, reservedShapesWalk)
			if _lanternCell.x < 0:
				break
			AddClusterProp(objects, occupied, _lanternCell, "lantern", "lantern", reservedShapesBlocked, reservedShapesWalk, shapes)
			_lanternSpots.append(_lanternCell)
		# 大门附近找一座石龛的落点
		var _shrineCell := ClusterCell(tiles, width, height, _gate, occupied, rng, ArtGap(1), ArtGap(12), false, _lanternSpots, 0, _reserved, "", shapes, "prop:shrine", reservedShapesBlocked, reservedShapesWalk)
		if _shrineCell.x < 0:
			_shrineCell = ClusterCell(tiles, width, height, _gate, occupied, rng, 1, 20, false, [], -1, _reserved, "", shapes, "prop:shrine", reservedShapesBlocked, reservedShapesWalk)
		if _shrineCell.x >= 0:
			AddClusterProp(objects, occupied, _shrineCell, "shrine", "shrine", reservedShapesBlocked, reservedShapesWalk, shapes)
	# 配楼落点列表
	var _buildings: Array = []
	# 复制一份城市建筑键列表, 后面洗牌
	var _keys := ADVENTURE_MODEL_DEFINE.CITY_BUILDINGS.duplicate()
	# Fisher Yates 洗牌
	for _i in range(_keys.size() - 1, 0, -1):
		# 随机交换位置
		var _j := rng.randi_range(0, _i)
		# 临时变量用于交换
		var _tmp: String = _keys[_i]
		_keys[_i] = _keys[_j]
		_keys[_j] = _tmp
	# 配楼数量随机 4 到 6 栋
	var _count := rng.randi_range(4, 6)
	# 逐栋找配楼落点
	for _i in range(_count):
		# 循环取一个建筑键
		var _pick := str(_keys[_i % _keys.size()])
		# 配楼候选格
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


# 算两点之间的 L 形走廊格, 两种拐法由 order 决定
static func LCorridor(a: Vector2i, b: Vector2i, order: int) -> Array:
	# 走廊格列表
	var _cells: Array = []
	# 从起点开始走
	var _cursor := a
	if order == 1:
		while _cursor.y != b.y:
			_cursor.y += signi(b.y - _cursor.y)
			_cells.append(_cursor)
		while _cursor.x != b.x:
			_cursor.x += signi(b.x - _cursor.x)
			_cells.append(_cursor)
		return _cells
	# 另一种拐法先横着走到目标列, 再竖着走到目标行
	while _cursor.x != b.x:
		_cursor.x += signi(b.x - _cursor.x)
		_cells.append(_cursor)
	while _cursor.y != b.y:
		_cursor.y += signi(b.y - _cursor.y)
		_cells.append(_cursor)
	return _cells


# 从中心逐圈向外找最近的有效点, 圈内顺序随机, 但绝不跳过更近的圈
static func ClusterCell(tiles: Array, width: int, height: int, center: Vector2i, occupied: Dictionary, rng: RandomNumberGenerator, minRadius: int, maxRadius: int, southOnly: bool, spaced: Array, gap: int = -1, reserved: Dictionary = {}, key: String = "", shapes: Dictionary = {}, shapeKey: String = "", reservedBlocked: Dictionary = {}, reservedWalk: Dictionary = {}) -> Vector2i:
	# 从最小半径往外逐圈找
	for _radius in range(minRadius, maxRadius + 1):
		# 这一圈所有候选偏移
		var _ring: Array = []
		# 纵向扫过这一圈包围盒
		for _dy in range(-_radius, _radius + 1):
			# 横向扫过这一圈包围盒
			for _dx in range(-_radius, _radius + 1):
				if maxi(absi(_dx), absi(_dy)) != _radius:
					continue
				# 当前偏移
				var _offset := Vector2i(_dx, _dy)
				if southOnly and _offset.x + _offset.y <= 0:
					continue
				_ring.append(_offset)
		# 洗牌这一圈的候选偏移
		for _i in range(_ring.size() - 1, 0, -1):
			# 随机交换位置
			var _j := rng.randi_range(0, _i)
			# 临时变量用于交换
			var _tmp: Vector2i = _ring[_i]
			_ring[_i] = _ring[_j]
			_ring[_j] = _tmp
		# 逐个试这一圈的格
		for _rawOff in _ring:
			# 实际地图坐标
			var _cell := center + (_rawOff as Vector2i)
			if ClusterOk(tiles, width, height, _cell, occupied, center, spaced, gap, reserved, key, shapes, shapeKey, reservedBlocked, reservedWalk):
				return _cell
	return Vector2i(-1, -1)


# 判断城内建筑候选格能不能落, 查间距, 地形, 离水离路和占地冲突
static func ClusterOk(tiles: Array, width: int, height: int, cell: Vector2i, occupied: Dictionary, center: Vector2i, spaced: Array, gap: int = -1, reserved: Dictionary = {}, key: String = "", shapes: Dictionary = {}, shapeKey: String = "", reservedBlocked: Dictionary = {}, reservedWalk: Dictionary = {}) -> bool:
	# gap 缺省为负一 , 按立绘系数取建筑缝 . 显式传 0 或 1 时 , 例如石灯贴门 , 放不下时退一档 , 按传入值计算 .
	# 缝的基数 3：两栋建筑的占地（墙身带最远探到身后 3 格多）叠在一起会把城里连成一片红。
	if gap < 0:
		gap = ArtGap(3)
	if reserved.has(cell):
		return false
	if cell.x < 1 or cell.y < 1 or cell.x >= width - 1 or cell.y >= height - 1:
		return false
	if cell == center or occupied.has(cell):
		return false
	# 和其他已占位点比间距
	for _rawOther in spaced:
		# 已占位点坐标
		var _other: Vector2i = _rawOther
		if _other == cell:
			continue
		if maxi(absi(_other.x - cell.x), absi(_other.y - cell.y)) <= gap:
			return false
	# 候选格地形
	var _terrain := int(tiles[cell.y][cell.x])
	if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.ROCK or IsPath(_terrain):
		return false
	# 城镇建筑也不许贴着水，立绘会压到水面上。
	if not DryAround(tiles, width, height, cell, ArtGap(2)):
		return false
	# 建筑占地（含压在路面上的格）整块保封，一挨着路就把路咬断几格，
	# 所以落点身后那一片必须没有路面 , 占地只朝画面左后方铺 , 实测最远到负 4 , 负 5 .
	# 净空就按那一片量。牌坊（key 为空）是门本身，不适用。
	if key != "" and not PathClearBehind(tiles, width, height, cell, ArtGap(4)):
		return false
	# 候选自己的整块占地也要避水：蓝圈压到水面上，运行时那格永远不可走。
	var _probeKey := shapeKey
	if _probeKey.is_empty() and not key.is_empty():
		_probeKey = "prop:%s" % key
	# 整块占地 , 包括红格 , 蓝格和交互点 , 不允许压住山石立绘 . 蓝格放置成功后会变成可走 .
	# 压在山体 footprint 上等于把山开出洞；山石只有锚点在 occupied 里，这里按 cover 查。
	if not RockCover.is_empty():
		# 整块占地不许压到山石立绘
		for _rawOff in AllShapeOffsets(_probeKey, shapes):
			if RockCover.has(cell + (_rawOff as Vector2i)):
				return false
	# 障碍格不许越界也不许压水
	for _rawOff in ShapeOffsets(_probeKey, shapes):
		# 当前障碍格坐标
		var _at: Vector2i = cell + (_rawOff as Vector2i)
		if _at.x < 0 or _at.y < 0 or _at.x >= width or _at.y >= height:
			return false
		if int(tiles[_at.y][_at.x]) == ADVENTURE_MODEL_DEFINE.WATER:
			return false
	# 红格不许压进别人蓝格；蓝格也不许压进别人红格。蓝蓝/红红重叠不影响行走。
	for _rawOff in BlockedOffsets(_probeKey, shapes):
		# 红格坐标, 不许压到别人的蓝格
		var _blockedAt: Vector2i = cell + (_rawOff as Vector2i)
		if reservedWalk.has(_blockedAt):
			return false
	# 蓝格坐标, 不许压到别人的红格
	for _rawOff in PassageOffsets(_probeKey, shapes):
		# 当前蓝格坐标
		var _walkAt: Vector2i = cell + (_rawOff as Vector2i)
		if reservedBlocked.has(_walkAt):
			return false
	return true


# 判断落点身后一片有没有路, 避免建筑压断道路
static func PathClearBehind(tiles: Array, width: int, height: int, cell: Vector2i, extent: int) -> bool:
	# 纵向扫过落点身后区域
	for _dy in range(-extent, 1):
		# 横向扫过落点身后区域
		for _dx in range(-extent, 1):
			# 身后区域当前格
			var _at := cell + Vector2i(_dx, _dy)
			if _at.x < 0 or _at.y < 0 or _at.x >= width or _at.y >= height:
				continue
			if IsPath(int(tiles[_at.y][_at.x])):
				return false
	return true


# 新建城内建筑物件并登记到物件表和预约表
static func AddClusterProp(objects: Array, occupied: Dictionary, cell: Vector2i, key: String, tag: String,
		reservedBlocked: Dictionary = {}, reservedWalk: Dictionary = {}, shapes: Dictionary = {}) -> void:
	# 新建城内建筑物件
	var _obj := {
		"id": "prop_%d" % objects.size(),
		"type": "prop",
		"x": cell.x,
		"y": cell.y,
		"variant": key,
		"name": str(ADVENTURE_MODEL_DEFINE.CITY_BUILDING_NAMES.get(key, "建筑")),
		# 城内建筑一律挡路, 并记上城内标签
		"block": true,
		"city": tag,
	}
	objects.append(_obj)
	occupied[cell] = _obj["id"]
	# 配楼/门/石灯/石龛自己画的整块占地也预约：后面刷的树/资源/矿洞不会压进来。
	ReserveShapeCells(reservedBlocked, reservedWalk, cell, "prop:%s" % key, str(_obj["id"]), shapes)


# ---------------------------------------------------------------- 组（整体刷出的小群落）

# 读 JSON 文件的数组内容, 失败返回空数组
static func JsonRows(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	# 直接把 JSON 文本解析成数据
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return _parsed if _parsed is Array else []


# 读组配置表
static func LoadGroups() -> Array:
	return JsonRows(GROUPS_PATH)


# 算局部定位成员需要的最少组盒边长
static func LocalExtentSide(x: int, y: int, key: String, shapes: Dictionary) -> int:
	# 偏移范围的最大坐标
	var _hi := Vector2i.ZERO
	# 偏移范围的最小坐标
	var _lo := Vector2i.ZERO
	# 遍历形状偏移求包围盒
	for _raw in ShapeOffsets(key, shapes):
		# 当前偏移
		var _off: Vector2i = _raw
		_hi.x = maxi(_hi.x, _off.x)
		_hi.y = maxi(_hi.y, _off.y)
		_lo.x = mini(_lo.x, _off.x)
		_lo.y = mini(_lo.y, _off.y)
	return maxi(maxi(x + _hi.x + 1, x - _lo.x), maxi(y + _hi.y + 1, y - _lo.y))


# 村庄禁区在组盒外再扩的格数
const SETTLEMENT_TOWN_MARGIN := 3


# 判断一个组是不是村庄, 主建筑达到 3 栋就算
static func GroupIsSettlement(def: Dictionary) -> bool:
	return GroupMajorBuildingCount(def) >= 3


# 收集村庄和城镇的禁区矩形, 生成期和运行期共用
static func SettlementRects(map: Dictionary, groups: Array, shapes: Dictionary = {}) -> Array:
	# 收集所有村庄禁区矩形
	var _rects: Array = []
	# 组定义按 id 建索引
	var _defs := {}
	# 遍历组定义
	for _raw in groups:
		if _raw is Dictionary:
			_defs[str((_raw as Dictionary).get("id", ""))] = _raw
	# 每个组实例的组锚点
	var _anchors := {}
	# 扫物件找各组的组锚点
	for _raw in (map.get("objects", []) as Array):
		if not (_raw is Dictionary):
			continue
		# 当前物件
		var _obj: Dictionary = _raw
		# 物件所属的组 id
		var _gid := str(_obj.get("group", ""))
		if _gid.is_empty() or _anchors.has(_gid):
			continue
		# 读组锚点, 兼容多种存法
		var _anchor := CellOfAny(_obj.get("groupAnchor", null))
		if _anchor.x >= 0:
			_anchors[_gid] = _anchor
	# 每个村庄组按盒子加外扩边距生成禁区
	for _gid in _anchors.keys():
		# 该组的定义
		var _def: Variant = _defs.get(_gid, null)
		if not (_def is Dictionary) or not GroupIsSettlement(_def):
			continue
		# 组盒加 3 格边距
		var _box := Rect2i(_anchors[_gid], GroupBoxSize(_def, shapes))
		_rects.append(_box.grow(SETTLEMENT_TOWN_MARGIN))
	# 再收集城镇城堡的禁区
	for _raw in (map.get("objects", []) as Array):
		if not (_raw is Dictionary):
			continue
		# 当前城堡物件
		var _town: Dictionary = _raw
		if str(_town.get("type", "")) != "town":
			continue
		# 城堡锚点格
		var _cell := Vector2i(int(_town.get("x", -1)), int(_town.get("y", -1)))
		if _cell.x < 0:
			continue
		# 包围盒左上起点
		var _minCell := _cell
		# 包围盒右下起点
		var _maxCell := _cell
		# 城堡配楼列表
		var _cluster: Variant = _town.get("cluster", [])
		if _cluster is Array:
			# 逐个配楼扩大包围盒
			for _rawCell in (_cluster as Array):
				# 配楼格坐标
				var _c := CellOfAny(_rawCell)
				if _c.x >= 0:
					_minCell.x = mini(_minCell.x, _c.x)
					_minCell.y = mini(_minCell.y, _c.y)
					_maxCell.x = maxi(_maxCell.x, _c.x)
					_maxCell.y = maxi(_maxCell.y, _c.y)
		# 大门位置也纳入包围盒
		var _gate := CellOfAny(_town.get("gate", null))
		if _gate.x >= 0:
			_minCell.x = mini(_minCell.x, _gate.x)
			_minCell.y = mini(_minCell.y, _gate.y)
			_maxCell.x = maxi(_maxCell.x, _gate.x)
			_maxCell.y = maxi(_maxCell.y, _gate.y)
		# 用包围盒加外扩边距生成禁区矩形
		_rects.append(Rect2i(
			Vector2i(_minCell.x - SETTLEMENT_TOWN_MARGIN, _minCell.y - SETTLEMENT_TOWN_MARGIN),
			Vector2i(_maxCell.x - _minCell.x + 1 + SETTLEMENT_TOWN_MARGIN * 2,
				_maxCell.y - _minCell.y + 1 + SETTLEMENT_TOWN_MARGIN * 2)))
	return _rects


# 把多种存法的坐标统一读成格坐标
static func CellOfAny(raw: Variant) -> Vector2i:
	if raw is Vector2i:
		return raw
	if raw is Array and (raw as Array).size() >= 2:
		return Vector2i(int((raw as Array)[0]), int((raw as Array)[1]))
	if raw is Dictionary:
		return Vector2i(int((raw as Dictionary).get("x", -1)), int((raw as Dictionary).get("y", -1)))
	# 存档读回的城格是 Vector2i 经 JSON 往返后的 "(x, y)" 字符串 , 与 RunSnapshot 的格式一致 .
	# 不认字符串会让城簇包围盒塌回锚点，村镇禁区形同虚设。
	if raw is String:
		# 去掉字符串两端空白
		var _text := (raw as String).strip_edges()
		if _text.begins_with("(") and _text.ends_with(")"):
			# 去掉括号后按逗号拆成两段
			var _parts := _text.substr(1, _text.length() - 2).split(",")
			if _parts.size() >= 2 and _parts[0].strip_edges().is_valid_int() \
					and _parts[1].strip_edges().is_valid_int():
				return Vector2i(int(_parts[0].strip_edges()), int(_parts[1].strip_edges()))
	return Vector2i(-1, -1)


# 数组内主建筑的数量
static func GroupMajorBuildingCount(def: Dictionary) -> int:
	# 主建筑计数器
	var _count := 0
	# 取组定义的成员数组
	var _elements: Variant = def.get("elements", [])
	if not (_elements is Array):
		return 0
	# 遍历成员
	for _raw in _elements:
		if not (_raw is Dictionary):
			continue
		# 当前成员字典
		var _element: Dictionary = _raw
		if str(_element.get("kind", "building")) != "building":
			continue
		# 成员用的建筑外观键
		var _variant := str(_element.get("variant", ""))
		if ADVENTURE_MODEL_DEFINE.CITY_BUILDINGS.has(_variant):
			_count += 1
	return _count


# 按组内成员自动算组盒尺寸, 正方形, 不用手填宽高
static func GroupBoxSize(def: Dictionary, shapes: Dictionary = {}) -> Vector2i:
	# 开启独立布置的组：尺寸完全按已摆放部件实际占地的外接矩形贴边计算（无预设大小） .
	if GROUP_LAYOUT.IsFixedLayout(def):
		return GROUP_LAYOUT.LayoutBoxSize(def, shapes)
	# 盒子大约要容纳的格数
	var _needed := 0
	# 由局部定位成员撑出的最小边长
	var _extent := 0
	# 取组定义成员数组
	var _elements: Variant = def.get("elements", [])
	if _elements is Array:
		# 遍历成员估算盒子大小
		for _raw in _elements:
			if not (_raw is Dictionary):
				continue
			# 当前成员字典
			var _element: Dictionary = _raw
			# 是不是建筑成员
			var _isBuilding := str(_element.get("kind", "building")) == "building"
			if not _isBuilding:
				_needed += 1
			else:
				# 建筑外观键
				var _key := str(_element.get("variant", ""))
				# 建筑占地大小, 没画形状按 3 格估
				var _footprint := ShapeOffsets("prop:%s" % _key, shapes).size() if not _key.is_empty() else 0
				_needed += 1 + (_footprint if _footprint > 0 else 3)
				# 建筑可附加 NPC（生成时刷在建筑旁）：多占一格。
				if not str(_element.get("npc", "")).is_empty():
					_needed += 1
			# 局部定位成员（组框内刚性坐标）：盒子必须罩住它和它的整块画格。
			if _element.has("x") and _element.has("y"):
				# 局部定位的建筑用 prop 形状键
				var _localKey := "prop:%s" % str(_element.get("variant", "")) if _isBuilding else ""
				_extent = maxi(_extent, LocalExtentSide(int(_element.get("x", 0)),
					int(_element.get("y", 0)), _localKey, shapes))
			# 附加NPC自带局部定位（npcX/npcY）：同样罩进盒（附加是 1 格的人）。
			if _isBuilding and _element.has("npcX") and _element.has("npcY"):
				_extent = maxi(_extent, LocalExtentSide(int(_element.get("npcX", 0)),
					int(_element.get("npcY", 0)), "", shapes))
	# 按成员数估算正方形边长, 限制在 2 到 30
	var _autoSide := clampi(ceili(sqrt(float(maxi(_needed, 1)) * 1.5)), 2, 30)
	# 取估算边长和局部定位范围的较大值, 上限 64
	var _side := clampi(maxi(_autoSide, _extent), 2, 64)
	return Vector2i(_side, _side)


# 读 NPC 配置表
static func LoadNpcs() -> Array:
	return JsonRows(NPCS_PATH)


# 读敌人列表, 把队伍配置合并到队长角色数据上
static func LoadEnemies() -> Array:
	# 读敌人队伍表
	var _teams := JsonRows(ENEMIES_PATH)
	# 读英雄角色表, 用来补队伍成员信息
	var _characters := JsonRows(HEROES_PATH)
	if _characters.is_empty():
		return _teams
	# 角色按 tag, 名字或 id 建索引
	var _byTag := {}
	# 逐个角色建索引
	for _raw in _characters:
		if _raw is Dictionary:
			# 当前角色字典
			var _character: Dictionary = _raw
			# 优先用 tag, 没有再用名字或 id
			var _key := str(_character.get("tag", "")).strip_edges()
			if _key.is_empty():
				_key = str(_character.get("name", "")).strip_edges()
			if _key.is_empty():
				_key = str(_character.get("id", ""))
			_byTag[_key] = _character
	# 合并后的敌人列表
	var _out: Array = []
	# 逐支队伍合并队长角色数据
	for _raw in _teams:
		if not (_raw is Dictionary):
			continue
		# 当前队伍字典
		var _team: Dictionary = _raw
		# 队长标识
		var _leader := str(_team.get("leader", "")).strip_edges()
		if _leader.is_empty():
			_out.append(_team)
			continue
		# 按队长标识查角色行
		var _row: Variant = _byTag.get(_leader)
		if _row is Dictionary:
			# 复制角色行并挂上队伍配置
			var _merged: Dictionary = (_row as Dictionary).duplicate()
			_merged["team"] = _team
			_out.append(_merged)
	return _out


# 按标识找敌人行, 找不到再去英雄表找
static func EnemyOf(enemies: Array, enemyId: String) -> Dictionary:
	# 先在敌人列表里按 tag, 名字或 id 找
	for _raw in enemies:
		if _raw is Dictionary:
			# 当前敌人行
			var _row: Dictionary = _raw
			# 三个标识字段逐个比对
			for _key in ["tag", "name", "id"]:
				if str(_row.get(_key, "")) == enemyId:
					return _row
	# 队伍表里没有这个身份时，退回角色表：精英队的成员/队长可以是任意角色，
	# 不要求它同时是某支随机队伍的队长（固定精英组直接按角色行刷）。
	for _raw in JsonRows(HEROES_PATH):
		if _raw is Dictionary:
			# 当前角色行
			var _character: Dictionary = _raw
			# 三个标识字段逐个比对
			for _key in ["tag", "name", "id"]:
				if str(_character.get(_key, "")) == enemyId:
					return _character
	return {}


# 按标识找敌人的队伍配置
static func EnemyTeamOf(enemies: Array, teamId: String) -> Dictionary:
	# 遍历敌人列表找队伍配置
	for _raw in enemies:
		if not (_raw is Dictionary):
			continue
		# 取行里挂的队伍字典
		var _team: Variant = (_raw as Dictionary).get("team", {})
		if not (_team is Dictionary):
			continue
		# 三个标识字段逐个比对
		for _key in ["tag", "name", "id"]:
			if str((_team as Dictionary).get(_key, "")) == teamId:
				return _team
	return {}


# 把队伍字典整理成运行时用的队伍配置
static func RuntimeTeamConfig(team: Dictionary, fallbackId: String) -> Dictionary:
	return {
		"id": str(team.get("tag", team.get("name", team.get("id", fallbackId)))),
		"members": team.get("members", []),
		"mode": str(team.get("memberMode", "fixed")),
		"min": int(team.get("memberMin", 1)),
		"max": int(team.get("memberMax", 1)),
		"waves": team.get("waves", []),
	}


# 取敌人显示名, 找不到用怪物统称
static func EnemyName(enemies: Array, enemyId: String) -> String:
	# 找不到名字时用怪物统称
	var _fallback := str(ADVENTURE_MODEL_DEFINE.OBJECT_NAMES.get("monster", "怪物"))
	if enemyId.is_empty():
		return _fallback
	# 按 id 查敌人真名
	var _name := str(EnemyOf(enemies, enemyId).get("name", "")).strip_edges()
	return _name if not _name.is_empty() else _fallback


# 从敌人表随机挑一个可用标识
static func RandomEnemyKey(enemies: Array, rng: RandomNumberGenerator) -> String:
	# 收集所有可用敌人标识
	var _ids: Array = []
	# 遍历敌人列表取标识
	for _raw in enemies:
		if _raw is Dictionary:
			# 当前敌人行
			var _row: Dictionary = _raw
			# 优先用 tag, 没有再用名字或 id
			var _id := str(_row.get("tag", "")).strip_edges()
			if _id.is_empty():
				_id = str(_row.get("name", "")).strip_edges()
			if _id.is_empty():
				_id = str(_row.get("id", ""))
			# 取到非空标识就收集起来
			if not _id.is_empty():
				_ids.append(_id)
	if _ids.is_empty():
		return ""
	return str(_ids[rng.randi_range(0, _ids.size() - 1)])


# 按 id 找组定义
static func GroupOf(groups: Array, groupId: String) -> Dictionary:
	# 线性查找组定义
	for _raw in groups:
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == groupId:
			return _raw
	return {}


# 按 id 找 NPC 行
static func NpcOf(npcs: Array, npcId: String) -> Dictionary:
	# 线性查找 NPC 行（人物身份按编号 id 归一后比对）
	var _wanted := ConstDefine.IdText(npcId)
	for _raw in npcs:
		if _raw is Dictionary and ConstDefine.IdText((_raw as Dictionary).get("id", "")) == _wanted:
			return _raw
	return {}


# 从景物全表随机挑一个景物键
static func RandomPropKey(rng: RandomNumberGenerator) -> String:
	# 收集全部景物键
	var _keys: Array = []
	# 遍历景物配置表
	for _def in ADVENTURE_MODEL_DEFINE.PROPS:
		if _def is Dictionary and not str(_def.get("key", "")).is_empty():
			_keys.append(str(_def.get("key", "")))
	if _keys.is_empty():
		return ""
	return str(_keys[rng.randi_range(0, _keys.size() - 1)])


# 从 NPC 表随机挑一个 id
static func RandomNpcKey(npcs: Array, rng: RandomNumberGenerator) -> String:
	# 收集所有 NPC 的 id
	var _ids: Array = []
	# 遍历 NPC 列表
	for _raw in npcs:
		if _raw is Dictionary:
			var _key := ConstDefine.IdText((_raw as Dictionary).get("id", ""))
			if not _key.is_empty():
				_ids.append(_key)
	if _ids.is_empty():
		return ""
	return str(_ids[rng.randi_range(0, _ids.size() - 1)])


# 把组摆到地图上, 先放固定组再放随机组
# 把组摆到地图上, 独立布置组先刚性落位 , 再放普通固定组与普通随机组
static func PlaceGroups(tiles: Array, width: int, height: int, objects: Array, occupied: Dictionary,
		reservedBlocked: Dictionary, reservedWalk: Dictionary, shapes: Dictionary,
		rng: RandomNumberGenerator, groups: Array, monsterRespawnDays: int = 0,
		monsterArtBlocked: Dictionary = {}) -> int:
	var _npcs := LoadNpcs()
	var _placed := 0
	# 开启独立布置的组优先按外接矩形刚性落位 , 未找到空地时不拆散并打印原因 .
	for _layoutDef in groups:
		if not (_layoutDef is Dictionary) or not GROUP_LAYOUT.IsFixedLayout(_layoutDef):
			continue
		var _res := GROUP_LAYOUT.PlaceFixedLayoutGroup(tiles, width, height, objects, occupied,
			reservedBlocked, reservedWalk, shapes, RockCover, rng, _layoutDef, monsterRespawnDays)
		_placed += 1 if bool(_res.get("ok", false)) else 0
		if not bool(_res.get("ok", false)):
			print("GROUP_LAYOUT_MISS 独立布置组 %s 未落图：%s" % [str((_layoutDef as Dictionary).get("name", _layoutDef.get("id", ""))), str(_res.get("reason", ""))])
	for _fixedDef in GROUP_LAYOUT.FilterGroupBatch(groups, true, true):
		if PlaceFixedGroup(tiles, width, height, objects, occupied,
				reservedBlocked, reservedWalk, shapes, rng, _fixedDef, _npcs,
				monsterRespawnDays, monsterArtBlocked):
			_placed += 1
	for _randDef in GROUP_LAYOUT.FilterGroupBatch(groups, false, true):
		if PlaceGroupInstance(tiles, width, height, objects, occupied,
				reservedBlocked, reservedWalk, shapes, rng, _randDef, _npcs,
				Vector2i(-1, -1), monsterRespawnDays, monsterArtBlocked):
			_placed += 1
	GROUP_LAYOUT.PrintGroupObjects(objects)
	return _placed


# 落固定位置的组, 先清空组盒范围再落位
static func PlaceFixedGroup(tiles: Array, width: int, height: int, objects: Array,
		occupied: Dictionary, reservedBlocked: Dictionary, reservedWalk: Dictionary,
		shapes: Dictionary, rng: RandomNumberGenerator, def: Dictionary, npcs: Array,
		monsterRespawnDays: int = 0, monsterArtBlocked: Dictionary = {}) -> bool:
	# 算出组盒尺寸
	var _box := GroupBoxSize(def, shapes)
	# 组定义里写死的锚点
	var _anchor := Vector2i(int(def.get("x", -1)), int(def.get("y", -1)))
	if _anchor.x < 1 or _anchor.y < 1 or _anchor.x + _box.x > width - 1 or _anchor.y + _box.y > height - 1:
		return false
	# 组盒和地图边界的交集
	var _rect := Rect2i(_anchor, _box).intersection(Rect2i(0, 0, width, height))
	# 清场后保留的物件
	var _keep: Array = []
	# 遍历现有物件过滤
	for _raw in objects:
		# 当前物件
		var _obj: Dictionary = _raw
		# 物件类型
		var _objType := str(_obj.get("type", ""))
		if _objType == "mountain" or _objType == "mine" or _objType == "town":
			_keep.append(_obj)
			continue
		if _rect.has_point(Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))):
			continue
		_keep.append(_obj)
	objects.clear()
	objects.append_array(_keep)
	# 逐行清空组盒范围
	for _y in range(_rect.position.y, _rect.end.y):
		# 逐列清空组盒范围
		for _x in range(_rect.position.x, _rect.end.x):
			tiles[_y][_x] = ADVENTURE_MODEL_DEFINE.GRASS
			# 当前清空的格
			var _clearCell := Vector2i(_x, _y)
			occupied.erase(_clearCell)
			reservedBlocked.erase(_clearCell)
			reservedWalk.erase(_clearCell)
	if not PlaceGroupInstance(tiles, width, height, objects, occupied,
			reservedBlocked, reservedWalk, shapes, rng, def, npcs, _anchor,
			monsterRespawnDays, monsterArtBlocked):
		return false
	# 整盒预约成红格 , 后面的随机组和物件查重时全部避让 , 只用于生成阶段 , 不写入存档 .
	for _y in range(_rect.position.y, _rect.end.y):
		# 逐列把空格预约成障碍格
		for _x in range(_rect.position.x, _rect.end.x):
			# 当前预约格
			var _reserveCell := Vector2i(_x, _y)
			if not occupied.has(_reserveCell):
				reservedBlocked[_reserveCell] = "fixed:" + str(def.get("id", ""))
	return true


# 落一个组实例, 按组盒整体挑锚点
static func PlaceGroupInstance(tiles: Array, width: int, height: int, objects: Array, occupied: Dictionary,
		reservedBlocked: Dictionary, reservedWalk: Dictionary, shapes: Dictionary,
		rng: RandomNumberGenerator, def: Dictionary, npcs: Array,
		fixedAnchor: Vector2i = Vector2i(-1, -1), monsterRespawnDays: int = 0,
		monsterArtBlocked: Dictionary = {}) -> bool:
	# 组 id
	var _groupId := str(def.get("id", ""))
	# 盒子尺寸自动算（组装什么决定多大），数据里的旧 width/height 不再看。
	var _box := GroupBoxSize(def, shapes)
	# 组盒宽
	var _boxW := _box.x
	# 组盒高
	var _boxH := _box.y
	# 组成员数组
	var _elements: Variant = def.get("elements", [])
	if not (_elements is Array) or (_elements as Array).is_empty():
		return false
	# 有效成员 , 对象为 null 表示只定种类 , 生成时在同表中随机挑一个 .
	# 具体对象必须在表里（表里查不到的丢弃，防止坏数据）。
	# 成员可带局部坐标 , 例如 element.x 与 element.y , 以组框左上角为 0 , 落位等于组锚点加局部坐标 , 属于刚性布局 .
	# 不带的成员盒内随机。建筑元素可带附加NPC（element.npc）：没定位贴在建筑旁，
	# 带 npcX/npcY 就按组框内固定位置刷；表里查不到就只丢附加，房子照刷。
	var _members: Array = []
	# 读敌人表备查
	var _enemies := LoadEnemies()
	# 村庄要求至少 3 栋主建筑 , 村庄里的怪物成员不是单体建筑的附加怪 , 不会落地 .
	# 单体野外建筑（1 栋主建筑）的组仍可带怪物成员，作为建筑附加怪。
	var _villageGroup := GroupIsSettlement(def)
	# 逐个成员解析成落位计划
	for _raw in _elements:
		if not (_raw is Dictionary):
			continue
		# 当前成员定义
		var _element: Dictionary = _raw
		# 成员种类
		var _kind := str(_element.get("kind", "building"))
		# 是不是 NPC 成员
		var _isNpc := _kind == "npc"
		# 是不是怪物成员
		var _isMonster := _kind == "monster"
		# 是不是建筑成员
		var _isBuilding := _kind == "building"
		if _isMonster and _villageGroup:
			continue
		# 显式带队伍归属字段的成员按单个角色处理，不把 enemy 键误当随机队伍别名展开成队长。
		var _explicitTeam := _isMonster and (_element.has("teamKind") or _element.has("teamId") 			or bool(_element.get("teamLeader", false)))
		# 解析出来的具体对象键
		var _key := ""
		# 怪物成员对应的队伍配置
		var _teamCfg: Dictionary = {}
		if _isNpc:
			_key = str(_element.get("npc", ""))
			if _key.is_empty():
				_key = RandomNpcKey(npcs, rng)
				# 随机也挑不到可用 NPC 就放弃这个成员
				if _key.is_empty():
					continue
			elif NpcOf(npcs, _key).is_empty():
				continue
		elif _isMonster:
			# 怪物成员中 enemy 键填队伍 tag , name 或 id , 留空表示生成时从敌人表随机挑一种 .
			_key = str(_element.get("enemy", "")).strip_edges()
			if _key.is_empty():
				_key = RandomEnemyKey(_enemies, rng)
				if _key.is_empty():
					continue
			# 随机队伍别名展开只给未显式标队伍归属的成员, 查不到队长就跳过
			if not _explicitTeam:
				_teamCfg = EnemyTeamOf(_enemies, _key)
				if not _teamCfg.is_empty():
					_key = str(_teamCfg.get("leader", "")).strip_edges()
			if _key.is_empty() or EnemyOf(_enemies, _key).is_empty():
				continue
		# 都不是则按建筑处理, 从景物表取外观键
		else:
			_key = str(_element.get("variant", ""))
			if _key.is_empty():
				_key = RandomPropKey(rng)
				if _key.is_empty():
					continue
		# 建筑附加 NPC 的 id
		var _attach := ""
		# 附加 NPC 在组框内的固定位置, 负值表示没指定
		var _attachLocal := Vector2i(-1, -1)
		if _isBuilding:
			_attach = str(_element.get("npc", ""))
			if not _attach.is_empty() and NpcOf(npcs, _attach).is_empty():
				_attach = ""
			if _element.has("npcX") and _element.has("npcY"):
				_attachLocal = Vector2i(maxi(0, int(_element.get("npcX", 0))),
					maxi(0, int(_element.get("npcY", 0))))
		# 成员在组框内的固定位置, 负值表示没指定
		var _local := Vector2i(-1, -1)
		if _element.has("x") and _element.has("y"):
			_local = Vector2i(maxi(0, int(_element.get("x", 0))), maxi(0, int(_element.get("y", 0))))
		# 覆盖字段 , 不填时运行时读取对应表行 , 即角色数据 . 填了就把内容复制到物件上覆盖表行 .
		var _ai := str(_element.get("ai", "")) if _isNpc else ""
		# NPC 成员可覆盖的对话
		var _dialogue := str(_element.get("dialogue", "")) if _isNpc else ""
		# 建筑成员可覆盖的进入场景 id
		var _sceneId := str(_element.get("sceneId", "")) if _isBuilding else ""
		# 整理好的成员落位信息
		var _member := {"npc": _isNpc, "monster": _isMonster, "key": _key,
			"attach": _attach, "attachLocal": _attachLocal,
			"local": _local, "ai": _ai, "dialogue": _dialogue, "sceneId": _sceneId,
			"level": maxi(1, int(_element.get("level", 1))),
			# 成员级刷新频率覆盖 , 为 0 或缺省时跟随模板默认 , 落子时再取有效值 .
			"respawnDays": maxi(0, int(_element.get("respawnDays", 0)))}
		if _isMonster:
			ADVENTURE_MODEL_DEFINE.CopyMonsterMeta(_member, _element)
			if not _teamCfg.is_empty():
				_member["team"] = RuntimeTeamConfig(_teamCfg, _key)
				_member["teamLeader"] = true
		_members.append(_member)
	# 按组配置抽队伍人数, 再检查成员数是否放得进盒子
	_members = SamplePartyMembers(_members, def, rng)
	if _members.is_empty() or _members.size() > _boxW * _boxH:
		return false
	# 排序：带局部坐标的成员先落（刚性布局先圈地），同类里建筑在前（占地大，先挑好挑）。
	_members.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		# 第一个成员是否带局部坐标
		var _aLocal := (a.get("local", Vector2i(-1, -1)) as Vector2i).x >= 0
		# 第二个成员是否带局部坐标
		var _bLocal := (b.get("local", Vector2i(-1, -1)) as Vector2i).x >= 0
		if _aLocal != _bLocal:
			return _aLocal
		# 第一个成员是不是 NPC 或怪物这种单格对象
		var _aOne := bool(a.get("npc", false)) or bool(a.get("monster", false))
		# 第二个成员是不是 NPC 或怪物这种单格对象
		var _bOne := bool(b.get("npc", false)) or bool(b.get("monster", false))
		return not _aOne and _bOne)
	if fixedAnchor.x >= 0:
		return TryGroupAtAnchor(tiles, width, height, objects, occupied,
				reservedBlocked, reservedWalk, shapes, rng, fixedAnchor, _boxW, _boxH,
				_groupId, _members, npcs, _enemies, true, monsterRespawnDays, monsterArtBlocked)
	# 最多换这么多个锚点碰运气
	for _attempt in range(GROUP_ANCHOR_ATTEMPTS):
		# 在地图内部随机挑组锚点
		var _anchor := Vector2i(
			rng.randi_range(2, maxi(2, width - _boxW - 3)),
			rng.randi_range(2, maxi(2, height - _boxH - 3)))
		if TryGroupAtAnchor(tiles, width, height, objects, occupied,
				reservedBlocked, reservedWalk, shapes, rng, _anchor, _boxW, _boxH,
				_groupId, _members, npcs, _enemies, false, monsterRespawnDays, monsterArtBlocked):
			return true
	return false


# 按组配置的战斗人数区间抽取怪物成员
static func SamplePartyMembers(members: Array, def: Dictionary, rng: RandomNumberGenerator) -> Array:
	if not def.has("battleCountMin") and not def.has("battleCountMax"):
		return members
	# 怪物成员里的队长
	var _leaders: Array = []
	# 普通怪物成员
	var _monsters: Array = []
	# 非怪物成员, 原样保留
	var _others: Array = []
	# 把成员按角色分三类
	for _raw in members:
		if not (_raw is Dictionary):
			continue
		# 当前成员字典
		var _member: Dictionary = _raw
		if not bool(_member.get("monster", false)):
			_others.append(_member)
		elif bool(_member.get("teamLeader", false)):
			_leaders.append(_member)
		else:
			_monsters.append(_member)
	if _leaders.is_empty() and _monsters.is_empty():
		return members
	# 队伍最少出场人数
	var _minCount := maxi(1, int(def.get("battleCountMin", _leaders.size() + _monsters.size())))
	# 队伍最多出场人数
	var _maxCount := maxi(_minCount, int(def.get("battleCountMax", _minCount)))
	# 可选的怪物总数
	var _available := _leaders.size() + _monsters.size()
	_minCount = mini(_minCount, _available)
	_maxCount = mini(_maxCount, _available)
	# 随机的出场人数
	var _count := rng.randi_range(_minCount, _maxCount)
	# 队长必定入选
	var _picked: Array = _leaders.duplicate()
	# 洗牌普通怪物列表
	for _i in range(_monsters.size() - 1, 0, -1):
		# 随机交换位置
		var _j := rng.randi_range(0, _i)
		# 临时变量用于交换
		var _tmp: Dictionary = _monsters[_i]
		_monsters[_i] = _monsters[_j]
		_monsters[_j] = _tmp
	# 从洗好的列表补足人数
	for _member in _monsters:
		if _picked.size() >= _count:
			break
		_picked.append(_member)
	_others.append_array(_picked)
	return _others


# 在指定锚点试着摆下一整组
static func TryGroupAtAnchor(tiles: Array, width: int, height: int, objects: Array,
		occupied: Dictionary, reservedBlocked: Dictionary, reservedWalk: Dictionary,
		shapes: Dictionary, rng: RandomNumberGenerator, anchor: Vector2i,
		boxW: int, boxH: int, groupId: String, members: Array, npcs: Array,
		enemies: Array, fixed: bool = false, monsterRespawnDays: int = 0,
		monsterArtBlocked: Dictionary = {}) -> bool:
	# 组盒里所有格
	var _cells: Array = []
	# 逐行枚举组盒
	for _gy in range(boxH):
		# 逐列枚举组盒
		for _gx in range(boxW):
			_cells.append(anchor + Vector2i(_gx, _gy))
	# 使用生成器自己的 rng 洗牌 , 同种子得到同结果 , 洗牌顺序就是成员的掷格顺序 .
	for _i in range(_cells.size() - 1, 0, -1):
		# 随机交换位置
		var _j := rng.randi_range(0, _i)
		# 临时变量用于交换
		var _tmp: Variant = _cells[_i]
		_cells[_i] = _cells[_j]
		_cells[_j] = _tmp
	# 组内已占用的格
	var _taken: Dictionary = {}
	# 同组落位规划期内生效的红/蓝格预约，口径同全局 reservedBlocked/reservedWalk
	var _plannedBlocked: Dictionary = {}
	var _plannedWalk: Dictionary = {}
	var _plan: Array = []
	var _pendingAttaches: Array = []
	# 逐个成员挑落位格
	for _rawMember in members:
		var _member: Dictionary = _rawMember
		var _isNpc := bool(_member.get("npc", false))
		var _isMonster := bool(_member.get("monster", false))
		var _isBuilding := not _isNpc and not _isMonster
		var _key := str(_member.get("key", ""))
		var _local: Vector2i = _member.get("local", Vector2i(-1, -1))
		var _cell := Vector2i(-1, -1)
		if _local.x >= 0:
			# 局部定位成员 , 格子位置等于组锚点加局部坐标 , 属于组内刚性布局 .
			# 格被组内成员占了（数据冲突）→ 宽容降级为盒内随机；
			# 地形/预约过不去 → 这个锚点摆不下这个布局，整组换锚点。
			var _want := anchor + _local
			if not _taken.has(_want):
				if GroupCellOk(tiles, width, height, occupied, reservedBlocked,
						reservedWalk, shapes, _want, _key, _isBuilding, fixed, _isMonster,
						monsterArtBlocked, _plannedBlocked, _plannedWalk):
					_cell = _want
				else:
					return false
		if _cell.x < 0:
			# 盒内随机挑一个没被组内占用的格
			for _rawCell in _cells:
				# 候选格
				var _candidate: Vector2i = _rawCell
				if _taken.has(_candidate):
					continue
				if not GroupCellOk(tiles, width, height, occupied, reservedBlocked,
						reservedWalk, shapes, _candidate, _key, _isBuilding, fixed, _isMonster,
						monsterArtBlocked, _plannedBlocked, _plannedWalk):
					continue
				_cell = _candidate
				break
		# 盒内找不到可用格, 这个锚点整组摆不下
		if _cell.x < 0:
			return false
		_taken[_cell] = true
		if _isBuilding:
			# 建筑把脚下占地一起占掉：同组后面的成员不许落进这栋楼的脚印。
			for _rawOff in ShapeOffsets("prop:%s" % _key, shapes):
				_taken[_cell + (_rawOff as Vector2i)] = true
			# 同组后落的建筑按全局同一口径避开这栋楼的红格和蓝格（含通道与交互点）。
			ReserveShapeCells(_plannedBlocked, _plannedWalk, _cell, "prop:%s" % _key, "planned_%d" % _plan.size(), shapes)
			# 附加NPC排到建筑全部落定后再挑位：先落的人不会被后落配楼的红格压住，
			# 挑选位置时会自然避开所有建筑的整块占地 , 包括红格和蓝格 .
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
		# 怪物成员带上怪物附加数据, 队伍配置有就一并带上
		if _isMonster:
			ADVENTURE_MODEL_DEFINE.CopyMonsterMeta(_item, _member)
			if _member.has("team"):
				_item["team"] = _member["team"]
		_plan.append(_item)
	# 附加NPC：建筑全部落定后挑位。带局部定位（element.npcX/npcY）→ 按组框内固定位置刚性刷
	# （地形过不去换锚点；被组内成员占了降级贴建筑）；没定位 → 先贴着建筑脚印挑
	# （切比雪夫距离 ≤ 1），贴不下再退全盒任一空格；都没有就整组换锚点。
	# 红格（建筑 footprint）已在 taken 里，所以附加NPC不会刷到任何建筑的红格上。
	# 绑定名单挂到建筑计划项上：建筑实例的 npcs 字段只收这栋楼绑定的 NPC。
	for _rawPlan in _plan:
		var _planItem: Dictionary = _rawPlan
		if bool(_planItem.get("npc", false)) or bool(_planItem.get("monster", false)):
			continue
		var _boundNpcs: Array = []
		for _rawBind in _pendingAttaches:
			var _bindDef: Dictionary = _rawBind
			if _bindDef.get("buildCell", Vector2i(-1, -1)) == _planItem.get("cell", Vector2i(-2, -2)):
				_boundNpcs.append(str(_bindDef.get("key", "")))
		_planItem["npcs"] = _boundNpcs
	for _rawAttach in _pendingAttaches:
		# 当前待处理的附加 NPC 计划
		var _attachDef: Dictionary = _rawAttach
		# 附加 NPC 的 id
		var _attach := str(_attachDef.get("key", ""))
		# 它要贴着的建筑格
		var _buildCell: Vector2i = _attachDef.get("buildCell", Vector2i(-1, -1))
		# 那座建筑的外观键
		var _buildKey := str(_attachDef.get("buildKey", ""))
		# 附加 NPC 的固定局部坐标
		var _attachLocal: Vector2i = _attachDef.get("local", Vector2i(-1, -1))
		# 附加 NPC 最终落点
		var _attachCell := Vector2i(-1, -1)
		if _attachLocal.x >= 0:
			# 按固定局部坐标算出的目标格
			var _wantAttach := anchor + _attachLocal
			if not _taken.has(_wantAttach):
				if GroupCellOk(tiles, width, height, occupied, reservedBlocked,
						reservedWalk, shapes, _wantAttach, _attach, false, fixed):
					_attachCell = _wantAttach
				else:
					return false
		if _attachCell.x < 0:
			# 先试贴着建筑, 放不下再全盒找空位
			for _wantNear in [true, false]:
				# 遍历组盒里的格
				for _rawAttachCell in _cells:
					# 候选格
					var _attachCandidate: Vector2i = _rawAttachCell
					if _taken.has(_attachCandidate):
						continue
					# 要求贴近建筑时跳过离建筑占地太远的格
					if _wantNear and not NearShape(_attachCandidate, _buildCell, _buildKey, shapes):
						continue
					if not GroupCellOk(tiles, width, height, occupied, reservedBlocked,
							reservedWalk, shapes, _attachCandidate, _attach, false, fixed):
						continue
					_attachCell = _attachCandidate
					break
				# 找到就收手, 先近后远两轮都不行就整组换锚点
				if _attachCell.x >= 0:
					break
		if _attachCell.x < 0:
			return false
		_taken[_attachCell] = true
		# 附加 NPC 落位计划带上它绑定建筑的锚点格, 运行时家按建筑旁可站格取 .
		_plan.append({"npc": true, "key": _attach, "cell": _attachCell, "homeBuilding": _buildCell})
	# 全员分到位：按计划落子（物件 id / 占地预约都走原有入口）。
	for _rawItem in _plan:
		# 当前落位计划项
		var _item: Dictionary = _rawItem
		# 已定好的落位格
		var _cell: Vector2i = _item["cell"]
		if bool(_item.get("npc", false)):
			# 查 NPC 表行
			var _row := NpcOf(npcs, str(_item.get("key", "")))
			# 新建 NPC 物件
			var _obj := {
				"id": UniqueObjectId(objects, "npc"),
				"type": "npc",
				"x": _cell.x,
				"y": _cell.y,
				"variant": ConstDefine.IdText(_row.get("id", "")),
				"name": str(_row.get("name", "人物")),
				# 补上头像, 所属组和组锚点坐标
				"portrait": str(_row.get("portrait", "")),
				"group": groupId,
				"groupAnchor": [anchor.x, anchor.y],
			}
			# 组元素上附加的覆盖字段：填了才带上，运行时优先于 NPC 表该行（角色数据）。
			if not str(_item.get("ai", "")).is_empty():
				_obj["ai"] = str(_item.get("ai", ""))
			if not str(_item.get("dialogue", "")).is_empty():
				_obj["dialogue"] = str(_item.get("dialogue", ""))
			# 绑定建筑的附加 NPC 记下建筑锚点格（家 = 这栋建筑旁的可站格）。
			var _homeBuilding: Variant = _item.get("homeBuilding", null)
			if _homeBuilding is Vector2i and (_homeBuilding as Vector2i).x >= 0:
				var _homeCell: Vector2i = _homeBuilding
				_obj["homeBuilding"] = [_homeCell.x, _homeCell.y]
			objects.append(_obj)
			# 只占生成期查重这一格；运行时不封路（npc 站着不挡道）。
			occupied[_cell] = str(_obj["id"])
		elif bool(_item.get("monster", false)):
			# 查敌人行
			var _row := EnemyOf(enemies, str(_item.get("key", "")))
			# 有效刷新频率 , 成员覆盖大于 0 时使用覆盖值 , 否则使用模板默认 , 默认 0 表示不补 .
			var _respawn := maxi(0, int(_item.get("respawnDays", 0)))
			if _respawn <= 0:
				_respawn = monsterRespawnDays
			# 新建怪物物件
			var _obj := {
				"id": UniqueObjectId(objects, "monster"),
				"type": "monster",
				"x": _cell.x,
				"y": _cell.y,
				"name": str(_row.get("name", "怪物")),
				"enemyId": str(_item.get("key", "")),
				# 带上等级, 刷新天数和所属组信息
				"level": maxi(1, int(_item.get("level", 1))),
				"respawnDays": _respawn,
				"group": groupId,
				"groupAnchor": [anchor.x, anchor.y],
			}
			# 怪物成员带的队伍配置
			var _teamCfg: Dictionary = _item.get("team", {})
			if not _teamCfg.is_empty():
				_obj["team"] = _teamCfg
				if str(_item.get("teamId", "")).is_empty():
					_obj["teamId"] = "group_%s_%s" % [groupId, str(_obj["id"])]
				_obj["teamKind"] = str(_item.get("teamKind", "enemy"))
				_obj["teamLeader"] = true
			ADVENTURE_MODEL_DEFINE.CopyMonsterMeta(_obj, _item)
			objects.append(_obj)
			# 与其他怪物保持同一规则 , 只占用生成阶段的查重格 , 运行时不封路 .
			occupied[_cell] = str(_obj["id"])
		else:
			AddClusterProp(objects, occupied, _cell, str(_item.get("key", "")),
				"group:" + groupId, reservedBlocked, reservedWalk, shapes)
			# 刚加进去的建筑物件
			var _placedObj: Dictionary = objects[objects.size() - 1]
			_placedObj["group"] = groupId
			_placedObj["groupAnchor"] = [anchor.x, anchor.y]
			# 组元素上定义的进入房间：填了才带上，运行时优先于建筑数据/interactables。
			if not str(_item.get("sceneId", "")).is_empty():
				_placedObj["sceneId"] = str(_item.get("sceneId", ""))
			# 建筑模型 npcs 字段的实例副本：只放这栋楼绑定的 NPC（随机地图组里那栋建筑选的附加NPC）。
			_placedObj["npcs"] = (_item.get("npcs", []) as Array).duplicate()
	return true


# 判断某格是否贴着建筑占地
static func NearShape(cell: Vector2i, base: Vector2i, key: String, shapes: Dictionary) -> bool:
	# 遍历建筑整块占地的偏移
	for _rawOff in ShapeOffsets("prop:%s" % key, shapes):
		# 建筑占地里的某格
		var _part: Vector2i = base + (_rawOff as Vector2i)
		if absi(cell.x - _part.x) <= 1 and absi(cell.y - _part.y) <= 1:
			return true
	return false


# 判断组元素格能不能落, 不压路水岩和已占格
static func GroupCellOk(tiles: Array, width: int, height: int, occupied: Dictionary,
		reservedBlocked: Dictionary, reservedWalk: Dictionary, shapes: Dictionary,
		cell: Vector2i, key: String, isBuilding: bool, relaxed: bool = false,
		noTree: bool = false, extraBlocked: Dictionary = {},
		localBlocked: Dictionary = {}, localWalk: Dictionary = {}) -> bool:
	if cell.x < 1 or cell.y < 1 or cell.x >= width - 1 or cell.y >= height - 1:
		return false
	# 目标格地形
	var _terrain := int(tiles[cell.y][cell.x])
	if IsPath(_terrain) or _terrain == ADVENTURE_MODEL_DEFINE.WATER \
			or _terrain == ADVENTURE_MODEL_DEFINE.ROCK or _terrain == ADVENTURE_MODEL_DEFINE.LAVA:
		return false
	# 组内怪物成员不会落在森林树格和山石立绘足迹上 , 与随机怪使用同一规则 .
	if noTree and (WORLD_LOGIC.ForestTreeHashOf(_terrain, cell) >= 0 or extraBlocked.has(cell)):
		return false
	if occupied.has(cell) or reservedBlocked.has(cell) or localBlocked.has(cell):
		return false
	if not isBuilding:
		return true
	# 同组内已落建筑的整块占地（红/蓝格与交互点）不许再被后落建筑压到，否则会堵住先落建筑的门。
	if not INTERACT_SHAPES.FootprintFree("prop:%s" % key, shapes, cell, localBlocked, localWalk):
		return false
	if relaxed:
		return true
	# 建筑还要避开蓝格, 整块占地能放下并且离水离路
	if reservedWalk.has(cell):
		return false
	if not ShapeFits(tiles, width, height, occupied, reservedBlocked, reservedWalk,
			cell, "prop:%s" % key, shapes, true):
		return false
	# 城内建筑要求离水
	var _dryMargin := ArtGap(2) if ADVENTURE_MODEL_DEFINE.CITY_BUILDINGS.has(key) else 0
	if _dryMargin > 0 and not DryAround(tiles, width, height, cell, _dryMargin):
		return false
	# 城内建筑身后要离路
	var _pathMargin := ArtGap(4) if ADVENTURE_MODEL_DEFINE.CITY_BUILDINGS.has(key) else 0
	if _pathMargin > 0 and not PathClearBehind(tiles, width, height, cell, _pathMargin):
		return false
	return true


# 按类型在区域内刷指定数量的物件
static func PlaceKind(tiles: Array, _width: int, _height: int, zoneCells: Dictionary, objects: Array, occupied: Dictionary, zoneIndex: int, zoneSeeds: Array, rng: RandomNumberGenerator, type: String, count: int, zoneBuckets: Dictionary = {}, zoneCellPos: Dictionary = {}, reservedBlocked: Dictionary = {}, extraBlocked: Dictionary = {}, avoidForestTrees := false) -> void:
	# 逐个刷出该类型物件
	for _i in range(count):
		# 落点, 默认失败
		var _cell := Vector2i(-1, -1)
		# 最多换 8 个落点重试
		for _attempt in range(8):
			_cell = RandomZoneCell(zoneCells, zoneIndex, zoneSeeds, rng, occupied, zoneBuckets, zoneCellPos)
			if _cell.x < 0:
				return
			# 红格（物件本体）里不刷资源点与宝箱；蓝格可走圈允许。
			if reservedBlocked.has(_cell) or extraBlocked.has(_cell):
				_cell = Vector2i(-1, -1)
				continue
			# 怪物不会落在森林树格上 , 树不在物件仓库中 , 通过树哈希判断 .
			if avoidForestTrees and WORLD_LOGIC.ForestTreeHashOf(int(tiles[_cell.y][_cell.x]), _cell) >= 0:
				_cell = Vector2i(-1, -1)
				continue
			break
		if _cell.x < 0:
			continue
		# 新建资源点或宝箱物件
		var _obj := {
			"id": "%s_%d" % [type, objects.size()],
			"type": type,
			"x": _cell.x,
			"y": _cell.y,
			"zone": zoneIndex,
			"name": str(ADVENTURE_MODEL_DEFINE.OBJECT_NAMES.get(type, type)),
		}
		if type == "resource":
			# 资源点可选种类
			var _resourcePool := ["gold", "sawmill", "ore", "herb"]
			# 随机挑一种资源
			var _resource: String = str(_resourcePool[rng.randi_range(0, _resourcePool.size() - 1)])
			_obj["resource"] = _resource
			_obj["name"] = str(ADVENTURE_MODEL_DEFINE.RESOURCE_NAMES.get(_resource, _resource))
		objects.append(_obj)
		occupied[_cell] = _obj["id"]


# 从山脊里收集可用的矿位
static func CollectRidgeMineSpots(zoneCells: Dictionary, mountainByCell: Dictionary, tiles: Array, width: int, height: int, artBlocked: Dictionary) -> Dictionary:
	# 每个区域可用的矿位
	var _spots: Dictionary = {}
	# 山体真实占地索引 , 记录每个格子被哪座山的锚点压住 , 按 footprint 表判断 , 不只看锚点格 .
	# 矿位判定要用它：立绘比锚点大一圈，只按锚点判会出现"矿洞门口被山图盖住"。
	var _artIndex := MountainArtIndex(mountainByCell)
	# 逐个检查山锚点能不能当矿位
	for _rawCell in mountainByCell.keys():
		# 当前山锚点格
		var _cell: Vector2i = _rawCell
		if not DryAround(tiles, width, height, _cell, ArtGap(2)):
			continue
		# 矿门前五格有没有被挡
		var _frontBlocked := false
		# 逐个检查门前格
		for _offset in MINE_FRONT_OFFSETS:
			if _artIndex.has(_cell + _offset) or artBlocked.has(_cell + _offset):
				_frontBlocked = true
				break
		if _frontBlocked:
			continue
		# 别的山的立绘也不许盖住矿位本格：矿洞要压在山上，不能被山压。
		# 这两条合起来就是"矿洞不许夹在纵向山体中间"：门前（屏幕下方）和本格
		# 都不能有山图 , 只允许背后 , 也就是屏幕上方有山 , 相当于站在纵向山体底部 .
		# 左右有山 , 上下无山 , 相当于站在横向山体中间 , 同样允许 .
		if MountainArtCoversOther(_artIndex, _cell):
			continue
		# 数周围 8 邻有几座山
		var _ridgeLinks := 0
		# 按 8 邻域数山
		for _dy in range(-1, 2):
			# 逐列检查 8 邻域
			for _dx in range(-1, 2):
				if _dx == 0 and _dy == 0:
					continue
				if mountainByCell.has(_cell + Vector2i(_dx, _dy)):
					_ridgeLinks += 1
		if _ridgeLinks == 0:
			continue
		# 矿位所属区域, 找不到为负
		var _zone := -1
		# 矿物朝向是不是南侧
		var _south := false
		# 从近到远找周边所属区域
		for _radius in range(1, 5):
			# 纵向扫过这一圈
			for _dy in range(-_radius, _radius + 1):
				# 横向扫过这一圈
				for _dx in range(-_radius, _radius + 1):
					if maxi(absi(_dx), absi(_dy)) != _radius:
						continue
					# 圈上的邻格
					var _neighbor := _cell + Vector2i(_dx, _dy)
					if zoneCells.has(_neighbor):
						_zone = int(zoneCells[_neighbor])
						_south = _dx + _dy > 0
						break
				# 这一圈找到所属区域就立刻停下
				if _zone >= 0:
					break
			if _zone >= 0:
				break
		# 找不到区域的矿位归到兜底桶的任意朝向
		if _zone < 0:
			if not _spots.has(-1):
				_spots[-1] = {"south": [], "any": []}
			((_spots[-1] as Dictionary)["any"] as Array).append(_cell)
			continue
		if not _spots.has(_zone):
			_spots[_zone] = {"south": [], "any": []}
		# 该区域的矿位桶
		var _bucket: Dictionary = _spots[_zone]
		(_bucket["any"] as Array).append(_cell)
		if _south:
			(_bucket["south"] as Array).append(_cell)
	return _spots


# 建山体真实占地索引, 格到压着它的山锚点数组
static func MountainArtIndex(mountainByCell: Dictionary) -> Dictionary:
	# 格到山锚点的倒排索引
	var _index: Dictionary = {}
	# 遍历所有山锚点建索引
	for _rawCell in mountainByCell.keys():
		# 山锚点格
		var _anchor: Vector2i = _rawCell
		# 山的变体, 决定占地
		var _variant := str((mountainByCell[_anchor] as Dictionary).get("variant", "big"))
		# 山的占地偏移
		var _footprint: Array = MassFootprintOf("mountain", _variant)
		# 把占地每格都挂上这座山
		for _rawOff in _footprint:
			# 被覆盖到的格
			var _covered: Vector2i = _anchor + _rawOff
			# 该格已有的山锚点数组
			var _bucket: Array = _index.get(_covered, [])
			_bucket.append(_anchor)
			_index[_covered] = _bucket
	return _index


# 判断矿位格是不是同时被别的山立绘压着
static func MountainArtCoversOther(index: Dictionary, cell: Vector2i) -> bool:
	# 看有没有别的山锚点也压着这格
	for _rawAnchor in index.get(cell, []):
		if (_rawAnchor as Vector2i) != cell:
			return true
	return false


# 从候选矿位里挑一格可用的
static func PickRidgeMineCell(spots: Dictionary, zoneIndex: int, mountainByCell: Dictionary, placed: Array, rng: RandomNumberGenerator, minSpacing: int = 0, chainCounts: Dictionary = {}, perChainCap: int = 2) -> Vector2i:
	# 先只在本区找, 找不到再跨区找
	for _localOnly in [true, false]:
		# 先挑朝南的矿位, 再挑任意朝向的
		for _band in ["south", "any"]:
			# 这一轮的候选桶。
			var _buckets: Array = []
			if _localOnly and spots.has(zoneIndex):
				_buckets.append(spots[zoneIndex])
			elif not _localOnly:
				# 跨区时把所有区域的桶都拿来
				for _zoneKey in spots.keys():
					_buckets.append(spots[_zoneKey])
			# 逐个桶挑矿位
			for _bucket in _buckets:
				# 当前朝向的候选格池
				var _pool: Array = (_bucket as Dictionary)[_band]
				while not _pool.is_empty():
					# 在池里随机挑下标
					var _index := rng.randi_range(0, _pool.size() - 1)
					# 候选矿位格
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
					# 上下叠着会看起来像一片山脉而不是两个矿 , 这是用户反馈过的问题 .
					if minSpacing > 0 and TooCloseToMine(_cell, placed, minSpacing):
						continue
					if WouldOrphanMine(_cell, placed, mountainByCell):
						continue
					((_bucket as Dictionary)["south"] as Array).erase(_cell)
					((_bucket as Dictionary)["any"] as Array).erase(_cell)
					return _cell
	return Vector2i(-1, -1)


# 判断候选矿位离已落矿位是不是太近
static func TooCloseToMine(cell: Vector2i, placed: Array, spacing: int) -> bool:
	# 和已落矿位逐个比距离
	for _raw in placed:
		# 已落矿位坐标
		var _mineCell: Vector2i = _raw
		# 横坐标差的绝对值
		var _dx := absi(cell.x - _mineCell.x)
		# 纵坐标差的绝对值
		var _dy := absi(cell.y - _mineCell.y)
		if maxi(_dx, _dy) < spacing:
			return true
	return false


# 判断占了这格后有没有已落矿失去全部山体邻居
static func WouldOrphanMine(cell: Vector2i, placed: Array, mountainByCell: Dictionary) -> bool:
	# 检查每一座已落矿
	for _raw in placed:
		# 当前已落矿位
		var _mineCell: Vector2i = _raw
		# 它还剩多少山体邻居
		var _links := 0
		# 数 8 邻山体
		for _dy in range(-1, 2):
			# 逐列数 8 邻
			for _dx in range(-1, 2):
				if _dx == 0 and _dy == 0:
					continue
				# 邻格坐标
				var _neighbor := _mineCell + Vector2i(_dx, _dy)
				if _neighbor == cell:
					continue
				if mountainByCell.has(_neighbor):
					_links += 1
		if _links == 0:
			return true
	return false


# 数某格周围 8 邻有几座山
static func RidgeLinks(cell: Vector2i, mountainByCell: Dictionary) -> int:
	# 相邻山体计数
	var _links := 0
	# 按 8 邻域数
	for _dy in range(-1, 2):
		# 逐列检查 8 邻域
		for _dx in range(-1, 2):
			if _dx == 0 and _dy == 0:
				continue
			if mountainByCell.has(cell + Vector2i(_dx, _dy)):
				_links += 1
	return _links


# 区域位置编码占用的位数
const ZONE_POS_SPAN_BITS := 21
# 区域位置编码的跨度, 用来把区域号和槽位打包成一个整数
const ZONE_POS_SPAN := 1 << ZONE_POS_SPAN_BITS


# 按区域建抽格桶, 记录每格编码位置
static func BuildZoneBuckets(zoneCells: Dictionary) -> Dictionary:
	# 每个区域的格列表
	var _cellsByZone: Dictionary = {}
	# 每个区域格的存活标记，先都用 1 占位。
	var _aliveByZone: Dictionary = {}
	# 格到编码位置的索引
	var _pos: Dictionary = {}
	# 遍历所有区域格建初始桶
	for _rawCell in zoneCells.keys():
		# 当前格
		var _cell: Vector2i = _rawCell
		# 它所属区域
		var _zone := int(zoneCells[_cell])
		# 该区域的格列表
		var _cells: Array = _cellsByZone.get(_zone, [])
		if _cells.is_empty():
			_cells = []
			_cellsByZone[_zone] = _cells
			_aliveByZone[_zone] = []
		(_cells as Array).append(_cell)
		(_aliveByZone[_zone] as Array).append(1)
		_pos[_cell] = _zone * ZONE_POS_SPAN + (_cells as Array).size() - 1
	# 每个区域的抽格桶
	var _buckets: Dictionary = {}
	# 给每个区域建存活数组
	for _zone in _cellsByZone.keys():
		# 该区域的格列表
		var _cells: Array = _cellsByZone[_zone]
		# 存活标记, 1 表示还能抽
		var _alive := PackedByteArray()
		_alive.resize(_cells.size())
		_alive.fill(1)
		_buckets[_zone] = {"cells": _cells, "alive": _alive, "count": _cells.size()}
	return {"buckets": _buckets, "pos": _pos}


# 把被占用的格同步进桶, 标记槽位失效并递减计数
static func SyncZoneBuckets(buckets: Dictionary, pos: Dictionary, occupied: Dictionary) -> void:
	# 被占用的格同步进桶
	for _rawCell in occupied.keys():
		# 查格对应的编码位置
		var _code := int(pos.get(_rawCell, -1))
		if _code < 0:
			continue
		# 编码高位是区域号
		var _bucket: Variant = buckets.get(_code >> ZONE_POS_SPAN_BITS)
		if _bucket == null:
			continue
		# 低位是桶内槽位
		var _slot := _code & (ZONE_POS_SPAN - 1)
		# 该桶的存活数组
		var _alive: PackedByteArray = _bucket["alive"]
		if _alive[_slot] != 0:
			_alive[_slot] = 0
			_bucket["alive"] = _alive
			_bucket["count"] = int(_bucket["count"]) - 1


# 从区域桶里随机抽一个还活着的格
static func RandomZoneCellBucketed(buckets: Dictionary, pos: Dictionary, zoneIndex: int, rng: RandomNumberGenerator, occupied: Dictionary) -> Vector2i:
	# 取该区域的桶
	var _bucket: Variant = buckets.get(zoneIndex)
	if _bucket == null:
		return Vector2i(-1, -1)
	SyncZoneBuckets(buckets, pos, occupied)
	# 还剩多少可抽的格
	var _count := int(_bucket["count"])
	if _count <= 0:
		return Vector2i(-1, -1)
	# 随机挑第几个存活格
	var _index := rng.randi_range(0, _count - 1)
	# 桶里的格列表
	var _cells: Array = _bucket["cells"]
	# 桶的存活数组
	var _alive: PackedByteArray = _bucket["alive"]
	# 已数过的存活格数
	var _seen := -1
	# 线性扫到第 index 个存活格
	for _i in range(_cells.size()):
		if _alive[_i] == 0:
			continue
		_seen += 1
		# 数到目标序号就标记该槽失效并返回这一格
		if _seen == _index:
			_alive[_i] = 0
			_bucket["alive"] = _alive
			_bucket["count"] = _count - 1
			return _cells[_i]
	return Vector2i(-1, -1)


# 从区域里随机挑一个没被占的格
static func RandomZoneCell(zoneCells: Dictionary, zoneIndex: int, _zoneSeeds: Array, rng: RandomNumberGenerator, occupied: Dictionary, zoneBuckets: Dictionary = {}, zoneCellPos: Dictionary = {}) -> Vector2i:
	if not zoneBuckets.is_empty():
		return RandomZoneCellBucketed(zoneBuckets, zoneCellPos, zoneIndex, rng, occupied)
	# 本区还没被占的候选格
	var _candidates: Array = []
	# 遍历区域格挑出属于本区的
	for _cell in zoneCells.keys():
		if int(zoneCells[_cell]) == zoneIndex and not occupied.has(_cell):
			_candidates.append(_cell)
	if _candidates.is_empty():
		return Vector2i(-1, -1)
	return _candidates[rng.randi_range(0, _candidates.size() - 1)]


# 找某格周围一个空着的陆地邻格
static func FreeNeighbor(x: int, y: int, width: int, height: int, landCells: Dictionary, occupied: Dictionary) -> Vector2i:
	# 可用的邻格
	var _options: Array = []
	# 八个相邻方向逐个试
	for _rawDir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN, Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
		# 当前方向
		var _dir: Vector2i = _rawDir
		# 邻格坐标
		var _cell: Vector2i = Vector2i(x, y) + _dir
		if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
			continue
		if landCells.has(_cell) and not occupied.has(_cell):
			_options.append(_cell)
	if _options.is_empty():
		return Vector2i(-1, -1)
	return _options[0]


# ------------------------------------------------------------------ 道路

# 用寻路网格把各城堡和区域中心用道路连起来
static func ConnectRoads(tiles: Array, width: int, height: int, starts: Array, objects: Array, zoneSeeds: Array) -> void:
	if starts.is_empty():
		return
	# 建寻路网格
	var _grid := AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, width, height)
	_grid.cell_size = Vector2(1, 1)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	# 逐行设置可走性
	for _y in range(height):
		# 逐格设置代价
		for _x in range(width):
			# 该格地形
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
		# 建筑格坐标
		var _cell := Vector2i(int((_obj as Dictionary)["x"]), int((_obj as Dictionary)["y"]))
		if _cell.x >= 0 and _cell.y >= 0 and _cell.x < width and _cell.y < height:
			_grid.set_point_solid(_cell, true)
	# 收集所有要连路的锚点
	var _anchors: Array = []
	# 英雄起点所在的城也加入锚点
	for _start in starts:
		# 按 id 找起点对应的城
		var _town := ObjectById(objects, str((_start as Dictionary).get("town", "")))
		if not _town.is_empty():
			_anchors.append(Vector2i(int(_town["x"]), int(_town["y"])))
	# 区域中心也加入锚点
	for _seedCell in zoneSeeds:
		_anchors.append(_seedCell)
	# 其余城堡也加入锚点
	for _obj in objects:
		if str((_obj as Dictionary).get("type", "")) == "town":
			# 城堡格坐标
			var _cell := Vector2i(int(_obj["x"]), int(_obj["y"]))
			if not _anchors.has(_cell):
				_anchors.append(_cell)
	# 已经连进道路网的锚点
	var _linked: Dictionary = {}
	# 起点城先算已连通
	for _start in starts:
		# 按 id 找起点对应的城
		var _town := ObjectById(objects, str((_start as Dictionary).get("town", "")))
		if not _town.is_empty():
			_linked[Vector2i(int(_town["x"]), int(_town["y"]))] = true
	if _linked.is_empty() and not _anchors.is_empty():
		_linked[_anchors[0]] = true
	while _linked.size() < _anchors.size():
		# 这一轮最该连的已连通锚点。
		var _from := Vector2i(-1, -1)
		# 这一轮最该连的未连通锚点。
		var _to := Vector2i(-1, -1)
		# 最小切比雪夫距离
		var _best := 999999
		# 遍历未连通锚点
		for _anchor in _anchors:
			if _linked.has(_anchor):
				continue
			# 和已连通锚点逐个比距离
			for _hub in _linked.keys():
				# 两点切比雪夫距离
				var _d: int = Chebyshev(_anchor, _hub)
				if _d < _best:
					_best = _d
					_from = _hub
					_to = _anchor
		if _to.x < 0:
			break
		# 用寻路网格找路径
		var _path := _grid.get_id_path(_from, _to)
		if _path.size() < 2:
			_linked[_to] = true
			continue
		# 把路径上的可走格改成土路
		for _i in range(1, _path.size()):
			# 路径上的格
			var _cell: Vector2i = _path[_i]
			# 该格地形
			var _terrain := int(tiles[_cell.y][_cell.x])
			if Walkable(_terrain):
				tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.ROAD
		_linked[_to] = true


# 给城堡铺城内石板路和到配楼大门的走廊
static func DrawTownPaths(tiles: Array, width: int, height: int, objects: Array) -> void:
	# 地图上的全部城堡
	var _towns: Array = []
	# 筛出城堡物件
	for _obj in objects:
		if str((_obj as Dictionary).get("type", "")) == "town":
			_towns.append(_obj)
	if _towns.is_empty():
		return
	# 建筑本体所在格不铺碎石路：路铺到门口那格为止。视图里房子脚下那格必封，
	# 路要铺过去就等于画一条直通屋里的路（还会把别的房子底下也铺上路）。
	var _houseCells: Dictionary = {}
	# 收集不能铺路的建筑格
	for _rawObj in objects:
		# 当前物件
		var _solid: Dictionary = _rawObj
		# 物件类型
		var _solidType := str(_solid.get("type", ""))
		if _solidType == "town":
			continue
		if _solidType == "mine":
			_houseCells[Vector2i(int(_solid.get("x", -1)), int(_solid.get("y", -1)))] = true
			continue
		# 只把挡路的景物算建筑格, 可通行的大门牌坊不算
		if _solidType != "prop" or not bool(_solid.get("block", false)):
			continue
		if ADVENTURE_MODEL_DEFINE.GATE_PASSABLE_PROPS.has(str(_solid.get("variant", ""))):
			continue
		_houseCells[Vector2i(int(_solid.get("x", -1)), int(_solid.get("y", -1)))] = true
	# 给每座城堡铺城内石板路
	for _rawTown in _towns:
		# 当前城堡
		var _town: Dictionary = _rawTown
		# 城堡中心格
		var _center := Vector2i(int(_town["x"]), int(_town["y"]))
		# 城堡到每栋配楼都铺一条路
		for _rawCell in _town.get("cluster", []):
			# 配楼格坐标
			var _buildingCell: Vector2i = _rawCell
			PaveCityPath(tiles, width, height, _center, _buildingCell, _houseCells)
		# 城堡到大门的走廊也铺路
		var _gate: Vector2i = _town.get("gate", Vector2i(-1, -1))
		if _gate.x >= 0:
			PaveCityPath(tiles, width, height, _center, _gate, _houseCells)
	# 逐行把城附近的土路升级成石板路
	for _y in range(height):
		# 逐格判断离城堡远近
		for _x in range(width):
			if int(tiles[_y][_x]) != ADVENTURE_MODEL_DEFINE.ROAD:
				continue
			# 当前格坐标
			var _cell := Vector2i(_x, _y)
			# 和每座城堡比距离
			for _rawTown in _towns:
				# 当前城堡
				var _town: Dictionary = _rawTown
				if absi(_cell.x - int(_town["x"])) + absi(_cell.y - int(_town["y"])) <= ArtGap(5):
					tiles[_y][_x] = ADVENTURE_MODEL_DEFINE.CITY_ROAD
					break


# 在城内沿 L 形走廊铺石板路, 尽量避开建筑
static func PaveCityPath(tiles: Array, width: int, height: int, from: Vector2i, to: Vector2i, blocked: Dictionary = {}) -> void:
	# 两种 L 形都摆出来挑：先要既不过水/山，也不从别的建筑格上穿过的；
	# 只剩穿过建筑的就不管了（小图放不下），但绝不铺进建筑格本体。
	var _fallback: Array = []
	# 两种 L 形走廊都尝试
	for _order in [0, 1]:
		# 这一种 L 形对应的路径格
		var _cells: Array = LCorridor(from, to, _order)
		# 路径有没有穿过建筑格
		var _crossesBuilding := false
		# 路径有没有碰水或山岩
		var _blockedTerrain := false
		# 逐格检查路径
		for _rawCell in _cells:
			# 路径上的格
			var _cell: Vector2i = _rawCell
			if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
				_blockedTerrain = true
				break
			# 该格地形
			var _terrain := int(tiles[_cell.y][_cell.x])
			if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
				_blockedTerrain = true
				break
			if _cell != to and blocked.has(_cell):
				_crossesBuilding = true
		if _blockedTerrain:
			continue
		if not _crossesBuilding:
			# 路径干净, 逐格铺石板路
			for _rawCell in _cells:
				# 当前要铺的格
				var _paveTarget: Vector2i = _rawCell
				if blocked.has(_paveTarget):
					continue
				PaveCell(tiles, width, height, _paveTarget)
			return
		if _fallback.is_empty():
			_fallback = _cells
	if _fallback.is_empty():
		return
	# 没有完美路径时退回第一条可行 L 形
	for _rawCell in _fallback:
		# 当前要铺的格
		var _cell: Vector2i = _rawCell
		if blocked.has(_cell):
			continue
		PaveCell(tiles, width, height, _cell)


# 把一格铺成城内石板路, 水和山岩不动
static func PaveCell(tiles: Array, width: int, height: int, cell: Vector2i) -> void:
	if cell.x < 0 or cell.y < 0 or cell.x >= width or cell.y >= height:
		return
	# 目标格地形
	var _terrain := int(tiles[cell.y][cell.x])
	if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
		return
	tiles[cell.y][cell.x] = ADVENTURE_MODEL_DEFINE.CITY_ROAD


# 清理道路两侧 2 格内的山体, 清成土路并删掉盖住走廊的山石物件
static func OpenRoadCorridors(tiles: Array, width: int, height: int, objects: Array) -> void:
	# 记录清成土路的格
	var _cleared: Dictionary = {}
	# 逐行找路格
	for _y in range(height):
		# 逐格找路格
		for _x in range(width):
			if not IsPath(int(tiles[_y][_x])):
				continue
			# 路两侧纵向扩 2 格
			for _dy in range(-2, 3):
				# 横向扩 2 格
				for _dx in range(-2, 3):
					# 走廊范围内的格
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
	# 检查每片清出来的碎块是否连着陆地
	for _raw in _cleared.keys():
		# 碎块搜索起点
		var _start: Vector2i = _raw
		if _visited.has(_start):
			continue
		# 当前碎块包含的格
		var _group: Array = []
		# 碎块有没有挨着别的可行走陆地
		var _touchesLand := false
		# 广度优先队列
		var _queue: Array = [_start]
		_visited[_start] = true
		# 队列读取位置
		var _head := 0
		while _head < _queue.size():
			# 队首格
			var _cell: Vector2i = _queue[_head]
			_head += 1
			_group.append(_cell)
			# 向四个相邻方向扩散
			for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				# 邻格坐标
				var _next: Vector2i = _cell + _dir
				if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
					continue
				if _cleared.has(_next):
					if not _visited.has(_next):
						_visited[_next] = true
						_queue.append(_next)
					continue
				# 邻格不是清理格时, 只要可行走就说明挨着陆地
				if Walkable(int(tiles[_next.y][_next.x])):
					_touchesLand = true
		if not _touchesLand:
			# 孤立碎块改回水面
			for _cell in _group:
				tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.WATER
	# 过滤后保留的物件
	var _kept: Array = []
	# 逐个检查物件是否落在清理格上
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


# 按 id 找物件
static func ObjectById(objects: Array, id: String) -> Dictionary:
	if id.is_empty():
		return {}
	# 线性查找物件 id
	for _raw in objects:
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == id:
			return _raw
	return {}


# 生成不重复的物件 id
static func UniqueObjectId(objects: Array, prefix: String) -> String:
	# 已有物件 id 的集合
	var _used := {}
	# 收集现有 id
	for _raw in objects:
		if _raw is Dictionary:
			_used[str((_raw as Dictionary).get("id", ""))] = true
	# 编号初始值, 从物件总数开始
	var _index := objects.size()
	# 候选 id
	var _id := "%s_%d" % [prefix, _index]
	while _used.has(_id):
		_index += 1
		_id = "%s_%d" % [prefix, _index]
	return _id


# 算两格的切比雪夫距离
static func Chebyshev(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))
