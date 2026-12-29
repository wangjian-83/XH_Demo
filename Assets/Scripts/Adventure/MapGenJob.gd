@tool
class_name AdventureMapJob
extends RefCounted

## 地图生成的分步任务, 调用方每帧调用几次 step 就能一边生成一边刷新读条
## AdventureMapGenerator.Generate 只是把同一个任务一口气跑完, 同种子结果完全一致

# 预载地图生成器脚本, 提供分步生成用到的基础函数
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
@warning_ignore("shadowed_global_identifier")
# 预载冒险模型定义脚本, 提供地形编号和词表
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
# 预载交互形状脚本, 读取物件手画的红格蓝格
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
@warning_ignore("shadowed_global_identifier")
# 预载世界逻辑脚本, 用于树哈希等判断
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 敌人和角色配置表路径
const ENEMIES_PATH := "res://Assets/Config/data/enemies.json"
# 英雄角色配置表路径
const HEROES_PATH := "res://Assets/Config/data/heroes.json"
# 宝箱配置表路径
const CHESTS_PATH := "res://Assets/Config/data/chests.json"

# 相位编号, 地形
const P_TERRAIN := 0
# 相位编号, 海面参数准备
const P_SEA_SETUP := 1
# 相位编号, 海面按行求高度
const P_SEA_ROWS := 2
# 相位编号, 海面阈值排序
const P_SEA_SORT := 3
# 相位编号, 海面落地成水
const P_SEA_APPLY := 4
# 相位编号, 孤岛沉没
const P_SINK := 5
# 相位编号, 山脉生成
const P_MOUNTAINS := 6
# 相位编号, 湖泊生成
const P_LAKES := 7
# 相位编号, 连通岛屿
const P_CONNECT := 8
# 相位编号, 最大连通陆块
const P_COMPONENT := 9
# 相位编号, 陆地集合
const P_LAND_SET := 10
# 相位编号, 区域种子
const P_SEEDS := 11
# 相位编号, 区域地图
const P_ZONE_MAP := 12
# 相位编号, 玩家出生区
const P_PLAYER_ZONE := 13
# 相位编号, 玩家城镇
const P_PLAYER_TOWNS := 14
# 相位编号, 中立城镇
const P_NEUTRAL_TOWN := 15
# 相位编号, 兜底城镇
const P_FALLBACK_TOWNS := 16
# 相位编号, 资源点和宝箱种类
const P_KINDS := 17
# 相位编号, 道路
const P_ROADS := 18
# 相位编号, 城镇小路
const P_TOWN_PATHS := 19
# 相位编号, 道路走廊
const P_CORRIDORS := 20
# 相位编号, 死地填补
const P_POCKETS := 21
# 相位编号, 矿洞
const P_MINES := 22
# 相位编号, 景物
const P_PROPS := 23
# 村庄包围盒外扩的边距格数
const VILLAGE_MARGIN := 3
# 相位编号, 怪物
const P_MONSTERS := 24
# 相位编号, 组
const P_GROUPS := 25
# 相位编号, 洞（副本FB）
const P_CAVES := 26
# 相位编号, 挖掘点
const P_DIG := 27
# 相位编号, 统计
const P_COUNTS := 28
# 相位编号, 完成
const P_FINISH := 29
# 洞随机落点的最大尝试次数
const CAVE_RANDOM_ATTEMPTS := 200
# 洞固定落点附近回退搜索半径
const CAVE_NEAR_RADIUS := 12
# 洞附加NPC贴洞搜索半径
const CAVE_NPC_RADIUS := 6
# 岛屿连通时最多尝试的轮数
const CONNECT_MAX_PASSES := 48

# 超过这个格数就切换到分步生成模式
const FAST_MIN_CELLS := 256 * 256
# 矿洞门前整锥清理的层数上限
const MINE_DOOR_CLEAR_ROWS := 4
# 矿洞门前清理的偏移轴范围
const MINE_DOOR_CLEAR_AXIS := 3
# 区域地图分块处理的格数
const ZONE_CHUNK := 8192
# 区域格删除分块处理的格数
const ERASE_CHUNK := 65536
# 离水距离场分块扫描的行数
const FIELD_ROWS := 64
# 离水距离场 BFS 分块出队的格数
const FIELD_BFS_CHUNK := 32768
# 区域种子扫描分块处理的格数
const SEEDS_CHUNK := 32768
# 死地标注分块处理的格数
const POCKET_LABEL_CELLS := 8192
# 死地填充分块处理的格数
const POCKET_FILL_CELLS := 8192
# 走廊扫描分块处理的行数
const CORRIDOR_SCAN_ROWS := 16
# 走廊 BFS 分块出队的格数
const CORRIDOR_BFS_CELLS := 4096
# 走廊物件过滤分块处理的物件数
const CORRIDOR_OBJECTS := 512
# 山脊行走分块处理的步数
const MOUNTAIN_WALK_STEPS := 128
# 裸岩撒点分块处理的格数
const MOUNTAIN_ROCK_CHUNK := 16
# 岩石簇分块处理的步数
const MOUNTAIN_CLUSTER_CHUNK := 4
# 山口开凿标注分块处理的格数
const PASSAGE_LABEL_CELLS := 8192
# 山口开凿 BFS 分块出队的格数
const PASSAGE_BFS_CELLS := 8192
# 山口凿路分块处理的链步数
const PASSAGE_CARVE_CHUNK := 256
# 山口物件过滤分块处理的物件数
const PASSAGE_OBJECTS_CHUNK := 512
# 连通 BFS 分块出队的格数
const CONNECT_BFS_CELLS := 8192
# 挖湖分块尝试的次数
const LAKE_TRY_CHUNK := 2
# 湖泊网格分块处理的行数
const LAKE_GRID_ROWS := 16
# 湖泊过滤山体分块处理的物件数
const LAKE_FILTER_OBJECTS := 512
# 孤岛标注分块处理的格数
const SINK_LABEL_CELLS := 8192
# 孤岛填充分块处理的格数
const SINK_FILL_CELLS := 8192
# 孤岩扫描分块处理的格数
const SINK_ROCK_CELLS := 4096
# 最大连通块标注分块处理的格数
const COMPONENT_LABEL_CELLS := 8192
# 陆地集合分块处理的格数
const LAND_SET_CHUNK := 16384
# 地形铺设分块处理的行数
const TERRAIN_ROW_CHUNK := 64
# 海岸生成分块处理的行数
const COAST_ROW_CHUNK := 64
# 山岩带分块处理的尝试数
const ROCK_BAND_CHUNK := 16
# 森林斑块分块处理的尝试数
const FOREST_BAND_CHUNK := 8
# 泥土斑块分块处理的尝试数
const DIRT_PATCH_CHUNK := 16
# 道路网格填充分块处理的行数
const ROADS_ROW_CHUNK := 32
# 道路物件分块处理的物件数
const ROADS_OBJECT_CHUNK := 512
# 玩家区域收集水格分块处理的行数
const PLAYER_ZONE_WATER_ROWS := 64

# 每个阶段的相对耗时权重, 只用于读条比例, 不影响生成结果
const WEIGHTS := [
	10.0, 5.0, 540.0, 15.0, 15.0, 60.0, 65.0, 90.0, 350.0, 50.0,
	10.0, 15.0, 40.0, 45.0, 10.0, 5.0, 5.0, 260.0, 20.0, 20.0,
	20.0, 20.0, 15.0, 15.0, 10.0, 6.0, 6.0, 5.0,
]

# 生成完成后的地图字典
var Map: Dictionary = {}
# 是否已全部生成完成
var Done := false
# 当前总进度, 0 到 1
var Progress := 0.0
# 当前步骤的提示文字
var Status := "生成地形"

# 生成选项原始字典
var options: Dictionary
# 地图宽度, 至少 16
var width := 32
# 地图高度, 至少 16
var height := 32
# 兴趣点密度缩放, 由地图面积算出
var poiScale := 1
# 怪物内容档, 取值 random/partial/fixed
var contentMode := "random"
# 固定怪物清单
var fixedMonsters: Array = []
# 随机怪密度倍率, 1 为原公式, 0 不出随机怪
var monsterDensity := 1.0
# 允许怪清单, 部分随机档下随机补足的怪只从这里挑
var monsterRoster: Array = []
# 模板级默认刷新频率, 单位天, 0 表示不补
var monsterRespawnDays := 0
# 动态等级基准, 大于 0 时所有怪等级在基准上下浮动 2 级
var dynamicLevelBase := 0
# 动态等级浮动值, 等级等于基准加减该值, 默认 2
var dynamicLevelSpread := 2
# 模板级怪物等级区间, 关闭动态等级时生效, 非 0 时覆盖各行的静态区间
var monsterLevelMin := 0
# 模板级怪物等级上限
var monsterLevelMax := 0
# 单区公式怪基数, 每区数量等于基数乘区缩放乘总量倍率
var monsterBase := 2
# 怪物立绘占格禁刷表
var monsterArtBlocked: Dictionary = {}
# 挖掘配置字典
var digConfig: Dictionary = {}
# 挖掘类型缓存
var digTypes: Array = []
# 挖掘类型是否已加载
var digTypesLoaded := false
# 已布下的挖掘点字典, 格到挖掘数据
var digCells: Dictionary = {}
# 村庄包围区, 含城镇建筑群和组村庄, 自动刷怪一律不落这里
var villageBlocked: Dictionary = {}
# 组配置清单
var groups: Array = []
# 洞（副本FB）配置清单
var caves: Array = []
# 副本表行缓存
var caveRows: Array = []
# 副本表是否已加载
var caveRowsLoaded := false
# 敌人池缓存
var enemyPool: Array = []
# 敌人池是否已加载
var enemyPoolLoaded := false
# 角色表缓存
var characterTable: Array = []
# 角色表是否已加载
var characterTableLoaded := false
# 宝箱表行与模板宝箱交互行展开的放置队列
var chestRows: Array = []
# 宝箱表是否已加载
var chestRowsLoaded := false
# 待放置的宝箱队列
var chestQueue: Array = []
# 模板是否已配置宝箱行
var templateChestConfigured := false
# 队伍行缓存
var teamRows: Array = []
# 队伍行是否已加载
var teamRowsLoaded := false
# 玩家数量, 1 或 2
var players := 2
# 目标区域数量
var zoneTarget := 0
# 一格区域管多少格陆地, 区域数等于陆地格数除以这个数, 至少 2 个且不设上限
var zoneLandCells := GEN.ZONE_LAND_CELLS_DEFAULT
# 随机种子
var seed := 1
# 随机数生成器
var rng := RandomNumberGenerator.new()
# 地形二维数组, tiles[y][x] 为地形编号
var tiles: Array = []
# 海域占地图面积的比例
var seaRatio := 0.0
# 生成中的山体物件列表
var mountainObjects: Array = []
# 生成期山石立绘占地表, 格到压着它的锚点数组
var rockCover: Dictionary = {}
# 陆地格列表
var land: Array = []
# 陆地格集合, 便于快速判断
var landSet: Dictionary = {}
# 区域种子格列表
var zoneSeeds: Array = []
# 格到所属区域编号的映射
var zoneOf: Dictionary = {}
# 已生成的物件列表
var objects: Array = []
# 格到占用物件编号的映射
var occupied: Dictionary = {}
# 编辑器画出的障碍格, 这是物件本体, 不刷任何东西
var reservedBlocked: Dictionary = {}
# 编辑器画出的可走格, 只挡会封路的物件, 花草/资源/宝箱这类不挡路的可以留
var reservedWalk: Dictionary = {}
# 场景物体手画形状表
var interactShapes: Dictionary = {}
# 是否已把物件形状登记进预约表
var shapesReserved := false
# 玩家出生起点记录列表
var starts: Array = []
# 各玩家的阵营名
var playerOwners: Array = []
# 各玩家的出生区编号
var playerZones: Array = []

# 当前生成相位编号
var phase := P_TERRAIN
# 当前相位已计入的进度值
var phaseCredit := 0.0
# 已完成的进度累计
var progressDone := 0.0
# 权重总和, 用来换算总进度
var progressTotal := 0.0

# 海域总格数
var seaTotal := 0
# 目标海水格数
var seaTargetCells := 0
# 海域岛屿数量
var seaIslands := 0
# 各岛心坐标
var seaCenters: Array = []
# 各岛半径跨度
var seaSpans: Array = []
# 整体旋转角的余弦
var seaCa := 1.0
# 整体旋转角的正弦
var seaSa := 0.0
# 岛形横向纵向拉伸系数
var seaStretch := Vector2.ONE
# 海面噪声种子
var seaNoise := 0
# 海面高度场已算到的行
var seaRow := 0
# 海面高度场数组
var seaHeights := PackedFloat64Array()
# 分形噪声采样表列表
var seaTab: Array = []
# 各层采样表横向最小格下标
var seaTabMinX := PackedInt32Array()
# 各层采样表纵向最小格下标
var seaTabMinY := PackedInt32Array()
# 各层采样表的行跨度
var seaTabSpanY := PackedInt32Array()
# 各层横向采样下标表
var seaXIdx: Array = []
# 各层横向插值系数表
var seaXU: Array = []
# 各层纵向采样下标表
var seaYIdx: Array = []
# 各层纵向插值系数表
var seaYV: Array = []
# 海面高度阈值
var seaThreshold := 0.0

# 岛屿连通 BFS 已完成的轮数
var connectPasses := 0

# 区域循环里的当前下标
var index := 0
# 资源点与宝箱阶段的小步编号, 0 放资源点 1 放宝箱
var kind := 0
# 当前处理到的区域下标
var zone := 0
# 收集到的水格坐标列表
var waterCells: Array = []
# 矿洞阶段是否已初始化
var mineSetupDone := false
# 山体锚点到物件字典的映射
var mineMountains: Dictionary = {}
# 各区域的山脊矿候选点
var mineSpots: Dictionary = {}
# 山石物件编号集合
var mineTerrainIds: Dictionary = {}
# 已放置的矿洞坐标列表
var minePlaced: Array = []
# 各山脊链已放的矿洞数量
var mineChains: Dictionary = {}
# 每区矿洞座数
var minePerZone := 1
# 每区矿洞座数, 取面板每区矿数且不乘区缩放
var mineBase := GEN.MINE_PER_ZONE_DEFAULT
# 矿洞最小间距, 取面板矿洞间距
var mineSpacing := GEN.MINE_SPACING_DEFAULT

# 是否启用分步生成模式
var fast := false
# 区域桶字典, 按区域存格子列表和存活标记
var zoneBuckets: Dictionary = {}
# 格到区域桶内位置的映射
var zoneCellPos: Dictionary = {}
# 区域地图子阶段编号
var zoneStage := 0
# 区域分块处理的游标
var zoneCursor := 0
# 各陆格的区域下标数组
var zoneIds := PackedInt32Array()
# 区域格坐标列表
var zoneKeys: Array = []
# 分桶时各区域收集到的格子
var zoneCellsByZone: Dictionary = {}
# 格到区域桶位置的临时映射
var zoneBucketPos: Dictionary = {}
# 区域分桶是否已开始
var zoneBucketsStarted := false
# 最大连通块子阶段编号
var componentStage := 0
# 陆地集合分块游标
var landSetIndex := 0
# 区域种子子阶段编号
var seedsStage := 0
# 扫描得到的区域种子候选陆地
var seedLand: Array = []
# 离水距离场数组, 下标为一维格坐标
var wfDist := PackedInt32Array()
# 离水距离场 BFS 队列
var wfQueue := PackedInt32Array()
# 离水距离场 BFS 队头下标
var wfHead := 0
# 离水距离场 BFS 队尾下标
var wfTail := 0
# 离水距离场已扫描到的行
var wfRow := 0

# 地形子阶段编号
var terrainStage := 0
# 地形铺设已处理到的行
var terrainRow := 0
# 山岩目标格数
var rockTarget := 0
# 山岩已涂格数
var rockPainted := 0
# 山岩撒点保护计数
var rockGuard := 0
# 森林目标格数
var forestTarget := 0
# 森林已涂格数
var forestPainted := 0
# 森林撒点保护计数
var forestGuard := 0
# 泥土斑块目标数量
var dirtTotal := 0
# 已生成的泥土斑块数量
var dirtIndex := 0

# 道路子阶段编号
var roadsStage := 0
# 道路寻路用的 A 星网格
var roadsGrid: AStarGrid2D = null
# 道路网格填充已处理到的行
var roadsRow := 0
# 道路物件过滤下标
var roadsObjIndex := 0
# 道路锚点坐标列表
var roadsAnchors: Array = []
# 已连通路网的锚点集合
var roadsLinked: Dictionary = {}

# 玩家出生区子阶段编号
var pzStage := 0
# 是否使用离水距离场评分
var pzUseField := false
# 玩家区域收集水格已处理到的行
var pzRow := 0
# 正在评分的区域下标
var pzIndex := 0
# 当前评分最好的区域下标
var pzBest := 0
# 当前最高的水边格数得分
var pzBestScore := -1
# 当前成绩下离最近水的距离
var pzBestWater := 1e18
# 当前成绩下到地图中心的距离平方
var pzBestCenter := 1e18

# 死地与走廊子阶段编号
var pocketsStage := 0
# 死地标注是否已开始
var pocketsStarted := false
# 连通块标注数组, 存每格的组编号
var labLabel := PackedInt32Array()
# 各连通块的格子列表
var labGroups: Array = []
# 连通块 BFS 队列
var labQueue := PackedInt32Array()
# 连通块 BFS 队头下标
var labHead := 0
# 连通块 BFS 队尾下标
var labTail := 0
# 连通块标注已扫描到的格下标
var labScan := 0
# 连通块标注是否正在扩展
var labActive := false
# 当前连通块收集到的格子
var labCells: Array = []
# 当前连通块的编号
var labGid := -1
# 当前死地填充的主陆块下标
var labMain := 0
# 当前填充的小连通块下标
var labGroupIndex := 0
# 当前小连通块内的格子下标
var labCellIndex := 0
# 走廊扫描清出的格子集合
var corCleared: Dictionary = {}
# 走廊扫描已处理到的行
var corY := 0
# 走廊清理格坐标列表
var corKeys: Array = []
# 走廊清理格列表处理下标
var corKeyIndex := 0
# 走廊 BFS 已访问的清理格集合
var corVisited: Dictionary = {}
# 当前走廊连通簇的格子
var corGroup: Array = []
# 当前走廊连通簇的 BFS 队列
var corQueue: Array = []
# 走廊 BFS 队头下标
var corHead := 0
# 当前走廊连通簇是否挨着可行走陆地
var corTouchesLand := false
# 走廊扫描是否已完成
var corScanDone := false
# 走廊 BFS 是否已完成
var corBfsDone := false
# 走廊物件过滤下标
var corObjIndex := 0
# 走廊清理后保留的物件
var corKept: Array = []
# 走廊 BFS 是否正在扩展
var corActive := false
# 道路走廊子阶段编号
var corStage := 0
# BFS 前保存的清理格集合, 供物件过滤复用
var corSavedCleared: Dictionary = {}

# 山脉子阶段编号
var mtStage := 0
# 生成中的山脉物件列表
var mtResult: Array = []
# 已画过的山脊格集合
var mtPainted: Dictionary = {}
# 地图对角线长度, 控制山脊延伸范围
var mtExtent := 0.0
# 可行走格数量
var mtWalkable := 0
# 山链条数
var mtChainCount := 0
# 当前山链下标
var mtChainIndex := 0
# 已生成山链的终点列表
var mtEnds: Array = []
# 山脊行走帧栈
var mtStack: Array = []
# 裸岩目标数量
var mtRockTotal := 0
# 已处理的裸岩数量
var mtRockIndex := 0
# 岩石簇目标数量
var mtClusterTotal := 0
# 已处理的岩石簇数量
var mtClusterIndex := 0
# 当前岩石簇剩余步数
var mtClusterSteps := 0
# 当前岩石簇的游标位置
var mtClusterCursor := Vector2i.ZERO
# 岩石簇是否正在生长
var mtClusterActive := false
# 山口开凿子阶段编号
var mpStage := 0
# 主陆块标签下标
var mpMain := 0
# 格到开凿代价的一维数组
var mpDist := PackedInt32Array()
# 格到父格的一维数组, 用于回走凿路
var mpParent := PackedInt32Array()
# 当前 BFS 前沿队列
var mpFrontier: Array = []
# 下一层 BFS 前沿队列
var mpNext: Array = []
# 当前前沿已出队到的下标
var mpHead := 0
# 待开凿山窝块到接入格的映射
var mpPocket: Dictionary = {}
# 待开凿山窝块编号列表
var mpPocketKeys: Array = []
# 当前开凿的山窝块下标
var mpKeyIndex := 0
# 当前凿路格坐标
var mpCell := Vector2i.ZERO
# 当前山窝已走的凿路步数保护
var mpGuard := 0
# 当前山窝是否正在凿路
var mpActive := false
# 已凿开的格子集合
var mpCleared: Dictionary = {}
# 过滤后保留的山脉物件
var mpKept: Array = []
# 山口开凿阶段物件过滤下标
var mpObjIndex := 0

# 大图连通子阶段编号
var connectStage := 0
# 主陆块连通块下标
var cxMain := 0
# 已被吸收进主陆块的连通块集合
var cxAbsorbed: Dictionary = {}
# 架桥专用随机流, 桥数随水域浮动, 不能扰动主随机流, 否则城镇和出生点会漂
var bridgeRng: RandomNumberGenerator = null
# 格到开凿代价的一维数组
var cxDist := PackedInt32Array()
# 格到父格的一维数组
var cxParent := PackedInt32Array()
# 连通 BFS 前沿队列
var cxFrontier := PackedInt32Array()
# 连通 BFS 队头下标
var cxHead := 0
# 连通 BFS 队尾下标
var cxTail := 0

# 孤岛沉没子阶段编号
var sinkStage := -1
# 孤岩扫描是否已访问的标记数组
var sinkVisited := PackedByteArray()
# 孤岩 BFS 队列
var sinkQueue := PackedInt32Array()
# 孤岩扫描已处理到的格下标
var sinkScan := 0
# 当前孤岩簇的格子列表
var sinkCluster: Array = []
# 孤岩 BFS 队头下标
var sinkHead := 0
# 孤岩 BFS 队尾下标
var sinkTail := 0
# 当前孤岩簇是否挨着可行走陆地
var sinkTouches := false
# 孤岩 BFS 是否正在扩展
var sinkActive := false
# 当前要沉的孤岩格下标
var sinkSinkIndex := 0
# 当前填水的小连通块下标
var sinkGroupIndex := 0
# 当前小连通块内的格子下标
var sinkCellIndex := 0
# 最大连通块标注下标, 负数表示还没标注
var sinkMain := -1

# 湖泊子阶段编号
var lakesStage := 0
# 挖掘目标格数, 扣除河道预算后的湖面积
var lkTarget := 0
# 河道水格预算
var lkChannelBudget := 0
# 已挖出的湖面格数
var lkPainted := 0
# 连续挖湖失败次数
var lkMisses := 0
# 已挖出的湖心列表
var lkCenters: Array = []
# 湖泊过滤山体下标
var lkFilterIndex := 0
# 过滤后保留的山体物件
var lkKept: Array = []


# 初始化任务配置, 读取选项并夹紧各参数范围
func _init(options: Dictionary = {}) -> void:
	self.options = options.duplicate()
	# 读取地图尺寸/区域规模/种子/玩家数等基础选项
	width = maxi(16, int(self.options.get("width", 32)))
	height = maxi(16, int(self.options.get("height", 32)))
	poiScale = clampi(int(round(sqrt(float(width * height) / 4096.0))), 1, 4)
	players = clampi(int(self.options.get("players", 2)), 1, 2)
	zoneLandCells = maxi(1, int(self.options.get("zoneLandCells", GEN.ZONE_LAND_CELLS_DEFAULT)))
	seed = int(self.options.get("seed", 1))
	# 怪物内容档只认 partial 和 fixed, 其余回退随机档
	contentMode = str(self.options.get("contentMode", "random"))
	if contentMode != "partial" and contentMode != "fixed":
		contentMode = "random"
	fixedMonsters = self.options.get("fixedMonsters", [])
	if not (fixedMonsters is Array):
		fixedMonsters = []
	# 怪物密度/允许清单/刷新天数/动态等级/单区基数
	monsterDensity = clampf(float(self.options.get("monsterDensity", 1.0)), 0.0, 4.0)
	monsterRoster = NormalizeRoster(self.options.get("monsterRoster", []))
	monsterRespawnDays = maxi(0, int(self.options.get("monsterRespawnDays", 0)))
	dynamicLevelBase = maxi(0, int(self.options.get("dynamicLevelBase", 0)))
	dynamicLevelSpread = clampi(int(self.options.get("monsterDynamicSpread", 2)), 0, 20)
	monsterLevelMin = clampi(int(self.options.get("monsterLevelMin", 0)), 0, 65535)
	monsterLevelMax = clampi(int(self.options.get("monsterLevelMax", 0)), monsterLevelMin, 65535)
	monsterBase = maxi(0, int(self.options.get("monsterBase", 2)))
	# 矿洞每区座数和最小间距, 0 分别表示不出矿和不限制, 旧地图缺键走常量默认
	mineBase = maxi(0, int(self.options.get("minePerZone", GEN.MINE_PER_ZONE_DEFAULT)))
	mineSpacing = maxi(0, int(self.options.get("mineSpacing", GEN.MINE_SPACING_DEFAULT)))
	# 原始挖掘配置, 类型不对时按空字典处理
	var _rawDig: Variant = self.options.get("dig", {})
	digConfig = _rawDig if _rawDig is Dictionary else {}
	groups = self.options.get("groups", [])
	if not (groups is Array):
		groups = []
	caves = self.options.get("caves", [])
	if not (caves is Array):
		caves = []
	chestQueue = ExpandChestPlacements(self.options.get("chestPlacements", []))
	seaRatio = float(self.options.get("sea", 0.0))
	interactShapes = INTERACT_SHAPES.LoadShapes()
	# 场景物体表里手画过山石红格时, 生成期占地改读那几格, 没画过仍用常量表
	GEN.SetManualMassFootprints(interactShapes)
	rng.seed = seed
	fast = width * height > FAST_MIN_CELLS
	# 累加各阶段权重得到总进度
	for _weight in WEIGHTS:
		progressTotal += float(_weight)


