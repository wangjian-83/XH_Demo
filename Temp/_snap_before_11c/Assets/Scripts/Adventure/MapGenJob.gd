@tool
class_name AdventureMapJob
extends RefCounted

## 地图生成的分步任务：调用方每帧 step() 几次，就能一边生成一边刷新读条。
## AdventureMapGenerator.Generate() 只是把同一个任务一口气跑完，同种子结果完全一致。

# 常量: 生成 .
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
@warning_ignore("shadowed_global_identifier")
# 常量: 冒险模型定义 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
# 常量: 交互shapes .
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
@warning_ignore("shadowed_global_identifier")
# 常量: 世界逻辑 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 常量: enemies路径 .
const ENEMIES_PATH := "res://Assets/Config/data/enemies.json"
# 常量: 英雄路径 .
const HEROES_PATH := "res://Assets/Config/data/heroes.json"
# 常量: chests路径 .
const CHESTS_PATH := "res://Assets/Config/data/chests.json"

# 常量: pterrain .
const P_TERRAIN := 0
# 常量: p海setup .
const P_SEA_SETUP := 1
# 常量: p海rows .
const P_SEA_ROWS := 2
# 常量: p海sort .
const P_SEA_SORT := 3
# 常量: p海apply .
const P_SEA_APPLY := 4
# 常量: psink .
const P_SINK := 5
# 常量: pmountains .
const P_MOUNTAINS := 6
# 常量: plakes .
const P_LAKES := 7
# 常量: pconnect .
const P_CONNECT := 8
# 常量: pcomponent .
const P_COMPONENT := 9
# 常量: p陆地set .
const P_LAND_SET := 10
# 常量: pseeds .
const P_SEEDS := 11
# 常量: p区域地图 .
const P_ZONE_MAP := 12
# 常量: pplayer区域 .
const P_PLAYER_ZONE := 13
# 常量: pplayertowns .
const P_PLAYER_TOWNS := 14
# 常量: p中立town .
const P_NEUTRAL_TOWN := 15
# 常量: pfallbacktowns .
const P_FALLBACK_TOWNS := 16
# 常量: pkinds .
const P_KINDS := 17
# 常量: proads .
const P_ROADS := 18
# 常量: ptownpaths .
const P_TOWN_PATHS := 19
# 常量: pcorridors .
const P_CORRIDORS := 20
# 常量: ppockets .
const P_POCKETS := 21
# 常量: pmines .
const P_MINES := 22
# 常量: pprops .
const P_PROPS := 23
# 常量: villagemargin .
const VILLAGE_MARGIN := 3
# 常量: pmonsters .
const P_MONSTERS := 24
# 常量: p组 .
const P_GROUPS := 25
# 常量: p挖掘 .
const P_DIG := 26
# 常量: pcounts .
const P_COUNTS := 27
# 常量: pfinish .
const P_FINISH := 28
# 常量: connect最大passes .
const CONNECT_MAX_PASSES := 48

# 常量: fast最小格 .
const FAST_MIN_CELLS := 256 * 256
# 常量: minedoorclearrows .
const MINE_DOOR_CLEAR_ROWS := 4
# 常量: minedoorclearaxis .
const MINE_DOOR_CLEAR_AXIS := 3
# 常量: 区域chunk .
const ZONE_CHUNK := 8192
# 常量: erasechunk .
const ERASE_CHUNK := 65536
# 常量: fieldrows .
const FIELD_ROWS := 64
# 常量: fieldbfschunk .
const FIELD_BFS_CHUNK := 32768
# 常量: seedschunk .
const SEEDS_CHUNK := 32768
# 常量: pocket标签格 .
const POCKET_LABEL_CELLS := 8192
# 常量: pocket填充格 .
const POCKET_FILL_CELLS := 8192
# 常量: corridorscanrows .
const CORRIDOR_SCAN_ROWS := 16
# 常量: corridorbfs格 .
const CORRIDOR_BFS_CELLS := 4096
# 常量: corridor物件 .
const CORRIDOR_OBJECTS := 512
# 常量: mountainwalksteps .
const MOUNTAIN_WALK_STEPS := 128
# 常量: mountainrockchunk .
const MOUNTAIN_ROCK_CHUNK := 16
# 常量: mountainclusterchunk .
const MOUNTAIN_CLUSTER_CHUNK := 4
# 常量: passage标签格 .
const PASSAGE_LABEL_CELLS := 8192
# 常量: passagebfs格 .
const PASSAGE_BFS_CELLS := 8192
# 常量: passagecarvechunk .
const PASSAGE_CARVE_CHUNK := 256
# 常量: passage物件chunk .
const PASSAGE_OBJECTS_CHUNK := 512
# 常量: connectbfs格 .
const CONNECT_BFS_CELLS := 8192
# 常量: laketrychunk .
const LAKE_TRY_CHUNK := 2
# 常量: lake网格rows .
const LAKE_GRID_ROWS := 16
# 常量: lakefilter物件 .
const LAKE_FILTER_OBJECTS := 512
# 常量: sink标签格 .
const SINK_LABEL_CELLS := 8192
# 常量: sink填充格 .
const SINK_FILL_CELLS := 8192
# 常量: sinkrock格 .
const SINK_ROCK_CELLS := 4096
# 常量: component标签格 .
const COMPONENT_LABEL_CELLS := 8192
# 常量: 陆地setchunk .
const LAND_SET_CHUNK := 16384
# 常量: terrainrowchunk .
const TERRAIN_ROW_CHUNK := 64
# 常量: coastrowchunk .
const COAST_ROW_CHUNK := 64
# 常量: rockbandchunk .
const ROCK_BAND_CHUNK := 16
# 常量: forestbandchunk .
const FOREST_BAND_CHUNK := 8
# 常量: dirtpatchchunk .
const DIRT_PATCH_CHUNK := 16
# 常量: roadsrowchunk .
const ROADS_ROW_CHUNK := 32
# 常量: roads物件chunk .
const ROADS_OBJECT_CHUNK := 512
# 常量: player区域waterrows .
const PLAYER_ZONE_WATER_ROWS := 64

# 每个阶段的相对耗时权重，只用于读条比例，不影响生成结果 .
const WEIGHTS := [
	10.0, 5.0, 540.0, 15.0, 15.0, 60.0, 65.0, 90.0, 350.0, 50.0,
	10.0, 15.0, 40.0, 45.0, 10.0, 5.0, 5.0, 260.0, 20.0, 20.0,
	20.0, 20.0, 15.0, 15.0, 10.0, 6.0, 5.0,
]

# 地图 .
var Map: Dictionary = {}
# done .
var Done := false
# 进度 .
var Progress := 0.0
# 状态 .
var Status := "生成地形"

# 选项 .
var options: Dictionary
# width .
var width := 32
# height .
var height := 32
# poiscale .
var poiScale := 1
# contentmode .
var contentMode := "random"
# fixedmonsters .
var fixedMonsters: Array = []
# 随机怪的密度倍率,1 为原公式，0 不出随机怪 .
var monsterDensity := 1.0
# 允许怪清单（部分随机档）,随机补足的怪只从这里挑 .
var monsterRoster: Array = []
# 模板级默认刷新频率（天）,0 = 不补 .
var monsterRespawnDays := 0
# 动态等级基准,>0 时（运行时按所有上阵角色最高等级传入）所有怪等级 = 基准 ±2 .
var dynamicLevelBase := 0
# 动态等级浮动值,等级 = 基准 ± 该值（默认 2） .
var dynamicLevelSpread := 2
# 模板级怪物等级区间（关闭动态等级时生效）,非 0 时覆盖各行的静态区间 .
var monsterLevelMin := 0
# 怪物等级最大 .
var monsterLevelMax := 0
# 单区公式怪基数（只/区）,每区数量 = 基数 × 区缩放 × 总量倍率 .
var monsterBase := 2
# 怪物art受阻 .
var monsterArtBlocked: Dictionary = {}
# 挖掘config .
var digConfig: Dictionary = {}
# 挖掘types .
var digTypes: Array = []
# 挖掘types已装载 .
var digTypesLoaded := false
# 挖掘格 .
var digCells: Dictionary = {}
# 村庄包围区（城镇建筑群 + 组村庄）,自动刷怪一律不落这里（2026-11-15 定案） .
var villageBlocked: Dictionary = {}
# 组 .
var groups: Array = []
# enemypool .
var enemyPool: Array = []
# enemypool已装载 .
var enemyPoolLoaded := false
# 选人table .
var characterTable: Array = []
# 选人table已装载 .
var characterTableLoaded := false
# 宝箱,表行 + 模板「宝箱」交互行展开的放置队列 .
var chestRows: Array = []
# chestrows已装载 .
var chestRowsLoaded := false
# chestqueue .
var chestQueue: Array = []
# templatechestconfigured .
var templateChestConfigured := false
# 队伍rows .
var teamRows: Array = []
# 队伍rows已装载 .
var teamRowsLoaded := false
# 玩家 .
var players := 2
# 区域目标 .
var zoneTarget := 0
# 一格区管多少格陆地,区数 = 陆地格数 ÷ 这个数（向上取整到最少 2 个），不设上限 .
var zoneLandCells := GEN.ZONE_LAND_CELLS_DEFAULT
# 种子 .
var seed := 1
# rng .
var rng := RandomNumberGenerator.new()
# tiles .
var tiles: Array = []
# 海ratio .
var seaRatio := 0.0
# 山物件 .
var mountainObjects: Array = []
# rockcover .
var rockCover: Dictionary = {}
# 陆地 .
var land: Array = []
# 陆地set .
var landSet: Dictionary = {}
# 区域种子 .
var zoneSeeds: Array = []
# 区域的 .
var zoneOf: Dictionary = {}
# 物件 .
var objects: Array = []
# occupied .
var occupied: Dictionary = {}
# 编辑器画出的障碍格,不刷任何东西（这是物件本体） .
var reservedBlocked: Dictionary = {}
# 编辑器画出的可走格,只挡会封路的物件，花草/资源/宝箱这类不挡路的可以留 .
var reservedWalk: Dictionary = {}
# 交互shapes .
var interactShapes: Dictionary = {}
# shapesreserved .
var shapesReserved := false
# 起点 .
var starts: Array = []
# playerowners .
var playerOwners: Array = []
# playerzones .
var playerZones: Array = []

# 相位 .
var phase := P_TERRAIN
# 相位credit .
var phaseCredit := 0.0
# progressdone .
var progressDone := 0.0
# 进度总数 .
var progressTotal := 0.0

# 海total .
var seaTotal := 0
# 海target格 .
var seaTargetCells := 0
# 海islands .
var seaIslands := 0
# 海centers .
var seaCenters: Array = []
# 海spans .
var seaSpans: Array = []
# 海ca .
var seaCa := 1.0
# 海sa .
var seaSa := 0.0
# 海stretch .
var seaStretch := Vector2.ONE
# 海噪声 .
var seaNoise := 0
# 海row .
var seaRow := 0
# 海heights .
var seaHeights := PackedFloat64Array()
# 海tab .
var seaTab: Array = []
# 海tab最小x .
var seaTabMinX := PackedInt32Array()
# 海tab最小y .
var seaTabMinY := PackedInt32Array()
# 海tabspany .
var seaTabSpanY := PackedInt32Array()
# 海xidx .
var seaXIdx: Array = []
# 海xu .
var seaXU: Array = []
# 海yidx .
var seaYIdx: Array = []
# 海yv .
var seaYV: Array = []
# 海threshold .
var seaThreshold := 0.0

# connectpasses .
var connectPasses := 0

# 索引 .
var index := 0
# kind .
var kind := 0
# 区域 .
var zone := 0
# 水格 .
var waterCells: Array = []
# minesetupdone .
var mineSetupDone := false
# minemountains .
var mineMountains: Dictionary = {}
# minespots .
var mineSpots: Dictionary = {}
# mineterrainids .
var mineTerrainIds: Dictionary = {}
# mineplaced .
var minePlaced: Array = []
# minechains .
var mineChains: Dictionary = {}
# 矿每区域 .
var minePerZone := 1
# 每区矿洞座数（面板"每区矿数"，不乘区缩放）与矿洞最小间距（面板"矿洞间距"） .
var mineBase := GEN.MINE_PER_ZONE_DEFAULT
# 矿间距 .
var mineSpacing := GEN.MINE_SPACING_DEFAULT

# fast .
var fast := false
# 区域buckets .
var zoneBuckets: Dictionary = {}
# 区域格位置 .
var zoneCellPos: Dictionary = {}
# 区域stage .
var zoneStage := 0
# 区域cursor .
var zoneCursor := 0
# 区域ids .
var zoneIds := PackedInt32Array()
# 区域keys .
var zoneKeys: Array = []
# 区域格按区域 .
var zoneCellsByZone: Dictionary = {}
# 区域bucket位置 .
var zoneBucketPos: Dictionary = {}
# 区域bucketsstarted .
var zoneBucketsStarted := false
# componentstage .
var componentStage := 0
# 陆地setindex .
var landSetIndex := 0
# seedsstage .
var seedsStage := 0
# 种子陆地 .
var seedLand: Array = []
# wfdist .
var wfDist := PackedInt32Array()
# wfqueue .
var wfQueue := PackedInt32Array()
# wfhead .
var wfHead := 0
# wftail .
var wfTail := 0
# wfrow .
var wfRow := 0

# terrainstage .
var terrainStage := 0
# terrainrow .
var terrainRow := 0
# rocktarget .
var rockTarget := 0
# rockpainted .
var rockPainted := 0
# rockguard .
var rockGuard := 0
# 森林目标 .
var forestTarget := 0
# forestpainted .
var forestPainted := 0
# forestguard .
var forestGuard := 0
# dirttotal .
var dirtTotal := 0
# dirtindex .
var dirtIndex := 0

# roadsstage .
var roadsStage := 0
# roads网格 .
var roadsGrid: AStarGrid2D = null
# roadsrow .
var roadsRow := 0
# roadsobjindex .
var roadsObjIndex := 0
# roadsanchors .
var roadsAnchors: Array = []
# roadslinked .
var roadsLinked: Dictionary = {}

# pzstage .
var pzStage := 0
# pzusefield .
var pzUseField := false
# pzrow .
var pzRow := 0
# pzindex .
var pzIndex := 0
# pzbest .
var pzBest := 0
# pzbestscore .
var pzBestScore := -1
# pzbestwater .
var pzBestWater := 1e18
# pzbest中心 .
var pzBestCenter := 1e18

# pocketsstage .
var pocketsStage := 0
# pocketsstarted .
var pocketsStarted := false
# lab标签 .
var labLabel := PackedInt32Array()
# lab组 .
var labGroups: Array = []
# labqueue .
var labQueue := PackedInt32Array()
# labhead .
var labHead := 0
# labtail .
var labTail := 0
# labscan .
var labScan := 0
# lab激活 .
var labActive := false
# lab格 .
var labCells: Array = []
# labgid .
var labGid := -1
# labmain .
var labMain := 0
# lab组index .
var labGroupIndex := 0
# lab格index .
var labCellIndex := 0
# corcleared .
var corCleared: Dictionary = {}
# cory .
var corY := 0
# corkeys .
var corKeys: Array = []
# corkeyindex .
var corKeyIndex := 0
# corvisited .
var corVisited: Dictionary = {}
# cor组 .
var corGroup: Array = []
# corqueue .
var corQueue: Array = []
# corhead .
var corHead := 0
# cortouches陆地 .
var corTouchesLand := false
# corscandone .
var corScanDone := false
# corbfsdone .
var corBfsDone := false
# corobjindex .
var corObjIndex := 0
# corkept .
var corKept: Array = []
# cor激活 .
var corActive := false
# corstage .
var corStage := 0
# corsavedcleared .
var corSavedCleared: Dictionary = {}

# mtstage .
var mtStage := 0
# mtresult .
var mtResult: Array = []
# mtpainted .
var mtPainted: Dictionary = {}
# mtextent .
var mtExtent := 0.0
# mtwalkable .
var mtWalkable := 0
# mtchaincount .
var mtChainCount := 0
# mtchainindex .
var mtChainIndex := 0
# mtends .
var mtEnds: Array = []
# mtstack .
var mtStack: Array = []
# mtrocktotal .
var mtRockTotal := 0
# mtrockindex .
var mtRockIndex := 0
# mtclustertotal .
var mtClusterTotal := 0
# mtclusterindex .
var mtClusterIndex := 0
# mtclustersteps .
var mtClusterSteps := 0
# mtclustercursor .
var mtClusterCursor := Vector2i.ZERO
# mtcluster激活 .
var mtClusterActive := false
# mpstage .
var mpStage := 0
# mpmain .
var mpMain := 0
# mpdist .
var mpDist := PackedInt32Array()
# mpparent .
var mpParent := PackedInt32Array()
# mpfrontier .
var mpFrontier: Array = []
# mpnext .
var mpNext: Array = []
# mphead .
var mpHead := 0
# mppocket .
var mpPocket: Dictionary = {}
# mppocketkeys .
var mpPocketKeys: Array = []
# mpkeyindex .
var mpKeyIndex := 0
# mp格 .
var mpCell := Vector2i.ZERO
# mpguard .
var mpGuard := 0
# mp激活 .
var mpActive := false
# mpcleared .
var mpCleared: Dictionary = {}
# mpkept .
var mpKept: Array = []
# mpobjindex .
var mpObjIndex := 0

# connectstage .
var connectStage := 0
# cxmain .
var cxMain := 0
# cxabsorbed .
var cxAbsorbed: Dictionary = {}
# 架桥专用随机流,桥数随水域浮动，不能扰动主随机流（否则城镇/出生点会漂） .
var bridgeRng: RandomNumberGenerator = null
# cxdist .
var cxDist := PackedInt32Array()
# cxparent .
var cxParent := PackedInt32Array()
# cxfrontier .
var cxFrontier := PackedInt32Array()
# cxhead .
var cxHead := 0
# cxtail .
var cxTail := 0

# sinkstage .
var sinkStage := -1
# sinkvisited .
var sinkVisited := PackedByteArray()
# sinkqueue .
var sinkQueue := PackedInt32Array()
# sinkscan .
var sinkScan := 0
# sinkcluster .
var sinkCluster: Array = []
# sinkhead .
var sinkHead := 0
# sinktail .
var sinkTail := 0
# sinktouches .
var sinkTouches := false
# sink激活 .
var sinkActive := false
# sinksinkindex .
var sinkSinkIndex := 0
# sink组index .
var sinkGroupIndex := 0
# sink格index .
var sinkCellIndex := 0
# sinkmain .
var sinkMain := -1

# lakesstage .
var lakesStage := 0
# lktarget .
var lkTarget := 0
# lkchannelbudget .
var lkChannelBudget := 0
# lkpainted .
var lkPainted := 0
# lkmisses .
var lkMisses := 0
# lkcenters .
var lkCenters: Array = []
# lkfilterindex .
var lkFilterIndex := 0
# lkkept .
var lkKept: Array = []


# init .
func _init(options: Dictionary = {}) -> void:
	self.options = options.duplicate()
	width = maxi(16, int(self.options.get("width", 32)))
	height = maxi(16, int(self.options.get("height", 32)))
	poiScale = clampi(int(round(sqrt(float(width * height) / 4096.0))), 1, 4)
	players = clampi(int(self.options.get("players", 2)), 1, 2)
	zoneLandCells = maxi(1, int(self.options.get("zoneLandCells", GEN.ZONE_LAND_CELLS_DEFAULT)))
	seed = int(self.options.get("seed", 1))
	contentMode = str(self.options.get("contentMode", "random"))
	if contentMode != "partial" and contentMode != "fixed":
		contentMode = "random"
	fixedMonsters = self.options.get("fixedMonsters", [])
	if not (fixedMonsters is Array):
		fixedMonsters = []
	monsterDensity = clampf(float(self.options.get("monsterDensity", 1.0)), 0.0, 4.0)
	monsterRoster = NormalizeRoster(self.options.get("monsterRoster", []))
	monsterRespawnDays = maxi(0, int(self.options.get("monsterRespawnDays", 0)))
	dynamicLevelBase = maxi(0, int(self.options.get("dynamicLevelBase", 0)))
	dynamicLevelSpread = clampi(int(self.options.get("monsterDynamicSpread", 2)), 0, 20)
	monsterLevelMin = clampi(int(self.options.get("monsterLevelMin", 0)), 0, 65535)
	monsterLevelMax = clampi(int(self.options.get("monsterLevelMax", 0)), monsterLevelMin, 65535)
	monsterBase = maxi(0, int(self.options.get("monsterBase", 2)))
	# 矿洞：每区座数（0 = 不出矿）与最小间距（0 = 不限制）。旧地图缺键走常量默认。
	mineBase = maxi(0, int(self.options.get("minePerZone", GEN.MINE_PER_ZONE_DEFAULT)))
	mineSpacing = maxi(0, int(self.options.get("mineSpacing", GEN.MINE_SPACING_DEFAULT)))
	var _rawDig: Variant = self.options.get("dig", {})
	digConfig = _rawDig if _rawDig is Dictionary else {}
	groups = self.options.get("groups", [])
	if not (groups is Array):
		groups = []
	chestQueue = ExpandChestPlacements(self.options.get("chestPlacements", []))
	seaRatio = float(self.options.get("sea", 0.0))
	interactShapes = INTERACT_SHAPES.LoadShapes()
	# 场景物体表里手画过山石红格时，生成期的占地改读那几格（没画过仍是常量表）。
	GEN.SetManualMassFootprints(interactShapes)
	rng.seed = seed
	fast = width * height > FAST_MIN_CELLS
	for _weight in WEIGHTS:
		progressTotal += float(_weight)


