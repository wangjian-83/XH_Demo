@tool
extends MarginContainer

## 随机冒险地图停靠面板 -- 参数 --> 生成 --> 俯视预览 --> 保存 JSON. 
## 生成逻辑全在 modules/adventure/map generator.gd, 本面板只读参数和写盘. 

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
# 冒险数据模型定义脚本, 读取鸟形状与追鸟行为等常量.
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
# 地图模板 JSON 的保存目录.
const SAVE_DIR := "res://Assets/Resources/MapData"
# 当前世界地图索引文件路径.
const INDEX_PATH := ConstDefine.MAP_INDEX_PATH
## 固定这一个文件名 -- 每次保存都覆盖它, 不堆一堆 map xxx.json. 
const WORLD_MAP_PATH := "res://Assets/Resources/MapData/world.json"
# 对话表 JSON 所在目录.
const DIALOGUE_DIR := "res://Assets/Config/data/dialogues"
# 房间场景 tscn 所在目录.
const ROOM_DIR := "res://Assets/Resources/Scene/Room"
## 编辑器生成每帧最多跑这么久; 越小越不卡, 但总生成时间会拉长. 
const GEN_SLICE_US := 14000
## 生成器产出, 只给编辑器预览用; 保存纯参数模板时剔除, 单独写进 EditorPreview 目录, 不进游戏包. 
const GENERATED_ONLY_KEYS := ["tiles", "objects", "starts", "zones", "counts", "digCells"]
## 编辑器专用预览目录 -- 游戏运行不读, 导出时整目录排除. 
const PREVIEW_DIR := "res://EditorPreview"
## 编辑器预览映射表 -- 模板路径映射到预览文件路径与模板签名. 
const PREVIEW_INDEX_PATH := "res://EditorPreview/index.json"
## 算模板签名时剔除的标识键, 它们不影响生成内容. 
const PREVIEW_IGNORED_KEYS := ["id", "name", "version"]
## 世界事件 -- 天灾时刻, 天气集合, 游戏事件, 全都随地图 JSON 一起存. 
const DISASTER_KINDS := [
	{"id": "quake", "name": "地震"},
	{"id": "volcano", "name": "火山"},
	{"id": "typhoon", "name": "台风"},
]
## 雷击不是独立天灾 -- 只有下雨并且那档雨带闪电时才可能劈下来. 
## 所以随机天气列表里没有"雷击/闪电"这一项, 它的触发几率在 RainBlock 的雷击条上. 
const RAIN_IDS := ["lightRain", "moderateRain", "heavyRain"]
# 八种天气的稳定 id 列表, 顺序与显示名一一对应.
const WEATHER_IDS := ["lightRain", "moderateRain", "heavyRain",
	"lightWind", "moderateWind", "cloud", "fog", "snow"]
# 八种天气的中文显示名.
const WEATHER_NAMES := ["小雨", "中雨", "大雨", "微风", "中风", "云", "雾", "雪"]
# 游戏事件条件类型的稳定 id 与中文名.
const CONDITION_KINDS := [
	{"id": "none", "name": "无条件"},
	{"id": "reachCell", "name": "到达指定格"},
	{"id": "defeat", "name": "击败指定敌人"},
	{"id": "holdItem", "name": "持有物品"},
]
## 怪物生成三档 -- random==全部按公式摇, partial==清单必出, 其余摇, fixed==只出清单. 
## 这三档只管怪; 地形/建筑/资源/宝箱的生成逻辑不跟着变. 
const CONTENT_MODES := [
	{"id": "random", "name": "随机（全部按公式摇）"},
	{"id": "partial", "name": "部分随机（清单必出+其余摇）"},
	{"id": "fixed", "name": "固定（只出清单）"},
]
## 编辑器里不依赖 DataService(那是游戏 Kernel 的服务), 敌人表直接读这个文件. 
const ENEMIES_PATH := "res://Assets/Config/data/enemies.json"
# 精英队伍表数据文件.
const ELITES_PATH := "res://Assets/Config/data/elites.json"
# 角色表数据文件.
const HEROES_PATH := "res://Assets/Config/data/heroes.json"
## 组编辑器里的精英选择器 -- 与数据编辑器同一款可筛选下拉. 
const ELITE_PICKER := preload("res://Addons/DataEditor/QuestTargetPicker.gd")
# 建筑表数据文件.
const BUILDINGS_PATH := "res://Assets/Config/data/buildings.json"
# 宝箱表数据文件.
const CHESTS_PATH := "res://Assets/Config/data/chests.json"
# 副本表数据文件 -- 「洞」模块元素数据源.
const CAVES_PATH := "res://Assets/Config/data/caves.json"
# 物品表数据文件.
const ITEMS_PATH := "res://Assets/Config/data/items.json"
# 挖掘类型表数据文件.
const DIG_TYPES_PATH := "res://Assets/Config/data/digTypes.json"
## 交互参数的场景/事件模式 -- 写盘用稳定 id, 面板显示用 name. 
const SCENE_MODES := [
	{"id": "fixed", "name": "固定场景"},
	{"id": "random", "name": "随机场景"},
]
# 事件盒布置模式的稳定 id 与中文名.
const EVENT_BOX_MODES := [
	{"id": "random", "name": "随机生成"},
	{"id": "fixed", "name": "固定布置（位置随机）"},
]

# 地图宽度下拉框.
@onready var sizeXOption: OptionButton = %SizeXOption
# 地图高度下拉框.
@onready var sizeYOption: OptionButton = %SizeYOption
# 宽高锁定勾选框, 锁定时按比例联动另一轴.
@onready var sizeLock: CheckBox = %SizeLock
# 面板当前记录的宽度值, 用于比例联动.
var sizeXValue := 32
# 面板当前记录的高度值, 用于比例联动.
var sizeYValue := 32
# 宽高联动时防止信号递归触发的标志.
var syncingSize := false
# 玩家人数下拉框.
@onready var playersOption: OptionButton = %PlayersOption
# 每区陆地格数输入框.
@onready var zoneLandSpin: SpinBox = %ZoneLandSpin
# 按陆地格数自动算出的区数显示标签.
@onready var zoneCountLabel: Label = %ZoneCountLabel
# 山脊合并间距输入框.
@onready var ridgeMergeSpin: SpinBox = %RidgeMergeSpin
## 矿洞两个参数 -- 每区座数(不乘区缩放)与锚点最小间距. 写盘键是 mine per zone / mine spacing. 
@onready var minePerZoneSpin: SpinBox = %MinePerZoneSpin
# 矿洞锚点最小间距输入框.
@onready var mineSpacingSpin: SpinBox = %MineSpacingSpin
# 地图随机种子输入框.
@onready var seedSpin: SpinBox = %SeedSpin
# 随机换种子并重新生成预览的按钮.
@onready var randomSeedButton: Button = %RandomSeedButton
# 水域比例滑条.
@onready var waterSlider: HSlider = %WaterSlider
# 岩石比例滑条.
@onready var rockSlider: HSlider = %RockSlider
# 森林比例滑条.
@onready var forestSlider: HSlider = %ForestSlider
# 海洋比例滑条.
@onready var seaSlider: HSlider = %SeaSlider
# 水域比例百分比读数标签.
@onready var waterValue: Label = %WaterValue
# 岩石比例百分比读数标签.
@onready var rockValue: Label = %RockValue
# 森林比例百分比读数标签.
@onready var forestValue: Label = %ForestValue
# 海洋比例百分比读数标签.
@onready var seaValue: Label = %SeaValue
# 白天现实分钟数输入框.
@onready var dayMinutesSpin: SpinBox = %DaySpin
# 夜晚现实分钟数输入框.
@onready var nightMinutesSpin: SpinBox = %NightSpin
# 天黑渐变起点钟点输入框.
@onready var duskHourSpin: SpinBox = %DuskSpin
# 天亮渐变起点钟点输入框.
@onready var dawnHourSpin: SpinBox = %DawnSpin
# 角色移动速度倍率输入框.
@onready var heroSpeedSpin: SpinBox = %HeroSpeedSpin
# 行走视野半径输入框.
@onready var revealRadiusSpin: SpinBox = %RevealRadiusSpin
# 移动揭雾步长输入框.
@onready var revealStepSpin: SpinBox = %RevealStepSpin
# 微风风速倍率输入框.
@onready var windLightSpin: SpinBox = %WindLightSpin
# 中风风速倍率输入框.
@onready var windModerateSpin: SpinBox = %WindModerateSpin
# 保存参数与预览地图的按钮.
@onready var saveButton: Button = %SaveButton
# 主状态标签, 显示生成与保存结果.
@onready var statusLabel: Label = %StatusLabel
## 按钮下方的操作反馈 -- 生成进度, 保存的图名/尺寸/成败. 
@onready var actionStatus: Label = %ActionStatus
# 保存文件名输入框, 留空则使用 world.json.
@onready var saveNameEdit: LineEdit = %SaveNameEdit
# 随机生成保存文件名的按钮.
@onready var saveNameRandom: Button = %SaveNameRandom
# 参数说明与格子详情提示标签.
@onready var infoLabel: Label = %InfoLabel
# 俯视地图预览控件.
@onready var preview: RandomMapPreview = %MapPreview
# 地震天灾启用勾选框.
@onready var quakeCheck: CheckBox = %QuakeCheck
# 火山天灾启用勾选框.
@onready var volcanoCheck: CheckBox = %VolcanoCheck
# 台风天灾启用勾选框.
@onready var typhoonCheck: CheckBox = %TyphoonCheck
# 是否显示天气调试面板的勾选框.
@onready var debugPanelCheck: CheckBox = %DebugPanelCheck
# 天灾时刻行列表容器.
@onready var timelineList: VBoxContainer = %TimelineList
# 天气集合卡片列表容器.
@onready var weatherList: VBoxContainer = %WeatherList
# 游戏事件卡片列表容器.
@onready var gameEventList: VBoxContainer = %GameEventList
# 随机天灾时刻的最小天数输入框.
@onready var timelineRangeMin: SpinBox = %TimelineRangeMin
# 随机天灾时刻的最大天数输入框.
@onready var timelineRangeMax: SpinBox = %TimelineRangeMax
# 随机生成的天灾时刻数量输入框.
@onready var timelineCount: SpinBox = %TimelineCount
# 随机生成天灾时刻的按钮.
@onready var randomTimelineButton: Button = %RandomTimelineButton
# 添加一条天灾时刻的按钮.
@onready var addTimeButton: Button = %AddTimeButton
# 添加一个天气集合的按钮.
@onready var addWeatherSetButton: Button = %AddWeatherSetButton
# 添加一个游戏事件的按钮.
@onready var addGameEventButton: Button = %AddGameEventButton
# 地图参数区的折叠开关.
@onready var mapParamsToggle: Button = %MapParamsToggle
# 手感参数区的折叠开关.
@onready var tuneToggle: Button = %TuneToggle
# 世界事件区的折叠开关.
@onready var worldEventToggle: Button = %WorldEventToggle
# 飞鸟参数区的折叠开关.
@onready var birdToggle: Button = %BirdToggle
# 怪物生成区的折叠开关.
@onready var monsterToggle: Button = %MonsterToggle
# 交互参数区的折叠开关.
@onready var interactToggle: Button = %InteractToggle
## 组块 -- 折叠开关在上, 下面整体一个 GroupBody(组随当前地图模板编辑). 
@onready var groupToggle: Button = %GroupToggle
# 组编辑区的纵向容器.
@onready var groupBody: VBoxContainer = %GroupBody
# 组固定位置开关.
@onready var groupFixCheck: CheckBox = %GroupFixCheck
# 组固定位置 X 坐标输入框.
@onready var groupFixX: SpinBox = %GroupFixX
# 组固定位置 Y 坐标输入框.
@onready var groupFixY: SpinBox = %GroupFixY
# 组「独立布置」开关（开启即弹出独立布置窗口 , 全组按外接边界刚性落图） .
@onready var groupLayoutCheck: CheckBox = %GroupLayoutCheck
# 打开组独立布置窗口的按钮 .
@onready var groupLayoutButton: Button = %GroupLayoutButton
# 当前地图模板的组选择下拉框.
@onready var groupSelect: OptionButton = %GroupSelect
# 新建组的按钮.
@onready var groupNewButton: Button = %GroupNewButton
# 删除当前组的按钮.
@onready var groupDeleteButton: Button = %GroupDeleteButton
# 组名称输入框.
@onready var groupNameEdit: LineEdit = %GroupNameEdit
# 组成员元素行列表容器.
@onready var groupElementList: VBoxContainer = %GroupElementList
# 向当前组添加成员的按钮.
@onready var addGroupElementButton: Button = %AddGroupElementButton
# 洞模块折叠开关.
@onready var caveToggle: Button = %CaveToggle
# 洞模块内容容器.
@onready var caveBody: VBoxContainer = %CaveBody
# 洞元素行列表容器.
@onready var caveList: VBoxContainer = %CaveList
# 添加一条洞元素的按钮.
@onready var addCaveButton: Button = %AddCaveButton
# 交互参数区的内容容器.
@onready var interactBody: VBoxContainer = %InteractBody
# 建筑交互块的折叠开关.
@onready var buildingToggle: Button = %BuildingToggle
# 建筑交互块的内容容器.
@onready var buildingBlock: VBoxContainer = %BuildingBlock
# 建筑交互行列表容器.
@onready var buildingList: VBoxContainer = %BuildingList
# 添加一条建筑交互的按钮.
@onready var addBuildingButton: Button = %AddBuildingButton
# 宝箱交互块的折叠开关.
@onready var chestToggle: Button = %ChestToggle
# 宝箱交互块的内容容器.
@onready var chestBlock: VBoxContainer = %ChestBlock
# 宝箱交互行列表容器.
@onready var chestList: VBoxContainer = %ChestList
# 添加一条宝箱交互的按钮.
@onready var addChestButton: Button = %AddChestButton
# 事件盒交互块的折叠开关.
@onready var eventBoxToggle: Button = %EventBoxToggle
# 事件盒交互块的内容容器.
@onready var eventBoxBlock: VBoxContainer = %EventBoxBlock
# 事件盒交互行列表容器.
@onready var eventBoxList: VBoxContainer = %EventBoxList
# 添加一条事件盒交互的按钮.
@onready var addEventBoxButton: Button = %AddEventBoxButton
# 挖掘参数块的折叠开关.
@onready var digToggle: Button = %DigToggle
# 挖掘参数块的内容容器.
@onready var digBody: VBoxContainer = %DigBody
# 挖掘类型参数行列表容器.
@onready var digList: VBoxContainer = %DigList
# 世界事件模式下拉框.
@onready var weModeOption: OptionButton = %WEModeOption
# 天灾标题标签.
@onready var disasterTitle: Label = %DisasterTitle
# 固定模式天灾池勾选行.
@onready var disasterPoolRow: HBoxContainer = %DisasterPoolRow
# 天灾时刻编辑工具行.
@onready var timelineTools: HBoxContainer = %TimelineTools
# 天气集合标题标签.
@onready var weatherTitle: Label = %WeatherTitle
# 随机模式参数条容器.
@onready var weRandomBlock: VBoxContainer = %WERandomBlock
# 天气参数条列表容器.
@onready var weatherParamList: VBoxContainer = %WeatherParamList
# 天灾参数条列表容器.
@onready var disasterParamList: VBoxContainer = %DisasterParamList
# 随机模式各天气勾选框字典, 按稳定 id 索引.
@onready var rWeatherChecks: Dictionary = {
	"lightRain": %RWeatherLightRain,
	"moderateRain": %RWeatherModerateRain,
	"heavyRain": %RWeatherHeavyRain,
	"lightWind": %RWeatherLightWind,
	# 每种天气按稳定 id 对应到随机模式下的勾选框.
	"moderateWind": %RWeatherModerateWind,
	"cloud": %RWeatherCloud,
	"fog": %RWeatherFog,
	"snow": %RWeatherSnow,
}
# 随机模式各天灾勾选框字典, 按稳定 id 索引.
@onready var rDisasterChecks: Dictionary = {
	"quake": %RQuakeCheck,
	"volcano": %RVolcanoCheck,
	"typhoon": %RTyphoonCheck,
}
# 雨参数区容器.
@onready var rainBlock: VBoxContainer = %RainBlock
# 小雨是否带闪电的勾选框.
@onready var rainSmallFlash: CheckBox = %RainSmallFlash
# 小雨是否带雷击的勾选框.
@onready var rainSmallThunder: CheckBox = %RainSmallThunder
# 中雨是否带闪电的勾选框.
@onready var rainModerateFlash: CheckBox = %RainModerateFlash
# 中雨是否带雷击的勾选框.
@onready var rainModerateThunder: CheckBox = %RainModerateThunder
# 大雨是否带闪电的勾选框.
@onready var rainHeavyFlash: CheckBox = %RainHeavyFlash
# 大雨是否带雷击的勾选框.
@onready var rainHeavyThunder: CheckBox = %RainHeavyThunder
# 固定雷击几率的锁勾选框.
@onready var rainThunderLock: CheckBox = %RainThunderLock
# 雷击几率滑条.
@onready var rainThunderChance: HSlider = %RainThunderChance
# 雷击几率百分比读数标签.
@onready var rainThunderValue: Label = %RainThunderValue
## 雾浓度(world events.fog) -- 面板填最小--最大两个百分数, 每片雾落地时在区间里摇一个值. 
@onready var fogDensityMin: SpinBox = %FogDensityMin
# 雾浓度上限输入框.
@onready var fogDensityMax: SpinBox = %FogDensityMax
## 飞鸟(世界事件那一段下面的独立一块) -- 三条区间 ,  同屏上限 ,  鸟速 ,  两个闸 ,  轨迹勾选 ,  追鸟四档. 
@onready var birdWaveMin: SpinBox = %BirdWaveMin
# 每波飞鸟数量上限输入框.
@onready var birdWaveMax: SpinBox = %BirdWaveMax
# 波内飞鸟间隔秒数下限输入框.
@onready var birdGapMin: SpinBox = %BirdGapMin
# 波内飞鸟间隔秒数上限输入框.
@onready var birdGapMax: SpinBox = %BirdGapMax
# 波与波间隔秒数下限输入框.
@onready var birdRestMin: SpinBox = %BirdRestMin
# 波与波间隔秒数上限输入框.
@onready var birdRestMax: SpinBox = %BirdRestMax
# 同屏飞鸟数量上限输入框.
@onready var birdActiveSpin: SpinBox = %BirdActiveSpin
# 飞鸟速度倍率输入框.
@onready var birdSpeedSpin: SpinBox = %BirdSpeedSpin
# 允许夜晚刷鸟的勾选框.
@onready var birdNightCheck: CheckBox = %BirdNightCheck
# 允许雨天刷鸟的勾选框.
@onready var birdRainCheck: CheckBox = %BirdRainCheck
# 追鸟行为下拉框.
@onready var birdChaseOption: OptionButton = %BirdChaseOption
## 自定义进场轨迹(可 N 条) -- 和默认进场线一起参与随机; 空 == 只用默认. 
var birdTracks: Array = []
# 自定义飞行轨迹列表控件.
var trackList: ItemList = null
# 自定义飞行轨迹编辑窗口实例.
var trackWindow: Window = null
# 当前打开的组独立布置窗口实例（懒加载复用） .
var layoutWindow: Window = null
# 当前独立布置窗口正在编辑的组 id .
var layoutWindowGroupId := ""
# 探针用：非空时把「保存布置」写到指定测试路径，避免覆盖真实地图模板 .
var layoutSavePathOverride := ""
# 当前正在编辑的轨迹下标, 负一表示新增.
var trackEditIndex := -1
## 轨迹勾选 -- 面板上的中文名在 tscn 里, 键用存盘的稳定 id, 顺序跟 ConstDefine.BIRD SHAPE IDS 一对一. 
@onready var birdShapeChecks: Dictionary = {
	"straight": %BirdShapeStraight,
	"longArc": %BirdShapeLongArc,
	"shortArc": %BirdShapeShortArc,
	"sCurve": %BirdShapeSCurve,
	"doubleBend": %BirdShapeDoubleBend,
	# 每种鸟形轨迹按稳定 id 对应到勾选框.
	"swoop": %BirdShapeSwoop,
	"hop": %BirdShapeHop,
	"loopSmall": %BirdShapeLoopSmall,
	"loopBig": %BirdShapeLoopBig,
	"spiral": %BirdShapeSpiral,
}
## 怪物生成 -- 三档下拉 ,  允许怪清单 ,  必刷怪清单. 两份清单都是逐条点按钮添加, 
## 每条自己选怪(数据来自数据编辑器),  填等级区间(min--max), 删除按钮各管各的. 
## 怪在游戏里刷在随机位置, 所以预览上不点选, 不画标记. 
@onready var monsterModeOption: OptionButton = %MonsterModeOption
# 必刷怪区块容器.
@onready var fixedMonsterBlock: VBoxContainer = %FixedMonsterBlock
# 必刷怪行列表容器.
@onready var fixedMonsterList: VBoxContainer = %FixedMonsterList
# 添加一条必刷怪的按钮.
@onready var addFixedMonsterButton: Button = %AddFixedMonsterButton
## 随机怪密度倍率与允许怪清单 -- 只影响 random / partial 档里按公式摇出来的那些怪. 
@onready var monsterDensitySlider: HSlider = %MonsterDensitySlider
# 随机怪密度倍率百分比读数标签.
@onready var monsterDensityValue: Label = %MonsterDensityValue
# 允许怪清单区块容器.
@onready var monsterRosterBlock: VBoxContainer = %MonsterRosterBlock
# 允许怪行列表容器.
@onready var monsterRosterList: VBoxContainer = %MonsterRosterList
# 添加一条允许怪的按钮.
@onready var addMonsterRosterButton: Button = %AddMonsterRosterButton
## 模板级默认刷新频率(天) -- 怪死之后隔几天补回出生点; 0 == 不补. 行/组可覆盖. 
@onready var monsterRespawnSpin: SpinBox = %MonsterRespawnSpin
## 遭遇回合上限 -- 走进怪的攻击范围触发的战斗最多打几回合; 0 == 不限, 打满按超时. 
@onready var monsterBattleRoundSpin: SpinBox = %MonsterBattleRoundSpin
## 单区基数 -- 每个区的公式怪底数(每区数量 == 基数 * 区缩放 * 总量倍率); 0 == 不出公式怪. 
@onready var monsterBaseSpin: SpinBox = %MonsterBaseSpin
## 敌方英雄经验开关 -- 关闭时敌方只拿金币/装备, 不涨经验; 只影响当前场景内存. 
@onready var enemyExpCheck: CheckBox = %EnemyExpCheck
## 动态等级 -- 怪等级跟随所有上阵角色最高等级 -- 浮动值; 关闭时用下面这组区间. 
@onready var monsterDynamicLevelCheck: CheckBox = %MonsterDynamicLevelCheck
## 动态等级浮动值(默认 2) -- 基准 -- 该值. 
@onready var monsterDynamicSpreadRow: HBoxContainer = %MonsterDynamicSpreadRow
# 动态等级浮动值输入框.
@onready var monsterDynamicSpreadSpin: SpinBox = %MonsterDynamicSpreadSpin
## 本图怪物等级上下限(常显) -- 动态等级调节结果也夹在这个区间内. 
@onready var monsterLevelRangeRow: HBoxContainer = %MonsterLevelRangeRow
# 怪物等级区间说明标签.
@onready var monsterLevelRangeHint: Label = %MonsterLevelRangeHint
# 本图怪物等级下限输入框.
@onready var monsterLevelMinSpin: SpinBox = %MonsterLevelMinSpin
# 本图怪物等级上限输入框.
@onready var monsterLevelMaxSpin: SpinBox = %MonsterLevelMaxSpin
## 地图等级上限 -- 对玩家角色生效, 达到后不再获得经验. 
@onready var mapLevelCapSpin: SpinBox = %MapLevelCapSpin

# 当前正在编辑的地图模板字典.
var map: Dictionary = {}
# 上次读取的地图索引修改时间, 用于检测外部更新.
var indexMtime := 0
# 是否正在后台分帧生成预览.
var generating := false
## 当前内存预览对应的模板签名; 与保存模板签名不一致就不写预览记录. 
var previewSignature := ""
## 世界事件种子 -- 面板不暴露, 每次保存时重新生成并写进模板. 
var weSeed := 12345
## 随机模式下每种天气/天灾那一根条(左频率, 右持续/范围), 按 id 存起来. 
var weatherRows: Dictionary = {}
# 随机模式下各天灾参数行控件字典.
var disasterRows: Dictionary = {}
## enemies.json 只读一次的小缓存 -- id ,  显示名, 给必刷怪清单的敌人下拉用. 
var enemiesLoaded := false
# 敌人队伍表缓存, 元素包含 id 与显示名.
var enemies: Array = []
## 组 -- 当前地图模板自己的数组(随地图 JSON 的 groups 键读写); 编辑中的组 id 决定下面那一列控件填什么. 
var groups: Array = []
# 当前正在编辑的组 id.
var editingGroupId := ""
## 容量一行字 -- 成员数 ,  自动算出的盒子占地(装什么决定多大); 落位随机, 写在文案里. 
var groupCapacity: Label = null
# 组出战人数下限输入框.
var groupBattleMin: SpinBox = null
# 组出战人数上限输入框.
var groupBattleMax: SpinBox = null
## 精英队 -- 勾选后从"精英"数据表选一支固定精英队, 成员/队长/交战都由数据行决定. 
var groupEliteCheck: CheckBox = null
# 精英队选择器所在行容器.
var groupEliteRow: HBoxContainer = null
# 精英队筛选下拉控件.
var groupElitePicker = null
# 本场出战人数行容器.
var groupBattleRow: HBoxContainer = null
# 回填精英队控件时防止回调写回的标志.
var groupEliteBinding := false
## 精英表缓存(数据编辑器"精英"页保存的 elites.json). 
var elitesLoaded := false
# 精英队伍表缓存.
var elites: Array = []
## 角色表缓存 -- 精英成员等级/名字从这里取(与 heroes.json 同一个源). 
var heroesLoaded := false
# 角色表缓存行数组.
var heroesRows: Array = []
## 手画形状表 , 用于建筑红格占地 , 计算盒子尺寸时与生成器使用同一套规则 .
var groupShapes: Dictionary = {}
## 交互参数的下拉数据 -- 建筑/宝箱来自数据编辑器的新表, 物品来自 items.json. 
var buildingsLoaded := false
# 建筑表缓存行数组.
var buildings: Array = []
# 副本表数据文件路径 -- 每次取表都重读, 数据编辑器保存后立即可见; 探针可指向临时文件.
var cavesPath := CAVES_PATH
# 宝箱表是否已经读取的标志.
var chestsLoaded := false
# 宝箱表缓存行数组.
var chests: Array = []
# 物品表是否已经读取的标志.
var itemsLoaded := false
# 物品表缓存行数组.
var items: Array = []
## 挖掘类型表(数据编辑器配的类型), 只读一次; 面板只负责每类"固定/密度". 
var digTypesLoaded := false
# 挖掘类型表缓存行数组.
var digTypes: Array = []


# 初始化下拉选项与信号连接, 载入当前地图模板并刷新界面.
func _ready() -> void:
	FillOptions()
	sizeXOption.item_selected.connect(OnSizeXSelected)
	sizeYOption.item_selected.connect(OnSizeYSelected)
	randomSeedButton.pressed.connect(OnPreview)
	saveButton.pressed.connect(Save)
	# 连接尺寸/种子/保存与四条概率滑条的界面信号.
	saveNameRandom.pressed.connect(OnRandomSaveName)
	waterSlider.value_changed.connect(OnSliderChanged)
	rockSlider.value_changed.connect(OnSliderChanged)
	forestSlider.value_changed.connect(OnSliderChanged)
	seaSlider.value_changed.connect(OnSliderChanged)
	preview.CellSelected.connect(OnCellSelected)
	visibility_changed.connect(OnVisibilityChanged)
	# 连接预览选格/面板显隐与各新增行按钮的界面信号.
	randomTimelineButton.pressed.connect(RandomTimeline)
	addTimeButton.pressed.connect(AddTimeRow.bind(0, []))
	addWeatherSetButton.pressed.connect(AddWeatherSet.bind({}))
	addGameEventButton.pressed.connect(AddGameEvent.bind({}))
	addBuildingButton.pressed.connect(AddBuildingRow.bind({}))
	addChestButton.pressed.connect(AddChestRow.bind({}))
	addEventBoxButton.pressed.connect(AddEventBoxRow.bind({}))
	# 「洞」模块添加元素按钮
	addCaveButton.pressed.connect(AddCaveRow.bind({}))
	# 动态等级开关 -- 等级区间显隐; 关闭动态等级才显示本图 min--max. 
	monsterDynamicLevelCheck.toggled.connect(func(_on: bool) -> void: RefreshMonsterLevelRange())
	monsterLevelMinSpin.value_changed.connect(func(_v: float) -> void: OnMonsterLevelRangeChanged(true))
	monsterLevelMaxSpin.value_changed.connect(func(_v: float) -> void: OnMonsterLevelRangeChanged(false))
	WireCollapseGroup(mapParamsToggle, [
		$Layout/Scroll/Box/PreviewPanel,
		$Layout/Scroll/Box/Params,
	])
	# 手感参数区的折叠节点组, 含移速/视野/揭雾与风速控件.
	WireCollapseGroup(tuneToggle, [
		$Layout/Scroll/Box/HeroSpeedLabel, $Layout/Scroll/Box/HeroSpeedSpin,
		$Layout/Scroll/Box/RevealRadiusLabel, $Layout/Scroll/Box/RevealRadiusSpin,
		$Layout/Scroll/Box/RevealStepLabel, $Layout/Scroll/Box/RevealStepSpin,
		$Layout/Scroll/Box/WindLightLabel, $Layout/Scroll/Box/WindLightSpin,
		$Layout/Scroll/Box/WindModerateLabel, $Layout/Scroll/Box/WindModerateSpin,
	])
	# 世界事件区的折叠节点组, 含模式/天灾/天气/雨与游戏事件控件.
	WireCollapseGroup(worldEventToggle, [
		$Layout/Scroll/Box/WENote,
		$Layout/Scroll/Box/WEModeRow, $Layout/Scroll/Box/WERandomBlock,
		$Layout/Scroll/Box/DisasterTitle, $Layout/Scroll/Box/DisasterPoolRow,
		$Layout/Scroll/Box/TimelineTools, $Layout/Scroll/Box/TimelineList, $Layout/Scroll/Box/AddTimeButton,
		$Layout/Scroll/Box/WeatherTitle, $Layout/Scroll/Box/WeatherList, $Layout/Scroll/Box/AddWeatherSetButton,
		$Layout/Scroll/Box/RainBlock, $Layout/Scroll/Box/FogBlock,
		$Layout/Scroll/Box/GameEventTitle, $Layout/Scroll/Box/GameEventList, $Layout/Scroll/Box/AddGameEventButton,
	])
	# 保存自定义轨迹区块生成的节点, 供飞鸟折叠组一并控制显隐.
	var _trackNodes := BuildBirdTracksSection()
	WireCollapseGroup(birdToggle, [
		$Layout/Scroll/Box/BirdNote,
		$Layout/Scroll/Box/BirdWaveRow, $Layout/Scroll/Box/BirdGapRow, $Layout/Scroll/Box/BirdRestRow,
		$Layout/Scroll/Box/BirdActiveRow, $Layout/Scroll/Box/BirdSpeedRow,
		$Layout/Scroll/Box/BirdNightCheck, $Layout/Scroll/Box/BirdRainCheck,
		$Layout/Scroll/Box/BirdShapeLabel,
		# 飞鸟形状勾选与追鸟行, 末尾拼上自定义轨迹节点.
		$Layout/Scroll/Box/BirdShapeChecks1, $Layout/Scroll/Box/BirdShapeChecks2, $Layout/Scroll/Box/BirdShapeChecks3,
		$Layout/Scroll/Box/BirdChaseRow,
	] + _trackNodes)
	WireCollapseGroup(monsterToggle, [
		$Layout/Scroll/Box/MonsterModeRow, $Layout/Scroll/Box/MonsterModeHint,
		$Layout/Scroll/Box/MonsterRespawnBlock,
		$Layout/Scroll/Box/MonsterDensityBlock, $Layout/Scroll/Box/MonsterRosterBlock,
		$Layout/Scroll/Box/FixedMonsterBlock,
	])
	# 交互与挖掘区块的折叠接线, 并重建组编辑区.
	WireCollapse(caveToggle, caveBody, false)
	WireCollapse(interactToggle, interactBody)
	WireCollapse(buildingToggle, buildingBlock)
	WireCollapse(chestToggle, chestBlock)
	WireCollapse(eventBoxToggle, eventBoxBlock)
	WireCollapse(digToggle, digBody)
	WireGroupBlock()
	weModeOption.clear()
	weModeOption.add_item("固定（按下面的表）", 0)
	weModeOption.set_item_metadata(0, "fixed")
	# 继续填充世界事件模式的随机与完全随机选项.
	weModeOption.add_item("随机（按种子摇）", 1)
	weModeOption.set_item_metadata(1, "random")
	weModeOption.add_item("完全随机（每轮重摇）", 2)
	weModeOption.set_item_metadata(2, "fullRandom")
	SelectOptionMeta(weModeOption, "fullRandom")
	weModeOption.item_selected.connect(func(_index: int) -> void:
		ApplyWorldMode(CurrentWorldMode()))
	BuildRandomRows()
	SetupContentModeUi()
	# 刷新密度与雷击读数, 应用模式并初始化滑条与模板载入.
	monsterDensitySlider.value_changed.connect(func(_value: float) -> void: UpdateDensityLabel())
	UpdateDensityLabel()
	rainThunderChance.value_changed.connect(func(_value: float) -> void: UpdateThunderLabel())
	UpdateThunderLabel()
	ApplyWorldMode(CurrentWorldMode())
	RollWorldRandom()
	UpdateSliderLabels()
	indexMtime = FileAccess.get_modified_time(INDEX_PATH)
	LoadCurrent()