# 推进一小段, 按当前阶段分发给对应步进函数
func Step() -> void:
	if Done:
		return
	match phase:
		# 地形和海面各阶段
		P_TERRAIN:
			StepTerrain()
		P_SEA_SETUP:
			StepSeaSetup()
		# 海面高度/阈值/应用分步执行
		P_SEA_ROWS:
			StepSeaRows()
		P_SEA_SORT:
			StepSeaSort()
		P_SEA_APPLY:
			StepSeaApply()
		# 孤岛/山脉/湖泊阶段, 小图同步跑, 大图走分步实现
		P_SINK:
			if fast:
				StepSinkFast()
			else:
				GEN.SinkIslands(tiles, width, height, false)
				NextPhase()
		# 山脉阶段
		P_MOUNTAINS:
			if fast:
				StepMountains()
			else:
				mountainObjects = GEN.CarveMountains(tiles, width, height, rng)
				NextPhase()
		# 湖泊阶段
		P_LAKES:
			if fast:
				StepLakesFast()
			else:
				GEN.CarveLakes(tiles, width, height, rng, float(options.get("water", 0.12)))
				# 湖会把窄地峡切开, 照原规则把 1 到 7 格小碎块沉回水面, 免得湖里留孤岛再被石桥连上
				GEN.SinkIslands(tiles, width, height, fast)
				# 湖把孤岩围死时岩石也会被沉成水, 对应山体物件一起剔掉, 不留立在水上的山
				# 山的 3x3 范围内也不许有水, 山立绘比一格宽, 邻格被湖占了看着还是泡在水里
				# 石头立绘小, 仍按 本格在 ROCK 一条规则管
				var _kept: Array = []
				# 逐个山体物件检查是否沾水
				for _mountain in mountainObjects:
					if int(tiles[int(_mountain["y"])][int(_mountain["x"])]) != ADVENTURE_MODEL_DEFINE.ROCK:
						continue
					if str(_mountain.get("type", "")) == "mountain" and not GEN.DryRing(
							tiles, width, height, Vector2i(int(_mountain["x"]), int(_mountain["y"]))):
						continue
					_kept.append(_mountain)
				# 用过滤后的山体列表替换原列表
				mountainObjects = _kept
				NextPhase()
		# 连通/最大陆块/陆地集合/种子/分区/出生区/城镇阶段
		P_CONNECT:
			StepConnect()
		P_COMPONENT:
			StepComponent()
		P_LAND_SET:
			StepLandSet()
		P_SEEDS:
			StepSeeds()
		# 分区与城镇落位
		P_ZONE_MAP:
			StepZoneMap()
		P_PLAYER_ZONE:
			StepPlayerZone()
		P_PLAYER_TOWNS:
			StepPlayerTowns()
		# 中立城镇与兜底城镇
		P_NEUTRAL_TOWN:
			StepNeutralTown()
		P_FALLBACK_TOWNS:
			StepFallbackTowns()
		P_KINDS:
			StepKinds()
		# 种类与道路阶段
		P_ROADS:
			StepRoads()
		P_TOWN_PATHS:
			GEN.DrawTownPaths(tiles, width, height, objects)
			NextPhase()
		# 道路走廊与死地填补, 大图走分步, 小图同步
		P_CORRIDORS:
			if fast:
				StepCorridorsFast()
			else:
				GEN.OpenRoadCorridors(tiles, width, height, objects)
				NextPhase()
		# 死地填补, 大图分步, 小图同步补两次
		P_POCKETS:
			if fast:
				StepPocketsFast()
			else:
				GEN.FillDryPockets(tiles, width, height, fast)
				# 填坑会在走廊清理之后补山岩, 再清一次, 保证路边 2 格内不长山
				# 清完再补一次坑, 避免清出来的斜角碎块变成第二块可行走陆地
				GEN.OpenRoadCorridors(tiles, width, height, objects)
				GEN.FillDryPockets(tiles, width, height, fast)
				NextPhase()
		P_MINES:
			StepMines()
		P_PROPS:
			# 矿洞替换掉的山已从 objects 退场, 落景物前重算一遍山石占地
			RebuildRockCover(false)
			GEN.CarveProps(tiles, land, objects, occupied, rng, poiScale, reservedBlocked, reservedWalk, interactShapes)
			GEN.CarveWaterRocks(tiles, width, height, objects, occupied, rng)
			GEN.ClearStartArea(tiles, width, height, starts, objects)
			NextPhase()
		# 落景物后的怪物/组/挖掘/统计/收尾阶段
		P_MONSTERS:
			StepMonsters()
			NextPhase()
		P_GROUPS:
			StepGroups()
			NextPhase()
		# 洞（副本FB）落位与附加NPC
		P_CAVES:
			StepCaves()
			NextPhase()
		# 挖掘点与统计收尾
		P_DIG:
			StepDig()
			NextPhase()
		P_COUNTS:
			StepCounts()
		P_FINISH:
			StepFinish()
		# 未知阶段直接标记完成
		_:
			Done = true


# 地形阶段, 小图一次生成海岸/山岩/森林/泥土, 大图按子阶段分步
func StepTerrain() -> void:
	Status = "生成地形"
	if not fast:
		# 小图仍是一拍跑完, 与旧实现逐句相同
		tiles = GEN.NewTiles(width, height)
		if seaRatio <= 0.0:
			GEN.CarveCoastline(tiles, width, height, rng, float(options.get("water", 0.12)))
		# 海在后一步才落, 按剩余陆地比例先把目标铺够, 海吃掉的那部分才不会让林地和山岩缩水
		var _landShare := clampf(1.0 - seaRatio, 0.25, 1.0)
		# 按剩余陆地比例放大的山岩密度
		var _rockDensity := clampf(float(options.get("rock", 0.08)) / _landShare, 0.0, 0.6)
		# 按剩余陆地比例放大的森林密度
		var _forestDensity := clampf(float(options.get("forest", 0.16)) / _landShare, 0.0, 0.8)
		GEN.CarveRock(tiles, width, height, rng, _rockDensity)
		GEN.CarveForest(tiles, width, height, rng, _forestDensity)
		GEN.CarveDirt(tiles, width, height, rng)
		NextPhase()
		return
	# 大图按子阶段分步铺地形
	match terrainStage:
		0:
			TerrainTilesStep()
		1:
			TerrainCoastStep()
		2:
			TerrainRockStep()
		3:
			TerrainForestStep()
		# 依次铺草地/海岸/山岩/森林/泥土
		4:
			TerrainDirtStep()
		_:
			terrainStage = 0
			NextPhase()


## 铺 tiles, 每步铺固定行数, 铺完按旧公式预置三遍雕刻的目标与计数
@warning_ignore("integer_division")
# 分块铺设草地底图, 铺完后按密度算山岩/森林/泥土的目标数
func TerrainTilesStep() -> void:
	if terrainRow == 0:
		tiles = []
	# 本块铺设的结束行
	var _end := mini(terrainRow + TERRAIN_ROW_CHUNK, height)
	# 逐行铺草地
	for _y in range(terrainRow, _end):
		# 当前新铺的一行
		var _row: Array = []
		_row.resize(width)
		_row.fill(ADVENTURE_MODEL_DEFINE.GRASS)
		tiles.append(_row)
	terrainRow = _end
	if terrainRow < height:
		Status = "生成地形 %d%%" % clampi(int(100.0 * float(terrainRow) / float(maxi(height, 1))), 0, 100)
		return
	terrainRow = 0
	# 剩余陆地比例, 至少按 0.25 算
	var _landShare := clampf(1.0 - seaRatio, 0.25, 1.0)
	# 按剩余陆地比例放大的山岩密度目标
	var _rockDensity := clampf(float(options.get("rock", 0.08)) / _landShare, 0.0, 0.6)
	# 按剩余陆地比例放大的森林密度目标
	var _forestDensity := clampf(float(options.get("forest", 0.16)) / _landShare, 0.0, 0.8)
	rockTarget = int(round(float(width * height) * clampf(_rockDensity, 0.0, 0.85)))
	rockPainted = 0
	rockGuard = 0
	# 按密度算山岩和森林的目标格数, 并定下泥土斑块数量
	forestTarget = int(round(float(width * height) * clampf(_forestDensity, 0.0, 0.85)))
	forestPainted = 0
	forestGuard = 0
	@warning_ignore("integer_division")
	dirtTotal = maxi(2, int(width * height / 500))
	dirtIndex = 0
	terrainStage = 1 if seaRatio <= 0.0 else 2


# 分块生成海岸线, 贴边格和边缘若干圈按概率变水
func TerrainCoastStep() -> void:
	# 水域比例参数
	var _density := float(options.get("water", 0.12))
	# 海岸随机变水的边缘宽度
	var _border := 1 + int(round(maxf(0.0, _density) * 6.0))
	# 本块生成的结束行
	var _end := mini(terrainRow + COAST_ROW_CHUNK, height)
	# 逐行生成海岸
	for _y in range(terrainRow, _end):
		# 逐列检查当前行
		for _x in range(width):
			# 当前格到地图边缘的最近距离
			var _edge: int = mini(mini(_x, _y), mini(width - 1 - _x, height - 1 - _y))
			if _edge == 0:
				GEN.SetTile(tiles, width, height, Vector2i(_x, _y), ADVENTURE_MODEL_DEFINE.WATER)
			elif _edge <= _border:
				# 按离边距离递减的变水概率
				var _chance := 0.75 - 0.18 * float(_edge)
				if rng.randf() < _chance:
					GEN.SetTile(tiles, width, height, Vector2i(_x, _y), ADVENTURE_MODEL_DEFINE.WATER)
	terrainRow = _end
	if terrainRow < height:
		return
	terrainRow = 0
	terrainStage = 2


# 分块随机撒山岩带, 每带随机走若干步并偶尔加宽
func TerrainRockStep() -> void:
	# 本块还要尝试的山岩带数
	var _work := ROCK_BAND_CHUNK
	while _work > 0 and rockPainted < rockTarget and rockGuard < 8000:
		_work -= 1
		rockGuard += 1
		# 山岩带起点
		var _cell := Vector2i(rng.randi_range(2, width - 3), rng.randi_range(2, height - 3))
		# 山岩带长度
		var _length := rng.randi_range(8, 20)
		# 沿山岩带逐步前进
		for _bandStep in range(_length):
			# 当前格地形编号
			var _terrain := GEN.TerrainAt(tiles, width, height, _cell)
			if _terrain != ADVENTURE_MODEL_DEFINE.WATER and _terrain != ADVENTURE_MODEL_DEFINE.ROCK:
				GEN.SetTile(tiles, width, height, _cell, ADVENTURE_MODEL_DEFINE.ROCK)
				rockPainted += 1
				if rng.randf() < 0.45:
					# 偶尔加宽的侧边格
					var _side := _cell + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
					# 侧边格地形编号
					var _sideTerrain := GEN.TerrainAt(tiles, width, height, _side)
					if _sideTerrain != ADVENTURE_MODEL_DEFINE.WATER and _sideTerrain != ADVENTURE_MODEL_DEFINE.ROCK:
						GEN.SetTile(tiles, width, height, _side, ADVENTURE_MODEL_DEFINE.ROCK)
						rockPainted += 1
			# 随机选一个前进方向
			var _dir: Vector2i = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN][rng.randi_range(0, 3)]
			_cell += _dir
			if _cell.x < 1 or _cell.y < 1 or _cell.x >= width - 1 or _cell.y >= height - 1:
				break
	if rockPainted < rockTarget and rockGuard < 8000:
		return
	rockPainted = 0
	rockGuard = 0
	terrainStage = 3


# 分块用斑块噪声生成森林, 直到涂够目标格数
func TerrainForestStep() -> void:
	# 本块还要尝试的森林斑块数
	var _work := FOREST_BAND_CHUNK
	while _work > 0 and forestPainted < forestTarget and forestGuard < 8000:
		_work -= 1
		forestGuard += 1
		# 森林斑块中心
		var _center := Vector2i(rng.randi_range(2, width - 3), rng.randi_range(2, height - 3))
		forestPainted += GEN.Blob(tiles, width, height, _center, rng.randi_range(3, 6), ADVENTURE_MODEL_DEFINE.FOREST, rng, 0.8, true)
	if forestPainted < forestTarget and forestGuard < 8000:
		return
	forestPainted = 0
	forestGuard = 0
	terrainStage = 4


# 分块随机生成小片泥土斑块
func TerrainDirtStep() -> void:
	# 本块还要尝试的泥土斑块数
	var _work := DIRT_PATCH_CHUNK
	while _work > 0 and dirtIndex < dirtTotal:
		_work -= 1
		dirtIndex += 1
		# 泥土斑块中心
		var _center := Vector2i(rng.randi_range(3, width - 4), rng.randi_range(3, height - 4))
		GEN.Blob(tiles, width, height, _center, rng.randi_range(3, 5), ADVENTURE_MODEL_DEFINE.DIRT, rng, 0.75, true)
	if dirtIndex < dirtTotal:
		return
	dirtIndex = 0
	dirtTotal = 0
	terrainStage = 0
	NextPhase()


# 大图分档, 道路阶段拆成初始化/填格/物件/锚点/寻路五步

# 道路阶段, 小图直接同步连通道路, 大图按子阶段用 A 星网格逐条铺路
func StepRoads() -> void:
	if not fast:
		objects.append_array(mountainObjects)
		GEN.ConnectRoads(tiles, width, height, starts, objects, zoneSeeds)
		NextPhase()
		return
	# 大图按子阶段推进道路生成
	match roadsStage:
		0:
			RoadsBegin()
		1:
			# 分步填障碍/物件/锚点/寻路
			RoadsFillStep()
		2:
			RoadsObjectsStep()
		3:
			RoadsAnchorsStep()
		4:
			RoadsPathStep()
		_:
			RoadsFinish()


# 道路阶段开始，先把暂定的山体合并进来，再建好 A 星网格。
func RoadsBegin() -> void:
	objects.append_array(mountainObjects)
	roadsGrid = null
	roadsRow = 0
	roadsObjIndex = 0
	roadsAnchors = []
	roadsLinked = {}
	# 没有起点就直接收尾
	if starts.is_empty():
		roadsStage = 0
		NextPhase()
		return
	# 建好 A 星网格并设置只在不必要时斜穿
	Status = "铺设道路"
	roadsGrid = AStarGrid2D.new()
	roadsGrid.region = Rect2i(0, 0, width, height)
	roadsGrid.cell_size = Vector2(1, 1)
	roadsGrid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	roadsGrid.update()
	roadsStage = 1


# 分块把不可走格设为路网障碍, 森林格加重代价
func RoadsFillStep() -> void:
	# 本块填充的结束行
	var _end := mini(roadsRow + ROADS_ROW_CHUNK, height)
	# 逐行填路网障碍
	for _y in range(roadsRow, _end):
		# 当前地形行
		var _row: Array = tiles[_y]
		# 逐列检查当前行
		for _x in range(width):
			# 当前格地形编号
			var _terrain := int(_row[_x])
			if not GEN.Walkable(_terrain):
				roadsGrid.set_point_solid(Vector2i(_x, _y), true)
			elif _terrain == ADVENTURE_MODEL_DEFINE.FOREST:
				roadsGrid.set_point_weight_scale(Vector2i(_x, _y), 2.0)
	# 记录填充进度, 填完后进入物件处理
	roadsRow = _end
	if roadsRow < height:
		return
	roadsRow = 0
	roadsObjIndex = 0
	roadsStage = 2


# 分块把会挡路的物件格设为路网障碍
func RoadsObjectsStep() -> void:
	# 本块还要处理的物件数
	var _work := ROADS_OBJECT_CHUNK
	while _work > 0 and roadsObjIndex < objects.size():
		# 当前物件字典
		var _obj: Dictionary = objects[roadsObjIndex]
		roadsObjIndex += 1
		_work -= 1
		if str(_obj.get("type", "")) != "prop":
			continue
		if not bool(_obj.get("block", false)):
			continue
		# 物件所在格
		var _cell := Vector2i(int(_obj["x"]), int(_obj["y"]))
		if _cell.x >= 0 and _cell.y >= 0 and _cell.x < width and _cell.y < height:
			roadsGrid.set_point_solid(_cell, true)
	if roadsObjIndex < objects.size():
		return
	roadsObjIndex = 0
	roadsStage = 3


# 收集道路锚点, 包括玩家城镇/区域种子和其他城镇
func RoadsAnchorsStep() -> void:
	roadsAnchors = []
	# 把玩家城镇加入道路锚点
	for _start in starts:
		# 起点对应的城镇物件
		var _town := GEN.ObjectById(objects, str((_start as Dictionary).get("town", "")))
		if not _town.is_empty():
			roadsAnchors.append(Vector2i(int(_town["x"]), int(_town["y"])))
	# 把区域种子格也加入锚点
	for _seedCell in zoneSeeds:
		roadsAnchors.append(_seedCell)
	# 把其他城镇物件也加入锚点
	for _obj in objects:
		if str((_obj as Dictionary).get("type", "")) == "town":
			# 当前城镇所在格
			var _cell := Vector2i(int((_obj as Dictionary)["x"]), int((_obj as Dictionary)["y"]))
			if not roadsAnchors.has(_cell):
				roadsAnchors.append(_cell)
	roadsLinked = {}
	# 把玩家城镇标为已连通路网
	for _start in starts:
		# 起点对应的城镇物件
		var _town := GEN.ObjectById(objects, str((_start as Dictionary).get("town", "")))
		if not _town.is_empty():
			roadsLinked[Vector2i(int(_town["x"]), int(_town["y"]))] = true
	if roadsLinked.is_empty() and not roadsAnchors.is_empty():
		roadsLinked[roadsAnchors[0]] = true
	roadsStage = 4


# 每次用 A 星连一条最近的未连通锚点到已连通路网
func RoadsPathStep() -> void:
	if roadsLinked.size() >= roadsAnchors.size():
		RoadsFinish()
		return
	# 最近的一对已连通锚点和未连通锚点
	var _from := Vector2i(-1, -1)
	# 待连通的锚点
	var _to := Vector2i(-1, -1)
	# 当前最近距离
	var _best := 999999
	# 遍历未连通锚点
	for _anchor in roadsAnchors:
		if roadsLinked.has(_anchor):
			continue
		# 与已连通锚点逐一比较距离
		for _hub in roadsLinked.keys():
			# 两锚点的切比雪夫距离
			var _d: int = GEN.Chebyshev(_anchor, _hub)
			if _d < _best:
				_best = _d
				_from = _hub
				_to = _anchor
	if _to.x < 0:
		RoadsFinish()
		return
	# A 星网格算出的路径
	var _path := roadsGrid.get_id_path(_from, _to)
	if _path.size() < 2:
		roadsLinked[_to] = true
		return
	# 跳过起点, 逐格铺路
	for _i in range(1, _path.size()):
		# 当前路径格
		var _cell: Vector2i = _path[_i]
		# 当前路径格地形编号
		var _terrain := int(tiles[_cell.y][_cell.x])
		if GEN.Walkable(_terrain):
			tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.ROAD
	roadsLinked[_to] = true


# 道路阶段收尾, 释放临时网格和状态并进入下一阶段
func RoadsFinish() -> void:
	roadsGrid = null
	roadsRow = 0
	roadsObjIndex = 0
	roadsAnchors = []
	roadsLinked = {}
	roadsStage = 0
	NextPhase()


# 海水阶段, 先定好岛心/朝向/噪声参数, 再算整张高度场
func StepSeaSetup() -> void:
	seaTotal = width * height
	seaTargetCells = int(round(float(seaTotal) * clampf(seaRatio, 0.0, 0.9)))
	if seaRatio <= 0.0 or seaTargetCells <= 0:
		seaHeights.clear()
		SkipTo(P_SINK)
		return
	seaIslands = rng.randi_range(1, 3)
	# 地图最长边, 用来定岛的大小
	var _maxDim := float(maxi(width, height))
	# 地图中心点
	var _middle := Vector2(float(width) * 0.5, float(height) * 0.5)
	if seaIslands == 1:
		seaCenters.append(_middle + Vector2(float(width), float(height)) * Vector2(rng.randf_range(-0.06, 0.06), rng.randf_range(-0.06, 0.06)))
		seaSpans.append(_maxDim * rng.randf_range(0.36, 0.44))
	else:
		# 多岛布局的起始角度
		var _baseAngle := rng.randf() * TAU
		# 多岛布局的环绕半径比例
		var _ring := 0.30
		# 岛半径下限比例
		var _spanLo := 0.25 if seaIslands == 2 else 0.19
		# 岛半径上限比例
		var _spanHi := 0.29 if seaIslands == 2 else 0.22
		# 逐个岛心定位置和半径
		for _i in range(seaIslands):
			# 该岛在环上的角度
			var _a := _baseAngle + TAU * float(_i) / float(seaIslands) + rng.randf_range(-0.18, 0.18)
			seaCenters.append(_middle + Vector2(cos(_a) * float(width), sin(_a) * float(height)) * _ring)
			seaSpans.append(_maxDim * rng.randf_range(_spanLo, _spanHi))
	# 整体旋转角
	var _angle := rng.randf() * TAU
	seaCa = cos(_angle)
	seaSa = sin(_angle)
	seaStretch = Vector2(rng.randf_range(0.82, 1.22), rng.randf_range(0.82, 1.22))
	seaNoise = rng.randi() & 0x7fffffff
	# 预计算噪声表并分配高度场
	BuildSeaTables()
	seaHeights.resize(seaTotal)
	seaRow = 0
	Status = "围海造陆 · 海岸线 0%"
	NextPhase()


# 预计算两组分形噪声的采样表和插值表
func BuildSeaTables() -> void:
	seaTab = []
	seaTabMinX = PackedInt32Array()
	seaTabMinY = PackedInt32Array()
	seaTabSpanY = PackedInt32Array()
	seaXIdx = []
	seaXU = []
	seaYIdx = []
	seaYV = []
	# 两组分形噪声的参数, 含横向/纵向频率/偏移和种子
	var _fields: Array = [
		[5.0, 5.0, 11.0, 7.0, seaNoise],
		[14.0, 14.0, 31.0, 17.0, seaNoise + 999],
	]
	# 逐组构建采样表
	for _f in range(2):
		# 横向基础频率
		var _bx := float(_fields[_f][0])
		# 纵向基础频率
		var _by := float(_fields[_f][1])
		# 横向偏移
		var _ox := float(_fields[_f][2])
		# 纵向偏移
		var _oy := float(_fields[_f][3])
		# 该组的随机种子
		var _fieldSeed := int(_fields[_f][4])
		# 逐层构建倍频表
		for _octave in range(4):
			# 该层频率倍率
			var _freq := float(1 << _octave)
			# 该层种子
			var _octaveSeed := _fieldSeed + _octave * 101
			# 每列采样格下标
			var _xsIdx := PackedInt32Array()
			_xsIdx.resize(width)
			# 每列横向插值系数
			var _xsU := PackedFloat64Array()
			_xsU.resize(width)
			# 横向最小采样格下标
			var _minX := 0
			# 横向最大采样格下标
			var _maxX := 0
			# 逐列算采样下标和插值系数
			for _x in range(width):
				# 横向浮点采样坐标
				var _vx := ((float(_x) / float(width)) * _bx + _ox) * _freq
				# 取整后的采样格下标
				var _xi := floori(_vx)
				_xsIdx[_x] = _xi
				# 横向小数部分
				var _xf := _vx - float(_xi)
				_xsU[_x] = _xf * _xf * (3.0 - 2.0 * _xf)
				if _x == 0:
					_minX = _xi
					_maxX = _xi
				else:
					_minX = mini(_minX, _xi)
					_maxX = maxi(_maxX, _xi)
			# 每行采样格下标
			var _ysIdx := PackedInt32Array()
			_ysIdx.resize(height)
			# 每行纵向插值系数
			var _ysV := PackedFloat64Array()
			_ysV.resize(height)
			# 纵向最小采样格下标
			var _minY := 0
			# 纵向最大采样格下标
			var _maxY := 0
			# 逐行算采样下标和插值系数
			for _y in range(height):
				# 纵向浮点采样坐标
				var _vy := ((float(_y) / float(height)) * _by + _oy) * _freq
				# 取整后的采样格下标
				var _yi := floori(_vy)
				_ysIdx[_y] = _yi
				# 纵向小数部分
				var _yf := _vy - float(_yi)
				_ysV[_y] = _yf * _yf * (3.0 - 2.0 * _yf)
				if _y == 0:
					_minY = _yi
					_maxY = _yi
				else:
					_minY = mini(_minY, _yi)
					_maxY = maxi(_maxY, _yi)
			# 横向采样表宽度, 多留两列做插值
			var _spanX := _maxX - _minX + 2
			# 纵向采样表高度
			var _spanY := _maxY - _minY + 2
			# 该层的随机值采样表
			var _tab := PackedFloat64Array()
			_tab.resize(_spanX * _spanY)
			# 写入游标
			var _write := 0
			# 横向逐列填表
			for _ix in range(_spanX):
				# 当前横向采样格坐标
				var _gx := _minX + _ix
				# 纵向逐个填随机值
				for _iy in range(_spanY):
					_tab[_write] = GEN.Hash01(_gx, _minY + _iy, _octaveSeed)
					_write += 1
			# 保存该层的表与列采样数据
			seaTab.append(_tab)
			seaTabMinX.append(_minX)
			seaTabMinY.append(_minY)
			seaTabSpanY.append(_spanY)
			seaXIdx.append(_xsIdx)
			seaXU.append(_xsU)
			seaYIdx.append(_ysIdx)
			seaYV.append(_ysV)


# 从预计算表采样一个分形噪声值, 四层倍频叠加
func SeaFbmTable(field: int, x: int, y: int) -> float:
	# 分形噪声累加值
	var _total := 0.0
	# 当前层振幅
	var _amp := 0.5
	# 该组噪声在采样表里的起始下标
	var _baseIndex := field * 4
	# 四层倍频叠加
	for _octave in range(4):
		# 当前层在采样表里的下标
		var _o := _baseIndex + _octave
		# 横向采样下标表
		var _xsIdx: PackedInt32Array = seaXIdx[_o]
		# 纵向采样下标表
		var _ysIdx: PackedInt32Array = seaYIdx[_o]
		# 横向插值系数表
		var _xsU: PackedFloat64Array = seaXU[_o]
		# 纵向插值系数表
		var _ysV: PackedFloat64Array = seaYV[_o]
		# 该层随机值采样表
		var _tab: PackedFloat64Array = seaTab[_o]
		# 该层采样表的行跨度
		var _spanY: int = seaTabSpanY[_o]
		# 采样表起始下标
		var _base := (_xsIdx[x] - seaTabMinX[_o]) * _spanY + (_ysIdx[y] - seaTabMinY[_o])
		# 左上随机值
		var _a := _tab[_base]
		# 右上随机值
		var _b := _tab[_base + _spanY]
		# 左下随机值
		var _c := _tab[_base + 1]
		# 右下随机值
		var _d := _tab[_base + _spanY + 1]
		# 横向插值系数
		var _u := _xsU[x]
		_total += lerpf(lerpf(_a, _b, _u), lerpf(_c, _d, _u), _ysV[y]) * _amp
		_amp *= 0.5
	return _total


# 分块或并行计算整张海面高度场
func StepSeaRows() -> void:
	# 地图总格数
	var _total := width * height
	if seaHeights.size() != _total:
		seaHeights.resize(_total)
	# 每格只读海面参数和 Gen.Fbm, 不使用随机流也不共享写入, 按行切块并行
	# 每块结果由线程结束时返回, 主线程按行序拼回, 逐位与串行相同
	var _workers := clampi(OS.get_processor_count() - 2, 1, 16)
	@warning_ignore("integer_division")
	_workers = mini(_workers, maxi(1, height / 64))
	if _workers <= 1:
		# 单线程按行计算全部高度
		for _y in range(height):
			# 逐列算当前格高度
			for _x in range(width):
				seaHeights[_y * width + _x] = SeaCellValue(_x, _y)
	else:
		# 每个线程分担的行数
		var _rowsPer := int(ceil(float(height) / float(_workers)))
		# 已启动的工作线程列表
		var _threads: Array = []
		# 是否有线程启动失败
		var _startFailed := false
		# 逐个启动工作线程
		for _w in range(_workers):
			# 本线程负责的起始行
			var _y0 := _w * _rowsPer
			if _y0 >= height:
				break
			# 本线程负责的结束行
			var _y1 := mini(height, _y0 + _rowsPer)
			# 新建工作线程
			var _thread := Thread.new()
			if _thread.start(SeaRowsWorker.bind(_y0, _y1)) != OK:
				_startFailed = true
				break
			_threads.append(_thread)
		if _startFailed:
			# 有线程没起来就等已启动的收尾, 再整图串行重算, 绝不拼半张
			for _thread in _threads:
				_thread.wait_to_finish()
			# 线程启动失败时整图串行重算
			for _y in range(height):
				# 逐列算当前格高度
				for _x in range(width):
					seaHeights[_y * width + _x] = SeaCellValue(_x, _y)
		else:
			# 拼回后的整张高度场
			var _merged := PackedFloat64Array()
			# 按线程顺序取回结果并拼接
			for _thread in _threads:
				# 当前线程返回的行段高度
				var _part: PackedFloat64Array = _thread.wait_to_finish()
				_merged.append_array(_part)
			seaHeights = _merged
	seaRow = height
	PhaseProgress(1.0)
	Status = "围海造陆 · 海岸线 100%"
	NextPhase()