# 推进一小段 .
func Step() -> void:
	if Done:
		return
	match phase:
		P_TERRAIN:
			StepTerrain()
		P_SEA_SETUP:
			StepSeaSetup()
		P_SEA_ROWS:
			StepSeaRows()
		P_SEA_SORT:
			StepSeaSort()
		P_SEA_APPLY:
			StepSeaApply()
		P_SINK:
			if fast:
				StepSinkFast()
			else:
				GEN.SinkIslands(tiles, width, height, false)
				NextPhase()
		P_MOUNTAINS:
			if fast:
				StepMountains()
			else:
				mountainObjects = GEN.CarveMountains(tiles, width, height, rng)
				NextPhase()
		P_LAKES:
			if fast:
				StepLakesFast()
			else:
				GEN.CarveLakes(tiles, width, height, rng, float(options.get("water", 0.12)))
				# 湖会把窄地峡切开，照原规则把 1~7 格小碎块沉回水面，免得湖里留一座孤岛再被石桥连上。
				GEN.SinkIslands(tiles, width, height, fast)
				# 湖把孤岩围死时岩石也会被沉成水，对应山体物件一起剔掉，不留立在水上的山；
				# 山的 3×3 里也不许有水——山立绘比一格宽，邻格被湖占了对着看还是泡在水里。
				# 石头立绘小，仍按"本格在 ROCK"一条管。
				var _kept: Array = []
				for _mountain in mountainObjects:
					if int(tiles[int(_mountain["y"])][int(_mountain["x"])]) != ADVENTURE_MODEL_DEFINE.ROCK:
						continue
					if str(_mountain.get("type", "")) == "mountain" and not GEN.DryRing(
							tiles, width, height, Vector2i(int(_mountain["x"]), int(_mountain["y"]))):
						continue
					_kept.append(_mountain)
				mountainObjects = _kept
				NextPhase()
		P_CONNECT:
			StepConnect()
		P_COMPONENT:
			StepComponent()
		P_LAND_SET:
			StepLandSet()
		P_SEEDS:
			StepSeeds()
		P_ZONE_MAP:
			StepZoneMap()
		P_PLAYER_ZONE:
			StepPlayerZone()
		P_PLAYER_TOWNS:
			StepPlayerTowns()
		P_NEUTRAL_TOWN:
			StepNeutralTown()
		P_FALLBACK_TOWNS:
			StepFallbackTowns()
		P_KINDS:
			StepKinds()
		P_ROADS:
			StepRoads()
		P_TOWN_PATHS:
			GEN.DrawTownPaths(tiles, width, height, objects)
			NextPhase()
		P_CORRIDORS:
			if fast:
				StepCorridorsFast()
			else:
				GEN.OpenRoadCorridors(tiles, width, height, objects)
				NextPhase()
		P_POCKETS:
			if fast:
				StepPocketsFast()
			else:
				GEN.FillDryPockets(tiles, width, height, fast)
				# 填坑会在走廊清理之后补山岩，再清一次，保证路边 2 格内不长山；
				# 清完再补一次坑，避免清出来的斜角碎块变成第二块可行走陆地。
				GEN.OpenRoadCorridors(tiles, width, height, objects)
				GEN.FillDryPockets(tiles, width, height, fast)
				NextPhase()
		P_MINES:
			StepMines()
		P_PROPS:
			# 矿洞替换掉的山已从 objects 退场，落景物前重算一遍山石 footprint。
			RebuildRockCover(false)
			GEN.CarveProps(tiles, land, objects, occupied, rng, poiScale, reservedBlocked, reservedWalk, interactShapes)
			GEN.CarveWaterRocks(tiles, width, height, objects, occupied, rng)
			GEN.ClearStartArea(tiles, width, height, starts, objects)
			NextPhase()
		P_MONSTERS:
			StepMonsters()
			NextPhase()
		P_GROUPS:
			StepGroups()
			NextPhase()
		P_DIG:
			StepDig()
			NextPhase()
		P_COUNTS:
			StepCounts()
		P_FINISH:
			StepFinish()
		_:
			Done = true


# 步进地形 .
func StepTerrain() -> void:
	Status = "生成地形"
	if not fast:
		# ≤256² 仍是一拍跑完：与旧实现逐句相同。
		tiles = GEN.NewTiles(width, height)
		if seaRatio <= 0.0:
			GEN.CarveCoastline(tiles, width, height, rng, float(options.get("water", 0.12)))
		# 海在后一步才落，按剩余陆地比例先把目标铺够，海吃掉的那部分才不会让林地/山岩缩水。
		var _landShare := clampf(1.0 - seaRatio, 0.25, 1.0)
		var _rockDensity := clampf(float(options.get("rock", 0.08)) / _landShare, 0.0, 0.6)
		var _forestDensity := clampf(float(options.get("forest", 0.16)) / _landShare, 0.0, 0.8)
		GEN.CarveRock(tiles, width, height, rng, _rockDensity)
		GEN.CarveForest(tiles, width, height, rng, _forestDensity)
		GEN.CarveDirt(tiles, width, height, rng)
		NextPhase()
		return
	match terrainStage:
		0:
			TerrainTilesStep()
		1:
			TerrainCoastStep()
		2:
			TerrainRockStep()
		3:
			TerrainForestStep()
		4:
			TerrainDirtStep()
		_:
			terrainStage = 0
			NextPhase()


## 铺 tiles：每步 TERRAIN_ROW_CHUNK 行；铺完按旧公式预置三遍 carve 的目标与计数。
@warning_ignore("integer_division")
# terraintiles步进 .
func TerrainTilesStep() -> void:
	if terrainRow == 0:
		tiles = []
	var _end := mini(terrainRow + TERRAIN_ROW_CHUNK, height)
	for _y in range(terrainRow, _end):
		var _row: Array = []
		_row.resize(width)
		_row.fill(ADVENTURE_MODEL_DEFINE.GRASS)
		tiles.append(_row)
	terrainRow = _end
	if terrainRow < height:
		Status = "生成地形 %d%%" % clampi(int(100.0 * float(terrainRow) / float(maxi(height, 1))), 0, 100)
		return
	terrainRow = 0
	var _landShare := clampf(1.0 - seaRatio, 0.25, 1.0)
	var _rockDensity := clampf(float(options.get("rock", 0.08)) / _landShare, 0.0, 0.6)
	var _forestDensity := clampf(float(options.get("forest", 0.16)) / _landShare, 0.0, 0.8)
	rockTarget = int(round(float(width * height) * clampf(_rockDensity, 0.0, 0.85)))
	rockPainted = 0
	rockGuard = 0
	forestTarget = int(round(float(width * height) * clampf(_forestDensity, 0.0, 0.85)))
	forestPainted = 0
	forestGuard = 0
	@warning_ignore("integer_division")
	dirtTotal = maxi(2, int(width * height / 500))
	dirtIndex = 0
	terrainStage = 1 if seaRatio <= 0.0 else 2


# terraincoast步进 .
func TerrainCoastStep() -> void:
	var _density := float(options.get("water", 0.12))
	var _border := 1 + int(round(maxf(0.0, _density) * 6.0))
	var _end := mini(terrainRow + COAST_ROW_CHUNK, height)
	for _y in range(terrainRow, _end):
		for _x in range(width):
			var _edge: int = mini(mini(_x, _y), mini(width - 1 - _x, height - 1 - _y))
			if _edge == 0:
				GEN.SetTile(tiles, width, height, Vector2i(_x, _y), ADVENTURE_MODEL_DEFINE.WATER)
			elif _edge <= _border:
				var _chance := 0.75 - 0.18 * float(_edge)
				if rng.randf() < _chance:
					GEN.SetTile(tiles, width, height, Vector2i(_x, _y), ADVENTURE_MODEL_DEFINE.WATER)
	terrainRow = _end
	if terrainRow < height:
		return
	terrainRow = 0
	terrainStage = 2


# terrainrock步进 .
func TerrainRockStep() -> void:
	var _work := ROCK_BAND_CHUNK
	while _work > 0 and rockPainted < rockTarget and rockGuard < 8000:
		_work -= 1
		rockGuard += 1
		var _cell := Vector2i(rng.randi_range(2, width - 3), rng.randi_range(2, height - 3))
		var _length := rng.randi_range(8, 20)
		for _bandStep in range(_length):
			var _terrain := GEN.TerrainAt(tiles, width, height, _cell)
			if _terrain != ADVENTURE_MODEL_DEFINE.WATER and _terrain != ADVENTURE_MODEL_DEFINE.ROCK:
				GEN.SetTile(tiles, width, height, _cell, ADVENTURE_MODEL_DEFINE.ROCK)
				rockPainted += 1
				if rng.randf() < 0.45:
					var _side := _cell + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
					var _sideTerrain := GEN.TerrainAt(tiles, width, height, _side)
					if _sideTerrain != ADVENTURE_MODEL_DEFINE.WATER and _sideTerrain != ADVENTURE_MODEL_DEFINE.ROCK:
						GEN.SetTile(tiles, width, height, _side, ADVENTURE_MODEL_DEFINE.ROCK)
						rockPainted += 1
			var _dir: Vector2i = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN][rng.randi_range(0, 3)]
			_cell += _dir
			if _cell.x < 1 or _cell.y < 1 or _cell.x >= width - 1 or _cell.y >= height - 1:
				break
	if rockPainted < rockTarget and rockGuard < 8000:
		return
	rockPainted = 0
	rockGuard = 0
	terrainStage = 3


# terrainforest步进 .
func TerrainForestStep() -> void:
	var _work := FOREST_BAND_CHUNK
	while _work > 0 and forestPainted < forestTarget and forestGuard < 8000:
		_work -= 1
		forestGuard += 1
		var _center := Vector2i(rng.randi_range(2, width - 3), rng.randi_range(2, height - 3))
		forestPainted += GEN.Blob(tiles, width, height, _center, rng.randi_range(3, 6), ADVENTURE_MODEL_DEFINE.FOREST, rng, 0.8, true)
	if forestPainted < forestTarget and forestGuard < 8000:
		return
	forestPainted = 0
	forestGuard = 0
	terrainStage = 4


# terraindirt步进 .
func TerrainDirtStep() -> void:
	var _work := DIRT_PATCH_CHUNK
	while _work > 0 and dirtIndex < dirtTotal:
		_work -= 1
		dirtIndex += 1
		var _center := Vector2i(rng.randi_range(3, width - 4), rng.randi_range(3, height - 4))
		GEN.Blob(tiles, width, height, _center, rng.randi_range(3, 5), ADVENTURE_MODEL_DEFINE.DIRT, rng, 0.75, true)
	if dirtIndex < dirtTotal:
		return
	dirtIndex = 0
	dirtTotal = 0
	terrainStage = 0
	NextPhase()


# ------------------------------------------------------------------ >256² 分档：P_ROADS 拆步

# 步进roads .
func StepRoads() -> void:
	if not fast:
		objects.append_array(mountainObjects)
		GEN.ConnectRoads(tiles, width, height, starts, objects, zoneSeeds)
		NextPhase()
		return
	match roadsStage:
		0:
			RoadsBegin()
		1:
			RoadsFillStep()
		2:
			RoadsObjectsStep()
		3:
			RoadsAnchorsStep()
		4:
			RoadsPathStep()
		_:
			RoadsFinish()


# roadsbegin .
func RoadsBegin() -> void:
	objects.append_array(mountainObjects)
	roadsGrid = null
	roadsRow = 0
	roadsObjIndex = 0
	roadsAnchors = []
	roadsLinked = {}
	if starts.is_empty():
		roadsStage = 0
		NextPhase()
		return
	Status = "铺设道路"
	roadsGrid = AStarGrid2D.new()
	roadsGrid.region = Rect2i(0, 0, width, height)
	roadsGrid.cell_size = Vector2(1, 1)
	roadsGrid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	roadsGrid.update()
	roadsStage = 1


# roads填充步进 .
func RoadsFillStep() -> void:
	var _end := mini(roadsRow + ROADS_ROW_CHUNK, height)
	for _y in range(roadsRow, _end):
		var _row: Array = tiles[_y]
		for _x in range(width):
			var _terrain := int(_row[_x])
			if not GEN.Walkable(_terrain):
				roadsGrid.set_point_solid(Vector2i(_x, _y), true)
			elif _terrain == ADVENTURE_MODEL_DEFINE.FOREST:
				roadsGrid.set_point_weight_scale(Vector2i(_x, _y), 2.0)
	roadsRow = _end
	if roadsRow < height:
		return
	roadsRow = 0
	roadsObjIndex = 0
	roadsStage = 2


# roads物件步进 .
func RoadsObjectsStep() -> void:
	var _work := ROADS_OBJECT_CHUNK
	while _work > 0 and roadsObjIndex < objects.size():
		var _obj: Dictionary = objects[roadsObjIndex]
		roadsObjIndex += 1
		_work -= 1
		if str(_obj.get("type", "")) != "prop":
			continue
		if not bool(_obj.get("block", false)):
			continue
		var _cell := Vector2i(int(_obj["x"]), int(_obj["y"]))
		if _cell.x >= 0 and _cell.y >= 0 and _cell.x < width and _cell.y < height:
			roadsGrid.set_point_solid(_cell, true)
	if roadsObjIndex < objects.size():
		return
	roadsObjIndex = 0
	roadsStage = 3


# roadsanchors步进 .
func RoadsAnchorsStep() -> void:
	roadsAnchors = []
	for _start in starts:
		var _town := GEN.ObjectById(objects, str((_start as Dictionary).get("town", "")))
		if not _town.is_empty():
			roadsAnchors.append(Vector2i(int(_town["x"]), int(_town["y"])))
	for _seedCell in zoneSeeds:
		roadsAnchors.append(_seedCell)
	for _obj in objects:
		if str((_obj as Dictionary).get("type", "")) == "town":
			var _cell := Vector2i(int((_obj as Dictionary)["x"]), int((_obj as Dictionary)["y"]))
			if not roadsAnchors.has(_cell):
				roadsAnchors.append(_cell)
	roadsLinked = {}
	for _start in starts:
		var _town := GEN.ObjectById(objects, str((_start as Dictionary).get("town", "")))
		if not _town.is_empty():
			roadsLinked[Vector2i(int(_town["x"]), int(_town["y"]))] = true
	if roadsLinked.is_empty() and not roadsAnchors.is_empty():
		roadsLinked[roadsAnchors[0]] = true
	roadsStage = 4


# roads路径步进 .
func RoadsPathStep() -> void:
	if roadsLinked.size() >= roadsAnchors.size():
		RoadsFinish()
		return
	var _from := Vector2i(-1, -1)
	var _to := Vector2i(-1, -1)
	var _best := 999999
	for _anchor in roadsAnchors:
		if roadsLinked.has(_anchor):
			continue
		for _hub in roadsLinked.keys():
			var _d: int = GEN.Chebyshev(_anchor, _hub)
			if _d < _best:
				_best = _d
				_from = _hub
				_to = _anchor
	if _to.x < 0:
		RoadsFinish()
		return
	var _path := roadsGrid.get_id_path(_from, _to)
	if _path.size() < 2:
		roadsLinked[_to] = true
		return
	for _i in range(1, _path.size()):
		var _cell: Vector2i = _path[_i]
		var _terrain := int(tiles[_cell.y][_cell.x])
		if GEN.Walkable(_terrain):
			tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.ROAD
	roadsLinked[_to] = true


# roadsfinish .
func RoadsFinish() -> void:
	roadsGrid = null
	roadsRow = 0
	roadsObjIndex = 0
	roadsAnchors = []
	roadsLinked = {}
	roadsStage = 0
	NextPhase()


# 海水,岛心/朝向/噪声都先定好，逐行算高度场，读条按行推进 .
func StepSeaSetup() -> void:
	seaTotal = width * height
	seaTargetCells = int(round(float(seaTotal) * clampf(seaRatio, 0.0, 0.9)))
	if seaRatio <= 0.0 or seaTargetCells <= 0:
		seaHeights.clear()
		SkipTo(P_SINK)
		return
	seaIslands = rng.randi_range(1, 3)
	var _maxDim := float(maxi(width, height))
	var _middle := Vector2(float(width) * 0.5, float(height) * 0.5)
	if seaIslands == 1:
		seaCenters.append(_middle + Vector2(float(width), float(height)) * Vector2(rng.randf_range(-0.06, 0.06), rng.randf_range(-0.06, 0.06)))
		seaSpans.append(_maxDim * rng.randf_range(0.36, 0.44))
	else:
		var _baseAngle := rng.randf() * TAU
		var _ring := 0.30
		var _spanLo := 0.25 if seaIslands == 2 else 0.19
		var _spanHi := 0.29 if seaIslands == 2 else 0.22
		for _i in range(seaIslands):
			var _a := _baseAngle + TAU * float(_i) / float(seaIslands) + rng.randf_range(-0.18, 0.18)
			seaCenters.append(_middle + Vector2(cos(_a) * float(width), sin(_a) * float(height)) * _ring)
			seaSpans.append(_maxDim * rng.randf_range(_spanLo, _spanHi))
	var _angle := rng.randf() * TAU
	seaCa = cos(_angle)
	seaSa = sin(_angle)
	seaStretch = Vector2(rng.randf_range(0.82, 1.22), rng.randf_range(0.82, 1.22))
	seaNoise = rng.randi() & 0x7fffffff
	BuildSeaTables()
	seaHeights.resize(seaTotal)
	seaRow = 0
	Status = "围海造陆 · 海岸线 0%"
	NextPhase()


# build海tables .
func BuildSeaTables() -> void:
	seaTab = []
	seaTabMinX = PackedInt32Array()
	seaTabMinY = PackedInt32Array()
	seaTabSpanY = PackedInt32Array()
	seaXIdx = []
	seaXU = []
	seaYIdx = []
	seaYV = []
	var _fields: Array = [
		[5.0, 5.0, 11.0, 7.0, seaNoise],
		[14.0, 14.0, 31.0, 17.0, seaNoise + 999],
	]
	for _f in range(2):
		var _bx := float(_fields[_f][0])
		var _by := float(_fields[_f][1])
		var _ox := float(_fields[_f][2])
		var _oy := float(_fields[_f][3])
		var _fieldSeed := int(_fields[_f][4])
		for _octave in range(4):
			var _freq := float(1 << _octave)
			var _octaveSeed := _fieldSeed + _octave * 101
			var _xsIdx := PackedInt32Array()
			_xsIdx.resize(width)
			var _xsU := PackedFloat64Array()
			_xsU.resize(width)
			var _minX := 0
			var _maxX := 0
			for _x in range(width):
				var _vx := ((float(_x) / float(width)) * _bx + _ox) * _freq
				var _xi := floori(_vx)
				_xsIdx[_x] = _xi
				var _xf := _vx - float(_xi)
				_xsU[_x] = _xf * _xf * (3.0 - 2.0 * _xf)
				if _x == 0:
					_minX = _xi
					_maxX = _xi
				else:
					_minX = mini(_minX, _xi)
					_maxX = maxi(_maxX, _xi)
			var _ysIdx := PackedInt32Array()
			_ysIdx.resize(height)
			var _ysV := PackedFloat64Array()
			_ysV.resize(height)
			var _minY := 0
			var _maxY := 0
			for _y in range(height):
				var _vy := ((float(_y) / float(height)) * _by + _oy) * _freq
				var _yi := floori(_vy)
				_ysIdx[_y] = _yi
				var _yf := _vy - float(_yi)
				_ysV[_y] = _yf * _yf * (3.0 - 2.0 * _yf)
				if _y == 0:
					_minY = _yi
					_maxY = _yi
				else:
					_minY = mini(_minY, _yi)
					_maxY = maxi(_maxY, _yi)
			var _spanX := _maxX - _minX + 2
			var _spanY := _maxY - _minY + 2
			var _tab := PackedFloat64Array()
			_tab.resize(_spanX * _spanY)
			var _write := 0
			for _ix in range(_spanX):
				var _gx := _minX + _ix
				for _iy in range(_spanY):
					_tab[_write] = GEN.Hash01(_gx, _minY + _iy, _octaveSeed)
					_write += 1
			seaTab.append(_tab)
			seaTabMinX.append(_minX)
			seaTabMinY.append(_minY)
			seaTabSpanY.append(_spanY)
			seaXIdx.append(_xsIdx)
			seaXU.append(_xsU)
			seaYIdx.append(_ysIdx)
			seaYV.append(_ysV)