# 每帧检查地图索引是否变化, 外部更新时自动重新载入.
func _process(_delta: float) -> void:
	if not is_visible_in_tree() or generating:
		return
	if not FileAccess.file_exists(INDEX_PATH):
		return
	# 读取地图索引当前修改时间, 与上次记录比较.
	var _mtime := FileAccess.get_modified_time(INDEX_PATH)
	if _mtime != indexMtime:
		indexMtime = _mtime
		LoadCurrent()


## 面板重新显示时, 仅外部改了 current.json(修改时间变化)才重读; 切页签回来保留当前预览, 不再被模板覆盖. 
func OnVisibilityChanged() -> void:
	if not visible or generating:
		return
	# 记录当前索引修改时间, 与上次比对.
	var _mtime := FileAccess.get_modified_time(INDEX_PATH)
	if _mtime != 0 and _mtime != indexMtime:
		indexMtime = _mtime
		LoadCurrent()


# 填充尺寸/人数/追鸟等下拉选项并选中默认值.
func FillOptions() -> void:
	# 可选的地图尺寸档位列表.
	var _sizes := [32, 48, 64, 128, 256, 512, 1024]
	# 依次处理宽高两个尺寸下拉框.
	for _rawOption in [sizeXOption, sizeYOption]:
		# 当前处理的尺寸下拉框引用.
		var _option := _rawOption as OptionButton
		_option.clear()
		# 把每个尺寸档位加入当前下拉框.
		for _value in _sizes:
			_option.add_item(str(_value), _value)
		_option.select(0)
	sizeXValue = sizeXOption.get_selected_id()
	sizeYValue = sizeYOption.get_selected_id()
	playersOption.clear()
	playersOption.add_item("1 人", 1)
	playersOption.add_item("2 人", 2)
	playersOption.select(1)
	# 追鸟行为四档 -- 显示中文, 挂稳定 id; 默认"逃离"就是现在游戏里的行为. 
	birdChaseOption.clear()
	# 追鸟下拉的递增项下标.
	var _chaseIndex := 0
	# 遍历追鸟行为配置里的稳定 id.
	for _id in ADVENTURE_MODEL_DEFINE.BIRD_CHASE_NAMES.keys():
		birdChaseOption.add_item(str(ADVENTURE_MODEL_DEFINE.BIRD_CHASE_NAMES[_id]), _chaseIndex)
		birdChaseOption.set_item_metadata(_chaseIndex, str(_id))
		_chaseIndex += 1
	birdChaseOption.select(0)


# 读取当前地图模板, 把尺寸/概率/怪物/交互等参数回填到面板.
func LoadCurrent() -> void:
	if not FileAccess.file_exists(INDEX_PATH):
		LoadTemplateMissing()
		return
	# 读取当前地图索引字典.
	var _index: Dictionary = GEN.LoadMap(INDEX_PATH)
	# 索引里记录的地图文件路径.
	var _path := str(_index.get("path", ""))
	if not _path.begins_with("res://") or not FileAccess.file_exists(_path):
		LoadTemplateMissing()
		return
	# 读取到的地图模板字典.
	var _loaded: Dictionary = GEN.LoadMap(_path)
	if _loaded.is_empty():
		LoadTemplateMissing()
		return
	previewSignature = ""
	# 纯参数模板查编辑器预览映射表, 模板签名一致才并入生成数据用于显示.
	var _preview: Dictionary = LoadPreviewFor(_path, _loaded)
	if not _preview.is_empty():
		previewSignature = str(_preview.get("templateHash", ""))
		for _key in GENERATED_ONLY_KEYS:
			if _preview.has(_key):
				_loaded[_key] = _preview[_key]
	map = _loaded
	# 旧全量模板自带地形时记下当前预览签名, 下次保存会拆成纯参数加预览文件.
	if previewSignature.is_empty() and not (map.get("tiles", []) as Array).is_empty():
		previewSignature = TemplateSignature(TemplateDoc())
	# 模板记录的宽度.
	var _loadedW := int(_loaded.get("width", 32))
	# 模板记录的高度.
	var _loadedH := int(_loaded.get("height", 32))
	EnsureOption(sizeXOption, _loadedW)
	EnsureOption(sizeYOption, _loadedH)
	SelectById(sizeXOption, _loadedW)
	SelectById(sizeYOption, _loadedH)
	sizeXValue = _loadedW
	sizeYValue = _loadedH
	SelectById(playersOption, int(_loaded.get("players", 2)))
	seedSpin.value = int(_loaded.get("seed", 12345))
	# 模板里的生成选项字典.
	var _options: Dictionary = _loaded.get("options", {})
	zoneLandSpin.value = float(_options.get("zoneLandCells", GEN.ZONE_LAND_CELLS_DEFAULT))
	debugPanelCheck.set_pressed_no_signal(bool(_options.get("showWeatherDebug", true)))
	ridgeMergeSpin.value = float(_options.get("ridgeMergeGap", GEN.RIDGE_MERGE_GAP_DEFAULT))
	# 回填经验开关/动态等级/等级上限与本图怪物等级区间.
	enemyExpCheck.set_pressed_no_signal(bool(_loaded.get("enemyExpEnabled", true)))
	monsterDynamicLevelCheck.set_pressed_no_signal(bool(_loaded.get("monsterDynamicLevel", false)))
	monsterDynamicSpreadSpin.set_value_no_signal(float(maxi(0, int(_loaded.get("monsterDynamicSpread", 2)))))
	mapLevelCapSpin.set_value_no_signal(float(clampi(int(_loaded.get("mapLevelCap", 65535)), 1, 65535)))
	monsterLevelMinSpin.set_value_no_signal(float(maxi(1, int(_loaded.get("monsterLevelMin", 1)))))
	monsterLevelMaxSpin.set_value_no_signal(float(clampi(int(_loaded.get("monsterLevelMax", 65535)), 1, 65535)))
	RefreshMonsterLevelRange()
	# 矿洞 -- 旧地图没有这两个键时按常量默认显示(每区 1 座, 间距 4). 
	minePerZoneSpin.set_value_no_signal(float(maxi(0, int(_loaded.get("minePerZone", GEN.MINE_PER_ZONE_DEFAULT)))))
	mineSpacingSpin.set_value_no_signal(float(maxi(0, int(_loaded.get("mineSpacing", GEN.MINE_SPACING_DEFAULT)))))
	# 模板是否自带生成地形.
	var _hasTiles := not (_loaded.get("tiles", []) as Array).is_empty()
	zoneCountLabel.text = ZoneCountText((_loaded.get("zones", []) as Array).size()) if _hasTiles else "—（未生成，运行时按参数生成）"
	if not _options.is_empty():
		waterSlider.value = float(_options.get("water", 0.12)) * 100.0
		rockSlider.value = float(_options.get("rock", 0.08)) * 100.0
		forestSlider.value = float(_options.get("forest", 0.16)) * 100.0
		seaSlider.value = float(_options.get("sea", 0.0)) * 100.0
	UpdateSliderLabels()
	preview.SetMap(map)
	# 当前地图文件名去掉扩展名.
	var _loadedName := _path.get_file().get_basename()
	saveNameEdit.text = "" if _loadedName == "world" else _loadedName
	ApplyWorldEvents(_loaded.get(ConstDefine.FIELD_WORLD_EVENTS, {}))
	ApplyInteractables(_loaded.get(ConstDefine.FIELD_INTERACTABLES, {}))
	ApplyClock(_loaded.get("clock", {}))
	# 回填手感/怪物生成/挖掘与组等其余参数段.
	ApplyTuning(_loaded.get(ConstDefine.FIELD_TUNING, {}))
	ApplyContentModeData(_loaded)
	ApplyDigData(_loaded)
	ApplyGroups(_loaded.get("groups", []))
	ApplyCaves(_loaded.get("caves", []))
	if _hasTiles:
		# 已载入地图的统计汇总.
		var _stats := GEN.Summary(map)
		statusLabel.text = "已载入世界地图 %s · %d×%d · 水 %d 格（%d%%）" % [
			str(_loaded.get("id", "")), int(_stats["width"]), int(_stats["height"]),
			int(_stats["water"]), int(round(100.0 * float(_stats["water"]) / maxf(1.0, float(int(_stats["width"]) * int(_stats["height"]))))),
		]
	# 没有生成地形时改用模板说明文本.
	else:
		statusLabel.text = "已载入地图模板 %s · %d×%d（只有参数；点「生成预览」可看图）" % [
			str(_loaded.get("id", "")), _loadedW, _loadedH,
		]
	infoLabel.text = "游戏每次进入会按这里的参数（尺寸/人数/区域/滑杆/昼夜时长/怪物三档/组）重新随机生成；这张图用于预览和回读参数。"


## 没有模板文件时不再自动全量生成 -- 参数保持默认, 直接保存即可(运行时会按参数生成). 
func LoadTemplateMissing() -> void:
	previewSignature = ""
	map = {}
	preview.SetMap({})
	statusLabel.text = "没有地图模板：参数为默认值，点「生成预览」后再「保存」。"
	infoLabel.text = "保存写纯参数模板并把预览记录存到编辑器目录；点「生成预览」才会按当前参数生成一张图。"
	SetActionStatus("没有模板：调好参数点「生成预览」，再点「保存」")


# 按选项 id 选中下拉项.
func SelectById(option: OptionButton, value: int) -> void:
	# 遍历下拉项下标查找匹配 id.
	for _i in range(option.item_count):
		if option.get_item_id(_i) == value:
			option.select(_i)
			return


# 宽度下拉变化时同步宽度值并处理锁定联动.
func OnSizeXSelected(index: int) -> void:
	SyncSize(true, sizeXOption.get_item_id(index))


# 高度下拉变化时同步高度值并处理锁定联动.
func OnSizeYSelected(index: int) -> void:
	SyncSize(false, sizeYOption.get_item_id(index))


## 锁定时按上一次的 X--Y 比例推另一轴; 落到最近的下拉档位. 
func SyncSize(changedX: bool, newValue: int) -> void:
	if syncingSize:
		return
	# 联动前记录的宽度值.
	var _oldX := sizeXValue
	# 联动前记录的高度值.
	var _oldY := sizeYValue
	if changedX:
		sizeXValue = newValue
	else:
		sizeYValue = newValue
	# 大图提醒(原大地图按钮的提示语) -- 选了 1024 就告诉代价. 
	if maxi(sizeXValue, sizeYValue) >= 1024:
		infoLabel.text = "大图约 105 万格，预览生成/进世界都更久；改完尺寸要点「生成预览」重建后再「保存」。"
	if not sizeLock.button_pressed:
		return
	if changedX:
		if _oldX <= 0:
			return
		# 按原宽高比算出的目标高度.
		var _targetY := int(round(float(_oldY) * float(newValue) / float(_oldX)))
		syncingSize = true
		SelectNearest(sizeYOption, _targetY)
		sizeYValue = sizeYOption.get_selected_id()
		syncingSize = false
	else:
		if _oldY <= 0:
			return
		# 按原宽高比算出的目标宽度.
		var _targetX := int(round(float(_oldX) * float(newValue) / float(_oldY)))
		syncingSize = true
		SelectNearest(sizeXOption, _targetX)
		sizeXValue = sizeXOption.get_selected_id()
		syncingSize = false


# 在尺寸下拉中选中与目标值最接近的档位.
func SelectNearest(option: OptionButton, value: int) -> void:
	if option.item_count == 0:
		return
	# 当前最接近的选项下标.
	var _bestIndex := 0
	# 当前最小差值, 初始设得很大.
	var _bestDistance := 1 << 30
	# 遍历尺寸下拉的每个选项.
	for _i in range(option.item_count):
		# 当前选项值与目标值的差值.
		var _distance := absi(option.get_item_id(_i) - value)
		if _distance < _bestDistance:
			_bestDistance = _distance
			_bestIndex = _i
	option.select(_bestIndex)


## 外部地图的尺寸/区数可能不在当前下拉列表里(编辑器里脚本是旧版没重载时), 就补一项再选中. 
func EnsureOption(option: OptionButton, value: int) -> void:
	# 遍历下拉项查找目标值.
	for _i in range(option.item_count):
		if option.get_item_id(_i) == value:
			return
	# 补项时显示的文本.
	var _label := str(value)
	if option == playersOption:
		_label = "%d 人" % value
	option.add_item(_label, value)


## 区数不是填出来的 -- 陆地格数 / "陆地/区"这个密度算出来, 面板只显示结果. 
func ZoneCountText(zones: int) -> String:
	return "%d 区（按陆地自动）" % zones


# 概率滑条变化时刷新各百分比读数.
func OnSliderChanged(_value: float) -> void:
	UpdateSliderLabels()


## 怪物等级 min--max 常显(动态调节也受它约束); 浮动值只在动态等级开启时显示. 
func RefreshMonsterLevelRange() -> void:
	# 动态等级开关是否开启.
	var _dynamic := monsterDynamicLevelCheck.button_pressed
	if monsterDynamicSpreadRow != null:
		monsterDynamicSpreadRow.visible = _dynamic


## min/max 互斥 -- min 超过 max 就把 max 顶上去, 反之亦然, 避免存出空区间. 
func OnMonsterLevelRangeChanged(changedMin: bool) -> void:
	# 当前等级下限.
	var _lo := int(monsterLevelMinSpin.value)
	# 当前等级上限.
	var _hi := int(monsterLevelMaxSpin.value)
	if _lo <= _hi:
		return
	if changedMin:
		monsterLevelMaxSpin.set_value_no_signal(float(_lo))
	else:
		monsterLevelMinSpin.set_value_no_signal(float(_hi))


# 刷新水/岩/林/海四个滑条的百分比文本.
func UpdateSliderLabels() -> void:
	waterValue.text = "%d%%" % int(waterSlider.value)
	rockValue.text = "%d%%" % int(rockSlider.value)
	forestValue.text = "%d%%" % int(forestSlider.value)
	seaValue.text = "%d%%" % int(seaSlider.value)


## 种子旁的"生成预览" -- 换地图种子和世界事件种子, 再按新种子重摇未锁定的天气/灾害条. 
## 种子只影响预览, 不写盘; 保存时按当前值直接写, 不再换种子. 
func OnPreview() -> void:
	# 用于换种子的随机数生成器.
	var _rng := RandomNumberGenerator.new()
	_rng.randomize()
	seedSpin.value = _rng.randi_range(1, 999999)
	weSeed = _rng.randi_range(1, 999999)
	Generate()


# 组装当前参数并分帧生成地图预览, 结束后刷新统计与提示; rollWorld 为 false 时保留世界事件控件不重摇.
func Generate(rollWorld: bool = true) -> void:
	if generating:
		return
	previewSignature = ""
	SetGenerating(true)
	SetActionStatus("预览生成中…")
	if rollWorld:
		RollWorldRandom()
	# 取当前下拉选中的地图宽度.
	var _mapW := sizeXOption.get_selected_id()
	# 取当前下拉选中的地图高度.
	var _mapH := sizeYOption.get_selected_id()
	sizeXValue = _mapW
	sizeYValue = _mapH
	# 当前输入框里的地图种子.
	var _seedValue := int(seedSpin.value)
	# 收集当前宝箱配置供生成器使用.
	var _chestPlacements: Array = CollectInteractables().get("chests", [])
	# 传给地图生成器的完整选项字典.
	var _options := {
		"width": _mapW,
		"height": _mapH,
		"players": playersOption.get_selected_id(),
		"zoneLandCells": int(zoneLandSpin.value),
		"ridgeMergeGap": int(ridgeMergeSpin.value),
		"seed": _seedValue,
		"water": waterSlider.value / 100.0,
		# 地图尺寸/人数/区域与四项地形比例参数.
		"rock": rockSlider.value / 100.0,
		"forest": forestSlider.value / 100.0,
		"sea": seaSlider.value / 100.0,
		"contentMode": CurrentContentMode(),
		"fixedMonsters": CollectFixedMonsters(),
		"monsterDensity": monsterDensitySlider.value / 100.0,
		"monsterRoster": CollectMonsterRoster(),
		# 怪物刷新频率与单区基数, 和运行时生成口径对齐.
		"monsterRespawnDays": int(monsterRespawnSpin.value),
		"monsterBase": int(monsterBaseSpin.value),
		"monsterDynamicLevel": monsterDynamicLevelCheck.button_pressed,
		"monsterDynamicSpread": int(monsterDynamicSpreadSpin.value),
		# 预览没有上阵角色, 动态等级基准取怪物等级下限, 与运行时的上阵最高等级同一入口.
		"dynamicLevelBase": maxi(1, int(monsterLevelMinSpin.value)) if monsterDynamicLevelCheck.button_pressed else 0,
		# 怪物等级/矿洞/挖掘与组等生成参数.
		"mapLevelCap": int(mapLevelCapSpin.value),
		"monsterLevelMin": int(monsterLevelMinSpin.value),
		"monsterLevelMax": int(monsterLevelMaxSpin.value),
		"minePerZone": int(minePerZoneSpin.value),
		"mineSpacing": int(mineSpacingSpin.value),
		"dig": CollectDig(),
		"groups": groups,
		"caves": CollectCaveRows(),
		"chestPlacements": _chestPlacements,
	}
	# 地图生成任务对象, 支持分步执行.
	var _job: Variant = GEN.CreateJob(_options)
	# 记录生成开始时刻用于显示耗时.
	var _started := Time.get_ticks_msec()
	infoLabel.text = "预览生成中，完成后自动更新。"
	while not bool(_job.Done):
		# 本帧分片生成的时间上限.
		var _deadline := Time.get_ticks_usec() + GEN_SLICE_US
		while not bool(_job.Done) and Time.get_ticks_usec() < _deadline:
			_job.Step()
		# 拼装当前生成进度提示文本.
		var _progressText := "预览生成 %d%% · %s · %.1fs" % [
			int(float(_job.Progress) * 100.0), str(_job.Status),
			float(Time.get_ticks_msec() - _started) / 1000.0,
		]
		statusLabel.text = _progressText
		SetActionStatus(_progressText)
		await get_tree().process_frame
	# 生成结束后取回地图, 失败时提示并恢复按钮状态.
	map = _job.Map
	if map.is_empty():
		statusLabel.text = "预览生成失败：没有返回地图"
		infoLabel.text = "只影响预览，不写盘；请重试。"
		SetActionStatus("预览生成失败：没有返回地图")
		previewSignature = ""
		SetGenerating(false)
		return
	# 按种子生成地图 id.
	var _id := "map_%d" % _seedValue
	map["id"] = _id
	map[ConstDefine.FIELD_WORLD_EVENTS] = CollectWorldEvents()
	map["clock"] = CollectClock()
	map[ConstDefine.FIELD_TUNING] = CollectTuning()
	map[ConstDefine.FIELD_INTERACTABLES] = CollectInteractables()
	# 新生成的图也带上当前模板的分组 , 保证预览和保存结果一致 .
	map["groups"] = groups
	# 预览图同步带上「洞」模块数据
	map["caves"] = CollectCaveRows()
	map["enemyExpEnabled"] = enemyExpCheck.button_pressed
	map["monsterDynamicLevel"] = monsterDynamicLevelCheck.button_pressed
	map["monsterDynamicSpread"] = int(monsterDynamicSpreadSpin.value)
	map["mapLevelCap"] = int(mapLevelCapSpin.value)
	map["monsterLevelMin"] = int(monsterLevelMinSpin.value)
	map["monsterLevelMax"] = int(monsterLevelMaxSpin.value)
	# 补齐面板其余参数, 让内存地图与保存出的模板字段一致.
	ApplyParamsToMap()
	preview.SetMap(map)
	# 生成完成后的地图统计汇总.
	var _stats := GEN.Summary(map)
	statusLabel.text = "预览已生成 %d×%d · %d 区 · %d 物件 · 道路 %d 格 · 水域 %d 格" % [
		int(_stats["width"]), int(_stats["height"]), int(_stats["zones"]),
		int(_stats["objects"]), int(_stats["roads"]), int(_stats["water"]),
	]
	zoneCountLabel.text = ZoneCountText(int(_stats["zones"]))
	# 补充提示文案并恢复生成按钮状态.
	infoLabel.text = "点下面地图里的格子查看地形和物件；点「保存」才会写入 MapData。"
	statusLabel.text += " · 仅预览，不写盘"
	var _layoutMisses := CheckFixedLayoutPreviewMissing(map, groups)
	if not _layoutMisses.is_empty():
		statusLabel.text += "\n【独立布置警告】" + "；".join(PackedStringArray(_layoutMisses))
		infoLabel.text = "有独立布置组未在预览图中落位：" + " / ".join(PackedStringArray(_layoutMisses))
	SetActionStatus("预览已生成 %d×%d · %d 区 · %d 物件 · 种子 %d（不写盘）" % [
		int(_stats["width"]), int(_stats["height"]), int(_stats["zones"]),
		int(_stats["objects"]), _seedValue,
	])
	previewSignature = TemplateSignature(TemplateDoc())
	SetGenerating(false)


# 切换生成中状态并禁用相关输入控件.
func SetGenerating(on: bool) -> void:
	generating = on
	saveButton.disabled = on
	sizeXOption.disabled = on
	sizeYOption.disabled = on
	sizeLock.disabled = on
	randomSeedButton.disabled = on
	seedSpin.editable = not on


## 按钮下方那行反馈 -- 生成进度, 生成/保存的成败与图名. 老面板实例里没有这个节点, 判空防炸. 
func SetActionStatus(text: String) -> void:
	if actionStatus != null:
		actionStatus.text = text


## 参数是常量 -- 保存时按面板当前值全部写盘, 不要求先点生成. 
## 只有预览图(tiles/objects/zones)还是上次生成的那张, 尺寸改了它不跟着变. 
func ApplyParamsToMap() -> void:
	# 当前面板选中的宽度.
	var _mapW := sizeXOption.get_selected_id()
	# 当前面板选中的高度.
	var _mapH := sizeYOption.get_selected_id()
	map["width"] = _mapW
	map["height"] = _mapH
	map["players"] = playersOption.get_selected_id()
	map["seed"] = int(seedSpin.value)
	# options 是共享字典 -- 只改本面板负责的键, 保留 growth enabled 等其它键, 避免保存时丢字段. 
	var _options: Dictionary = map.get("options", {}) as Dictionary
	_options["water"] = waterSlider.value / 100.0
	_options["rock"] = rockSlider.value / 100.0
	_options["forest"] = forestSlider.value / 100.0
	_options["sea"] = seaSlider.value / 100.0
	_options["zoneLandCells"] = int(zoneLandSpin.value)
	_options["ridgeMergeGap"] = int(ridgeMergeSpin.value)
	_options["showWeatherDebug"] = debugPanelCheck.button_pressed
	# 写回怪物等级/经验等模板级字段.
	map["options"] = _options
	map["enemyExpEnabled"] = enemyExpCheck.button_pressed
	map["monsterDynamicLevel"] = monsterDynamicLevelCheck.button_pressed
	map["monsterDynamicSpread"] = int(monsterDynamicSpreadSpin.value)
	map["mapLevelCap"] = int(mapLevelCapSpin.value)
	map["monsterLevelMin"] = int(monsterLevelMinSpin.value)
	map["monsterLevelMax"] = int(monsterLevelMaxSpin.value)
	# 怪物三档与必刷怪清单也属于"参数", 跟着宽高/种子一起按面板当前值写盘. 
	map["contentMode"] = CurrentContentMode()
	map["fixedMonsters"] = CollectFixedMonsters()
	map["monsterDensity"] = monsterDensitySlider.value / 100.0
	map["monsterRoster"] = CollectMonsterRoster()
	# 默认刷新频率也是参数 , 单位为天 . 为 0 表示不补充 , 运行时按同一规则读取 .
	map["monsterRespawnDays"] = int(monsterRespawnSpin.value)
	map["monsterBase"] = int(monsterBaseSpin.value)
	# 矿洞数量与间距 -- 跟怪物基数一样, 属于模板级参数, 存盘时按面板当前值写. 
	map["minePerZone"] = int(minePerZoneSpin.value)
	map["mineSpacing"] = int(mineSpacingSpin.value)
	# 遭遇战斗回合上限 -- 0 == 不限; 世界遭遇请求会把它当 max rounds 发给战斗. 
	map["monsterBattleRounds"] = int(monsterBattleRoundSpin.value)
	# 组随模板存 -- 这张图自己的组写进同一个 JSON; 其它工具/探针读 generate 结果时也带这一键. 
	map["groups"] = groups
	# 「洞」模块随模板存进同一个 JSON
	map["caves"] = CollectCaveRows()
	# 挖掘配置只记录启用的类型以及固定或密度规则 , 类型内容在数据编辑器中维护 .
	map["dig"] = CollectDig()


# 保存纯参数模板与编辑器预览记录: 预览必须与当前参数一致, 否则拒存并提示重新生成.
func Save() -> void:
	# 先把面板当前参数收集进内存地图.
	ApplyParamsToMap()
	map[ConstDefine.FIELD_WORLD_EVENTS] = CollectWorldEvents()
	map["clock"] = CollectClock()
	map[ConstDefine.FIELD_TUNING] = CollectTuning()
	map[ConstDefine.FIELD_INTERACTABLES] = CollectInteractables()
	# 当前参数模板签名; 预览缺失或与参数不一致时拒绝保存.
	var _sig := TemplateSignature(TemplateDoc())
	var _tiles: Variant = map.get("tiles", [])
	var _hasPreview := (_tiles is Array) and not (_tiles as Array).is_empty()
	if not _hasPreview or previewSignature.is_empty() or previewSignature != _sig:
		var _message := "预览缺失或与当前参数不一致：先点「生成预览」再保存"
		statusLabel.text = _message
		infoLabel.text = "保存写纯参数模板并记录同一份参数的预览；没生成或改过尺寸和参数后要先重新生成预览。"
		SetActionStatus(_message)
		return
	# 默认按种子生成的地图 id.
	var _id := "map_%d" % int(seedSpin.value)
	# 默认保存到 world.json.
	var _path := WORLD_MAP_PATH
	# 清洗后的自定义文件名.
	var _name := CleanName(saveNameEdit.text)
	if not _name.is_empty():
		_id = _name
		_path = SAVE_DIR.path_join(_name + ".json")
	PersistCurrent(_id, _path)


# 生成一个随机的保存文件名填入输入框.
func OnRandomSaveName() -> void:
	# 用于生成随机后缀的随机数生成器.
	var _rng := RandomNumberGenerator.new()
	_rng.randomize()
	saveNameEdit.text = "world_%d" % _rng.randi_range(1000, 9999)


## 文件名只留小写字母, 数字, 下划线和连字符. 
func CleanName(raw: String) -> String:
	# 去掉首尾空白并转小写的输入文件名.
	var _text := raw.strip_edges().to_lower()
	# 清洗后的安全文件名.
	var _result := ""
	# 遍历文件名每个字符下标.
	for _i in range(_text.length()):
		# 当前字符的 Unicode 码点.
		var _code := _text.unicode_at(_i)
		# 当前字符对应的字符串.
		var _ch := String.chr(_code)
		if (_code >= 97 and _code <= 122) or (_code >= 48 and _code <= 57) or _ch == "_" or _ch == "-":
			_result += _ch
		elif _ch == " ":
			_result += "_"
	return _result


## 纯参数模板文档 -- 只剔除编辑器预览专用的生成数据块, 游戏运行时只读这份.
func TemplateDoc() -> Dictionary:
	var _doc := map.duplicate()
	for _key in GENERATED_ONLY_KEYS:
		_doc.erase(_key)
	return _doc


## 模板对应的编辑器预览文件路径, 统一放在 EditorPreview 目录, 不进游戏包.
func PreviewPathFor(mapPath: String) -> String:
	return PREVIEW_DIR.path_join(mapPath.get_file().get_basename() + ".preview.json")


## 模板参数签名 -- 剔除标识键并按键名排序后哈希, 判断预览记录是否还对应这份模板.
func TemplateSignature(doc: Dictionary) -> String:
	var _copy: Dictionary = doc.duplicate(true)
	for _key in PREVIEW_IGNORED_KEYS:
		_copy.erase(_key)
	var _parsed: Variant = JSON.parse_string(JSON.stringify(_copy))
	return CanonicalText(_parsed).sha256_text()


## 值的规范文本 -- 字典按键名排序, 数组保持顺序, 标量统一成 JSON 文本.
func CanonicalText(value: Variant) -> String:
	if value is Dictionary:
		var _keys: Array = (value as Dictionary).keys()
		_keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
		var _parts: Array = []
		for _key in _keys:
			_parts.append(JSON.stringify(str(_key)) + ":" + CanonicalText((value as Dictionary)[_key]))
		return "{" + ",".join(_parts) + "}"
	if value is Array:
		var _parts: Array = []
		for _item in value:
			_parts.append(CanonicalText(_item))
		return "[" + ",".join(_parts) + "]"
	return JSON.stringify(value)