# 计算单格海面高度, 由岛心径向场/分形噪声/边缘衰减/岛间水道组成
func SeaCellValue(x: int, y: int) -> float:
	# 到岛心径向场的最强值
	var _radial := -9.0
	# 逐个岛心算径向场
	for _i in range(seaIslands):
		# 当前岛心坐标
		var _center: Vector2 = seaCenters[_i]
		# 相对岛心的偏移向量
		var _p := Vector2(float(x) - _center.x, float(y) - _center.y)
		# 按整体旋转角旋转后的偏移
		var _q := Vector2(_p.x * seaCa - _p.y * seaSa, _p.x * seaSa + _p.y * seaCa)
		_q.x *= seaStretch.x
		_q.y *= seaStretch.y
		_radial = maxf(_radial, 1.0 - _q.length() / float(seaSpans[_i]))
	# 横向坐标映射到 0 到 1 之间
	var _nx := float(x) / float(width)
	# 纵向坐标映射到 0 到 1 之间
	var _ny := float(y) / float(height)
	# 低频分形噪声, 让岛轮廓有起伏
	var _lobes := (SeaFbmTable(0, x, y) - 0.47) * 1.15
	# 高频分形噪声, 让海岸线有细节
	var _fine := (SeaFbmTable(1, x, y) - 0.47) * 0.35
	# 到地图边缘的切比雪夫距离, 0 到 1
	var _edge := maxf(absf(_nx - 0.5), absf(_ny - 0.5)) * 2.0
	# 岛与岛之间的水道强度
	var _channel := 0.0
	if seaIslands > 1:
		# 枚举岛对, 在中间压低高度形成水道
		for _i in range(seaIslands):
			# 只枚举下标更大的另一岛
			for _j in range(_i + 1, seaIslands):
				# 第一个岛心坐标
				var _ci: Vector2 = seaCenters[_i]
				# 第二个岛心坐标
				var _cj: Vector2 = seaCenters[_j]
				# 两岛心连线向量
				var _axis := _cj - _ci
				# 两岛心距离
				var _length := _axis.length()
				if _length < 1.0:
					continue
				# 两岛连线方向的单位向量
				var _dir := _axis / _length
				# 垂直于两岛连线的方向
				var _perp := Vector2(-_dir.y, _dir.x)
				# 相对两岛中点连线的偏移
				var _rel := Vector2(float(x), float(y)) - (_ci + _cj) * 0.5
				# 沿连线方向的偏移距离
				var _along := absf(_rel.dot(_dir))
				# 垂直连线方向的偏移距离
				var _across := _rel.dot(_perp)
				# 水道沿连线方向的宽度参数
				var _sigmaAlong := maxf(3.5, _length * 0.06)
				# 水道垂直连线方向的宽度参数
				var _sigmaAcross := maxf(24.0, _length * 0.60)
				_channel = maxf(_channel, exp(-(_across * _across) / (2.0 * _sigmaAcross * _sigmaAcross)) * exp(-(_along * _along) / (2.0 * _sigmaAlong * _sigmaAlong)))
	return _radial + _lobes + _fine - _channel * 0.95 - smoothstep(0.72, 0.98, _edge) * 1.6


# 海面高度并行工作函数, 算出指定行段的高度数组
func SeaRowsWorker(y0: int, y1: int) -> PackedFloat64Array:
	# 本段行的高度结果
	var _part := PackedFloat64Array()
	_part.resize((y1 - y0) * width)
	# 结果数组写入下标
	var _index := 0
	# 逐行计算本段高度
	for _y in range(y0, y1):
		# 逐列算当前格高度
		for _x in range(width):
			_part[_index] = SeaCellValue(_x, _y)
			_index += 1
	return _part


# 海面阈值阶段, 排序高度场取目标海面格数对应的分位值
func StepSeaSort() -> void:
	# 高度场副本, 用于排序取阈值
	var _sortedHeights: PackedFloat64Array = seaHeights.duplicate()
	_sortedHeights.sort()
	seaThreshold = float(_sortedHeights[clampi(seaTargetCells, 0, seaTotal - 1)])
	NextPhase()


# 海面应用阶段, 把高度不高于阈值的格改成水
func StepSeaApply() -> void:
	# 逐行应用海面结果
	for _y in range(height):
		# 逐列判断是否变成水
		for _x in range(width):
			if float(seaHeights[_y * width + _x]) <= seaThreshold:
				tiles[_y][_x] = ADVENTURE_MODEL_DEFINE.WATER
	seaHeights.clear()
	NextPhase()


# 连通岛屿阶段, 大图走分步实现, 小图一次同步跑完
func StepConnect() -> void:
	if fast:
		StepConnectFast()
		return
	Status = "连通岛屿"
	ConnectPass()
	NextPhase()


# 一次性连通所有岛屿的旧实现, 按 0 1 代价 BFS 架桥
func ConnectPass() -> void:
	# 格到连通块编号的映射
	var _comp: Dictionary = {}
	# 各连通块的格子列表
	var _groups: Array = []
	# 按行遍历全图
	for _y in range(height):
		# 按列遍历当前行
		for _x in range(width):
			# 当前扫描格
			var _start := Vector2i(_x, _y)
			if _comp.has(_start) or not GEN.Walkable(int(tiles[_y][_x])):
				continue
			# 当前连通块的格子列表
			var _cells: Array = []
			# 当前连通块的 BFS 队列
			var _queue: Array = [_start]
			# 队列队头下标
			var _head := 0
			_comp[_start] = _groups.size()
			while _head < _queue.size():
				# 当前出队格
				var _cell: Vector2i = _queue[_head]
				_head += 1
				_cells.append(_cell)
				# 四个方向扩展连通块
				for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					# 邻居格坐标
					var _next: Vector2i = _cell + _dir
					if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
						continue
					if _comp.has(_next) or not GEN.Walkable(int(tiles[_next.y][_next.x])):
						continue
					_comp[_next] = _groups.size()
					_queue.append(_next)
			_groups.append(_cells)
	# 只有一个连通块就不用架桥
	if _groups.size() <= 1:
		return
	# 最大连通块下标
	var _main := 0
	# 遍历连通块找最大块
	for _i in range(_groups.size()):
		if (_groups[_i] as Array).size() > (_groups[_main] as Array).size():
			_main = _i
	# 到主陆块的开凿代价表
	var _dist: Dictionary = {}
	# 架桥回溯用的父格表
	var _parent: Dictionary = {}
	# BFS 前沿队列
	var _frontier: Array = []
	# 把主陆块所有格作为零代价起点
	for _cell in _groups[_main]:
		_dist[_cell] = 0
		_parent[_cell] = _cell
		_frontier.append(_cell)
	# 一次 BFS 扫完整张图, 碰到哪个岛就在那里架桥然后继续扫, 不再一架桥重扫全图
	var _absorbed: Dictionary = {_main: true}
	# 队列队头下标
	var _head := 0
	while _head < _frontier.size():
		# 当前出队格
		var _cell: Vector2i = _frontier[_head]
		_head += 1
		# 四个方向扩展
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			# 邻居格坐标
			var _next: Vector2i = _cell + _dir
			if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
				continue
			if _dist.has(_next):
				continue
			# 邻居格地形编号
			var _terrain := int(tiles[_next.y][_next.x])
			if _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
				continue
			_dist[_next] = int(_dist[_cell]) + (1 if _terrain == ADVENTURE_MODEL_DEFINE.WATER else 0)
			_parent[_next] = _cell
			_frontier.append(_next)
			if _terrain == ADVENTURE_MODEL_DEFINE.WATER:
				continue
			# 邻居所属连通块编号
			var _other := int(_comp.get(_next, -1))
			if _other < 0 or _absorbed.has(_other):
				continue
			_absorbed[_other] = true
			BridgeAlong(_parent, _next)
			# 新岛并进来后把它的格子接回前沿, dist 沿用接入点
			# 不接的话后续搜索只能沿旧前沿绕路, 会架出几百格的长桥
			var _joinDist := int(_dist[_next])
			# 把新岛的格子接回前沿
			for _rawCell in _groups[_other]:
				# 新岛的当前格子
				var _cell2: Vector2i = _rawCell
				if _dist.has(_cell2):
					continue
				_dist[_cell2] = _joinDist
				_parent[_cell2] = _next
				_frontier.append(_cell2)


# 沿 parent 字典回溯路径并铺桥
func BridgeAlong(parent: Dictionary, found: Vector2i) -> void:
	# 回溯出的路径格列表
	var _path: Array = []
	# 回溯游标, 从找到的格开始
	var _cursor := found
	# 回溯步数保护
	var _steps := 0
	while _steps < 400:
		_path.append(_cursor)
		# 当前格的父格
		var _p: Vector2i = parent[_cursor]
		if _p == _cursor:
			break
		_cursor = _p
		_steps += 1
	_path.reverse()
	BridgeCells(_path)


# 沿路径把水格改成桥, 随机 1 到 2 格宽
func BridgeCells(path: Array) -> void:
	if bridgeRng == null:
		bridgeRng = RandomNumberGenerator.new()
		bridgeRng.seed = seed ^ 0x9e3779b9
	# 这条桥的宽度, 1 到 2 格
	var _bridgeWidth := bridgeRng.randi_range(1, 2)
	# 桥宽方向符号
	var _side := 1 if bridgeRng.randf() < 0.5 else -1
	# 逐格检查路径
	for _i in range(path.size()):
		# 当前路径格
		var _cell: Vector2i = path[_i]
		if int(tiles[_cell.y][_cell.x]) != ADVENTURE_MODEL_DEFINE.WATER:
			continue
		tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.BRIDGE
		if _bridgeWidth < 2:
			continue
		# 上一个路径格, 用于算桥身方向
		var _prevCell: Vector2i = path[maxi(_i - 1, 0)]
		# 路径前进方向
		var _dir := _cell - _prevCell
		if _dir == Vector2i.ZERO:
			_dir = path[mini(_i + 1, path.size() - 1)] - _cell
		# 加宽桥的侧边格
		var _sideCell := _cell + Vector2i(-_dir.y, _dir.x) * _side
		if _sideCell.x < 0 or _sideCell.y < 0 or _sideCell.x >= width or _sideCell.y >= height:
			continue
		if int(tiles[_sideCell.y][_sideCell.x]) == ADVENTURE_MODEL_DEFINE.WATER:
			tiles[_sideCell.y][_sideCell.x] = ADVENTURE_MODEL_DEFINE.BRIDGE


# 大图连通阶段, 先标注连通块再分块跑 0 1 代价 BFS 架桥
func StepConnectFast() -> void:
	match connectStage:
		# 先初始化标注器
		0:
			LabelBegin()
			cxAbsorbed = {cxMain: true}
			connectStage = 1
		# 标注跑完后找最大陆块作为主块
		1:
			if not LabelStep(POCKET_LABEL_CELLS):
				return
			if labGroups.size() <= 1:
				connectStage = 0
				NextPhase()
				return
			# 最大连通块下标
			var _main := 0
			# 遍历连通块找最大块
			for _i in range(labGroups.size()):
				if (labGroups[_i] as Array).size() > (labGroups[_main] as Array).size():
					_main = _i
			cxMain = _main
			cxAbsorbed = {_main: true}
			# 地图总格数
			var _total := width * height
			cxDist.resize(_total)
			cxDist.fill(-1)
			cxParent.resize(_total)
			cxParent.fill(-1)
			cxFrontier.resize(_total)
			cxTail = 0
			# 把主陆块所有格作为 BFS 起点
			for _rawCell in labGroups[_main]:
				# 当前主块格子
				var _start: Vector2i = _rawCell
				# 当前格的一维下标
				var _startIndex := _start.y * width + _start.x
				cxDist[_startIndex] = 0
				cxParent[_startIndex] = _startIndex
				cxFrontier[cxTail] = _startIndex
				cxTail += 1
			cxHead = 0
			connectStage = 2
		# 分块跑连通 BFS, 结束后释放临时数组
		2:
			ConnectBfsChunk()
		3:
			cxDist = PackedInt32Array()
			cxParent = PackedInt32Array()
			cxFrontier = PackedInt32Array()
			connectStage = 0
			NextPhase()


@warning_ignore("integer_division")
# 分块推进连通 BFS, 碰到其他岛的陆地就回溯架桥并吸收新岛
func ConnectBfsChunk() -> void:
	# 本块还要出队的格数
	var _work := CONNECT_BFS_CELLS
	while _work > 0:
		if cxHead >= cxTail:
			connectStage = 3
			return
		# 当前出队格的一维下标
		var _index := cxFrontier[cxHead]
		cxHead += 1
		_work -= 1
		@warning_ignore("integer_division")
		# 当前格所在行
		var _cy := _index / width
		# 当前格所在列
		var _cx := _index - _cy * width
		# 当前格到主块的代价
		var _baseDist := cxDist[_index]
		# 四个方向扩展
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			# 邻居列坐标
			var _nx: int = _cx + (_dir as Vector2i).x
			# 邻居行坐标
			var _ny: int = _cy + (_dir as Vector2i).y
			if _nx < 0 or _ny < 0 or _nx >= width or _ny >= height:
				continue
			# 邻居格的一维下标
			var _nindex := _ny * width + _nx
			if cxDist[_nindex] >= 0:
				continue
			# 邻居格地形编号
			var _terrain := int(tiles[_ny][_nx])
			if _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
				continue
			cxDist[_nindex] = _baseDist + (1 if _terrain == ADVENTURE_MODEL_DEFINE.WATER else 0)
			cxParent[_nindex] = _index
			cxFrontier[cxTail] = _nindex
			cxTail += 1
			if _terrain == ADVENTURE_MODEL_DEFINE.WATER:
				continue
			# 邻居所属连通块标签
			var _other := labLabel[_nindex]
			if _other < 0 or _other == cxMain or cxAbsorbed.has(_other):
				continue
			cxAbsorbed[_other] = true
			BridgeFromIndex(_nindex)
			# 新岛并进来后接回前沿, 与同步路径同一规则, 否则后续只能沿旧前沿绕远
			for _rawCell in labGroups[_other]:
				# 新岛的当前格子
				var _cell2: Vector2i = _rawCell
				# 当前格的一维下标
				var _cindex := _cell2.y * width + _cell2.x
				if cxDist[_cindex] >= 0:
					continue
				cxDist[_cindex] = _baseDist
				cxParent[_cindex] = _nindex
				cxFrontier[cxTail] = _cindex
				cxTail += 1


## 沿 cxParent 把找到的格回溯到主块, 路径上的水改桥, 与同步路径同一条规则
@warning_ignore("integer_division")
# 从一维下标回溯父链并铺桥
func BridgeFromIndex(found: int) -> void:
	# 回溯出的路径格列表
	var _path: Array = []
	# 回溯游标, 从找到的格开始
	var _cursor := found
	# 回溯步数保护
	var _steps := 0
	while _steps < 400:
		# 当前格所在列
		var _fx := _cursor % width
		@warning_ignore("integer_division")
		# 当前格所在行
		var _fy := _cursor / width
		_path.append(Vector2i(_fx, _fy))
		# 当前格的父格
		var _p := cxParent[_cursor]
		if _p == _cursor:
			break
		_cursor = _p
		_steps += 1
	_path.reverse()
	BridgeCells(_path)


# 最大连通陆块阶段, 小图直接取最大块, 大图靠增量标注挑最大组
func StepComponent() -> void:
	if not fast:
		land = GEN.LargestComponent(tiles, width, height, false)
		ComponentFallback()
		NextPhase()
		return
	# 大图复用增量标注器, 跑完再挑最大组, 严格大于取第一个, 次序与 Gen.LargestComponent 快路径一致
	if componentStage == 0:
		componentStage = 1
		LabelBegin()
		return
	if not LabelStep(COMPONENT_LABEL_CELLS):
		return
	componentStage = 0
	land = []
	# 遍历连通块找最大组
	for _i in range(labGroups.size()):
		if (labGroups[_i] as Array).size() > land.size():
			land = labGroups[_i] as Array
	# 清理标注器临时数据并兜底
	labLabel = PackedInt32Array()
	labQueue = PackedInt32Array()
	labGroups = []
	labCells = []
	labActive = false
	ComponentFallback()
	NextPhase()


## 与旧逻辑相同, 没有可行走块时拿图中心当陆格并铺一块草地, 不消耗随机数
@warning_ignore("integer_division")
# 没有任何可行走块时的兜底, 把图中心一格铺成草地
func ComponentFallback() -> void:
	if not land.is_empty():
		return
	@warning_ignore("integer_division")
	land.append(Vector2i(width / 2, height / 2))
	GEN.SetTile(tiles, width, height, land[0], ADVENTURE_MODEL_DEFINE.GRASS)


# 陆地集合阶段, 小图一次写完, 大图分块写入
func StepLandSet() -> void:
	if not fast:
		# 小图直接一次把陆地格写入集合
		for _cell in land:
			landSet[_cell] = true
		NextPhase()
		return
	# 本块写入的结束下标
	var _end := mini(landSetIndex + LAND_SET_CHUNK, land.size())
	# 逐格写入陆地集合
	for _i in range(landSetIndex, _end):
		landSet[land[_i]] = true
	landSetIndex = _end
	if landSetIndex >= land.size():
		landSetIndex = 0
		NextPhase()


# 大图分档, 通用增量连通块标注, 供多个阶段分步复用

# 初始化通用连通块标注器和队列
func LabelBegin() -> void:
	# 地图总格数
	var _total := width * height
	labLabel.resize(_total)
	labLabel.fill(-1)
	labGroups = []
	labQueue.resize(_total)
	# 重置队列头和扫描游标
	labHead = 0
	labTail = 0
	labScan = 0
	labActive = false
	labCells = []
	labGid = -1
	labMain = -1


@warning_ignore("integer_division")
# 分块推进连通块标注, 预算用完就返回未完成
func LabelStep(budget: int) -> bool:
	# 地图总格数
	var _total := width * height
	# 本次预算还剩多少格可处理
	var _work := budget
	while _work > 0:
		if labActive:
			if labHead >= labTail:
				labGroups.append(labCells)
				labActive = false
				continue
			# 当前出队格的一维下标
			var _index := labQueue[labHead]
			labHead += 1
			_work -= 1
			@warning_ignore("integer_division")
			# 当前格所在行
			var _cy := _index / width
			# 当前格所在列
			var _cx := _index - _cy * width
			labCells.append(Vector2i(_cx, _cy))
			# 4 邻居按左/右/上/下顺序展开, 与旧方向数组同序
			# 行引用只取一次, 省掉每邻居两次 tiles 数组查表
			var _rowMid: Array = tiles[_cy]
			# 上一行的地形引用, 越界时给空数组
			var _rowUp: Array = tiles[_cy - 1] if _cy > 0 else []
			# 下一行的地形引用, 越界时给空数组
			var _rowDown: Array = tiles[_cy + 1] if _cy + 1 < height else []
			# 邻居格的一维下标
			var _nindex := 0
			# 邻居格地形编号
			var _nterrain := 0
			# 左邻居
			if _cx > 0:
				_nindex = _index - 1
				if labLabel[_nindex] < 0:
					_nterrain = int(_rowMid[_cx - 1])
					if _nterrain != ADVENTURE_MODEL_DEFINE.WATER and _nterrain != ADVENTURE_MODEL_DEFINE.ROCK:
						labLabel[_nindex] = labGid
						labQueue[labTail] = _nindex
						labTail += 1
			# 右邻居
			if _cx + 1 < width:
				_nindex = _index + 1
				if labLabel[_nindex] < 0:
					_nterrain = int(_rowMid[_cx + 1])
					if _nterrain != ADVENTURE_MODEL_DEFINE.WATER and _nterrain != ADVENTURE_MODEL_DEFINE.ROCK:
						labLabel[_nindex] = labGid
						labQueue[labTail] = _nindex
						labTail += 1
			# 上邻居
			if _cy > 0:
				_nindex = _index - width
				if labLabel[_nindex] < 0:
					_nterrain = int(_rowUp[_cx])
					if _nterrain != ADVENTURE_MODEL_DEFINE.WATER and _nterrain != ADVENTURE_MODEL_DEFINE.ROCK:
						labLabel[_nindex] = labGid
						labQueue[labTail] = _nindex
						labTail += 1
			# 下邻居
			if _cy + 1 < height:
				_nindex = _index + width
				if labLabel[_nindex] < 0:
					_nterrain = int(_rowDown[_cx])
					if _nterrain != ADVENTURE_MODEL_DEFINE.WATER and _nterrain != ADVENTURE_MODEL_DEFINE.ROCK:
						labLabel[_nindex] = labGid
						labQueue[labTail] = _nindex
						labTail += 1
			continue
		# 整图扫完就结束标注
		if labScan >= _total:
			return true
		# 新一组扫描的起始下标
		var _start := labScan
		labScan += 1
		_work -= 1
		if labLabel[_start] >= 0:
			continue
		@warning_ignore("integer_division")
		# 起始格所在行
		var _sy := _start / width
		# 起始格所在列
		var _sx := _start - _sy * width
		# 起始格地形编号
		var _sterr := int(tiles[_sy][_sx])
		if _sterr == ADVENTURE_MODEL_DEFINE.WATER or _sterr == ADVENTURE_MODEL_DEFINE.ROCK:
			continue
		labGid = labGroups.size()
		# 以该格为起点新建一组并初始化队列
		labLabel[_start] = labGid
		labCells = []
		labQueue[0] = _start
		labHead = 0
		labTail = 1
		labActive = true
	return false


# 大图分档, 孤岛沉没拆成标注/填小块/孤岩扫描/沉水四步, 湖泊阶段复用同一套

# 初始化孤岛沉没的标注和扫描状态
func SinkBegin() -> void:
	sinkStage = 0
	sinkVisited = PackedByteArray()
	sinkQueue = PackedInt32Array()
	# 清零沉岛扫描状态
	sinkScan = 0
	sinkCluster = []
	sinkHead = 0
	sinkTail = 0
	sinkTouches = false
	# 重置阶段游标与计数
	sinkActive = false
	sinkSinkIndex = 0
	sinkGroupIndex = 0
	sinkCellIndex = 0
	sinkMain = -1
	# 初始化通用连通块标注, 准备给孤岛分块
	LabelBegin()


# 释放孤岛沉没阶段的临时数组和标注器状态
func SinkFree() -> void:
	sinkStage = -1
	sinkVisited = PackedByteArray()
	sinkQueue = PackedInt32Array()
	sinkCluster = []
	sinkActive = false
	# 释放通用标注器状态
	labLabel = PackedInt32Array()
	labGroups = []
	labQueue = PackedInt32Array()
	labCells = []
	labActive = false


# 推进一步孤岛沉没, 全部完成时返回 true
func SinkStep() -> bool:
	match sinkStage:
		0:
			if not LabelStep(SINK_LABEL_CELLS):
				return false
			sinkMain = -1
			if labGroups.size() > 1:
				# 最大连通块下标
				var _main := 0
				# 遍历全部连通块找最大块
				for _i in range(labGroups.size()):
					if (labGroups[_i] as Array).size() > (labGroups[_main] as Array).size():
						_main = _i
				sinkMain = _main
			# 进入填小岛阶段
			sinkGroupIndex = 0
			sinkCellIndex = 0
			sinkStage = 1
			return false
		1:
			SinkGroupsStep()
			return false
		# 依次进入填小岛/孤岩扫描/沉水阶段
		2:
			SinkRockStep()
			return sinkStage == 4
		3:
			SinkClusterStep()
			return false
	return sinkStage == 4


# 分块把非主陆块的小独立块填成水
func SinkGroupsStep() -> void:
	# 本块还要填的格子数
	var _work := SINK_FILL_CELLS
	while _work > 0 and sinkMain >= 0:
		if sinkGroupIndex >= labGroups.size():
			break
		# 当前连通块的格子列表
		var _group: Array = labGroups[sinkGroupIndex]
		if sinkGroupIndex == sinkMain or _group.size() >= 8:
			sinkGroupIndex += 1
			sinkCellIndex = 0
			continue
		if sinkCellIndex >= _group.size():
			sinkGroupIndex += 1
			sinkCellIndex = 0
			continue
		# 当前要填的格子
		var _cell: Vector2i = _group[sinkCellIndex]
		sinkCellIndex += 1
		_work -= 1
		tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.WATER
	if sinkMain >= 0 and sinkGroupIndex < labGroups.size():
		return
	# 回填完成, 标注数据不再需要, 腾出内存给孤岩 BFS
	labGroups = []
	labLabel = PackedInt32Array()
	sinkStage = 2


## 孤岩处理, 按行序扫描 ROCK 起簇, 8 邻 BFS 分块续跑, 整簇不挨可行走陆地时进下一步整簇沉水
@warning_ignore("integer_division")
# 分块扫描孤岩并做 8 邻 BFS, 不挨陆地的孤岩转入沉水
func SinkRockStep() -> void:
	# 地图总格数
	var _total := width * height
	if sinkVisited.size() != _total:
		sinkVisited = PackedByteArray()
		sinkVisited.resize(_total)
		# 第一次进入时分配访问表和 BFS 队列
		sinkQueue = PackedInt32Array()
		sinkQueue.resize(_total)
		sinkScan = 0
		sinkHead = 0
		sinkTail = 0
		sinkActive = false
	# 本块还要处理的黑岩格数
	var _work := SINK_ROCK_CELLS
	while _work > 0:
		if sinkActive:
			if sinkHead >= sinkTail:
				sinkActive = false
				# 整簇不挨可行走陆地就转入沉水阶段
				if not sinkTouches:
					sinkSinkIndex = 0
					sinkStage = 3
					return
				continue
			# 当前出队格的一维下标
			var _index := sinkQueue[sinkHead]
			sinkHead += 1
			_work -= 1
			@warning_ignore("integer_division")
			# 当前格所在行
			var _cy := _index / width
			# 当前格所在列
			var _cx := _index - _cy * width
			sinkCluster.append(Vector2i(_cx, _cy))
			# 纵向遍历 8 邻域
			for _dy in range(-1, 2):
				# 横向遍历 8 邻域
				for _dx in range(-1, 2):
					if _dx == 0 and _dy == 0:
						continue
					# 邻居列坐标
					var _nx := _cx + _dx
					# 邻居行坐标
					var _ny := _cy + _dy
					if _nx < 0 or _ny < 0 or _nx >= width or _ny >= height:
						continue
					# 邻居格地形编号
					var _terrain := int(tiles[_ny][_nx])
					if _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
						# 邻居格的一维下标
						var _nindex := _ny * width + _nx
						if sinkVisited[_nindex] == 0:
							sinkVisited[_nindex] = 1
							sinkQueue[sinkTail] = _nindex
							sinkTail += 1
					elif _terrain != ADVENTURE_MODEL_DEFINE.WATER:
						sinkTouches = true
			continue
		# 整图扫完就进入沉水阶段
		if sinkScan >= _total:
			sinkStage = 4
			return
		# 新孤岩扫描的起始下标
		var _start := sinkScan
		sinkScan += 1
		_work -= 1
		@warning_ignore("integer_division")
		# 起始格所在行
		var _sy := _start / width
		# 起始格所在列
		var _sx := _start - _sy * width
		if sinkVisited[_start] != 0 or int(tiles[_sy][_sx]) != ADVENTURE_MODEL_DEFINE.ROCK:
			continue
		# 发现新的孤岩起点, 初始化簇和 BFS 状态
		sinkCluster = []
		sinkTouches = false
		sinkVisited[_start] = 1
		sinkQueue[0] = _start
		sinkHead = 0
		sinkTail = 1
		sinkActive = true


# 分块把不挨陆地的孤岩整簇沉成水
func SinkClusterStep() -> void:
	# 本块还要沉的格子数
	var _work := SINK_FILL_CELLS
	while _work > 0 and sinkSinkIndex < sinkCluster.size():
		# 当前要沉的孤岩格
		var _cell: Vector2i = sinkCluster[sinkSinkIndex]
		sinkSinkIndex += 1
		_work -= 1
		tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.WATER
	if sinkSinkIndex >= sinkCluster.size():
		sinkCluster = []
		sinkStage = 2