# 海分形噪声table .
func SeaFbmTable(field: int, x: int, y: int) -> float:
	var _total := 0.0
	var _amp := 0.5
	var _baseIndex := field * 4
	for _octave in range(4):
		var _o := _baseIndex + _octave
		var _xsIdx: PackedInt32Array = seaXIdx[_o]
		var _ysIdx: PackedInt32Array = seaYIdx[_o]
		var _xsU: PackedFloat64Array = seaXU[_o]
		var _ysV: PackedFloat64Array = seaYV[_o]
		var _tab: PackedFloat64Array = seaTab[_o]
		var _spanY: int = seaTabSpanY[_o]
		var _base := (_xsIdx[x] - seaTabMinX[_o]) * _spanY + (_ysIdx[y] - seaTabMinY[_o])
		var _a := _tab[_base]
		var _b := _tab[_base + _spanY]
		var _c := _tab[_base + 1]
		var _d := _tab[_base + _spanY + 1]
		var _u := _xsU[x]
		_total += lerpf(lerpf(_a, _b, _u), lerpf(_c, _d, _u), _ysV[y]) * _amp
		_amp *= 0.5
	return _total


# 步进海rows .
func StepSeaRows() -> void:
	var _total := width * height
	if seaHeights.size() != _total:
		seaHeights.resize(_total)
	# 每格只读 _sea_* 参数与 Gen.Fbm（无 RNG、无共享写入），按行切块并行；
	# 每块结果由 Thread.wait_to_finish() 返回，主线程按行序拼回，逐位与串行相同。
	var _workers := clampi(OS.get_processor_count() - 2, 1, 16)
	@warning_ignore("integer_division")
	_workers = mini(_workers, maxi(1, height / 64))
	if _workers <= 1:
		for _y in range(height):
			for _x in range(width):
				seaHeights[_y * width + _x] = SeaCellValue(_x, _y)
	else:
		var _rowsPer := int(ceil(float(height) / float(_workers)))
		var _threads: Array = []
		var _startFailed := false
		for _w in range(_workers):
			var _y0 := _w * _rowsPer
			if _y0 >= height:
				break
			var _y1 := mini(height, _y0 + _rowsPer)
			var _thread := Thread.new()
			if _thread.start(SeaRowsWorker.bind(_y0, _y1)) != OK:
				_startFailed = true
				break
			_threads.append(_thread)
		if _startFailed:
			# 有线程没起来：等已起的收尾，再整图串行重算，绝不拼半张。
			for _thread in _threads:
				_thread.wait_to_finish()
			for _y in range(height):
				for _x in range(width):
					seaHeights[_y * width + _x] = SeaCellValue(_x, _y)
		else:
			var _merged := PackedFloat64Array()
			for _thread in _threads:
				var _part: PackedFloat64Array = _thread.wait_to_finish()
				_merged.append_array(_part)
			seaHeights = _merged
	seaRow = height
	PhaseProgress(1.0)
	Status = "围海造陆 · 海岸线 100%"
	NextPhase()


# 海水高度场单格 .
func SeaCellValue(x: int, y: int) -> float:
	var _radial := -9.0
	for _i in range(seaIslands):
		var _center: Vector2 = seaCenters[_i]
		var _p := Vector2(float(x) - _center.x, float(y) - _center.y)
		var _q := Vector2(_p.x * seaCa - _p.y * seaSa, _p.x * seaSa + _p.y * seaCa)
		_q.x *= seaStretch.x
		_q.y *= seaStretch.y
		_radial = maxf(_radial, 1.0 - _q.length() / float(seaSpans[_i]))
	var _nx := float(x) / float(width)
	var _ny := float(y) / float(height)
	var _lobes := (SeaFbmTable(0, x, y) - 0.47) * 1.15
	var _fine := (SeaFbmTable(1, x, y) - 0.47) * 0.35
	var _edge := maxf(absf(_nx - 0.5), absf(_ny - 0.5)) * 2.0
	var _channel := 0.0
	if seaIslands > 1:
		for _i in range(seaIslands):
			for _j in range(_i + 1, seaIslands):
				var _ci: Vector2 = seaCenters[_i]
				var _cj: Vector2 = seaCenters[_j]
				var _axis := _cj - _ci
				var _length := _axis.length()
				if _length < 1.0:
					continue
				var _dir := _axis / _length
				var _perp := Vector2(-_dir.y, _dir.x)
				var _rel := Vector2(float(x), float(y)) - (_ci + _cj) * 0.5
				var _along := absf(_rel.dot(_dir))
				var _across := _rel.dot(_perp)
				var _sigmaAlong := maxf(3.5, _length * 0.06)
				var _sigmaAcross := maxf(24.0, _length * 0.60)
				_channel = maxf(_channel, exp(-(_across * _across) / (2.0 * _sigmaAcross * _sigmaAcross)) * exp(-(_along * _along) / (2.0 * _sigmaAlong * _sigmaAlong)))
	return _radial + _lobes + _fine - _channel * 0.95 - smoothstep(0.72, 0.98, _edge) * 1.6


# 海rowsworker .
func SeaRowsWorker(y0: int, y1: int) -> PackedFloat64Array:
	var _part := PackedFloat64Array()
	_part.resize((y1 - y0) * width)
	var _index := 0
	for _y in range(y0, y1):
		for _x in range(width):
			_part[_index] = SeaCellValue(_x, _y)
			_index += 1
	return _part


# 步进海sort .
func StepSeaSort() -> void:
	var _sortedHeights: PackedFloat64Array = seaHeights.duplicate()
	_sortedHeights.sort()
	seaThreshold = float(_sortedHeights[clampi(seaTargetCells, 0, seaTotal - 1)])
	NextPhase()


# 步进海apply .
func StepSeaApply() -> void:
	for _y in range(height):
		for _x in range(width):
			if float(seaHeights[_y * width + _x]) <= seaThreshold:
				tiles[_y][_x] = ADVENTURE_MODEL_DEFINE.WATER
	seaHeights.clear()
	NextPhase()


# 步进connect .
func StepConnect() -> void:
	if fast:
		StepConnectFast()
		return
	Status = "连通岛屿"
	ConnectPass()
	NextPhase()


# connectpass .
func ConnectPass() -> void:
	var _comp: Dictionary = {}
	var _groups: Array = []
	for _y in range(height):
		for _x in range(width):
			var _start := Vector2i(_x, _y)
			if _comp.has(_start) or not GEN.Walkable(int(tiles[_y][_x])):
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
					if _comp.has(_next) or not GEN.Walkable(int(tiles[_next.y][_next.x])):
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
	var _dist: Dictionary = {}
	var _parent: Dictionary = {}
	var _frontier: Array = []
	for _cell in _groups[_main]:
		_dist[_cell] = 0
		_parent[_cell] = _cell
		_frontier.append(_cell)
	# 一次 BFS 扫完整张图：碰到哪个岛就在那里架桥，然后继续扫（不再"一架桥重扫全图"）。
	var _absorbed: Dictionary = {_main: true}
	var _head := 0
	while _head < _frontier.size():
		var _cell: Vector2i = _frontier[_head]
		_head += 1
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var _next: Vector2i = _cell + _dir
			if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
				continue
			if _dist.has(_next):
				continue
			var _terrain := int(tiles[_next.y][_next.x])
			if _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
				continue
			_dist[_next] = int(_dist[_cell]) + (1 if _terrain == ADVENTURE_MODEL_DEFINE.WATER else 0)
			_parent[_next] = _cell
			_frontier.append(_next)
			if _terrain == ADVENTURE_MODEL_DEFINE.WATER:
				continue
			var _other := int(_comp.get(_next, -1))
			if _other < 0 or _absorbed.has(_other):
				continue
			_absorbed[_other] = true
			BridgeAlong(_parent, _next)
			# 新岛并进来后，把它的格子接回前沿（dist 沿用接入点）：
			# 不接的话后续搜索只能沿旧前沿绕路，会架出几百格的长桥。
			var _joinDist := int(_dist[_next])
			for _rawCell in _groups[_other]:
				var _cell2: Vector2i = _rawCell
				if _dist.has(_cell2):
					continue
				_dist[_cell2] = _joinDist
				_parent[_cell2] = _next
				_frontier.append(_cell2)


# bridgealong .
func BridgeAlong(parent: Dictionary, found: Vector2i) -> void:
	var _path: Array = []
	var _cursor := found
	var _steps := 0
	while _steps < 400:
		_path.append(_cursor)
		var _p: Vector2i = parent[_cursor]
		if _p == _cursor:
			break
		_cursor = _p
		_steps += 1
	_path.reverse()
	BridgeCells(_path)


# 桥身铺格子,路径上的水改桥，随机 1~2 格宽 .
func BridgeCells(path: Array) -> void:
	if bridgeRng == null:
		bridgeRng = RandomNumberGenerator.new()
		bridgeRng.seed = seed ^ 0x9e3779b9
	var _bridgeWidth := bridgeRng.randi_range(1, 2)
	var _side := 1 if bridgeRng.randf() < 0.5 else -1
	for _i in range(path.size()):
		var _cell: Vector2i = path[_i]
		if int(tiles[_cell.y][_cell.x]) != ADVENTURE_MODEL_DEFINE.WATER:
			continue
		tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.BRIDGE
		if _bridgeWidth < 2:
			continue
		var _prevCell: Vector2i = path[maxi(_i - 1, 0)]
		var _dir := _cell - _prevCell
		if _dir == Vector2i.ZERO:
			_dir = path[mini(_i + 1, path.size() - 1)] - _cell
		var _sideCell := _cell + Vector2i(-_dir.y, _dir.x) * _side
		if _sideCell.x < 0 or _sideCell.y < 0 or _sideCell.x >= width or _sideCell.y >= height:
			continue
		if int(tiles[_sideCell.y][_sideCell.x]) == ADVENTURE_MODEL_DEFINE.WATER:
			tiles[_sideCell.y][_sideCell.x] = ADVENTURE_MODEL_DEFINE.BRIDGE


# 步进connectfast .
func StepConnectFast() -> void:
	match connectStage:
		0:
			LabelBegin()
			cxAbsorbed = {cxMain: true}
			connectStage = 1
		1:
			if not LabelStep(POCKET_LABEL_CELLS):
				return
			if labGroups.size() <= 1:
				connectStage = 0
				NextPhase()
				return
			var _main := 0
			for _i in range(labGroups.size()):
				if (labGroups[_i] as Array).size() > (labGroups[_main] as Array).size():
					_main = _i
			cxMain = _main
			cxAbsorbed = {_main: true}
			var _total := width * height
			cxDist.resize(_total)
			cxDist.fill(-1)
			cxParent.resize(_total)
			cxParent.fill(-1)
			cxFrontier.resize(_total)
			cxTail = 0
			for _rawCell in labGroups[_main]:
				var _start: Vector2i = _rawCell
				var _startIndex := _start.y * width + _start.x
				cxDist[_startIndex] = 0
				cxParent[_startIndex] = _startIndex
				cxFrontier[cxTail] = _startIndex
				cxTail += 1
			cxHead = 0
			connectStage = 2
		2:
			ConnectBfsChunk()
		3:
			cxDist = PackedInt32Array()
			cxParent = PackedInt32Array()
			cxFrontier = PackedInt32Array()
			connectStage = 0
			NextPhase()


@warning_ignore("integer_division")
# connectbfschunk .
func ConnectBfsChunk() -> void:
	var _work := CONNECT_BFS_CELLS
	while _work > 0:
		if cxHead >= cxTail:
			connectStage = 3
			return
		var _index := cxFrontier[cxHead]
		cxHead += 1
		_work -= 1
		@warning_ignore("integer_division")
		var _cy := _index / width
		var _cx := _index - _cy * width
		var _baseDist := cxDist[_index]
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var _nx: int = _cx + (_dir as Vector2i).x
			var _ny: int = _cy + (_dir as Vector2i).y
			if _nx < 0 or _ny < 0 or _nx >= width or _ny >= height:
				continue
			var _nindex := _ny * width + _nx
			if cxDist[_nindex] >= 0:
				continue
			var _terrain := int(tiles[_ny][_nx])
			if _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
				continue
			cxDist[_nindex] = _baseDist + (1 if _terrain == ADVENTURE_MODEL_DEFINE.WATER else 0)
			cxParent[_nindex] = _index
			cxFrontier[cxTail] = _nindex
			cxTail += 1
			if _terrain == ADVENTURE_MODEL_DEFINE.WATER:
				continue
			var _other := labLabel[_nindex]
			if _other < 0 or _other == cxMain or cxAbsorbed.has(_other):
				continue
			cxAbsorbed[_other] = true
			BridgeFromIndex(_nindex)
			# 新岛并进来后接回前沿（跟同步路径同一规则），否则后续只能沿旧前沿绕远。
			for _rawCell in labGroups[_other]:
				var _cell2: Vector2i = _rawCell
				var _cindex := _cell2.y * width + _cell2.x
				if cxDist[_cindex] >= 0:
					continue
				cxDist[_cindex] = _baseDist
				cxParent[_cindex] = _nindex
				cxFrontier[cxTail] = _cindex
				cxTail += 1


## 沿 cxParent 把找到的格回溯到主块，路径上的水改桥（与同步路径同一条规则）。
@warning_ignore("integer_division")
# 桥从索引 .
func BridgeFromIndex(found: int) -> void:
	var _path: Array = []
	var _cursor := found
	var _steps := 0
	while _steps < 400:
		var _fx := _cursor % width
		@warning_ignore("integer_division")
		var _fy := _cursor / width
		_path.append(Vector2i(_fx, _fy))
		var _p := cxParent[_cursor]
		if _p == _cursor:
			break
		_cursor = _p
		_steps += 1
	_path.reverse()
	BridgeCells(_path)


# 步进component .
func StepComponent() -> void:
	if not fast:
		land = GEN.LargestComponent(tiles, width, height, false)
		ComponentFallback()
		NextPhase()
		return
	# >256²：复用增量标注器，跑完再挑最大组（严格大于取第一个），次序与 Gen.LargestComponent 快路径一致。
	if componentStage == 0:
		componentStage = 1
		LabelBegin()
		return
	if not LabelStep(COMPONENT_LABEL_CELLS):
		return
	componentStage = 0
	land = []
	for _i in range(labGroups.size()):
		if (labGroups[_i] as Array).size() > land.size():
			land = labGroups[_i] as Array
	labLabel = PackedInt32Array()
	labQueue = PackedInt32Array()
	labGroups = []
	labCells = []
	labActive = false
	ComponentFallback()
	NextPhase()


## 与旧逻辑相同：没有可行走块时拿图中心当陆格并铺一块草地。不消耗随机数。
@warning_ignore("integer_division")
# componentfallback .
func ComponentFallback() -> void:
	if not land.is_empty():
		return
	@warning_ignore("integer_division")
	land.append(Vector2i(width / 2, height / 2))
	GEN.SetTile(tiles, width, height, land[0], ADVENTURE_MODEL_DEFINE.GRASS)


# 步进陆地set .
func StepLandSet() -> void:
	if not fast:
		for _cell in land:
			landSet[_cell] = true
		NextPhase()
		return
	var _end := mini(landSetIndex + LAND_SET_CHUNK, land.size())
	for _i in range(landSetIndex, _end):
		landSet[land[_i]] = true
	landSetIndex = _end
	if landSetIndex >= land.size():
		landSetIndex = 0
		NextPhase()


# ------------------------------------------------------------------ >256² 分档：通用增量连通块标注

# 标签begin .
func LabelBegin() -> void:
	var _total := width * height
	labLabel.resize(_total)
	labLabel.fill(-1)
	labGroups = []
	labQueue.resize(_total)
	labHead = 0
	labTail = 0
	labScan = 0
	labActive = false
	labCells = []
	labGid = -1
	labMain = -1


@warning_ignore("integer_division")
# 标签步进 .
func LabelStep(budget: int) -> bool:
	var _total := width * height
	var _work := budget
	while _work > 0:
		if labActive:
			if labHead >= labTail:
				labGroups.append(labCells)
				labActive = false
				continue
			var _index := labQueue[labHead]
			labHead += 1
			_work -= 1
			@warning_ignore("integer_division")
			var _cy := _index / width
			var _cx := _index - _cy * width
			labCells.append(Vector2i(_cx, _cy))
			# 4 邻居按「左→右→上→下」顺序展开（与旧 dir 数组同序）：
			# 行引用只取一次，省掉每邻居两次 tiles[ny] 数组查表。
			var _rowMid: Array = tiles[_cy]
			var _rowUp: Array = tiles[_cy - 1] if _cy > 0 else []
			var _rowDown: Array = tiles[_cy + 1] if _cy + 1 < height else []
			var _nindex := 0
			var _nterrain := 0
			if _cx > 0:
				_nindex = _index - 1
				if labLabel[_nindex] < 0:
					_nterrain = int(_rowMid[_cx - 1])
					if _nterrain != ADVENTURE_MODEL_DEFINE.WATER and _nterrain != ADVENTURE_MODEL_DEFINE.ROCK:
						labLabel[_nindex] = labGid
						labQueue[labTail] = _nindex
						labTail += 1
			if _cx + 1 < width:
				_nindex = _index + 1
				if labLabel[_nindex] < 0:
					_nterrain = int(_rowMid[_cx + 1])
					if _nterrain != ADVENTURE_MODEL_DEFINE.WATER and _nterrain != ADVENTURE_MODEL_DEFINE.ROCK:
						labLabel[_nindex] = labGid
						labQueue[labTail] = _nindex
						labTail += 1
			if _cy > 0:
				_nindex = _index - width
				if labLabel[_nindex] < 0:
					_nterrain = int(_rowUp[_cx])
					if _nterrain != ADVENTURE_MODEL_DEFINE.WATER and _nterrain != ADVENTURE_MODEL_DEFINE.ROCK:
						labLabel[_nindex] = labGid
						labQueue[labTail] = _nindex
						labTail += 1
			if _cy + 1 < height:
				_nindex = _index + width
				if labLabel[_nindex] < 0:
					_nterrain = int(_rowDown[_cx])
					if _nterrain != ADVENTURE_MODEL_DEFINE.WATER and _nterrain != ADVENTURE_MODEL_DEFINE.ROCK:
						labLabel[_nindex] = labGid
						labQueue[labTail] = _nindex
						labTail += 1
			continue
		if labScan >= _total:
			return true
		var _start := labScan
		labScan += 1
		_work -= 1
		if labLabel[_start] >= 0:
			continue
		@warning_ignore("integer_division")
		var _sy := _start / width
		var _sx := _start - _sy * width
		var _sterr := int(tiles[_sy][_sx])
		if _sterr == ADVENTURE_MODEL_DEFINE.WATER or _sterr == ADVENTURE_MODEL_DEFINE.ROCK:
			continue
		labGid = labGroups.size()
		labLabel[_start] = labGid
		labCells = []
		labQueue[0] = _start
		labHead = 0
		labTail = 1
		labActive = true
	return false


# ------------------------------------------------------------------ >256² 分档：P_SINK 拆步（P_LAKES 复用同一套）

# sinkbegin .
func SinkBegin() -> void:
	sinkStage = 0
	sinkVisited = PackedByteArray()
	sinkQueue = PackedInt32Array()
	sinkScan = 0
	sinkCluster = []
	sinkHead = 0
	sinkTail = 0
	sinkTouches = false
	sinkActive = false
	sinkSinkIndex = 0
	sinkGroupIndex = 0
	sinkCellIndex = 0
	sinkMain = -1
	LabelBegin()


# sinkfree .
func SinkFree() -> void:
	sinkStage = -1
	sinkVisited = PackedByteArray()
	sinkQueue = PackedInt32Array()
	sinkCluster = []
	sinkActive = false
	labLabel = PackedInt32Array()
	labGroups = []
	labQueue = PackedInt32Array()
	labCells = []
	labActive = false


# 推进一步沉岛 .
func SinkStep() -> bool:
	match sinkStage:
		0:
			if not LabelStep(SINK_LABEL_CELLS):
				return false
			sinkMain = -1
			if labGroups.size() > 1:
				var _main := 0
				for _i in range(labGroups.size()):
					if (labGroups[_i] as Array).size() > (labGroups[_main] as Array).size():
						_main = _i
				sinkMain = _main
			sinkGroupIndex = 0
			sinkCellIndex = 0
			sinkStage = 1
			return false
		1:
			SinkGroupsStep()
			return false
		2:
			SinkRockStep()
			return sinkStage == 4
		3:
			SinkClusterStep()
			return false
	return sinkStage == 4