## 读编辑器预览映射表: 模板路径到预览文件路径与模板签名.
func LoadPreviewIndex() -> Dictionary:
	if not FileAccess.file_exists(PREVIEW_INDEX_PATH):
		return {}
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PREVIEW_INDEX_PATH))
	return _parsed if _parsed is Dictionary else {}


## 写编辑器预览映射表.
func SavePreviewIndex(index: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PREVIEW_DIR))
	var _file := FileAccess.open(PREVIEW_INDEX_PATH, FileAccess.WRITE)
	if _file == null:
		return false
	_file.store_string(JSON.stringify(index, "\t"))
	_file.close()
	return true


## 按模板路径查预览记录; 模板签名与预览文件签名都对得上才返回预览数据.
func LoadPreviewFor(templatePath: String, templateDoc: Dictionary) -> Dictionary:
	var _index := LoadPreviewIndex()
	var _rawEntry: Variant = _index.get(templatePath, null)
	if not (_rawEntry is Dictionary):
		return {}
	var _entry: Dictionary = _rawEntry
	var _hash := str(_entry.get("templateHash", ""))
	if _hash.is_empty() or _hash != TemplateSignature(templateDoc):
		return {}
	var _previewPath := str(_entry.get("previewPath", ""))
	if _previewPath.is_empty() or not FileAccess.file_exists(_previewPath):
		return {}
	var _preview: Dictionary = GEN.LoadMap(_previewPath)
	if _preview.is_empty() or str(_preview.get("templateHash", "")) != _hash:
		return {}
	return _preview


## 把当前内存预览写进编辑器目录并登记映射; 参数不一致或没生成时清掉旧记录.
func PersistPreview(templatePath: String, templateDoc: Dictionary) -> bool:
	var _tiles: Variant = map.get("tiles", [])
	if previewSignature.is_empty() or TemplateSignature(templateDoc) != previewSignature \
			or not (_tiles is Array) or (_tiles as Array).is_empty():
		RemovePreview(templatePath)
		return false
	# 预览数据只存生成块与模板签名.
	var _previewPath := PreviewPathFor(templatePath)
	var _payload: Dictionary = {"templateHash": previewSignature}
	for _key in GENERATED_ONLY_KEYS:
		if map.has(_key):
			_payload[_key] = map[_key]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PREVIEW_DIR))
	if not GEN.SaveMap(_payload, _previewPath):
		RemovePreview(templatePath)
		return false
	# 映射表登记模板路径到预览文件.
	var _index := LoadPreviewIndex()
	_index[templatePath] = {"previewPath": _previewPath, "templateHash": previewSignature}
	if not SavePreviewIndex(_index):
		RemovePreview(templatePath)
		return false
	return true


## 删除模板对应的预览记录与预览文件.
func RemovePreview(templatePath: String) -> void:
	var _index := LoadPreviewIndex()
	var _previewPath := PreviewPathFor(templatePath)
	if _index.has(templatePath):
		var _entry: Variant = _index[templatePath]
		if _entry is Dictionary and not str((_entry as Dictionary).get("previewPath", "")).is_empty():
			_previewPath = str((_entry as Dictionary).get("previewPath", _previewPath))
		_index.erase(templatePath)
		SavePreviewIndex(_index)
	if FileAccess.file_exists(_previewPath):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_previewPath))


# 保存纯参数模板 JSON 与编辑器预览记录, 并更新 current.json 索引.
func PersistCurrent(id: String, path: String) -> bool:
	map["id"] = id
	# 模板文件只写纯参数, 生成数据单独写编辑器目录.
	var _doc := TemplateDoc()
	_doc["id"] = id
	if not GEN.SaveMap(_doc, path):
		statusLabel.text = "保存失败：" + path
		SetActionStatus("保存失败：" + path)
		return false
	# 要写入 current.json 的索引字典.
	var _index := {"id": id, "path": path, "savedAt": Time.get_unix_time_from_system()}
	# 打开的地图索引文件对象.
	var _indexFile := FileAccess.open(INDEX_PATH, FileAccess.WRITE)
	if _indexFile == null:
		# 打开索引文件失败时的错误码.
		var _openError := FileAccess.get_open_error()
		statusLabel.text = "保存失败：地图文件已写，但当前地图索引写入失败（错误码 %d）" % _openError
		SetActionStatus("保存失败：无法写入 current.json（错误码 %d）" % _openError)
		return false
	_indexFile.store_string(JSON.stringify(_index, "	"))
	_indexFile.flush()
	# 写入索引文件后的错误码.
	var _writeError := _indexFile.get_error()
	_indexFile.close()
	if _writeError != OK:
		statusLabel.text = "保存失败：地图文件已写，但当前地图索引写入失败（错误码 %d）" % _writeError
		SetActionStatus("保存失败：写入 current.json 失败（错误码 %d）" % _writeError)
		return false
	# 写入成功后刷新索引时间与保存提示并扫描资源.
	indexMtime = FileAccess.get_modified_time(INDEX_PATH)
	# 写入与纯参数模板一致的编辑器预览记录与映射表.
	var _previewSaved := PersistPreview(path, _doc)
	statusLabel.text = "已保存 " + path + ("（纯参数模板 + 编辑器预览记录）" if _previewSaved else "（纯参数模板）")
	SetActionStatus("保存成功「%s」%d×%d · 纯参数模板%s → %s" % [
		id, int(_doc.get("width", 0)), int(_doc.get("height", 0)),
		" + 预览记录" if _previewSaved else "", path,
	])
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()
	return true


# 在预览中点击格子时显示该格地形与物件信息.
func OnCellSelected(cell: Vector2i) -> void:
	if map.is_empty():
		return
	# 地图地块二维数组.
	var _tiles: Array = map.get("tiles", [])
	if cell.y < 0 or cell.y >= _tiles.size():
		return
	# 点击位置所在的地块行.
	var _row: Array = _tiles[cell.y]
	if cell.x < 0 or cell.x >= _row.size():
		return
	# 点击格子对应的地形编号.
	var _terrain := int(_row[cell.x])
	# 拼装给用户看的格子信息文本.
	var _text := "(%d, %d) · %s" % [cell.x + 1, cell.y + 1, GEN.TerrainName(_terrain)]
	# 遍历地图物件寻找该格上的物件.
	for _obj in map.get("objects", []):
		if _obj is Dictionary and int((_obj as Dictionary).get("x", -1)) == cell.x and int((_obj as Dictionary).get("y", -1)) == cell.y:
			_text += " · " + GEN.ObjectName(_obj as Dictionary)
			break
	infoLabel.text = _text


# ------------------------------------------------------------------ 昼夜时长

## 白天/夜晚各多少现实分钟, 天黑/天亮各从几点起渐变, 跟着这张图存; 游戏每次进入按这些值开表.
func CollectClock() -> Dictionary:
	return {
		ConstDefine.FIELD_DAY_MINUTES: OneDecimal(dayMinutesSpin.value),
		ConstDefine.FIELD_NIGHT_MINUTES: OneDecimal(nightMinutesSpin.value),
		ConstDefine.FIELD_DUSK_HOUR: OneDecimal(duskHourSpin.value),
		ConstDefine.FIELD_DAWN_HOUR: OneDecimal(dawnHourSpin.value),
	}


# 从地图数据回填昼夜时长与天亮天黑起点输入框.
func ApplyClock(data: Dictionary) -> void:
	dayMinutesSpin.value = float(data.get(ConstDefine.FIELD_DAY_MINUTES, ClockModelDefine.DEFAULT_DAY_MINUTES))
	nightMinutesSpin.value = float(data.get(ConstDefine.FIELD_NIGHT_MINUTES, ClockModelDefine.DEFAULT_NIGHT_MINUTES))
	duskHourSpin.value = float(data.get(ConstDefine.FIELD_DUSK_HOUR, ClockModelDefine.DUSK_START_HOUR))
	dawnHourSpin.value = float(data.get(ConstDefine.FIELD_DAWN_HOUR, ClockModelDefine.DAWN_START_HOUR))


## 手感参数 -- 角色移速 / 行走视野半径 / 移动揭雾间隔 / 两档风速倍率, 跟着地图存进 tuning 段. 
## 鸟速倍率 11--03 搬到 world events.bird(鸟的参数归鸟那一段), 这里不再写也不再读. 
func CollectTuning() -> Dictionary:
	return {
		ConstDefine.FIELD_HERO_SPEED: TwoDecimals(heroSpeedSpin.value),
		ConstDefine.FIELD_REVEAL_RADIUS: int(round(revealRadiusSpin.value)),
		ConstDefine.FIELD_REVEAL_STEP: int(round(revealStepSpin.value)),
		ConstDefine.FIELD_WIND_SPEED_LIGHT: OneDecimal(windLightSpin.value),
		ConstDefine.FIELD_WIND_SPEED_MODERATE: OneDecimal(windModerateSpin.value),
	}


# 从地图数据回填移动速度/视野/揭雾/风速参数.
func ApplyTuning(data: Dictionary) -> void:
	heroSpeedSpin.value = float(data.get(ConstDefine.FIELD_HERO_SPEED, 1.0))
	revealRadiusSpin.value = float(data.get(ConstDefine.FIELD_REVEAL_RADIUS, 6))
	revealStepSpin.value = float(data.get(ConstDefine.FIELD_REVEAL_STEP, 3))
	windLightSpin.value = float(data.get(ConstDefine.FIELD_WIND_SPEED_LIGHT, 1.5))
	windModerateSpin.value = float(data.get(ConstDefine.FIELD_WIND_SPEED_MODERATE, 3.0))


# 把浮点数保留两位小数.
func TwoDecimals(value: float) -> float:
	return snappedf(value, 0.01)


## 只留一位小数, 顺带保证写进 JSON 的是干净的 4.6 而不是 4.6000000000000005. 
func OneDecimal(value: float) -> float:
	return snappedf(value, 0.1)


# ------------------------------------------------------------------ 世界事件

func CollectWorldEvents() -> Dictionary:
	return {
		"mode": CurrentWorldMode(),
		"seed": weSeed,
		"randomParams": CollectRandomParams(),
		# 天灾/雨/天气集合/游戏事件/雾与鸟各段数据.
		"disaster": {"pool": CollectPool(), "timeline": CollectTimeline()},
		"rain": CollectRain(),
		"weatherSets": CollectWeatherSets(),
		"gameEvents": CollectGameEvents(),
		"fog": CollectFog(),
		"bird": CollectBird(),
	}


# ------------------------------------------------------------------ 雾

## 雾浓度区间(面板两个百分数 -- 存盘 0--1 两个分数) -- 填反了对调, 
## 因为排班摇的是 [小, 大], 反着会摇出负浓度. 
## 这两个数是定值, 进游戏不再重摇; 每片雾各自在区间里摇一个浓度. 
func CollectFog() -> Dictionary:
	# 面板两个浓度值里较小的一个.
	var _lo := minf(fogDensityMin.value, fogDensityMax.value)
	# 面板两个浓度值里较大的一个.
	var _hi := maxf(fogDensityMin.value, fogDensityMax.value)
	return {
		ConstDefine.FIELD_FOG_DENSITY_MIN: snappedf(_lo / 100.0, 0.01),
		ConstDefine.FIELD_FOG_DENSITY_MAX: snappedf(_hi / 100.0, 0.01),
	}


## 回读 -- 旧图没有 fog 这一段就什么都不动, 控件保持面板自带的这组显示值, 
## 进游戏也按这组跑(排班件缺段时用同一组默认). 
func ApplyFog(data: Dictionary) -> void:
	if data.is_empty():
		return
	# 回读并夹紧的雾浓度下限.
	var _lo := clampf(float(data.get(ConstDefine.FIELD_FOG_DENSITY_MIN, 0.5)), 0.0, 1.0)
	# 回读并夹紧的雾浓度上限.
	var _hi := clampf(float(data.get(ConstDefine.FIELD_FOG_DENSITY_MAX, 0.8)), 0.0, 1.0)
	fogDensityMin.value = _lo * 100.0
	fogDensityMax.value = _hi * 100.0


# ------------------------------------------------------------------ 飞鸟

## 鸟这一段全是面板填的定值 -- 三条区间(一波几只 / 波内每只隔几秒 / 波与波之间等几秒)
## ,  同屏上限 ,  鸟速倍率 ,  夜晚雨天两个闸 ,  十条轨迹勾选 ,  追鸟四档. 
## 区间两个数填反了, 写盘时对调 -- 鸟件抽的是 [小, 大], 反着会摇出负数时长. 
## 勾掉的轨迹存 id 不存序号, 以后加一种不会打乱已经存过的地图. 
## 自定义飞行轨迹区块 -- 标题 ,  折叠 ,  列表 ,  加/删/编辑. 
## 设置在飞鸟折叠组里面, 收起飞鸟时一起收起; 这一节自己也能折. 
func BuildBirdTracksSection() -> Array:
	# 滚动区最外层的纵向容器.
	var _box: VBoxContainer = $Layout/Scroll/Box
	# 自定义轨迹区块的标题行容器.
	var _header := HBoxContainer.new()
	_header.name = "BirdTracksHeader"
	_header.add_theme_constant_override("separation", 6)
	_box.add_child(_header)
	# 自定义轨迹标题标签.
	var _title := Label.new()
	_title.text = "自定义飞行轨迹"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(_title)
	# 自定义轨迹区块自己的折叠按钮.
	var _toggle := Button.new()
	_toggle.custom_minimum_size = Vector2(32, 0)
	_toggle.text = "−"
	_toggle.tooltip_text = "收起 / 展开自定义轨迹"
	_header.add_child(_toggle)

	# 自定义轨迹区块的内容容器.
	var _content := VBoxContainer.new()
	_content.name = "BirdTracksBlock"
	_content.add_theme_constant_override("separation", 4)
	_box.add_child(_content)
	# 说明自定义轨迹用法的小字提示.
	var _hint := Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_font_size_override("font_size", 11)
	_hint.text = "不画就按默认进场线飞。画了就是附加轨迹：每次刷鸟在「默认 + 这里的每条」之间随机。" \
		+ "点开编辑后，白框是当前屏幕，起点放白框外鸟才会从画面外飞进来。"
	# 把提示与轨迹列表挂进内容容器.
	_content.add_child(_hint)
	trackList = ItemList.new()
	trackList.custom_minimum_size = Vector2(0, 96)
	trackList.item_selected.connect(func(_index: int) -> void: pass)
	_content.add_child(trackList)
	# 轨迹操作按钮所在行容器.
	var _buttons := HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 6)
	_content.add_child(_buttons)
	# 添加轨迹按钮.
	var _addButton := Button.new()
	_addButton.text = "添加轨迹…"
	_addButton.pressed.connect(OnAddTrack)
	_buttons.add_child(_addButton)
	# 编辑选中轨迹按钮.
	var _editButton := Button.new()
	_editButton.text = "编辑选中…"
	_editButton.pressed.connect(OnEditTrack)
	_buttons.add_child(_editButton)
	# 删除选中轨迹按钮.
	var _delButton := Button.new()
	_delButton.text = "删除选中"
	_delButton.pressed.connect(OnDeleteTrack)
	_buttons.add_child(_delButton)

	# 挪到飞鸟段的末尾(BirdChaseRow 后面), 别跑到怪物段去. 
	var _anchorIndex := _box.get_children().find($Layout/Scroll/Box/BirdChaseRow)
	if _anchorIndex >= 0:
		_box.move_child(_header, _anchorIndex + 1)
		_box.move_child(_content, _anchorIndex + 2)

	WireCollapseGroup(_toggle, [_content])
	RefreshTrackList()
	return [_header, _content]


# 按 birdTracks 内容重建自定义轨迹列表显示.
func RefreshTrackList() -> void:
	if trackList == null:
		return
	trackList.clear()
	# 遍历 birdTracks 下标以刷新列表.
	for _i in range(birdTracks.size()):
		# 当前轨迹字典.
		var _track: Dictionary = birdTracks[_i]
		# 按轨迹模式显示曲线或折线.
		var _mode := "曲线" if str(_track.get("mode", "polyline")) == "curve" else "折线"
		# 轨迹里的采样点数组.
		var _points: Array = _track.get("points", []) if _track.get("points", []) is Array else []
		trackList.add_item("轨迹 %d · %s · %d 个点" % [_i + 1, _mode, _points.size()])


# 懒创建并返回自定义轨迹编辑窗口实例.
func TrackWindowNode() -> Window:
	if trackWindow == null:
		trackWindow = load("res://Addons/RandomMapEditor/BirdTrackWindow.gd").new()
		trackWindow.TrackSaved.connect(OnTrackSaved)
		add_child(trackWindow)
	return trackWindow


# 打开轨迹编辑窗口新增一条轨迹.
func OnAddTrack() -> void:
	trackEditIndex = -1
	TrackWindowNode().OpenWith({})


# 打开轨迹编辑窗口编辑当前选中的轨迹.
func OnEditTrack() -> void:
	if trackList == null:
		return
	# 列表当前选中的下标数组.
	var _selected := trackList.get_selected_items()
	if _selected.is_empty():
		return
	trackEditIndex = int(_selected[0])
	TrackWindowNode().OpenWith(birdTracks[trackEditIndex])


# 删除列表中当前选中的轨迹并刷新列表.
func OnDeleteTrack() -> void:
	if trackList == null:
		return
	# 列表当前选中的下标数组.
	var _selected := trackList.get_selected_items()
	if _selected.is_empty():
		return
	birdTracks.remove_at(int(_selected[0]))
	RefreshTrackList()


# 接收轨迹编辑窗口的保存结果, 更新或追加轨迹.
func OnTrackSaved(track: Dictionary) -> void:
	if trackEditIndex >= 0 and trackEditIndex < birdTracks.size():
		birdTracks[trackEditIndex] = track
	else:
		birdTracks.append(track)
	RefreshTrackList()


# 收集飞鸟各项参数与勾选轨迹生成鸟参数段字典.
func CollectBird() -> Dictionary:
	# 收集被勾选的飞行轨迹形状 id.
	var _shapes: Array = []
	# 遍历全部鸟形状的稳定 id.
	for _id in ADVENTURE_MODEL_DEFINE.BIRD_SHAPE_NAMES.keys():
		# 该形状对应的勾选框.
		var _check = birdShapeChecks.get(_id, null)
		if _check is CheckBox and (_check as CheckBox).button_pressed:
			_shapes.append(_id)
	# 每波数量区间的较小值.
	var _waveLo := mini(int(birdWaveMin.value), int(birdWaveMax.value))
	# 每波数量区间的较大值.
	var _waveHi := maxi(int(birdWaveMin.value), int(birdWaveMax.value))
	# 波内间隔区间的较小值.
	var _gapLo := OneDecimal(minf(birdGapMin.value, birdGapMax.value))
	# 波内间隔区间的较大值.
	var _gapHi := OneDecimal(maxf(birdGapMin.value, birdGapMax.value))
	# 波间休息区间的较小值.
	var _restLo := mini(int(birdRestMin.value), int(birdRestMax.value))
	# 波间休息区间的较大值.
	var _restHi := maxi(int(birdRestMin.value), int(birdRestMax.value))
	return {
		ConstDefine.FIELD_BIRD_WAVE_MIN: _waveLo,
		ConstDefine.FIELD_BIRD_WAVE_MAX: _waveHi,
		ConstDefine.FIELD_BIRD_GAP_MIN: _gapLo,
		ConstDefine.FIELD_BIRD_GAP_MAX: _gapHi,
		ConstDefine.FIELD_BIRD_REST_MIN: _restLo,
		ConstDefine.FIELD_BIRD_REST_MAX: _restHi,
		# 同屏上限/鸟速/昼夜与天气开关/形状/追鸟与自定义轨迹.
		ConstDefine.FIELD_BIRD_MAX_ACTIVE: int(birdActiveSpin.value),
		ConstDefine.FIELD_BIRD_SPEED: TwoDecimals(birdSpeedSpin.value),
		ConstDefine.FIELD_BIRD_NIGHT_SPAWN: birdNightCheck.button_pressed,
		ConstDefine.FIELD_BIRD_RAIN_SPAWN: birdRainCheck.button_pressed,
		ConstDefine.FIELD_BIRD_SHAPES: _shapes,
		ConstDefine.FIELD_BIRD_CHASE: ChaseId(),
		ConstDefine.FIELD_BIRD_TRACKS: birdTracks.duplicate(true),
	}


## 面板上的中文项挂的是稳定 id, 存盘与鸟件读的都是这个 id. 
func ChaseId() -> String:
	if birdChaseOption.selected < 0:
		return FirstChaseId()
	return str(birdChaseOption.get_item_metadata(birdChaseOption.selected))


# 返回追鸟行为列表的第一个稳定 id.
func FirstChaseId() -> String:
	return str(ADVENTURE_MODEL_DEFINE.BIRD_CHASE_NAMES.keys()[0])


## 回读 -- 地图里没有 bird 这一段(改动之前存的图)就什么都不动, 
## 控件保持面板自带的这组显示值, 进游戏也按这组跑--不会刷不出鸟. 
func ApplyBird(data: Dictionary) -> void:
	if data.is_empty():
		return
	birdWaveMin.value = float(int(data.get(ConstDefine.FIELD_BIRD_WAVE_MIN, 1)))
	birdWaveMax.value = float(int(data.get(ConstDefine.FIELD_BIRD_WAVE_MAX, 3)))
	birdGapMin.value = float(data.get(ConstDefine.FIELD_BIRD_GAP_MIN, 0.0))
	birdGapMax.value = float(data.get(ConstDefine.FIELD_BIRD_GAP_MAX, 0.0))
	# 回填波间休息/同屏上限/鸟速与昼夜雨天开关.
	birdRestMin.value = float(int(data.get(ConstDefine.FIELD_BIRD_REST_MIN, 15)))
	birdRestMax.value = float(int(data.get(ConstDefine.FIELD_BIRD_REST_MAX, 60)))
	birdActiveSpin.value = float(int(data.get(ConstDefine.FIELD_BIRD_MAX_ACTIVE, 3)))
	birdSpeedSpin.value = float(data.get(ConstDefine.FIELD_BIRD_SPEED, 1.0))
	birdNightCheck.button_pressed = bool(data.get(ConstDefine.FIELD_BIRD_NIGHT_SPAWN, false))
	birdRainCheck.button_pressed = bool(data.get(ConstDefine.FIELD_BIRD_RAIN_SPAWN, true))
	# 存档里记录的鸟形状 id 数组.
	var _shapes: Array = data.get(ConstDefine.FIELD_BIRD_SHAPES, [])
	# 遍历面板上的鸟形状勾选框.
	for _id in birdShapeChecks.keys():
		# 当前形状对应的勾选框.
		var _check = birdShapeChecks[_id]
		if _check is CheckBox:
			(_check as CheckBox).button_pressed = _shapes.has(str(_id))
	SelectOptionMeta(birdChaseOption,
		str(data.get(ConstDefine.FIELD_BIRD_CHASE, FirstChaseId())))
	birdTracks = []
	# 存档里的自定义轨迹数组.
	var _tracks: Variant = data.get(ConstDefine.FIELD_BIRD_TRACKS, [])
	if _tracks is Array:
		# 遍历每条原始轨迹数据.
		for _rawTrack in _tracks:
			if _rawTrack is Dictionary and (_rawTrack as Dictionary).get("points", []) is Array:
				if ((_rawTrack as Dictionary).get("points") as Array).size() >= 2:
					birdTracks.append((_rawTrack as Dictionary).duplicate(true))
	RefreshTrackList()


## 随机模式 -- 每个勾选的天气/天灾各一根条--左半段是频率(最小 5 天), 右半段是持续/范围. 
## 同一个种子摇出来的值永远一样, 方便复现. 
func RollWorldRandom() -> void:
	# 按世界事件种子初始化的随机数生成器.
	var _rng := RandomNumberGenerator.new()
	_rng.seed = weSeed
	# 遍历各天气参数行 id.
	for _id in weatherRows.keys():
		# 取该天气的参数行控件字典.
		var _row: Dictionary = weatherRows[_id]
		if not (_row["lock"] as CheckBox).button_pressed:
			(_row["freq"] as HSlider).value = _rng.randi_range(5, 30)
		if not (_row["spanLock"] as CheckBox).button_pressed:
			(_row["span"] as HSlider).value = _rng.randi_range(1, 24)
		if _row.get("radius") != null and not (_row["radiusLock"] as CheckBox).button_pressed:
			(_row["radius"] as HSlider).value = _rng.randi_range(41, 100)
	# 遍历各天灾参数行 id.
	for _id in disasterRows.keys():
		# 取该天灾的参数行控件字典.
		var _row: Dictionary = disasterRows[_id]
		if not (_row["lock"] as CheckBox).button_pressed:
			(_row["freq"] as HSlider).value = _rng.randi_range(5, 30)
		if not (_row["spanLock"] as CheckBox).button_pressed:
			(_row["span"] as HSlider).value = _rng.randi_range(1, 6)
	# 雷击几率 1 百分比--25 百分比 -- 天灾, 摇出来也该是低概率. 
	if not rainThunderLock.button_pressed:
		rainThunderChance.value = _rng.randi_range(1, 25)
		UpdateThunderLabel()


## 每种天气/天灾一行 -- 名字 ,  频率条 ,  持续/范围条; 没勾选的那种整行收起. 
func BuildRandomRows() -> void:
	# 遍历天气显示名下标.
	for _index in range(WEATHER_IDS.size()):
		# 当前天气的稳定 id.
		var _id: String = str(WEATHER_IDS[_index])
		# 雾的持续时间条按现实分钟读取 , 雾的时间不跟昼夜长短挂钩 ,
		# 其余几档照旧是游戏小时. 
		var _spanSuffix := "分" if _id == "fog" else "时"
		# 创建该天气的参数行控件字典.
		var _row := MakeParamRow(WEATHER_NAMES[_index], "频", "续", "分", _spanSuffix, true)
		weatherParamList.add_child(_row["box"])
		weatherRows[_id] = _row
		# 取该天气对应的启用勾选框.
		var _check = rWeatherChecks.get(_id, null)
		if _check is CheckBox:
			# 该天气参数行容器, 按勾选状态显隐.
			var _box: Control = _row["box"]
			_box.visible = (_check as CheckBox).button_pressed
			(_check as CheckBox).toggled.connect(func(on: bool) -> void:
				if is_instance_valid(_box):
					_box.visible = on
				RefreshRainBlock())
	# 遍历天灾种类配置.
	for _kind in DISASTER_KINDS:
		# 当前天灾的稳定 id.
		var _id := str(_kind["id"])
		# 创建该天灾的参数行控件字典.
		var _row := MakeParamRow(str(_kind["name"]), "频", "围", "分", "格")
		disasterParamList.add_child(_row["box"])
		disasterRows[_id] = _row
		# 取该天灾对应的启用勾选框.
		var _check = rDisasterChecks.get(_id, null)
		if _check is CheckBox:
			# 该天灾参数行容器, 按勾选状态显隐.
			var _box: Control = _row["box"]
			_box.visible = (_check as CheckBox).button_pressed
			(_check as CheckBox).toggled.connect(func(on: bool) -> void:
				if is_instance_valid(_box):
					_box.visible = on)


# 创建一行天气/天灾参数控件, 返回各控件引用字典.
func MakeParamRow(title: String, freqCaption: String, spanCaption: String,
		freqSuffix: String, spanSuffix: String, withRadius: bool = false) -> Dictionary:
	# 新建参数行横向容器.
	var _box := HBoxContainer.new()
	_box.add_theme_constant_override("separation", 3)
	# 频率固定的锁勾选框.
	var _lock := CheckBox.new()
	_lock.text = "固"
	_lock.tooltip_text = "固定：随机重摇时锁住频率"
	_box.add_child(_lock)
	# 显示天气或天灾名称的标签.
	var _nameLabel := TinyLabel(title)
	_nameLabel.custom_minimum_size = Vector2(42, 0)
	_box.add_child(_nameLabel)
	_box.add_child(TinyLabel(freqCaption))
	# 频率滑条.
	var _freq := HSlider.new()
	# 面板上直接用现实分钟 -- 5--30 分钟. 写盘时存分钟, 运行时换算成游戏小时. 
	_freq.min_value = 5
	_freq.max_value = 30
	_freq.step = 1
	_freq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_freq.custom_minimum_size = Vector2(56, 0)
	_box.add_child(_freq)
	# 频率读数标签.
	var _freqValue := TinyLabel("")
	_freqValue.custom_minimum_size = Vector2(40, 0)
	_freqValue.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_box.add_child(_freqValue)
	_box.add_child(TinyLabel(spanCaption))
	# 持续或范围固定的锁勾选框.
	var _spanLock := CheckBox.new()
	_spanLock.text = "固"
	_spanLock.tooltip_text = "固定：随机重摇时锁住持续/范围"
	_box.add_child(_spanLock)
	# 持续或范围滑条.
	var _span := HSlider.new()
	_span.min_value = 1
	# 天灾那根"围"是格数, 1--6 格就够; 天气的"续"是 1--24(游戏小时, 雾按现实分钟). 
	_span.max_value = 6 if spanSuffix == "格" else 24
	_span.step = 1
	_span.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_span.custom_minimum_size = Vector2(56, 0)
	_box.add_child(_span)
	# 持续或范围读数标签.
	var _spanValue := TinyLabel("")
	_spanValue.custom_minimum_size = Vector2(40, 0)
	_spanValue.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_box.add_child(_spanValue)
	_freq.value_changed.connect(func(_value: float) -> void:
		_freqValue.text = "%d%s" % [int(_freq.value), freqSuffix])
	_span.value_changed.connect(func(_value: float) -> void:
		_spanValue.text = "%d%s" % [int(_span.value), spanSuffix])
	# 范围滑条, 仅天气参数行创建.
	var _radius: HSlider = null
	# 范围固定的锁勾选框.
	var _radiusLock: CheckBox = null
	# 范围读数标签.
	var _radiusValue: Label = null
	if withRadius:
		_box.add_child(TinyLabel("围"))
		_radiusLock = CheckBox.new()
		_radiusLock.text = "固"
		_radiusLock.tooltip_text = "固定：随机重摇时锁住范围"
		_box.add_child(_radiusLock)
		_radius = HSlider.new()
		# 最小覆盖 2 个 1920*1080 屏 -- 两屏拼起来 3840*1080, 外接圆半径 约1995 屏幕像素, 
		# 换成世界像素再折成格子约 41 格; 只能更大. 
		_radius.min_value = 41
		_radius.max_value = 100
		_radius.step = 1
		_radius.value = 45
		_radius.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_radius.custom_minimum_size = Vector2(56, 0)
		_box.add_child(_radius)
		_radiusValue = TinyLabel("")
		_radiusValue.custom_minimum_size = Vector2(40, 0)
		# 范围读数标签与返回的控件引用字典.
		_radiusValue.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_box.add_child(_radiusValue)
		_radius.value_changed.connect(func(_value: float) -> void:
			_radiusValue.text = "%d格" % int(_radius.value))
	return {
		"box": _box, "freq": _freq, "span": _span, "lock": _lock, "spanLock": _spanLock,
		"freqValue": _freqValue, "spanValue": _spanValue,
		"radius": _radius, "radiusLock": _radiusLock, "radiusValue": _radiusValue,
	}