# 大图孤岛沉没入口, 完成后释放状态并进入下一阶段
func StepSinkFast() -> void:
	Status = "整平孤岛"
	if sinkStage < 0:
		SinkBegin()
	if SinkStep():
		SinkFree()
		NextPhase()


# 大图分档, 湖泊阶段拆成挖湖/沉岛/过滤山体三步

# 湖泊阶段分步入口, 按湖泊状态推进挖湖/沉岛/过滤
func StepLakesFast() -> void:
	Status = "开凿湖泊"
	match lakesStage:
		0:
			# 水域比例, 夹在 0 到 1 之间
			var _density := clampf(float(options.get("water", 0.12)), 0.0, 1.0)
			# 与 Gen.CarveLakes 同一套逻辑, 按面积目标铺满就停
			# 只数本次新挖的湖, 不数海水, 拿全图水面比会把湖阶段整个跳过
			lkTarget = GEN.LakeTargetCells(width, height, _density)
			lkChannelBudget = int(round(float(lkTarget) * GEN.LAKE_CHANNEL_SHARE))
			lkTarget -= lkChannelBudget
			lkPainted = 0
			# 按水域比例算出湖面积目标和河道预算
			lkMisses = 0
			lkCenters = []
			lkFilterIndex = 0
			lkKept = []
			lakesStage = 1
		1:
			LakesTryStep()
		# 挖完湖先沉小岛再过滤山体
		7:
			if SinkStep():
				SinkFree()
				lkFilterIndex = 0
				lkKept = []
				lakesStage = 8
		# 沉岛完成后过滤山体
		8:
			LakesFilterStep()
		_:
			lakesStage = 0
			NextPhase()


# 分块尝试挖湖, 达到目标或失败太多次后连接相邻水道
func LakesTryStep() -> void:
	# 本块还要尝试挖湖的次数
	var _work := LAKE_TRY_CHUNK
	while _work > 0 and lkPainted < lkTarget and lkMisses < 200:
		_work -= 1
		# 本次挖湖的水格预算
		var _budget := mini(lkTarget - lkPainted, GEN.LakeBlobBudget(width, height, rng))
		# 本次长出的水域信息
		var _grown: Dictionary = GEN.GrowWater(tiles, width, height, rng, _budget)
		if int(_grown["painted"]) >= 3:
			lkCenters.append(_grown)
			lkPainted += int(_grown["painted"])
			lkMisses = 0
		else:
			lkMisses += 1
	if lkPainted < lkTarget and lkMisses < 200:
		return
	# 水道只连空间相邻的湖, 直接同步跑完, 线性成本不需要 A 星分步
	GEN.ConnectNearbyLakes(tiles, width, height, rng, lkCenters, lkChannelBudget)
	lakesStage = 7
	SinkBegin()


# 分块过滤被湖围死的山体, 只保留仍站在 ROCK 上且周围无水的山
func LakesFilterStep() -> void:
	# 本块还要过滤的山体数量
	var _work := LAKE_FILTER_OBJECTS
	while _work > 0 and lkFilterIndex < mountainObjects.size():
		# 当前山体物件
		var _mountain: Dictionary = mountainObjects[lkFilterIndex]
		lkFilterIndex += 1
		_work -= 1
		if int(tiles[int(_mountain["y"])][int(_mountain["x"])]) != ADVENTURE_MODEL_DEFINE.ROCK:
			continue
		if str(_mountain.get("type", "")) == "mountain" and not GEN.DryRing(
				tiles, width, height, Vector2i(int(_mountain["x"]), int(_mountain["y"]))):
			continue
		lkKept.append(_mountain)
	# 全部过滤完就写回山体列表并结束湖泊阶段
	if lkFilterIndex >= mountainObjects.size():
		mountainObjects = lkKept
		lkKept = []
		lkFilterIndex = 0
		lakesStage = 0
		NextPhase()


# 大图分档, 死地填补和道路走廊清理拆成多步

# 死地填补与走廊清理分步入口, 按阶段推进填坑/走廊扫描/BFS/物件过滤
func StepPocketsFast() -> void:
	match pocketsStage:
		0:
			# 先给连通块打标签, 找出主陆块
			LabelBegin()
			pocketsStage = 1
			Status = "填补死地"
		1:
			if LabelStep(POCKET_LABEL_CELLS):
				PocketsPickMain()
				labGroupIndex = 0
				labCellIndex = 0
				pocketsStage = 2
		# 填掉非主陆块的小块后开始清理道路走廊
		2:
			if PocketsFillStep():
				corCleared = {}
				corY = 0
				pocketsStage = 3
		3:
			CorridorScanStep()
		# 走廊 BFS 与小物件过滤
		4:
			CorridorBfsStep()
		5:
			CorridorObjectsStep()
		# 走廊清理完再打一次标签并填一次死地
		6:
			LabelBegin()
			pocketsStage = 7
		# 第二次填充死地
		7:
			if LabelStep(POCKET_LABEL_CELLS):
				PocketsPickMain()
				labGroupIndex = 0
				labCellIndex = 0
				pocketsStage = 8
		# 填完后重置阶段并进入下一大阶段
		8:
			if PocketsFillStep():
				pocketsStage = 0
				NextPhase()


# 在连通块里挑出最大的主陆块
func PocketsPickMain() -> void:
	labMain = -1
	if labGroups.size() <= 1:
		return
	# 最大连通块下标
	var _main := 0
	# 遍历全部连通块找最大块
	for _i in range(labGroups.size()):
		if (labGroups[_i] as Array).size() > (labGroups[_main] as Array).size():
			_main = _i
	labMain = _main


# 分块把非主陆块的小块填成岩石
func PocketsFillStep() -> bool:
	if labMain < 0:
		return true
	# 本块还要填的格子数
	var _work := POCKET_FILL_CELLS
	while _work > 0:
		if labGroupIndex >= labGroups.size():
			return true
		if labGroupIndex == labMain:
			labGroupIndex += 1
			labCellIndex = 0
			continue
		# 当前小连通块格子列表
		var _group: Array = labGroups[labGroupIndex]
		if labCellIndex >= _group.size():
			labGroupIndex += 1
			labCellIndex = 0
			continue
		# 当前要填的格子
		var _cell: Vector2i = _group[labCellIndex]
		labCellIndex += 1
		_work -= 1
		tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.ROCK
	return false


# 分块扫描道路和桥周围 2 格, 把 ROCK 清成 DIRT 并记录清理格
func CorridorScanStep() -> void:
	# 本块扫描的结束行
	var _end := mini(corY + CORRIDOR_SCAN_ROWS, height)
	# 逐行扫描道路和桥
	for _y in range(corY, _end):
		# 当前地形行
		var _row: Array = tiles[_y]
		# 逐列检查当前行
		for _x in range(width):
			# 当前格地形编号
			var _terr := int(_row[_x])
			if _terr < ADVENTURE_MODEL_DEFINE.ROAD or _terr > ADVENTURE_MODEL_DEFINE.BRIDGE:
				continue
			# 纵向遍历道路周围 5 格
			for _dy in range(-2, 3):
				# 横向遍历道路周围 5 格
				for _dx in range(-2, 3):
					# 邻域列坐标
					var _nx: int = _x + _dx
					# 邻域行坐标
					var _ny: int = _y + _dy
					if _nx < 0 or _ny < 0 or _nx >= width or _ny >= height:
						continue
					if int(tiles[_ny][_nx]) == ADVENTURE_MODEL_DEFINE.ROCK:
						tiles[_ny][_nx] = ADVENTURE_MODEL_DEFINE.DIRT
						corCleared[Vector2i(_nx, _ny)] = true
	# 记录进度, 整图扫完后初始化走廊 BFS 队列
	corY = _end
	if corY < height:
		return
	# 整图扫完, 以清理格为起点准备四邻 BFS
	corKeys = corCleared.keys()
	corKeyIndex = 0
	corVisited = {}
	corGroup = []
	corQueue = []
	corHead = 0
	corTouchesLand = false
	corActive = false
	pocketsStage = 4


# 分块对清理格做四邻 BFS, 不挨可行走陆地的整簇沉成水
func CorridorBfsStep() -> void:
	if corKeys.is_empty():
		corCleared = {}
		pocketsStage = 6
		return
	# 本块还要出队的清理格数
	var _work := CORRIDOR_BFS_CELLS
	while _work > 0:
		if not corActive:
			# 全部清理格处理完就清理状态并进入物件过滤阶段
			if corKeyIndex >= corKeys.size():
				corCleared = {}
				corVisited = {}
				corKeys = []
				corKept = []
				corObjIndex = 0
				pocketsStage = 5
				return
			# 当前清理格起点
			var _start: Vector2i = corKeys[corKeyIndex]
			corKeyIndex += 1
			if corVisited.has(_start):
				continue
			corGroup = []
			corTouchesLand = false
			# 把起点加入队列并标记已访问
			corQueue = [_start]
			corVisited[_start] = true
			corHead = 0
			corActive = true
			continue
		if corHead >= corQueue.size():
			if not corTouchesLand:
				# 不挨陆地的整簇清理格沉成水
				for _cell in corGroup:
					tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.WATER
			corActive = false
			continue
		# 当前出队的清理格
		var _cell: Vector2i = corQueue[corHead]
		corHead += 1
		_work -= 1
		corGroup.append(_cell)
		# 四个方向扩展
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			# 邻居格坐标
			var _next: Vector2i = _cell + _dir
			if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
				continue
			# 清理格继续扩 BFS, 挨到可行走陆地就标记
			if corCleared.has(_next):
				if not corVisited.has(_next):
					corVisited[_next] = true
					corQueue.append(_next)
				continue
			if GEN.Walkable(int(tiles[_next.y][_next.x])):
				corTouchesLand = true


# 分块删掉落在清理格上的非城镇物件
func CorridorObjectsStep() -> void:
	# 本块还要过滤的物件数
	var _work := CORRIDOR_OBJECTS
	while _work > 0 and corObjIndex < objects.size():
		# 当前物件字典
		var _obj: Dictionary = objects[corObjIndex]
		corObjIndex += 1
		_work -= 1
		# 城镇不删, 其余物件落在清理格就删掉
		if str(_obj.get("type", "")) == "town":
			corKept.append(_obj)
			continue
		if corCleared.has(Vector2i(int(_obj["x"]), int(_obj["y"]))):
			continue
		corKept.append(_obj)
	# 全部过滤完就写回物件列表并进入下一阶段
	if corObjIndex >= objects.size():
		objects = corKept
		corKept = []
		corCleared = {}
		corVisited = {}
		pocketsStage = 6


# 大图分档, 道路走廊清理拆成扫描/BFS/物件过滤三步

# 道路走廊清理分步入口, 依次扫描/BFS/过滤物件
func StepCorridorsFast() -> void:
	match corStage:
		0:
			CorridorBegin()
		1:
			CorridorScanStep()
			if corY < height:
				return
			if corKeys.is_empty():
				# 与旧实现一致, 没清出任何格子就整段返回, BFS 与物件过滤都不做
				CorridorsDone()
				return
			# BFS 完成会把 corCleared 重新绑定成空字典, 先留住原引用给物件过滤
			corSavedCleared = corCleared
			corStage = 2
		# BFS 结束后用保存的清理格过滤物件
		2:
			CorridorBfsStep()
			if not corKeys.is_empty():
				return
			corCleared = corSavedCleared
			corSavedCleared = {}
			corObjIndex = 0
			corKept = []
			corStage = 3
		# 物件过滤完后收尾
		3:
			CorridorObjectsStep()
			if corObjIndex < objects.size():
				return
			CorridorsDone()
		_:
			CorridorsDone()


# 道路走廊清理初始化, 重置状态并进入扫描阶段
func CorridorBegin() -> void:
	CorridorReset()
	corStage = 1
	Status = "清理道路走廊"


# 道路走廊清理收尾, 重置状态并进入下一大阶段
func CorridorsDone() -> void:
	CorridorReset()
	pocketsStage = 0
	NextPhase()


# 清零道路走廊清理的所有临时状态
func CorridorReset() -> void:
	corCleared = {}
	corY = 0
	corKeys = []
	corKeyIndex = 0
	corVisited = {}
	# 清空 BFS 队列与组数据
	corGroup = []
	corQueue = []
	corHead = 0
	corTouchesLand = false
	corObjIndex = 0
	corKept = []
	corActive = false
	corSavedCleared = {}
	corStage = 0


# 大图分档, 山脉阶段拆成初始化/山脊行走/裸岩/岩石簇/山口开凿五步

# 山脉阶段, 按子阶段依次生成山脊和裸岩, 最后开凿山口
func StepMountains() -> void:
	match mtStage:
		0:
			MtInit()
			# 子阶段依次推进
			mtStage = 1
			Status = "隆起山脉"
		# 依次推进行走/裸岩/簇/山口四步
		1:
			MtWalkStep()
		2:
			MtRockStep()
		3:
			MtClusterStep()
		4:
			StepMountainPassages()
		# 全部子阶段结束, 回收临时数据并进入下一阶段
		_:
			mountainObjects = mtResult
			mtResult = []
			mtPainted = {}
			mtStage = 0
			NextPhase()


# 山脉阶段初始化, 统计可行走格数并定出山链/裸岩/岩石簇数量
func MtInit() -> void:
	mtResult = []
	mtPainted = {}
	mtEnds = []
	mtStack = []
	mtWalkable = 0
	# 按行统计可行走格
	for _y in range(height):
		# 当前地形行
		var _row: Array = tiles[_y]
		# 逐列判断是否可行走
		for _x in range(width):
			if GEN.Walkable(int(_row[_x])):
				mtWalkable += 1
	mtExtent = Vector2(float(width), float(height)).length()
	mtChainCount = clampi(int(round(float(mtWalkable) / 800.0)), 3, 14)
	mtChainIndex = 0
	# 地图总格数, 用来定山体数量
	var _area := width * height
	mtRockTotal = clampi(int(round(float(_area) / 220.0)), 6, 120)
	mtRockIndex = 0
	mtClusterTotal = clampi(int(round(float(_area) / 1500.0)), 2, 32)
	mtClusterIndex = 0
	mtClusterSteps = 0
	mtClusterActive = false


# 山脊行走分步, 沿随机方向摆动前进并偶尔分叉
func MtWalkStep() -> void:
	# 本块还要走的山脊步数
	var _work := MOUNTAIN_WALK_STEPS
	while _work > 0:
		if mtStack.is_empty():
			if mtChainIndex >= mtChainCount:
				mtStage = 2
				return
			# 新山链的起点
			var _start := GEN.RidgeStart(tiles, width, height, rng, mtEnds)
			if _start.x < 0:
				mtChainIndex += 1
				continue
			# 新山链的目标点
			var _target := GEN.RidgeTarget(_start, width, height, rng, mtExtent)
			MtPushFrame(mtChainIndex, 0, _start, _target, true)
			continue
		_work -= 1
		# 当前栈顶行走帧
		var _fr: Dictionary = mtStack[mtStack.size() - 1]
		# 当前浮点位置
		var _cursor: Vector2 = _fr["cursor"]
		# 目标格
		var _target: Vector2i = _fr["target"]
		# 指向目标的向量
		var _toTarget := Vector2(_target) - _cursor
		# 离目标还有多远
		var _distance := _toTarget.length()
		if _distance < 2.0:
			MtEndFrame(_fr)
			continue
		# 当前步数
		var _step: int = int(_fr["step"])
		if _step >= int(_fr["limit"]):
			MtEndFrame(_fr)
			continue
		# 指向目标的单位向量
		var _base := _toTarget / maxf(_distance, 0.001)
		# 垂直于前进方向的向量
		var _perp := Vector2(-_base.y, _base.x)
		# 带摆动的前进方向
		var _heading := (_base + _perp * sin(float(_step) * 0.14 + float(_fr["phase"])) * float(_fr["wobble"])).normalized()
		# 当前取整后的格子
		var _cell := Vector2i(roundi(_cursor.x), roundi(_cursor.y))
		if not GEN.RidgeCanPaint(tiles, width, height, _cell) or mtPainted.has(_cell):
			_cursor += _perp
			_cell = Vector2i(roundi(_cursor.x), roundi(_cursor.y))
			if not GEN.RidgeCanPaint(tiles, width, height, _cell) or mtPainted.has(_cell):
				MtEndFrame(_fr)
				continue
		# 记录最近一次有效落点并画出山脊格
		_fr["lastValid"] = _cell
		GEN.PaintRidgeCell(tiles, mtResult, mtPainted, int(_fr["chain"]), _cell, rng)
		if rng.randf() < 0.15:
			# 偶尔在侧边补一格山体
			var _side := _cell + Vector2i(roundi(_perp.x), roundi(_perp.y))
			if GEN.RidgeCanPaint(tiles, width, height, _side) and not mtPainted.has(_side):
				GEN.PaintRidgeCell(tiles, mtResult, mtPainted, int(_fr["chain"]), _side, rng)
		# 当前帧的分叉深度
		var _depth: int = int(_fr["depth"])
		if _depth < 1 and _step > 8 and _step % 24 == 0 and rng.randf() < 0.35:
			# 分叉方向符号
			var _sideSign := 1.0 if rng.randf() < 0.5 else -1.0
			# 分叉终点浮点坐标
			var _branchEnd := _cursor + _perp * _sideSign * rng.randf_range(15.0, 35.0) + _base * rng.randf_range(5.0, 20.0)
			# 分叉终点夹在地图内的格子
			var _branchCell := Vector2i(clampi(roundi(_branchEnd.x), 2, width - 3), clampi(roundi(_branchEnd.y), 2, height - 3))
			_cursor += _heading
			_fr["cursor"] = _cursor
			_fr["step"] = _step + 1
			MtPushFrame(int(_fr["chain"]), _depth + 1, _cell, _branchCell, false)
			continue
		_cursor += _heading
		_fr["cursor"] = _cursor
		_fr["step"] = _step + 1


# 压入一个山脊行走帧, 记录起点/目标/摆动参数
func MtPushFrame(chain: int, depth: int, start: Vector2i, target: Vector2i, root: bool) -> void:
	# 摆动的初始相位
	var _phase := rng.randf() * TAU
	# 摆动幅度
	var _wobble := rng.randf_range(0.35, 0.6)
	# 最多走多少步
	var _limit := int(Vector2(target - start).length() * 1.8) + 8
	mtStack.append({
		"chain": chain,
		"depth": depth,
		"cursor": Vector2(start),
		"phase": _phase,
		# 最近有效落点/步数上限/目标与是否根帧
		"wobble": _wobble,
		"lastValid": Vector2i(-1, -1),
		"limit": _limit,
		"step": 0,
		"target": target,
		"root": root,
	})


# 结束当前山地行走帧, 根帧记录终点后推进下一条山链
func MtEndFrame(fr: Dictionary) -> void:
	mtStack.pop_back()
	if not bool(fr["root"]):
		return
	# 本帧最后一条有效路径的终点
	var _end: Vector2i = fr["lastValid"]
	if _end.x >= 0:
		mtEnds.append(_end)
	mtChainIndex += 1


# 分块随机撒裸岩组, 每块处理固定数量
func MtRockStep() -> void:
	# 本块还要撒的裸岩数量
	var _work := MOUNTAIN_ROCK_CHUNK
	while _work > 0:
		if mtRockIndex >= mtRockTotal:
			mtStage = 3
			return
		mtRockIndex += 1
		_work -= 1
		# 随机挑一块陆地格
		var _cell := GEN.RandomLandCell(tiles, width, height, rng)
		if _cell.x < 0:
			continue
		tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.ROCK
		# 记录这块裸岩物件
		mtResult.append({
			"id": "rock_%d" % mtResult.size(),
			"type": "rock",
			"x": _cell.x,
			"y": _cell.y,
			"variant": "group" if rng.randf() < 0.7 else "one",
		})


# 分块生成岩石小簇, 每簇沿随机方向连走几步
func MtClusterStep() -> void:
	# 本块还要处理的簇步数量
	var _work := MOUNTAIN_CLUSTER_CHUNK
	while _work > 0:
		if not mtClusterActive:
			if mtClusterIndex >= mtClusterTotal:
				mtStage = 4
				return
			mtClusterIndex += 1
			# 新簇的起点
			var _start := GEN.RandomLandCell(tiles, width, height, rng)
			if _start.x < 0:
				continue
			mtClusterCursor = _start
			mtClusterSteps = rng.randi_range(2, 4)
			mtClusterActive = true
			continue
		_work -= 1
		# 当前簇步位置
		var _cursor := mtClusterCursor
		if _cursor.x < 1 or _cursor.y < 1 or _cursor.x >= width - 1 or _cursor.y >= height - 1:
			mtClusterActive = false
			continue
		# 当前格地形编号
		var _terrain := int(tiles[_cursor.y][_cursor.x])
		if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
			mtClusterActive = false
			continue
		tiles[_cursor.y][_cursor.x] = ADVENTURE_MODEL_DEFINE.ROCK
		# 记录这块簇岩物件
		mtResult.append({
			"id": "rock_%d" % mtResult.size(),
			"type": "rock",
			"x": _cursor.x,
			"y": _cursor.y,
			"variant": "group",
		})
		# 记录岩块后往随机方向走一步
		mtClusterCursor = _cursor + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
		mtClusterSteps -= 1
		if mtClusterSteps <= 0:
			mtClusterActive = false


# 大图分档, 山口开凿分步版, 对应 OpenMountainPassages 的分步实现

# 山口开凿阶段, 先给非主山块打标签, 再做 0 1 代价 BFS 回走凿路
func StepMountainPassages() -> void:
	match mpStage:
		0:
			LabelBegin()
			mpStage = 1
		# 标签跑完后找最大陆块, 初始化 0 1 代价 BFS 前沿
		1:
			if not LabelStep(PASSAGE_LABEL_CELLS):
				return
			if labGroups.size() <= 1:
				mpStage = 0
				mtStage = 5
				return
			# 最大的陆块标签下标
			var _main := 0
			# 遍历所有连通块找最大块
			for _i in range(labGroups.size()):
				if (labGroups[_i] as Array).size() > (labGroups[_main] as Array).size():
					_main = _i
			mpMain = _main
			# 地图总格数
			var _total := width * height
			mpDist.resize(_total)
			mpDist.fill(-1)
			mpParent.resize(_total)
			mpParent.fill(-1)
			mpFrontier = []
			mpNext = []
			# 把最大块所有格作为 BFS 起点
			for _rawCell in labGroups[_main]:
				# 当前主块格子
				var _cell: Vector2i = _rawCell
				# 当前格的一维下标
				var _index := _cell.y * width + _cell.x
				mpDist[_index] = 0
				mpParent[_index] = _index
				mpFrontier.append(_index)
			mpHead = 0
			mpPocket = {}
			mpStage = 2
		# 依次进入 BFS/凿路/物件过滤子阶段
		2:
			MpBfsStep()
		3:
			MpCarveStep()
		_:
			MpObjectsStep()


## 0 1 代价 BFS, 走陆地 0 代价留在本层, 走岩 1 代价进入下一层, 水不通行
## 分层顺序与旧实现的前沿和下一前沿完全一致, 每步处理固定数量的出队格
@warning_ignore("integer_division")
# 山口开凿 BFS 分步, 每块处理固定数量出队格
func MpBfsStep() -> void:
	# 本块还要出队的格数
	var _work := PASSAGE_BFS_CELLS
	while _work > 0:
		if mpHead >= mpFrontier.size():
			if mpNext.is_empty():
				MpBfsFinish()
				return
			# 暂存当前前沿, 用来交换两层数组
			var _prev: Array = mpFrontier
			mpFrontier = mpNext
			mpNext = _prev
			mpNext.clear()
			mpHead = 0
			continue
		# 当前出队格的一维下标
		var _index: int = mpFrontier[mpHead]
		mpHead += 1
		_work -= 1
		@warning_ignore("integer_division")
		# 当前格所在行
		var _cy := _index / width
		# 当前格所在列
		var _cx := _index - _cy * width
		# 到主块的开凿代价
		var _depth := mpDist[_index]
		# 四个方向依次扩展
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			# 邻居列坐标
			var _nx: int = _cx + (_dir as Vector2i).x
			# 邻居行坐标
			var _ny: int = _cy + (_dir as Vector2i).y
			if _nx < 0 or _ny < 0 or _nx >= width or _ny >= height:
				continue
			# 邻居格的一维下标
			var _nindex := _ny * width + _nx
			if mpDist[_nindex] >= 0:
				continue
			# 邻居格地形编号
			var _terrain := int(tiles[_ny][_nx])
			if _terrain == ADVENTURE_MODEL_DEFINE.WATER:
				continue
			# 该邻居是否为岩石
			var _rock := _terrain == ADVENTURE_MODEL_DEFINE.ROCK
			mpDist[_nindex] = _depth + (1 if _rock else 0)
			mpParent[_nindex] = _index
			if _rock:
				mpNext.append(_nindex)
				continue
			mpFrontier.append(_nindex)
			# 邻居所属连通块标签
			var _id := labLabel[_nindex]
			if _id >= 0 and _id != mpMain and not mpPocket.has(_id):
				mpPocket[_id] = Vector2i(_nx, _ny)


# BFS 结束处理, 没有待连山窝就直接收尾, 否则进入凿路阶段
func MpBfsFinish() -> void:
	if mpPocket.is_empty():
		MpFree()
		mpStage = 0
		mtStage = 5
		return
	# 有山窝要开凿, 按山窝块逐个处理
	mpPocketKeys = mpPocket.keys()
	mpKeyIndex = 0
	mpActive = false
	mpCleared = {}
	mpStage = 3


## 沿 parent 链回走凿路, 中心铺 ROAD, 四邻 ROCK 清成 DIRT, 每步处理固定数量的链步
@warning_ignore("integer_division")
# 山口凿路分步, 逐条山窝回走父链开路
func MpCarveStep() -> void:
	# 本块还要走的链步数
	var _work := PASSAGE_CARVE_CHUNK
	while _work > 0:
		if not mpActive:
			if mpKeyIndex >= mpPocketKeys.size():
				MpCarveFinish()
				return
			# 当前要开凿的山窝块编号
			var _id: int = mpPocketKeys[mpKeyIndex]
			mpKeyIndex += 1
			mpCell = mpPocket[_id]
			mpGuard = 0
			mpActive = true
			continue
		if mpGuard >= 400:
			mpActive = false
			continue
		# 当前凿路格的一维下标
		var _index := mpCell.y * width + mpCell.x
		if mpParent[_index] == _index:
			mpActive = false
			continue
		_work -= 1
		mpGuard += 1
		if int(tiles[mpCell.y][mpCell.x]) == ADVENTURE_MODEL_DEFINE.ROCK:
			tiles[mpCell.y][mpCell.x] = ADVENTURE_MODEL_DEFINE.ROAD
			mpCleared[mpCell] = true
			# 四邻依次清理
			for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				# 当前四邻格
				var _side: Vector2i = mpCell + _dir
				if _side.x < 1 or _side.y < 1 or _side.x >= width - 1 or _side.y >= height - 1:
					continue
				if int(tiles[_side.y][_side.x]) == ADVENTURE_MODEL_DEFINE.ROCK:
					tiles[_side.y][_side.x] = ADVENTURE_MODEL_DEFINE.DIRT
					mpCleared[_side] = true
		# 父格一维下标
		var _pindex := mpParent[_index]
		@warning_ignore("integer_division")
		# 父格所在行
		var _py := _pindex / width
		mpCell = Vector2i(_pindex - _py * width, _py)


# 凿路结束处理, 没凿出任何格子就收尾, 否则进入物件过滤
func MpCarveFinish() -> void:
	if mpCleared.is_empty():
		MpFree()
		mpStage = 0
		mtStage = 5
		return
	mpKept = []
	mpObjIndex = 0
	mpStage = 4