# sink组步进 .
func SinkGroupsStep() -> void:
	var _work := SINK_FILL_CELLS
	while _work > 0 and sinkMain >= 0:
		if sinkGroupIndex >= labGroups.size():
			break
		var _group: Array = labGroups[sinkGroupIndex]
		if sinkGroupIndex == sinkMain or _group.size() >= 8:
			sinkGroupIndex += 1
			sinkCellIndex = 0
			continue
		if sinkCellIndex >= _group.size():
			sinkGroupIndex += 1
			sinkCellIndex = 0
			continue
		var _cell: Vector2i = _group[sinkCellIndex]
		sinkCellIndex += 1
		_work -= 1
		tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.WATER
	if sinkMain >= 0 and sinkGroupIndex < labGroups.size():
		return
	# 回填完成：标注数据不再需要，腾出内存给孤岩 BFS。
	labGroups = []
	labLabel = PackedInt32Array()
	sinkStage = 2


## 孤岩：行序扫描 ROCK 起簇，8 邻 BFS 分块续跑；整簇不挨可行走陆地时转下一步整簇沉水。
@warning_ignore("integer_division")
# sinkrock步进 .
func SinkRockStep() -> void:
	var _total := width * height
	if sinkVisited.size() != _total:
		sinkVisited = PackedByteArray()
		sinkVisited.resize(_total)
		sinkQueue = PackedInt32Array()
		sinkQueue.resize(_total)
		sinkScan = 0
		sinkHead = 0
		sinkTail = 0
		sinkActive = false
	var _work := SINK_ROCK_CELLS
	while _work > 0:
		if sinkActive:
			if sinkHead >= sinkTail:
				sinkActive = false
				if not sinkTouches:
					sinkSinkIndex = 0
					sinkStage = 3
					return
				continue
			var _index := sinkQueue[sinkHead]
			sinkHead += 1
			_work -= 1
			@warning_ignore("integer_division")
			var _cy := _index / width
			var _cx := _index - _cy * width
			sinkCluster.append(Vector2i(_cx, _cy))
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
						if sinkVisited[_nindex] == 0:
							sinkVisited[_nindex] = 1
							sinkQueue[sinkTail] = _nindex
							sinkTail += 1
					elif _terrain != ADVENTURE_MODEL_DEFINE.WATER:
						sinkTouches = true
			continue
		if sinkScan >= _total:
			sinkStage = 4
			return
		var _start := sinkScan
		sinkScan += 1
		_work -= 1
		@warning_ignore("integer_division")
		var _sy := _start / width
		var _sx := _start - _sy * width
		if sinkVisited[_start] != 0 or int(tiles[_sy][_sx]) != ADVENTURE_MODEL_DEFINE.ROCK:
			continue
		sinkCluster = []
		sinkTouches = false
		sinkVisited[_start] = 1
		sinkQueue[0] = _start
		sinkHead = 0
		sinkTail = 1
		sinkActive = true


# sinkcluster步进 .
func SinkClusterStep() -> void:
	var _work := SINK_FILL_CELLS
	while _work > 0 and sinkSinkIndex < sinkCluster.size():
		var _cell: Vector2i = sinkCluster[sinkSinkIndex]
		sinkSinkIndex += 1
		_work -= 1
		tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.WATER
	if sinkSinkIndex >= sinkCluster.size():
		sinkCluster = []
		sinkStage = 2


# 步进sinkfast .
func StepSinkFast() -> void:
	Status = "整平孤岛"
	if sinkStage < 0:
		SinkBegin()
	if SinkStep():
		SinkFree()
		NextPhase()


# ------------------------------------------------------------------ >256² 分档：P_LAKES 拆步

# 步进lakesfast .
func StepLakesFast() -> void:
	Status = "开凿湖泊"
	match lakesStage:
		0:
			var _density := clampf(float(options.get("water", 0.12)), 0.0, 1.0)
			# 与 Gen.CarveLakes 同一套：按面积目标铺满就停。
			# 只数本条新挖的湖，不数海水；拿全图水面比会把湖阶段整个跳过。
			lkTarget = GEN.LakeTargetCells(width, height, _density)
			lkChannelBudget = int(round(float(lkTarget) * GEN.LAKE_CHANNEL_SHARE))
			lkTarget -= lkChannelBudget
			lkPainted = 0
			lkMisses = 0
			lkCenters = []
			lkFilterIndex = 0
			lkKept = []
			lakesStage = 1
		1:
			LakesTryStep()
		7:
			if SinkStep():
				SinkFree()
				lkFilterIndex = 0
				lkKept = []
				lakesStage = 8
		8:
			LakesFilterStep()
		_:
			lakesStage = 0
			NextPhase()


# lakestry步进 .
func LakesTryStep() -> void:
	var _work := LAKE_TRY_CHUNK
	while _work > 0 and lkPainted < lkTarget and lkMisses < 200:
		_work -= 1
		var _budget := mini(lkTarget - lkPainted, GEN.LakeBlobBudget(width, height, rng))
		var _grown: Dictionary = GEN.GrowWater(tiles, width, height, rng, _budget)
		if int(_grown["painted"]) >= 3:
			lkCenters.append(_grown)
			lkPainted += int(_grown["painted"])
			lkMisses = 0
		else:
			lkMisses += 1
	if lkPainted < lkTarget and lkMisses < 200:
		return
	# 水道：只连空间相邻的湖，直接同步跑完（线性成本，不需要 A* 分步）。
	GEN.ConnectNearbyLakes(tiles, width, height, rng, lkCenters, lkChannelBudget)
	lakesStage = 7
	SinkBegin()


# lakesfilter步进 .
func LakesFilterStep() -> void:
	var _work := LAKE_FILTER_OBJECTS
	while _work > 0 and lkFilterIndex < mountainObjects.size():
		var _mountain: Dictionary = mountainObjects[lkFilterIndex]
		lkFilterIndex += 1
		_work -= 1
		if int(tiles[int(_mountain["y"])][int(_mountain["x"])]) != ADVENTURE_MODEL_DEFINE.ROCK:
			continue
		if str(_mountain.get("type", "")) == "mountain" and not GEN.DryRing(
				tiles, width, height, Vector2i(int(_mountain["x"]), int(_mountain["y"]))):
			continue
		lkKept.append(_mountain)
	if lkFilterIndex >= mountainObjects.size():
		mountainObjects = lkKept
		lkKept = []
		lkFilterIndex = 0
		lakesStage = 0
		NextPhase()


# ------------------------------------------------------------------ >256² 分档：P_POCKETS 拆步

# 步进pocketsfast .
func StepPocketsFast() -> void:
	match pocketsStage:
		0:
			LabelBegin()
			pocketsStage = 1
			Status = "填补死地"
		1:
			if LabelStep(POCKET_LABEL_CELLS):
				PocketsPickMain()
				labGroupIndex = 0
				labCellIndex = 0
				pocketsStage = 2
		2:
			if PocketsFillStep():
				corCleared = {}
				corY = 0
				pocketsStage = 3
		3:
			CorridorScanStep()
		4:
			CorridorBfsStep()
		5:
			CorridorObjectsStep()
		6:
			LabelBegin()
			pocketsStage = 7
		7:
			if LabelStep(POCKET_LABEL_CELLS):
				PocketsPickMain()
				labGroupIndex = 0
				labCellIndex = 0
				pocketsStage = 8
		8:
			if PocketsFillStep():
				pocketsStage = 0
				NextPhase()


# pocketspickmain .
func PocketsPickMain() -> void:
	labMain = -1
	if labGroups.size() <= 1:
		return
	var _main := 0
	for _i in range(labGroups.size()):
		if (labGroups[_i] as Array).size() > (labGroups[_main] as Array).size():
			_main = _i
	labMain = _main


# pockets填充步进 .
func PocketsFillStep() -> bool:
	if labMain < 0:
		return true
	var _work := POCKET_FILL_CELLS
	while _work > 0:
		if labGroupIndex >= labGroups.size():
			return true
		if labGroupIndex == labMain:
			labGroupIndex += 1
			labCellIndex = 0
			continue
		var _group: Array = labGroups[labGroupIndex]
		if labCellIndex >= _group.size():
			labGroupIndex += 1
			labCellIndex = 0
			continue
		var _cell: Vector2i = _group[labCellIndex]
		labCellIndex += 1
		_work -= 1
		tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.ROCK
	return false


# corridorscan步进 .
func CorridorScanStep() -> void:
	var _end := mini(corY + CORRIDOR_SCAN_ROWS, height)
	for _y in range(corY, _end):
		var _row: Array = tiles[_y]
		for _x in range(width):
			var _terr := int(_row[_x])
			if _terr < ADVENTURE_MODEL_DEFINE.ROAD or _terr > ADVENTURE_MODEL_DEFINE.BRIDGE:
				continue
			for _dy in range(-2, 3):
				for _dx in range(-2, 3):
					var _nx: int = _x + _dx
					var _ny: int = _y + _dy
					if _nx < 0 or _ny < 0 or _nx >= width or _ny >= height:
						continue
					if int(tiles[_ny][_nx]) == ADVENTURE_MODEL_DEFINE.ROCK:
						tiles[_ny][_nx] = ADVENTURE_MODEL_DEFINE.DIRT
						corCleared[Vector2i(_nx, _ny)] = true
	corY = _end
	if corY < height:
		return
	corKeys = corCleared.keys()
	corKeyIndex = 0
	corVisited = {}
	corGroup = []
	corQueue = []
	corHead = 0
	corTouchesLand = false
	corActive = false
	pocketsStage = 4


# corridorbfs步进 .
func CorridorBfsStep() -> void:
	if corKeys.is_empty():
		corCleared = {}
		pocketsStage = 6
		return
	var _work := CORRIDOR_BFS_CELLS
	while _work > 0:
		if not corActive:
			if corKeyIndex >= corKeys.size():
				corCleared = {}
				corVisited = {}
				corKeys = []
				corKept = []
				corObjIndex = 0
				pocketsStage = 5
				return
			var _start: Vector2i = corKeys[corKeyIndex]
			corKeyIndex += 1
			if corVisited.has(_start):
				continue
			corGroup = []
			corTouchesLand = false
			corQueue = [_start]
			corVisited[_start] = true
			corHead = 0
			corActive = true
			continue
		if corHead >= corQueue.size():
			if not corTouchesLand:
				for _cell in corGroup:
					tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.WATER
			corActive = false
			continue
		var _cell: Vector2i = corQueue[corHead]
		corHead += 1
		_work -= 1
		corGroup.append(_cell)
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var _next: Vector2i = _cell + _dir
			if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
				continue
			if corCleared.has(_next):
				if not corVisited.has(_next):
					corVisited[_next] = true
					corQueue.append(_next)
				continue
			if GEN.Walkable(int(tiles[_next.y][_next.x])):
				corTouchesLand = true


# corridor物件步进 .
func CorridorObjectsStep() -> void:
	var _work := CORRIDOR_OBJECTS
	while _work > 0 and corObjIndex < objects.size():
		var _obj: Dictionary = objects[corObjIndex]
		corObjIndex += 1
		_work -= 1
		if str(_obj.get("type", "")) == "town":
			corKept.append(_obj)
			continue
		if corCleared.has(Vector2i(int(_obj["x"]), int(_obj["y"]))):
			continue
		corKept.append(_obj)
	if corObjIndex >= objects.size():
		objects = corKept
		corKept = []
		corCleared = {}
		corVisited = {}
		pocketsStage = 6


# ------------------------------------------------------------------ >256² 分档：P_CORRIDORS 拆步

# 步进corridorsfast .
func StepCorridorsFast() -> void:
	match corStage:
		0:
			CorridorBegin()
		1:
			CorridorScanStep()
			if corY < height:
				return
			if corKeys.is_empty():
				# 与旧实现一致：没清出任何格子就整段返回，BFS 与物件过滤都不做。
				CorridorsDone()
				return
			# BFS 完成会把 corCleared 重新绑定成空字典，先留住原引用给物件过滤。
			corSavedCleared = corCleared
			corStage = 2
		2:
			CorridorBfsStep()
			if not corKeys.is_empty():
				return
			corCleared = corSavedCleared
			corSavedCleared = {}
			corObjIndex = 0
			corKept = []
			corStage = 3
		3:
			CorridorObjectsStep()
			if corObjIndex < objects.size():
				return
			CorridorsDone()
		_:
			CorridorsDone()


# corridorbegin .
func CorridorBegin() -> void:
	CorridorReset()
	corStage = 1
	Status = "清理道路走廊"


# corridorsdone .
func CorridorsDone() -> void:
	CorridorReset()
	pocketsStage = 0
	NextPhase()


# corridorreset .
func CorridorReset() -> void:
	corCleared = {}
	corY = 0
	corKeys = []
	corKeyIndex = 0
	corVisited = {}
	corGroup = []
	corQueue = []
	corHead = 0
	corTouchesLand = false
	corObjIndex = 0
	corKept = []
	corActive = false
	corSavedCleared = {}
	corStage = 0


# ------------------------------------------------------------------ >256² 分档：P_MOUNTAINS 拆步

# 步进mountains .
func StepMountains() -> void:
	match mtStage:
		0:
			MtInit()
			mtStage = 1
			Status = "隆起山脉"
		1:
			MtWalkStep()
		2:
			MtRockStep()
		3:
			MtClusterStep()
		4:
			StepMountainPassages()
		_:
			mountainObjects = mtResult
			mtResult = []
			mtPainted = {}
			mtStage = 0
			NextPhase()


# mtinit .
func MtInit() -> void:
	mtResult = []
	mtPainted = {}
	mtEnds = []
	mtStack = []
	mtWalkable = 0
	for _y in range(height):
		var _row: Array = tiles[_y]
		for _x in range(width):
			if GEN.Walkable(int(_row[_x])):
				mtWalkable += 1
	mtExtent = Vector2(float(width), float(height)).length()
	mtChainCount = clampi(int(round(float(mtWalkable) / 800.0)), 3, 14)
	mtChainIndex = 0
	var _area := width * height
	mtRockTotal = clampi(int(round(float(_area) / 220.0)), 6, 120)
	mtRockIndex = 0
	mtClusterTotal = clampi(int(round(float(_area) / 1500.0)), 2, 32)
	mtClusterIndex = 0
	mtClusterSteps = 0
	mtClusterActive = false


# mtwalk步进 .
func MtWalkStep() -> void:
	var _work := MOUNTAIN_WALK_STEPS
	while _work > 0:
		if mtStack.is_empty():
			if mtChainIndex >= mtChainCount:
				mtStage = 2
				return
			var _start := GEN.RidgeStart(tiles, width, height, rng, mtEnds)
			if _start.x < 0:
				mtChainIndex += 1
				continue
			var _target := GEN.RidgeTarget(_start, width, height, rng, mtExtent)
			MtPushFrame(mtChainIndex, 0, _start, _target, true)
			continue
		_work -= 1
		var _fr: Dictionary = mtStack[mtStack.size() - 1]
		var _cursor: Vector2 = _fr["cursor"]
		var _target: Vector2i = _fr["target"]
		var _toTarget := Vector2(_target) - _cursor
		var _distance := _toTarget.length()
		if _distance < 2.0:
			MtEndFrame(_fr)
			continue
		var _step: int = int(_fr["step"])
		if _step >= int(_fr["limit"]):
			MtEndFrame(_fr)
			continue
		var _base := _toTarget / maxf(_distance, 0.001)
		var _perp := Vector2(-_base.y, _base.x)
		var _heading := (_base + _perp * sin(float(_step) * 0.14 + float(_fr["phase"])) * float(_fr["wobble"])).normalized()
		var _cell := Vector2i(roundi(_cursor.x), roundi(_cursor.y))
		if not GEN.RidgeCanPaint(tiles, width, height, _cell) or mtPainted.has(_cell):
			_cursor += _perp
			_cell = Vector2i(roundi(_cursor.x), roundi(_cursor.y))
			if not GEN.RidgeCanPaint(tiles, width, height, _cell) or mtPainted.has(_cell):
				MtEndFrame(_fr)
				continue
		_fr["lastValid"] = _cell
		GEN.PaintRidgeCell(tiles, mtResult, mtPainted, int(_fr["chain"]), _cell, rng)
		if rng.randf() < 0.15:
			var _side := _cell + Vector2i(roundi(_perp.x), roundi(_perp.y))
			if GEN.RidgeCanPaint(tiles, width, height, _side) and not mtPainted.has(_side):
				GEN.PaintRidgeCell(tiles, mtResult, mtPainted, int(_fr["chain"]), _side, rng)
		var _depth: int = int(_fr["depth"])
		if _depth < 1 and _step > 8 and _step % 24 == 0 and rng.randf() < 0.35:
			var _sideSign := 1.0 if rng.randf() < 0.5 else -1.0
			var _branchEnd := _cursor + _perp * _sideSign * rng.randf_range(15.0, 35.0) + _base * rng.randf_range(5.0, 20.0)
			var _branchCell := Vector2i(clampi(roundi(_branchEnd.x), 2, width - 3), clampi(roundi(_branchEnd.y), 2, height - 3))
			_cursor += _heading
			_fr["cursor"] = _cursor
			_fr["step"] = _step + 1
			MtPushFrame(int(_fr["chain"]), _depth + 1, _cell, _branchCell, false)
			continue
		_cursor += _heading
		_fr["cursor"] = _cursor
		_fr["step"] = _step + 1


# mtpushframe .
func MtPushFrame(chain: int, depth: int, start: Vector2i, target: Vector2i, root: bool) -> void:
	var _phase := rng.randf() * TAU
	var _wobble := rng.randf_range(0.35, 0.6)
	var _limit := int(Vector2(target - start).length() * 1.8) + 8
	mtStack.append({
		"chain": chain,
		"depth": depth,
		"cursor": Vector2(start),
		"phase": _phase,
		"wobble": _wobble,
		"lastValid": Vector2i(-1, -1),
		"limit": _limit,
		"step": 0,
		"target": target,
		"root": root,
	})


# mtendframe .
func MtEndFrame(fr: Dictionary) -> void:
	mtStack.pop_back()
	if not bool(fr["root"]):
		return
	var _end: Vector2i = fr["lastValid"]
	if _end.x >= 0:
		mtEnds.append(_end)
	mtChainIndex += 1


# mtrock步进 .
func MtRockStep() -> void:
	var _work := MOUNTAIN_ROCK_CHUNK
	while _work > 0:
		if mtRockIndex >= mtRockTotal:
			mtStage = 3
			return
		mtRockIndex += 1
		_work -= 1
		var _cell := GEN.RandomLandCell(tiles, width, height, rng)
		if _cell.x < 0:
			continue
		tiles[_cell.y][_cell.x] = ADVENTURE_MODEL_DEFINE.ROCK
		mtResult.append({
			"id": "rock_%d" % mtResult.size(),
			"type": "rock",
			"x": _cell.x,
			"y": _cell.y,
			"variant": "group" if rng.randf() < 0.7 else "one",
		})


# mtcluster步进 .
func MtClusterStep() -> void:
	var _work := MOUNTAIN_CLUSTER_CHUNK
	while _work > 0:
		if not mtClusterActive:
			if mtClusterIndex >= mtClusterTotal:
				mtStage = 4
				return
			mtClusterIndex += 1
			var _start := GEN.RandomLandCell(tiles, width, height, rng)
			if _start.x < 0:
				continue
			mtClusterCursor = _start
			mtClusterSteps = rng.randi_range(2, 4)
			mtClusterActive = true
			continue
		_work -= 1
		var _cursor := mtClusterCursor
		if _cursor.x < 1 or _cursor.y < 1 or _cursor.x >= width - 1 or _cursor.y >= height - 1:
			mtClusterActive = false
			continue
		var _terrain := int(tiles[_cursor.y][_cursor.x])
		if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
			mtClusterActive = false
			continue
		tiles[_cursor.y][_cursor.x] = ADVENTURE_MODEL_DEFINE.ROCK
		mtResult.append({
			"id": "rock_%d" % mtResult.size(),
			"type": "rock",
			"x": _cursor.x,
			"y": _cursor.y,
			"variant": "group",
		})
		mtClusterCursor = _cursor + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
		mtClusterSteps -= 1
		if mtClusterSteps <= 0:
			mtClusterActive = false


# ------------------------------------------------------------------ >256² 分档：山口开凿（OpenMountainPassages 分步版）

# 步进mountainpassages .
func StepMountainPassages() -> void:
	match mpStage:
		0:
			LabelBegin()
			mpStage = 1
		1:
			if not LabelStep(PASSAGE_LABEL_CELLS):
				return
			if labGroups.size() <= 1:
				mpStage = 0
				mtStage = 5
				return
			var _main := 0
			for _i in range(labGroups.size()):
				if (labGroups[_i] as Array).size() > (labGroups[_main] as Array).size():
					_main = _i
			mpMain = _main
			var _total := width * height
			mpDist.resize(_total)
			mpDist.fill(-1)
			mpParent.resize(_total)
			mpParent.fill(-1)
			mpFrontier = []
			mpNext = []
			for _rawCell in labGroups[_main]:
				var _cell: Vector2i = _rawCell
				var _index := _cell.y * width + _cell.x
				mpDist[_index] = 0
				mpParent[_index] = _index
				mpFrontier.append(_index)
			mpHead = 0
			mpPocket = {}
			mpStage = 2
		2:
			MpBfsStep()
		3:
			MpCarveStep()
		_:
			MpObjectsStep()