# 收集随机模式下各天气/天灾/雷击的锁定参数.
func CollectRandomParams() -> Dictionary:
	# 勾选启用的天气 id 列表.
	var _weatherPool: Array = []
	# 各天气被锁定的参数字典.
	var _weather: Dictionary = {}
	# 遍历全部天气稳定 id.
	for _id in WEATHER_IDS:
		# 该天气勾选框.
		var _check = rWeatherChecks.get(_id, null)
		if not (_check is CheckBox) or not (_check as CheckBox).button_pressed:
			continue
		_weatherPool.append(_id)
		# 该天气参数行控件字典.
		var _row: Dictionary = weatherRows.get(_id, {})
		if _row.is_empty():
			continue
		# 只有被"固"锁住的才是定死的数据, 没锁的进游戏按种子重摇, 不落盘. 
		var _entry: Dictionary = {}
		if (_row["lock"] as CheckBox).button_pressed:
			_entry["intervalMinutes"] = int((_row["freq"] as HSlider).value)
		if (_row["spanLock"] as CheckBox).button_pressed:
			_entry["durationHours"] = int((_row["span"] as HSlider).value)
		if _row.get("radius") != null and (_row["radiusLock"] as CheckBox).button_pressed:
			_entry["radius"] = int((_row["radius"] as HSlider).value)
		_weather[_id] = _entry
	# 雷击只有一根条 -- 每次闪电按这个几率决定劈不劈; 锁住才写盘, 否则进游戏按种子重摇. 
	var _thunder: Dictionary = {}
	if rainThunderLock.button_pressed:
		_thunder["chance"] = snappedf(rainThunderChance.value / 100.0, 0.01)
	# 勾选启用的天灾 id 列表.
	var _disasterPool: Array = []
	# 各天灾被锁定的参数字典.
	var _disaster: Dictionary = {}
	# 遍历天灾种类配置.
	for _kind in DISASTER_KINDS:
		# 遍历全部天气稳定 id.
		var _id := str(_kind["id"])
		# 该天灾勾选框.
		var _check = rDisasterChecks.get(_id, null)
		if not (_check is CheckBox) or not (_check as CheckBox).button_pressed:
			continue
		_disasterPool.append(_id)
		# 该天灾参数行控件字典.
		var _row: Dictionary = disasterRows.get(_id, {})
		if _row.is_empty():
			continue
		# 该天灾被锁定的参数条目.
		var _entry: Dictionary = {}
		if (_row["lock"] as CheckBox).button_pressed:
			_entry["intervalMinutes"] = int((_row["freq"] as HSlider).value)
		if (_row["spanLock"] as CheckBox).button_pressed:
			_entry["radius"] = int((_row["span"] as HSlider).value)
		# 把锁定参数写入天灾表并返回随机参数总字典.
		_disaster[_id] = _entry
	return {
		"weatherPool": _weatherPool, "weather": _weather, "thunder": _thunder,
		"disasterPool": _disasterPool, "disaster": _disaster,
	}


# 把存档中的随机参数回填到勾选框与参数滑条.
func ApplyRandomParams(params: Dictionary) -> void:
	if params.is_empty():
		return
	# 存档里的天气启用列表.
	var _weatherPool: Array = params.get("weatherPool", [])
	# 遍历全部天气勾选框 id.
	for _id in rWeatherChecks.keys():
		# 取该天气勾选框.
		var _check = rWeatherChecks[_id]
		if _check is CheckBox:
			(_check as CheckBox).button_pressed = _weatherPool.has(_id)
	# 存档里的天气参数字典.
	var _weather: Dictionary = params.get("weather", {})
	# 遍历存档里有参数的天气 id.
	for _id in _weather.keys():
		# 取该天气参数行控件字典.
		var _row: Dictionary = weatherRows.get(_id, {})
		if _row.is_empty():
			continue
		# 该天气的锁定参数条目.
		var _entry: Dictionary = _weather[_id]
		# 存档里有的才是锁死的; 没有的保持种子摇出来的值. 
		if _entry.has("intervalMinutes"):
			(_row["freq"] as HSlider).value = int(_entry["intervalMinutes"])
			(_row["lock"] as CheckBox).button_pressed = true
		elif _entry.has("intervalHours"):
			(_row["freq"] as HSlider).value = int(round(float(_entry["intervalHours"]) * 15.0 / 60.0))
			(_row["lock"] as CheckBox).button_pressed = true
		elif _entry.has("intervalDays"):
			(_row["freq"] as HSlider).value = mini(30, int(_entry["intervalDays"]) * 6)
			(_row["lock"] as CheckBox).button_pressed = true
		# 回填持续小时与影响范围并勾选对应锁.
		if _entry.has("durationHours"):
			(_row["span"] as HSlider).value = int(_entry["durationHours"])
			(_row["spanLock"] as CheckBox).button_pressed = true
		if _row.get("radius") != null and _entry.has("radius"):
			(_row["radius"] as HSlider).value = int(_entry["radius"])
			(_row["radiusLock"] as CheckBox).button_pressed = true
	# 存档里的天灾启用列表.
	var _disasterPool: Array = params.get("disasterPool", [])
	# 遍历全部天灾勾选框 id.
	for _id in rDisasterChecks.keys():
		# 取该天灾勾选框.
		var _check = rDisasterChecks[_id]
		if _check is CheckBox:
			(_check as CheckBox).button_pressed = _disasterPool.has(_id)
	# 雷击几率 -- 存档里有才是锁死的; 没有就保持种子摇出来的那个值. 
	var _thunder: Dictionary = params.get("thunder", {})
	if _thunder.has("chance"):
		rainThunderChance.value = roundf(clampf(float(_thunder["chance"]), 0.0, 1.0) * 100.0)
		rainThunderLock.button_pressed = true
	else:
		rainThunderLock.button_pressed = false
	UpdateThunderLabel()
	# 存档里的天灾参数字典.
	var _disaster: Dictionary = params.get("disaster", {})
	# 遍历存档里有参数的天灾 id.
	for _id in _disaster.keys():
		# 取该天气参数行控件字典.
		var _row: Dictionary = disasterRows.get(_id, {})
		if _row.is_empty():
			continue
		# 该天气的锁定参数条目.
		var _entry: Dictionary = _disaster[_id]
		if _entry.has("intervalMinutes"):
			(_row["freq"] as HSlider).value = int(_entry["intervalMinutes"])
			(_row["lock"] as CheckBox).button_pressed = true
		elif _entry.has("intervalHours"):
			(_row["freq"] as HSlider).value = int(round(float(_entry["intervalHours"]) * 15.0 / 60.0))
			(_row["lock"] as CheckBox).button_pressed = true
		elif _entry.has("intervalDays"):
			(_row["freq"] as HSlider).value = mini(30, int(_entry["intervalDays"]) * 6)
			# 回填天灾影响范围并勾选范围锁.
			(_row["lock"] as CheckBox).button_pressed = true
		if _entry.has("radius"):
			(_row["span"] as HSlider).value = int(_entry["radius"])
			(_row["spanLock"] as CheckBox).button_pressed = true


# 返回当前世界事件模式的稳定 id.
func CurrentWorldMode() -> String:
	if weModeOption.selected < 0:
		return "fixed"
	return str(weModeOption.get_item_metadata(weModeOption.selected))


## 随机和完全随机显示每种的参数条; 固定模式收起它们露出几张表. 
func ApplyWorldMode(mode: String) -> void:
	# 当前是否属于随机模式.
	var _random := mode != "fixed"
	weRandomBlock.visible = _random
	# 固定模式才显示的节点列表.
	var _blocks: Array = [disasterTitle, disasterPoolRow, timelineTools, timelineList,
		addTimeButton, weatherTitle, weatherList, addWeatherSetButton]
	# 逐个切换这些节点的可见性.
	for _node in _blocks:
		(_node as Control).visible = not _random
	RefreshRainBlock()


# 从地图世界事件段回填天灾/天气/游戏事件/雾/鸟等界面.
func ApplyWorldEvents(data: Dictionary) -> void:
	ClearChildren(timelineList)
	ClearChildren(weatherList)
	ClearChildren(gameEventList)
	# 存档里记录的世界事件模式.
	var _mode := str(data.get("mode", "fullRandom"))
	SelectOptionMeta(weModeOption, _mode)
	weSeed = int(data.get("seed", 12345))
	ApplyWorldMode(_mode)
	ApplyRandomParams(data.get("randomParams", {}))
	ApplyFog(data.get(ConstDefine.FIELD_FOG, {}))
	ApplyBird(data.get(ConstDefine.FIELD_BIRD, {}))
	if data.is_empty():
		return
	# 存档里的天灾配置字典.
	var _disaster: Dictionary = data.get("disaster", {})
	# 固定模式启用的天灾 id 列表.
	var _pool: Array = _disaster.get("pool", [])
	quakeCheck.button_pressed = _pool.has("quake")
	volcanoCheck.button_pressed = _pool.has("volcano")
	typhoonCheck.button_pressed = _pool.has("typhoon")
	# 存档里的雨参数字典.
	var _rain: Dictionary = data.get("rain", {})
	if _rain.has("lightRain") or _rain.has("moderateRain") or _rain.has("heavyRain"):
		ApplyRainEntry(_rain, "lightRain", rainSmallFlash, rainSmallThunder)
		ApplyRainEntry(_rain, "moderateRain", rainModerateFlash, rainModerateThunder)
		ApplyRainEntry(_rain, "heavyRain", rainHeavyFlash, rainHeavyThunder)
	else:
		# 旧数据 -- 一个闪电名单 ,  一个总开关, 摊到三档上. 
		var _lightning: Array = _rain.get("lightningIn", [])
		# 旧数据里的雷击总开关.
		var _allow := bool(_rain.get("allowThunder", true))
		rainSmallFlash.button_pressed = _lightning.has("lightRain")
		rainSmallThunder.button_pressed = _lightning.has("lightRain") and _allow
		rainModerateFlash.button_pressed = _lightning.has("moderateRain")
		rainModerateThunder.button_pressed = _lightning.has("moderateRain") and _allow
		rainHeavyFlash.button_pressed = _lightning.has("heavyRain")
		rainHeavyThunder.button_pressed = _lightning.has("heavyRain") and _allow
	# 遍历旧天灾时刻列表.
	for _raw in _disaster.get("timeline", []):
		if _raw is Dictionary:
			AddTimeRow(int((_raw as Dictionary).get("day", 1)),
				(_raw as Dictionary).get("kinds", []))
	# 遍历天气集合数据并逐条回填.
	for _raw in data.get("weatherSets", []):
		if _raw is Dictionary:
			AddWeatherSet(_raw)
	# 遍历游戏事件数据并逐条回填.
	for _raw in data.get("gameEvents", []):
		if _raw is Dictionary:
			AddGameEvent(_raw)
	RefreshRainBlock()


# 收集固定模式勾选的天灾 id 列表.
func CollectPool() -> Array:
	# 收集勾选的天灾 id.
	var _pool: Array = []
	if quakeCheck.button_pressed:
		_pool.append("quake")
	if volcanoCheck.button_pressed:
		_pool.append("volcano")
	if typhoonCheck.button_pressed:
		_pool.append("typhoon")
	return _pool


## 每档雨各自决定带不带闪电, 带不带雷击, 互不影响. 
func CollectRain() -> Dictionary:
	return {
		"lightRain": {
			"lightning": rainSmallFlash.button_pressed,
			"thunder": rainSmallThunder.button_pressed,
		},
		# 中雨与大雨各自的闪电和雷击开关.
		"moderateRain": {
			"lightning": rainModerateFlash.button_pressed,
			"thunder": rainModerateThunder.button_pressed,
		},
		"heavyRain": {
			"lightning": rainHeavyFlash.button_pressed,
			"thunder": rainHeavyThunder.button_pressed,
		},
	}


# 回填某一档雨的闪电与雷击勾选状态.
func ApplyRainEntry(rain: Dictionary, id: String, flash: CheckBox, thunder: CheckBox) -> void:
	# 该档雨在存档里的参数条目.
	var _entry: Dictionary = rain.get(id, {})
	flash.button_pressed = bool(_entry.get("lightning", false))
	thunder.button_pressed = bool(_entry.get("thunder", false))


## 雨的参数栏只在"确实会下雨"的时候才露出来; 不用雨就没有雷击这回事. 
func RainInUse() -> bool:
	if CurrentWorldMode() != "fixed":
		# 遍历三种雨的稳定 id.
		for _id in RAIN_IDS:
			# 取该雨对应的勾选框.
			var _check = rWeatherChecks.get(_id, null)
			if _check is CheckBox and (_check as CheckBox).button_pressed:
				return true
		return false
	# 遍历天气集合卡片.
	for _child in weatherList.get_children():
		# 遍历卡片里的天气成员项.
		for _entry in _child.get_meta("members", []):
			# 天气成员对应的勾选框节点.
			var _node = _entry["node"]
			if RAIN_IDS.has(str(_entry["id"])) and _node is CheckBox \
					and (_node as CheckBox).button_pressed:
				return true
	return false


# 根据当前是否用到雨来显示或隐藏雨参数区.
func RefreshRainBlock() -> void:
	rainBlock.visible = RainInUse()


## 雷击几率条上的读数 -- 百分比整数, 跟滑条同步. 
func UpdateThunderLabel() -> void:
	rainThunderValue.text = "%d%%" % int(rainThunderChance.value)


# 移除并释放指定节点的全部子节点.
func ClearChildren(node: Node) -> void:
	# 逐个移除并释放子节点.
	for _child in node.get_children():
		node.remove_child(_child)
		_child.queue_free()


# ---------------------------------------------------------------- 天灾时刻

func AddTimeRow(day: int = 0, kinds: Array = []) -> Control:
	# 新建一条天灾时刻行.
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	timelineList.add_child(_row)
	# 该行天数输入框.
	var _daySpin := SpinBox.new()
	_daySpin.min_value = 1
	_daySpin.max_value = 9999
	_daySpin.custom_minimum_size = Vector2(66, 0)
	_daySpin.value = maxi(1, day)
	_row.add_child(_daySpin)
	_row.set_meta("day", _daySpin)
	# 该行各天灾勾选框记录数组.
	var _boxes: Array = []
	# 遍历天灾种类.
	for _kind in DISASTER_KINDS:
		# 该天灾的勾选框.
		var _check := CheckBox.new()
		_check.text = str(_kind["name"]).substr(0, 1)
		_check.tooltip_text = str(_kind["name"])
		_check.button_pressed = kinds.has(str(_kind["id"]))
		_row.add_child(_check)
		_boxes.append({"id": str(_kind["id"]), "node": _check})
	_row.set_meta("kinds", _boxes)
	# 删除该行的按钮.
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_row):
			timelineList.remove_child(_row)
			_row.queue_free())
	_row.add_child(_remove)
	return _row


# 收集天灾时刻行并按天数排序.
func CollectTimeline() -> Array:
	# 收集到的时刻数组.
	var _out: Array = []
	# 遍历列表里的每个子节点.
	for _child in timelineList.get_children():
		if not (_child is HBoxContainer):
			continue
		# 当前子节点按行容器处理.
		var _row := _child as HBoxContainer
		# 行里记录的天数输入框.
		var _dayNode = _row.get_meta("day", null)
		if not (_dayNode is SpinBox):
			continue
		# 当前行启用的天灾数组.
		var _kinds: Array = []
		# 遍历该行的天灾勾选记录.
		for _entry in _row.get_meta("kinds", []):
			# 当前天灾勾选框.
			var _check = _entry["node"]
			if is_instance_valid(_check) and _check.button_pressed:
				_kinds.append(str(_entry["id"]))
		_out.append({"day": int((_dayNode as SpinBox).value), "kinds": _kinds})
	_out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["day"]) < int(b["day"]))
	return _out


# 按范围和数量随机生成一组天灾时刻行.
func RandomTimeline() -> void:
	ClearChildren(timelineList)
	# 随机天数下限.
	var _lo := int(timelineRangeMin.value)
	# 随机天数上限, 小于下限时取下限.
	var _hi := int(timelineRangeMax.value)
	if _hi < _lo:
		_hi = _lo
	# 用于随机天数的随机数生成器.
	var _rng := RandomNumberGenerator.new()
	_rng.randomize()
	# 生成出的天数数组.
	var _days: Array = []
	# 按设定数量循环生成天数.
	for _i in range(int(timelineCount.value)):
		_days.append(_rng.randi_range(_lo, _hi))
	_days.sort()
	# 逐个追加随机天数的行.
	for _day in _days:
		AddTimeRow(int(_day), [])


# ---------------------------------------------------------------- 天气集合

func AddWeatherSet(data: Dictionary = {}) -> void:
	# 新建的天气集合卡片.
	var _panel := NewCard()
	weatherList.add_child(_panel)
	# 卡片内部纵向容器.
	var _box: VBoxContainer = _panel.get_meta("box")
	# 集合名称行容器.
	var _nameRow := HBoxContainer.new()
	_box.add_child(_nameRow)
	# 集合名称输入框.
	var _nameEdit := LineEdit.new()
	_nameEdit.text = str(data.get("name", "新集合"))
	_nameEdit.placeholder_text = "集合名"
	_nameEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nameRow.add_child(_nameEdit)
	# 删除该集合卡片的按钮.
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_panel):
			weatherList.remove_child(_panel)
			_panel.queue_free()
			RefreshRainBlock())
	_nameRow.add_child(_remove)

	# 触发模式行容器.
	var _modeRow := HBoxContainer.new()
	_modeRow.add_theme_constant_override("separation", 3)
	_box.add_child(_modeRow)
	_modeRow.add_child(TinyLabel("触发"))
	# 触发模式下拉框.
	var _modeOption := OptionButton.new()
	_modeOption.add_item("时间轴", 0)
	_modeOption.set_item_metadata(0, "timeline")
	_modeOption.add_item("重复", 1)
	_modeOption.set_item_metadata(1, "repeat")
	SelectOptionMeta(_modeOption, str(data.get("mode", "timeline")))
	_modeRow.add_child(_modeOption)

	# 持续与范围参数行容器.
	var _params := HBoxContainer.new()
	_params.add_theme_constant_override("separation", 3)
	_box.add_child(_params)
	# 持续时间输入框.
	var _dur := SpinWithLabel(_params, "持续", int(data.get("durationHours", 6)), 1, 72, 1)
	_params.add_child(TinyLabel("时"))
	# 范围输入框.
	var _radius := SpinWithLabel(_params, "范围", int(data.get("radius", 45)), 41, 100, 1)
	_params.add_child(TinyLabel("格"))

	# 时间轴模式区块容器.
	var _timelineBlock := VBoxContainer.new()
	_timelineBlock.add_theme_constant_override("separation", 2)
	_box.add_child(_timelineBlock)
	_timelineBlock.add_child(TinyLabel("时间轴（游戏天）"))
	# 时间轴时刻行容器.
	var _timelineBox := VBoxContainer.new()
	_timelineBox.add_theme_constant_override("separation", 2)
	_timelineBlock.add_child(_timelineBox)
	# 添加时间轴时刻的按钮.
	var _addDay := Button.new()
	_addDay.text = "+ 时刻"
	_addDay.pressed.connect(AddWeatherDay.bind(_timelineBox, 1))
	_timelineBlock.add_child(_addDay)

	# 重复模式区块容器.
	var _repeatBlock := HBoxContainer.new()
	_repeatBlock.add_theme_constant_override("separation", 3)
	_box.add_child(_repeatBlock)
	# 重复周期天数输入框.
	var _repeatSpin := SpinWithLabel(_repeatBlock, "每", int(data.get("repeatDays", 12)), 1, 999, 1)
	_repeatBlock.add_child(TinyLabel("天"))

	# 集合内各天气勾选框记录.
	var _members: Array = []
	# 存档里已选的天气 id 列表.
	var _chosen: Array = data.get("members", [])
	# 遍历两行天气勾选网格.
	for _rowIndex in range(2):
		# 当前行的横向容器.
		var _line := HBoxContainer.new()
		_line.add_theme_constant_override("separation", 2)
		_box.add_child(_line)
		# 遍历每行四个天气列位.
		for _column in range(4):
			# 当前天气在总表中的下标.
			var _index := _rowIndex * 4 + _column
			if _index >= WEATHER_IDS.size():
				break
			# 该天气的勾选框.
			var _check := CheckBox.new()
			_check.text = WEATHER_NAMES[_index]
			_check.button_pressed = _chosen.has(WEATHER_IDS[_index])
			_check.toggled.connect(func(_on: bool) -> void: RefreshRainBlock())
			_line.add_child(_check)
			_members.append({"id": WEATHER_IDS[_index], "node": _check})

	_panel.set_meta("name", _nameEdit)
	_panel.set_meta("dur", _dur)
	_panel.set_meta("radius", _radius)
	_panel.set_meta("members", _members)
	_panel.set_meta("timeline", _timelineBox)
	_panel.set_meta("mode", _modeOption)
	_panel.set_meta("repeat", _repeatSpin)
	# 遍历存档里的时间轴天数.
	for _rawDay in data.get("timeline", []):
		AddWeatherDay(_timelineBox, int(_rawDay))
	ApplyWeatherMode(_modeOption, _timelineBlock, _repeatBlock)
	_modeOption.item_selected.connect(func(_index: int) -> void:
		ApplyWeatherMode(_modeOption, _timelineBlock, _repeatBlock))
	RefreshRainBlock()


# 根据天气集合模式切换时间轴与重复周期控件显隐.
func ApplyWeatherMode(modeOption: OptionButton, timelineBlock: Control,
		repeatBlock: Control) -> void:
	# 当前选中的触发模式 id.
	var _mode := "timeline"
	if modeOption.selected >= 0:
		_mode = str(modeOption.get_item_metadata(modeOption.selected))
	timelineBlock.visible = _mode != "repeat"
	repeatBlock.visible = _mode == "repeat"


# 在天气集合里添加一行指定游戏天的时刻.
func AddWeatherDay(box: VBoxContainer, day: int) -> void:
	# 新建一条时刻行.
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	box.add_child(_row)
	# 天数输入框.
	var _spin := SpinBox.new()
	_spin.min_value = 1
	_spin.max_value = 9999
	_spin.value = maxi(1, day)
	_spin.custom_minimum_size = Vector2(66, 0)
	_row.add_child(_spin)
	_row.set_meta("day", _spin)
	# 删除该时刻行的按钮.
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_row):
			box.remove_child(_row)
			_row.queue_free())
	_row.add_child(_remove)


# 收集天气集合时间轴里的所有天数并排序.
func CollectWeatherDays(timelineBox) -> Array:
	# 收集到的天数数组.
	var _days: Array = []
	if not (timelineBox is VBoxContainer):
		return _days
	# 遍历时间轴里的每个子节点.
	for _row in (timelineBox as VBoxContainer).get_children():
		# 该行记录的天数输入框.
		var _spin = _row.get_meta("day", null)
		if _spin is SpinBox:
			_days.append(int((_spin as SpinBox).value))
	_days.sort()
	return _days


# 收集全部天气集合卡片数据为数组.
func CollectWeatherSets() -> Array:
	# 收集到的天气集合数组.
	var _out: Array = []
	# 遍历天气列表里的子节点.
	for _child in weatherList.get_children():
		if not (_child is PanelContainer):
			continue
		# 当前卡片按面板容器处理.
		var _panel := _child as PanelContainer
		# 卡片里勾选的天气 id 数组.
		var _members: Array = []
		# 遍历卡片里的天气成员记录.
		for _entry in _panel.get_meta("members", []):
			# 该天气勾选框.
			var _check = _entry["node"]
			if is_instance_valid(_check) and _check.button_pressed:
				_members.append(str(_entry["id"]))
		# 卡片记录的触发模式下拉框.
		var _modeNode = _panel.get_meta("mode", null)
		# 当前卡片解析出的模式 id.
		var _mode := "timeline"
		if _modeNode is OptionButton and (_modeNode as OptionButton).selected >= 0:
			_mode = str((_modeNode as OptionButton).get_item_metadata(
				(_modeNode as OptionButton).selected))
		_out.append({
			"name": LineText(_panel.get_meta("name", null)),
			# 写入模式/时间轴/重复周期/持续/范围与成员并返回.
			"mode": _mode,
			"timeline": CollectWeatherDays(_panel.get_meta("timeline", null)),
			"repeatDays": int(SpinValue(_panel.get_meta("repeat", null))),
			"durationHours": int(SpinValue(_panel.get_meta("dur", null))),
			"radius": int(SpinValue(_panel.get_meta("radius", null))),
			"members": _members,
		})
	return _out


# ---------------------------------------------------------------- 游戏事件

func AddGameEvent(data: Dictionary = {}) -> void:
	# 新建的游戏事件卡片.
	var _panel := NewCard()
	gameEventList.add_child(_panel)
	# 卡片内部纵向容器.
	var _box: VBoxContainer = _panel.get_meta("box")
	# 事件名称行容器.
	var _nameRow := HBoxContainer.new()
	_box.add_child(_nameRow)
	# 事件名称输入框.
	var _nameEdit := LineEdit.new()
	_nameEdit.text = str(data.get("name", "新事件"))
	_nameEdit.placeholder_text = "事件名"
	_nameEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nameRow.add_child(_nameEdit)
	# 删除该事件卡片的按钮.
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_panel):
			gameEventList.remove_child(_panel)
			_panel.queue_free())
	_nameRow.add_child(_remove)

	# 时限与条件参数行容器.
	var _params := HBoxContainer.new()
	_params.add_theme_constant_override("separation", 3)
	_box.add_child(_params)
	# 事件时限天数输入框.
	var _days := SpinWithLabel(_params, "时限", int(data.get("days", 6)), 1, 999, 1)
	_params.add_child(TinyLabel("天"))
	# 事件条件类型下拉框.
	var _condition := OptionButton.new()
	# 遍历条件类型配置.
	for _kind in CONDITION_KINDS:
		_condition.add_item(str(_kind["name"]))
		_condition.set_item_metadata(_condition.item_count - 1, str(_kind["id"]))
	SelectOptionMeta(_condition, str(data.get("condition", "none")))
	_params.add_child(_condition)

	# 条件参数区 -- 按条件类型换成格子坐标 / 敌人下拉 / 物品下拉, 不再手打.
	var _paramHost := VBoxContainer.new()
	_box.add_child(_paramHost)
	FillEventParamRow(_paramHost, SelectedOptionId(_condition), str(data.get("conditionParam", "")))
	_condition.item_selected.connect(func(_index: int) -> void:
		# 切换条件类型时按旧参数重填控件, 尽量保留同类型可用的值.
		FillEventParamRow(_paramHost, SelectedOptionId(_condition),
			EventParamText(_paramHost)))

	# 事件图行容器.
	var _graphRow := HBoxContainer.new()
	_box.add_child(_graphRow)
	_graphRow.add_child(TinyLabel("事件图"))
	# 事件图对话文件下拉框.
	var _graphOption := OptionButton.new()
	_graphOption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 遍历可选对话图文件名.
	for _tag in DialogueTags():
		_graphOption.add_item(_tag)
	SelectText(_graphOption, str(data.get("graph", "")))
	_graphRow.add_child(_graphOption)

	_panel.set_meta("name", _nameEdit)
	_panel.set_meta("days", _days)
	_panel.set_meta("condition", _condition)
	_panel.set_meta("paramHost", _paramHost)
	_panel.set_meta("graph", _graphOption)


## 条件参数行 -- 无条件隐藏; 到达指定格 = 两个数字框; 击败敌人 = 敌人下拉; 持有物品 = 物品下拉.
## 存档仍是单串 conditionParam: 格子写 "x,y", 敌人/物品写身份键.
func FillEventParamRow(host: VBoxContainer, conditionId: String, paramText: String) -> void:
	ClearChildren(host)
	# 参数文本按逗号拆开, 供格子坐标回填.
	var _parts := paramText.split(",")
	match conditionId:
		"reachCell":
			# 目标格横纵坐标并排.
			var _row := HBoxContainer.new()
			_row.add_theme_constant_override("separation", 3)
			host.add_child(_row)
			_row.add_child(TinyLabel("格"))
			# 横坐标输入框, 1 起.
			var _x := SpinBox.new()
			_x.min_value = 1
			_x.max_value = 9999
			_x.value = maxi(1, int(str(_parts[0]).strip_edges().to_int()) if _parts.size() > 0 else 1)
			_x.custom_minimum_size = Vector2(64, 0)
			_row.add_child(_x)
			_row.add_child(TinyLabel("~"))
			# 纵坐标输入框, 1 起.
			var _y := SpinBox.new()
			_y.min_value = 1
			_y.max_value = 9999
			_y.value = maxi(1, int(str(_parts[1]).strip_edges().to_int()) if _parts.size() > 1 else 1)
			_y.custom_minimum_size = Vector2(64, 0)
			_row.add_child(_y)
			_row.set_meta("x", _x)
			_row.set_meta("y", _y)
		"defeat":
			# 敌人队伍下拉, 表里没有的 id 也保留一项.
			var _row := HBoxContainer.new()
			_row.add_theme_constant_override("separation", 3)
			host.add_child(_row)
			_row.add_child(TinyLabel("敌人"))
			var _enemy := EnemyDropdown(paramText.strip_edges())
			_row.add_child(_enemy)
			_row.set_meta("enemy", _enemy)
		"holdItem":
			# 物品下拉, 表里没有的 id 也保留一项.
			var _row := HBoxContainer.new()
			_row.add_theme_constant_override("separation", 3)
			host.add_child(_row)
			_row.add_child(TinyLabel("物品"))
			var _item := OptionButton.new()
			_item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_item.add_item("（未选）")
			_item.set_item_metadata(0, "")
			FillOption(_item, ItemRows(), paramText.strip_edges())
			# 保留表外旧值, 避免切换时被悄悄换成第一件物品.
			var _wanted := paramText.strip_edges()
			if not _wanted.is_empty() and SelectedOptionId(_item) != _wanted:
				_item.add_item(_wanted)
				_item.set_item_metadata(_item.item_count - 1, _wanted)
				_item.select(_item.item_count - 1)
			_row.add_child(_item)
			_row.set_meta("item", _item)
		_:
			# 无条件不显示参数.
			pass


## 从条件参数区读回单串文本, 与旧 conditionParam 格式一致.
func EventParamText(host: VBoxContainer) -> String:
	for _row in host.get_children():
		if not (_row is HBoxContainer):
			continue
		# 格子坐标行.
		if _row.has_meta("x") and _row.has_meta("y"):
			return "%d,%d" % [int(SpinValue(_row.get_meta("x"))), int(SpinValue(_row.get_meta("y")))]
		# 敌人下拉行.
		if _row.has_meta("enemy"):
			return SelectedOptionId(_row.get_meta("enemy"))
		# 物品下拉行.
		if _row.has_meta("item"):
			return SelectedOptionId(_row.get_meta("item"))
	return ""