# 分块过滤山口开凿清掉的山石物件
func MpObjectsStep() -> void:
	# 本块还要过滤的物件数量
	var _work := PASSAGE_OBJECTS_CHUNK
	while _work > 0 and mpObjIndex < mtResult.size():
		# 当前山地物件字典
		var _obj: Dictionary = mtResult[mpObjIndex]
		mpObjIndex += 1
		_work -= 1
		if GEN.ObjectCoversCleared(_obj, mpCleared):
			continue
		mpKept.append(_obj)
	# 全部过滤完就写回结果并收尾
	if mpObjIndex >= mtResult.size():
		mtResult = mpKept
		mpKept = []
		MpFree()
		mpStage = 0
		mtStage = 5


# 释放山口开凿阶段的临时数组和字典
func MpFree() -> void:
	mpDist = PackedInt32Array()
	mpParent = PackedInt32Array()
	mpFrontier = []
	mpNext = []
	mpPocket = {}
	mpPocketKeys = []
	mpCleared = {}


# 大图分档, 种子和区域地图拆成分步执行

# 区域种子阶段, 小图直接筛出离水 3 格外的陆地, 大图先算离水距离场再扫描
func StepSeeds() -> void:
	if not fast:
		# 城镇是最大的一类建筑, 种子也要落在离水 3 格以外的陆地
		var _seedLand: Array = []
		# 遍历全部陆地格筛出离水 3 格外的格子
		for _cell in land:
			if GEN.DryAround(tiles, width, height, _cell, 3):
				_seedLand.append(_cell)
		FinishSeeds(_seedLand)
		return
	match seedsStage:
		0:
			SeedsFieldCollect()
		# 大图按子阶段收集水格/扩展距离场/扫描种子
		1:
			SeedsFieldExpand()
		2:
			SeedsScan()
		_:
			seedsStage = 0
			NextPhase()


# 按区域目标数量挑出区域种子并进入下一阶段
func FinishSeeds(seedLand: Array) -> void:
	# 用于分区计数的陆地集合
	var _zoneLand: Array = self.seedLand if not self.seedLand.is_empty() else land
	zoneTarget = maxi(GEN.ZONE_MIN, int(round(float(_zoneLand.size()) / float(zoneLandCells))))
	zoneSeeds = GEN.PickZoneSeeds(_zoneLand, zoneTarget, rng)
	seedsStage = 0
	NextPhase()


# 分块收集水格并作为离水距离场的 BFS 起点
func SeedsFieldCollect() -> void:
	# 地图总格数
	var _total := width * height
	if wfDist.size() != _total:
		wfDist.resize(_total)
		wfDist.fill(-1)
		wfQueue.resize(_total)
		wfTail = 0
		wfRow = 0
	# 本块扫描的结束行
	var _end := mini(wfRow + FIELD_ROWS, height)
	# 逐行扫描水格
	for _y in range(wfRow, _end):
		# 当前地形行
		var _row: Array = tiles[_y]
		# 逐列检查当前行
		for _x in range(width):
			if int(_row[_x]) == ADVENTURE_MODEL_DEFINE.WATER:
				# 水格的一维下标
				var _index := _y * width + _x
				wfDist[_index] = 0
				wfQueue[wfTail] = _index
				wfTail += 1
	wfRow = _end
	Status = "测算离水距离 %d%%" % clampi(int(100.0 * float(wfRow) / float(maxi(height, 1))), 0, 100)
	if wfRow >= height:
		seedsStage = 1
		wfHead = 0


# 分块扩展 8 邻 BFS 距离场, 算出每格到最近水的切比雪夫距离
func SeedsFieldExpand() -> void:
	# 本块 BFS 处理到的队尾下标
	var _end := mini(wfHead + FIELD_BFS_CHUNK, wfTail)
	while wfHead < _end:
		# 当前出队格的一维下标
		var _index := wfQueue[wfHead]
		wfHead += 1
		@warning_ignore("integer_division")
		# 当前格所在行
		var _cy := _index / width
		# 当前格所在列
		var _cx := _index - _cy * width
		# 邻居格应得的距离值
		var _nextDist := wfDist[_index] + 1
		# 纵向遍历 8 邻域
		for _dy in range(-1, 2):
			# 横向遍历 8 邻域
			for _dx in range(-1, 2):
				if _dx == 0 and _dy == 0:
					continue
				# 邻居列坐标
				var _nx := _cx + _dx
				# 邻居行坐标
				var _ny := _cy + _dy
				if _nx < 0 or _ny < 0 or _nx >= width or _ny >= height:
					continue
				# 邻居格的一维下标
				var _nindex := _ny * width + _nx
				if wfDist[_nindex] >= 0:
					continue
				# 记录邻居距离并入队
				wfDist[_nindex] = _nextDist
				wfQueue[wfTail] = _nindex
				wfTail += 1
	Status = "测算离水距离 %d%%" % clampi(int(100.0 * float(wfHead) / float(maxi(wfTail, 1))), 0, 100)
	if wfHead >= wfTail:
		seedsStage = 2
		index = 0
		seedLand = []


# 分块扫描可用陆地, 只保留离水 3 格以外的格子作为区域种子候选
func SeedsScan() -> void:
	# 本块扫描的结束下标
	var _end := mini(index + SEEDS_CHUNK, land.size())
	# 逐格检查陆地是否适合当种子
	for _i in range(index, _end):
		# 当前陆地格
		var _cell: Vector2i = land[_i]
		# 等价于 Gen.DryAroundField 的半径 3 版本, 图外按水算, 场内查离水距离场
		if _cell.x < 3 or _cell.y < 3 or _cell.x >= width - 3 or _cell.y >= height - 3:
			continue
		if wfDist[_cell.y * width + _cell.x] <= 3:
			continue
		seedLand.append(_cell)
	index = _end
	if index >= land.size():
		# 暂存候选种子列表
		var _seedLand: Array = seedLand
		_seedLand = []
		# 距离场不在这里释放, 区域地图的离水 2 格过滤还要复用, ZoneEraseChunk 用完才放
		FinishSeeds(_seedLand)


# 区域地图阶段, 把陆地格分给最近的区域种子并过滤贴水格
func StepZoneMap() -> void:
	if not fast:
		zoneOf = GEN.ZoneMap(land, zoneSeeds)
		# 城镇/资源/守卫/宝箱/矿洞的落点都从这里取, 只留离水 2 格以外的格子
		# 所有建筑都禁止落水, 以后真有水中建筑走 AdventureModelDefine 的水中建筑白名单
		for _cell in zoneOf.keys():
			if not GEN.DryAround(tiles, width, height, _cell, 2):
				zoneOf.erase(_cell)
		NextPhase()
		return
	# 大图按子阶段分块推进
	match zoneStage:
		0:
			ZoneMapChunk()
		1:
			ZoneDictChunk()
		2:
			ZoneEraseChunk()
		3:
			# 分桶完成后组装区域桶并收尾
			ZoneBucketsBuild()
		4:
			ZoneBucketsAssemble()
		_:
			zoneStage = 0
			NextPhase()


# 区域地图分块第一步, 给陆格算最近的区域种子, 与旧实现同序同数学
func ZoneMapChunk() -> void:
	# 陆地格总数
	var _total := land.size()
	# 区域种子数量
	var _seedCount := zoneSeeds.size()
	# 各区域种子横坐标数组
	var _seedX := PackedInt32Array()
	# 各区域种子纵坐标数组
	var _seedY := PackedInt32Array()
	_seedX.resize(_seedCount)
	_seedY.resize(_seedCount)
	# 逐区记录种子坐标
	for _i in range(_seedCount):
		_seedX[_i] = (zoneSeeds[_i] as Vector2i).x
		_seedY[_i] = (zoneSeeds[_i] as Vector2i).y
	# 工作线程数量, 按 CPU 核数减 2 再夹到 1 到 16
	var _workers := clampi(OS.get_processor_count() - 2, 1, 16)
	@warning_ignore("integer_division")
	_workers = mini(_workers, maxi(1, _total / 32768))
	if _workers <= 1 or _total < 32768:
		zoneIds = ZoneMapWorker(0, _total, _seedX, _seedY)
	else:
		# 每个线程分担的陆格数量
		var _per := int(ceil(float(_total) / float(_workers)))
		# 已启动的工作线程列表
		var _threads: Array = []
		# 是否有线程启动失败
		var _startFailed := false
		# 逐个创建工作线程
		for _w in range(_workers):
			# 本线程负责范围的起点
			var _start := _w * _per
			if _start >= _total:
				break
			# 本线程负责范围的终点
			var _end := mini(_total, _start + _per)
			# 新建工作线程
			var _thread := Thread.new()
			if _thread.start(ZoneMapWorker.bind(_start, _end, _seedX, _seedY)) != OK:
				_startFailed = true
				break
			_threads.append(_thread)
		if _startFailed:
			# 启动失败时等已启动的线程收尾
			for _thread in _threads:
				_thread.wait_to_finish()
			zoneIds = ZoneMapWorker(0, _total, _seedX, _seedY)
		else:
			# 合并后的区域下标数组
			var _merged := PackedInt32Array()
			# 按线程顺序取回分段结果并拼接
			for _thread in _threads:
				# 当前线程返回的下标段
				var _part: PackedInt32Array = _thread.wait_to_finish()
				_merged.append_array(_part)
			zoneIds = _merged
	zoneCursor = _total
	PhaseProgress(1.0)
	Status = "陆格分区 %d/%d" % [_total, _total]
	zoneStage = 1
	zoneCursor = 0


# 区域地图工作函数, 计算指定范围陆格最近的区域种子下标
func ZoneMapWorker(start: int, end: int, seedX: PackedInt32Array, seedY: PackedInt32Array) -> PackedInt32Array:
	# 本段陆格的区域下标结果
	var _part := PackedInt32Array()
	_part.resize(end - start)
	# 区域种子数量
	var _seedCount := seedX.size()
	# 逐格计算最近的区域种子
	for _i in range(start, end):
		# 当前陆地格
		var _cell: Vector2i = land[_i]
		# 最近种子下标
		var _best := 0
		# 当前最近的距离平方
		var _bestDistance := 999999
		# 遍历全部种子找最近
		for _s in range(_seedCount):
			# 到种子的横向差
			var _dx: int = _cell.x - seedX[_s]
			# 到种子的纵向差
			var _dy: int = _cell.y - seedY[_s]
			# 距离平方
			var _distance := _dx * _dx + _dy * _dy
			if _distance < _bestDistance:
				_bestDistance = _distance
				_best = _s
		_part[_i - start] = _best
	return _part


# 分块把陆格的区域下标写进区域映射字典
func ZoneDictChunk() -> void:
	# 本块处理范围的终点
	var _end := mini(zoneCursor + ZONE_CHUNK, land.size())
	# 逐格写入区域映射
	for _i in range(zoneCursor, _end):
		zoneOf[land[_i]] = zoneIds[_i]
	zoneCursor = _end
	if zoneCursor >= land.size():
		zoneIds = PackedInt32Array()
		zoneKeys = zoneOf.keys()
		zoneStage = 2
		zoneCursor = 0


# 分块剔除离地图边界或水太近的区域格
func ZoneEraseChunk() -> void:
	# 本块处理范围的终点
	var _end := mini(zoneCursor + ERASE_CHUNK, zoneKeys.size())
	# 逐格检查并剔除贴水区域格
	for _i in range(zoneCursor, _end):
		# 当前区域格坐标
		var _cell: Vector2i = zoneKeys[_i]
		# 等价于 Gen.DryAroundField 的半径 2 版本, 图外按水算, 场内查离水距离场
		if _cell.x < 2 or _cell.y < 2 or _cell.x >= width - 2 or _cell.y >= height - 2 \
				or wfDist[_cell.y * width + _cell.x] <= 2:
			zoneOf.erase(_cell)
	zoneCursor = _end
	if zoneCursor >= zoneKeys.size():
		# wfDist 留给玩家区域阶段复用, 出生区打分只查场, 到那里再释放
		wfQueue = PackedInt32Array()
		zoneKeys = []
		zoneStage = 3


# 分块把区域格按区分桶, 记录每格在桶内的位置
func ZoneBucketsBuild() -> void:
	if not zoneBucketsStarted:
		zoneBucketsStarted = true
		zoneKeys = zoneOf.keys()
		zoneCellsByZone = {}
		zoneBucketPos = {}
		zoneCursor = 0
	# 每个区域在位置表里占用的跨度
	var _span := GEN.ZONE_POS_SPAN
	# 本块处理范围的终点
	var _end := mini(zoneCursor + ZONE_CHUNK, zoneKeys.size())
	# 逐格按所属区域放进桶里
	for _i in range(zoneCursor, _end):
		# 当前区域格坐标
		var _cell: Vector2i = zoneKeys[_i]
		# 该格所属区域编号
		var _zone := int(zoneOf[_cell])
		# 该区已收集的格子列表
		var _cells: Array = zoneCellsByZone.get(_zone, [])
		if _cells.is_empty():
			_cells = []
			zoneCellsByZone[_zone] = _cells
		_cells.append(_cell)
		# 记录该格在区桶里的位置
		zoneBucketPos[_cell] = _zone * _span + _cells.size() - 1
	zoneCursor = _end
	if zoneCursor < zoneKeys.size():
		return
	zoneStage = 4


# 把分桶结果整理成区域桶和位置表, 清理临时分区数据
func ZoneBucketsAssemble() -> void:
	# 组装后的区域桶字典
	var _buckets: Dictionary = {}
	# 逐区生成桶数据
	for _zone in zoneCellsByZone.keys():
		# 该区的全部格子
		var _cells: Array = zoneCellsByZone[_zone]
		# 该区格子的存活标记数组
		var _alive := PackedByteArray()
		_alive.resize(_cells.size())
		_alive.fill(1)
		_buckets[_zone] = {"cells": _cells, "alive": _alive, "count": _cells.size()}
	# 写入区域桶和位置表, 清空临时分区数据
	zoneBuckets = _buckets
	zoneCellPos = zoneBucketPos
	zoneCellsByZone = {}
	zoneBucketPos = {}
	zoneKeys = []
	zoneBucketsStarted = false
	zoneCursor = 0
	zoneStage = 0
	NextPhase()


# 玩家出生区域阶段, 小图走旧同步实现, 大图按子阶段分步执行
func StepPlayerZone() -> void:
	if not fast:
		PlayerZoneLegacy()
		return
	# 按子阶段推进, 结束后重置阶段号
	match pzStage:
		0:
			PlayerZoneBegin()
		1:
			PlayerZoneWaterStep()
		2:
			PlayerZoneScoreStep()
		_:
			pzStage = 0


# 玩家出生区域的旧同步实现, 选两个最远区或离水最合适的单区
func PlayerZoneLegacy() -> void:
	playerOwners = ["blue", "red"] if players >= 2 else ["blue"]
	playerZones = []
	if players >= 2 and zoneSeeds.size() >= 2:
		# 距离最远的一对区域下标
		var _bestPair := [0, 1]
		# 当前最远区域间距
		var _bestDistance := -1
		# 枚举区域对找最远的一对
		for _i in range(zoneSeeds.size()):
			# 只枚举下标更大的另一区
			for _j in range(_i + 1, zoneSeeds.size()):
				# 两区种子的切比雪夫距离
				var _d: int = GEN.Chebyshev(zoneSeeds[_i], zoneSeeds[_j])
				if _d > _bestDistance:
					_bestDistance = _d
					_bestPair = [_i, _j]
		playerZones = _bestPair
	else:
		# 地图中心点, 用于并列时比距离
		var _center := Vector2(float(width) * 0.5, float(height) * 0.5)
		waterCells = []
		# 按行扫描水域
		for _y in range(height):
			# 按列扫描当前行
			for _x in range(width):
				if int(tiles[_y][_x]) == ADVENTURE_MODEL_DEFINE.WATER:
					waterCells.append(Vector2i(_x, _y))
		# 评分最好的区域下标
		var _best := 0
		# 最高水边格数得分
		var _bestScore := -1
		# 最好成绩下的最近水距离
		var _bestWater := 1e18
		# 最好成绩下到地图中心的距离平方
		var _bestCenter := 1e18
		# 逐个区域种子评分
		for _i in range(zoneSeeds.size()):
			# 当前区域种子格
			var _seedCell: Vector2i = zoneSeeds[_i]
			# 到最近水的距离
			var _nearestWater := 1e18
			# 8 格内的水格数量
			var _waterScore := 0
			# 遍历全部水格统计
			for _waterCell in waterCells:
				# 种子到当前水格的距离
				var _distance := GEN.Chebyshev(_seedCell, _waterCell)
				_nearestWater = minf(_nearestWater, float(_distance))
				if _distance <= 8:
					_waterScore += 1
			# 种子到地图中心的距离平方
			var _centerDistance := Vector2(_seedCell).distance_squared_to(_center)
			if waterCells.is_empty():
				_nearestWater = 0.0
				_waterScore = 0
			if _waterScore > _bestScore or (_waterScore == _bestScore and (_nearestWater < _bestWater or (is_equal_approx(_nearestWater, _bestWater) and _centerDistance < _bestCenter))):
				_bestScore = _waterScore
				_bestWater = _nearestWater
				_bestCenter = _centerDistance
				_best = _i
		# 选出得分最高的区域作为出生区
		playerZones = [_best]
	waterCells.clear()
	index = 0
	NextPhase()


# 玩家区域阶段初始化, 决定出生区并准备水格统计
func PlayerZoneBegin() -> void:
	# 按玩家数量决定阵营列表并清空阶段状态
	playerOwners = ["blue", "red"] if players >= 2 else ["blue"]
	playerZones = []
	waterCells = []
	pzRow = 0
	pzIndex = 0
	pzBest = 0
	# 重置最佳出生区评分
	pzBestScore = -1
	pzBestWater = 1e18
	pzBestCenter = 1e18
	# 种子阶段的 8 邻 BFS 距离场就是切比雪夫离水距离, 有场就不必再收集和扫描全部水格
	pzUseField = wfDist.size() == width * height
	if players >= 2 and zoneSeeds.size() >= 2:
		# 距离最远的一对区域下标
		var _bestPair := [0, 1]
		# 当前最远区域间距
		var _bestDistance := -1
		# 枚举区域对找最远的一对
		for _i in range(zoneSeeds.size()):
			# 只枚举下标更大的另一区
			for _j in range(_i + 1, zoneSeeds.size()):
				# 两区种子的切比雪夫距离
				var _d: int = GEN.Chebyshev(zoneSeeds[_i], zoneSeeds[_j])
				if _d > _bestDistance:
					_bestDistance = _d
					_bestPair = [_i, _j]
		# 双人局直接采用最远的一对区域出生
		playerZones = _bestPair
		wfDist = PackedInt32Array()
		pzUseField = false
		pzStage = 0
		index = 0
		NextPhase()
		return
	pzStage = 2 if pzUseField else 1


# 分块收集水格, 供出生区评分使用
func PlayerZoneWaterStep() -> void:
	# 本块扫描的结束行
	var _end := mini(pzRow + PLAYER_ZONE_WATER_ROWS, height)
	# 逐行扫描
	for _y in range(pzRow, _end):
		# 当前地形行
		var _row: Array = tiles[_y]
		# 逐列检查当前行
		for _x in range(width):
			if int(_row[_x]) == ADVENTURE_MODEL_DEFINE.WATER:
				waterCells.append(Vector2i(_x, _y))
	pzRow = _end
	if pzRow < height:
		return
	pzRow = 0
	pzStage = 2


# 逐个区域种子评分, 选出离水最合适的出生区
func PlayerZoneScoreStep() -> void:
	if pzIndex >= zoneSeeds.size():
		# 所有区评完, 把最佳区定为玩家出生区并清理临时数据
		playerZones = [pzBest]
		waterCells.clear()
		wfDist = PackedInt32Array()
		pzUseField = false
		pzIndex = 0
		pzStage = 0
		index = 0
		NextPhase()
		return
	# 地图中心点, 用于并列时比距离
	var _center := Vector2(float(width) * 0.5, float(height) * 0.5)
	# 当前评分的区域下标
	var _index := pzIndex
	# 当前区域种子格
	var _seedCell: Vector2i = zoneSeeds[_index]
	pzIndex += 1
	# 到最近水的距离
	var _nearestWater := 1e18
	# 8 格内的水格数量
	var _waterScore := 0
	if pzUseField:
		# wfDist 就是切比雪夫离水距离, 最近水直接查场
		# 8 格内水数等于以种子为中心的 17x17 窗口里数 WATER, 切比雪夫距离不超过 8 正好是方框
		var _fieldDist := int(wfDist[_seedCell.y * width + _seedCell.x])
		if _fieldDist < 0:
			# 全图无水, 与旧路径一致, 按 0 距和 0 面积参与比较
			_nearestWater = 0.0
		else:
			_nearestWater = float(_fieldDist)
			# 统计窗口左边界
			var _x0 := maxi(0, _seedCell.x - 8)
			# 统计窗口右边界
			var _x1 := mini(width - 1, _seedCell.x + 8)
			# 统计窗口上边界
			var _y0 := maxi(0, _seedCell.y - 8)
			# 统计窗口下边界
			var _y1 := mini(height - 1, _seedCell.y + 8)
			# 逐行扫描统计窗口
			for _wy in range(_y0, _y1 + 1):
				# 当前地形行
				var _row: Array = tiles[_wy]
				# 逐列数窗口里的水格
				for _wx in range(_x0, _x1 + 1):
					if int(_row[_wx]) == ADVENTURE_MODEL_DEFINE.WATER:
						_waterScore += 1
	else:
		# 遍历已收集的水格
		for _waterCell in waterCells:
			# 种子到当前水格的距离
			var _distance := GEN.Chebyshev(_seedCell, _waterCell)
			_nearestWater = minf(_nearestWater, float(_distance))
			if _distance <= 8:
				_waterScore += 1
		if waterCells.is_empty():
			_nearestWater = 0.0
			_waterScore = 0
	# 种子到地图中心的距离平方
	var _centerDistance := Vector2(_seedCell).distance_squared_to(_center)
	if _waterScore > pzBestScore or (_waterScore == pzBestScore and (_nearestWater < pzBestWater or (is_equal_approx(_nearestWater, pzBestWater) and _centerDistance < pzBestCenter))):
		pzBestScore = _waterScore
		pzBestWater = _nearestWater
		pzBestCenter = _centerDistance
		pzBest = _index


# 重建生成期山石立绘占地, 格到压着它的山石锚点数组
func RebuildRockCover(includePending: bool) -> void:
	rockCover.clear()
	# 已处理锚点的去重集合
	var _seen: Dictionary = {}
	# 要收集的物件列表，按情况把暂定山体也加进来。
	var _lists: Array = [objects]
	if includePending:
		_lists.append(mountainObjects)
	# 逐份物件列表遍历
	for _rawList in _lists:
		# 逐物件检查是否为山石
		for _raw in _rawList:
			if not (_raw is Dictionary):
				continue
			# 当前物件字典
			var _obj: Dictionary = _raw
			# 当前物件类型
			var _type := str(_obj.get("type", ""))
			if _type != "mountain" and _type != "rock":
				continue
			# 山石锚点坐标
			var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
			# 去重键, 由编号和坐标拼成
			var _dedup := "%s@%d,%d" % [str(_obj.get("id", "")), _anchor.x, _anchor.y]
			if _seen.has(_dedup):
				continue
			_seen[_dedup] = true
			# 该山石规格的占地偏移
			var _offsets: Array = GEN.MassFootprintOf(_type,
					str(_obj.get("variant", "big" if _type == "mountain" else "one")))
			# 逐格写入覆盖表
			for _rawOff in _offsets:
				# 覆盖到的目标格
				var _at: Vector2i = _anchor + (_rawOff as Vector2i)
				if _at.x < 0 or _at.y < 0 or _at.x >= width or _at.y >= height:
					continue
				# 该格已有的压盖锚点列表
				var _bucket: Array = rockCover.get(_at, [])
				_bucket.append(_anchor)
				rockCover[_at] = _bucket
	GEN.SetRockCover(rockCover)


# 玩家城镇阶段, 按玩家顺序逐座放置城镇并记录出生点
func StepPlayerTowns() -> void:
	# 城镇和配楼的整块占地含红格/蓝格/交互点, 不许压山石立绘, 先把山石占地
	# 灌给生成器, 山石对象还没并进 objects, 要连 mountainObjects 一起收
	if index == 0:
		RebuildRockCover(true)
	if index >= playerOwners.size():
		index = 0
		NextPhase()
		return
	# 玩家出生区编号, 越界时退回顺序下标
	var _zoneIndex := int(playerZones[index]) if index < playerZones.size() else index
	# 当前玩家阵营名
	var _owner := str(playerOwners[index])
	# 在该区放玩家城镇, 失败返回空字典
	var _town := GEN.PlaceTown(tiles, width, height, zoneOf, objects, occupied, _zoneIndex, _owner, zoneSeeds, rng, true, zoneBuckets, zoneCellPos, reservedBlocked, reservedWalk, interactShapes)
	index += 1
	PhaseProgress(float(index) / float(maxi(playerOwners.size(), 1)))
	if _town.is_empty():
		return
	# 城镇旁边找一格空位放英雄出生点
	var _heroCell := GEN.FreeNeighbor(_town["x"], _town["y"], width, height, landSet, occupied)
	if _heroCell.x >= 0:
		occupied[_heroCell] = "hero_" + _owner
	starts.append({
		"owner": _owner,
		"town": str(_town["id"]),
		"hero": {"x": _heroCell.x, "y": _heroCell.y},
	})


# 中立城镇阶段, 在第一个没有玩家出生的区放一座中立城镇
func StepNeutralTown() -> void:
	# 中立城镇所在区, 没找到保持负数
	var _neutralZone := -1
	# 找第一个没有玩家出生的区
	for _i in range(zoneSeeds.size()):
		if not playerZones.has(_i):
			_neutralZone = _i
			break
	if _neutralZone >= 0:
		GEN.PlaceTown(tiles, width, height, zoneOf, objects, occupied, _neutralZone, "", zoneSeeds, rng, false, zoneBuckets, zoneCellPos, reservedBlocked, reservedWalk, interactShapes)
	NextPhase()


# 兜底城镇阶段, 城镇少于两座时给空闲区补一座中立城镇
func StepFallbackTowns() -> void:
	# 已放置的城镇数量
	var _townTotal := 0
	# 遍历物件统计城镇
	for _obj in objects:
		if str((_obj as Dictionary).get("type", "")) == "town":
			_townTotal += 1
	if _townTotal < 2:
		# 按区顺序尝试补中立城镇
		for _zi in range(zoneSeeds.size()):
			if playerZones.has(_zi):
				continue
			if not GEN.PlaceTown(tiles, width, height, zoneOf, objects, occupied, _zi, "", zoneSeeds, rng, false, zoneBuckets, zoneCellPos, reservedBlocked, reservedWalk, interactShapes).is_empty():
				break
	NextPhase()