## 0/1 代价 BFS：走陆地 0 代价（留在本层），走岩 1 代价（下一层），水不通行。
## 分层顺序与旧实现的前沿/下一前沿完全一致；每步 PASSAGE_BFS_CELLS 个出队格。
@warning_ignore("integer_division")
# mpbfs步进 .
func MpBfsStep() -> void:
	var _work := PASSAGE_BFS_CELLS
	while _work > 0:
		if mpHead >= mpFrontier.size():
			if mpNext.is_empty():
				MpBfsFinish()
				return
			var _prev: Array = mpFrontier
			mpFrontier = mpNext
			mpNext = _prev
			mpNext.clear()
			mpHead = 0
			continue
		var _index: int = mpFrontier[mpHead]
		mpHead += 1
		_work -= 1
		@warning_ignore("integer_division")
		var _cy := _index / width
		var _cx := _index - _cy * width
		var _depth := mpDist[_index]
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var _nx: int = _cx + (_dir as Vector2i).x
			var _ny: int = _cy + (_dir as Vector2i).y
			if _nx < 0 or _ny < 0 or _nx >= width or _ny >= height:
				continue
			var _nindex := _ny * width + _nx
			if mpDist[_nindex] >= 0:
				continue
			var _terrain := int(tiles[_ny][_nx])
			if _terrain == ADVENTURE_MODEL_DEFINE.WATER:
				continue
			var _rock := _terrain == ADVENTURE_MODEL_DEFINE.ROCK
			mpDist[_nindex] = _depth + (1 if _rock else 0)
			mpParent[_nindex] = _index
			if _rock:
				mpNext.append(_nindex)
				continue
			mpFrontier.append(_nindex)
			var _id := labLabel[_nindex]
			if _id >= 0 and _id != mpMain and not mpPocket.has(_id):
				mpPocket[_id] = Vector2i(_nx, _ny)


# mpbfsfinish .
func MpBfsFinish() -> void:
	if mpPocket.is_empty():
		MpFree()
		mpStage = 0
		mtStage = 5
		return
	mpPocketKeys = mpPocket.keys()
	mpKeyIndex = 0
	mpActive = false
	mpCleared = {}
	mpStage = 3


## 回走 parent 链凿路：中心铺 ROAD、四邻 ROCK 清成 DIRT；每步 PASSAGE_CARVE_CHUNK 个链步。
@warning_ignore("integer_division")
# mpcarve步进 .
func MpCarveStep() -> void:
	var _work := PASSAGE_CARVE_CHUNK
	while _work > 0:
		if not mpActive:
			if mpKeyIndex >= mpPocketKeys.size():
				MpCarveFinish()
				return
			var _id: int = mpPocketKeys[mpKeyIndex]
			mpKeyIndex += 1
			mpCell = mpPocket[_id]
			mpGuard = 0
			mpActive = true
			continue
		if mpGuard >= 400:
			mpActive = false
			continue
		var _index := mpCell.y * width + mpCell.x
		if mpParent[_index] == _index:
			mpActive = false
			continue
		_work -= 1
		mpGuard += 1
		if int(tiles[mpCell.y][mpCell.x]) == ADVENTURE_MODEL_DEFINE.ROCK:
			tiles[mpCell.y][mpCell.x] = ADVENTURE_MODEL_DEFINE.ROAD
			mpCleared[mpCell] = true
			for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var _side: Vector2i = mpCell + _dir
				if _side.x < 1 or _side.y < 1 or _side.x >= width - 1 or _side.y >= height - 1:
					continue
				if int(tiles[_side.y][_side.x]) == ADVENTURE_MODEL_DEFINE.ROCK:
					tiles[_side.y][_side.x] = ADVENTURE_MODEL_DEFINE.DIRT
					mpCleared[_side] = true
		var _pindex := mpParent[_index]
		@warning_ignore("integer_division")
		var _py := _pindex / width
		mpCell = Vector2i(_pindex - _py * width, _py)


# mpcarvefinish .
func MpCarveFinish() -> void:
	if mpCleared.is_empty():
		MpFree()
		mpStage = 0
		mtStage = 5
		return
	mpKept = []
	mpObjIndex = 0
	mpStage = 4


# mp物件步进 .
func MpObjectsStep() -> void:
	var _work := PASSAGE_OBJECTS_CHUNK
	while _work > 0 and mpObjIndex < mtResult.size():
		var _obj: Dictionary = mtResult[mpObjIndex]
		mpObjIndex += 1
		_work -= 1
		if GEN.ObjectCoversCleared(_obj, mpCleared):
			continue
		mpKept.append(_obj)
	if mpObjIndex >= mtResult.size():
		mtResult = mpKept
		mpKept = []
		MpFree()
		mpStage = 0
		mtStage = 5


# mpfree .
func MpFree() -> void:
	mpDist = PackedInt32Array()
	mpParent = PackedInt32Array()
	mpFrontier = []
	mpNext = []
	mpPocket = {}
	mpPocketKeys = []
	mpCleared = {}


# ------------------------------------------------------------------ >256² 分档：seeds / zoneMap 拆步

# 步进seeds .
func StepSeeds() -> void:
	if not fast:
		# 城镇是最大的一类建筑，种子也要落在离水 3 格以外的陆地。
		var _seedLand: Array = []
		for _cell in land:
			if GEN.DryAround(tiles, width, height, _cell, 3):
				_seedLand.append(_cell)
		FinishSeeds(_seedLand)
		return
	match seedsStage:
		0:
			SeedsFieldCollect()
		1:
			SeedsFieldExpand()
		2:
			SeedsScan()
		_:
			seedsStage = 0
			NextPhase()


# 完成种子 .
func FinishSeeds(seedLand: Array) -> void:
	var _zoneLand: Array = self.seedLand if not self.seedLand.is_empty() else land
	zoneTarget = maxi(GEN.ZONE_MIN, int(round(float(_zoneLand.size()) / float(zoneLandCells))))
	zoneSeeds = GEN.PickZoneSeeds(_zoneLand, zoneTarget, rng)
	seedsStage = 0
	NextPhase()


# seedsfieldcollect .
func SeedsFieldCollect() -> void:
	var _total := width * height
	if wfDist.size() != _total:
		wfDist.resize(_total)
		wfDist.fill(-1)
		wfQueue.resize(_total)
		wfTail = 0
		wfRow = 0
	var _end := mini(wfRow + FIELD_ROWS, height)
	for _y in range(wfRow, _end):
		var _row: Array = tiles[_y]
		for _x in range(width):
			if int(_row[_x]) == ADVENTURE_MODEL_DEFINE.WATER:
				var _index := _y * width + _x
				wfDist[_index] = 0
				wfQueue[wfTail] = _index
				wfTail += 1
	wfRow = _end
	Status = "测算离水距离 %d%%" % clampi(int(100.0 * float(wfRow) / float(maxi(height, 1))), 0, 100)
	if wfRow >= height:
		seedsStage = 1
		wfHead = 0


# seedsfieldexpand .
func SeedsFieldExpand() -> void:
	var _end := mini(wfHead + FIELD_BFS_CHUNK, wfTail)
	while wfHead < _end:
		var _index := wfQueue[wfHead]
		wfHead += 1
		@warning_ignore("integer_division")
		var _cy := _index / width
		var _cx := _index - _cy * width
		var _nextDist := wfDist[_index] + 1
		for _dy in range(-1, 2):
			for _dx in range(-1, 2):
				if _dx == 0 and _dy == 0:
					continue
				var _nx := _cx + _dx
				var _ny := _cy + _dy
				if _nx < 0 or _ny < 0 or _nx >= width or _ny >= height:
					continue
				var _nindex := _ny * width + _nx
				if wfDist[_nindex] >= 0:
					continue
				wfDist[_nindex] = _nextDist
				wfQueue[wfTail] = _nindex
				wfTail += 1
	Status = "测算离水距离 %d%%" % clampi(int(100.0 * float(wfHead) / float(maxi(wfTail, 1))), 0, 100)
	if wfHead >= wfTail:
		seedsStage = 2
		index = 0
		seedLand = []


# seedsscan .
func SeedsScan() -> void:
	var _end := mini(index + SEEDS_CHUNK, land.size())
	for _i in range(index, _end):
		var _cell: Vector2i = land[_i]
		# 等价 Gen.DryAroundField(..., 3)：图外按水算，场内查离水距离场。
		if _cell.x < 3 or _cell.y < 3 or _cell.x >= width - 3 or _cell.y >= height - 3:
			continue
		if wfDist[_cell.y * width + _cell.x] <= 3:
			continue
		seedLand.append(_cell)
	index = _end
	if index >= land.size():
		var _seedLand: Array = seedLand
		_seedLand = []
		# 距离场不在这里释放：zoneMap 的离水 2 格过滤还要复用，ZoneEraseChunk 用完才放。
		FinishSeeds(_seedLand)


# 步进区域地图 .
func StepZoneMap() -> void:
	if not fast:
		zoneOf = GEN.ZoneMap(land, zoneSeeds)
		# 城镇 / 资源 / 守卫 / 宝箱 / 矿洞的落点都从这里取：只留离水 2 格以外的格子。
		# 以前所有建筑都禁止落水；以后真有水中建筑走 AdventureModelDefine.WATER_BUILDING_KEYS 白名单。
		for _cell in zoneOf.keys():
			if not GEN.DryAround(tiles, width, height, _cell, 2):
				zoneOf.erase(_cell)
		NextPhase()
		return
	match zoneStage:
		0:
			ZoneMapChunk()
		1:
			ZoneDictChunk()
		2:
			ZoneEraseChunk()
		3:
			ZoneBucketsBuild()
		4:
			ZoneBucketsAssemble()
		_:
			zoneStage = 0
			NextPhase()


# 小步 1,给陆格算最近区种子（同序同数学） .
func ZoneMapChunk() -> void:
	var _total := land.size()
	var _seedCount := zoneSeeds.size()
	var _seedX := PackedInt32Array()
	var _seedY := PackedInt32Array()
	_seedX.resize(_seedCount)
	_seedY.resize(_seedCount)
	for _i in range(_seedCount):
		_seedX[_i] = (zoneSeeds[_i] as Vector2i).x
		_seedY[_i] = (zoneSeeds[_i] as Vector2i).y
	var _workers := clampi(OS.get_processor_count() - 2, 1, 16)
	@warning_ignore("integer_division")
	_workers = mini(_workers, maxi(1, _total / 32768))
	if _workers <= 1 or _total < 32768:
		zoneIds = ZoneMapWorker(0, _total, _seedX, _seedY)
	else:
		var _per := int(ceil(float(_total) / float(_workers)))
		var _threads: Array = []
		var _startFailed := false
		for _w in range(_workers):
			var _start := _w * _per
			if _start >= _total:
				break
			var _end := mini(_total, _start + _per)
			var _thread := Thread.new()
			if _thread.start(ZoneMapWorker.bind(_start, _end, _seedX, _seedY)) != OK:
				_startFailed = true
				break
			_threads.append(_thread)
		if _startFailed:
			for _thread in _threads:
				_thread.wait_to_finish()
			zoneIds = ZoneMapWorker(0, _total, _seedX, _seedY)
		else:
			var _merged := PackedInt32Array()
			for _thread in _threads:
				var _part: PackedInt32Array = _thread.wait_to_finish()
				_merged.append_array(_part)
			zoneIds = _merged
	zoneCursor = _total
	PhaseProgress(1.0)
	Status = "陆格分区 %d/%d" % [_total, _total]
	zoneStage = 1
	zoneCursor = 0


# 区域地图worker .
func ZoneMapWorker(start: int, end: int, seedX: PackedInt32Array, seedY: PackedInt32Array) -> PackedInt32Array:
	var _part := PackedInt32Array()
	_part.resize(end - start)
	var _seedCount := seedX.size()
	for _i in range(start, end):
		var _cell: Vector2i = land[_i]
		var _best := 0
		var _bestDistance := 999999
		for _s in range(_seedCount):
			var _dx: int = _cell.x - seedX[_s]
			var _dy: int = _cell.y - seedY[_s]
			var _distance := _dx * _dx + _dy * _dy
			if _distance < _bestDistance:
				_bestDistance = _distance
				_best = _s
		_part[_i - start] = _best
	return _part


# 区域dictchunk .
func ZoneDictChunk() -> void:
	var _end := mini(zoneCursor + ZONE_CHUNK, land.size())
	for _i in range(zoneCursor, _end):
		zoneOf[land[_i]] = zoneIds[_i]
	zoneCursor = _end
	if zoneCursor >= land.size():
		zoneIds = PackedInt32Array()
		zoneKeys = zoneOf.keys()
		zoneStage = 2
		zoneCursor = 0


# 区域erasechunk .
func ZoneEraseChunk() -> void:
	var _end := mini(zoneCursor + ERASE_CHUNK, zoneKeys.size())
	for _i in range(zoneCursor, _end):
		var _cell: Vector2i = zoneKeys[_i]
		# 等价 Gen.DryAroundField(..., 2)：图外按水算，场内查离水距离场。
		if _cell.x < 2 or _cell.y < 2 or _cell.x >= width - 2 or _cell.y >= height - 2 \
				or wfDist[_cell.y * width + _cell.x] <= 2:
			zoneOf.erase(_cell)
	zoneCursor = _end
	if zoneCursor >= zoneKeys.size():
		# wfDist 留给 P_PLAYER_ZONE 复用（出生区打分只查场），到那里再释放。
		wfQueue = PackedInt32Array()
		zoneKeys = []
		zoneStage = 3


# 区域bucketsbuild .
func ZoneBucketsBuild() -> void:
	if not zoneBucketsStarted:
		zoneBucketsStarted = true
		zoneKeys = zoneOf.keys()
		zoneCellsByZone = {}
		zoneBucketPos = {}
		zoneCursor = 0
	var _span := GEN.ZONE_POS_SPAN
	var _end := mini(zoneCursor + ZONE_CHUNK, zoneKeys.size())
	for _i in range(zoneCursor, _end):
		var _cell: Vector2i = zoneKeys[_i]
		var _zone := int(zoneOf[_cell])
		var _cells: Array = zoneCellsByZone.get(_zone, [])
		if _cells.is_empty():
			_cells = []
			zoneCellsByZone[_zone] = _cells
		_cells.append(_cell)
		zoneBucketPos[_cell] = _zone * _span + _cells.size() - 1
	zoneCursor = _end
	if zoneCursor < zoneKeys.size():
		return
	zoneStage = 4


# 区域bucketsassemble .
func ZoneBucketsAssemble() -> void:
	var _buckets: Dictionary = {}
	for _zone in zoneCellsByZone.keys():
		var _cells: Array = zoneCellsByZone[_zone]
		var _alive := PackedByteArray()
		_alive.resize(_cells.size())
		_alive.fill(1)
		_buckets[_zone] = {"cells": _cells, "alive": _alive, "count": _cells.size()}
	zoneBuckets = _buckets
	zoneCellPos = zoneBucketPos
	zoneCellsByZone = {}
	zoneBucketPos = {}
	zoneKeys = []
	zoneBucketsStarted = false
	zoneCursor = 0
	zoneStage = 0
	NextPhase()


# 步进玩家区域 .
func StepPlayerZone() -> void:
	if not fast:
		PlayerZoneLegacy()
		return
	match pzStage:
		0:
			PlayerZoneBegin()
		1:
			PlayerZoneWaterStep()
		2:
			PlayerZoneScoreStep()
		_:
			pzStage = 0


# player区域legacy .
func PlayerZoneLegacy() -> void:
	playerOwners = ["blue", "red"] if players >= 2 else ["blue"]
	playerZones = []
	if players >= 2 and zoneSeeds.size() >= 2:
		var _bestPair := [0, 1]
		var _bestDistance := -1
		for _i in range(zoneSeeds.size()):
			for _j in range(_i + 1, zoneSeeds.size()):
				var _d: int = GEN.Chebyshev(zoneSeeds[_i], zoneSeeds[_j])
				if _d > _bestDistance:
					_bestDistance = _d
					_bestPair = [_i, _j]
		playerZones = _bestPair
	else:
		var _center := Vector2(float(width) * 0.5, float(height) * 0.5)
		waterCells = []
		for _y in range(height):
			for _x in range(width):
				if int(tiles[_y][_x]) == ADVENTURE_MODEL_DEFINE.WATER:
					waterCells.append(Vector2i(_x, _y))
		var _best := 0
		var _bestScore := -1
		var _bestWater := 1e18
		var _bestCenter := 1e18
		for _i in range(zoneSeeds.size()):
			var _seedCell: Vector2i = zoneSeeds[_i]
			var _nearestWater := 1e18
			var _waterScore := 0
			for _waterCell in waterCells:
				var _distance := GEN.Chebyshev(_seedCell, _waterCell)
				_nearestWater = minf(_nearestWater, float(_distance))
				if _distance <= 8:
					_waterScore += 1
			var _centerDistance := Vector2(_seedCell).distance_squared_to(_center)
			if waterCells.is_empty():
				_nearestWater = 0.0
				_waterScore = 0
			if _waterScore > _bestScore or (_waterScore == _bestScore and (_nearestWater < _bestWater or (is_equal_approx(_nearestWater, _bestWater) and _centerDistance < _bestCenter))):
				_bestScore = _waterScore
				_bestWater = _nearestWater
				_bestCenter = _centerDistance
				_best = _i
		playerZones = [_best]
	waterCells.clear()
	index = 0
	NextPhase()


# player区域begin .
func PlayerZoneBegin() -> void:
	playerOwners = ["blue", "red"] if players >= 2 else ["blue"]
	playerZones = []
	waterCells = []
	pzRow = 0
	pzIndex = 0
	pzBest = 0
	pzBestScore = -1
	pzBestWater = 1e18
	pzBestCenter = 1e18
	# P_SEEDS 的 8 邻 BFS 距离场就是切比雪夫离水距离：有场就不必再收集/扫描全部水格。
	pzUseField = wfDist.size() == width * height
	if players >= 2 and zoneSeeds.size() >= 2:
		var _bestPair := [0, 1]
		var _bestDistance := -1
		for _i in range(zoneSeeds.size()):
			for _j in range(_i + 1, zoneSeeds.size()):
				var _d: int = GEN.Chebyshev(zoneSeeds[_i], zoneSeeds[_j])
				if _d > _bestDistance:
					_bestDistance = _d
					_bestPair = [_i, _j]
		playerZones = _bestPair
		wfDist = PackedInt32Array()
		pzUseField = false
		pzStage = 0
		index = 0
		NextPhase()
		return
	pzStage = 2 if pzUseField else 1


# player区域water步进 .
func PlayerZoneWaterStep() -> void:
	var _end := mini(pzRow + PLAYER_ZONE_WATER_ROWS, height)
	for _y in range(pzRow, _end):
		var _row: Array = tiles[_y]
		for _x in range(width):
			if int(_row[_x]) == ADVENTURE_MODEL_DEFINE.WATER:
				waterCells.append(Vector2i(_x, _y))
	pzRow = _end
	if pzRow < height:
		return
	pzRow = 0
	pzStage = 2


# player区域score步进 .
func PlayerZoneScoreStep() -> void:
	if pzIndex >= zoneSeeds.size():
		playerZones = [pzBest]
		waterCells.clear()
		wfDist = PackedInt32Array()
		pzUseField = false
		pzIndex = 0
		pzStage = 0
		index = 0
		NextPhase()
		return
	var _center := Vector2(float(width) * 0.5, float(height) * 0.5)
	var _index := pzIndex
	var _seedCell: Vector2i = zoneSeeds[_index]
	pzIndex += 1
	var _nearestWater := 1e18
	var _waterScore := 0
	if pzUseField:
		# wfDist 就是切比雪夫离水距离：最近水直接查场；
		# 8 格内水数 = 以 seed 为中心的 17×17 窗口里数 WATER（切比雪夫 ≤8 正好是方框）。
		var _fieldDist := int(wfDist[_seedCell.y * width + _seedCell.x])
		if _fieldDist < 0:
			# 全图无水：与旧路径一致，按 0 距 / 0 面积参与比较。
			_nearestWater = 0.0
		else:
			_nearestWater = float(_fieldDist)
			var _x0 := maxi(0, _seedCell.x - 8)
			var _x1 := mini(width - 1, _seedCell.x + 8)
			var _y0 := maxi(0, _seedCell.y - 8)
			var _y1 := mini(height - 1, _seedCell.y + 8)
			for _wy in range(_y0, _y1 + 1):
				var _row: Array = tiles[_wy]
				for _wx in range(_x0, _x1 + 1):
					if int(_row[_wx]) == ADVENTURE_MODEL_DEFINE.WATER:
						_waterScore += 1
	else:
		for _waterCell in waterCells:
			var _distance := GEN.Chebyshev(_seedCell, _waterCell)
			_nearestWater = minf(_nearestWater, float(_distance))
			if _distance <= 8:
				_waterScore += 1
		if waterCells.is_empty():
			_nearestWater = 0.0
			_waterScore = 0
	var _centerDistance := Vector2(_seedCell).distance_squared_to(_center)
	if _waterScore > pzBestScore or (_waterScore == pzBestScore and (_nearestWater < pzBestWater or (is_equal_approx(_nearestWater, pzBestWater) and _centerDistance < pzBestCenter))):
		pzBestScore = _waterScore
		pzBestWater = _nearestWater
		pzBestCenter = _centerDistance
		pzBest = _index