# 收集全部游戏事件卡片数据为数组.
func CollectGameEvents() -> Array:
	# 收集到的游戏事件数组.
	var _out: Array = []
	# 遍历游戏事件列表子节点.
	for _child in gameEventList.get_children():
		if not (_child is PanelContainer):
			continue
		# 当前事件卡片.
		var _panel := _child as PanelContainer
		# 事件条件下拉框节点.
		var _condition = _panel.get_meta("condition", null)
		# 事件图下拉框节点.
		var _graph = _panel.get_meta("graph", null)
		# 条件参数区容器节点.
		var _paramHost = _panel.get_meta("paramHost", null)
		# 解析出的条件类型 id.
		var _conditionId := "none"
		if _condition is OptionButton and (_condition as OptionButton).selected >= 0:
			_conditionId = str((_condition as OptionButton).get_item_metadata(
				(_condition as OptionButton).selected))
		# 解析出的事件图名称.
		var _graphText := ""
		if _graph is OptionButton and (_graph as OptionButton).selected >= 0:
			_graphText = str((_graph as OptionButton).get_item_text((_graph as OptionButton).selected))
		_out.append({
			"name": LineText(_panel.get_meta("name", null)),
			# 写入时限/条件/条件参数与事件图并返回全部事件.
			"days": int(SpinValue(_panel.get_meta("days", null))),
			"condition": _conditionId,
			"conditionParam": EventParamText(_paramHost) if _paramHost is VBoxContainer else "",
			"graph": _graphText,
		})
	return _out


# ---------------------------------------------------------------- 交互参数

## 交互参数三块 -- 建筑 / 宝箱 / 事件盒. 只写地图 JSON, 具体运行逻辑另接. 
## 采集产出不在这里配 -- 统一由数据编辑器的草药/伐木/"资源"表决定. 
func CollectInteractables() -> Dictionary:
	return {
		"buildings": CollectBuildingRows(),
		"chests": CollectChestRows(),
		"eventBoxes": CollectEventBoxRows(),
	}


# 从地图数据回填建筑/宝箱/事件盒三类交互行.
func ApplyInteractables(data: Dictionary) -> void:
	ClearChildren(buildingList)
	ClearChildren(chestList)
	ClearChildren(eventBoxList)
	# 遍历建筑交互数据并逐条回填.
	for _raw in data.get("buildings", []):
		if _raw is Dictionary:
			AddBuildingRow(_raw)
	# 遍历宝箱交互数据并逐条回填.
	for _raw in data.get("chests", []):
		if _raw is Dictionary:
			AddChestRow(_raw)
	# 遍历事件盒交互数据并逐条回填.
	for _raw in data.get("eventBoxes", []):
		if _raw is Dictionary:
			AddEventBoxRow(_raw)


## 建筑交互行 -- 建筑下拉 ,  *; "进入"下面是场景清单(可多条) -- 
## 每条 == 场景模式(固定/随机),  场景下拉 ,  锁 ,  *. 锁的具体逻辑后面补, 先只记录数据. 
func AddBuildingRow(data: Dictionary = {}) -> void:
	# 新建的建筑交互卡片.
	var _panel := NewCard()
	buildingList.add_child(_panel)
	# 卡片内部纵向容器.
	var _box: VBoxContainer = _panel.get_meta("box")
	# 建筑下拉所在行容器.
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	_box.add_child(_row)
	# 建筑选择下拉框.
	var _building := OptionButton.new()
	_building.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_building.tooltip_text = "来自数据编辑器的建筑表。"
	FillOption(_building, BuildingRows(), str(data.get("buildingId", "")))
	_row.add_child(_building)
	AddRemoveButton(_row, _panel, buildingList)
	# 当前选中的建筑 id.
	var _selectedId := SelectedOptionId(_building)
	# 当前建筑在数据表里的默认配置.
	var _defaults := BuildingDefault(_selectedId)
	# 进入场景行容器.
	var _sceneLine := HBoxContainer.new()
	_sceneLine.add_theme_constant_override("separation", 4)
	_box.add_child(_sceneLine)
	_sceneLine.add_child(TinyLabel("进入"))
	# 进入场景条目纵向容器.
	var _scenesBox := VBoxContainer.new()
	_scenesBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scenesBox.add_theme_constant_override("separation", 3)
	_sceneLine.add_child(_scenesBox)
	# 添加一条进入场景的按钮.
	var _addScene := Button.new()
	_addScene.text = "+ 场景"
	_addScene.tooltip_text = "加一条进入场景；多条时具体进哪条由后续逻辑决定。"
	_sceneLine.add_child(_addScene)
	# 回填 -- 优先读 scenes 数组; 旧数据只有单条 scene mode/scene id, 按一条显示. 
	var _entries: Array = []
	# 存档里的 scenes 数组原始值.
	var _rawScenes: Variant = data.get("scenes", [])
	if _rawScenes is Array:
		# 遍历原始场景条目.
		for _raw in _rawScenes:
			if _raw is Dictionary:
				_entries.append(_raw)
	if _entries.is_empty():
		# 旧数据或默认配置里的场景模式 id.
		var _modeId := str(data.get("sceneMode", ""))
		if _modeId.is_empty():
			_modeId = str(_defaults.get("sceneMode", "fixed"))
		# 旧数据或默认配置里的场景 id.
		var _sceneId := str(data.get("sceneId", ""))
		if _sceneId.is_empty():
			_sceneId = str(_defaults.get("sceneId", ""))
		_entries.append({"mode": _modeId, "sceneId": _sceneId, "locked": false})
	# 遍历整理后的场景条目.
	for _raw in _entries:
		AddSceneRow(_scenesBox, _raw)
	_addScene.pressed.connect(func() -> void:
		AddSceneRow(_scenesBox, {
			"mode": str(_defaults.get("sceneMode", "fixed")),
			"sceneId": str(_defaults.get("sceneId", "")),
			"locked": false,
		}))
	# 记录建筑下拉与场景容器到卡片 meta 供采集使用.
	_panel.set_meta("building", _building)
	_panel.set_meta("scenesBox", _scenesBox)


## "进入"场景的一条 -- 模式 ,  场景/地图 ,  锁 ,  删除. 模式切换时场景下拉重新扫目录. 
func AddSceneRow(parent: VBoxContainer, data: Dictionary) -> void:
	# 新建一条进入场景行.
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	parent.add_child(_row)
	# 场景模式下拉框.
	var _mode := OptionButton.new()
	_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 该场景条目的模式 id.
	var _modeId := str(data.get("mode", data.get("sceneMode", "fixed")))
	FillOption(_mode, SCENE_MODES, _modeId, true)
	_row.add_child(_mode)
	# 场景或地图下拉框.
	var _scene := OptionButton.new()
	_scene.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scene.tooltip_text = "固定场景扫描 Assets/Resources/Scene/Room/ 下的 tscn；随机场景扫描 Assets/Resources/MapData/ 下的地图。"
	FillScenePicker(_scene, _modeId, str(data.get("sceneId", "")))
	_row.add_child(_scene)
	# 该场景的锁勾选框.
	var _lock := CheckBox.new()
	_lock.text = "锁"
	_lock.tooltip_text = "锁的具体逻辑后面补；先只记录数据。"
	_lock.set_pressed_no_signal(bool(data.get("locked", false)))
	_row.add_child(_lock)
	# 删除该场景条目的按钮.
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_row):
			parent.remove_child(_row)
			_row.queue_free())
	# 挂上删除按钮并绑定模式切换与行元数据.
	_row.add_child(_remove)
	_mode.item_selected.connect(func(_index: int) -> void:
		FillScenePicker(_scene, SelectedOptionId(_mode), SelectedOptionId(_scene)))
	_row.set_meta("mode", _mode)
	_row.set_meta("scene", _scene)
	_row.set_meta("lock", _lock)


## 宝箱交互行 -- 宝箱下拉(基础数据与默认奖励都来自数据编辑器),  *; 数量; 可选"奖励"清单. 
## 奖励清单空 == 读宝箱表里的奖励规则; 加了条目 == 覆盖奖励(名称/图标等基础数据仍从宝箱表取). 
func AddChestRow(data: Dictionary = {}) -> void:
	# 新建的宝箱交互卡片.
	var _panel := NewCard()
	chestList.add_child(_panel)
	# 卡片内部纵向容器.
	var _box: VBoxContainer = _panel.get_meta("box")
	# 宝箱下拉所在行容器.
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	_box.add_child(_row)
	# 宝箱选择下拉框.
	var _chest := OptionButton.new()
	_chest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chest.tooltip_text = "来自数据编辑器的宝箱表；奖励规则也在宝箱表里。"
	FillOption(_chest, ChestRows(), str(data.get("chestId", "")))
	_row.add_child(_chest)
	AddRemoveButton(_row, _panel, chestList)
	# 数量行容器.
	var _row2 := HBoxContainer.new()
	_row2.add_theme_constant_override("separation", 4)
	_box.add_child(_row2)
	# 宝箱数量输入框.
	var _count := SpinWithLabel(_row2, "数量", int(data.get("count", 1)), 0, 999, 1)
	_count.tooltip_text = "这张图里这种宝箱出现几个；0 = 不出现。"
	# 奖励配置行容器.
	var _row3 := HBoxContainer.new()
	_row3.add_theme_constant_override("separation", 4)
	_box.add_child(_row3)
	# 奖励标题标签.
	var _rewardLabel := TinyLabel("奖励")
	_rewardLabel.tooltip_text = "不添加 = 读宝箱表的奖励；加了条目就覆盖奖励（宝箱基础数据仍从宝箱表取）。"
	_row3.add_child(_rewardLabel)
	# 奖励条目纵向容器.
	var _rewardsBox := VBoxContainer.new()
	_rewardsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rewardsBox.add_theme_constant_override("separation", 3)
	_row3.add_child(_rewardsBox)
	# 添加奖励条目的按钮.
	var _addReward := Button.new()
	_addReward.text = "+ 奖励"
	_addReward.tooltip_text = "加一条奖励物品；有奖励条目时不再读宝箱表的奖励规则。"
	_row3.add_child(_addReward)
	# 存档里的奖励数组原始值.
	var _rawRewards: Variant = data.get("rewards", [])
	if _rawRewards is Array:
		# 遍历原始奖励条目.
		for _raw in _rawRewards:
			if _raw is Dictionary:
				AddChestRewardRow(_rewardsBox, _raw)
	_addReward.pressed.connect(func() -> void: AddChestRewardRow(_rewardsBox, {}))
	_panel.set_meta("chest", _chest)
	_panel.set_meta("count", _count)
	_panel.set_meta("rewardsBox", _rewardsBox)


## "奖励"一条 -- 物品下拉(数据编辑器物品表),  数量 ,  删除. 
## 存盘格式与采集奖励一致 , 包含 Type , Id 和 Value 字段 , 运行时直接复用发奖器 .
func AddChestRewardRow(parent: VBoxContainer, data: Dictionary) -> void:
	# 新建一条奖励行.
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	parent.add_child(_row)
	# 奖励物品下拉框.
	var _item := OptionButton.new()
	_item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_item.tooltip_text = "奖励物品，来自数据编辑器的物品表。"
	FillOption(_item, ItemRows(), str(data.get("Id", data.get("item", ""))))
	_row.add_child(_item)
	# 奖励数量输入框.
	var _num := SpinBox.new()
	_num.min_value = 1
	_num.max_value = 999
	_num.value = maxi(1, int(data.get("Value", data.get("count", 1))))
	_num.custom_minimum_size = Vector2(56, 0)
	_row.add_child(_num)
	# 删除该奖励行的按钮.
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_row):
			parent.remove_child(_row)
			_row.queue_free())
	_row.add_child(_remove)
	_row.set_meta("item", _item)
	_row.set_meta("num", _num)


# 收集宝箱交互列表数据, 含可选覆盖奖励.
func CollectChestRows() -> Array:
	# 收集到的宝箱配置数组.
	var _out: Array = []
	# 遍历宝箱列表子节点.
	for _child in chestList.get_children():
		if not (_child is PanelContainer):
			continue
		# 当前宝箱卡片.
		var _panel := _child as PanelContainer
		# 选中的宝箱 id.
		var _chest := SelectedOptionId(_panel.get_meta("chest", null))
		if _chest.is_empty():
			continue
		# 收集到的奖励条目数组.
		var _rewards: Array = []
		# 卡片里的奖励容器节点.
		var _rewardsBox: Variant = _panel.get_meta("rewardsBox", null)
		if _rewardsBox is VBoxContainer:
			# 遍历奖励容器里的子节点.
			for _raw in (_rewardsBox as VBoxContainer).get_children():
				if not (_raw is HBoxContainer) or not (_raw as HBoxContainer).has_meta("item"):
					continue
				# 当前奖励行容器.
				var _rewardRow := _raw as HBoxContainer
				# 该奖励行选中的物品 id.
				var _itemId := SelectedOptionId(_rewardRow.get_meta("item", null))
				if _itemId.is_empty():
					continue
				_rewards.append({
					"Type": "item",
					"Id": _itemId,
					"Value": maxi(1, int(SpinValue(_rewardRow.get_meta("num", null)))),
				})
		# 该宝箱的配置条目.
		var _entry := {
			"chestId": _chest,
			"count": int(SpinValue(_panel.get_meta("count", null))),
		}
		# 奖励空着不写键 -- 运行时读宝箱表的奖励规则(不覆盖). 
		if not _rewards.is_empty():
			_entry["rewards"] = _rewards
		_out.append(_entry)
	return _out


## 建筑行采集 -- scenes 数组(模式/场景/锁),  首条兼容旧字段 scene mode/scene id(运行时先认这两个). 
func CollectBuildingRows() -> Array:
	# 收集到的建筑配置数组.
	var _out: Array = []
	# 遍历建筑列表子节点.
	for _child in buildingList.get_children():
		if not (_child is PanelContainer):
			continue
		# 当前建筑卡片.
		var _panel := _child as PanelContainer
		# 选中的建筑 id.
		var _building := SelectedOptionId(_panel.get_meta("building", null))
		if _building.is_empty():
			continue
		# 收集到的场景条目数组.
		var _scenes: Array = []
		# 卡片里的场景容器节点.
		var _scenesBox: Variant = _panel.get_meta("scenesBox", null)
		if _scenesBox is VBoxContainer:
			# 遍历场景容器里的子节点.
			for _raw in (_scenesBox as VBoxContainer).get_children():
				if not (_raw is HBoxContainer) or not (_raw as HBoxContainer).has_meta("mode"):
					continue
				# 当前场景行容器.
				var _row := _raw as HBoxContainer
				# 该场景行的锁勾选框.
				var _lock := _row.get_meta("lock", null)
				_scenes.append({
					"mode": SelectedOptionId(_row.get_meta("mode", null)),
					"sceneId": SelectedOptionId(_row.get_meta("scene", null)),
					"locked": bool((_lock as CheckBox).button_pressed) if _lock is CheckBox else false,
				})
		# 该建筑的配置条目.
		var _entry := {
			"buildingId": _building,
			"scenes": _scenes,
		}
		if not _scenes.is_empty():
			_entry["sceneMode"] = str((_scenes[0] as Dictionary).get("mode", ""))
			_entry["sceneId"] = str((_scenes[0] as Dictionary).get("sceneId", ""))
		_out.append(_entry)
	return _out


# 添加一条事件盒交互行.
func AddEventBoxRow(data: Dictionary = {}) -> void:
	# 新建的事件盒交互卡片.
	var _panel := NewCard()
	eventBoxList.add_child(_panel)
	# 卡片内部纵向容器.
	var _box: VBoxContainer = _panel.get_meta("box")
	# 事件下拉所在行容器.
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	_box.add_child(_row)
	# 事件对话图下拉框.
	var _event := OptionButton.new()
	_event.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_event.tooltip_text = "来自事件编辑器的对话图；接触盒子直接触发。"
	FillOption(_event, DialogueTagRows(), str(data.get("eventId", "")))
	_row.add_child(_event)
	AddRemoveButton(_row, _panel, eventBoxList)
	# 布置模式行容器.
	var _row2 := HBoxContainer.new()
	_row2.add_theme_constant_override("separation", 4)
	_box.add_child(_row2)
	_row2.add_child(TinyLabel("布置"))
	# 布置模式下拉框.
	var _mode := OptionButton.new()
	_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	FillOption(_mode, EVENT_BOX_MODES, str(data.get("placement", "random")), true)
	_row2.add_child(_mode)
	# 事件盒数量输入框.
	var _count := SpinWithLabel(_row2, "数量", int(data.get("count", 1)), 1, 99, 1)
	_count.tooltip_text = "随机生成=按数量随机落点；固定布置=必出这么多，位置仍随机。接触即触发。"
	_panel.set_meta("event", _event)
	_panel.set_meta("mode", _mode)
	_panel.set_meta("count", _count)


## 固定场景扫 Room 文件夹; 随机场景扫 MapData 文件夹. 每次切换模式都重新扫, 
## 新加的房间 tscn / 新保存的地图会直接出现在下拉里. 
func FillScenePicker(picker: OptionButton, modeId: String, selectedId: String) -> void:
	FillOption(picker, SceneRows(modeId), selectedId)
	if picker.selected < 0 and picker.item_count > 0:
		picker.select(0)


# 按场景模式返回房间表或地图表.
func SceneRows(modeId: String) -> Array:
	if modeId == "random":
		return MapFileRows()
	return RoomFileRows()


# 扫描 Room 目录下的 tscn 房间并生成下拉数据.
func RoomFileRows() -> Array:
	# 收集到的房间选项数组.
	var _rows: Array = []
	# 打开的房间目录句柄.
	var _dir := DirAccess.open(ROOM_DIR)
	if _dir == null:
		return _rows
	# 遍历目录下的文件名.
	for _file in _dir.get_files():
		if _file.get_extension().to_lower() != "tscn":
			continue
		_rows.append({
			"id": ROOM_DIR.path_join(_file),
			"name": _file.get_basename(),
		})
	# 按房间名称排序后返回下拉数据.
	_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("name", "")) < str(b.get("name", "")))
	return _rows


# 扫描保存目录下的地图 JSON 并生成下拉数据.
func MapFileRows() -> Array:
	# 收集到的地图选项数组.
	var _rows: Array = []
	# 打开的地图保存目录句柄.
	var _dir := DirAccess.open(SAVE_DIR)
	if _dir == null:
		return _rows
	# 遍历目录下的文件名.
	for _file in _dir.get_files():
		if _file.get_extension().to_lower() != "json" or _file == "current.json":
			continue
		# 该地图文件的完整路径.
		var _path := SAVE_DIR.path_join(_file)
		# 下拉里显示的地图名称.
		var _display := _file.get_basename()
		# 解析出的地图 JSON 对象.
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if _parsed is Dictionary:
			# 地图 JSON 里的 name 字段.
			var _mapName := str((_parsed as Dictionary).get("name", ""))
			# 地图 JSON 里的 id 字段.
			var _mapId := str((_parsed as Dictionary).get("id", ""))
			if not _mapName.is_empty():
				_display = _mapName
			elif not _mapId.is_empty():
				_display = _mapId
		_rows.append({"id": _path, "name": _display})
	_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("name", "")) < str(b.get("name", "")))
	return _rows


# 收集事件盒交互行数据.
func CollectEventBoxRows() -> Array:
	# 收集到的事件盒配置数组.
	var _out: Array = []
	# 遍历事件盒列表子节点.
	for _child in eventBoxList.get_children():
		if not (_child is PanelContainer):
			continue
		# 当前事件盒卡片.
		var _panel := _child as PanelContainer
		# 选中的事件 id.
		var _event := SelectedOptionId(_panel.get_meta("event", null))
		if _event.is_empty():
			continue
		_out.append({
			"eventId": _event,
			"placement": SelectedOptionId(_panel.get_meta("mode", null)),
			"count": int(SpinValue(_panel.get_meta("count", null))),
		})
	return _out


# ---------------------------------------------------------------- 洞（副本FB）

## 回填「洞」模块元素行, 数据来自地图 JSON 顶层 caves 数组.
func ApplyCaves(raw: Variant) -> void:
	ClearChildren(caveList)
	if not (raw is Array):
		return
	for _raw in raw:
		if _raw is Dictionary:
			AddCaveRow(_raw)


## 副本表行 -- 数据编辑器「副本」页保存的 caves.json; 每次重读, 数据编辑器保存后不用重载面板即可选到新行.
func CaveTableRows() -> Array:
	return JsonRows(cavesPath)


## 添加一条洞元素行 -- 仿组里的建筑元素行, 去掉行首「建筑」种类下拉.
## 第一行: 副本外观下拉 + 附加NPC下拉 + 定位 X/Y + 删除; 第二行: └附加 + 定位 X/Y.
func AddCaveRow(data: Dictionary = {}) -> void:
	# 新建的洞元素卡片
	var _panel := NewCard()
	caveList.add_child(_panel)
	# 卡片内部纵向容器
	var _box: VBoxContainer = _panel.get_meta("box")
	# 元素行主横向容器
	var _main := HBoxContainer.new()
	_main.add_theme_constant_override("separation", 4)
	_box.add_child(_main)
	# 副本外观下拉框 (来源=数据编辑器「副本」表)
	var _cave := OptionButton.new()
	_cave.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cave.tooltip_text = "洞/副本入口：外观、交互画布与进入目标来自数据编辑器「副本」表。"
	FillOption(_cave, CaveTableRows(), str(data.get("caveId", "")))
	if _cave.item_count == 0:
		_cave.add_item("（先在数据编辑器「副本」页添加）", 0)
		_cave.set_item_metadata(0, "")
		_cave.select(0)
	_main.add_child(_cave)
	# 附加NPC下拉框
	var _attach := OptionButton.new()
	_attach.tooltip_text = "附加NPC：不定位贴洞刷，定位后按相对洞的局部坐标刷"
	_main.add_child(_attach)
	FillGroupAttachOption(_attach)
	SelectGroupOption(_attach, str(data.get("npc", "")))
	# 洞自身定位开关与地图坐标 X/Y
	var _hasFix := data.has("x") and data.has("y")
	var _fix := CheckBox.new()
	_fix.text = "定位"
	_fix.tooltip_text = "勾上 = 固定地图坐标 X/Y；不勾 = 生成时随机挑位置"
	_main.add_child(_fix)
	var _fixX := MapCoordSpin("X")
	var _fixY := MapCoordSpin("Y")
	_main.add_child(_fixX)
	_main.add_child(_fixY)
	_fix.set_pressed_no_signal(_hasFix)
	_fixX.visible = _hasFix
	_fixY.visible = _hasFix
	_fixX.set_value_no_signal(float(maxi(0, int(data.get("x", 0)))))
	_fixY.set_value_no_signal(float(maxi(0, int(data.get("y", 0)))))
	_fix.toggled.connect(func(pressed: bool) -> void:
		_fixX.visible = pressed
		_fixY.visible = pressed)
	# 删除该洞元素的按钮
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_panel):
			caveList.remove_child(_panel)
			_panel.queue_free())
	_main.add_child(_remove)
	# 附加NPC定位子行
	var _sub := HBoxContainer.new()
	_sub.add_theme_constant_override("separation", 4)
	_box.add_child(_sub)
	_sub.add_child(TinyLabel("└附加"))
	var _subFix := CheckBox.new()
	_subFix.text = "定位"
	_subFix.tooltip_text = "附加NPC定位：勾上按相对洞的局部坐标 X/Y 刷；不勾 = 贴洞刷"
	_sub.add_child(_subFix)
	var _subX := TinySpin("X")
	var _subY := TinySpin("Y")
	_sub.add_child(_subX)
	_sub.add_child(_subY)
	# 该洞是否已选附加NPC
	var _hasAttach := not str(data.get("npc", "")).is_empty()
	# 附加NPC是否已设局部坐标
	var _hasNpcLocal := data.has("npcX") and data.has("npcY")
	_sub.visible = _hasAttach
	_subFix.set_pressed_no_signal(_hasNpcLocal)
	_subX.visible = _hasNpcLocal
	_subY.visible = _hasNpcLocal
	_subX.set_value_no_signal(float(maxi(0, int(data.get("npcX", 0)))))
	_subY.set_value_no_signal(float(maxi(0, int(data.get("npcY", 0)))))
	_subFix.toggled.connect(func(pressed: bool) -> void:
		_subX.visible = pressed
		_subY.visible = pressed)
	_attach.item_selected.connect(func(_i: int) -> void:
		var _npcId := SelectedOptionId(_attach)
		_sub.visible = not _npcId.is_empty()
		if _npcId.is_empty():
			_subFix.set_pressed_no_signal(false)
			_subX.visible = false
			_subY.visible = false)
	_panel.set_meta("cave", _cave)
	_panel.set_meta("attach", _attach)
	_panel.set_meta("fix", _fix)
	_panel.set_meta("fixX", _fixX)
	_panel.set_meta("fixY", _fixY)
	_panel.set_meta("subFix", _subFix)
	_panel.set_meta("subX", _subX)
	_panel.set_meta("subY", _subY)


## 收集「洞」模块元素行数据, 未选副本的行不写, 空字段省略.
func CollectCaveRows() -> Array:
	var _out: Array = []
	for _child in caveList.get_children():
		if not (_child is PanelContainer):
			continue
		# 当前洞元素卡片
		var _panel := _child as PanelContainer
		# 选中的副本外观 id
		var _caveId := SelectedOptionId(_panel.get_meta("cave", null))
		if _caveId.is_empty():
			continue
		# 该洞元素的配置条目
		var _entry := {"caveId": _caveId}
		# 选中的附加NPC id
		var _npcId := SelectedOptionId(_panel.get_meta("attach", null))
		if not _npcId.is_empty():
			_entry["npc"] = _npcId
			var _subFix := _panel.get_meta("subFix", null)
			if _subFix is CheckBox and (_subFix as CheckBox).button_pressed:
				_entry["npcX"] = int(SpinValue(_panel.get_meta("subX", null)))
				_entry["npcY"] = int(SpinValue(_panel.get_meta("subY", null)))
		# 洞自身固定地图坐标
		var _fix := _panel.get_meta("fix", null)
		if _fix is CheckBox and (_fix as CheckBox).button_pressed:
			_entry["x"] = int(SpinValue(_panel.get_meta("fixX", null)))
			_entry["y"] = int(SpinValue(_panel.get_meta("fixY", null)))
		_out.append(_entry)
	return _out


## 地图坐标小输入框 -- 0..4096, 大图也能定到.
func MapCoordSpin(prefixText: String) -> SpinBox:
	var _spin := SpinBox.new()
	_spin.prefix = prefixText
	_spin.min_value = 0
	_spin.max_value = 4096
	_spin.custom_minimum_size = Vector2(72, 0)
	return _spin


## 数据编辑器新表只读一次 -- 建筑表, 宝箱表, 物品表. 
func BuildingRows() -> Array:
	if buildingsLoaded:
		return buildings
	buildingsLoaded = true
	buildings = JsonRows(BUILDINGS_PATH)
	if buildings.is_empty():
		# 没有建筑表时使用的内置建筑键列表.
		var _keys: Array = ADVENTURE_MODEL_DEFINE.CITY_BUILDINGS.duplicate()
		_keys.append("shrine")
		# 遍历内置建筑键并补齐默认行.
		for _key in _keys:
			buildings.append({
				"id": _key,
				"name": str(ADVENTURE_MODEL_DEFINE.CITY_BUILDING_NAMES.get(_key, _key)),
				"variant": _key,
				"sceneMode": "fixed",
				"sceneId": "",
			})
		# 补一行城堡建筑并返回内置建筑表.
		buildings.append({
			"id": "town",
			"name": "城堡",
			"variant": "town",
			"sceneMode": "fixed",
			"sceneId": "",
		})
	return buildings


# 懒加载宝箱表, 读取失败时退回内置默认项.
func ChestRows() -> Array:
	if chestsLoaded:
		return chests
	chestsLoaded = true
	chests = JsonRows(CHESTS_PATH)
	# 宝箱表缺失时退回两个内置宝箱选项.
	if chests.is_empty():
		chests = [
			{"id": "goldChest", "name": "黄金宝箱"},
			{"id": "randomChest", "name": "随机宝箱"},
		]
	return chests


# 懒加载物品表数据.
func ItemRows() -> Array:
	if itemsLoaded:
		return items
	itemsLoaded = true
	items = JsonRows(ITEMS_PATH)
	return items


## 挖掘类型 -- 读数据编辑器的挖掘表, 只取启用需要的 tag/名称. 加载失败返回空表, 面板显示提示. 
func DigTypeRows() -> Array:
	if digTypesLoaded:
		return digTypes
	digTypesLoaded = true
	digTypes = JsonRows(DIG_TYPES_PATH)
	return digTypes


# 读取 JSON 数组文件并过滤出带 tag 或 id 的数据行.
func JsonRows(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	# 解析出的 JSON 原始值.
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (_parsed is Array):
		return []
	# 过滤后的数据行数组.
	var _rows: Array = []
	# 遍历解析出的数组元素.
	for _raw in _parsed:
		if _raw is Dictionary:
			# 该行用于识别身份的键: tag 优先, 空 tag(存在但为空串)时依次退回 id 和 name.
			var _row: Dictionary = _raw
			var _key := str(_row.get("tag", "")).strip_edges()
			if _key.is_empty():
				_key = str(_row.get("id", "")).strip_edges()
			if _key.is_empty():
				_key = str(_row.get("name", "")).strip_edges()
			if not _key.is_empty():
				_rows.append(_row)
	return _rows


# 把对话表文件名转成 id 与名称相同的数据行.
func DialogueTagRows() -> Array:
	# 转换出的对话标签数据行.
	var _rows: Array = []
	# 遍历对话文件名并转为数据行.
	for _tag in DialogueTags():
		_rows.append({"id": str(_tag), "name": str(_tag)})
	return _rows


## rows 是"数据行"时按 tag -- 名称 -- id 取键; 是常量选项表(SCENE MODES 等)时直接用 id. 
func FillOption(option: OptionButton, rows: Array, selectedId: String, idIsKey: bool = false) -> void:
	option.clear()
	# 遍历候选数据行.
	for _raw in rows:
		if not (_raw is Dictionary):
			continue
		# 当前候选行字典.
		var _row: Dictionary = _raw
		# 该选项的稳定 id.
		var _id := str(_row.get("id", "")).strip_edges() if idIsKey else RowIdentity(_row)
		if _id.is_empty():
			_id = RowIdentity(_row)
		option.add_item(str(_row.get("name", _id)))
		option.set_item_metadata(option.item_count - 1, _id)
	SelectOptionMeta(option, selectedId)
	if option.selected < 0 and option.item_count > 0:
		option.select(0)


## 数据行的身份键 -- tag; tag 为空就取名称(保存时 tag 会被补成名称). 
## 不再拼 id -- id 只是行号, 拼进来等于把引用绑在行序上. 
## 只有常量选项行(SCENE MODES 这类, 既无 tag 也无 name)才用 id, 见  option row key. 
func RowIdentity(row: Dictionary) -> String:
	# 数据行里的 tag 去空白值.
	var _tagText := str(row.get("tag", "")).strip_edges()
	if not _tagText.is_empty():
		return _tagText
	return str(row.get("name", "")).strip_edges()


## 下拉选项的键 -- 数据行用 tag/名称; 常量选项行(只有 id)才用 id. 
func OptionRowKey(row: Dictionary) -> String:
	# 数据行的身份键.
	var _key := RowIdentity(row)
	if not _key.is_empty():
		return _key
	return str(row.get("id", "")).strip_edges()


# 取下拉当前选中项的 metadata 作为 id.
func SelectedOptionId(option: Variant) -> String:
	if option is OptionButton and (option as OptionButton).selected >= 0:
		return str((option as OptionButton).get_item_metadata((option as OptionButton).selected))
	return ""


# 按建筑 id 返回建筑数据行, 找不到则用第一行.
func BuildingDefault(buildingId: String) -> Dictionary:
	# 遍历建筑表查找匹配 id.
	for _raw in BuildingRows():
		if _raw is Dictionary and RowIdentity(_raw as Dictionary) == buildingId:
			return _raw as Dictionary
	# 建筑表全部行, 用于兜底取第一行.
	var _rows := BuildingRows()
	if _rows.is_empty():
		return {}
	return _rows[0] as Dictionary


# 在指定行添加删除按钮, 点击后移除对应卡片.
func AddRemoveButton(row: HBoxContainer, panel: PanelContainer, list: VBoxContainer) -> void:
	# 删除当前卡片的按钮.
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(panel):
			list.remove_child(panel)
			panel.queue_free())
	row.add_child(_remove)