# 放置必刷怪, 种类和等级区间来自编辑器清单, 落点仍随机
func PlaceFixedMonsters() -> void:
	if fixedMonsters.is_empty():
		return
	# 区域数量, 至少按 1 个处理
	var _zoneCount := maxi(zoneSeeds.size(), 1)
	# 下一只怪开始轮转的区域
	var _nextZone := 0
	# 遍历固定怪清单
	for _raw in fixedMonsters:
		if not (_raw is Dictionary):
			continue
		# 当前清单条目
		var _entry: Dictionary = _raw
		# 条目写的敌人或队伍选择项
		var _selection := str(_entry.get("enemyId", "")).strip_edges()
		if _selection.is_empty():
			continue
		# 解析出的队长敌人编号
		var _enemyId := ResolveLeaderTag(_selection)
		# 等级下限
		var _levelMin := maxi(1, int(_entry.get("levelMin", _entry.get("level", 1))))
		# 等级上限
		var _levelMax := maxi(_levelMin, int(_entry.get("levelMax", _entry.get("level", _levelMin))))
		# 数量下限
		var _countMin := maxi(1, int(_entry.get("countMin", _entry.get("count", 1))))
		# 数量上限
		var _countMax := maxi(_countMin, int(_entry.get("countMax", _entry.get("count", _countMin))))
		# 有效刷新频率, 行覆盖大于 0 时用覆盖, 否则用模板默认, 0 表示不补
		var _respawn := maxi(0, int(_entry.get("respawnDays", 0)))
		if _respawn <= 0:
			_respawn = monsterRespawnDays
		# 本条摇出的怪物数量
		var _count := rng.randi_range(_countMin, _countMax)
		# 逐只放置
		for _i in range(_count):
			# 选中的落点
			var _cell := Vector2i(-1, -1)
			# 选中的区域, 负数表示没找到
			var _placedZone := -1
			# 落点干净判据会淘汰不少候选, 树/山石立绘/红格都不行, 按区轮转多试几轮再放弃
			# 小图上只试区数那么多次会把固定怪直接刷丢
			for _attempt in range(_zoneCount * 4):
				# 按区轮转的候选区域
				var _zone := (_nextZone + _attempt) % _zoneCount
				# 在候选区域内随机取格
				var _candidate := GEN.RandomZoneCell(zoneOf, _zone, zoneSeeds, rng,
					occupied, zoneBuckets, zoneCellPos)
				# 落点干净才收, 物件锚点/预约红格/山石立绘足迹/森林树格都不许站
				if _candidate.x >= 0 and MonsterSpotOk(_candidate):
					_cell = _candidate
					_placedZone = _zone
					break
			if _placedZone < 0:
				break
			_nextZone = (_placedZone + 1) % _zoneCount
			# 固定怪物件字典
			var _obj := {
				"id": "monster_%d" % objects.size(),
				"type": "monster",
				"x": _cell.x,
				"y": _cell.y,
				"zone": _placedZone,
				"name": EnemyName(_enemyId),
				# 标记必刷并写入敌人编号/等级/刷新天数
				"fixed": true,
				"enemyId": _enemyId,
				"level": RollMonsterLevel(_levelMin, _levelMax),
				"respawnDays": _respawn,
			}
			# 把清单条目里的额外怪物元数据复制进物件
			ADVENTURE_MODEL_DEFINE.CopyMonsterMeta(_obj, _entry)
			# 必刷怪同样按队伍刷, 队员配置随物件带走
			_obj["teamId"] = "fixed_%d_%d" % [seed, objects.size()]
			_obj["teamKind"] = "enemy"
			_obj["teamLeader"] = true
			_obj["team"] = TeamOfSelection(_selection)
			objects.append(_obj)
			occupied[_cell] = _obj["id"]


# 规范化允许怪清单, 补齐区间/刷新天数和敌人元数据
func NormalizeRoster(raw: Variant) -> Array:
	# 规范化后的清单列表
	var _out: Array = []
	if not (raw is Array):
		return _out
	# 遍历原始清单条目
	for _entry in raw:
		if not (_entry is Dictionary):
			continue
		# 当前清单条目
		var _row: Dictionary = _entry
		# 条目写的敌人或队伍标识
		var _enemyId := str(_row.get("enemyId", "")).strip_edges()
		if _enemyId.is_empty():
			continue
		# 等级下限
		var _levelMin := maxi(1, int(_row.get("levelMin", _row.get("level", 1))))
		# 等级上限
		var _levelMax := maxi(_levelMin, int(_row.get("levelMax", _row.get("level", _levelMin))))
		# 数量下限
		var _countMin := maxi(1, int(_row.get("countMin", _row.get("count", 1))))
		# 数量上限
		var _countMax := maxi(_countMin, int(_row.get("countMax", _row.get("count", _countMin))))
		# 规范化后的条目字典
		var _normalized := {
			"enemyId": _enemyId,
			"levelMin": _levelMin,
			"levelMax": _levelMax,
			"countMin": _countMin,
			"countMax": _countMax,
			# 行级刷新频率覆盖, 0 或缺省时跟随模板默认
			"respawnDays": maxi(0, int(_row.get("respawnDays", 0))),
		}
		ADVENTURE_MODEL_DEFINE.CopyMonsterMeta(_normalized, _row)
		_out.append(_normalized)
	return _out


# 资源点与宝箱阶段, 逐区先放资源点再按偶数区放宝箱
func StepKinds() -> void:
	# 先把城镇和配楼的整块占地登记进预约表, 资源点与宝箱抽格时必须避开
	if not shapesReserved:
		ReserveAllShapes()
		shapesReserved = true
	if zone >= zoneSeeds.size():
		FlushChestQueue()
		NextPhase()
		return
	if kind == 0:
		# 本区资源点数量, 基础 1 到 2 个再乘兴趣点缩放
		var _resourceCount := rng.randi_range(1, 2) * poiScale
		GEN.PlaceKind(tiles, width, height, zoneOf, objects, occupied, zone, zoneSeeds, rng, "resource", _resourceCount, zoneBuckets, zoneCellPos, reservedBlocked)
		kind = 1
	else:
		if zone % 2 == 0:
			PlaceZoneChest()
		# 每区两小步, 资源点后放宝箱再进入下一区
		zone += 1
		kind = 0
	PhaseProgress(float(zone) / float(maxi(zoneSeeds.size(), 1)))
	Status = "布置资源点与宝箱 %d/%d" % [mini(zone + 1, zoneSeeds.size()), zoneSeeds.size()]


# 每个偶数区放一只宝箱, 模板配了宝箱行就按队列逐个放
func PlaceZoneChest() -> void:
	if not chestQueue.is_empty():
		PlaceChestOne(chestQueue.pop_front())
		return
	if templateChestConfigured:
		return
	# 放宝箱前物件数量, 用来找出新增宝箱
	var _first := objects.size()
	GEN.PlaceKind(tiles, width, height, zoneOf, objects, occupied, zone, zoneSeeds, rng, "chest", poiScale, zoneBuckets, zoneCellPos, reservedBlocked)
	AssignDefaultChestDefs(_first)


# 模板配的宝箱比偶数区多时, 收尾把剩余的集中在最后一个区放完
func FlushChestQueue() -> void:
	while not chestQueue.is_empty():
		PlaceChestOne(chestQueue.pop_front())


# 在最后一个区域附近放一只宝箱并套用模板配置
func PlaceChestOne(placement: Dictionary) -> void:
	# 落宝箱用的区域下标, 越界时夹到最后一个区
	var _zoneIndex := mini(zone, zoneSeeds.size() - 1)
	# 放宝箱前物件数量
	var _first := objects.size()
	GEN.PlaceKind(tiles, width, height, zoneOf, objects, occupied, _zoneIndex, zoneSeeds, rng, "chest", 1, zoneBuckets, zoneCellPos, reservedBlocked)
	if objects.size() <= _first:
		return
	ApplyChestDef(objects[objects.size() - 1], str(placement.get("chestId", "")), placement.get("rewards", []))


# 展开宝箱放置队列, 按条目的数量复制成逐只放置项
func ExpandChestPlacements(rawList: Variant) -> Array:
	# 展开后的逐只放置队列
	var _out: Array = []
	if not (rawList is Array):
		return _out
	# 遍历每个宝箱放置条目
	for _raw in (rawList as Array):
		if not (_raw is Dictionary):
			continue
		# 当前放置条目
		var _row: Dictionary = _raw
		# 宝箱行标识
		var _chestId := str(_row.get("chestId", "")).strip_edges()
		if _chestId.is_empty():
			continue
		templateChestConfigured = true
		# 条目自带的奖励列表
		var _rewards: Array = []
		if _row.get("rewards") is Array:
			_rewards = (_row.get("rewards") as Array).duplicate(true)
		# 按数量复制成多个放置项
		for _i in range(maxi(0, int(_row.get("count", 1)))):
			_out.append({"chestId": _chestId, "rewards": _rewards})
	return _out


# 给本次新放的宝箱按坐标哈希分配默认宝箱行
func AssignDefaultChestDefs(fromIndex: int) -> void:
	# 宝箱行列表, 为空则不分配
	var _rows := LoadChestRows()
	if _rows.is_empty():
		return
	# 只处理本次新增的物件
	for _i in range(fromIndex, objects.size()):
		if not (objects[_i] is Dictionary):
			continue
		# 当前新增物件
		var _obj: Dictionary = objects[_i]
		if str(_obj.get("type", "")) != "chest":
			continue
		# 宝箱所在坐标
		var _cell := Vector2i(int(_obj.get("x", 0)), int(_obj.get("y", 0)))
		# 用坐标哈希稳定选一行宝箱
		var _pick := (absi(_cell.x * 73856093) ^ absi(_cell.y * 19349663)) % _rows.size()
		ApplyChestDef(_obj, ChestRowKey(_rows[_pick]))


# 把宝箱编号/奖励/显示名写进宝箱物件的参数
func ApplyChestDef(obj: Dictionary, chestId: String, rewards: Variant = []) -> void:
	if chestId.is_empty():
		return
	# 宝箱已有参数, 没有就新建
	var _params: Dictionary = obj.get("params", {}) if obj.get("params") is Dictionary else {}
	_params["chestId"] = chestId
	if rewards is Array and not (rewards as Array).is_empty():
		_params["rewards"] = (rewards as Array).duplicate(true)
	obj["params"] = _params
	# 宝箱行显示名, 有则覆盖物件名
	var _rowName := str(ChestRowOf(chestId).get("name", "")).strip_edges()
	if not _rowName.is_empty():
		obj["name"] = _rowName


# 取宝箱行的键, 优先用标签, 没有就用名字
static func ChestRowKey(row: Dictionary) -> String:
	# 先取行标签作为键
	var _key := str(row.get("tag", "")).strip_edges()
	if _key.is_empty():
		_key = str(row.get("name", "")).strip_edges()
	return _key


# 按宝箱编号查宝箱行, 没有返回空字典
func ChestRowOf(chestId: String) -> Dictionary:
	# 遍历宝箱行按编号匹配
	for _raw in LoadChestRows():
		if _raw is Dictionary and ChestRowKey(_raw) == chestId:
			return _raw
	return {}


# 读取并缓存宝箱行, 支持数组或单对象格式
func LoadChestRows() -> Array:
	if chestRowsLoaded:
		return chestRows
	chestRowsLoaded = true
	if not FileAccess.file_exists(CHESTS_PATH):
		return chestRows
	# 解析出的宝箱表 JSON 数据
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CHESTS_PATH))
	# 统一整理成数组后的行列表
	var _rows: Array = []
	if _parsed is Array:
		_rows = _parsed
	elif _parsed is Dictionary:
		_rows = [_parsed]
	# 逐行写入缓存
	for _raw in _rows:
		if _raw is Dictionary:
			chestRows.append(_raw)
	return chestRows


# 怪物内容三档在这里分流, 随机档只按每区公式摇, 两份清单都不参与, 清单只在部分随机或固定档露出
func StepMonsters() -> void:
	FinalizeTerrain()
	BuildVillageBlocked()
	BuildMonsterArtBlocked()
	# 随机档只按每区公式摇怪
	if contentMode == "random":
		PlaceFormulaMonsters()
		return
	PlaceFixedMonsters()
	if not monsterRoster.is_empty():
		PlaceRosterMonsters()
		return
	# 固定档和部分随机档先落固定怪, 有允许怪清单就只落清单怪, 否则补公式怪
	if contentMode == "fixed":
		return
	PlaceFormulaMonsters()


# 统计城镇和固定村庄组占用的禁刷区域
func BuildVillageBlocked() -> void:
	villageBlocked.clear()
	# 每座城镇单独算包围盒, 含城中心/配楼/大门, 外扩村庄边距
	# 不能把所有城取一个总的 min/max, 两座城之间的整片野外会被一起禁掉
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		# 当前物件字典
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "town":
			continue
		# 城镇包围盒左上角, 先取极大值
		var _minCell := Vector2i(1 << 30, 1 << 30)
		# 城镇包围盒右下角, 先取极小值
		var _maxCell := Vector2i(-(1 << 30), -(1 << 30))
		# 城镇锚点坐标
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _cell.x < 0:
			continue
		_minCell.x = mini(_minCell.x, _cell.x)
		_minCell.y = mini(_minCell.y, _cell.y)
		_maxCell.x = maxi(_maxCell.x, _cell.x)
		_maxCell.y = maxi(_maxCell.y, _cell.y)
		# 城镇配楼格子列表
		var _cluster: Variant = _obj.get("cluster", [])
		if _cluster is Array:
			# 遍历配楼格扩大包围盒
			for _rawCell in _cluster:
				if _rawCell is Vector2i:
					# 当前配楼格
					var _clusterCell: Vector2i = _rawCell
					_minCell.x = mini(_minCell.x, _clusterCell.x)
					_minCell.y = mini(_minCell.y, _clusterCell.y)
					_maxCell.x = maxi(_maxCell.x, _clusterCell.x)
					_maxCell.y = maxi(_maxCell.y, _clusterCell.y)
		# 城镇大门坐标
		var _gate: Variant = _obj.get("gate", null)
		if _gate is Vector2i:
			# 大门格
			var _gateCell: Vector2i = _gate
			_minCell.x = mini(_minCell.x, _gateCell.x)
			_minCell.y = mini(_minCell.y, _gateCell.y)
			_maxCell.x = maxi(_maxCell.x, _gateCell.x)
			_maxCell.y = maxi(_maxCell.y, _gateCell.y)
		# 外扩村庄边距并夹在地图内后的起点
		var _from := Vector2i(maxi(_minCell.x - VILLAGE_MARGIN, 0),
			maxi(_minCell.y - VILLAGE_MARGIN, 0))
		# 外扩后的终点
		var _to := Vector2i(mini(_maxCell.x + VILLAGE_MARGIN, width - 1),
			mini(_maxCell.y + VILLAGE_MARGIN, height - 1))
		# 逐行标记村庄包围格
		for _y in range(_from.y, _to.y + 1):
			# 逐列标记当前行
			for _x in range(_from.x, _to.x + 1):
				villageBlocked[Vector2i(_x, _y)] = true
	# 固定位置的村庄组锚点已定, 整个盒子先禁, 随机组落位后由 StripVillageGroupMonsters 统一清
	for _rawDef in groups:
		if not (_rawDef is Dictionary):
			continue
		# 当前组配置
		var _def: Dictionary = _rawDef
		if not bool(_def.get("fixed", false)) or not GEN.GroupIsSettlement(_def) \
				or bool(_def.get("fixedLayout", false)):
			continue
		# 固定组的锚点坐标
		var _anchor := Vector2i(int(_def.get("x", -1)), int(_def.get("y", -1)))
		if _anchor.x < 0 or _anchor.y < 0:
			continue
		# 组盒按村庄边距外扩
		var _rect := Rect2i(_anchor, GEN.GroupBoxSize(_def, interactShapes)).grow(VILLAGE_MARGIN)
		# 逐行标记组盒包围格
		for _y in range(maxi(_rect.position.y, 0), mini(_rect.end.y, height)):
			# 逐列标记当前行
			for _x in range(maxi(_rect.position.x, 0), mini(_rect.end.x, width)):
				villageBlocked[Vector2i(_x, _y)] = true


# 建立怪物落点的山石立绘占地索引, 按品种的占地表展开
func BuildMonsterArtBlocked() -> void:
	monsterArtBlocked.clear()
	# 遍历物件收集山石立绘占地
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		# 当前物件字典
		var _obj: Dictionary = _raw
		# 当前物件类型
		var _objType := str(_obj.get("type", ""))
		if _objType != "mountain" and _objType != "rock":
			continue
		# 山石锚点坐标
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _anchor.x < 0:
			continue
		# 山石立绘规格
		var _variant := str(_obj.get("variant", "big" if _objType == "mountain" else "one"))
		# 逐格展开山石占地
		for _rawOff in GEN.MassFootprintOf(_objType, _variant):
			monsterArtBlocked[_anchor + (_rawOff as Vector2i)] = true


# 判断怪物落点是否干净, 不被物件锚点或预约红格占用, 不在山石立绘足迹和森林树格上
func MonsterSpotOk(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.y >= tiles.size():
		return false
	# 目标格所在的地形行
	var _row: Array = tiles[cell.y]
	if cell.x >= _row.size():
		return false
	# 目标格地形编号
	var _terrain := int(_row[cell.x])
	if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
		return false
	if occupied.has(cell) or reservedBlocked.has(cell) or monsterArtBlocked.has(cell):
		return false
	if villageBlocked.has(cell):
		return false
	return WORLD_LOGIC.ForestTreeHashOf(int(_row[cell.x]), cell) < 0


# 按区公式摇怪, 数量等于单区基数乘区缩放乘总量倍率, 基数默认 2 且编辑器可调
func PlaceFormulaMonsters() -> void:
	# 每区公式怪数量, 由单区基数乘区缩放和总量倍率
	var _monsterCount := int(round(float(monsterBase) * poiScale * monsterDensity))
	if _monsterCount <= 0:
		return
	# 敌人池, 为空则不出怪
	var _pool := EnemyPoolRows()
	if _pool.is_empty():
		return
	# 单独一条摇种类的随机流, 不影响主随机流, 其他物件和地形逐格不变
	var _pick := RandomNumberGenerator.new()
	_pick.seed = seed ^ 0x5f3759df
	# 村庄包围区并进额外阻挡集合, 公式怪也不落村里, 单体野外建筑不在此集合
	var _extraBlocked := monsterArtBlocked
	if not villageBlocked.is_empty():
		_extraBlocked = monsterArtBlocked.duplicate()
		# 把村庄禁刷格并入额外阻挡集合
		for _rawCell in villageBlocked.keys():
			_extraBlocked[_rawCell] = true
	# 每条队伍在世界里只落一个物件, 也就是队长, 队员只在战斗里展开
	for _zone in range(zoneSeeds.size()):
		# 落怪前物件数量, 用来切出本次新增
		var _start := objects.size()
		GEN.PlaceKind(tiles, width, height, zoneOf, objects, occupied, _zone, zoneSeeds, rng, "monster", _monsterCount, zoneBuckets, zoneCellPos, reservedBlocked, _extraBlocked, true)
		# 公式怪一律带模板默认刷新频率, 0 表示不补, enemy 和 level 仍只在敌人表非空时才摇
		for _i in range(_start, objects.size()):
			# 当前新增物件
			var _obj: Dictionary = objects[_i]
			if str(_obj.get("type", "")) != "monster":
				continue
			_obj["respawnDays"] = monsterRespawnDays
		# 本次新增的怪物队长列表
		var _leaders: Array = []
		# 从新增物件里挑出怪物
		for _i in range(_start, objects.size()):
			# 当前新增物件
			var _obj: Dictionary = objects[_i]
			if str(_obj.get("type", "")) == "monster":
				_leaders.append(_obj)
		# 逐个队长分配敌人和队伍
		for _leaderIndex in range(_leaders.size()):
			# 当前怪物队长
			var _leader: Dictionary = _leaders[_leaderIndex]
			# 从敌人池随机挑一行
			var _row: Dictionary = _pool[_pick.randi_range(0, _pool.size() - 1)]
			AssignEnemy(_leader, _row)
			# 世界里只画队长的立绘, 队员配置随物件带走, 战斗时再展开
			_leader["teamId"] = "wild_%d_%d_%d" % [seed, _zone, _leaderIndex]
			_leader["teamKind"] = "enemy"
			_leader["teamLeader"] = true
			_leader["team"] = _row.get("team", {})


# 给怪物物件写入敌人编号/等级/名字
func AssignEnemy(obj: Dictionary, row: Dictionary) -> void:
	# 敌人编号
	var _enemyId := str(row.get("enemyId", ""))
	obj["enemyId"] = _enemyId
	# 敌人表里的等级
	var _rowLevel := int(row.get("level", 1))
	obj["level"] = RollMonsterLevel(_rowLevel, _rowLevel)
	# 名字跟着身份走, PlaceKind 造怪时身份还没摇出来, 这里补回真名
	obj["name"] = EnemyName(_enemyId)


# 摇出怪物等级, 支持动态等级和静态区间两种方式
func RollMonsterLevel(levelMin: int, levelMax: int) -> int:
	# 图级怪物等级上下限, 动态结果与静态结果都夹在这里
	var _lo := monsterLevelMin if monsterLevelMin > 0 else 1
	# 等级上限, 未配置时按 65535
	var _hi := monsterLevelMax if monsterLevelMax > 0 else 65535
	_hi = maxi(_lo, _hi)
	if dynamicLevelBase > 0:
		return clampi(dynamicLevelBase + rng.randi_range(-dynamicLevelSpread, dynamicLevelSpread), _lo, _hi)
	if monsterLevelMin > 0:
		return rng.randi_range(_lo, _hi)
	return rng.randi_range(maxi(1, levelMin), maxi(maxi(1, levelMin), levelMax))


# 读取并缓存敌人池, 每条记录合并队伍和队长信息
func EnemyPoolRows() -> Array:
	if enemyPoolLoaded:
		return enemyPool
	enemyPoolLoaded = true
	if not FileAccess.file_exists(ENEMIES_PATH):
		return enemyPool
	# 解析出的敌人表 JSON 数据
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ENEMIES_PATH))
	if not (_parsed is Array):
		return enemyPool
	# 角色表, 用来补全队长信息
	var _characters := CharacterRows()
	# 遍历敌人表里的队伍行
	for _raw in _parsed:
		if not (_raw is Dictionary):
			continue
		# 当前队伍行
		var _team: Dictionary = _raw
		# 队长标签, 依次取 leader/tag/id
		var _leaderTag := str(_team.get("leader", _team.get("tag", _team.get("id", "")))).strip_edges()
		if _leaderTag.is_empty():
			continue
		# 在角色表里查队长, 查不到就用队伍行本身
		var _leader := CharacterOf(_characters, _leaderTag)
		if _leader.is_empty():
			_leader = _team
		enemyPool.append({
			"enemyId": str(_leader.get("tag", _leaderTag)),
			"level": maxi(1, int(_leader.get("level", _team.get("level", 1)))),
			"name": str(_leader.get("name", _team.get("name", ""))),
			# 队伍配置, 含编号/成员/模式/数量区间/波次
			"team": {
				"id": str(_team.get("tag", _team.get("id", ""))),
				"members": _team.get("members", []),
				"mode": str(_team.get("memberMode", "fixed")),
				"min": int(_team.get("memberMin", 1)),
				"max": int(_team.get("memberMax", 1)),
				"waves": _team.get("waves", []),
			},
		})
	# 返回缓存好的敌人池
	return enemyPool


# 读取并缓存角色表原始行, 怪物数据已从敌人表搬到这里
func CharacterRows() -> Array:
	if characterTableLoaded:
		return characterTable
	characterTableLoaded = true
	if FileAccess.file_exists(HEROES_PATH):
		# 解析出的角色表 JSON 数据
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(HEROES_PATH))
		if _parsed is Array:
			characterTable = _parsed
	return characterTable


# 按标签/名字/编号在角色表里查一行
func CharacterOf(rows: Array, tag: String) -> Dictionary:
	# 遍历角色表行
	for _raw in rows:
		if _raw is Dictionary:
			# 当前角色行
			var _row: Dictionary = _raw
			# 依次按标签/名字/编号匹配
			for _key in ["tag", "name", "id"]:
				if str(_row.get(_key, "")) == tag:
					return _row
	return {}


# 按敌人编号查显示名
func EnemyName(enemyId: String) -> String:
	return GEN.EnemyName(EnemyTableRows(), enemyId)


# 把敌人池转成敌人表的行格式, 供查名字用
func EnemyTableRows() -> Array:
	# 导出的敌人表行
	var _rows: Array = []
	# 逐条把敌人池转成行
	for _entry in EnemyPoolRows():
		_rows.append({"tag": str(_entry.get("enemyId", "")), "name": str(_entry.get("name", ""))})
	return _rows


# 出图前的地形收尾, 清理矿洞门前山石并把裸岩改土, 沾水山兜底清扫, 最后缝合山脉
func FinalizeTerrain() -> void:
	ClearMineDoors()
	# 出图前的兜底清扫, 不论哪一步把水挖到了山旁, 最后再剔一遍 3x3 沾水的山
	# 保证山脉永不落水, 石头不在此列, 礁石本来就长在水里
	var _swept: Array = []
	# 遍历物件筛出沾水山脉
	for _obj in objects:
		if str((_obj as Dictionary).get("type", "")) != "mountain":
			_swept.append(_obj)
			continue
		if GEN.DryRing(tiles, width, height, Vector2i(int((_obj as Dictionary)["x"]), int((_obj as Dictionary)["y"]))):
			_swept.append(_obj)
	objects = _swept
	# 山脉缝合是出图前最后一道几何, 前面每道删山的工序都可能把团与团拉近
	# 比如湖/山口/路边净空/矿洞改山/清起点/沾水清扫, 这里按团补平, 画面上不留窄缝
	# 间距取面板的山脉缝合值, 补完再数 counts, counts 才和 tiles 对得上
	GEN.MergeMountainGroups(tiles, width, height, objects,
		int(options.get("ridgeMergeGap", GEN.RIDGE_MERGE_GAP_DEFAULT)),
		GEN.RidgeSealKeepClear(tiles, width, height, starts, objects, interactShapes))
	# 缝合是照着别留窄缝补的, 补满后可能把某个山窝圈死, 补完再凿一次山口
	# 这一步只对被山围住且走不到主大陆的小块动手, 连得通就什么都不做
	# 顺序必须是先缝合再山口, 反过来山口会被缝合重新填上
	GEN.OpenMountainPassages(tiles, width, height, objects)


# 放置允许怪清单, 每条自带数量区间, 先摇出条目数量再逐只落点
func PlaceRosterMonsters() -> void:
	# 区域数量, 至少按 1 个处理
	var _zoneCount := maxi(zoneSeeds.size(), 1)
	# 下一只怪开始轮转的区域
	var _nextZone := 0
	# 遍历允许怪清单
	for _raw in monsterRoster:
		if not (_raw is Dictionary):
			continue
		# 当前清单条目
		var _entry: Dictionary = _raw
		# 条目写的敌人或队伍选择项
		var _selection := str(_entry.get("enemyId", "")).strip_edges()
		if _selection.is_empty():
			continue
		# 解析出的队长敌人编号
		var _enemyId := ResolveLeaderTag(_selection)
		# 等级下限
		var _levelMin := maxi(1, int(_entry.get("levelMin", 1)))
		# 等级上限
		var _levelMax := maxi(_levelMin, int(_entry.get("levelMax", _levelMin)))
		# 数量下限
		var _countMin := maxi(1, int(_entry.get("countMin", 1)))
		# 数量上限
		var _countMax := maxi(_countMin, int(_entry.get("countMax", _countMin)))
		# 有效刷新频率, 行覆盖大于 0 时用行覆盖, 否则用模板默认, 0 表示不补
		var _respawn := maxi(0, int(_entry.get("respawnDays", 0)))
		if _respawn <= 0:
			_respawn = monsterRespawnDays
		# 本条摇出的怪物数量
		var _count := rng.randi_range(_countMin, _countMax)
		if contentMode != "fixed":
			_count = int(round(float(_count) * monsterDensity))
		if _count <= 0:
			continue
		# 逐只放置
		for _unit in range(_count):
			# 选中的落点
			var _cell := Vector2i(-1, -1)
			# 选中的区域, 负数表示没找到
			var _placedZone := -1
			# 与必刷怪相同, 干净判据会淘汰候选, 小图按区轮转多试几轮再放弃
			for _attempt in range(_zoneCount * 4):
				# 按区轮转的候选区域
				var _zone := (_nextZone + _attempt) % _zoneCount
				# 在候选区域内随机取格
				var _candidate := GEN.RandomZoneCell(zoneOf, _zone, zoneSeeds, rng,
					occupied, zoneBuckets, zoneCellPos)
				# 落点干净才收, 物件锚点/预约红格/山石立绘足迹/森林树格都不许站
				if _candidate.x >= 0 and MonsterSpotOk(_candidate):
					_cell = _candidate
					_placedZone = _zone
					break
			if _placedZone < 0:
				break
			_nextZone = (_placedZone + 1) % _zoneCount
			# 生成队长怪物物件
			var _leader := MakeRosterMonster(_cell, _placedZone, _enemyId, RollMonsterLevel(_levelMin, _levelMax), _respawn, _entry)
			# 允许怪清单也按队伍刷, 世界只落队长, 队员配置随物件带走
			_leader["teamId"] = "roster_%d_%d" % [seed, objects.size()]
			_leader["teamKind"] = str(_entry.get("teamKind", "enemy"))
			_leader["teamLeader"] = true
			_leader["team"] = TeamOfSelection(_selection)
			objects.append(_leader)
			occupied[_cell] = _leader["id"]