# 生成期山/石立绘占地,格 -> 压着它的山/石锚点数组 .
func RebuildRockCover(includePending: bool) -> void:
	rockCover.clear()
	var _seen: Dictionary = {}
	var _lists: Array = [objects]
	if includePending:
		_lists.append(mountainObjects)
	for _rawList in _lists:
		for _raw in _rawList:
			if not (_raw is Dictionary):
				continue
			var _obj: Dictionary = _raw
			var _type := str(_obj.get("type", ""))
			if _type != "mountain" and _type != "rock":
				continue
			var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
			var _dedup := "%s@%d,%d" % [str(_obj.get("id", "")), _anchor.x, _anchor.y]
			if _seen.has(_dedup):
				continue
			_seen[_dedup] = true
			var _offsets: Array = GEN.MassFootprintOf(_type,
					str(_obj.get("variant", "big" if _type == "mountain" else "one")))
			for _rawOff in _offsets:
				var _at: Vector2i = _anchor + (_rawOff as Vector2i)
				if _at.x < 0 or _at.y < 0 or _at.x >= width or _at.y >= height:
					continue
				var _bucket: Array = rockCover.get(_at, [])
				_bucket.append(_anchor)
				rockCover[_at] = _bucket
	GEN.SetRockCover(rockCover)


# 步进playertowns .
func StepPlayerTowns() -> void:
	# 城镇/配楼的整块占地（红格+蓝格+交互点）不许压山/石立绘：先把山石 footprint
	# 灌给生成器。山石对象还没并进 objects（P_ROADS 才并），要连 mountainObjects 一起收。
	if index == 0:
		RebuildRockCover(true)
	if index >= playerOwners.size():
		index = 0
		NextPhase()
		return
	var _zoneIndex := int(playerZones[index]) if index < playerZones.size() else index
	var _owner := str(playerOwners[index])
	var _town := GEN.PlaceTown(tiles, width, height, zoneOf, objects, occupied, _zoneIndex, _owner, zoneSeeds, rng, true, zoneBuckets, zoneCellPos, reservedBlocked, reservedWalk, interactShapes)
	index += 1
	PhaseProgress(float(index) / float(maxi(playerOwners.size(), 1)))
	if _town.is_empty():
		return
	var _heroCell := GEN.FreeNeighbor(_town["x"], _town["y"], width, height, landSet, occupied)
	if _heroCell.x >= 0:
		occupied[_heroCell] = "hero_" + _owner
	starts.append({
		"owner": _owner,
		"town": str(_town["id"]),
		"hero": {"x": _heroCell.x, "y": _heroCell.y},
	})


# 步进中立town .
func StepNeutralTown() -> void:
	var _neutralZone := -1
	for _i in range(zoneSeeds.size()):
		if not playerZones.has(_i):
			_neutralZone = _i
			break
	if _neutralZone >= 0:
		GEN.PlaceTown(tiles, width, height, zoneOf, objects, occupied, _neutralZone, "", zoneSeeds, rng, false, zoneBuckets, zoneCellPos, reservedBlocked, reservedWalk, interactShapes)
	NextPhase()


# 步进fallbacktowns .
func StepFallbackTowns() -> void:
	var _townTotal := 0
	for _obj in objects:
		if str((_obj as Dictionary).get("type", "")) == "town":
			_townTotal += 1
	if _townTotal < 2:
		for _zi in range(zoneSeeds.size()):
			if playerZones.has(_zi):
				continue
			if not GEN.PlaceTown(tiles, width, height, zoneOf, objects, occupied, _zi, "", zoneSeeds, rng, false, zoneBuckets, zoneCellPos, reservedBlocked, reservedWalk, interactShapes).is_empty():
				break
	NextPhase()


# 必刷怪,种类/等级区间来自编辑器清单，落点仍随机 .
func PlaceFixedMonsters() -> void:
	if fixedMonsters.is_empty():
		return
	var _zoneCount := maxi(zoneSeeds.size(), 1)
	var _nextZone := 0
	for _raw in fixedMonsters:
		if not (_raw is Dictionary):
			continue
		var _entry: Dictionary = _raw
		var _selection := str(_entry.get("enemyId", "")).strip_edges()
		if _selection.is_empty():
			continue
		var _enemyId := ResolveLeaderTag(_selection)
		var _levelMin := maxi(1, int(_entry.get("levelMin", _entry.get("level", 1))))
		var _levelMax := maxi(_levelMin, int(_entry.get("levelMax", _entry.get("level", _levelMin))))
		var _countMin := maxi(1, int(_entry.get("countMin", _entry.get("count", 1))))
		var _countMax := maxi(_countMin, int(_entry.get("countMax", _entry.get("count", _countMin))))
		# 有效刷新频率：行覆盖 >0 用覆盖，否则用模板默认（0 = 不补）。
		var _respawn := maxi(0, int(_entry.get("respawnDays", 0)))
		if _respawn <= 0:
			_respawn = monsterRespawnDays
		var _count := rng.randi_range(_countMin, _countMax)
		for _i in range(_count):
			var _cell := Vector2i(-1, -1)
			var _placedZone := -1
			# 落点干净判据（树/山石立绘/红格）会淘汰不少候选：按区轮转多试几轮再放弃，
			# 小图上只试"区数"次会把固定怪直接刷丢。
			for _attempt in range(_zoneCount * 4):
				var _zone := (_nextZone + _attempt) % _zoneCount
				var _candidate := GEN.RandomZoneCell(zoneOf, _zone, zoneSeeds, rng,
					occupied, zoneBuckets, zoneCellPos)
				# 落点干净才收：物件锚点/预约红格/山石立绘足迹/森林树格都不许站（2026-11-14）。
				if _candidate.x >= 0 and MonsterSpotOk(_candidate):
					_cell = _candidate
					_placedZone = _zone
					break
			if _placedZone < 0:
				break
			_nextZone = (_placedZone + 1) % _zoneCount
			var _obj := {
				"id": "monster_%d" % objects.size(),
				"type": "monster",
				"x": _cell.x,
				"y": _cell.y,
				"zone": _placedZone,
				"name": EnemyName(_enemyId),
				"fixed": true,
				"enemyId": _enemyId,
				"level": RollMonsterLevel(_levelMin, _levelMax),
				"respawnDays": _respawn,
			}
			ADVENTURE_MODEL_DEFINE.CopyMonsterMeta(_obj, _entry)
			# 必刷怪同样按队伍刷：队员配置随物件带走。
			_obj["teamId"] = "fixed_%d_%d" % [seed, objects.size()]
			_obj["teamKind"] = "enemy"
			_obj["teamLeader"] = true
			_obj["team"] = TeamOfSelection(_selection)
			objects.append(_obj)
			occupied[_cell] = _obj["id"]


# normalizeroster .
func NormalizeRoster(raw: Variant) -> Array:
	var _out: Array = []
	if not (raw is Array):
		return _out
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
			"respawnDays": maxi(0, int(_row.get("respawnDays", 0))),
		}
		ADVENTURE_MODEL_DEFINE.CopyMonsterMeta(_normalized, _row)
		_out.append(_normalized)
	return _out


# 步进kinds .
func StepKinds() -> void:
	# 城镇/配楼的整块占地先登记：资源点与宝箱抽格时必须避开。
	if not shapesReserved:
		ReserveAllShapes()
		shapesReserved = true
	if zone >= zoneSeeds.size():
		FlushChestQueue()
		NextPhase()
		return
	if kind == 0:
		var _resourceCount := rng.randi_range(1, 2) * poiScale
		GEN.PlaceKind(tiles, width, height, zoneOf, objects, occupied, zone, zoneSeeds, rng, "resource", _resourceCount, zoneBuckets, zoneCellPos, reservedBlocked)
		kind = 1
	else:
		if zone % 2 == 0:
			PlaceZoneChest()
		zone += 1
		kind = 0
	PhaseProgress(float(zone) / float(maxi(zoneSeeds.size(), 1)))
	Status = "布置资源点与宝箱 %d/%d" % [mini(zone + 1, zoneSeeds.size()), zoneSeeds.size()]


# 每偶数区一只宝箱,模板配了宝箱行就按队列逐个放 .
func PlaceZoneChest() -> void:
	if not chestQueue.is_empty():
		PlaceChestOne(chestQueue.pop_front())
		return
	if templateChestConfigured:
		return
	var _first := objects.size()
	GEN.PlaceKind(tiles, width, height, zoneOf, objects, occupied, zone, zoneSeeds, rng, "chest", poiScale, zoneBuckets, zoneCellPos, reservedBlocked)
	AssignDefaultChestDefs(_first)


# 模板配的宝箱比偶数区多时，收尾把剩余的集中在最后一个区放完 .
func FlushChestQueue() -> void:
	while not chestQueue.is_empty():
		PlaceChestOne(chestQueue.pop_front())


# placechestone .
func PlaceChestOne(placement: Dictionary) -> void:
	var _zoneIndex := mini(zone, zoneSeeds.size() - 1)
	var _first := objects.size()
	GEN.PlaceKind(tiles, width, height, zoneOf, objects, occupied, _zoneIndex, zoneSeeds, rng, "chest", 1, zoneBuckets, zoneCellPos, reservedBlocked)
	if objects.size() <= _first:
		return
	ApplyChestDef(objects[objects.size() - 1], str(placement.get("chestId", "")), placement.get("rewards", []))


# expandchestplacements .
func ExpandChestPlacements(rawList: Variant) -> Array:
	var _out: Array = []
	if not (rawList is Array):
		return _out
	for _raw in (rawList as Array):
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		var _chestId := str(_row.get("chestId", "")).strip_edges()
		if _chestId.is_empty():
			continue
		templateChestConfigured = true
		var _rewards: Array = []
		if _row.get("rewards") is Array:
			_rewards = (_row.get("rewards") as Array).duplicate(true)
		for _i in range(maxi(0, int(_row.get("count", 1)))):
			_out.append({"chestId": _chestId, "rewards": _rewards})
	return _out


# assigndefaultchestdefs .
func AssignDefaultChestDefs(fromIndex: int) -> void:
	var _rows := LoadChestRows()
	if _rows.is_empty():
		return
	for _i in range(fromIndex, objects.size()):
		if not (objects[_i] is Dictionary):
			continue
		var _obj: Dictionary = objects[_i]
		if str(_obj.get("type", "")) != "chest":
			continue
		var _cell := Vector2i(int(_obj.get("x", 0)), int(_obj.get("y", 0)))
		var _pick := (absi(_cell.x * 73856093) ^ absi(_cell.y * 19349663)) % _rows.size()
		ApplyChestDef(_obj, ChestRowKey(_rows[_pick]))


# applychest定义 .
func ApplyChestDef(obj: Dictionary, chestId: String, rewards: Variant = []) -> void:
	if chestId.is_empty():
		return
	var _params: Dictionary = obj.get("params", {}) if obj.get("params") is Dictionary else {}
	_params["chestId"] = chestId
	if rewards is Array and not (rewards as Array).is_empty():
		_params["rewards"] = (rewards as Array).duplicate(true)
	obj["params"] = _params
	var _rowName := str(ChestRowOf(chestId).get("name", "")).strip_edges()
	if not _rowName.is_empty():
		obj["name"] = _rowName


# chestrowkey .
static func ChestRowKey(row: Dictionary) -> String:
	var _key := str(row.get("tag", "")).strip_edges()
	if _key.is_empty():
		_key = str(row.get("name", "")).strip_edges()
	return _key


# chestrow的 .
func ChestRowOf(chestId: String) -> Dictionary:
	for _raw in LoadChestRows():
		if _raw is Dictionary and ChestRowKey(_raw) == chestId:
			return _raw
	return {}


# loadchestrows .
func LoadChestRows() -> Array:
	if chestRowsLoaded:
		return chestRows
	chestRowsLoaded = true
	if not FileAccess.file_exists(CHESTS_PATH):
		return chestRows
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CHESTS_PATH))
	var _rows: Array = []
	if _parsed is Array:
		_rows = _parsed
	elif _parsed is Dictionary:
		_rows = [_parsed]
	for _raw in _rows:
		if _raw is Dictionary:
			chestRows.append(_raw)
	return chestRows


# 三档只在这里切怪，和面板上的显示口径一一对应,, 随机档=只按每区公式摇，两份清单都不参与（清单在面板上也只在部分随机/固定档露出） .
func StepMonsters() -> void:
	FinalizeTerrain()
	BuildVillageBlocked()
	BuildMonsterArtBlocked()
	if contentMode == "random":
		PlaceFormulaMonsters()
		return
	PlaceFixedMonsters()
	if not monsterRoster.is_empty():
		PlaceRosterMonsters()
		return
	if contentMode == "fixed":
		return
	PlaceFormulaMonsters()


# buildvillage受阻 .
func BuildVillageBlocked() -> void:
	villageBlocked.clear()
	# 每座城镇单独算包围盒：城中心 + 配楼 + 大门，外扩 VILLAGE_MARGIN。
	# 不能把所有城取一个总 min/max——两座城之间的整片野外会被一起禁掉。
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "town":
			continue
		var _minCell := Vector2i(1 << 30, 1 << 30)
		var _maxCell := Vector2i(-(1 << 30), -(1 << 30))
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _cell.x < 0:
			continue
		_minCell.x = mini(_minCell.x, _cell.x)
		_minCell.y = mini(_minCell.y, _cell.y)
		_maxCell.x = maxi(_maxCell.x, _cell.x)
		_maxCell.y = maxi(_maxCell.y, _cell.y)
		var _cluster: Variant = _obj.get("cluster", [])
		if _cluster is Array:
			for _rawCell in _cluster:
				if _rawCell is Vector2i:
					var _clusterCell: Vector2i = _rawCell
					_minCell.x = mini(_minCell.x, _clusterCell.x)
					_minCell.y = mini(_minCell.y, _clusterCell.y)
					_maxCell.x = maxi(_maxCell.x, _clusterCell.x)
					_maxCell.y = maxi(_maxCell.y, _clusterCell.y)
		var _gate: Variant = _obj.get("gate", null)
		if _gate is Vector2i:
			var _gateCell: Vector2i = _gate
			_minCell.x = mini(_minCell.x, _gateCell.x)
			_minCell.y = mini(_minCell.y, _gateCell.y)
			_maxCell.x = maxi(_maxCell.x, _gateCell.x)
			_maxCell.y = maxi(_maxCell.y, _gateCell.y)
		var _from := Vector2i(maxi(_minCell.x - VILLAGE_MARGIN, 0),
			maxi(_minCell.y - VILLAGE_MARGIN, 0))
		var _to := Vector2i(mini(_maxCell.x + VILLAGE_MARGIN, width - 1),
			mini(_maxCell.y + VILLAGE_MARGIN, height - 1))
		for _y in range(_from.y, _to.y + 1):
			for _x in range(_from.x, _to.x + 1):
				villageBlocked[Vector2i(_x, _y)] = true
	# 固定位置的村庄组：锚点已定，整盒先禁；随机组落位后由 StripVillageGroupMonsters 统一清。
	for _rawDef in groups:
		if not (_rawDef is Dictionary):
			continue
		var _def: Dictionary = _rawDef
		if not bool(_def.get("fixed", false)) or not GEN.GroupIsSettlement(_def):
			continue
		var _anchor := Vector2i(int(_def.get("x", -1)), int(_def.get("y", -1)))
		if _anchor.x < 0 or _anchor.y < 0:
			continue
		var _rect := Rect2i(_anchor, GEN.GroupBoxSize(_def, interactShapes)).grow(VILLAGE_MARGIN)
		for _y in range(maxi(_rect.position.y, 0), mini(_rect.end.y, height)):
			for _x in range(maxi(_rect.position.x, 0), mini(_rect.end.x, width)):
				villageBlocked[Vector2i(_x, _y)] = true


# 怪落点占地索引,山/石的立绘足迹（按品种的占地表展开） .
func BuildMonsterArtBlocked() -> void:
	monsterArtBlocked.clear()
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _objType := str(_obj.get("type", ""))
		if _objType != "mountain" and _objType != "rock":
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _anchor.x < 0:
			continue
		var _variant := str(_obj.get("variant", "big" if _objType == "mountain" else "one"))
		for _rawOff in GEN.MassFootprintOf(_objType, _variant):
			monsterArtBlocked[_anchor + (_rawOff as Vector2i)] = true


# 怪落点是否干净,不被物件锚点/预约红格占,不在山石立绘足迹上,不在森林树格上 .
func MonsterSpotOk(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.y >= tiles.size():
		return false
	var _row: Array = tiles[cell.y]
	if cell.x >= _row.size():
		return false
	var _terrain := int(_row[cell.x])
	if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
		return false
	if occupied.has(cell) or reservedBlocked.has(cell) or monsterArtBlocked.has(cell):
		return false
	if villageBlocked.has(cell):
		return false
	return WORLD_LOGIC.ForestTreeHashOf(int(_row[cell.x]), cell) < 0


# 按区公式摇怪,数量 = 单区基数 × 区缩放 × 总量倍率（基数默认 2，编辑器可调） .
func PlaceFormulaMonsters() -> void:
	var _monsterCount := int(round(float(monsterBase) * poiScale * monsterDensity))
	if _monsterCount <= 0:
		return
	var _pool := EnemyPoolRows()
	if _pool.is_empty():
		return
	# 单独一条摇种类的随机流：不干扰 rng，其他物件/地形逐格不变。
	var _pick := RandomNumberGenerator.new()
	_pick.seed = seed ^ 0x5f3759df
	# 村庄包围区并进 extraBlocked：公式怪也不落村里；单体野外建筑不在此集合。
	var _extraBlocked := monsterArtBlocked
	if not villageBlocked.is_empty():
		_extraBlocked = monsterArtBlocked.duplicate()
		for _rawCell in villageBlocked.keys():
			_extraBlocked[_rawCell] = true
	# 每条队伍在世界里只落一个物件（队长）；队员只在战斗里展开。
	for _zone in range(zoneSeeds.size()):
		var _start := objects.size()
		GEN.PlaceKind(tiles, width, height, zoneOf, objects, occupied, _zone, zoneSeeds, rng, "monster", _monsterCount, zoneBuckets, zoneCellPos, reservedBlocked, _extraBlocked, true)
		# 公式怪一律带模板默认刷新频率（0 = 不补）；enemy/level 仍只在敌人表非空时才摇。
		for _i in range(_start, objects.size()):
			var _obj: Dictionary = objects[_i]
			if str(_obj.get("type", "")) != "monster":
				continue
			_obj["respawnDays"] = monsterRespawnDays
		var _leaders: Array = []
		for _i in range(_start, objects.size()):
			var _obj: Dictionary = objects[_i]
			if str(_obj.get("type", "")) == "monster":
				_leaders.append(_obj)
		for _leaderIndex in range(_leaders.size()):
			var _leader: Dictionary = _leaders[_leaderIndex]
			var _row: Dictionary = _pool[_pick.randi_range(0, _pool.size() - 1)]
			AssignEnemy(_leader, _row)
			# 世界里只画队长的立绘；队员配置随物件带走，战斗时再展开。
			_leader["teamId"] = "wild_%d_%d_%d" % [seed, _zone, _leaderIndex]
			_leader["teamKind"] = "enemy"
			_leader["teamLeader"] = true
			_leader["team"] = _row.get("team", {})


# assignenemy .
func AssignEnemy(obj: Dictionary, row: Dictionary) -> void:
	var _enemyId := str(row.get("enemyId", ""))
	obj["enemyId"] = _enemyId
	var _rowLevel := int(row.get("level", 1))
	obj["level"] = RollMonsterLevel(_rowLevel, _rowLevel)
	# 名字跟着身份走：PlaceKind 造怪时身份还没摇出来，这里补回真名。
	obj["name"] = EnemyName(_enemyId)


# roll怪物level .
func RollMonsterLevel(levelMin: int, levelMax: int) -> int:
	# 图级怪物等级上下限（1~99，缺省 1~99）：动态结果与静态结果都夹在这里。
	var _lo := monsterLevelMin if monsterLevelMin > 0 else 1
	var _hi := monsterLevelMax if monsterLevelMax > 0 else 65535
	_hi = maxi(_lo, _hi)
	if dynamicLevelBase > 0:
		return clampi(dynamicLevelBase + rng.randi_range(-dynamicLevelSpread, dynamicLevelSpread), _lo, _hi)
	if monsterLevelMin > 0:
		return rng.randi_range(_lo, _hi)
	return rng.randi_range(maxi(1, levelMin), maxi(maxi(1, levelMin), levelMax))


# enemypoolrows .
func EnemyPoolRows() -> Array:
	if enemyPoolLoaded:
		return enemyPool
	enemyPoolLoaded = true
	if not FileAccess.file_exists(ENEMIES_PATH):
		return enemyPool
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ENEMIES_PATH))
	if not (_parsed is Array):
		return enemyPool
	var _characters := CharacterRows()
	for _raw in _parsed:
		if not (_raw is Dictionary):
			continue
		var _team: Dictionary = _raw
		var _leaderTag := str(_team.get("leader", _team.get("tag", _team.get("id", "")))).strip_edges()
		if _leaderTag.is_empty():
			continue
		var _leader := CharacterOf(_characters, _leaderTag)
		if _leader.is_empty():
			_leader = _team
		enemyPool.append({
			"enemyId": str(_leader.get("tag", _leaderTag)),
			"level": maxi(1, int(_leader.get("level", _team.get("level", 1)))),
			"name": str(_leader.get("name", _team.get("name", ""))),
			"team": {
				"id": str(_team.get("tag", _team.get("id", ""))),
				"members": _team.get("members", []),
				"mode": str(_team.get("memberMode", "fixed")),
				"min": int(_team.get("memberMin", 1)),
				"max": int(_team.get("memberMax", 1)),
				"waves": _team.get("waves", []),
			},
		})
	return enemyPool