# ---------------------------------------------------------------- 怪物生成模式

## 三档下拉 -- random / partial / fixed, item metadata 存的是稳定 id, 写盘直接用它. 
## 清单区块随档位显示/隐藏, 但切换只改可见性, 已经填好的行不清空. 
func SetupContentModeUi() -> void:
	monsterModeOption.clear()
	# 遍历怪物生成三档配置.
	for _mode in CONTENT_MODES:
		# 当前档位在下拉里的项下标.
		var _index := monsterModeOption.item_count
		monsterModeOption.add_item(str(_mode["name"]), _index)
		monsterModeOption.set_item_metadata(_index, str(_mode["id"]))
	SelectOptionMeta(monsterModeOption, "random")
	monsterModeOption.item_selected.connect(func(_index: int) -> void:
		ApplyContentMode(CurrentContentMode()))
	addFixedMonsterButton.pressed.connect(AddFixedMonsterRow.bind({}))
	addMonsterRosterButton.pressed.connect(AddRosterRow.bind({}))
	ApplyContentMode(CurrentContentMode())


# 返回当前怪物生成模式的稳定 id.
func CurrentContentMode() -> String:
	if monsterModeOption.selected < 0:
		return "random"
	return str(monsterModeOption.get_item_metadata(monsterModeOption.selected))


## 随机档只按公式摇, 两份清单都用不上, 所以随机档把两个清单区块一起收起; 
## 部分随机/固定档才露出来. 隐藏不清空已填的行, 切回原档还在. 
func ApplyContentMode(mode: String) -> void:
	monsterRosterBlock.visible = mode != "random"
	fixedMonsterBlock.visible = mode != "random"


## 回读 -- 旧地图没有 content mode / fixed monsters / monster density / monster roster
## 就按 random ,  空清单 ,  密度 1.0 ,  允许怪不限, 面板保持默认显示. 
func ApplyContentModeData(data: Dictionary) -> void:
	SelectOptionMeta(monsterModeOption, str(data.get("contentMode", "random")))
	ApplyContentMode(CurrentContentMode())
	ClearChildren(fixedMonsterList)
	# 遍历存档里的必刷怪条目.
	for _raw in data.get("fixedMonsters", []):
		if _raw is Dictionary:
			AddFixedMonsterRow(_raw)
	# 回读并夹紧的随机怪密度倍率.
	var _density := clampf(float(data.get("monsterDensity", 1.0)), 0.0, 4.0)
	monsterDensitySlider.value = _density * 100.0
	UpdateDensityLabel()
	# 默认刷新频率 -- 旧模板没有这个键 == 不补(0). 
	monsterRespawnSpin.set_value_no_signal(float(maxi(0, int(data.get("monsterRespawnDays", 0)))))
	# 单个区域的基数 , 旧模板没有这个键时默认为 2 , 与旧公式保持一致 .
	monsterBaseSpin.set_value_no_signal(float(maxi(0, int(data.get("monsterBase", 2)))))
	# 遭遇回合上限 -- 旧模板没有这个键 == 不限(0). 
	monsterBattleRoundSpin.set_value_no_signal(float(maxi(0, int(data.get("monsterBattleRounds", 0)))))
	ApplyRosterData(data.get("monsterRoster", []))


## 一支必刷怪 == 敌人下拉(显示 name, metadata 存 id),  等级区间 ,  数量区间 ,  删除按钮. 
## 等级和数量都是生成时在 [min,max] 里摇的区间, 不是固定整数. 
func AddFixedMonsterRow(data: Dictionary = {}) -> Control:
	# 新建一条必刷怪行.
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 3)
	fixedMonsterList.add_child(_row)
	# 敌人队伍下拉框.
	var _enemy := EnemyDropdown(str(data.get("enemyId", "")))
	_row.add_child(_enemy)
	_row.add_child(TinyLabel("级"))
	# 等级区间下限输入框.
	var _levelMin := RangeSpin(data, "level", "min", "level")
	# 等级区间上限输入框.
	var _levelMax := RangeSpin(data, "level", "max", "level")
	_row.add_child(_levelMin)
	_row.add_child(TinyLabel("~"))
	_row.add_child(_levelMax)
	_row.add_child(TinyLabel("只"))
	# 数量区间下限输入框.
	var _countMin := RangeSpin(data, "count", "min", "count")
	# 数量区间上限输入框.
	var _countMax := RangeSpin(data, "count", "max", "count")
	_row.add_child(_countMin)
	_row.add_child(TinyLabel("~"))
	_row.add_child(_countMax)
	# 行级刷新频率(天) -- 留 0 == 跟随模板默认频率. 
	var _respawn := RespawnSpin(maxi(0, int(data.get("respawnDays", 0))))
	_row.add_child(_respawn)
	# 删除该必刷怪行的按钮.
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_row):
			fixedMonsterList.remove_child(_row)
			_row.queue_free())
	# 把删除按钮和各控件引用挂到行上并返回该行.
	_row.add_child(_remove)
	_row.set_meta("enemy", _enemy)
	_row.set_meta("levelMin", _levelMin)
	_row.set_meta("levelMax", _levelMax)
	_row.set_meta("countMin", _countMin)
	_row.set_meta("countMax", _countMax)
	_row.set_meta("respawn", _respawn)
	return _row


## 允许怪清单一行 == 敌人下拉 ,  等级区间 ,  数量区间 ,  删除; 清单为空 == 不限. 
## 和游戏事件一样靠下面的",  允许怪"按钮逐条加, 不再铺一遍全怪让勾选. 
func AddRosterRow(data: Dictionary = {}) -> Control:
	# 新建一条允许怪行.
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 3)
	monsterRosterList.add_child(_row)
	# 敌人队伍下拉框.
	var _enemy := EnemyDropdown(str(data.get("enemyId", "")))
	_row.add_child(_enemy)
	_row.add_child(TinyLabel("级"))
	# 等级区间下限输入框.
	var _levelMin := RangeSpin(data, "level", "min", "level")
	# 等级区间上限输入框.
	var _levelMax := RangeSpin(data, "level", "max", "level")
	_row.add_child(_levelMin)
	_row.add_child(TinyLabel("~"))
	_row.add_child(_levelMax)
	_row.add_child(TinyLabel("只"))
	# 数量区间下限输入框.
	var _countMin := RangeSpin(data, "count", "min", "count")
	# 数量区间上限输入框.
	var _countMax := RangeSpin(data, "count", "max", "count")
	_row.add_child(_countMin)
	_row.add_child(TinyLabel("~"))
	_row.add_child(_countMax)
	# 行级刷新频率(天) -- 留 0 == 跟随模板默认频率. 
	var _respawn := RespawnSpin(maxi(0, int(data.get("respawnDays", 0))))
	_row.add_child(_respawn)
	# 删除该允许怪行的按钮.
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_row):
			monsterRosterList.remove_child(_row)
			_row.queue_free())
	# 把删除按钮和允许怪各控件引用挂到行上并返回该行.
	_row.add_child(_remove)
	_row.set_meta("enemy", _enemy)
	_row.set_meta("levelMin", _levelMin)
	_row.set_meta("levelMax", _levelMax)
	_row.set_meta("countMin", _countMin)
	_row.set_meta("countMax", _countMax)
	_row.set_meta("respawn", _respawn)
	return _row


## 敌人下拉 -- 显示名, metadata 存 id; 表里没有的 id 也留一行, 免得保存时被悄悄换成第一只. 
func EnemyDropdown(wantedId: String) -> OptionButton:
	# 新建的敌人下拉框.
	var _enemy := OptionButton.new()
	_enemy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 遍历敌人队伍表添加选项.
	for _entry in EnemyList():
		# 当前新增项的下标.
		var _index := _enemy.item_count
		_enemy.add_item(str(_entry["name"]), _index)
		_enemy.set_item_metadata(_index, str(_entry["id"]))
	SelectOptionMeta(_enemy, wantedId)
	# OptionButton 加第一项时会自动选中 0, 所以不能只看 selected < 0, 要核对 metadata. 
	var _found := (_enemy.selected >= 0
		and str(_enemy.get_item_metadata(_enemy.selected)) == wantedId)
	if not _found:
		# 敌人表找不到时显示的占位名称.
		var _placeholder := wantedId if not wantedId.is_empty() else "（未选）"
		_enemy.add_item(_placeholder, _enemy.item_count)
		_enemy.set_item_metadata(_enemy.item_count - 1, wantedId)
		_enemy.select(_enemy.item_count - 1)
	return _enemy


## 区间的一头(field==level/count, part==min/max); 旧存档只有单值字段时两端都退回那个值. 
func RangeSpin(data: Dictionary, field: String, part: String, legacyKey: String) -> SpinBox:
	# 旧存档的单值字段兜底值.
	var _legacy := maxi(1, int(data.get(legacyKey, 1)))
	# 按区间字段解析出的当前值.
	var _value := int(data.get(field + part.capitalize(), _legacy))
	if part == "max":
		_value = maxi(_value, int(data.get(field + "Min", _legacy)))
	# 新建的区间数字输入框.
	var _spin := SpinBox.new()
	_spin.min_value = 1
	_spin.max_value = 99
	_spin.step = 1
	_spin.value = clampi(_value, 1, 99)
	_spin.custom_minimum_size = Vector2(52, 0)
	return _spin


## 行级刷新频率(天) -- 0 == 跟随模板默认; 模板默认也是 0 时 == 不补. 
func RespawnSpin(valueDays: int) -> SpinBox:
	# 新建的刷新天数输入框.
	var _spin := SpinBox.new()
	_spin.min_value = 0
	_spin.max_value = 365
	_spin.step = 1
	_spin.value = float(maxi(0, valueDays))
	_spin.suffix = "天"
	_spin.custom_minimum_size = Vector2(72, 0)
	_spin.tooltip_text = "刷新频率（天）：死亡后隔几天补回；0 = 跟随模板默认频率"
	return _spin


## 行上的刷新频率 -- 行没带这个控件(不会发生)或值 0 都算跟默认. 
func RowRespawnDays(row: HBoxContainer) -> int:
	# 行上记录的刷新天数输入框.
	var _spin = row.get_meta("respawn", null)
	if not (_spin is SpinBox):
		return 0
	return maxi(0, int((_spin as SpinBox).value))


## 回读 -- 清单里有谁就逐条加回来; 旧存档只有 level 的按 min==max==level 处理. 
func ApplyRosterData(raw: Variant) -> void:
	ClearChildren(monsterRosterList)
	if raw is Array:
		# 遍历存档里的允许怪条目.
		for _entry in raw:
			if _entry is Dictionary:
				AddRosterRow(_entry)


# 刷新随机怪密度倍率的百分比读数.
func UpdateDensityLabel() -> void:
	monsterDensityValue.text = "%d%%" % int(round(monsterDensitySlider.value))


# 挖掘设置 , 类型来自数据编辑器 , 这里只配置数量规则 .

## 每种挖掘类型一行 -- 启用勾选 ,  固定/密度下拉 ,  数值框. 
## 固定 == 本图精确数量; 密度 == 每多少格陆地一个, 和公式怪同一套区缩放. 
func BuildDigRows(data: Dictionary) -> void:
	ClearChildren(digList)
	# 读取到的挖掘类型数据行.
	var _types := DigTypeRows()
	if _types.is_empty():
		# 没有挖掘类型时显示的提示标签.
		var _empty := Label.new()
		_empty.text = "没有挖掘类型；先在数据编辑器「挖掘」表里配置。"
		_empty.add_theme_font_size_override("font_size", 11)
		digList.add_child(_empty)
		return
	# 整理后的存档挖掘配置字典.
	var _saved: Dictionary = {}
	# 模板里的 dig 原始值.
	var _rawSaved: Variant = data.get("dig", {})
	if _rawSaved is Dictionary:
		_saved = _rawSaved
	elif _rawSaved is Array:
		# 兼容早期直接存数组的模板 -- 当成固定数量列表. 
		for _raw in _rawSaved:
			if _raw is Dictionary:
				# 旧数组格式里的一条挖掘配置.
				var _row: Dictionary = _raw
				_saved[str(_row.get("type", ""))] = _row
	# 遍历挖掘类型表.
	for _raw in _types:
		if not (_raw is Dictionary):
			continue
		# 当前挖掘类型数据行.
		var _typeRow: Dictionary = _raw
		# 类型键在编辑器与运行时使用同一规则 , 依次取 tag , 名称和 id , tag 为空时取名称而不是行号 .
		var _typeId := RowIdentity(_typeRow)
		if _typeId.is_empty():
			continue
		# 该类型在存档里的配置值.
		var _entry: Variant = _saved.get(_typeId, null)
		# 该类型配置字典, 缺失则用空字典.
		var _entryRow: Dictionary = _entry if _entry is Dictionary else {}
		AddDigRow(_typeId, str(_typeRow.get("name", _typeId)), _entryRow)


# 添加一行挖掘类型配置, 含启用勾选/模式/数值/估算.
func AddDigRow(typeId: String, displayName: String, data: Dictionary) -> Control:
	# 新建一条挖掘类型配置行.
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	digList.add_child(_row)
	# 该挖掘类型的启用勾选框.
	var _check := CheckBox.new()
	_check.text = displayName
	_check.button_pressed = data.has("mode")
	_check.tooltip_text = "勾选 = 这张图允许出现这种挖掘点"
	_row.add_child(_check)
	# 数量模式下拉框.
	var _mode := OptionButton.new()
	_mode.add_item("固定", 0)
	_mode.set_item_metadata(0, "fixed")
	_mode.add_item("密度", 1)
	_mode.set_item_metadata(1, "density")
	SelectOptionMeta(_mode, str(data.get("mode", "density")))
	_row.add_child(_mode)
	# 数量输入框.
	var _value := SpinBox.new()
	_value.min_value = 0
	_value.max_value = 9999
	_value.step = 1
	_value.rounded = true
	_value.custom_minimum_size = Vector2(76, 0)
	# 回读的默认数量模式 id.
	var _modeId := str(data.get("mode", "density"))
	# 存档里的数量或密度原始值.
	var _rawCount: Variant = data.get("count", data.get("density", 1))
	_value.value = maxf(0.0, float(_rawCount))
	ApplyDigValueHint(_value, str(_mode.get_item_metadata(maxi(_mode.selected, 0))))
	_value.tooltip_text = "勾选后这张图才出这种挖掘点"
	_row.add_child(_value)
	# 一行字把当前值换算成"本图大约几处", 避免把密度 1 误读成全图只有 1 个. 
	var _estimate := Label.new()
	_estimate.add_theme_font_size_override("font_size", 11)
	_estimate.modulate = Color(1, 1, 1, 0.72)
	_row.add_child(_estimate)
	# 按当前模式与数值刷新估算文本的回调.
	var _refreshEstimate := func() -> void:
		_estimate.text = DigEstimateText(str(_mode.get_item_metadata(maxi(_mode.selected, 0))), int(roundf(_value.value)))
	_value.value_changed.connect(func(_v: float) -> void: _refreshEstimate.call())
	_refreshEstimate.call()
	_check.toggled.connect(func(on: bool) -> void:
		_mode.disabled = not on
		_value.editable = on
		# 启用勾选切换时同步模式与数值可用状态并记下用户禁用.
		if not on:
			_row.set_meta("disabledByUser", true)
		else:
			_row.set_meta("disabledByUser", false)
	)
	_mode.item_selected.connect(func(index: int) -> void:
		ApplyDigValueHint(_value, str(_mode.get_item_metadata(index)))
		_refreshEstimate.call())
	# 初始化控件可用状态并记录该行引用供采集使用.
	_mode.disabled = not _check.button_pressed
	_value.editable = _check.button_pressed
	_row.set_meta("typeId", typeId)
	_row.set_meta("check", _check)
	_row.set_meta("mode", _mode)
	_row.set_meta("value", _value)
	return _row


# 按固定或密度模式设置数量框后缀.
func ApplyDigValueHint(value: SpinBox, modeId: String) -> void:
	if modeId == "fixed":
		value.suffix = "处"
	else:
		value.suffix = "处/区"


## 把当前数量规则换算成易懂的说明文字 , 固定模式直接报总数 , 密度模式按当前区域数估算 .
func DigEstimateText(modeId: String, amount: int) -> String:
	if amount <= 0:
		return "本图不出"
	if modeId == "fixed":
		return "全图 %d 处" % amount
	# 当前地图的区域数量, 至少按 1 区估算.
	var _zones := maxi(1, (map.get("zones", []) as Array).size())
	return "约 %d 处（%d 区 × 每区 %d 处）" % [amount * _zones, _zones, amount]


## 只收勾选的行; 固定写 count, 密度写 density. 没勾的类型不落盘. 
func CollectDig() -> Dictionary:
	# 收集到的挖掘配置字典.
	var _out: Dictionary = {}
	# 遍历挖掘参数行子节点.
	for _child in digList.get_children():
		if not (_child is HBoxContainer):
			continue
		# 当前挖掘参数行容器.
		var _row := _child as HBoxContainer
		# 该行的启用勾选框.
		var _check = _row.get_meta("check", null)
		if not (_check is CheckBox) or not (_check as CheckBox).button_pressed:
			continue
		# 该行对应的挖掘类型键.
		var _typeId := str(_row.get_meta("typeId", ""))
		if _typeId.is_empty():
			continue
		# 该行的模式下拉框.
		var _modeOption = _row.get_meta("mode", null)
		# 该行的数量输入框.
		var _valueSpin = _row.get_meta("value", null)
		# 解析出的模式 id.
		var _mode := "density"
		if _modeOption is OptionButton and (_modeOption as OptionButton).selected >= 0:
			_mode = str((_modeOption as OptionButton).get_item_metadata((_modeOption as OptionButton).selected))
		# 解析出的数量值.
		var _amount := 0
		if _valueSpin is SpinBox:
			_amount = maxi(0, int(roundf((_valueSpin as SpinBox).value)))
		_out[_typeId] = {"mode": _mode, "count": _amount}
	return _out


## 回读 -- 模板里存的 dig 字典逐类型回填; 旧模板没有就全部默认不勾. 
func ApplyDigData(data: Dictionary) -> void:
	BuildDigRows(data)


## 只收选了怪的行; 敌人 id 为空的行跳过, 重复的 id 只留第一条. 
func CollectMonsterRoster() -> Array:
	# 收集到的允许怪配置数组.
	var _out: Array = []
	# 已收集的敌人 id 集合, 用于去重.
	var _seen: Dictionary = {}
	# 遍历允许怪列表子节点.
	for _child in monsterRosterList.get_children():
		if not (_child is HBoxContainer):
			continue
		# 当前允许怪行容器.
		var _row := _child as HBoxContainer
		# 该行选中的敌人 id.
		var _enemyId := RowEnemyId(_row)
		if _enemyId.is_empty() or _seen.has(_enemyId):
			continue
		_seen[_enemyId] = true
		# 该行等级区间.
		var _level := RowRange(_row, "level")
		# 该行数量区间.
		var _count := RowRange(_row, "count")
		# 该允许怪配置条目.
		var _entry := {
			"enemyId": _enemyId,
			"levelMin": _level.x,
			"levelMax": _level.y,
			"countMin": _count.x,
			"countMax": _count.y,
		}
		# 行级刷新频率 -- >0 才写键; 0/缺键 == 跟随模板默认. 
		var _respawn := RowRespawnDays(_row)
		if _respawn > 0:
			_entry["respawnDays"] = _respawn
		_out.append(_entry)
	return _out


## 必刷怪 -- 同样的敌人/等级/数量区间. 
func CollectFixedMonsters() -> Array:
	# 收集到的必刷怪配置数组.
	var _out: Array = []
	# 遍历必刷怪列表子节点.
	for _child in fixedMonsterList.get_children():
		if not (_child is HBoxContainer):
			continue
		# 当前必刷怪行容器.
		var _row := _child as HBoxContainer
		# 该行选中的敌人 id.
		var _enemyId := RowEnemyId(_row)
		if _enemyId.is_empty():
			continue
		# 该行等级区间.
		var _level := RowRange(_row, "level")
		# 该行数量区间.
		var _count := RowRange(_row, "count")
		# 该必刷怪配置条目.
		var _entry := {
			"enemyId": _enemyId,
			"levelMin": _level.x,
			"levelMax": _level.y,
			"countMin": _count.x,
			"countMax": _count.y,
		}
		# 行级刷新频率 -- >0 才写键; 0/缺键 == 跟随模板默认. 
		var _respawn := RowRespawnDays(_row)
		if _respawn > 0:
			_entry["respawnDays"] = _respawn
		_out.append(_entry)
	return _out


# 读取怪物行里敌人下拉当前选中的敌人 id.
func RowEnemyId(row: HBoxContainer) -> String:
	# 行上记录的敌人下拉框.
	var _enemy = row.get_meta("enemy", null)
	if not (_enemy is OptionButton):
		return ""
	# 按 OptionButton 处理的敌人下拉.
	var _option := _enemy as OptionButton
	if _option.selected < 0:
		return ""
	return str(_option.get_item_metadata(_option.selected))


## 两端填反了也按 min<==max 收. 
func RowRange(row: HBoxContainer, field: String) -> Vector2i:
	# 区间第一个输入框的值.
	var _first := clampi(int(SpinValue(row.get_meta(field + "Min", null))), 1, 99)
	# 区间第二个输入框的值.
	var _second := clampi(int(SpinValue(row.get_meta(field + "Max", null))), 1, 99)
	return Vector2i(mini(_first, _second), maxi(_first, _second))


## 敌人表(2026--11--28 起一行一支队伍) -- 下拉列队伍名, metadata 存队伍 tag; 
## 生成器按队伍解析队长(世界立绘/战斗身份都来自队长). 
func EnemyList() -> Array:
	if enemiesLoaded:
		return enemies
	enemiesLoaded = true
	if not FileAccess.file_exists(ENEMIES_PATH):
		return enemies
	# 解析出的敌人表 JSON 数据.
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ENEMIES_PATH))
	if not (_parsed is Array):
		return enemies
	# 已收录的队伍身份键集合.
	var _seen := {}
	# 遍历敌人表原始行.
	for _raw in _parsed:
		if not (_raw is Dictionary):
			continue
		# 当前敌人表行字典.
		var _entry := _raw as Dictionary
		# 队伍身份 -- tag -- 名称 -- id. tag 默认留空, 按名称识别(队伍名唯一时即成键). 
		var _id := str(_entry.get("tag", "")).strip_edges()
		if _id.is_empty():
			_id = str(_entry.get("name", "")).strip_edges()
		if _id.is_empty():
			_id = str(_entry.get("id", "")).strip_edges()
		if _id.is_empty() or _seen.has(_id):
			continue
		_seen[_id] = true
		# 当前队伍显示名.
		var _teamName := str(_entry.get("name", "")).strip_edges()
		enemies.append({"id": _id, "name": _teamName if not _teamName.is_empty() else _id})
	return enemies


# -- 组(整体刷出的小群落)

## 组块接线 -- 折叠(默认收起遮挡),  按钮信号 ,  组回填; 组由  load current 从当前模板的 groups 键读入. 
func WireGroupBlock() -> void:
	WireCollapse(groupToggle, groupBody, false)
	addGroupElementButton.pressed.connect(AddGroupElementMember)
	groupNewButton.pressed.connect(OnGroupNew)
	groupDeleteButton.pressed.connect(OnGroupDelete)
	groupSelect.item_selected.connect(func(_index: int) -> void:
		LoadGroupIntoEditor(SelectedGroupId()))
	groupNameEdit.text_changed.connect(func(_text: String) -> void: SyncGroupMeta())
	# 固定位置 -- 开关控制 X/Y 输入框显隐, 勾上即写入组定义(改动即时落盘). 
	groupFixCheck.toggled.connect(OnGroupFixToggled)
	if groupLayoutCheck != null:
		groupLayoutCheck.toggled.connect(OnGroupLayoutToggled)
	if groupLayoutButton != null:
		groupLayoutButton.pressed.connect(func() -> void:
			OpenGroupLayoutWindow(editingGroupId))
	groupFixX.value_changed.connect(func(_value: float) -> void: SyncGroupFix())
	groupFixY.value_changed.connect(func(_value: float) -> void: SyncGroupFix())
	# 组 == 盒子 -- 成员的格位是生成时在框内随机掷的, 编辑器里钉坐标没有意义; 
	# 预演画布已删--占地和随机语义一行字说清(文案见  refresh group box). 
	var _battleRow := HBoxContainer.new()
	_battleRow.add_theme_constant_override("separation", 6)
	_battleRow.add_child(TinyLabel("本场出战"))
	groupBattleMin = SpinBox.new()
	groupBattleMin.min_value = 1
	groupBattleMin.max_value = 99
	groupBattleMin.step = 1
	# 配置出战人数下限输入框的范围与变更同步回调.
	groupBattleMin.custom_minimum_size = Vector2(70, 0)
	groupBattleMin.value_changed.connect(func(_value: float) -> void: SyncGroupBattleSize())
	_battleRow.add_child(groupBattleMin)
	_battleRow.add_child(TinyLabel("~"))
	groupBattleMax = SpinBox.new()
	groupBattleMax.min_value = 1
	groupBattleMax.max_value = 99
	groupBattleMax.step = 1
	groupBattleMax.custom_minimum_size = Vector2(70, 0)
	# 上限变更也走同一同步, 完成后把出战行插到成员列表前.
	groupBattleMax.value_changed.connect(func(_value: float) -> void: SyncGroupBattleSize())
	_battleRow.add_child(groupBattleMax)
	_battleRow.add_child(TinyLabel("只"))
	groupBody.add_child(_battleRow)
	groupBody.move_child(_battleRow, groupElementList.get_index())
	groupBattleRow = _battleRow
	# 精英队(敌方英雄) -- 勾上后从数据编辑器"精英"表选一支固定精英队, 
	# 成员, 队长, 交战模式都按精英数据行来; 不再在组里手填队伍 ID/队长. 
	var _eliteRow := HBoxContainer.new()
	_eliteRow.add_theme_constant_override("separation", 6)
	groupEliteCheck = CheckBox.new()
	groupEliteCheck.text = "精英队（敌方英雄）"
	groupEliteCheck.tooltip_text = "勾上后从数据编辑器「精英」页选一支精英队，按它的队长/队员/交战刷出。"
	groupEliteCheck.toggled.connect(OnGroupEliteToggled)
	_eliteRow.add_child(groupEliteCheck)
	groupBody.add_child(_eliteRow)
	groupBody.move_child(_eliteRow, groupElementList.get_index())
	# 精英选择行 -- 标题/筛选下拉/选中回调并插到成员列表前.
	groupEliteRow = HBoxContainer.new()
	groupEliteRow.add_theme_constant_override("separation", 6)
	groupEliteRow.add_child(TinyLabel("精英"))
	groupElitePicker = ELITE_PICKER.new()
	groupElitePicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	groupElitePicker.custom_minimum_size = Vector2(240, 0)
	groupElitePicker.tooltip_text = "从数据编辑器「精英」页选择；可输入 id / tag / 名称筛选"
	groupElitePicker.Picked.connect(func(_key: String) -> void: OnGroupElitePicked())
	groupEliteRow.add_child(groupElitePicker)
	# 加载建筑占地形状表并创建容量提示行, 最后回填组数据.
	groupBody.add_child(groupEliteRow)
	groupBody.move_child(groupEliteRow, groupElementList.get_index() + 1)
	groupShapes = GEN.INTERACT_SHAPES.LoadShapes()
	groupCapacity = TinyLabel("")
	groupCapacity.modulate = Color(1, 1, 1, 0.7)
	groupBody.add_child(groupCapacity)
	groupBody.move_child(groupCapacity, groupElementList.get_index())
	ApplyGroups(map.get("groups", []))


## ",  加元素" -- 往成员清单追加一个默认建筑成员, 对象留空 == 任意(生成时随机挑), 
## 想定死就在行的对象下拉里选具体对象. 
func AddGroupElementMember() -> void:
	# 当前正在编辑的组定义.
	var _def := GroupDef(editingGroupId)
	if _def.is_empty():
		return
	GroupElementsArray().append({"kind": "building", "variant": ""})
	RefreshGroupElementRows()
	RefreshGroupSelect()


# -- 组(随地图模板) --

## 从当前地图模板回填组; keep 里的组还在就继续选中它. 
func ApplyGroups(raw: Variant) -> void:
	# 切换后希望继续保留选中的组 id.
	var _keep := editingGroupId
	groups = raw if raw is Array else []
	if GroupDef(_keep).is_empty():
		_keep = str((groups[0] as Dictionary).get("id", "")) \
			if not groups.is_empty() and groups[0] is Dictionary else ""
	# 恢复选中组或退回第一组并刷新编辑区.
	editingGroupId = _keep
	RefreshGroupSelect()
	if _keep.is_empty():
		ClearGroupEditor()
	else:
		LoadGroupIntoEditor(_keep)


## 组改动只留在内存里, 随地图"保存"一起写盘; 点"生成预览"时已按内存里的组重算. 
func MarkGroupsDirty() -> void:
	statusLabel.text = "组已修改：点「保存」随地图写盘（%d 组）" % groups.size()


# 按组 id 查找并返回组定义字典.
func GroupDef(groupId: String) -> Dictionary:
	# 遍历全部组定义查找匹配 id.
	for _raw in groups:
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == groupId:
			return _raw
	return {}


# 重建组选择下拉并选中当前编辑中的组.
func RefreshGroupSelect() -> void:
	groupSelect.clear()
	# 当前编辑组在下拉里的下标.
	var _selectIndex := -1
	# 遍历全部组下标.
	for _i in range(groups.size()):
		# 当前遍历到的组定义.
		var _def: Dictionary = groups[_i]
		# 该组的 id.
		var _id := str(_def.get("id", ""))
		# 该组在下拉里的新下标.
		var _index := groupSelect.item_count
		groupSelect.add_item("%s（%s）" % [str(_def.get("name", _id)), _id], _index)
		groupSelect.set_item_metadata(_index, _id)
		if _id == editingGroupId:
			_selectIndex = _index
	if _selectIndex >= 0:
		groupSelect.select(_selectIndex)


# 返回组下拉当前选中的组 id.
func SelectedGroupId() -> String:
	if groupSelect.selected < 0:
		return ""
	return str(groupSelect.get_item_metadata(groupSelect.selected))