# 按队长标签查敌人表里的队伍配置, 查不到返回空字典
func TeamForLeader(leaderTag: String) -> Dictionary:
	# 在敌人表里找该队长的队伍配置
	for _entry in EnemyPoolRows():
		if str(_entry.get("enemyId", "")) == leaderTag:
			return _entry.get("team", {})
	return {}


# 读取并缓存队伍行列表, 数据来自敌人表
func TeamRowList() -> Array:
	if teamRowsLoaded:
		return teamRows
	teamRowsLoaded = true
	if FileAccess.file_exists(ENEMIES_PATH):
		# 解析出的队伍表 JSON 数据
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ENEMIES_PATH))
		if _parsed is Array:
			teamRows = _parsed
	return teamRows


# 按标签/名字/编号查一行队伍配置
func TeamRowOf(tag: String) -> Dictionary:
	# 遍历队伍行列表
	for _raw in TeamRowList():
		if not (_raw is Dictionary):
			continue
		# 当前队伍行
		var _row: Dictionary = _raw
		# 依次按标签/名字/编号匹配
		for _key in ["tag", "name", "id"]:
			if str(_row.get(_key, "")) == tag:
				return _row
	return {}


# 把选择项解析成队长标签, 查不到对应队伍时原样返回
func ResolveLeaderTag(selection: String) -> String:
	# 先按选择项查队伍行
	var _team := TeamRowOf(selection)
	if _team.is_empty():
		return selection
	return str(_team.get("leader", selection)).strip_edges()


# 把清单里的写法转成队伍配置字典, 查不到队伍时按队长现拼
func TeamOfSelection(selection: String) -> Dictionary:
	# 先按选择项查队伍行
	var _team := TeamRowOf(selection)
	if not _team.is_empty():
		return {
			# 队伍编号/成员/成员模式/数量区间/波次
			"id": str(_team.get("tag", selection)),
			"members": _team.get("members", []),
			"mode": str(_team.get("memberMode", "fixed")),
			"min": int(_team.get("memberMin", 1)),
			"max": int(_team.get("memberMax", 1)),
			"waves": _team.get("waves", []),
		}
	# 查不到队伍行时按队长现拼一份配置
	return TeamForLeader(selection)


# 生成一只允许怪清单里的怪物物件, 写入敌人元数据
func MakeRosterMonster(cell: Vector2i, zone: int, enemyId: String, level: int,
		respawn: int, entry: Dictionary) -> Dictionary:
	# 怪物物件字典, 含坐标/区域/敌人/等级/刷新天数
	var _obj := {
		"id": "monster_%d" % objects.size(),
		"type": "monster",
		"x": cell.x,
		"y": cell.y,
		"zone": zone,
		# 名字/敌人编号/等级/刷新天数
		"name": EnemyName(enemyId),
		"enemyId": enemyId,
		"level": level,
		"respawnDays": respawn,
	}
	# 把敌人表里的元数据复制到怪物物件
	ADVENTURE_MODEL_DEFINE.CopyMonsterMeta(_obj, entry)
	return _obj


# 矿洞阶段, 首次进入先收集山脊矿位并筛选, 之后逐区逐座落矿
func StepMines() -> void:
	if not mineSetupDone:
		ReserveAllShapes()
		# 矿洞备用落点走 Gen.ShapeFits, 先把山石占地灌进去
		RebuildRockCover(false)
		# 山石立绘占格集合, 供收集山脊矿位时避开
		var _artBlocked: Dictionary = {}
		# 遍历物件收集山体与山石立绘占格
		for _obj in objects:
			# 当前物件类型
			var _objType := str((_obj as Dictionary).get("type", ""))
			if _objType != "mountain" and _objType != "rock":
				continue
			# 山石锚点所在格
			var _occupiedCell := Vector2i(int((_obj as Dictionary)["x"]), int((_obj as Dictionary)["y"]))
			_artBlocked[_occupiedCell] = true
			# 只有大山脉才算有山, 土丘和山丘不配矿洞, 也不给矿洞当靠山
			if _objType == "mountain" and str((_obj as Dictionary).get("variant", "big")) == "big":
				mineMountains[_occupiedCell] = _obj
		mineTerrainIds.clear()
		# 再遍历一遍记录山石物件编号
		for _raw in objects:
			if _raw is Dictionary:
				# 当前物件类型
				var _terrainType := str((_raw as Dictionary).get("type", ""))
				if _terrainType == "mountain" or _terrainType == "rock":
					mineTerrainIds[str((_raw as Dictionary).get("id", ""))] = true
		mineSpots = GEN.CollectRidgeMineSpots(zoneOf, mineMountains, tiles, width, height, _artBlocked)
		mineSpots = FilterMineSpots(mineSpots)
		# 每区座数直接取面板填的每区矿数, 不再乘区缩放, 否则大图上填 1 实际会出 4 座
		# 基数 0 表示不出矿
		minePerZone = mineBase
		zone = 0
		mineSetupDone = true
	if zone >= zoneSeeds.size():
		NextPhase()
		return
	# 山体锚点到物件字典的映射
	var _mountainByCell := mineMountains
	# 各区域的山脊矿候选点
	var _ridgeSpots := mineSpots
	# 已放置的矿洞坐标列表
	var _placedMines := minePlaced
	# 每条山脊链已放矿洞数量
	var _chainCounts := mineChains
	# 每条山脊链最多放几座矿
	var _perChainCap := maxi(1, int(options.get("minePerChain", 4)))
	# 矿洞最小间距随地图放大, 1024 宽约 16 格, 256 宽约 8 格, 面板填得更小也不会排成一排
	var _spacing := maxi(mineSpacing, maxi(8, int(round(float(width) / 64.0))))
	# 按每区矿数逐座放置
	for _k in range(minePerZone):
		# 第一座固定为金矿, 其余从矿种表随机
		var _resource: String = "gold" if _k == 0 else str(ADVENTURE_MODEL_DEFINE.MINE_RESOURCES[rng.randi_range(1, ADVENTURE_MODEL_DEFINE.MINE_RESOURCES.size() - 1)])
		# 同一片山脊上两座矿挨太近时, 后一座的整块占地不能压进前一座的障碍或通道
		var _cell := Vector2i(-1, -1)
		while true:
			_cell = GEN.PickRidgeMineCell(_ridgeSpots, zone, _mountainByCell, _placedMines,
				rng, _spacing, _chainCounts, _perChainCap)
			# 矿洞就落在这座山的锚点上, 它自己的占格不算冲突
			if _cell.x < 0 or MineSpotFits(_cell, MineOwnerId(_cell)):
				break
		if _cell.x < 0:
			# 没有合格的山脊矿位就不放这一座, 矿洞只长在山体上, 比如横向山列里
			# 或纵向山列的下端, 空地和纵向山列中间或顶端一律不刷, 等距视角下
			# 那些位置会被山体立绘挡住, 玩家看不到矿洞
			continue
		_placedMines.append(_cell)
		# 选中格上的山体物件
		var _mountainObj: Dictionary = _mountainByCell[_cell]
		# 被替换山体的编号
		var _mountainId := str(_mountainObj.get("id", ""))
		# 所在山脊链编号, 负数表示不在链上
		var _chainId := int(_mountainObj.get("range", -1))
		if _chainId >= 0:
			_chainCounts[_chainId] = int(_chainCounts.get(_chainId, 0)) + 1
		# 倒序找到并从物件列表移除这座山
		for _i in range(objects.size() - 1, -1, -1):
			if str((objects[_i] as Dictionary).get("id", "")) == _mountainId:
				objects.remove_at(_i)
				break
		_mountainByCell.erase(_cell)
		# 这座山马上变矿洞, 从覆盖表里退掉它的占地, 后面的矿位才能用到这块山体
		RebuildRockCover(false)
		# 山脊矿每次删一山加一矿, objects.size 不变, 再用它当 id 会让所有矿同名
		# 运行时按 id 存的 pointInfo 和 artCache 会互相覆盖, 改用坐标保唯一
		var _mineObj := {
			"id": "mine_%d_%d" % [_cell.x, _cell.y],
			"type": "mine",
			"x": _cell.x,
			"y": _cell.y,
			# 所属区域与矿种/显示名
			"zone": zone,
			"resource": _resource,
			"name": str(ADVENTURE_MODEL_DEFINE.RESOURCE_NAMES.get(_resource, _resource)) + "矿场",
		}
		# 把矿洞加入物件列表并登记占用
		objects.append(_mineObj)
		occupied[_cell] = _mineObj["id"]
		ReserveObject(_mineObj)
	zone += 1
	PhaseProgress(float(zone) / float(maxi(zoneSeeds.size(), 1)))
	Status = "开采矿场 %d/%d" % [mini(zone, zoneSeeds.size()), zoneSeeds.size()]


# 清理矿洞门前的山石立绘, 并把只剩裸岩的前向格改成泥土
func ClearMineDoors() -> void:
	# 所有矿洞坐标
	var _mineCells: Array = []
	# 矿洞坐标集合, 便于快速判断
	var _mineLookup: Dictionary = {}
	# 遍历物件收集矿洞
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		# 当前物件字典
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "mine":
			continue
		# 矿洞所在格
		var _mineCell := Vector2i(int(_obj["x"]), int(_obj["y"]))
		_mineCells.append(_mineCell)
		_mineLookup[_mineCell] = true
	if _mineCells.is_empty():
		return
	# 门前整个锥形区域含前向五格, 只用它清山石立绘, 地形留到第 2 步再判
	var _clearCells: Dictionary = {}
	# 逐个矿洞收集门前锥形清理区
	for _rawCell in _mineCells:
		# 当前矿洞原点
		var _origin: Vector2i = _rawCell
		# 横向偏移遍历门前区域
		for _dx in range(0, MINE_DOOR_CLEAR_AXIS + 1):
			# 纵向偏移遍历门前区域
			for _dy in range(0, MINE_DOOR_CLEAR_AXIS + 1):
				# 曼哈顿距离层数
				var _ring := _dx + _dy
				if _ring < 1 or _ring > MINE_DOOR_CLEAR_ROWS:
					continue
				# 门前候选格
				var _cell := _origin + Vector2i(_dx, _dy)
				if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
					continue
				_clearCells[_cell] = true
	# 被清掉的物件编号集合
	var _removedIds: Dictionary = {}
	# 过滤后保留的物件列表
	var _kept: Array = []
	# 遍历物件筛掉遮挡矿洞的山石立绘
	for _raw in objects:
		if not (_raw is Dictionary):
			_kept.append(_raw)
			continue
		# 当前物件字典
		var _obj: Dictionary = _raw
		# 当前物件类型
		var _type := str(_obj.get("type", ""))
		if _type == "mountain" or _type == "rock":
			# 当前山石锚点坐标
			var _artCell := Vector2i(int(_obj["x"]), int(_obj["y"]))
			if _mineLookup.has(_artCell):
				# 矿洞格上的山石立绘一律不删, 锚点必须留作矿洞, 山体也归矿洞自己
				_kept.append(_obj)
				continue
			if _clearCells.has(_artCell):
				_removedIds[str(_obj.get("id", ""))] = true
				continue
			# 锚点不在门前锥但立绘盖到矿洞格或门前也会遮住矿洞
			# 按山石占地判断, 不只看锚点
			var _coversMine := false
			# 山石立绘规格, 用于取占地偏移
			var _coverVariant := str(_obj.get("variant", "big" if _type == "mountain" else "one"))
			# 遍历山石占地的每个偏移
			for _rawOff in GEN.MassFootprintOf(_type, _coverVariant):
				# 立绘实际覆盖的格
				var _covered: Vector2i = _artCell + (_rawOff as Vector2i)
				if _clearCells.has(_covered) or _mineLookup.has(_covered):
					_coversMine = true
					break
			if _coversMine:
				_removedIds[str(_obj.get("id", ""))] = true
				continue
		_kept.append(_obj)
	objects = _kept
	# 山石当前不进 occupied, 只有 prop/town/mine 和守卫登记, 按 id 兜底同步, 生成期没有 ObjectsByCell
	if not _removedIds.is_empty():
		# 从占用表里删掉被清理物件的登记
		for _rawCell in occupied.keys():
			if _removedIds.has(str(occupied[_rawCell])):
				occupied.erase(_rawCell)
	# 立绘清完再改地形, 前向五格只剩 ROCK 的才算裸岩, 其他矿的锚点必须保持 ROCK
	for _rawCell in _mineCells:
		# 当前矿洞原点
		var _doorOrigin: Vector2i = _rawCell
		# 遍历矿洞前向五格
		for _rawOff in GEN.MINE_FRONT_OFFSETS:
			# 前向格坐标
			var _front: Vector2i = _doorOrigin + (_rawOff as Vector2i)
			if _front.x < 0 or _front.y < 0 or _front.x >= width or _front.y >= height:
				continue
			if _mineLookup.has(_front):
				continue
			if int(tiles[_front.y][_front.x]) != ADVENTURE_MODEL_DEFINE.ROCK:
				continue
			tiles[_front.y][_front.x] = ADVENTURE_MODEL_DEFINE.DIRT


# 取物件对应的交互形状, 表里没有这一行时返回空形状
func ShapeOfObject(obj: Dictionary, shapes: Dictionary = {}) -> Dictionary:
	# 优先用手传入的形状表, 否则用当前交互形状
	var _source := shapes if not shapes.is_empty() else interactShapes
	return INTERACT_SHAPES.ShapeOf(_source, INTERACT_SHAPES.KeyOf(obj))


# 把形状偏移表展开成以物件锚点为原点的格子列表
func ShapeCells(obj: Dictionary, offsets: Array) -> Array:
	# 物件锚点坐标
	var _anchor := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	if _anchor.x < 0:
		return []
	# 展开后的格子列表
	var _cells: Array = []
	# 逐个偏移量换算成绝对格
	for _raw in offsets:
		_cells.append(_anchor + (_raw as Vector2i))
	return _cells


# 判断物件是否会挡路, 按类型和手画障碍格判定
func ObjectBlocks(obj: Dictionary, shapes: Dictionary = {}) -> bool:
	# 物件类型
	var _type := str(obj.get("type", ""))
	if _type == "prop":
		return bool(obj.get("block", false))
	if _type == "cave":
		return true
	if _type == "resource" or _type == "chest":
		# 物件对应的交互形状
		var _shape := ShapeOfObject(obj, shapes)
		return INTERACT_SHAPES.HasBlocked(_shape) and not INTERACT_SHAPES.BlockedOf(_shape).is_empty()
	return _type == "mountain" or _type == "rock" or _type == "town" or _type == "mine"


# 可走格包含通道格和交互点或点击点所在格, 门点必须站得住, 封路物件也不许刷进去
func WalkOffsets(shape: Dictionary) -> Array:
	# 通道格偏移列表
	var _offsets: Array = INTERACT_SHAPES.PassageOf(shape)
	# 把交互点和点击点也补进可走格
	for _rawPoint in [INTERACT_SHAPES.PointOf(shape), INTERACT_SHAPES.ClickPointOf(shape)]:
		if _rawPoint is Vector2:
			# 交互点所在格
			var _pointCell: Vector2i = INTERACT_SHAPES.PointCell(_rawPoint)
			if not _offsets.has(_pointCell):
				_offsets.append(_pointCell)
	return _offsets


# 障碍格和可走格分别登记, 障碍格任何东西都不许刷
func ReserveObject(obj: Dictionary) -> void:
	# 物件编号
	var _id := str(obj.get("id", ""))
	if _id.is_empty():
		return
	# 山石不登记, 它们在场景物体表里画了红格, 也不许把锚点登记成红格
	# 山体锚点正是矿洞要替换的那一格, 登记了会把山脊矿位全筛掉
	# 其他东西不许压上山立绘, 由已按手画占地展开的 Gen.RockCover 管
	var _reserveType := str(obj.get("type", ""))
	if _reserveType == "mountain" or _reserveType == "rock":
		return
	# 物件的交互形状
	var _shape := ShapeOfObject(obj)
	# 障碍格列表
	var _blocked: Array = ShapeCells(obj, INTERACT_SHAPES.BlockedOf(_shape))
	# 可走格列表
	var _passage: Array = ShapeCells(obj, WalkOffsets(_shape))
	# 逐个登记障碍格
	for _raw in _blocked:
		# 当前障碍格
		var _cell: Vector2i = _raw
		if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
			continue
		if not reservedBlocked.has(_cell):
			reservedBlocked[_cell] = _id
	# 逐个登记可走格
	for _raw in _passage:
		# 当前可走格
		var _cell: Vector2i = _raw
		if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
			continue
		if not reservedWalk.has(_cell):
			reservedWalk[_cell] = _id
	# 没画形状的物件如树/山/石/资源只靠 occupied 的锚点占格挡住
	# 不登记成红格, 否则山体锚点被登记会把山脊矿位全筛掉


# 把所有物件的障碍格和可走格登记进预约表
func ReserveAllShapes() -> void:
	# 遍历所有物件登记形状
	for _raw in objects:
		if _raw is Dictionary:
			ReserveObject(_raw)


# 取压在指定格上的山体物件编号, 没有则返回空字符串
func MineOwnerId(cell: Vector2i) -> String:
	# 该格上的山体物件
	var _obj: Variant = mineMountains.get(cell)
	if _obj is Dictionary:
		return str((_obj as Dictionary).get("id", ""))
	return ""


# 判断矿位整块占地是否可用, 需在界内, 不是水, 且不被已放物件或预约格压住
func MineSpotFits(cell: Vector2i, ignoreId: String = "") -> bool:
	# 用矿洞模板探测占地形状
	var _probe := {"type": "mine", "x": cell.x, "y": cell.y}
	# 矿洞交互形状
	var _shape := ShapeOfObject(_probe)
	# 逐个检查障碍格
	for _raw in ShapeCells(_probe, INTERACT_SHAPES.BlockedOf(_shape)):
		# 当前障碍格
		var _at: Vector2i = _raw
		if _at.x < 0 or _at.y < 0 or _at.x >= width or _at.y >= height:
			return false
		if int(tiles[_at.y][_at.x]) == ADVENTURE_MODEL_DEFINE.WATER:
			return false
		# 该格已有的占用者编号
		var _owner := str(occupied.get(_at, ""))
		if (not _owner.is_empty() and _owner != ignoreId and not mineTerrainIds.has(_owner)) 				or reservedBlocked.has(_at) or reservedWalk.has(_at):
			return false
	# 逐个检查可走格
	for _raw in ShapeCells(_probe, WalkOffsets(_shape)):
		# 当前可走格
		var _walkAt: Vector2i = _raw
		if _walkAt.x < 0 or _walkAt.y < 0 or _walkAt.x >= width or _walkAt.y >= height:
			return false
		if int(tiles[_walkAt.y][_walkAt.x]) == ADVENTURE_MODEL_DEFINE.WATER:
			return false
		if reservedBlocked.has(_walkAt) or reservedWalk.has(_walkAt):
			return false
	return true


# 按矿位可用性筛选各区域的山脊候选点
func FilterMineSpots(spots: Dictionary) -> Dictionary:
	# 筛选后的候选点表
	var _out: Dictionary = {}
	# 逐区筛选候选点
	for _zoneKey in spots.keys():
		# 该区的候选点分桶
		var _bucket: Dictionary = spots[_zoneKey]
		# 筛选后任意朝向可用的矿位
		var _any: Array = []
		# 逐个检查任意朝向候选
		for _raw in _bucket.get("any", []):
			if MineSpotFits(_raw, MineOwnerId(_raw)):
				_any.append(_raw)
		# 筛选后纵向山列下端可用的矿位
		var _south: Array = []
		# 逐个检查纵向下端候选
		for _raw in _bucket.get("south", []):
			if MineSpotFits(_raw, MineOwnerId(_raw)):
				_south.append(_raw)
		if not _any.is_empty():
			_out[_zoneKey] = {"south": _south, "any": _any}
	return _out


# 尊重编辑器画的两套格, 红格代表物件本体, 任何其他物件压进来都会被删掉
func ClearInteractPassages(shapes: Dictionary = {}) -> void:
	if shapes.is_empty():
		shapes = interactShapes
	# 场景物体形状表的行数据
	var _rows: Variant = shapes.get("shapes", {})
	if not (_rows is Dictionary) or (_rows as Dictionary).is_empty():
		return
	# 障碍格到占用物件编号列表的映射
	var _blockedOwners: Dictionary = {}
	# 可走格到占用物件编号列表的映射
	var _walkOwners: Dictionary = {}
	# 物件编号到它全部占格的映射
	var _cellsById: Dictionary = {}
	# 第一遍遍历收集每个物件的障碍格和可走格
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		# 当前物件字典
		var _obj: Dictionary = _raw
		# 物件交互形状
		var _shape := ShapeOfObject(_obj, shapes)
		# 物件障碍格
		var _blocked: Array = ShapeCells(_obj, INTERACT_SHAPES.BlockedOf(_shape))
		# 物件可走格
		var _walk: Array = ShapeCells(_obj, WalkOffsets(_shape))
		if _blocked.is_empty() and _walk.is_empty():
			continue
		# 物件编号
		var _id := str(_obj.get("id", ""))
		_cellsById[_id] = _blocked + _walk
		# 逐个登记障碍格归属
		for _rawCell in _blocked:
			# 当前障碍格
			var _cell: Vector2i = _rawCell
			# 该格已有占用者列表
			var _list: Array = _blockedOwners.get(_cell, [])
			_list.append(_id)
			_blockedOwners[_cell] = _list
		# 逐个登记可走格归属
		for _rawCell in _walk:
			# 当前可走格
			var _cell: Vector2i = _rawCell
			# 该格已有占用者列表
			var _list: Array = _walkOwners.get(_cell, [])
			_list.append(_id)
			_walkOwners[_cell] = _list
	if _blockedOwners.is_empty() and _walkOwners.is_empty():
		return
	# 清理后保留的物件列表
	var _kept: Array = []
	# 被清掉的物件编号集合
	var _removedIds: Dictionary = {}
	# 第二遍遍历决定每个物件去留
	for _raw in objects:
		if not (_raw is Dictionary):
			_kept.append(_raw)
			continue
		# 当前物件字典
		var _obj: Dictionary = _raw
		# 物件编号
		var _id := str(_obj.get("id", ""))
		# 物件锚点坐标
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		# 物件自身占格, 没形状时退回锚点
		var _own: Array = _cellsById.get(_id, [_anchor])
		# 自身占格是否压到别人的障碍格
		var _conflict := OverlapsOwners(_own, _blockedOwners, _id)
		if not _conflict and ObjectBlocks(_obj, shapes):
			_conflict = OverlapsOwners(_own, _walkOwners, _id)
		if not _conflict or not PassageRemovable(_obj, shapes):
			_kept.append(_obj)
			continue
		_removedIds[_id] = true
		# 自己的预约格一起退掉, 先占先得的格留给原主
		for _rawCell in _own:
			# 当前清理的占格
			var _cell: Vector2i = _rawCell
			# 逐格退回自己的占用和两类预约登记
			if str(occupied.get(_cell, "")) == _id:
				occupied.erase(_cell)
			if str(reservedBlocked.get(_cell, "")) == _id:
				reservedBlocked.erase(_cell)
			if str(reservedWalk.get(_cell, "")) == _id:
				reservedWalk.erase(_cell)
		# 锚点格若也登记在自己名下一起清掉
		if _anchor.x >= 0 and str(occupied.get(_anchor, "")) == _id:
			occupied.erase(_anchor)
	if _removedIds.is_empty():
		return
	objects = _kept
	print("PASSAGE 整块占地清掉 %d 件物件" % _removedIds.size())


# 判断一组格子是否被其他物件占用
func OverlapsOwners(cells: Array, owners: Dictionary, selfId: String) -> bool:
	# 逐个检查格子归属
	for _rawCell in cells:
		# 该格上的占用者编号列表
		var _list: Variant = owners.get(_rawCell, [])
		if not (_list is Array):
			continue
		# 只要存在其他占用者就算冲突
		for _other in _list:
			if str(_other) != selfId:
				return true
	return false


# 判断压到障碍格或可走格时该物件能否被删掉
func PassageRemovable(obj: Dictionary, shapes: Dictionary) -> bool:
	# 物件类型
	var _type := str(obj.get("type", ""))
	# 矿洞和山是一体的, 它只刷在山体上, 占地必然压到山石的红格
	# 按压红格就删处理会把刚放好的山脊矿全清掉
	# NPC 不封路, 压到红格只该挪位, 不许当物件删掉
	if _type == "town" or _type == "monster" or _type == "npc" or _type == "mountain" or _type == "mine" or _type == "cave":
		return false
	# 物件交互形状
	var _shape: Dictionary = INTERACT_SHAPES.ShapeOf(shapes, INTERACT_SHAPES.KeyOf(obj))
	# 只有非空通道才算结构, 树的 passage 可能是空数组, 手画过但没画格子
	# 不能因为它有 passage 键就免删, 否则树会留在建筑的可走圈里
	return INTERACT_SHAPES.PassageOf(_shape).is_empty()


# 落组阶段一次跑完, 组数少且只是查表挑点, 不值得拆成状态机
func StepGroups() -> void:
	var _hasLayout := false
	for _d0 in groups:
		if _d0 is Dictionary and bool((_d0 as Dictionary).get("fixedLayout", false)):
			_hasLayout = true
			break
	# 有独立布置组时刷新山石覆盖表 , 供刚性外接框精确避让已有山体立绘 .
	if _hasLayout:
		RebuildRockCover(false)
		BuildMonsterArtBlocked()
	var _groups := GEN.GROUP_LAYOUT.ApplyDynamicLevelsToGroups(groups, RollMonsterLevel) if dynamicLevelBase > 0 else groups
	var _placed := GEN.PlaceGroups(tiles, width, height, objects, occupied,
		reservedBlocked, reservedWalk, interactShapes, rng, _groups,
		monsterRespawnDays, monsterArtBlocked)
	if _hasLayout:
		GEN.GROUP_LAYOUT.MarkLayoutReservedZones(objects, groups, interactShapes, width, height, villageBlocked)
	if _placed > 0:
		Status = "落组 %d 处" % _placed
	StripVillageGroupMonsters()


# 清掉落在村庄组盒内的怪物, 组在随机怪之后落且不会自己清场, 不补这步会在村口和配楼缝里留下野外怪
func StripVillageGroupMonsters() -> void:
	if groups.is_empty():
		return
	# 遍历所有组配置
	for _rawDef in groups:
		if not (_rawDef is Dictionary):
			continue
		# 当前组配置
		var _def: Dictionary = _rawDef
		if not GEN.GroupIsSettlement(_def) or bool(_def.get("fixedLayout", false)):
			continue
		# 当前组的编号
		var _groupId := str(_def.get("id", ""))
		# 组内建筑锚点, 用于确定组盒位置
		var _anchor := Vector2i(-1, -1)
		# 找组内任意一个物件定位组锚点
		for _raw in objects:
			if not (_raw is Dictionary):
				continue
			# 当前物件字典
			var _obj: Dictionary = _raw
			if str(_obj.get("group", "")) != _groupId:
				continue
			# 物件记录的组锚点坐标
			var _rawAnchor: Variant = _obj.get("groupAnchor", null)
			if _rawAnchor is Array and (_rawAnchor as Array).size() >= 2:
				_anchor = Vector2i(int((_rawAnchor as Array)[0]), int((_rawAnchor as Array)[1]))
			else:
				_anchor = Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
			break
		if _anchor.x < 0:
			continue
		# 组盒按村庄外扩边距扩大, 覆盖整个村落范围
		var _rect := Rect2i(_anchor, GEN.GroupBoxSize(_def, interactShapes)).grow(VILLAGE_MARGIN)
		# 清理后保留的物件列表
		var _kept: Array = []
		# 遍历全部物件过滤落在组盒内的怪物
		for _raw in objects:
			if _raw is Dictionary:
				# 当前物件字典
				var _obj: Dictionary = _raw
				if str(_obj.get("type", "")) == "monster":
					# 当前物件所在格
					var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
					if _rect.has_point(_cell):
						occupied.erase(_cell)
						continue
			_kept.append(_raw)
		objects = _kept