# 角色表原始行（怪物数据已从敌人表搬到这里） .
func CharacterRows() -> Array:
	if characterTableLoaded:
		return characterTable
	characterTableLoaded = true
	if FileAccess.file_exists(HEROES_PATH):
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(HEROES_PATH))
		if _parsed is Array:
			characterTable = _parsed
	return characterTable


# 选人的 .
func CharacterOf(rows: Array, tag: String) -> Dictionary:
	for _raw in rows:
		if _raw is Dictionary:
			var _row: Dictionary = _raw
			for _key in ["tag", "name", "id"]:
				if str(_row.get(_key, "")) == tag:
					return _row
	return {}


# enemy名字 .
func EnemyName(enemyId: String) -> String:
	return GEN.EnemyName(EnemyTableRows(), enemyId)


# enemytablerows .
func EnemyTableRows() -> Array:
	var _rows: Array = []
	for _entry in EnemyPoolRows():
		_rows.append({"tag": str(_entry.get("enemyId", "")), "name": str(_entry.get("name", ""))})
	return _rows


# 出图前的地形收尾,矿洞门前清山/裸岩改土,沾水山兜底清扫,山脉缝合 .
func FinalizeTerrain() -> void:
	ClearMineDoors()
	# 出图前的兜底清扫：不论哪一步把水挖到了山旁，最后再剔一遍"3×3 沾水"的山，
	# 保证山脉永不落水（石头不在此列，礁石本来就长在水里）。
	var _swept: Array = []
	for _obj in objects:
		if str((_obj as Dictionary).get("type", "")) != "mountain":
			_swept.append(_obj)
			continue
		if GEN.DryRing(tiles, width, height, Vector2i(int((_obj as Dictionary)["x"]), int((_obj as Dictionary)["y"]))):
			_swept.append(_obj)
	objects = _swept
	# 山脉缝合是出图前最后一道几何：前面每一道删山的工序（湖、山口、路边净空、矿洞改山、
	# 清起点、沾水清扫）都可能把团与团之间重新拉近，这里按"团"补平，画面上不留窄缝。
	# 间距取面板"山脉缝合"，补完再数 counts，counts 才和 tiles 对得上。
	GEN.MergeMountainGroups(tiles, width, height, objects,
		int(options.get("ridgeMergeGap", GEN.RIDGE_MERGE_GAP_DEFAULT)),
		GEN.RidgeSealKeepClear(tiles, width, height, starts, objects, interactShapes))
	# 缝合是照着"别留窄缝"补的，补满之后可能把某个山窝圈死。补完再凿一次山口：
	# 这一步只对"被山围住、走不到主大陆的小块"动手，连得通就什么都不做；
	# 顺序必须是 缝合 -> 山口，反过来山口会被缝合重新填上（11-05：缝合间距调到 4 之后出过 2 块可行走区）。
	GEN.OpenMountainPassages(tiles, width, height, objects)


# 允许怪清单,每条自己带数量区间，先摇条目数量 .
func PlaceRosterMonsters() -> void:
	var _zoneCount := maxi(zoneSeeds.size(), 1)
	var _nextZone := 0
	for _raw in monsterRoster:
		if not (_raw is Dictionary):
			continue
		var _entry: Dictionary = _raw
		var _selection := str(_entry.get("enemyId", "")).strip_edges()
		if _selection.is_empty():
			continue
		var _enemyId := ResolveLeaderTag(_selection)
		var _levelMin := maxi(1, int(_entry.get("levelMin", 1)))
		var _levelMax := maxi(_levelMin, int(_entry.get("levelMax", _levelMin)))
		var _countMin := maxi(1, int(_entry.get("countMin", 1)))
		var _countMax := maxi(_countMin, int(_entry.get("countMax", _countMin)))
		# 有效刷新频率：行覆盖 >0 用覆盖，否则用模板默认（0 = 不补）。
		var _respawn := maxi(0, int(_entry.get("respawnDays", 0)))
		if _respawn <= 0:
			_respawn = monsterRespawnDays
		var _count := rng.randi_range(_countMin, _countMax)
		if contentMode != "fixed":
			_count = int(round(float(_count) * monsterDensity))
		if _count <= 0:
			continue
		for _unit in range(_count):
			var _cell := Vector2i(-1, -1)
			var _placedZone := -1
			# 同必刷：干净判据会淘汰候选，小图按区轮转多试几轮再放弃。
			for _attempt in range(_zoneCount * 4):
				var _zone := (_nextZone + _attempt) % _zoneCount
				var _candidate := GEN.RandomZoneCell(zoneOf, _zone, zoneSeeds, rng,
					occupied, zoneBuckets, zoneCellPos)
				# 落点干净才收：物件锚点/预约红格/山石立绘足迹/森林树格都不许站（2026-11-14）。
				if _candidate.x >= 0 and MonsterSpotOk(_candidate):
					_cell = _candidate
					_placedZone = _zone
					break
			if _placedZone < 0:
				break
			_nextZone = (_placedZone + 1) % _zoneCount
			var _leader := MakeRosterMonster(_cell, _placedZone, _enemyId, RollMonsterLevel(_levelMin, _levelMax), _respawn, _entry)
			# 允许怪清单也按队伍刷：世界只落队长，队员配置随物件带走。
			_leader["teamId"] = "roster_%d_%d" % [seed, objects.size()]
			_leader["teamKind"] = str(_entry.get("teamKind", "enemy"))
			_leader["teamLeader"] = true
			_leader["team"] = TeamOfSelection(_selection)
			objects.append(_leader)
			occupied[_cell] = _leader["id"]


# 队伍forleader .
func TeamForLeader(leaderTag: String) -> Dictionary:
	for _entry in EnemyPoolRows():
		if str(_entry.get("enemyId", "")) == leaderTag:
			return _entry.get("team", {})
	return {}


# 队伍rowlist .
func TeamRowList() -> Array:
	if teamRowsLoaded:
		return teamRows
	teamRowsLoaded = true
	if FileAccess.file_exists(ENEMIES_PATH):
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ENEMIES_PATH))
		if _parsed is Array:
			teamRows = _parsed
	return teamRows


# 队伍row的 .
func TeamRowOf(tag: String) -> Dictionary:
	for _raw in TeamRowList():
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		for _key in ["tag", "name", "id"]:
			if str(_row.get(_key, "")) == tag:
				return _row
	return {}


# resolveleadertag .
func ResolveLeaderTag(selection: String) -> String:
	var _team := TeamRowOf(selection)
	if _team.is_empty():
		return selection
	return str(_team.get("leader", selection)).strip_edges()


# 清单里的写法 → 队伍配置 .
func TeamOfSelection(selection: String) -> Dictionary:
	var _team := TeamRowOf(selection)
	if not _team.is_empty():
		return {
			"id": str(_team.get("tag", selection)),
			"members": _team.get("members", []),
			"mode": str(_team.get("memberMode", "fixed")),
			"min": int(_team.get("memberMin", 1)),
			"max": int(_team.get("memberMax", 1)),
			"waves": _team.get("waves", []),
		}
	return TeamForLeader(selection)


# 制作roster怪物 .
func MakeRosterMonster(cell: Vector2i, zone: int, enemyId: String, level: int,
		respawn: int, entry: Dictionary) -> Dictionary:
	var _obj := {
		"id": "monster_%d" % objects.size(),
		"type": "monster",
		"x": cell.x,
		"y": cell.y,
		"zone": zone,
		"name": EnemyName(enemyId),
		"enemyId": enemyId,
		"level": level,
		"respawnDays": respawn,
	}
	ADVENTURE_MODEL_DEFINE.CopyMonsterMeta(_obj, entry)
	return _obj


# 步进mines .
func StepMines() -> void:
	if not mineSetupDone:
		ReserveAllShapes()
		# 矿洞 fallback 落点走 Gen.ShapeFits，先把山石 footprint 灌进去。
		RebuildRockCover(false)
		var _artBlocked: Dictionary = {}
		for _obj in objects:
			var _objType := str((_obj as Dictionary).get("type", ""))
			if _objType != "mountain" and _objType != "rock":
				continue
			var _occupiedCell := Vector2i(int((_obj as Dictionary)["x"]), int((_obj as Dictionary)["y"]))
			_artBlocked[_occupiedCell] = true
			# 只有山脉（variant=big）算"有山"：土丘/山丘（hill）不配矿洞，也不给矿洞当靠山。
			if _objType == "mountain" and str((_obj as Dictionary).get("variant", "big")) == "big":
				mineMountains[_occupiedCell] = _obj
		mineTerrainIds.clear()
		for _raw in objects:
			if _raw is Dictionary:
				var _terrainType := str((_raw as Dictionary).get("type", ""))
				if _terrainType == "mountain" or _terrainType == "rock":
					mineTerrainIds[str((_raw as Dictionary).get("id", ""))] = true
		mineSpots = GEN.CollectRidgeMineSpots(zoneOf, mineMountains, tiles, width, height, _artBlocked)
		mineSpots = FilterMineSpots(mineSpots)
		# 每区座数 = 面板填的「每区矿数」，不再乘区缩放——缩放会让大图上填 1 实出 4 座，
		# 正是"矿连成一片像山脉"的来源。基数 0 = 不出矿。
		minePerZone = mineBase
		zone = 0
		mineSetupDone = true
	if zone >= zoneSeeds.size():
		NextPhase()
		return
	var _mountainByCell := mineMountains
	var _ridgeSpots := mineSpots
	var _placedMines := minePlaced
	var _chainCounts := mineChains
	var _perChainCap := maxi(1, int(options.get("minePerChain", 4)))
	# 矿洞最小间距随地图放大：1024² 约 16 格，256² 约 8 格；面板填得更小也不会排成一排。
	var _spacing := maxi(mineSpacing, maxi(8, int(round(float(width) / 64.0))))
	for _k in range(minePerZone):
		var _resource: String = "gold" if _k == 0 else str(ADVENTURE_MODEL_DEFINE.MINE_RESOURCES[rng.randi_range(1, ADVENTURE_MODEL_DEFINE.MINE_RESOURCES.size() - 1)])
		# 同一片山脊上两座矿挨太近时，后一座的整块占地不能压进前一座的障碍/通道。
		var _cell := Vector2i(-1, -1)
		while true:
			_cell = GEN.PickRidgeMineCell(_ridgeSpots, zone, _mountainByCell, _placedMines,
				rng, _spacing, _chainCounts, _perChainCap)
			# 矿洞就落在这座山的锚点上，它自己的占格不算冲突。
			if _cell.x < 0 or MineSpotFits(_cell, MineOwnerId(_cell)):
				break
		if _cell.x < 0:
			# 没有合格的山脊矿位就不放这一座：矿洞只长在山体上——横向山列里，
			# 或纵向山列的下端。空地、纵向山列的中间/顶端一律不刷：等距视角下
			# 那些位置会被山体立绘挡住，玩家根本看不到矿洞（用户 11-05 的要求）。
			continue
		_placedMines.append(_cell)
		var _mountainObj: Dictionary = _mountainByCell[_cell]
		var _mountainId := str(_mountainObj.get("id", ""))
		var _chainId := int(_mountainObj.get("range", -1))
		if _chainId >= 0:
			_chainCounts[_chainId] = int(_chainCounts.get(_chainId, 0)) + 1
		for _i in range(objects.size() - 1, -1, -1):
			if str((objects[_i] as Dictionary).get("id", "")) == _mountainId:
				objects.remove_at(_i)
				break
		_mountainByCell.erase(_cell)
		# 这座山马上变矿洞：从 cover 里退掉它的 footprint，后面的矿位才能用到这块山体。
		RebuildRockCover(false)
		# 山脊矿每次删一山加一矿，objects.size() 不变；再用它当 id 会让所有矿同名，
		# 运行时按 id 存的 pointInfo/artCache 会互相覆盖。用坐标保唯一。
		var _mineObj := {
			"id": "mine_%d_%d" % [_cell.x, _cell.y],
			"type": "mine",
			"x": _cell.x,
			"y": _cell.y,
			"zone": zone,
			"resource": _resource,
			"name": str(ADVENTURE_MODEL_DEFINE.RESOURCE_NAMES.get(_resource, _resource)) + "矿场",
		}
		objects.append(_mineObj)
		occupied[_cell] = _mineObj["id"]
		ReserveObject(_mineObj)
	zone += 1
	PhaseProgress(float(zone) / float(maxi(zoneSeeds.size(), 1)))
	Status = "开采矿场 %d/%d" % [mini(zone, zoneSeeds.size()), zoneSeeds.size()]


# clearminedoors .
func ClearMineDoors() -> void:
	var _mineCells: Array = []
	var _mineLookup: Dictionary = {}
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "mine":
			continue
		var _mineCell := Vector2i(int(_obj["x"]), int(_obj["y"]))
		_mineCells.append(_mineCell)
		_mineLookup[_mineCell] = true
	if _mineCells.is_empty():
		return
	# 门前整锥（含五格前向）：只用来清山/石立绘，地形留到第 2 步再判。
	var _clearCells: Dictionary = {}
	for _rawCell in _mineCells:
		var _origin: Vector2i = _rawCell
		for _dx in range(0, MINE_DOOR_CLEAR_AXIS + 1):
			for _dy in range(0, MINE_DOOR_CLEAR_AXIS + 1):
				var _ring := _dx + _dy
				if _ring < 1 or _ring > MINE_DOOR_CLEAR_ROWS:
					continue
				var _cell := _origin + Vector2i(_dx, _dy)
				if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
					continue
				_clearCells[_cell] = true
	var _removedIds: Dictionary = {}
	var _kept: Array = []
	for _raw in objects:
		if not (_raw is Dictionary):
			_kept.append(_raw)
			continue
		var _obj: Dictionary = _raw
		var _type := str(_obj.get("type", ""))
		if _type == "mountain" or _type == "rock":
			var _artCell := Vector2i(int(_obj["x"]), int(_obj["y"]))
			if _mineLookup.has(_artCell):
				# 矿洞格上的山/石立绘一律不删：锚点必须留 mine，山体也归矿洞自己。
				_kept.append(_obj)
				continue
			if _clearCells.has(_artCell):
				_removedIds[str(_obj.get("id", ""))] = true
				continue
			# 锚点不在门前锥、立绘却盖到矿洞格或门前的，同样会把矿洞遮住——
			# 按山石占地判，不只看锚点（用户 11-05：矿洞贴着山生成、整个被山图压没了）。
			var _coversMine := false
			var _coverVariant := str(_obj.get("variant", "big" if _type == "mountain" else "one"))
			for _rawOff in GEN.MassFootprintOf(_type, _coverVariant):
				var _covered: Vector2i = _artCell + (_rawOff as Vector2i)
				if _clearCells.has(_covered) or _mineLookup.has(_covered):
					_coversMine = true
					break
			if _coversMine:
				_removedIds[str(_obj.get("id", ""))] = true
				continue
		_kept.append(_obj)
	objects = _kept
	# 山/石当前不进 occupied（只有 prop/town/mine/守卫登记），按 id 兜底同步；生成期无 ObjectsByCell。
	if not _removedIds.is_empty():
		for _rawCell in occupied.keys():
			if _removedIds.has(str(occupied[_rawCell])):
				occupied.erase(_rawCell)
	# 立绘清完再改地形：前向五格只剩 ROCK 的才叫裸 ROCK；别人的矿锚点必须保持 ROCK。
	for _rawCell in _mineCells:
		var _doorOrigin: Vector2i = _rawCell
		for _rawOff in GEN.MINE_FRONT_OFFSETS:
			var _front: Vector2i = _doorOrigin + (_rawOff as Vector2i)
			if _front.x < 0 or _front.y < 0 or _front.x >= width or _front.y >= height:
				continue
			if _mineLookup.has(_front):
				continue
			if int(tiles[_front.y][_front.x]) != ADVENTURE_MODEL_DEFINE.ROCK:
				continue
			tiles[_front.y][_front.x] = ADVENTURE_MODEL_DEFINE.DIRT


# 表里没有这一行返回空形状 .
func ShapeOfObject(obj: Dictionary, shapes: Dictionary = {}) -> Dictionary:
	var _source := shapes if not shapes.is_empty() else interactShapes
	return INTERACT_SHAPES.ShapeOf(_source, INTERACT_SHAPES.KeyOf(obj))


# 形状格 .
func ShapeCells(obj: Dictionary, offsets: Array) -> Array:
	var _anchor := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	if _anchor.x < 0:
		return []
	var _cells: Array = []
	for _raw in offsets:
		_cells.append(_anchor + (_raw as Vector2i))
	return _cells


# 物件blocks .
func ObjectBlocks(obj: Dictionary, shapes: Dictionary = {}) -> bool:
	var _type := str(obj.get("type", ""))
	if _type == "prop":
		return bool(obj.get("block", false))
	if _type == "resource" or _type == "chest":
		var _shape := ShapeOfObject(obj, shapes)
		return INTERACT_SHAPES.HasBlocked(_shape) and not INTERACT_SHAPES.BlockedOf(_shape).is_empty()
	return _type == "mountain" or _type == "rock" or _type == "town" or _type == "mine"


# 可走格 = 通道 + 交互点/点击点所在格,门点必须站得住，封路物件也不许刷进去 .
func WalkOffsets(shape: Dictionary) -> Array:
	var _offsets: Array = INTERACT_SHAPES.PassageOf(shape)
	for _rawPoint in [INTERACT_SHAPES.PointOf(shape), INTERACT_SHAPES.ClickPointOf(shape)]:
		if _rawPoint is Vector2:
			var _pointCell: Vector2i = INTERACT_SHAPES.PointCell(_rawPoint)
			if not _offsets.has(_pointCell):
				_offsets.append(_pointCell)
	return _offsets


# 障碍格/可走格分别登记,障碍格谁都别刷 .
func ReserveObject(obj: Dictionary) -> void:
	var _id := str(obj.get("id", ""))
	if _id.is_empty():
		return
	# 山/石不登记：它们在场景物体表里画了红格，也不许把锚点登记成红格——
	# 山体锚点正是矿洞要替换的那一格，登记了会把山脊矿位全筛掉。
	# 别的东西不许压上山立绘，由 Gen.RockCover（已按手画占地展开）那条管。
	var _reserveType := str(obj.get("type", ""))
	if _reserveType == "mountain" or _reserveType == "rock":
		return
	var _shape := ShapeOfObject(obj)
	var _blocked: Array = ShapeCells(obj, INTERACT_SHAPES.BlockedOf(_shape))
	var _passage: Array = ShapeCells(obj, WalkOffsets(_shape))
	for _raw in _blocked:
		var _cell: Vector2i = _raw
		if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
			continue
		if not reservedBlocked.has(_cell):
			reservedBlocked[_cell] = _id
	for _raw in _passage:
		var _cell: Vector2i = _raw
		if _cell.x < 0 or _cell.y < 0 or _cell.x >= width or _cell.y >= height:
			continue
		if not reservedWalk.has(_cell):
			reservedWalk[_cell] = _id
	# 没画形状的物件（树/山/石/资源）只靠 occupied 的锚点占格挡住，
	# 不登记成红格：山体锚点正是矿洞要替换的那一格，登记了会把山脊矿位全筛掉。