# 新建一个默认组并切换到它编辑.
func OnGroupNew() -> void:
	# 按时间生成的新组 id 前缀.
	var _base := "grp_%d" % (Time.get_ticks_msec() % 1000000)
	# 最终使用的唯一组 id.
	var _id := _base
	# 重名时递增的后缀序号.
	var _suffix := 1
	while not GroupDef(_id).is_empty():
		_suffix += 1
		_id = "%s_%d" % [_base, _suffix]
	groups.append({
		"id": _id,
		"name": "新组",
		# 把新组的默认定义加入组数组并切换编辑目标.
		"elements": [],
		"battleCountMin": 1,
		"battleCountMax": 1,
	})
	editingGroupId = _id
	RefreshGroupSelect()
	LoadGroupIntoEditor(_id)
	MarkGroupsDirty()


# 删除当前选中的组并切换到剩余组.
func OnGroupDelete() -> void:
	# 当前选中的组 id.
	var _id := SelectedGroupId()
	if _id.is_empty():
		return
	# 遍历组数组查找要删除的组.
	for _i in range(groups.size()):
		if str((groups[_i] as Dictionary).get("id", "")) == _id:
			groups.remove_at(_i)
			break
	if editingGroupId == _id:
		editingGroupId = str((groups[0] as Dictionary).get("id", "")) if not groups.is_empty() else ""
	# 刷新组下拉并装载剩余组或清空编辑区, 最后标记改动.
	RefreshGroupSelect()
	if not editingGroupId.is_empty():
		LoadGroupIntoEditor(editingGroupId)
	else:
		ClearGroupEditor()
	MarkGroupsDirty()


# 清空组编辑区的控件与状态.
func ClearGroupEditor() -> void:
	groupNameEdit.text = ""
	groupFixCheck.set_pressed_no_signal(false)
	if groupLayoutCheck != null:
		groupLayoutCheck.set_pressed_no_signal(false)
	groupFixX.set_value_no_signal(0.0)
	groupFixY.set_value_no_signal(0.0)
	groupFixX.visible = false
	groupFixY.visible = false
	groupBattleMin.set_value_no_signal(1)
	groupBattleMax.set_value_no_signal(1)
	# 精英回调保护下重置精英勾选与选择器, 再刷新界面.
	groupEliteBinding = true
	if groupEliteCheck != null:
		groupEliteCheck.set_pressed_no_signal(false)
	if groupElitePicker != null:
		groupElitePicker.Setup(EliteCandidates(), "")
	groupEliteBinding = false
	UpdateGroupEliteUi()
	RefreshGroupElementRows()


# -- 组编辑器装载/同步 --

## 选中组 -- 下面的名字/固定位置/元素行/占地一行字全按它填; 程序化赋值不回写, 不会转圈同步. 
## 必须把  editing group id 同步成这个组 -- 元素行/占地文案/加元素/逐项编辑都从它取组, 
## 不同步的话下拉切到第二个组后, 名字变了但元素清单永远读第一个组(用户 11--14 复报 -- 
## 组里明明有成员, 面板成员 0, 行也不显示--不是硬编码, 是这里 id 没跟着换). 
func LoadGroupIntoEditor(groupId: String) -> void:
	# 要装载的组定义字典.
	var _def := GroupDef(groupId)
	if _def.is_empty():
		return
	# 数据编辑器的"精英"页可能刚改过 -- 每次切组重读精英/角色表, 避免用旧缓存. 
	elitesLoaded = false
	elites.clear()
	heroesLoaded = false
	heroesRows.clear()
	editingGroupId = groupId
	groupNameEdit.text = str(_def.get("name", ""))
	# 旧数据里的 dx/dy/fixed/width/height 全废弃(盒子语义 -- 尺寸按成员自动算, 
	# 格位生成时在框内随机掷), 装载时剥掉; 元素级 x/y 是新的局部坐标语义, 保留. 
	var _elements: Variant = _def.get("elements", [])
	if _elements is Array:
		# 遍历元素并清除旧版废弃字段.
		for _raw in _elements:
			if _raw is Dictionary:
				(_raw as Dictionary).erase("dx")
				(_raw as Dictionary).erase("dy")
				(_raw as Dictionary).erase("fixed")
	_def.erase("width")
	_def.erase("height")
	# 组是否启用固定位置.
	var _fixed := bool(_def.get("fixed", false))
	groupFixCheck.set_pressed_no_signal(_fixed)
	groupFixX.set_value_no_signal(float(maxi(0, int(_def.get("x", 0)))))
	groupFixY.set_value_no_signal(float(maxi(0, int(_def.get("y", 0)))))
	groupFixX.visible = _fixed
	groupFixY.visible = _fixed
	if groupLayoutCheck != null:
		groupLayoutCheck.set_pressed_no_signal(bool(_def.get("fixedLayout", false)))
	# 组内怪物成员数量.
	var _monsterCount := 0
	# 遍历元素统计怪物成员数量.
	for _raw in _elements:
		if _raw is Dictionary and str((_raw as Dictionary).get("kind", "building")) == "monster":
			_monsterCount += 1
	# 校正后的出战人数下限.
	var _battleMin := clampi(int(_def.get("battleCountMin", 1)), 1, maxi(1, _monsterCount))
	# 校正后的出战人数上限.
	var _battleMax := clampi(int(_def.get("battleCountMax", _battleMin)), _battleMin, maxi(_battleMin, _monsterCount))
	groupBattleMin.set_value_no_signal(_battleMin)
	groupBattleMax.set_value_no_signal(_battleMax)
	# 精英队 -- 旧数据没有组级标记时, 按怪物成员的队伍类型 elite 反推; 
	# 选中哪支精英由 elite id(没有就按成员 team id / 队长反推). 
	# 旧的组级 engage mode / team id 已废弃, 装载时剥掉(交战现在归精英数据页). 
	_def.erase("engageMode")
	_def.erase("teamId")
	# 组内全部怪物成员记录.
	var _monsters := GroupMonsterElements(_def)
	# 该组是否为精英队.
	var _elite := bool(_def.get("eliteTeam", false))
	if not _elite:
		# 遍历怪物成员检查队伍类型是否为精英.
		for _raw in _monsters:
			if str((_raw["element"] as Dictionary).get("teamKind", "")) == "elite":
				_elite = true
				break
	groupEliteBinding = true
	if groupEliteCheck != null:
		# 回填精英勾选与选择器, 需要时按精英数据刷新成员.
		groupEliteCheck.set_pressed_no_signal(_elite)
	if groupElitePicker != null and not _elite:
		groupElitePicker.Setup(EliteCandidates(), "")
	groupEliteBinding = false
	if _elite:
		EnsureEliteSelection(_def)
		if not EliteRow(str(_def.get("eliteId", ""))).is_empty():
			# 打开地图编辑器时按精英数据刷新成员 -- 数据页改了成员, 这里自动跟到最新. 
			ResolveEliteTeam(_def)
	UpdateGroupEliteUi()
	RefreshGroupElementRows()
	RefreshGroupBox()


# 组名改变时写回组定义并刷新下拉显示.
func SyncGroupMeta() -> void:
	# 当前正在编辑的组定义.
	var _def := GroupDef(editingGroupId)
	if _def.is_empty():
		return
	_def["name"] = groupNameEdit.text
	RefreshGroupSelect()


## 固定位置开关 -- 勾上写出默认点并显示 X/Y; 取消即抹掉 x/y(组回到随机挑空地). 
func OnGroupFixToggled(pressed: bool) -> void:
	# 当前正在编辑的组定义.
	var _def := GroupDef(editingGroupId)
	if _def.is_empty():
		return
	_def["fixed"] = pressed
	groupFixX.visible = pressed
	groupFixY.visible = pressed
	# 固定时补写默认坐标, 取消时抹掉 x 与 y.
	if pressed and not _def.has("x"):
		_def["x"] = int(groupFixX.value)
		_def["y"] = int(groupFixY.value)
	if not pressed:
		_def.erase("x")
		_def.erase("y")


## 独立布置开关 : 只写/清 fixedLayout 决定本组是否按独立布置落图 , 不打开也不关闭布置窗口 .
func OnGroupLayoutToggled(pressed: bool) -> void:
	var _def := GroupDef(editingGroupId)
	if _def.is_empty():
		if groupLayoutCheck != null:
			groupLayoutCheck.set_pressed_no_signal(false)
		return
	if pressed:
		_def["fixedLayout"] = true
	else:
		_def.erase("fixedLayout")
	RefreshGroupBox()
	RefreshGroupElementRows()
	MarkGroupsDirty()


## 懒加载并打开独立布置窗口（场景文件承载 , 按组 id 绑定组字典本体） .
func OpenGroupLayoutWindow(groupId: String) -> void:
	var _def := GroupDef(groupId)
	if _def.is_empty():
		return
	if layoutWindow == null or not is_instance_valid(layoutWindow):
		var _packed := load("res://Addons/RandomMapEditor/GroupLayoutWindow.tscn") as PackedScene
		if _packed == null:
			statusLabel.text = "布置窗口场景加载失败：GroupLayoutWindow.tscn"
			return
		layoutWindow = _packed.instantiate() as Window
		layoutWindow.name = "GroupLayoutWindow"
		add_child(layoutWindow)
		layoutWindow.LayoutEdited.connect(OnLayoutWindowEdited)
		layoutWindow.visibility_changed.connect(OnLayoutWindowVisibility)
		layoutWindow.SaveRequested.connect(OnLayoutSaveRequested)
	layoutWindowGroupId = groupId
	layoutWindow.OpenForGroup(_def)


func OnLayoutWindowEdited() -> void:
	if is_inside_tree():
		RefreshGroupBox()


func OnLayoutWindowVisibility() -> void:
	if layoutWindow != null and is_instance_valid(layoutWindow) and not layoutWindow.visible:
		# 窗口关闭后同步主面板成员行与容量文案（新坐标/新部件立即反映在下面列表里） .
		RefreshGroupElementRows()
		RefreshGroupBox()
		MarkGroupsDirty()


## 当前模板将要写入的文件路径 , 与主面板 Save 同规则（world.json 或自定义文件名） .
func CurrentTemplateSavePath() -> String:
	var _name := CleanName(saveNameEdit.text)
	if not _name.is_empty():
		return SAVE_DIR.path_join(_name + ".json")
	return WORLD_MAP_PATH


## 布置窗口点「保存布置」：只把当前参数模板（含本组 elements 坐标）写盘 , 不经预览签名校验 .
func OnLayoutSaveRequested() -> void:
	if layoutWindowGroupId.is_empty():
		return
	var _ok := SaveGroupLayoutToDisk(layoutWindowGroupId)
	if layoutWindow != null and is_instance_valid(layoutWindow):
		layoutWindow.NotifySaveResult(_ok, statusLabel.text)


## 把当前内存里的地图模板（含最新组数据）直接写入地图模板 JSON 文件 .
## targetPath 留空时按 CurrentTemplateSavePath 决定；不写入预览文件 , 不改 previewSignature .
func SaveGroupLayoutToDisk(groupId: String, targetPath: String = "") -> bool:
	var _def := GroupDef(groupId)
	if _def.is_empty():
		statusLabel.text = "保存失败：找不到当前组"
		SetActionStatus(statusLabel.text)
		return false
	ApplyParamsToMap()
	map[ConstDefine.FIELD_WORLD_EVENTS] = CollectWorldEvents()
	map["clock"] = CollectClock()
	map[ConstDefine.FIELD_TUNING] = CollectTuning()
	map[ConstDefine.FIELD_INTERACTABLES] = CollectInteractables()
	var _path := targetPath
	if _path.is_empty():
		_path = layoutSavePathOverride if not layoutSavePathOverride.is_empty() else CurrentTemplateSavePath()
	var _doc := TemplateDoc()
	var _id := "map_%d" % int(seedSpin.value)
	var _name := CleanName(saveNameEdit.text)
	if not _name.is_empty():
		_id = _name
	_doc["id"] = _id
	if not GEN.SaveMap(_doc, _path):
		statusLabel.text = "保存失败：无法写入 %s" % _path
		SetActionStatus(statusLabel.text)
		return false
	var _groupName := str(_def.get("name", groupId))
	var _count := GroupElementsArray().size()
	var _warn := "" if bool(_def.get("fixedLayout", false)) else "（提示：未勾「独立布置」开关时本组生成仍走普通组规则）"
	statusLabel.text = "已保存独立布置组「%s」（%d 个部件）→ %s%s" % [_groupName, _count, _path, _warn]
	SetActionStatus(statusLabel.text)
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()
	return true


## 检查预览图里独立布置组是否落下（按物件 group 字段归属核对 , 给出明确未落原因） .
func CheckFixedLayoutPreviewMissing(previewMap: Dictionary, groupDefs: Array) -> Array:
	var _out: Array = []
	var _objs: Array = previewMap.get("objects", []) if previewMap.get("objects", []) is Array else []
	for _raw in groupDefs:
		if not (_raw is Dictionary) or not bool((_raw as Dictionary).get("fixedLayout", false)):
			continue
		var _gid := str((_raw as Dictionary).get("id", ""))
		var _found := 0
		for _oRaw in _objs:
			if _oRaw is Dictionary and str((_oRaw as Dictionary).get("group", "")) == _gid:
				_found += 1
		if _found == 0:
			_out.append("组「%s」在预览图上未落位（找不到能装下整组的外接空地，请减小尺寸或取消「固定位置」）" % str((_raw as Dictionary).get("name", _gid)))
	return _out


# 组固定坐标改变时写回组定义.
func SyncGroupFix() -> void:
	# 当前正在编辑的组定义.
	var _def := GroupDef(editingGroupId)
	if _def.is_empty() or not bool(_def.get("fixed", false)):
		return
	_def["x"] = int(groupFixX.value)
	_def["y"] = int(groupFixY.value)


# 校正并写回组的出战人数区间.
func SyncGroupBattleSize() -> void:
	# 当前正在编辑的组定义.
	var _def := GroupDef(editingGroupId)
	if _def.is_empty() or groupBattleMin == null or groupBattleMax == null:
		return
	# 校正后的出战人数下限.
	var _minCount := clampi(int(groupBattleMin.value), 1, 99)
	# 校正后的出战人数上限.
	var _maxCount := clampi(int(groupBattleMax.value), _minCount, 99)
	groupBattleMin.set_value_no_signal(_minCount)
	groupBattleMax.set_value_no_signal(_maxCount)
	_def["battleCountMin"] = _minCount
	_def["battleCountMax"] = _maxCount
	MarkGroupsDirty()
	RefreshGroupBox()


## 交战模式 -- 存组定义(面板回读用), 并同步到组内所有怪物成员(物件元字段走同一份). 
## 组内怪物成员 -- [{index, element}], index 是 elements 数组下标. 
func GroupMonsterElements(def: Dictionary) -> Array:
	# 收集到的怪物成员记录数组.
	var _out: Array = []
	# 组定义里的 elements 原始值.
	var _elements: Variant = def.get("elements", [])
	if not (_elements is Array):
		return _out
	# 遍历 elements 数组下标.
	for _i in range((_elements as Array).size()):
		# 当前下标的元素原始值.
		var _raw: Variant = (_elements as Array)[_i]
		if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) == "monster":
			_out.append({"index": _i, "element": _raw})
	return _out


## 精英表(数据编辑器"精英"页保存的 elites.json) -- 一行一支固定精英队. 
func EliteList() -> Array:
	if elitesLoaded:
		return elites
	elitesLoaded = true
	if not FileAccess.file_exists(ELITES_PATH):
		return elites
	# 解析出的精英表 JSON 数据.
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ELITES_PATH))
	if not (_parsed is Array):
		return elites
	# 遍历精英表原始行.
	for _raw in _parsed:
		if not (_raw is Dictionary):
			continue
		# 当前精英表行字典.
		var _row: Dictionary = _raw
		# 该精英队的身份键.
		var _key := str(_row.get("tag", "")).strip_edges()
		if _key.is_empty():
			_key = str(_row.get("name", "")).strip_edges()
		if _key.is_empty():
			continue
		elites.append({
			# 把该精英行整理成带 key 的缓存条目并返回精英表.
			"id": _row.get("id", ""),
			"tag": str(_row.get("tag", "")),
			"name": str(_row.get("name", "")),
			"key": _key,
			"row": _row,
		})
	return elites


# 把精英表转成供筛选下拉使用的候选数组.
func EliteCandidates() -> Array:
	# 转换出的候选数组.
	var _out: Array = []
	# 遍历精英表缓存条目.
	for _raw in EliteList():
		# 当前精英条目字典.
		var _entry: Dictionary = _raw
		_out.append({
			"key": str(_entry["key"]),
			"id": _entry.get("id", ""),
			"tag": str(_entry.get("tag", "")),
			"label": str(_entry.get("name", _entry["key"])),
			"row": _entry.get("row", {}),
		})
	return _out


# 按精英键查找并返回精英数据行.
func EliteRow(key: String) -> Dictionary:
	# 遍历精英表查找匹配键.
	for _raw in EliteList():
		if str((_raw as Dictionary).get("key", "")) == key:
			# 该精英条目的数据行值.
			var _row: Variant = (_raw as Dictionary).get("row", {})
			return _row as Dictionary if _row is Dictionary else {}
	return {}


## 角色表 -- 精英成员的等级从这里取, 保证和角色数据一致. 
func HeroRows() -> Array:
	if heroesLoaded:
		return heroesRows
	heroesLoaded = true
	if FileAccess.file_exists(HEROES_PATH):
		# 解析出的角色表 JSON 数据.
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(HEROES_PATH))
		if _parsed is Array:
			heroesRows = _parsed
	return heroesRows


# 按 tag 或名称或 id 查找角色数据行.
func HeroRow(tag: String) -> Dictionary:
	# 遍历角色表缓存行.
	for _raw in HeroRows():
		if _raw is Dictionary:
			# 当前角色行字典.
			var _row: Dictionary = _raw
			# 依次按 tag 名称 id 匹配角色.
			for _key in ["tag", "name", "id"]:
				if str(_row.get(_key, "")) == tag:
					return _row
	return {}


## 精英队开关 -- 勾上从精英数据表选队并展开成员; 关掉清掉精英成员. 
func OnGroupEliteToggled(pressed: bool) -> void:
	if groupEliteBinding:
		return
	# 当前正在编辑的组定义.
	var _def := GroupDef(editingGroupId)
	if _def.is_empty():
		return
	_def["eliteTeam"] = pressed
	if pressed:
		EnsureEliteSelection(_def)
		if EliteRow(str(_def.get("eliteId", ""))).is_empty():
			# 没有精英数据时不要把原来的怪物成员清掉 -- 提示去数据编辑器建队, 勾选退回. 
			statusLabel.text = "还没有精英数据：先在数据编辑器「精英」页建一支精英队。"
			groupEliteBinding = true
			if groupEliteCheck != null:
				groupEliteCheck.set_pressed_no_signal(false)
			groupEliteBinding = false
			_def["eliteTeam"] = false
			# 无精英数据时退回勾选, 否则按选中精英展开成员.
			UpdateGroupEliteUi()
			return
		ResolveEliteTeam(_def)
	else:
		_def.erase("eliteId")
		ClearEliteMembers(_def)
	FinishGroupEliteChange()


# 精英选择器选队后写回组定义并刷新成员.
func OnGroupElitePicked() -> void:
	# 当前正在编辑的组定义.
	var _def := GroupDef(editingGroupId)
	if _def.is_empty() or groupElitePicker == null:
		return
	_def["eliteId"] = str(groupElitePicker.GetCurrent())
	if EliteRow(str(_def["eliteId"])).is_empty():
		ClearEliteMembers(_def)
	else:
		ResolveEliteTeam(_def)
	FinishGroupEliteChange()


## 选中的精英 -- 组定义里的 elite id 优先; 旧数据按成员 team id / 队长反推; 再退回第一支. 
func EnsureEliteSelection(def: Dictionary) -> void:
	# 最终要选中的精英队键.
	var _wanted := str(def.get("eliteId", "")).strip_edges()
	if _wanted.is_empty():
		# 组内怪物成员记录.
		var _monsters := GroupMonsterElements(def)
		# 遍历怪物成员尝试从 teamId 反推精英队.
		for _raw in _monsters:
			# 该怪物成员的队伍 id.
			var _teamId := str((_raw["element"] as Dictionary).get("teamId", "")).strip_edges()
			if not _teamId.is_empty() and not EliteRow(_teamId).is_empty():
				_wanted = _teamId
				break
		if _wanted.is_empty():
			# 遍历怪物成员按队长标记反推精英队.
			for _raw in _monsters:
				if not bool((_raw["element"] as Dictionary).get("teamLeader", false)):
					continue
				# 队长成员的敌人 tag.
				var _leaderTag := str((_raw["element"] as Dictionary).get("enemy", "")).strip_edges()
				# 遍历精英表寻找队长匹配的队伍.
				for _entry in EliteList():
					# 该精英条目的数据行.
					var _eliteRow: Dictionary = (_entry as Dictionary).get("row", {})
					if str(_eliteRow.get("leader", "")) == _leaderTag:
						_wanted = str((_entry as Dictionary).get("key", ""))
						break
				break
	# 仍未确定时退回第一支精英, 写回组定义并刷新选择器.
	if _wanted.is_empty() and not EliteList().is_empty():
		_wanted = str((EliteList()[0] as Dictionary).get("key", ""))
	def["eliteId"] = _wanted
	if groupElitePicker != null:
		groupElitePicker.Setup(EliteCandidates(), _wanted)


## 按精英数据行展开组内怪物成员 -- 队长 ,  队员; 队伍字段/交战/刷新天数一并写入. 
func ResolveEliteTeam(def: Dictionary) -> void:
	# 组定义里选中的精英队键.
	var _eliteKey := str(def.get("eliteId", "")).strip_edges()
	# 该精英队的数据行.
	var _row := EliteRow(_eliteKey)
	if _row.is_empty():
		return
	# 精英队队长角色 tag.
	var _leaderTag := str(_row.get("leader", "")).strip_edges()
	if _leaderTag.is_empty():
		return
	# 除队长外的队员角色 tag 数组.
	var _members: Array = []
	# 精英行里的队员原始数组.
	var _rawMembers: Variant = _row.get("members", [])
	if _rawMembers is Array:
		# 遍历队员原始数据收集有效 tag.
		for _raw in (_rawMembers as Array):
			# 当前队员角色 tag.
			var _tag := str(_raw).strip_edges()
			if not _tag.is_empty() and _tag != _leaderTag:
				_members.append(_tag)
	# 精英队交战模式, 只识别主动或被动.
	var _engageMode := str(_row.get("engageMode", "passive")).strip_edges()
	if _engageMode != "active":
		_engageMode = "passive"
	# 精英队刷新天数.
	var _respawn := maxi(0, int(_row.get("respawnDays", 0)))
	# 重建元素时保留下来的成员数组.
	var _kept: Array = []
	# 遍历现有元素保留非怪物成员.
	for _raw in GroupElementsArray():
		if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) != "monster":
			_kept.append(_raw)
	# 队长角色在角色表里的等级.
	var _leaderLevel := maxi(1, int(HeroRow(_leaderTag).get("level", 1)))
	_kept.append(EliteMemberElement(_leaderTag, _leaderLevel, _eliteKey, _engageMode, _respawn, true))
	# 遍历全部队员角色 tag.
	for _tag in _members:
		# 该队员角色在角色表里的等级.
		var _level := maxi(1, int(HeroRow(str(_tag)).get("level", 1)))
		_kept.append(EliteMemberElement(str(_tag), _level, _eliteKey, _engageMode, _respawn, false))
	# 组定义可写的 elements 数组.
	var _elements: Array = GroupElementsArray()
	_elements.clear()
	_elements.append_array(_kept)
	# 出战人数按精英数据 -- 固定 == 全员; 随机 == 队长 ,  [min,max] 名队员. 
	var _fixed := str(_row.get("memberMode", "fixed")) != "random"
	# 按精英数据算出的出战人数下限.
	var _minCount := _members.size() if _fixed else clampi(int(_row.get("memberMin", 1)), 0, _members.size())
	# 按精英数据算出的出战人数上限.
	var _maxCount := _members.size() if _fixed else clampi(int(_row.get("memberMax", _members.size())), _minCount, _members.size())
	def["battleCountMin"] = 1 + _minCount
	def["battleCountMax"] = 1 + _maxCount
	if groupBattleMin != null:
		groupBattleMin.set_value_no_signal(1 + _minCount)
	if groupBattleMax != null:
		groupBattleMax.set_value_no_signal(1 + _maxCount)


# 构造一个精英队伍怪物成员字典.
func EliteMemberElement(tag: String, level: int, teamId: String,
		engageMode: String, respawn: int, isLeader: bool) -> Dictionary:
	# 新建的精英怪物成员字典.
	var _element := {
		"kind": "monster",
		"enemy": tag,
		"level": level,
		"teamKind": "elite",
		"teamId": teamId,
		"engageMode": engageMode,
	}
	# 队长标记与刷新天数按需写入并返回成员字典.
	if isLeader:
		_element["teamLeader"] = true
	if respawn > 0:
		_element["respawnDays"] = respawn
	return _element


# 清空组内怪物成员并重置出战人数.
func ClearEliteMembers(def: Dictionary) -> void:
	# 保留的非怪物元素数组.
	var _kept: Array = []
	# 遍历现有元素保留非怪物成员.
	for _raw in GroupElementsArray():
		if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) != "monster":
			_kept.append(_raw)
	# 组定义可写的 elements 数组.
	var _elements: Array = GroupElementsArray()
	_elements.clear()
	_elements.append_array(_kept)
	def["battleCountMin"] = 1
	def["battleCountMax"] = 1
	if groupBattleMin != null:
		groupBattleMin.set_value_no_signal(1)
	if groupBattleMax != null:
		groupBattleMax.set_value_no_signal(1)


# 精英设置变化后统一刷新元素行/界面/提示/占地.
func FinishGroupEliteChange() -> void:
	RefreshGroupElementRows()
	UpdateGroupEliteUi()
	MarkGroupsDirty()
	RefreshGroupBox()


# 按是否精英队切换精英选择器与出战人数行显隐.
func UpdateGroupEliteUi() -> void:
	# 当前是否勾选了精英队.
	var _elite := groupEliteCheck != null and groupEliteCheck.button_pressed
	if groupEliteRow != null:
		groupEliteRow.visible = _elite
	if groupBattleRow != null:
		groupBattleRow.visible = not _elite


## 事实源是 def.elements 本体; 元素行只是成员清单视图 -- 种类 / 对象 / 定位 / 删除. 
## 不勾定位的成员生成时在盒内随机掷; 勾了的按组框内局部坐标刚性落位(随组走). 
## 任何结构变化都整列重建并重算盒子(装什么决定多大), 行号跟着 elements 下标走. 
func RefreshGroupElementRows() -> void:
	# 遍历旧元素行并移除.
	for _child in groupElementList.get_children():
		groupElementList.remove_child(_child)
		_child.queue_free()
	RefreshGroupBox()
	# 当前正在编辑的组定义.
	var _def := GroupDef(editingGroupId)
	if _def.is_empty():
		return
	# 当前是否勾选了精英队.
	var _elite := groupEliteCheck != null and groupEliteCheck.button_pressed
	# 组定义的 elements 原始值.
	var _elements: Variant = _def.get("elements", [])
	if not (_elements is Array):
		return
	# 遍历元素数组下标.
	for _i in range(_elements.size()):
		if not (_elements[_i] is Dictionary):
			continue
		# 精英组成员由精英数据决定, 怪物行不在这里手改; 建筑/NPC 行照常显示. 
		if _elite and str((_elements[_i] as Dictionary).get("kind", "")) == "monster":
			continue
		AddGroupElementRow(_elements[_i] as Dictionary, _i)


## 成员是否带仅独立布置识别的字段（worldKey / heroSingle） : 避免普通行下拉显示空白选项 .
func HasLayoutOnlyFields(element: Dictionary) -> bool:
	return not str(element.get("worldKey", "")).is_empty() or bool(element.get("heroSingle", false))


## 独立布置组成员精简行：显示类型与名称 / 组内局部格坐标 / 覆盖项（房间 / AI / 附加 NPC / 等级） / 删除 .
func AddLayoutElementRow(element: Dictionary, index: int) -> Control:
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	groupElementList.add_child(_row)
	var _sh := groupShapes if not groupShapes.is_empty() else GEN.INTERACT_SHAPES.LoadShapes()
	var _part := GEN.GROUP_LAYOUT.DescribePart(element, _sh)
	var _typeText := "建筑"
	if not str(element.get("worldKey", "")).is_empty():
		_typeText = "场景"
	elif bool(element.get("heroSingle", false)):
		_typeText = "角色"
	elif str(element.get("kind", "")) == "npc":
		_typeText = "人物"
	elif str(element.get("kind", "")) == "monster":
		_typeText = "队伍"
	var _nameText := str(_part.get("name", "")) if bool(_part.get("valid", false)) else "(已失效)"
	var _label := TinyLabel("%s·%s (%d,%d)" % [_typeText, _nameText, int(element.get("x", 0)), int(element.get("y", 0))])
	_label.custom_minimum_size = Vector2(180, 0)
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.clip_text = true
	_row.add_child(_label)
	var _pType := str(_part.get("type", ""))
	if _pType == "prop" or _pType == "town":
		var _room := OptionButton.new()
		_room.custom_minimum_size = Vector2(104, 0)
		_room.tooltip_text = "进入房间覆盖"
		FillGroupRoomOption(_room)
		SelectGroupOption(_room, str(element.get("sceneId", "")))
		_room.item_selected.connect(func(_i: int) -> void:
			SetGroupElementScene(index, str(_room.get_item_metadata(_room.selected))))
		_row.add_child(_room)
		if _pType == "prop":
			var _attach := OptionButton.new()
			_attach.custom_minimum_size = Vector2(90, 0)
			_attach.tooltip_text = "附加NPC（精确定位在布置窗口右侧）"
			FillGroupAttachOption(_attach)
			SelectGroupOption(_attach, str(element.get("npc", "")))
			_attach.item_selected.connect(func(_i: int) -> void:
				SetGroupElementAttach(index, str(_attach.get_item_metadata(_attach.selected)))
				MarkGroupsDirty())
			_row.add_child(_attach)
	elif _pType == "npc":
		var _aiOpt := OptionButton.new()
		_aiOpt.custom_minimum_size = Vector2(88, 0)
		_aiOpt.tooltip_text = "AI 树覆盖"
		FillGroupAiOption(_aiOpt)
		SelectGroupOption(_aiOpt, str(element.get("ai", "")))
		_aiOpt.item_selected.connect(func(_i: int) -> void:
			SetGroupElementAi(index, str(_aiOpt.get_item_metadata(_aiOpt.selected))))
		_row.add_child(_aiOpt)
	elif _pType == "monster":
		var _lv := TinySpin("Lv")
		_lv.set_value_no_signal(float(maxi(1, int(element.get("level", 1)))))
		_row.add_child(_lv)
		_lv.value_changed.connect(func(v: float) -> void:
			element["level"] = maxi(1, int(v))
			MarkGroupsDirty())
	var _del := Button.new()
	_del.text = "×"
	_del.pressed.connect(func() -> void: RemoveGroupElement(index))
	_row.add_child(_del)
	_row.set_meta("elementIndex", index)
	return _row