# ---------------------------------------------------------------- 洞（副本FB）

## 落洞阶段 -- 按模板 caves 清单逐个落副本入口, 外观/占地/交互形状来自数据编辑器「副本」表.
## 定位勾选 = 先清占地框再按固定地图坐标落; 不勾 = 从陆地格里随机挑空地.
## 附加NPC: 定位按相对洞的局部坐标 npcX/npcY 落, 不定位贴洞最近空位落.
func StepCaves() -> void:
	if caves.is_empty():
		return
	# 副本表行与 NPC 表
	var _rows := LoadCaveRows()
	if _rows.is_empty():
		return
	var _npcs := GEN.LoadNpcs()
	# 成功落下的洞数量
	var _placed := 0
	for _raw in caves:
		if not (_raw is Dictionary):
			continue
		# 当前洞元素条目的配置
		var _entry: Dictionary = _raw
		# 选中的副本 id
		var _caveId := str(_entry.get("caveId", "")).strip_edges()
		if _caveId.is_empty():
			continue
		# 副本表里对应的外观行
		var _row := CaveRowOf(_rows, _caveId)
		if _row.is_empty():
			continue
		# 洞的世界键(交互形状/立绘/占地都按它查)
		var _key := INTERACT_SHAPES.WorldKeyForRow("caves", _row)
		if _key.is_empty():
			continue
		# 洞物件变体: 世界键去掉 cave: 前缀, 运行时 KeyOf 拼回同一个键
		var _variant := _key.trim_prefix("cave:")
		# 洞最终锚点格
		var _cell := Vector2i(-1, -1)
		if _entry.has("x") and _entry.has("y"):
			# 固定定位: 先清空占地框(保留山/矿/城), 保证固定坐标必出
			var _want := Vector2i(maxi(0, int(_entry.get("x", 0))), maxi(0, int(_entry.get("y", 0))))
			if _want.x < width and _want.y < height:
				ClearCaveRect(CaveFootprintRect(_want, _key))
				if CaveSpotFits(_want, _key):
					_cell = _want
				else:
					_cell = FindCaveCellNear(_want, _key, CAVE_NEAR_RADIUS)
		else:
			# 随机定位: 从陆地格随机抽, 避开村庄和已占格
			for _attempt in range(CAVE_RANDOM_ATTEMPTS):
				if land.is_empty():
					break
				var _cand: Vector2i = land[rng.randi_range(0, land.size() - 1)]
				if CaveTouchesVillage(_cand, _key):
					continue
				if not CaveSpotFits(_cand, _key):
					continue
				_cell = _cand
				break
		if _cell.x < 0:
			continue
		# 建洞物件, 名字/外观/进入目标都按副本行
		var _objId := GEN.UniqueObjectId(objects, "cave")
		var _obj := {
			"id": _objId,
			"type": "cave",
			"x": _cell.x,
			"y": _cell.y,
			"variant": _variant,
			"caveId": _caveId,
			"name": str(_row.get("name", "洞")),
			"block": true,
		}
		objects.append(_obj)
		occupied[_cell] = _objId
		GEN.ReserveShapeCells(reservedBlocked, reservedWalk, _cell, _key, _objId, interactShapes)
		_placed += 1
		PlaceCaveNpc(_entry, _obj, _cell, _npcs)
	Status = "落洞 %d 处" % _placed


# 读副本表并缓存
func LoadCaveRows() -> Array:
	if caveRowsLoaded:
		return caveRows
	caveRowsLoaded = true
	caveRows = INTERACT_SHAPES.LoadCaveRows()
	return caveRows


# 副本行的身份键: tag 优先, 空时依次退回 name 和 id, 与随机地图面板一致
static func CaveRowKey(row: Dictionary) -> String:
	var _key := str(row.get("tag", "")).strip_edges()
	if _key.is_empty():
		_key = str(row.get("name", "")).strip_edges()
	if _key.is_empty():
		_key = str(row.get("id", "")).strip_edges()
	return _key


# 按编号在副本表里查行
func CaveRowOf(rows: Array, caveId: String) -> Dictionary:
	for _raw in rows:
		if not (_raw is Dictionary):
			continue
		# 当前副本行
		var _row: Dictionary = _raw
		if CaveRowKey(_row) == caveId or str(_row.get("variant", "")).strip_edges() == caveId:
			return _row
	return {}


# 洞的障碍偏移: 画布红格优先, 没画红格至少锚点封格
func CaveBlockedOffsets(key: String) -> Array:
	var _blocked: Array = INTERACT_SHAPES.BlockedOf(INTERACT_SHAPES.ShapeOf(interactShapes, key))
	if _blocked.is_empty():
		_blocked = [Vector2i.ZERO]
	return _blocked


# 判断洞能否落在指定格: 界内, 非水/岩/熔岩, 不压已占格/预约格/山石立绘
func CaveSpotFits(cell: Vector2i, key: String) -> bool:
	if cell.x < 1 or cell.y < 1 or cell.x >= width - 1 or cell.y >= height - 1:
		return false
	# 锚点格地形
	var _anchorTerrain := int(tiles[cell.y][cell.x])
	if _anchorTerrain == ADVENTURE_MODEL_DEFINE.WATER or _anchorTerrain == ADVENTURE_MODEL_DEFINE.ROCK \
			or _anchorTerrain == ADVENTURE_MODEL_DEFINE.LAVA:
		return false
	if occupied.has(cell) or reservedBlocked.has(cell) or reservedWalk.has(cell):
		return false
	# 障碍格逐个检查界内与水/熔岩
	for _rawOff in CaveBlockedOffsets(key):
		var _at: Vector2i = cell + (_rawOff as Vector2i)
		if not WORLD_LOGIC.InBounds(_at, width, height):
			return false
		var _terrain := int(tiles[_at.y][_at.x])
		if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.LAVA:
			return false
	# 通道和交互点格也必须是可用陆地
	var _shape := INTERACT_SHAPES.ShapeOf(interactShapes, key)
	for _rawOff in WalkOffsets(_shape):
		var _at: Vector2i = cell + (_rawOff as Vector2i)
		if not WORLD_LOGIC.InBounds(_at, width, height):
			return false
		var _terrain := int(tiles[_at.y][_at.x])
		if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.ROCK \
				or _terrain == ADVENTURE_MODEL_DEFINE.LAVA:
			return false
	return GEN.ShapeFits(tiles, width, height, occupied, reservedBlocked, reservedWalk,
		cell, key, interactShapes, true)


# 洞的整块占格是否碰到村庄禁区
func CaveTouchesVillage(cell: Vector2i, key: String) -> bool:
	if villageBlocked.has(cell):
		return true
	for _rawOff in CaveBlockedOffsets(key):
		if villageBlocked.has(cell + (_rawOff as Vector2i)):
			return true
	var _shape := INTERACT_SHAPES.ShapeOf(interactShapes, key)
	for _rawOff in WalkOffsets(_shape):
		if villageBlocked.has(cell + (_rawOff as Vector2i)):
			return true
	return false


# 算洞的占地包围矩形(锚点+障碍格+通道/交互点格), 夹在地图范围内
func CaveFootprintRect(cell: Vector2i, key: String) -> Rect2i:
	var _minCell := cell
	var _maxCell := cell
	var _offsets: Array = CaveBlockedOffsets(key).duplicate()
	for _raw in WalkOffsets(INTERACT_SHAPES.ShapeOf(interactShapes, key)):
		if not _offsets.has(_raw):
			_offsets.append(_raw)
	for _rawOff in _offsets:
		var _off: Vector2i = _rawOff
		_minCell.x = mini(_minCell.x, cell.x + _off.x)
		_minCell.y = mini(_minCell.y, cell.y + _off.y)
		_maxCell.x = maxi(_maxCell.x, cell.x + _off.x)
		_maxCell.y = maxi(_maxCell.y, cell.y + _off.y)
	var _from := Vector2i(maxi(_minCell.x, 0), maxi(_minCell.y, 0))
	var _to := Vector2i(mini(_maxCell.x, width - 1), mini(_maxCell.y, height - 1))
	return Rect2i(_from, Vector2i(maxi(_to.x - _from.x + 1, 0), maxi(_to.y - _from.y + 1, 0)))


# 固定定位先清占地框: 地面改草地, 清可移除物件与占用/预约, 保留山/矿/城
func ClearCaveRect(rect: Rect2i) -> void:
	if rect.size.x <= 0 or rect.size.y <= 0:
		return
	var _keep: Array = []
	for _raw in objects:
		if not (_raw is Dictionary):
			_keep.append(_raw)
			continue
		# 当前物件字典
		var _obj: Dictionary = _raw
		var _objType := str(_obj.get("type", ""))
		if _objType == "mountain" or _objType == "mine" or _objType == "town" \
				or GEN.GROUP_LAYOUT.IsObjInFixedLayout(_obj, groups):
			_keep.append(_obj)
			continue
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if rect.has_point(_cell):
			continue
		_keep.append(_obj)
	objects = _keep
	for _y in range(rect.position.y, rect.end.y):
		for _x in range(rect.position.x, rect.end.x):
			tiles[_y][_x] = ADVENTURE_MODEL_DEFINE.GRASS
			var _clearCell := Vector2i(_x, _y)
			occupied.erase(_clearCell)
			reservedBlocked.erase(_clearCell)
			reservedWalk.erase(_clearCell)


# 从中心逐圈向外找最近能落洞的格
func FindCaveCellNear(center: Vector2i, key: String, maxRing: int) -> Vector2i:
	for _ring in range(1, maxRing + 1):
		for _dy in range(-_ring, _ring + 1):
			for _dx in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _cand := center + Vector2i(_dx, _dy)
				if CaveSpotFits(_cand, key):
					return _cand
	return Vector2i(-1, -1)


# 落洞的附加NPC: 定位按相对洞的 npcX/npcY, 不定位贴洞找最近空位
func PlaceCaveNpc(entry: Dictionary, caveObj: Dictionary, caveCell: Vector2i, npcs: Array) -> void:
	var _npcId := str(entry.get("npc", "")).strip_edges()
	if _npcId.is_empty():
		return
	var _row := GEN.NpcOf(npcs, _npcId)
	if _row.is_empty():
		return
	var _cell := Vector2i(-1, -1)
	if entry.has("npcX") and entry.has("npcY"):
		var _want := caveCell + Vector2i(maxi(0, int(entry.get("npcX", 0))), maxi(0, int(entry.get("npcY", 0))))
		if CaveNpcCellOk(_want):
			_cell = _want
	if _cell.x < 0:
		_cell = FindCaveNpcCell(caveCell)
	if _cell.x < 0:
		return
	var _npcObj := {
		"id": GEN.UniqueObjectId(objects, "npc"),
		"type": "npc",
		"x": _cell.x,
		"y": _cell.y,
		"variant": ConstDefine.IdText(_row.get("id", _npcId)),
		"name": str(_row.get("name", "人物")),
		"portrait": str(_row.get("portrait", "")),
		"caveId": str(caveObj.get("caveId", "")),
	}
	objects.append(_npcObj)
	occupied[_cell] = _npcObj["id"]


# 判断附加NPC能否落在指定格
func CaveNpcCellOk(cell: Vector2i) -> bool:
	return GEN.GroupCellOk(tiles, width, height, occupied, reservedBlocked, reservedWalk,
		interactShapes, cell, "", false)


# 从洞锚点向外逐圈找附加NPC空位
func FindCaveNpcCell(caveCell: Vector2i) -> Vector2i:
	for _ring in range(1, CAVE_NPC_RADIUS + 1):
		for _dy in range(-_ring, _ring + 1):
			for _dx in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _cand := caveCell + Vector2i(_dx, _dy)
				if CaveNpcCellOk(_cand):
					return _cand
	return Vector2i(-1, -1)


# 出生点保底挖掘点的搜索半径
const DIG_START_RADIUS := 18
# 出生点附近最少保底挖掘点数量
const DIG_START_MIN := 6
# 挖掘品级对应的固定颜色, 依次为白绿蓝紫橙红金
const DIG_QUALITY_COLORS := {
	1: "ffffff", 2: "4ade80", 3: "60a5fa", 4: "a78bfa",
	5: "fb923c", 6: "f87171", 7: "fbbf24",
}
# 挖掘埋点阶段, 类型与各等级产出都在数据编辑器配置
func StepDig() -> void:
	digCells.clear()
	if digConfig.is_empty() or zoneSeeds.is_empty():
		return
	# 读取挖掘等级表
	var _levelRows := DigLevelRows()
	if _levelRows.is_empty():
		return
	# 每区怪物等级取该区怪物等级中位数, 没有怪物的区用全图有怪区平均值, 再没有就按 1
	var _zoneLevels := ZoneMonsterLevels()
	if _zoneLevels.is_empty():
		_zoneLevels[0] = 1
	# 区域数量, 至少按 1 个处理
	var _zoneCount := maxi(zoneSeeds.size(), 1)
	# 遍历每种配置的挖掘类型
	for _rawId in digConfig.keys():
		# 挖掘类型标识
		var _typeId := str(_rawId)
		# 该类型的原始配置值
		var _entry: Variant = digConfig[_rawId]
		if not (_entry is Dictionary):
			continue
		# 该类型的配置字典
		var _cfg: Dictionary = _entry
		# 投放模式, 默认按区域密度投放
		var _mode := str(_cfg.get("mode", "density"))
		# 配置的数量, 至少为 0
		var _amount := maxi(0, int(_cfg.get("count", 0)))
		if _amount <= 0:
			continue
		# 每个区先按怪物等级挑出该类型的一个等级行, 挑不到就不在这个区出
		var _zonePicks: Array = []
		# 逐区挑选匹配该区怪物等级的等级行
		for _zone in range(_zoneCount):
			# 该区匹配到的等级行, 空字典表示该区不出
			var _row := DigLevelFor(_levelRows, _typeId, int(_zoneLevels.get(_zone, 1)))
			if not _row.is_empty():
				_zonePicks.append({"zone": _zone, "row": _row, "level": int(_zoneLevels.get(_zone, 1))})
		if _zonePicks.is_empty():
			continue
		# 本次要投放的总数, 固定模式按配置数, 密度模式按每区数量乘可用区数
		var _total := _amount if _mode == "fixed" else _amount * _zonePicks.size()
		if _total <= 0:
			continue
		# 已成功落下的挖掘点数
		var _placed := 0
		# 固定模式的轮转游标
		var _pickCursor := 0
		# 每个点最多尝试 20 次寻找合法落点
		for _attempt in range(_total * 20):
			if _placed >= _total:
				break
			# 本次选中的区域与等级行
			var _pick: Dictionary
			if _mode == "fixed":
				_pick = _zonePicks[_pickCursor % _zonePicks.size()]
			else:
				_pick = _zonePicks[rng.randi_range(0, _zonePicks.size() - 1)]
			# 选中区域的等级行
			var _levelRow: Dictionary = _pick["row"]
			# 在选中区域内随机取一个候选格
			var _cell := GEN.RandomZoneCell(zoneOf, int(_pick["zone"]), zoneSeeds, rng,
				occupied, zoneBuckets, zoneCellPos)
			if _cell.x < 0 or not DigSpotOk(_cell):
				continue
			# 写入挖掘点数据并占用该格
			digCells[_cell] = DigEntry(_levelRow, int(_pick["level"]))
			occupied[_cell] = "dig_%d" % _placed
			_placed += 1
			_pickCursor += 1
		if _mode == "density":
			SeedDigNearStart(_levelRows)
	Status = "布置挖掘点 %d" % digCells.size()


# 出生点保底, 出生点附近一定范围内也要有货, 否则大图按区摊开密度后开局周围看不到, 透视符等于白用
func SeedDigNearStart(levelRows: Array) -> void:
	if starts.is_empty() or levelRows.is_empty():
		return
	# 玩家出生点坐标
	var _hero := Vector2i(-1, -1)
	# 取第一个起点记录
	var _firstStart: Dictionary = starts[0] if starts[0] is Dictionary else {}
	# 起点里的英雄信息
	var _rawHero: Variant = _firstStart.get("hero", {})
	if _rawHero is Dictionary:
		_hero = Vector2i(int((_rawHero as Dictionary).get("x", -1)), int((_rawHero as Dictionary).get("y", -1)))
	if _hero.x < 0:
		return
	# 出生点附近已有挖掘点数量
	var _near := 0
	# 统计保底半径内的挖掘点
	for _rawCell in digCells.keys():
		# 当前已有挖掘点坐标
		var _c: Vector2i = _rawCell
		if absi(_c.x - _hero.x) <= DIG_START_RADIUS and absi(_c.y - _hero.y) <= DIG_START_RADIUS:
			_near += 1
	if _near >= DIG_START_MIN:
		return
	# 各区怪物等级中位数
	var _levels := ZoneMonsterLevels()
	# 出生点所在区的怪物等级
	var _heroLevel := int(_levels.get(int(zoneOf.get(_hero, 0)), 1))
	# 遍历各挖掘类型补保底点
	for _rawId in digConfig.keys():
		# 挖掘类型标识
		var _typeId := str(_rawId)
		# 匹配出生点等级的等级行
		var _levelRow := DigLevelFor(levelRows, _typeId, _heroLevel)
		if _levelRow.is_empty():
			continue
		# 本类型已补的保底点数量
		var _placed := 0
		# 最多尝试 400 次放置保底点
		for _attempt in range(400):
			if _near >= DIG_START_MIN:
				return
			# 在保底半径内随机偏移
			var _offset := Vector2i(rng.randi_range(-DIG_START_RADIUS, DIG_START_RADIUS),
				rng.randi_range(-DIG_START_RADIUS, DIG_START_RADIUS))
			# 候选格坐标
			var _cell := _hero + _offset
			if not zoneOf.has(_cell) or not DigSpotOk(_cell):
				continue
			digCells[_cell] = DigEntry(_levelRow, _heroLevel)
			occupied[_cell] = "digStart_%d" % _placed
			_placed += 1
			_near += 1


# 读取挖掘等级表, 每行描述某类型在某等级段的产出
func DigLevelRows() -> Array:
	# 挖掘等级表路径
	var _path := "res://Assets/Config/data/digLevels.json"
	if not FileAccess.file_exists(_path):
		return []
	# 解析出的 JSON 数据
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
	return _parsed if _parsed is Array else []


# 把挖掘类型键统一成名称, 数字行号会查类型表换成该行名称
func DigTypeKey(raw: String) -> String:
	# 去掉首尾空白后的类型键
	var _text := raw.strip_edges()
	if _text.is_empty():
		return ""
	if not _text.is_valid_int() and not _text.is_valid_float():
		return _text
	# 数字键转成的目标编号
	var _wantedId := int(float(_text))
	# 在类型表里找编号匹配的行
	for _rawRow in DigTypeRows():
		if not (_rawRow is Dictionary):
			continue
		# 当前类型行
		var _row: Dictionary = _rawRow
		# 类型行编号
		var _rowId := str(_row.get("id", "")).strip_edges()
		if _rowId.is_empty() or not (_rowId.is_valid_int() or _rowId.is_valid_float()):
			continue
		if int(float(_rowId)) == _wantedId:
			# 类型显示名, 优先返回
			var _nameText := str(_row.get("name", "")).strip_edges()
			if not _nameText.is_empty():
				return _nameText
			# 类型标签, 没有名字时用它
			var _tagText := str(_row.get("tag", "")).strip_edges()
			return _tagText
	return _text


# 读取并缓存挖掘类型表
func DigTypeRows() -> Array:
	if digTypesLoaded:
		return digTypes
	digTypesLoaded = true
	# 挖掘类型表路径
	var _path := "res://Assets/Config/data/digTypes.json"
	if FileAccess.file_exists(_path):
		# 解析出的 JSON 数据
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if _parsed is Array:
			digTypes = _parsed
	return digTypes


# 按挖掘类型和区域等级挑一行匹配的等级产出
func DigLevelFor(rows: Array, typeId: String, level: int) -> Dictionary:
	# 统一格式后的目标类型键
	var _wanted := DigTypeKey(typeId)
	# 遍历等级表找匹配项
	for _raw in rows:
		if not (_raw is Dictionary):
			continue
		# 当前等级行
		var _row: Dictionary = _raw
		if DigTypeKey(str(_row.get("type", ""))) != _wanted:
			continue
		# 该行覆盖的最低等级
		var _low := maxi(1, int(_row.get("levelMin", 1)))
		# 该行覆盖的最高等级
		var _high := maxi(_low, int(_row.get("levelMax", 99)))
		if level >= _low and level <= _high:
			return _row
	return {}


# 按等级行生成一个挖掘点的运行时数据
func DigEntry(levelRow: Dictionary, level: int) -> Dictionary:
	# 掉落数量下限
	var _countMin := maxi(1, int(levelRow.get("lootCountMin", 1)))
	# 掉落数量上限
	var _countMax := maxi(_countMin, int(levelRow.get("lootCountMax", _countMin)))
	# 品级, 夹在 1 到 7 之间
	var _quality := clampi(int(levelRow.get("quality", 1)), 1, 7)
	return {
		# 挖掘物类型与品级
		"type": str(levelRow.get("type", "")),
		"quality": _quality,
		"level": level,
		"hits": maxi(1, int(levelRow.get("hits", 1))),
		"loot": str(levelRow.get("loot", "")),
		"lootCount": rng.randi_range(_countMin, _countMax),
		# 产出模式与掉落表
		"outputMode": str(levelRow.get("outputMode", "fixed")),
		"outputs": (levelRow.get("outputs", []) as Array).duplicate(true) if levelRow.get("outputs", []) is Array else [],
		"respawnDays": maxi(0, int(levelRow.get("respawnDays", 0))),
		"glowColor": str(DIG_QUALITY_COLORS.get(_quality, "ffffff")),
	}


# 统计每个区的怪物等级中位数, 没怪物的区用全图有怪区的平均值兜底
func ZoneMonsterLevels() -> Dictionary:
	# 区域到该区怪物等级列表的池子
	var _pools: Dictionary = {}
	# 遍历全部已生成物件
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		# 当前物件字典
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "monster":
			continue
		# 怪物所属区域编号, 缺失或负数时跳过
		var _zone := int(_obj.get("zone", -1))
		if _zone < 0:
			continue
		# 该区已收集的怪物等级列表
		var _levels: Array = _pools.get(_zone, [])
		_levels.append(maxi(1, int(_obj.get("level", 1))))
		_pools[_zone] = _levels
	# 区域到区等级的结果表
	var _result: Dictionary = {}
	# 全图怪物等级总和, 用于算平均值
	var _sum := 0
	# 全图怪物总数
	var _count := 0
	# 逐区取中位数
	for _zone in _pools.keys():
		# 该区怪物等级列表
		var _levels: Array = _pools[_zone]
		_levels.sort()
		@warning_ignore("integer_division")
		_result[_zone] = int(_levels[_levels.size() / 2])
		# 累加全图等级与数量
		for _level in _levels:
			_sum += int(_level)
			_count += 1
	if _count > 0:
		# 全图有怪区的平均等级, 至少为 1
		var _average := maxi(1, int(round(float(_sum) / float(_count))))
		# 给没有怪物的区补上平均等级
		for _zone in range(zoneSeeds.size()):
			if not _result.has(_zone):
				_result[_zone] = _average
	return _result


# 判断挖掘点落点是否可用, 需为可走空地且不压预约格/村内/山石立绘/森林树格
func DigSpotOk(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.y >= tiles.size():
		return false
	# 目标格所在的地形行
	var _row: Array = tiles[cell.y]
	# 列坐标越界直接判不可用
	if cell.x >= _row.size():
		return false
	if not GEN.Walkable(int(_row[cell.x])):
		return false
	if occupied.has(cell) or reservedBlocked.has(cell) or monsterArtBlocked.has(cell):
		return false
	if villageBlocked.has(cell):
		return false
	return WORLD_LOGIC.ForestTreeHashOf(int(_row[cell.x]), cell) < 0


# 统计地形数量并组装最终地图字典
func StepCounts() -> void:
	ClearInteractPassages()
	# 各编号地形格数, 下标对应地形编号
	var _counts := [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
	# 按行遍历整张地图
	for _y in range(height):
		# 按列遍历当前行
		for _x in range(width):
			_counts[int(tiles[_y][_x])] += 1
	# 导出的区域中心列表
	var _zoneRows: Array = []
	# 逐区写入编号与中心坐标
	for _i in range(zoneSeeds.size()):
		_zoneRows.append({"id": _i, "x": zoneSeeds[_i].x, "y": zoneSeeds[_i].y})
	# 组装最终地图字典, 导出地形/物件/区域/挖掘点和起点
	Map = {
		"version": 1,
		"id": "",
		"name": "随机地图 %d" % seed,
		"seed": seed,
		"width": width,
		"height": height,
		"players": players,
		# 区域列表与地图基础参数
		"zones": _zoneRows,
		"tiles": tiles,
		"objects": objects,
		# 只存有货格, 空格不写, 挖空与刷新状态运行时另存快照
		"digCells": DigCellRows(),
		"starts": starts,
		"counts": _counts,
		# 记录本局生成参数, 便于复现同一张图
		"options": {
			# 各类地形比例与海面参数
			"water": float(options.get("water", 0.12)),
			"rock": float(options.get("rock", 0.08)),
			"forest": float(options.get("forest", 0.16)),
			"sea": float(options.get("sea", 0.0)),
			# 区域规模与矿洞参数
			"zoneLandCells": zoneLandCells,
			"minePerZone": mineBase,
			"mineSpacing": mineSpacing,
		},
	}
	NextPhase()


# 收尾阶段, 标记地图生成完成
func StepFinish() -> void:
	Status = "地图生成完成"
	PhaseProgress(1.0)
	Done = true


# 导出有挖掘物的格子列表, 空格不写出, 按坐标从上到下从左到右排序
func DigCellRows() -> Array:
	# 导出的挖掘格行列表
	var _rows: Array = []
	# 所有有挖掘物的格子坐标
	var _cells: Array = digCells.keys()
	_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x))
	# 逐格复制数据并补上坐标
	for _raw in _cells:
		# 当前挖掘格坐标
		var _cell: Vector2i = _raw
		# 该格的挖掘物配置
		var _entry: Dictionary = digCells[_cell]
		# 深拷贝一份行数据, 避免改动原字典
		var _row := _entry.duplicate(true)
		_row["x"] = _cell.x
		_row["y"] = _cell.y
		_rows.append(_row)
	return _rows


# 汇报当前阶段进度, 按阶段权重累加到总进度
func PhaseProgress(fraction: float) -> void:
	# 当前阶段已完成部分应得的进度值
	var _want := float(WEIGHTS[mini(phase, WEIGHTS.size() - 1)]) * clampf(fraction, 0.0, 1.0)
	if _want > phaseCredit:
		progressDone += _want - phaseCredit
		phaseCredit = _want
		Progress = clampf(progressDone / maxf(progressTotal, 1.0), 0.0, 1.0)


# 结束当前阶段并推进到下一阶段
func NextPhase() -> void:
	PhaseProgress(1.0)
	phaseCredit = 0.0
	phase += 1
	if phase > P_FINISH:
		Done = true
		Progress = 1.0


# 直接把阶段推进到指定阶段
func SkipTo(targetPhase: int) -> void:
	while self.phase < targetPhase:
		NextPhase()