# reserveallshapes .
func ReserveAllShapes() -> void:
	for _raw in objects:
		if _raw is Dictionary:
			ReserveObject(_raw)


# 矿位整块占地都能用,在界内,不是水,没有被已放物件或两套预约格压住 .
func MineOwnerId(cell: Vector2i) -> String:
	var _obj: Variant = mineMountains.get(cell)
	if _obj is Dictionary:
		return str((_obj as Dictionary).get("id", ""))
	return ""


# minespotfits .
func MineSpotFits(cell: Vector2i, ignoreId: String = "") -> bool:
	var _probe := {"type": "mine", "x": cell.x, "y": cell.y}
	var _shape := ShapeOfObject(_probe)
	for _raw in ShapeCells(_probe, INTERACT_SHAPES.BlockedOf(_shape)):
		var _at: Vector2i = _raw
		if _at.x < 0 or _at.y < 0 or _at.x >= width or _at.y >= height:
			return false
		if int(tiles[_at.y][_at.x]) == ADVENTURE_MODEL_DEFINE.WATER:
			return false
		var _owner := str(occupied.get(_at, ""))
		if (not _owner.is_empty() and _owner != ignoreId and not mineTerrainIds.has(_owner)) 				or reservedBlocked.has(_at) or reservedWalk.has(_at):
			return false
	for _raw in ShapeCells(_probe, WalkOffsets(_shape)):
		var _walkAt: Vector2i = _raw
		if _walkAt.x < 0 or _walkAt.y < 0 or _walkAt.x >= width or _walkAt.y >= height:
			return false
		if int(tiles[_walkAt.y][_walkAt.x]) == ADVENTURE_MODEL_DEFINE.WATER:
			return false
		if reservedBlocked.has(_walkAt) or reservedWalk.has(_walkAt):
			return false
	return true


# filterminespots .
func FilterMineSpots(spots: Dictionary) -> Dictionary:
	var _out: Dictionary = {}
	for _zoneKey in spots.keys():
		var _bucket: Dictionary = spots[_zoneKey]
		var _any: Array = []
		for _raw in _bucket.get("any", []):
			if MineSpotFits(_raw, MineOwnerId(_raw)):
				_any.append(_raw)
		var _south: Array = []
		for _raw in _bucket.get("south", []):
			if MineSpotFits(_raw, MineOwnerId(_raw)):
				_south.append(_raw)
		if not _any.is_empty():
			_out[_zoneKey] = {"south": _south, "any": _any}
	return _out


# 尊重编辑器画的两套格,, · 红格（障碍）= 物件本体，任何其他物件压进来都删 .
func ClearInteractPassages(shapes: Dictionary = {}) -> void:
	if shapes.is_empty():
		shapes = interactShapes
	var _rows: Variant = shapes.get("shapes", {})
	if not (_rows is Dictionary) or (_rows as Dictionary).is_empty():
		return
	var _blockedOwners: Dictionary = {}
	var _walkOwners: Dictionary = {}
	var _cellsById: Dictionary = {}
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _shape := ShapeOfObject(_obj, shapes)
		var _blocked: Array = ShapeCells(_obj, INTERACT_SHAPES.BlockedOf(_shape))
		var _walk: Array = ShapeCells(_obj, WalkOffsets(_shape))
		if _blocked.is_empty() and _walk.is_empty():
			continue
		var _id := str(_obj.get("id", ""))
		_cellsById[_id] = _blocked + _walk
		for _rawCell in _blocked:
			var _cell: Vector2i = _rawCell
			var _list: Array = _blockedOwners.get(_cell, [])
			_list.append(_id)
			_blockedOwners[_cell] = _list
		for _rawCell in _walk:
			var _cell: Vector2i = _rawCell
			var _list: Array = _walkOwners.get(_cell, [])
			_list.append(_id)
			_walkOwners[_cell] = _list
	if _blockedOwners.is_empty() and _walkOwners.is_empty():
		return
	var _kept: Array = []
	var _removedIds: Dictionary = {}
	for _raw in objects:
		if not (_raw is Dictionary):
			_kept.append(_raw)
			continue
		var _obj: Dictionary = _raw
		var _id := str(_obj.get("id", ""))
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		var _own: Array = _cellsById.get(_id, [_anchor])
		var _conflict := OverlapsOwners(_own, _blockedOwners, _id)
		if not _conflict and ObjectBlocks(_obj, shapes):
			_conflict = OverlapsOwners(_own, _walkOwners, _id)
		if not _conflict or not PassageRemovable(_obj, shapes):
			_kept.append(_obj)
			continue
		_removedIds[_id] = true
		# 自己的预约格一起退掉；先占先得的格留给原主。
		for _rawCell in _own:
			var _cell: Vector2i = _rawCell
			if str(occupied.get(_cell, "")) == _id:
				occupied.erase(_cell)
			if str(reservedBlocked.get(_cell, "")) == _id:
				reservedBlocked.erase(_cell)
			if str(reservedWalk.get(_cell, "")) == _id:
				reservedWalk.erase(_cell)
		if _anchor.x >= 0 and str(occupied.get(_anchor, "")) == _id:
			occupied.erase(_anchor)
	if _removedIds.is_empty():
		return
	objects = _kept
	print("PASSAGE 整块占地清掉 %d 件物件" % _removedIds.size())


# overlapsowners .
func OverlapsOwners(cells: Array, owners: Dictionary, selfId: String) -> bool:
	for _rawCell in cells:
		var _list: Variant = owners.get(_rawCell, [])
		if not (_list is Array):
			continue
		for _other in _list:
			if str(_other) != selfId:
				return true
	return false


# passageremovable .
func PassageRemovable(obj: Dictionary, shapes: Dictionary) -> bool:
	var _type := str(obj.get("type", ""))
	# 矿洞和山是一体的：它只刷在山体上，占地必然压到山/石的红格，
	# 按"压红格就删"处理会把刚放好的山脊矿全清掉（用户 11-05 的矿洞规则）。
	# NPC 不封路，压到红格只该挪位，不许当物件删掉（用户 11-24 的组规则）。
	if _type == "town" or _type == "monster" or _type == "npc" or _type == "mountain" or _type == "mine":
		return false
	var _shape: Dictionary = INTERACT_SHAPES.ShapeOf(shapes, INTERACT_SHAPES.KeyOf(obj))
	# 只有非空通道才算"结构"：树的 passage 可能是空数组（手画过但没画格子），
	# 不能因为它有 passage 键就免删，否则树会留在建筑的蓝圈里。
	return INTERACT_SHAPES.PassageOf(_shape).is_empty()


# 落组,一拍跑完（组数少,纯查表挑点，不值得拆状态机） .
func StepGroups() -> void:
	var _groups := groups
	if dynamicLevelBase > 0:
		_groups = _groups.duplicate(true)
		for _rawDef in _groups:
			if not (_rawDef is Dictionary):
				continue
			for _rawElement in (_rawDef as Dictionary).get("elements", []):
				if not (_rawElement is Dictionary):
					continue
				var _element: Dictionary = _rawElement
				if str(_element.get("kind", "")) != "monster":
					continue
				var _level := maxi(1, int(_element.get("level", 1)))
				_element["level"] = RollMonsterLevel(_level, _level)
	var _placed := GEN.PlaceGroups(tiles, width, height, objects, occupied,
		reservedBlocked, reservedWalk, interactShapes, rng, _groups,
		monsterRespawnDays, monsterArtBlocked)
	if _placed > 0:
		Status = "落组 %d 处" % _placed
	# 组里 ≥3 栋主建筑 = 村庄：先清掉组框内已有的随机怪（组怪已在落组时跳过）。
	StripVillageGroupMonsters()


# 清掉落在村庄组盒内的怪物,组在随机怪之后落，随机组不像固定组那样有清场，, 不补这一步就会在村口/配楼缝里留下野外怪 .
func StripVillageGroupMonsters() -> void:
	if groups.is_empty():
		return
	for _rawDef in groups:
		if not (_rawDef is Dictionary):
			continue
		var _def: Dictionary = _rawDef
		if not GEN.GroupIsSettlement(_def):
			continue
		var _groupId := str(_def.get("id", ""))
		var _anchor := Vector2i(-1, -1)
		for _raw in objects:
			if not (_raw is Dictionary):
				continue
			var _obj: Dictionary = _raw
			if str(_obj.get("group", "")) != _groupId:
				continue
			var _rawAnchor: Variant = _obj.get("groupAnchor", null)
			if _rawAnchor is Array and (_rawAnchor as Array).size() >= 2:
				_anchor = Vector2i(int((_rawAnchor as Array)[0]), int((_rawAnchor as Array)[1]))
			else:
				_anchor = Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
			break
		if _anchor.x < 0:
			continue
		var _rect := Rect2i(_anchor, GEN.GroupBoxSize(_def, interactShapes)).grow(VILLAGE_MARGIN)
		var _kept: Array = []
		for _raw in objects:
			if _raw is Dictionary:
				var _obj: Dictionary = _raw
				if str(_obj.get("type", "")) == "monster":
					var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
					if _rect.has_point(_cell):
						occupied.erase(_cell)
						continue
			_kept.append(_raw)
		objects = _kept


# 常量: 挖掘startradius .
const DIG_START_RADIUS := 18
# 常量: 挖掘start最小 .
const DIG_START_MIN := 6
# 品级固定色,白绿蓝紫橙红金 .
const DIG_QUALITY_COLORS := {
	1: "ffffff", 2: "4ade80", 3: "60a5fa", 4: "a78bfa",
	5: "fb923c", 6: "f87171", 7: "fbbf24",
}
# 挖掘埋点,类型（宝藏/遗珍）与各等级产出都在数据编辑器配 .
func StepDig() -> void:
	digCells.clear()
	if digConfig.is_empty() or zoneSeeds.is_empty():
		return
	var _levelRows := DigLevelRows()
	if _levelRows.is_empty():
		return
	# 每区怪物等级：取该区怪物的等级中位数；没有怪物的区按全图有怪区的平均值，再没有就 1。
	var _zoneLevels := ZoneMonsterLevels()
	if _zoneLevels.is_empty():
		_zoneLevels[0] = 1
	var _zoneCount := maxi(zoneSeeds.size(), 1)
	for _rawId in digConfig.keys():
		var _typeId := str(_rawId)
		var _entry: Variant = digConfig[_rawId]
		if not (_entry is Dictionary):
			continue
		var _cfg: Dictionary = _entry
		var _mode := str(_cfg.get("mode", "density"))
		var _amount := maxi(0, int(_cfg.get("count", 0)))
		if _amount <= 0:
			continue
		# 每个区先按它的怪物等级挑出该类型的一个等级行；挑不到就不在这个区出。
		var _zonePicks: Array = []
		for _zone in range(_zoneCount):
			var _row := DigLevelFor(_levelRows, _typeId, int(_zoneLevels.get(_zone, 1)))
			if not _row.is_empty():
				_zonePicks.append({"zone": _zone, "row": _row, "level": int(_zoneLevels.get(_zone, 1))})
		if _zonePicks.is_empty():
			continue
		var _total := _amount if _mode == "fixed" else _amount * _zonePicks.size()
		if _total <= 0:
			continue
		var _placed := 0
		var _pickCursor := 0
		for _attempt in range(_total * 20):
			if _placed >= _total:
				break
			var _pick: Dictionary
			if _mode == "fixed":
				_pick = _zonePicks[_pickCursor % _zonePicks.size()]
			else:
				_pick = _zonePicks[rng.randi_range(0, _zonePicks.size() - 1)]
			var _levelRow: Dictionary = _pick["row"]
			var _cell := GEN.RandomZoneCell(zoneOf, int(_pick["zone"]), zoneSeeds, rng,
				occupied, zoneBuckets, zoneCellPos)
			if _cell.x < 0 or not DigSpotOk(_cell):
				continue
			digCells[_cell] = DigEntry(_levelRow, int(_pick["level"]))
			occupied[_cell] = "dig_%d" % _placed
			_placed += 1
			_pickCursor += 1
		if _mode == "density":
			SeedDigNearStart(_levelRows)
	Status = "布置挖掘点 %d" % digCells.size()


# 保底,玩家出生点附近一定范围内也要有货，否则大图上密度按区摊开后，, 开局周围一格都看不到，透视符等于白用 .
func SeedDigNearStart(levelRows: Array) -> void:
	if starts.is_empty() or levelRows.is_empty():
		return
	var _hero := Vector2i(-1, -1)
	var _firstStart: Dictionary = starts[0] if starts[0] is Dictionary else {}
	var _rawHero: Variant = _firstStart.get("hero", {})
	if _rawHero is Dictionary:
		_hero = Vector2i(int((_rawHero as Dictionary).get("x", -1)), int((_rawHero as Dictionary).get("y", -1)))
	if _hero.x < 0:
		return
	var _near := 0
	for _rawCell in digCells.keys():
		var _c: Vector2i = _rawCell
		if absi(_c.x - _hero.x) <= DIG_START_RADIUS and absi(_c.y - _hero.y) <= DIG_START_RADIUS:
			_near += 1
	if _near >= DIG_START_MIN:
		return
	var _levels := ZoneMonsterLevels()
	var _heroLevel := int(_levels.get(int(zoneOf.get(_hero, 0)), 1))
	for _rawId in digConfig.keys():
		var _typeId := str(_rawId)
		var _levelRow := DigLevelFor(levelRows, _typeId, _heroLevel)
		if _levelRow.is_empty():
			continue
		var _placed := 0
		for _attempt in range(400):
			if _near >= DIG_START_MIN:
				return
			var _offset := Vector2i(rng.randi_range(-DIG_START_RADIUS, DIG_START_RADIUS),
				rng.randi_range(-DIG_START_RADIUS, DIG_START_RADIUS))
			var _cell := _hero + _offset
			if not zoneOf.has(_cell) or not DigSpotOk(_cell):
				continue
			digCells[_cell] = DigEntry(_levelRow, _heroLevel)
			occupied[_cell] = "digStart_%d" % _placed
			_placed += 1
			_near += 1


# 挖掘levelrows .
func DigLevelRows() -> Array:
	var _path := "res://Assets/Config/data/digLevels.json"
	if not FileAccess.file_exists(_path):
		return []
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
	return _parsed if _parsed is Array else []


# 挖掘类型键归一,数字行号 → 该行名称 .
func DigTypeKey(raw: String) -> String:
	var _text := raw.strip_edges()
	if _text.is_empty():
		return ""
	if not _text.is_valid_int() and not _text.is_valid_float():
		return _text
	var _wantedId := int(float(_text))
	for _rawRow in DigTypeRows():
		if not (_rawRow is Dictionary):
			continue
		var _row: Dictionary = _rawRow
		var _rowId := str(_row.get("id", "")).strip_edges()
		if _rowId.is_empty() or not (_rowId.is_valid_int() or _rowId.is_valid_float()):
			continue
		if int(float(_rowId)) == _wantedId:
			var _nameText := str(_row.get("name", "")).strip_edges()
			if not _nameText.is_empty():
				return _nameText
			var _tagText := str(_row.get("tag", "")).strip_edges()
			return _tagText
	return _text


# 挖掘typerows .
func DigTypeRows() -> Array:
	if digTypesLoaded:
		return digTypes
	digTypesLoaded = true
	var _path := "res://Assets/Config/data/digTypes.json"
	if FileAccess.file_exists(_path):
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if _parsed is Array:
			digTypes = _parsed
	return digTypes


# 按类型 + 区域等级挑一行等级产出 .
func DigLevelFor(rows: Array, typeId: String, level: int) -> Dictionary:
	var _wanted := DigTypeKey(typeId)
	for _raw in rows:
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		if DigTypeKey(str(_row.get("type", ""))) != _wanted:
			continue
		var _low := maxi(1, int(_row.get("levelMin", 1)))
		var _high := maxi(_low, int(_row.get("levelMax", 99)))
		if level >= _low and level <= _high:
			return _row
	return {}


# 挖掘entry .
func DigEntry(levelRow: Dictionary, level: int) -> Dictionary:
	var _countMin := maxi(1, int(levelRow.get("lootCountMin", 1)))
	var _countMax := maxi(_countMin, int(levelRow.get("lootCountMax", _countMin)))
	var _quality := clampi(int(levelRow.get("quality", 1)), 1, 7)
	return {
		"type": str(levelRow.get("type", "")),
		"quality": _quality,
		"level": level,
		"hits": maxi(1, int(levelRow.get("hits", 1))),
		"loot": str(levelRow.get("loot", "")),
		"lootCount": rng.randi_range(_countMin, _countMax),
		"outputMode": str(levelRow.get("outputMode", "fixed")),
		"outputs": (levelRow.get("outputs", []) as Array).duplicate(true) if levelRow.get("outputs", []) is Array else [],
		"respawnDays": maxi(0, int(levelRow.get("respawnDays", 0))),
		"glowColor": str(DIG_QUALITY_COLORS.get(_quality, "ffffff")),
	}


# 区内怪物等级,中位数 .
func ZoneMonsterLevels() -> Dictionary:
	var _pools: Dictionary = {}
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "monster":
			continue
		var _zone := int(_obj.get("zone", -1))
		if _zone < 0:
			continue
		var _levels: Array = _pools.get(_zone, [])
		_levels.append(maxi(1, int(_obj.get("level", 1))))
		_pools[_zone] = _levels
	var _result: Dictionary = {}
	var _sum := 0
	var _count := 0
	for _zone in _pools.keys():
		var _levels: Array = _pools[_zone]
		_levels.sort()
		@warning_ignore("integer_division")
		_result[_zone] = int(_levels[_levels.size() / 2])
		for _level in _levels:
			_sum += int(_level)
			_count += 1
	if _count > 0:
		var _average := maxi(1, int(round(float(_sum) / float(_count))))
		for _zone in range(zoneSeeds.size()):
			if not _result.has(_zone):
				_result[_zone] = _average
	return _result


# 挖掘点落点,空地,非预约红格,非村内,非山石立绘,非森林树格 .
func DigSpotOk(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.y >= tiles.size():
		return false
	var _row: Array = tiles[cell.y]
	if cell.x >= _row.size():
		return false
	if not GEN.Walkable(int(_row[cell.x])):
		return false
	if occupied.has(cell) or reservedBlocked.has(cell) or monsterArtBlocked.has(cell):
		return false
	if villageBlocked.has(cell):
		return false
	return WORLD_LOGIC.ForestTreeHashOf(int(_row[cell.x]), cell) < 0


# 步进counts .
func StepCounts() -> void:
	ClearInteractPassages()
	var _counts := [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
	for _y in range(height):
		for _x in range(width):
			_counts[int(tiles[_y][_x])] += 1
	var _zoneRows: Array = []
	for _i in range(zoneSeeds.size()):
		_zoneRows.append({"id": _i, "x": zoneSeeds[_i].x, "y": zoneSeeds[_i].y})
	Map = {
		"version": 1,
		"id": "",
		"name": "随机地图 %d" % seed,
		"seed": seed,
		"width": width,
		"height": height,
		"players": players,
		"zones": _zoneRows,
		"tiles": tiles,
		"objects": objects,
		# 只存有货格：空格不写，挖空/刷新状态运行时另存快照。
		"digCells": DigCellRows(),
		"starts": starts,
		"counts": _counts,
		"options": {
			"water": float(options.get("water", 0.12)),
			"rock": float(options.get("rock", 0.08)),
			"forest": float(options.get("forest", 0.16)),
			"sea": float(options.get("sea", 0.0)),
			"zoneLandCells": zoneLandCells,
			"minePerZone": mineBase,
			"mineSpacing": mineSpacing,
		},
	}
	NextPhase()


# 步进完成 .
func StepFinish() -> void:
	Status = "地图生成完成"
	PhaseProgress(1.0)
	Done = true


# 有货格数组,只导出埋了东西的格，空格不出行 .
func DigCellRows() -> Array:
	var _rows: Array = []
	var _cells: Array = digCells.keys()
	_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x))
	for _raw in _cells:
		var _cell: Vector2i = _raw
		var _entry: Dictionary = digCells[_cell]
		var _row := _entry.duplicate(true)
		_row["x"] = _cell.x
		_row["y"] = _cell.y
		_rows.append(_row)
	return _rows


# 相位进度 .
func PhaseProgress(fraction: float) -> void:
	var _want := float(WEIGHTS[mini(phase, WEIGHTS.size() - 1)]) * clampf(fraction, 0.0, 1.0)
	if _want > phaseCredit:
		progressDone += _want - phaseCredit
		phaseCredit = _want
		Progress = clampf(progressDone / maxf(progressTotal, 1.0), 0.0, 1.0)


# next相位 .
func NextPhase() -> void:
	PhaseProgress(1.0)
	phaseCredit = 0.0
	phase += 1
	if phase > P_FINISH:
		Done = true
		Progress = 1.0


# skipto .
func SkipTo(targetPhase: int) -> void:
	while self.phase < targetPhase:
		NextPhase()