## 生成占地说明文字 , 尺寸由成员自动计算 , 与生成器使用同一规则 ,
## 落位随机, 整组必现的语义直接写进文案. 
func RefreshGroupBox() -> void:
	# 当前正在编辑的组定义.
	var _def := GroupDef(editingGroupId)
	if groupCapacity == null:
		return
	if _def.is_empty():
		groupCapacity.text = ""
		return
	# 按成员自动算出的组盒子尺寸.
	var _box := GEN.GroupBoxSize(_def, groupShapes)
	if bool(_def.get("fixedLayout", false)):
		var _b := GEN.GROUP_LAYOUT.LayoutBounds(_def, groupShapes)
		var _r: Rect2i = _b["rect"]
		groupCapacity.text = "独立布置：外接边界 %d×%d（X[%d ~ %d]，Y[%d ~ %d]）· 部件 %d 个 · 组内位置全固定" % [
			_r.size.x, _r.size.y, _r.position.x, _r.end.x - 1, _r.position.y, _r.end.y - 1, int(_b["count"])]
		groupCapacity.text += "\n落图方式：%s。" % ("固定地图坐标（外接框左上角 X/Y）" if bool(_def.get("fixed", false)) else "随机地图找合适空地整组落位")
		return
	groupCapacity.text = "成员 %d · 占地 %d×%d（随成员自动；定位成员按组框内局部坐标落位，其余盒内随机）" % [
		GroupElementsArray().size(), _box.x, _box.y]
	# 该组是否为精英队.
	var _elite := bool(_def.get("eliteTeam", false))
	if not _elite:
		# 遍历怪物成员检查队伍类型是否为精英.
		for _raw in GroupMonsterElements(_def):
			if str((_raw["element"] as Dictionary).get("teamKind", "")) == "elite":
				_elite = true
				break
	if _elite:
		# 该精英队的数据行.
		var _row := EliteRow(str(_def.get("eliteId", "")))
		if _row.is_empty():
			groupCapacity.text += "\n精英：未选择（先在数据编辑器「精英」页建队，再回来选）"
		else:
			# 精英队显示名.
			var _teamName := str(_row.get("name", _row.get("tag", "")))
			# 队长角色 tag.
			var _leaderTag := str(_row.get("leader", "")).strip_edges()
			# 队长角色显示名.
			var _leaderName := str(HeroRow(_leaderTag).get("name", _leaderTag))
			# 队员角色显示名数组.
			var _memberNames: Array = []
			if _row.get("members") is Array:
				# 遍历精英行的队员 tag.
				for _rawTag in (_row.get("members") as Array):
					# 当前队员角色 tag.
					var _tag := str(_rawTag).strip_edges()
					if not _tag.is_empty() and _tag != _leaderTag:
						_memberNames.append(str(HeroRow(_tag).get("name", _tag)))
			# 交战模式的说明文本.
			var _engageText := "主动（玩家或野怪，取近）" \
				if str(_row.get("engageMode", "passive")) == "active" else "被动（只打野怪/敌队）"
			# 精英队刷新天数.
			var _respawn := maxi(0, int(_row.get("respawnDays", 0)))
			# 刷新天数的说明文本.
			var _respawnText := "跟随模板默认" if _respawn <= 0 else "%d 天" % _respawn
			groupCapacity.text += "\n精英：%s（队长 %s；队员 %s）" % [
				_teamName, _leaderName,
				"无" if _memberNames.is_empty() else " / ".join(PackedStringArray(_memberNames))]
			groupCapacity.text += "\n出战：%d~%d 人 · 交战：%s · 刷新：%s" % [
				int(_def.get("battleCountMin", 1)),
				int(_def.get("battleCountMax", int(_def.get("battleCountMin", 1)))),
				_engageText, _respawnText]
	# 非精英组改用普通野怪组说明.
	else:
		groupCapacity.text += "\n本场怪物出战：%d~%d（生成时随机抽取，队长保留）" % [
			int(_def.get("battleCountMin", 1)),
			int(_def.get("battleCountMax", int(_def.get("battleCountMin", 1))))]
		groupCapacity.text += "\n队伍：普通野怪组"
	# 村庄规则提示(2026--11--24) -- 至少3 栋主建筑==村庄, 盒内不刷野怪, 怪物成员不落; <3 栋的野外组可带附加怪. 
	groupCapacity.text += "\n≥3 栋主建筑 = 村庄，盒内不刷野怪，怪物成员不刷；3 栋以下的野外组可带附加怪。"
	if GEN.GroupIsSettlement(_def):
		# 组内怪物成员数量统计.
		var _monsterMembers := 0
		# 遍历元素统计建筑或怪物数量.
		for _raw in GroupElementsArray():
			if _raw is Dictionary and str((_raw as Dictionary).get("kind", "building")) == "monster":
				_monsterMembers += 1
		if _monsterMembers > 0:
			groupCapacity.text += "\n注意：当前是村庄，%d 个怪物成员不会刷。" % _monsterMembers


# 返回当前编辑组可写的 elements 数组.
func GroupElementsArray() -> Array:
	# 组定义里的 elements 原始值.
	var _elements: Variant = GroupDef(editingGroupId).get("elements", [])
	return _elements if _elements is Array else []


# 修改指定成员的种类并清理无关字段.
func SetGroupElementKind(index: int, kind: String) -> void:
	# 当前编辑组的元素数组.
	var _elements := GroupElementsArray()
	if index < 0 or index >= _elements.size():
		return
	# 精英组的成员由精英数据决定, 不允许在这里手动加普通怪/改种类. 
	if kind == "monster" and groupEliteCheck != null and groupEliteCheck.button_pressed:
		statusLabel.text = "精英组成员由「精英」数据决定；要加普通怪请新建普通组。"
		return
	# 要修改的元素字典.
	var _element: Dictionary = _elements[index]
	_element["kind"] = kind
	# 键随种类换 -- 建筑用 variant(npc 键 == 附加NPC), NPC 用 npc, 怪物用 enemy, level; 换种类时清掉旧键. 
	# 建筑--NPC/怪 不把旧附加NPC顺成对象 -- 对象重置为"任意". 
	if kind == "npc":
		_element.erase("variant")
		_element.erase("enemy")
		_element.erase("level")
		_element.erase("sceneId")
		_element.erase("npcX")
		_element.erase("npcY")
		_element["npc"] = ""
	elif kind == "monster":
		# 怪物成员清掉建筑/NPC/场景与定位字段, 保留敌人和等级.
		_element.erase("variant")
		_element.erase("npc")
		_element.erase("ai")
		_element.erase("dialogue")
		_element.erase("sceneId")
		_element.erase("npcX")
		_element.erase("npcY")
		_element["enemy"] = ""
		_element["level"] = maxi(1, int(_element.get("level", 1)))
	# 建筑成员清掉 NPC/AI/对话/敌人/等级并保留对象键.
	else:
		_element.erase("npc")
		_element.erase("ai")
		_element.erase("dialogue")
		_element.erase("enemy")
		_element.erase("level")
		_element["variant"] = str(_element.get("variant", ""))
	# 建筑--NPC--怪 占地不同, 盒子大小跟着重算(行重建里已含盒子刷新). 
	RefreshGroupElementRows()


# 修改指定成员选中对象的字段值.
func SetGroupElementValue(index: int, value: String) -> void:
	# 当前编辑组的元素数组.
	var _elements := GroupElementsArray()
	if index < 0 or index >= _elements.size():
		return
	# 要修改的元素字典.
	var _element: Dictionary = _elements[index]
	# 该元素当前的种类 id.
	var _kind := str(_element.get("kind", ""))
	if _kind == "npc":
		_element["npc"] = value
	elif _kind == "monster":
		_element["enemy"] = value
	else:
		_element["variant"] = value


# 删除指定下标的组成员并刷新界面.
func RemoveGroupElement(index: int) -> void:
	# 当前编辑组的元素数组.
	var _elements := GroupElementsArray()
	if index < 0 or index >= _elements.size():
		return
	_elements.remove_at(index)
	RefreshGroupElementRows()
	RefreshGroupSelect()


## 组元素一行 == 种类(建筑/NPC/怪物),  对象 ,  (建筑行)附加NPC ,  定位(组框内局部坐标),  删除. 
## 不勾定位 == 生成时在组框内随机掷格; 勾了 == 按局部坐标刚性落位(随组走). 
func AddGroupElementRow(element: Dictionary, index: int) -> Control:
	if bool(GroupDef(editingGroupId).get("fixedLayout", false)) or HasLayoutOnlyFields(element):
		return AddLayoutElementRow(element, index)
	# 行容器用 VBox -- 建筑行可能有第二行(附加NPC的定位开关). 
	var _row := VBoxContainer.new()
	_row.add_theme_constant_override("separation", 2)
	groupElementList.add_child(_row)
	# 元素行主横向容器.
	var _main := HBoxContainer.new()
	_main.add_theme_constant_override("separation", 3)
	_row.add_child(_main)
	# 成员种类下拉框.
	var _kind := OptionButton.new()
	_kind.add_item("建筑", 0)
	_kind.set_item_metadata(0, "building")
	_kind.add_item("NPC", 1)
	_kind.set_item_metadata(1, "npc")
	_kind.add_item("怪物", 2)
	_kind.set_item_metadata(2, "monster")
	_main.add_child(_kind)
	# 成员对象下拉框.
	var _value := OptionButton.new()
	_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main.add_child(_value)
	# 建筑行才有附加NPC与房间; NPC 行才有 AI 与事件; 怪物行只有敌人与等级. 
	var _wantedKind := str(element.get("kind", "building"))
	# 建筑成员的附加 NPC 下拉框.
	var _attach: OptionButton = null
	# 建筑成员的进入房间下拉框.
	var _room: OptionButton = null
	# NPC 成员的 AI 树下拉框.
	var _aiOption: OptionButton = null
	# NPC 成员的事件对话下拉框.
	var _dlgOption: OptionButton = null
	if _wantedKind == "monster":
		# 怪物成员的等级输入框.
		var _levelSpin := SpinBox.new()
		_levelSpin.prefix = "Lv"
		_levelSpin.min_value = 1
		_levelSpin.max_value = 65535
		_levelSpin.custom_minimum_size = Vector2(64, 0)
		# 回填等级并挂到行上, 修改时写回成员并标记改动.
		_levelSpin.set_value_no_signal(float(maxi(1, int(element.get("level", 1)))))
		_main.add_child(_levelSpin)
		_levelSpin.value_changed.connect(func(v: float) -> void:
			element["level"] = maxi(1, int(v))
			MarkGroupsDirty())
		# 组怪行的刷新频率(天) -- 0 == 跟随模板默认; 0 时抹键, JSON 不留冗余. 
		var _respawnSpin := RespawnSpin(maxi(0, int(element.get("respawnDays", 0))))
		_main.add_child(_respawnSpin)
		_respawnSpin.value_changed.connect(func(v: float) -> void:
			if int(v) > 0:
				element["respawnDays"] = int(v)
			else:
				element.erase("respawnDays")
			MarkGroupsDirty())
	# 怪物行的刷新天数写回规则 -- 大于零才保留键, 否则抹掉.
	if _wantedKind == "building":
		_attach = OptionButton.new()
		_attach.tooltip_text = "附加NPC：不定位贴建筑刷，定位后按组框内固定位置刷"
		_main.add_child(_attach)
		FillGroupAttachOption(_attach)
		SelectGroupOption(_attach, str(element.get("npc", "")))
		# 建筑行的进入房间下拉, 列出房间场景并选回原值.
		_room = OptionButton.new()
		_room.tooltip_text = "进入的房间：不选读建筑数据，选了覆盖"
		_main.add_child(_room)
		FillGroupRoomOption(_room)
		SelectGroupOption(_room, str(element.get("sceneId", "")))
	elif _wantedKind == "npc":
		_aiOption = OptionButton.new()
		_aiOption.tooltip_text = "AI 树：不选读角色数据，选了覆盖"
		# NPC 行的 AI 树与事件对话下拉, 不选时沿用角色数据.
		_main.add_child(_aiOption)
		FillGroupAiOption(_aiOption)
		SelectGroupOption(_aiOption, str(element.get("ai", "")))
		_dlgOption = OptionButton.new()
		_dlgOption.tooltip_text = "事件（对话表 id）：不选读角色数据，选了覆盖"
		_main.add_child(_dlgOption)
		FillGroupDialogueOption(_dlgOption)
		SelectGroupOption(_dlgOption, str(element.get("dialogue", "")))
	# 成员级定位 -- 勾上 == 组框内局部坐标(x/y), 生成时随组刚性落位; 不勾 == 盒内随机. 
	var _hasLocal := element.has("x") and element.has("y")
	# 成员级定位勾选框.
	var _fix := CheckBox.new()
	_fix.text = "定位"
	_fix.tooltip_text = "组框内局部坐标（0 基）；不勾 = 生成时盒内随机"
	_main.add_child(_fix)
	# 成员级局部 X 坐标输入框.
	var _fixX := TinySpin("X")
	# 成员级局部 Y 坐标输入框.
	var _fixY := TinySpin("Y")
	_fixX.visible = _hasLocal
	_fixY.visible = _hasLocal
	_main.add_child(_fixX)
	_main.add_child(_fixY)
	_fix.set_pressed_no_signal(_hasLocal)
	_fixX.set_value_no_signal(float(maxi(0, int(element.get("x", 0)))))
	_fixY.set_value_no_signal(float(maxi(0, int(element.get("y", 0)))))
	# 定位开关切换 -- 勾上时把 x/y 写入成员并显示坐标框.
	_fix.toggled.connect(func(pressed: bool) -> void:
		if pressed:
			element["x"] = int(_fixX.value)
			element["y"] = int(_fixY.value)
			_fixX.visible = true
			_fixY.visible = true
		# 取消定位时抹掉 x/y 并隐藏坐标框.
		else:
			element.erase("x")
			element.erase("y")
			_fixX.visible = false
			_fixY.visible = false)
	# 坐标框变化时仅在已勾选定位时写回成员的 x 和 y.
	_fixX.value_changed.connect(func(_v: float) -> void:
		if bool(_fix.button_pressed):
			element["x"] = int(_fixX.value))
	_fixY.value_changed.connect(func(_v: float) -> void:
		if bool(_fix.button_pressed):
			element["y"] = int(_fixY.value))
	# 删除该成员的按钮.
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void: RemoveGroupElement(index))
	_main.add_child(_remove)
	# 建筑第二行 -- 附加NPC的定位(组框内局部坐标). 没定位 == 贴建筑刷; 定位 == 固定位置刷. 
	if _wantedKind == "building":
		# 建筑附加 NPC 定位子行容器.
		var _sub := HBoxContainer.new()
		_sub.add_theme_constant_override("separation", 3)
		_row.add_child(_sub)
		_sub.add_child(TinyLabel("└附加"))
		# 附加 NPC 定位勾选框.
		var _subFix := CheckBox.new()
		_subFix.text = "定位"
		_subFix.tooltip_text = "附加NPC组框内局部坐标；不勾 = 贴建筑刷"
		_sub.add_child(_subFix)
		# 附加 NPC 局部 X 坐标输入框.
		var _subX := TinySpin("X")
		# 附加 NPC 局部 Y 坐标输入框.
		var _subY := TinySpin("Y")
		_sub.add_child(_subX)
		_sub.add_child(_subY)
		# 该建筑是否已选附加 NPC.
		var _hasAttach := not str(element.get("npc", "")).is_empty()
		# 附加 NPC 是否已设局部坐标.
		var _hasNpcLocal := element.has("npcX") and element.has("npcY")
		_sub.visible = _hasAttach
		_subFix.set_pressed_no_signal(_hasNpcLocal)
		_subX.visible = _hasNpcLocal
		_subY.visible = _hasNpcLocal
		_subX.set_value_no_signal(float(maxi(0, int(element.get("npcX", 0)))))
		_subY.set_value_no_signal(float(maxi(0, int(element.get("npcY", 0)))))
		# 附加 NPC 定位开关 -- 勾上时写入局部坐标并显示输入框.
		_subFix.toggled.connect(func(pressed: bool) -> void:
			if pressed:
				element["npcX"] = int(_subX.value)
				element["npcY"] = int(_subY.value)
				_subX.visible = true
				_subY.visible = true
			# 取消定位时抹掉附加坐标并隐藏输入框.
			else:
				element.erase("npcX")
				element.erase("npcY")
				_subX.visible = false
				_subY.visible = false
			MarkGroupsDirty())
		# 附加坐标变化时仅在已定位状态下写回成员并标记改动.
		_subX.value_changed.connect(func(_v: float) -> void:
			if bool(_subFix.button_pressed):
				element["npcX"] = int(_subX.value)
				MarkGroupsDirty())
		_subY.value_changed.connect(func(_v: float) -> void:
			if bool(_subFix.button_pressed):
				element["npcY"] = int(_subY.value)
				MarkGroupsDirty())
		_attach.item_selected.connect(func(_i: int) -> void:
			# 当前选中的附加 NPC id.
			var _npcId := str(_attach.get_item_metadata(_attach.selected))
			SetGroupElementAttach(index, _npcId)
			# 取消附加 -- 定位字段一并抹掉, 子行收起. 
			_sub.visible = not _npcId.is_empty()
			if _npcId.is_empty():
				element.erase("npcX")
				element.erase("npcY")
				_subFix.set_pressed_no_signal(false)
				_subX.visible = false
				_subY.visible = false
			MarkGroupsDirty())
	# 绑定房间/AI/对话下拉的选中回调, 分别写回对应字段.
	if _room != null:
		_room.item_selected.connect(func(_i: int) -> void:
			SetGroupElementScene(index, str(_room.get_item_metadata(_room.selected))))
	if _aiOption != null:
		_aiOption.item_selected.connect(func(_i: int) -> void:
			SetGroupElementAi(index, str(_aiOption.get_item_metadata(_aiOption.selected))))
	if _dlgOption != null:
		_dlgOption.item_selected.connect(func(_i: int) -> void:
			SetGroupElementDialogue(index, str(_dlgOption.get_item_metadata(_dlgOption.selected))))
	# 记录元素下标并绑定种类/对象下拉回调.
	_row.set_meta("elementIndex", index)
	_kind.item_selected.connect(func(_i: int) -> void:
		SetGroupElementKind(index, str(_kind.get_item_metadata(_kind.selected))))
	_value.item_selected.connect(func(_i: int) -> void:
		SetGroupElementValue(index, str(_value.get_item_metadata(_value.selected))))
	# 回填 -- 先选种类, 再按种类填对象下拉, 选回原值. 
	SelectGroupOption(_kind, _wantedKind)
	FillGroupValueOption(_value, _wantedKind)
	# 回填对象下拉时要选中的键.
	var _valueKey := str(element.get("npc", ""))
	if _wantedKind == "monster":
		_valueKey = str(element.get("enemy", ""))
	elif _wantedKind != "npc":
		_valueKey = str(element.get("variant", ""))
	SelectGroupOption(_value, _valueKey)
	return _row


## 组元素的对象下拉 -- 首项"任意"== 对象为 null(只定种类, 生成时同表随机挑一个). 
## 建筑档 == 场景景物全表(树/建筑/摆件都能进组); NPC 档 == NPC 表; 怪物档 == 敌人表. 
func FillGroupValueOption(option: OptionButton, kind: String) -> void:
	option.clear()
	# 首项任意选项的下标.
	var _any := option.item_count
	option.add_item("（任意·生成时随机挑）", _any)
	option.set_item_metadata(_any, "")
	if kind == "npc":
		# 遍历 NPC 表添加 NPC 选项.
		for _raw in GEN.LoadNpcs():
			if not (_raw is Dictionary):
				continue
			# 当前 NPC 数据行.
			var _npc: Dictionary = _raw
			# 该 NPC 选项的下标.
			var _index := option.item_count
			var _npcKey := ConstDefine.IdText(_npc.get("id", ""))
			option.add_item(str(_npc.get("name", _npcKey)), _index)
			option.set_item_metadata(_index, _npcKey)
	elif kind == "monster":
		# 遍历敌人队伍表添加怪物选项.
		for _raw in EnemyList():
			# 当前敌人队伍数据行.
			var _enemy: Dictionary = _raw
			# 该敌人选项的下标.
			var _index := option.item_count
			option.add_item("%s（%s）" % [str(_enemy.get("name", "")), str(_enemy.get("id", ""))], _index)
			option.set_item_metadata(_index, str(_enemy.get("id", "")))
	else:
		# 遍历场景物件定义添加建筑选项.
		for _def in ADVENTURE_MODEL_DEFINE.PROPS:
			if not (_def is Dictionary):
				continue
			# 该场景物件选项的下标.
			var _index := option.item_count
			option.add_item("%s（%s）" % [str(_def.get("name", "")), str(_def.get("key", ""))], _index)
			option.set_item_metadata(_index, str(_def.get("key", "")))


## 建筑行的附加NPC下拉 -- 首项(无)== 不附加; 其余是 NPC 表. 
func FillGroupAttachOption(option: OptionButton) -> void:
	option.clear()
	# 首项无附加选项的下标.
	var _none := option.item_count
	option.add_item("（无附加）", _none)
	option.set_item_metadata(_none, "")
	# 遍历 NPC 表添加附加选项.
	for _raw in GEN.LoadNpcs():
		if not (_raw is Dictionary):
			continue
		# 当前 NPC 数据行.
		var _npc: Dictionary = _raw
		# 该 NPC 选项的下标.
		var _index := option.item_count
		var _npcKey := ConstDefine.IdText(_npc.get("id", ""))
		option.add_item(str(_npc.get("name", _npcKey)), _index)
		option.set_item_metadata(_index, _npcKey)


# 设置建筑成员的附加 NPC, 空值则抹掉键.
func SetGroupElementAttach(index: int, npcId: String) -> void:
	# 当前编辑组的元素数组.
	var _elements := GroupElementsArray()
	if index < 0 or index >= _elements.size():
		return
	# 要修改的元素字典.
	var _element: Dictionary = _elements[index]
	if str(_element.get("kind", "")) != "building":
		return
	# 建筑元素的 npc 字段就是附加NPC -- 空 == 不附加(键也抹掉, 数据干净). 
	if npcId.is_empty():
		_element.erase("npc")
	else:
		_element["npc"] = npcId
	RefreshGroupBox()


## NPC 行 AI -- 空 == 读角色数据(键抹掉); 选了 == 覆盖(生成时抄到物件上). 
func SetGroupElementAi(index: int, aiId: String) -> void:
	# 当前编辑组的元素数组.
	var _elements := GroupElementsArray()
	if index < 0 or index >= _elements.size():
		return
	# 要修改的元素字典.
	var _element: Dictionary = _elements[index]
	if str(_element.get("kind", "")) != "npc":
		return
	if aiId.is_empty():
		_element.erase("ai")
	else:
		_element["ai"] = aiId


## NPC 行事件(对话) -- 空 == 读角色数据(键抹掉); 选了 == 覆盖. 
func SetGroupElementDialogue(index: int, dialogueId: String) -> void:
	# 当前编辑组的元素数组.
	var _elements := GroupElementsArray()
	if index < 0 or index >= _elements.size():
		return
	# 要修改的元素字典.
	var _element: Dictionary = _elements[index]
	if str(_element.get("kind", "")) != "npc":
		return
	if dialogueId.is_empty():
		_element.erase("dialogue")
	else:
		_element["dialogue"] = dialogueId


## 建筑行进入房间 -- 空 == 读建筑数据(键抹掉); 选了 == 覆盖. 
func SetGroupElementScene(index: int, sceneId: String) -> void:
	# 当前编辑组的元素数组.
	var _elements := GroupElementsArray()
	if index < 0 or index >= _elements.size():
		return
	# 要修改的元素字典.
	var _element: Dictionary = _elements[index]
	if str(_element.get("kind", "")) == "npc":
		return
	if sceneId.is_empty():
		_element.erase("sceneId")
	else:
		_element["sceneId"] = sceneId


## NPC 行 AI 下拉 -- 首项(读角色数据)== 不附加; 其余扫 AI 树目录(AI 编辑器同一份数据). 
func FillGroupAiOption(option: OptionButton) -> void:
	option.clear()
	# 首项读角色数据选项的下标.
	var _inherit := option.item_count
	option.add_item("（读角色数据）", _inherit)
	option.set_item_metadata(_inherit, "")
	# 打开的 AI 树配置目录句柄.
	var _dir := DirAccess.open("res://Assets/Config/ai")
	if _dir == null:
		return
	# 遍历 AI 目录下的文件名.
	for _file in _dir.get_files():
		if _file.get_extension().to_lower() != "json":
			continue
		# 该 AI 选项的下标.
		var _index := option.item_count
		option.add_item(_file.get_basename(), _index)
		option.set_item_metadata(_index, _file.get_basename())


## NPC 行事件下拉 -- 首项(读角色数据)== 不附加; 其余是对话表文件 id. 
func FillGroupDialogueOption(option: OptionButton) -> void:
	option.clear()
	# 首项读角色数据选项的下标.
	var _inherit := option.item_count
	option.add_item("（读角色数据）", _inherit)
	option.set_item_metadata(_inherit, "")
	# 打开的对话表目录句柄.
	var _dir := DirAccess.open(DIALOGUE_DIR)
	if _dir == null:
		return
	# 遍历对话目录下的文件名.
	for _file in _dir.get_files():
		if _file.get_extension().to_lower() != "json":
			continue
		# 该对话选项的下标.
		var _index := option.item_count
		option.add_item(_file.get_basename(), _index)
		option.set_item_metadata(_index, _file.get_basename())


## 建筑行房间下拉 -- 首项(读建筑数据)== 不附加; 其余是 Room 目录下的房间场景(全路径 id). 
func FillGroupRoomOption(option: OptionButton) -> void:
	option.clear()
	# 首项读建筑数据选项的下标.
	var _inherit := option.item_count
	option.add_item("（读建筑数据）", _inherit)
	option.set_item_metadata(_inherit, "")
	# 打开的房间目录句柄.
	var _dir := DirAccess.open(ROOM_DIR)
	if _dir == null:
		return
	# 遍历房间目录下的文件名.
	for _file in _dir.get_files():
		if _file.get_extension().to_lower() != "tscn":
			continue
		# 该房间选项的下标.
		var _index := option.item_count
		option.add_item(_file.get_basename(), _index)
		option.set_item_metadata(_index, ROOM_DIR.path_join(_file))


# 按 metadata 值选中下拉项.
func SelectGroupOption(option: OptionButton, wanted: String) -> void:
	# 遍历选项下标查找匹配 metadata.
	for _i in range(option.item_count):
		if str(option.get_item_metadata(_i)) == wanted:
			option.select(_i)
			return


# ---------------------------------------------------------------- 小工具

## 折叠开关 -- 展开显示"减号", 收起显示"加号"; 点一下切一次, 不写盘. 
func WireCollapse(toggle: Button, body: Control, expanded: bool = true) -> void:
	body.visible = expanded
	toggle.text = "−" if expanded else "+"
	toggle.pressed.connect(func() -> void:
		# 切换后的展开状态.
		var _show := not body.visible
		body.visible = _show
		toggle.text = "−" if _show else "+")


## 平铺节点组的折叠 -- 面板里不少模块是 Scroll/Box 的直属子节点, 没有共同容器. 
## 这里按节点数组一起显隐, 标题行留在数组外, 所以收起后还能点回来. 
func WireCollapseGroup(toggle: Button, nodes: Array) -> void:
	toggle.set_meta("expanded", true)
	toggle.text = "−"
	toggle.pressed.connect(func() -> void:
		# 切换后的展开状态.
		var _expanded := not bool(toggle.get_meta("expanded", true))
		toggle.set_meta("expanded", _expanded)
		if _expanded:
			# 取收起前保存的节点显隐状态.
			var _saved: Dictionary = toggle.get_meta("saved", {})
			# 遍历节点恢复收起前显隐.
			for _raw in nodes:
				if _raw is CanvasItem and is_instance_valid(_raw):
					# 当前节点实例 id.
					var _id := (_raw as CanvasItem).get_instance_id()
					(_raw as CanvasItem).visible = bool(_saved.get(_id, true))
			toggle.set_meta("saved", {})
		else:
			# 记录收起前各节点的显隐状态.
			var _saved := {}
			# 遍历节点记录显隐并隐藏.
			for _raw in nodes:
				if _raw is CanvasItem and is_instance_valid(_raw):
					# 当前节点按 CanvasItem 处理.
					var _item := _raw as CanvasItem
					_saved[_item.get_instance_id()] = _item.visible
					_item.visible = false
			toggle.set_meta("saved", _saved)
		toggle.text = "−" if _expanded else "+")


# 创建带内边距与纵向容器的卡片面板.
func NewCard() -> PanelContainer:
	# 新建的卡片面板容器.
	var _panel := PanelContainer.new()
	# 卡片内边距容器.
	var _margin := MarginContainer.new()
	_margin.add_theme_constant_override("margin_left", 6)
	_margin.add_theme_constant_override("margin_top", 4)
	_margin.add_theme_constant_override("margin_right", 6)
	_margin.add_theme_constant_override("margin_bottom", 4)
	_panel.add_child(_margin)
	# 卡片内部纵向容器.
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 4)
	_margin.add_child(_box)
	_panel.set_meta("box", _box)
	return _panel


# 创建带标签的数字输入框并挂到父容器.
func SpinWithLabel(parent: HBoxContainer, caption: String, value: int,
		minV: int, maxV: int, step: int) -> SpinBox:
	parent.add_child(TinyLabel(caption))
	# 新建的数字输入框.
	var _spin := SpinBox.new()
	_spin.min_value = minV
	_spin.max_value = maxV
	_spin.step = step
	_spin.value = value
	_spin.custom_minimum_size = Vector2(56, 0)
	parent.add_child(_spin)
	return _spin


# 创建只显示文本的小标签.
func TinyLabel(text: String) -> Label:
	# 新建的文本标签.
	var _label := Label.new()
	_label.text = text
	return _label


## 行内小数字框(成员局部坐标 X/Y 用) -- 0..63, 和生成器盒子撑大上限(64)对齐. 
func TinySpin(prefixText: String) -> SpinBox:
	# 新建的行内小数字框.
	var _spin := SpinBox.new()
	_spin.prefix = prefixText
	_spin.min_value = 0
	_spin.max_value = 63
	_spin.custom_minimum_size = Vector2(64, 0)
	return _spin


# 安全读取 LineEdit 文本, 非 LineEdit 返回空串.
func LineText(node) -> String:
	return str((node as LineEdit).text) if node is LineEdit else ""


# 安全读取 SpinBox 数值, 非 SpinBox 返回 0.
func SpinValue(node) -> float:
	return float((node as SpinBox).value) if node is SpinBox else 0.0


# 按 metadata id 选中下拉项.
func SelectOptionMeta(option: OptionButton, id: String) -> void:
	# 遍历选项下标查找匹配 id.
	for _i in range(option.item_count):
		if str(option.get_item_metadata(_i)) == id:
			option.select(_i)
			return


# 按显示文本选中下拉项.
func SelectText(option: OptionButton, text: String) -> void:
	# 遍历选项下标查找匹配文本.
	for _i in range(option.item_count):
		if option.get_item_text(_i) == text:
			option.select(_i)
			return


# 扫描对话目录并返回全部 JSON 文件名列表.
func DialogueTags() -> Array:
	# 收集到的对话文件名数组.
	var _tags: Array = []
	# 打开的对话目录句柄.
	var _dir := DirAccess.open(DIALOGUE_DIR)
	if _dir == null:
		return _tags
	# 遍历目录下的文件名.
	for _file in _dir.get_files():
		if _file.get_extension().to_lower() == "json":
			_tags.append(_file.get_basename())
	_tags.sort()
	return _tags


