@tool
extends MarginContainer

## 随机冒险地图停靠面板：参数 -> 生成 -> 俯视预览 -> 保存 JSON。
## 生成逻辑全在 modules/adventure/map_generator.gd，本面板只读参数和写盘。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const SAVE_DIR := "res://Assets/Resources/MapData"
const INDEX_PATH := ConstDefine.MAP_INDEX_PATH
## 固定这一个文件名：每次保存都覆盖它，不堆一堆 map_xxx.json。
const WORLD_MAP_PATH := "res://Assets/Resources/MapData/world.json"
const DIALOGUE_DIR := "res://Assets/Config/data/dialogues"
const ROOM_DIR := "res://Assets/Resources/Scene/Room"
## 编辑器生成每帧最多跑这么久；越小越不卡，但总生成时间会拉长。
const GEN_SLICE_US := 14000
## 生成器产出、运行时一个都不读的大块数据；保存模板时剔除，world.json 从几 MB 降到几十 KB。
## dig_cells 目前由运行时按参数生成，列在这里做防御：将来若被写进 _map 也不会落进模板。
const GENERATED_ONLY_KEYS := ["tiles", "objects", "starts", "zones", "counts", "digCells"]

## 世界事件：天灾时刻、天气集合、游戏事件，全都随地图 JSON 一起存。
const DISASTER_KINDS := [
	{"id": "quake", "name": "地震"},
	{"id": "volcano", "name": "火山"},
	{"id": "typhoon", "name": "台风"},
]
## 雷击不是独立天灾：只有下雨并且那档雨带闪电时才可能劈下来。
## 所以随机天气列表里没有"雷击/闪电"这一项，它的触发几率在 RainBlock 的雷击条上。
const RAIN_IDS := ["lightRain", "moderateRain", "heavyRain"]
const WEATHER_IDS := ["lightRain", "moderateRain", "heavyRain",
	"lightWind", "moderateWind", "cloud", "fog", "snow"]
const WEATHER_NAMES := ["小雨", "中雨", "大雨", "微风", "中风", "云", "雾", "雪"]
const CONDITION_KINDS := [
	{"id": "none", "name": "无条件"},
	{"id": "reachCell", "name": "到达指定格"},
	{"id": "defeat", "name": "击败指定敌人"},
	{"id": "holdItem", "name": "持有物品"},
]
## 怪物生成三档：random=全部按公式摇，partial=清单必出+其余摇，fixed=只出清单。
## 这三档只管怪；地形/建筑/资源/宝箱的生成逻辑不跟着变。
const CONTENT_MODES := [
	{"id": "random", "name": "随机（全部按公式摇）"},
	{"id": "partial", "name": "部分随机（清单必出+其余摇）"},
	{"id": "fixed", "name": "固定（只出清单）"},
]
## 编辑器里不依赖 DataService（那是游戏 Kernel 的服务），敌人表直接读这个文件。
const ENEMIES_PATH := "res://Assets/Config/data/enemies.json"
const ELITES_PATH := "res://Assets/Config/data/elites.json"
const HEROES_PATH := "res://Assets/Config/data/heroes.json"
## 组编辑器里的精英选择器：与数据编辑器同一款可筛选下拉。
const ELITE_PICKER := preload("res://Addons/DataEditor/QuestTargetPicker.gd")
const BUILDINGS_PATH := "res://Assets/Config/data/buildings.json"
const CHESTS_PATH := "res://Assets/Config/data/chests.json"
const ITEMS_PATH := "res://Assets/Config/data/items.json"
const DIG_TYPES_PATH := "res://Assets/Config/data/digTypes.json"
## 交互参数的场景/事件模式：写盘用稳定 id，面板显示用 name。
const SCENE_MODES := [
	{"id": "fixed", "name": "固定场景"},
	{"id": "random", "name": "随机场景"},
]
const EVENT_BOX_MODES := [
	{"id": "random", "name": "随机生成"},
	{"id": "fixed", "name": "固定布置（位置随机）"},
]

@onready var sizeXOption: OptionButton = %SizeXOption
@onready var sizeYOption: OptionButton = %SizeYOption
@onready var sizeLock: CheckBox = %SizeLock
var sizeXValue := 32
var sizeYValue := 32
var syncingSize := false
@onready var playersOption: OptionButton = %PlayersOption
@onready var zoneLandSpin: SpinBox = %ZoneLandSpin
@onready var zoneCountLabel: Label = %ZoneCountLabel
@onready var ridgeMergeSpin: SpinBox = %RidgeMergeSpin
## 矿洞两个参数：每区座数（不乘区缩放）与锚点最小间距。写盘键是 mine_per_zone / mine_spacing。
@onready var minePerZoneSpin: SpinBox = %MinePerZoneSpin
@onready var mineSpacingSpin: SpinBox = %MineSpacingSpin
@onready var seedSpin: SpinBox = %SeedSpin
@onready var randomSeedButton: Button = %RandomSeedButton
@onready var waterSlider: HSlider = %WaterSlider
@onready var rockSlider: HSlider = %RockSlider
@onready var forestSlider: HSlider = %ForestSlider
@onready var seaSlider: HSlider = %SeaSlider
@onready var waterValue: Label = %WaterValue
@onready var rockValue: Label = %RockValue
@onready var forestValue: Label = %ForestValue
@onready var seaValue: Label = %SeaValue
@onready var dayMinutesSpin: SpinBox = %DaySpin
@onready var nightMinutesSpin: SpinBox = %NightSpin
@onready var heroSpeedSpin: SpinBox = %HeroSpeedSpin
@onready var revealRadiusSpin: SpinBox = %RevealRadiusSpin
@onready var revealStepSpin: SpinBox = %RevealStepSpin
@onready var windLightSpin: SpinBox = %WindLightSpin
@onready var windModerateSpin: SpinBox = %WindModerateSpin
@onready var saveButton: Button = %SaveButton
@onready var statusLabel: Label = %StatusLabel
## 按钮下方的操作反馈：生成进度、保存的图名/尺寸/成败。
@onready var actionStatus: Label = %ActionStatus
@onready var saveNameEdit: LineEdit = %SaveNameEdit
@onready var saveNameRandom: Button = %SaveNameRandom
@onready var infoLabel: Label = %InfoLabel
@onready var preview: RandomMapPreview = %MapPreview
@onready var quakeCheck: CheckBox = %QuakeCheck
@onready var volcanoCheck: CheckBox = %VolcanoCheck
@onready var typhoonCheck: CheckBox = %TyphoonCheck
@onready var debugPanelCheck: CheckBox = %DebugPanelCheck
@onready var timelineList: VBoxContainer = %TimelineList
@onready var weatherList: VBoxContainer = %WeatherList
@onready var gameEventList: VBoxContainer = %GameEventList
@onready var timelineRangeMin: SpinBox = %TimelineRangeMin
@onready var timelineRangeMax: SpinBox = %TimelineRangeMax
@onready var timelineCount: SpinBox = %TimelineCount
@onready var randomTimelineButton: Button = %RandomTimelineButton
@onready var addTimeButton: Button = %AddTimeButton
@onready var addWeatherSetButton: Button = %AddWeatherSetButton
@onready var addGameEventButton: Button = %AddGameEventButton
@onready var mapParamsToggle: Button = %MapParamsToggle
@onready var tuneToggle: Button = %TuneToggle
@onready var worldEventToggle: Button = %WorldEventToggle
@onready var birdToggle: Button = %BirdToggle
@onready var monsterToggle: Button = %MonsterToggle
@onready var interactToggle: Button = %InteractToggle
## 组块：折叠开关在上，下面整体一个 GroupBody（组随当前地图模板编辑）。
@onready var groupToggle: Button = %GroupToggle
@onready var groupBody: VBoxContainer = %GroupBody
@onready var groupFixCheck: CheckBox = %GroupFixCheck
@onready var groupFixX: SpinBox = %GroupFixX
@onready var groupFixY: SpinBox = %GroupFixY
@onready var groupSelect: OptionButton = %GroupSelect
@onready var groupNewButton: Button = %GroupNewButton
@onready var groupDeleteButton: Button = %GroupDeleteButton
@onready var groupNameEdit: LineEdit = %GroupNameEdit
@onready var groupElementList: VBoxContainer = %GroupElementList
@onready var addGroupElementButton: Button = %AddGroupElementButton
@onready var interactBody: VBoxContainer = %InteractBody
@onready var buildingToggle: Button = %BuildingToggle
@onready var buildingBlock: VBoxContainer = %BuildingBlock
@onready var buildingList: VBoxContainer = %BuildingList
@onready var addBuildingButton: Button = %AddBuildingButton
@onready var chestToggle: Button = %ChestToggle
@onready var chestBlock: VBoxContainer = %ChestBlock
@onready var chestList: VBoxContainer = %ChestList
@onready var addChestButton: Button = %AddChestButton
@onready var eventBoxToggle: Button = %EventBoxToggle
@onready var eventBoxBlock: VBoxContainer = %EventBoxBlock
@onready var eventBoxList: VBoxContainer = %EventBoxList
@onready var addEventBoxButton: Button = %AddEventBoxButton
@onready var digToggle: Button = %DigToggle
@onready var digBody: VBoxContainer = %DigBody
@onready var digList: VBoxContainer = %DigList
@onready var weModeOption: OptionButton = %WEModeOption
@onready var disasterTitle: Label = %DisasterTitle
@onready var disasterPoolRow: HBoxContainer = %DisasterPoolRow
@onready var timelineTools: HBoxContainer = %TimelineTools
@onready var weatherTitle: Label = %WeatherTitle
@onready var weRandomBlock: VBoxContainer = %WERandomBlock
@onready var weatherParamList: VBoxContainer = %WeatherParamList
@onready var disasterParamList: VBoxContainer = %DisasterParamList
@onready var rWeatherChecks: Dictionary = {
	"lightRain": %RWeatherLightRain,
	"moderateRain": %RWeatherModerateRain,
	"heavyRain": %RWeatherHeavyRain,
	"lightWind": %RWeatherLightWind,
	"moderateWind": %RWeatherModerateWind,
	"cloud": %RWeatherCloud,
	"fog": %RWeatherFog,
	"snow": %RWeatherSnow,
}
@onready var rDisasterChecks: Dictionary = {
	"quake": %RQuakeCheck,
	"volcano": %RVolcanoCheck,
	"typhoon": %RTyphoonCheck,
}
@onready var rainBlock: VBoxContainer = %RainBlock
@onready var rainSmallFlash: CheckBox = %RainSmallFlash
@onready var rainSmallThunder: CheckBox = %RainSmallThunder
@onready var rainModerateFlash: CheckBox = %RainModerateFlash
@onready var rainModerateThunder: CheckBox = %RainModerateThunder
@onready var rainHeavyFlash: CheckBox = %RainHeavyFlash
@onready var rainHeavyThunder: CheckBox = %RainHeavyThunder
@onready var rainThunderLock: CheckBox = %RainThunderLock
@onready var rainThunderChance: HSlider = %RainThunderChance
@onready var rainThunderValue: Label = %RainThunderValue
## 雾浓度（world_events.fog）：面板填最小~最大两个百分数，每片雾落地时在区间里摇一个值。
@onready var fogDensityMin: SpinBox = %FogDensityMin
@onready var fogDensityMax: SpinBox = %FogDensityMax
## 飞鸟（世界事件那一段下面的独立一块）：三条区间 + 同屏上限 + 鸟速 + 两个闸 + 轨迹勾选 + 追鸟四档。
@onready var birdWaveMin: SpinBox = %BirdWaveMin
@onready var birdWaveMax: SpinBox = %BirdWaveMax
@onready var birdGapMin: SpinBox = %BirdGapMin
@onready var birdGapMax: SpinBox = %BirdGapMax
@onready var birdRestMin: SpinBox = %BirdRestMin
@onready var birdRestMax: SpinBox = %BirdRestMax
@onready var birdActiveSpin: SpinBox = %BirdActiveSpin
@onready var birdSpeedSpin: SpinBox = %BirdSpeedSpin
@onready var birdNightCheck: CheckBox = %BirdNightCheck
@onready var birdRainCheck: CheckBox = %BirdRainCheck
@onready var birdChaseOption: OptionButton = %BirdChaseOption
## 自定义进场轨迹（可 N 条）：和默认进场线一起参与随机；空 = 只用默认。
var birdTracks: Array = []
var trackList: ItemList = null
var trackWindow: Window = null
var trackEditIndex := -1
## 轨迹勾选：面板上的中文名在 tscn 里，键用存盘的稳定 id，顺序跟 ConstDefine.BIRD_SHAPE_IDS 一对一。
@onready var birdShapeChecks: Dictionary = {
	"straight": %BirdShapeStraight,
	"longArc": %BirdShapeLongArc,
	"shortArc": %BirdShapeShortArc,
	"sCurve": %BirdShapeSCurve,
	"doubleBend": %BirdShapeDoubleBend,
	"swoop": %BirdShapeSwoop,
	"hop": %BirdShapeHop,
	"loopSmall": %BirdShapeLoopSmall,
	"loopBig": %BirdShapeLoopBig,
	"spiral": %BirdShapeSpiral,
}
## 怪物生成：三档下拉 + 允许怪清单 + 必刷怪清单。两份清单都是逐条点按钮添加，
## 每条自己选怪（数据来自数据编辑器）+ 填等级区间（min~max），删除按钮各管各的。
## 怪在游戏里刷在随机位置，所以预览上不点选、不画标记。
@onready var monsterModeOption: OptionButton = %MonsterModeOption
@onready var fixedMonsterBlock: VBoxContainer = %FixedMonsterBlock
@onready var fixedMonsterList: VBoxContainer = %FixedMonsterList
@onready var addFixedMonsterButton: Button = %AddFixedMonsterButton
## 随机怪密度倍率与允许怪清单：只影响 random / partial 档里按公式摇出来的那些怪。
@onready var monsterDensitySlider: HSlider = %MonsterDensitySlider
@onready var monsterDensityValue: Label = %MonsterDensityValue
@onready var monsterRosterBlock: VBoxContainer = %MonsterRosterBlock
@onready var monsterRosterList: VBoxContainer = %MonsterRosterList
@onready var addMonsterRosterButton: Button = %AddMonsterRosterButton
## 模板级默认刷新频率（天）：怪死之后隔几天补回出生点；0 = 不补。行/组可覆盖。
@onready var monsterRespawnSpin: SpinBox = %MonsterRespawnSpin
## 遭遇回合上限：走进怪的攻击范围触发的战斗最多打几回合；0 = 不限，打满按超时。
@onready var monsterBattleRoundSpin: SpinBox = %MonsterBattleRoundSpin
## 单区基数：每个区的公式怪底数（每区数量 = 基数 × 区缩放 × 总量倍率）；0 = 不出公式怪。
@onready var monsterBaseSpin: SpinBox = %MonsterBaseSpin
## 敌方英雄经验开关：关闭时敌方只拿金币/装备，不涨经验；只影响当前场景内存。
@onready var enemyExpCheck: CheckBox = %EnemyExpCheck
## 动态等级：怪等级跟随所有上阵角色最高等级 ± 浮动值；关闭时用下面这组区间。
@onready var monsterDynamicLevelCheck: CheckBox = %MonsterDynamicLevelCheck
## 动态等级浮动值（默认 2）：基准 ± 该值。
@onready var monsterDynamicSpreadRow: HBoxContainer = %MonsterDynamicSpreadRow
@onready var monsterDynamicSpreadSpin: SpinBox = %MonsterDynamicSpreadSpin
## 本图怪物等级上下限（常显）：动态等级调节结果也夹在这个区间内。
@onready var monsterLevelRangeRow: HBoxContainer = %MonsterLevelRangeRow
@onready var monsterLevelRangeHint: Label = %MonsterLevelRangeHint
@onready var monsterLevelMinSpin: SpinBox = %MonsterLevelMinSpin
@onready var monsterLevelMaxSpin: SpinBox = %MonsterLevelMaxSpin
## 地图等级上限：对玩家角色生效，达到后不再获得经验。
@onready var mapLevelCapSpin: SpinBox = %MapLevelCapSpin

var map: Dictionary = {}
var indexMtime := 0
var generating := false
## 世界事件种子：面板不暴露，每次保存时重新生成并写进模板。
var weSeed := 12345
## 随机模式下每种天气/天灾那一根条（左频率、右持续/范围），按 id 存起来。
var weatherRows: Dictionary = {}
var disasterRows: Dictionary = {}
## enemies.json 只读一次的小缓存：id + 显示名，给必刷怪清单的敌人下拉用。
var enemiesLoaded := false
var enemies: Array = []
## 组：当前地图模板自己的数组（随地图 JSON 的 groups 键读写）；编辑中的组 id 决定下面那一列控件填什么。
var groups: Array = []
var editingGroupId := ""
## 容量一行字：成员数 + 自动算出的盒子占地（装什么决定多大）；落位随机，写在文案里。
var groupCapacity: Label = null
var groupBattleMin: SpinBox = null
var groupBattleMax: SpinBox = null
## 精英队：勾选后从「精英」数据表选一支固定精英队，成员/队长/交战都由数据行决定。
var groupEliteCheck: CheckBox = null
var groupEliteRow: HBoxContainer = null
var groupElitePicker = null
var groupBattleRow: HBoxContainer = null
var groupEliteBinding := false
## 精英表缓存（数据编辑器「精英」页保存的 elites.json）。
var elitesLoaded := false
var elites: Array = []
## 角色表缓存：精英成员等级/名字从这里取（与 heroes.json 同一个源）。
var heroesLoaded := false
var heroesRows: Array = []
## 手画形状表（建筑红格占地用）：算盒子尺寸时和生成器同一套口径。
var groupShapes: Dictionary = {}
## 交互参数的下拉数据：建筑/宝箱来自数据编辑器的新表，物品来自 items.json。
var buildingsLoaded := false
var buildings: Array = []
var chestsLoaded := false
var chests: Array = []
var itemsLoaded := false
var items: Array = []
## 挖掘类型表（数据编辑器配的类型），只读一次；面板只负责每类“固定/密度”。
var digTypesLoaded := false
var digTypes: Array = []


func _ready() -> void:
	FillOptions()
	sizeXOption.item_selected.connect(OnSizeXSelected)
	sizeYOption.item_selected.connect(OnSizeYSelected)
	randomSeedButton.pressed.connect(OnPreview)
	saveButton.pressed.connect(Save)
	saveNameRandom.pressed.connect(OnRandomSaveName)
	waterSlider.value_changed.connect(OnSliderChanged)
	rockSlider.value_changed.connect(OnSliderChanged)
	forestSlider.value_changed.connect(OnSliderChanged)
	seaSlider.value_changed.connect(OnSliderChanged)
	preview.CellSelected.connect(OnCellSelected)
	visibility_changed.connect(OnVisibilityChanged)
	randomTimelineButton.pressed.connect(RandomTimeline)
	addTimeButton.pressed.connect(AddTimeRow.bind(0, []))
	addWeatherSetButton.pressed.connect(AddWeatherSet.bind({}))
	addGameEventButton.pressed.connect(AddGameEvent.bind({}))
	addBuildingButton.pressed.connect(AddBuildingRow.bind({}))
	addChestButton.pressed.connect(AddChestRow.bind({}))
	addEventBoxButton.pressed.connect(AddEventBoxRow.bind({}))
	# 动态等级开关 ↔ 等级区间显隐；关闭动态等级才显示本图 min~max。
	monsterDynamicLevelCheck.toggled.connect(func(_on: bool) -> void: RefreshMonsterLevelRange())
	monsterLevelMinSpin.value_changed.connect(func(_v: float) -> void: OnMonsterLevelRangeChanged(true))
	monsterLevelMaxSpin.value_changed.connect(func(_v: float) -> void: OnMonsterLevelRangeChanged(false))
	WireCollapseGroup(mapParamsToggle, [
		$Layout/Scroll/Box/PreviewPanel,
		$Layout/Scroll/Box/Params,
	])
	WireCollapseGroup(tuneToggle, [
		$Layout/Scroll/Box/HeroSpeedLabel, $Layout/Scroll/Box/HeroSpeedSpin,
		$Layout/Scroll/Box/RevealRadiusLabel, $Layout/Scroll/Box/RevealRadiusSpin,
		$Layout/Scroll/Box/RevealStepLabel, $Layout/Scroll/Box/RevealStepSpin,
		$Layout/Scroll/Box/WindLightLabel, $Layout/Scroll/Box/WindLightSpin,
		$Layout/Scroll/Box/WindModerateLabel, $Layout/Scroll/Box/WindModerateSpin,
	])
	WireCollapseGroup(worldEventToggle, [
		$Layout/Scroll/Box/WENote,
		$Layout/Scroll/Box/WEModeRow, $Layout/Scroll/Box/WERandomBlock,
		$Layout/Scroll/Box/DisasterTitle, $Layout/Scroll/Box/DisasterPoolRow,
		$Layout/Scroll/Box/TimelineTools, $Layout/Scroll/Box/TimelineList, $Layout/Scroll/Box/AddTimeButton,
		$Layout/Scroll/Box/WeatherTitle, $Layout/Scroll/Box/WeatherList, $Layout/Scroll/Box/AddWeatherSetButton,
		$Layout/Scroll/Box/RainBlock, $Layout/Scroll/Box/FogBlock,
		$Layout/Scroll/Box/GameEventTitle, $Layout/Scroll/Box/GameEventList, $Layout/Scroll/Box/AddGameEventButton,
	])
	var _trackNodes := BuildBirdTracksSection()
	WireCollapseGroup(birdToggle, [
		$Layout/Scroll/Box/BirdNote,
		$Layout/Scroll/Box/BirdWaveRow, $Layout/Scroll/Box/BirdGapRow, $Layout/Scroll/Box/BirdRestRow,
		$Layout/Scroll/Box/BirdActiveRow, $Layout/Scroll/Box/BirdSpeedRow,
		$Layout/Scroll/Box/BirdNightCheck, $Layout/Scroll/Box/BirdRainCheck,
		$Layout/Scroll/Box/BirdShapeLabel,
		$Layout/Scroll/Box/BirdShapeChecks1, $Layout/Scroll/Box/BirdShapeChecks2, $Layout/Scroll/Box/BirdShapeChecks3,
		$Layout/Scroll/Box/BirdChaseRow,
	] + _trackNodes)
	WireCollapseGroup(monsterToggle, [
		$Layout/Scroll/Box/MonsterModeRow, $Layout/Scroll/Box/MonsterModeHint,
		$Layout/Scroll/Box/MonsterRespawnBlock,
		$Layout/Scroll/Box/MonsterDensityBlock, $Layout/Scroll/Box/MonsterRosterBlock,
		$Layout/Scroll/Box/FixedMonsterBlock,
	])
	WireCollapse(interactToggle, interactBody)
	WireCollapse(buildingToggle, buildingBlock)
	WireCollapse(chestToggle, chestBlock)
	WireCollapse(eventBoxToggle, eventBoxBlock)
	WireCollapse(digToggle, digBody)
	WireGroupBlock()
	weModeOption.clear()
	weModeOption.add_item("固定（按下面的表）", 0)
	weModeOption.set_item_metadata(0, "fixed")
	weModeOption.add_item("随机（按种子摇）", 1)
	weModeOption.set_item_metadata(1, "random")
	weModeOption.add_item("完全随机（每轮重摇）", 2)
	weModeOption.set_item_metadata(2, "fullRandom")
	SelectOptionMeta(weModeOption, "fullRandom")
	weModeOption.item_selected.connect(func(_index: int) -> void:
		ApplyWorldMode(CurrentWorldMode()))
	BuildRandomRows()
	SetupContentModeUi()
	monsterDensitySlider.value_changed.connect(func(_value: float) -> void: UpdateDensityLabel())
	UpdateDensityLabel()
	rainThunderChance.value_changed.connect(func(_value: float) -> void: UpdateThunderLabel())
	UpdateThunderLabel()
	ApplyWorldMode(CurrentWorldMode())
	RollWorldRandom()
	UpdateSliderLabels()
	indexMtime = FileAccess.get_modified_time(INDEX_PATH)
	LoadCurrent()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	if not FileAccess.file_exists(INDEX_PATH):
		return
	var _mtime := FileAccess.get_modified_time(INDEX_PATH)
	if _mtime != indexMtime:
		indexMtime = _mtime
		LoadCurrent()


## 面板重新显示或在外部换了 current.json（比如脚本/另一处生成）时，重新读回世界正在用的那张图。
func OnVisibilityChanged() -> void:
	if not visible:
		return
	indexMtime = FileAccess.get_modified_time(INDEX_PATH)
	LoadCurrent()


func FillOptions() -> void:
	var _sizes := [32, 48, 64, 128, 256, 512, 1024]
	for _rawOption in [sizeXOption, sizeYOption]:
		var _option := _rawOption as OptionButton
		_option.clear()
		for _value in _sizes:
			_option.add_item(str(_value), _value)
		_option.select(0)
	sizeXValue = sizeXOption.get_selected_id()
	sizeYValue = sizeYOption.get_selected_id()
	playersOption.clear()
	playersOption.add_item("1 人", 1)
	playersOption.add_item("2 人", 2)
	playersOption.select(1)
	# 追鸟行为四档：显示中文，挂稳定 id；默认"逃离"就是现在游戏里的行为。
	birdChaseOption.clear()
	var _chaseIndex := 0
	for _id in ADVENTURE_MODEL_DEFINE.BIRD_CHASE_NAMES.keys():
		birdChaseOption.add_item(str(ADVENTURE_MODEL_DEFINE.BIRD_CHASE_NAMES[_id]), _chaseIndex)
		birdChaseOption.set_item_metadata(_chaseIndex, str(_id))
		_chaseIndex += 1
	birdChaseOption.select(0)


func LoadCurrent() -> void:
	if not FileAccess.file_exists(INDEX_PATH):
		LoadTemplateMissing()
		return
	var _index: Dictionary = GEN.LoadMap(INDEX_PATH)
	var _path := str(_index.get("path", ""))
	if not _path.begins_with("res://") or not FileAccess.file_exists(_path):
		LoadTemplateMissing()
		return
	var _loaded: Dictionary = GEN.LoadMap(_path)
	if _loaded.is_empty():
		LoadTemplateMissing()
		return
	map = _loaded
	var _loadedW := int(_loaded.get("width", 32))
	var _loadedH := int(_loaded.get("height", 32))
	EnsureOption(sizeXOption, _loadedW)
	EnsureOption(sizeYOption, _loadedH)
	SelectById(sizeXOption, _loadedW)
	SelectById(sizeYOption, _loadedH)
	sizeXValue = _loadedW
	sizeYValue = _loadedH
	SelectById(playersOption, int(_loaded.get("players", 2)))
	seedSpin.value = int(_loaded.get("seed", 12345))
	var _options: Dictionary = _loaded.get("options", {})
	zoneLandSpin.value = float(_options.get("zoneLandCells", GEN.ZONE_LAND_CELLS_DEFAULT))
	debugPanelCheck.set_pressed_no_signal(bool(_options.get("showWeatherDebug", true)))
	ridgeMergeSpin.value = float(_options.get("ridgeMergeGap", GEN.RIDGE_MERGE_GAP_DEFAULT))
	enemyExpCheck.set_pressed_no_signal(bool(_loaded.get("enemyExpEnabled", true)))
	monsterDynamicLevelCheck.set_pressed_no_signal(bool(_loaded.get("monsterDynamicLevel", false)))
	monsterDynamicSpreadSpin.set_value_no_signal(float(maxi(0, int(_loaded.get("monsterDynamicSpread", 2)))))
	mapLevelCapSpin.set_value_no_signal(float(clampi(int(_loaded.get("mapLevelCap", 65535)), 1, 65535)))
	monsterLevelMinSpin.set_value_no_signal(float(maxi(1, int(_loaded.get("monsterLevelMin", 1)))))
	monsterLevelMaxSpin.set_value_no_signal(float(clampi(int(_loaded.get("monsterLevelMax", 65535)), 1, 65535)))
	RefreshMonsterLevelRange()
	# 矿洞：旧地图没有这两个键时按常量默认显示（每区 1 座、间距 4）。
	minePerZoneSpin.set_value_no_signal(float(maxi(0, int(_loaded.get("minePerZone", GEN.MINE_PER_ZONE_DEFAULT)))))
	mineSpacingSpin.set_value_no_signal(float(maxi(0, int(_loaded.get("mineSpacing", GEN.MINE_SPACING_DEFAULT)))))
	var _hasTiles := not (_loaded.get("tiles", []) as Array).is_empty()
	zoneCountLabel.text = ZoneCountText((_loaded.get("zones", []) as Array).size()) if _hasTiles else "—（未生成，运行时按参数生成）"
	if not _options.is_empty():
		waterSlider.value = float(_options.get("water", 0.12)) * 100.0
		rockSlider.value = float(_options.get("rock", 0.08)) * 100.0
		forestSlider.value = float(_options.get("forest", 0.16)) * 100.0
		seaSlider.value = float(_options.get("sea", 0.0)) * 100.0
	UpdateSliderLabels()
	preview.SetMap(map)
	var _loadedName := _path.get_file().get_basename()
	saveNameEdit.text = "" if _loadedName == "world" else _loadedName
	ApplyWorldEvents(_loaded.get(ConstDefine.FIELD_WORLD_EVENTS, {}))
	ApplyInteractables(_loaded.get(ConstDefine.FIELD_INTERACTABLES, {}))
	ApplyClock(_loaded.get("clock", {}))
	ApplyTuning(_loaded.get(ConstDefine.FIELD_TUNING, {}))
	ApplyContentModeData(_loaded)
	ApplyDigData(_loaded)
	ApplyGroups(_loaded.get("groups", []))
	if _hasTiles:
		var _stats := GEN.Summary(map)
		statusLabel.text = "已载入世界地图 %s · %d×%d · 水 %d 格（%d%%）" % [
			str(_loaded.get("id", "")), int(_stats["width"]), int(_stats["height"]),
			int(_stats["water"]), int(round(100.0 * float(_stats["water"]) / maxf(1.0, float(int(_stats["width"]) * int(_stats["height"]))))),
		]
	else:
		statusLabel.text = "已载入地图模板 %s · %d×%d（只有参数；点「生成预览」可看图）" % [
			str(_loaded.get("id", "")), _loadedW, _loadedH,
		]
	infoLabel.text = "保存只写参数模板（不含地形）；游戏开新局时按这里的参数（尺寸/人数/区域/滑杆/昼夜时长/怪物三档/组）随机生成。"


## 没有模板文件时不再自动全量生成：参数保持默认，直接保存即可（运行时会按参数生成）。
func LoadTemplateMissing() -> void:
	map = {}
	preview.SetMap({})
	statusLabel.text = "没有地图模板：参数为默认值，填好直接点「保存」。"
	infoLabel.text = "保存只写参数模板；点「生成预览」才会按当前参数生成一张图（不写盘）。"
	SetActionStatus("没有模板：调好参数直接保存；想看地图再点「生成预览」")


func SelectById(option: OptionButton, value: int) -> void:
	for _i in range(option.item_count):
		if option.get_item_id(_i) == value:
			option.select(_i)
			return


func OnSizeXSelected(index: int) -> void:
	SyncSize(true, sizeXOption.get_item_id(index))


func OnSizeYSelected(index: int) -> void:
	SyncSize(false, sizeYOption.get_item_id(index))


## 锁定时按上一次的 X:Y 比例推另一轴；落到最近的下拉档位。
func SyncSize(changedX: bool, newValue: int) -> void:
	if syncingSize:
		return
	var _oldX := sizeXValue
	var _oldY := sizeYValue
	if changedX:
		sizeXValue = newValue
	else:
		sizeYValue = newValue
	# 大图提醒（原大地图按钮的提示语）：选了 1024 就告诉代价。
	if maxi(sizeXValue, sizeYValue) >= 1024:
		infoLabel.text = "大图约 105 万格，预览生成/进世界都更久；改完尺寸保存即生效，预览还是旧图，点「生成预览」才刷新。"
	if not sizeLock.button_pressed:
		return
	if changedX:
		if _oldX <= 0:
			return
		var _targetY := int(round(float(_oldY) * float(newValue) / float(_oldX)))
		syncingSize = true
		SelectNearest(sizeYOption, _targetY)
		sizeYValue = sizeYOption.get_selected_id()
		syncingSize = false
	else:
		if _oldY <= 0:
			return
		var _targetX := int(round(float(_oldX) * float(newValue) / float(_oldY)))
		syncingSize = true
		SelectNearest(sizeXOption, _targetX)
		sizeXValue = sizeXOption.get_selected_id()
		syncingSize = false


func SelectNearest(option: OptionButton, value: int) -> void:
	if option.item_count == 0:
		return
	var _bestIndex := 0
	var _bestDistance := 1 << 30
	for _i in range(option.item_count):
		var _distance := absi(option.get_item_id(_i) - value)
		if _distance < _bestDistance:
			_bestDistance = _distance
			_bestIndex = _i
	option.select(_bestIndex)


## 外部地图的尺寸/区数可能不在当前下拉列表里（编辑器里脚本是旧版没重载时），就补一项再选中。
func EnsureOption(option: OptionButton, value: int) -> void:
	for _i in range(option.item_count):
		if option.get_item_id(_i) == value:
			return
	var _label := str(value)
	if option == playersOption:
		_label = "%d 人" % value
	option.add_item(_label, value)


## 区数不是填出来的：陆地格数 ÷ 「陆地/区」这个密度算出来，面板只显示结果。
func ZoneCountText(zones: int) -> String:
	return "%d 区（按陆地自动）" % zones


func OnSliderChanged(_value: float) -> void:
	UpdateSliderLabels()


## 怪物等级 min~max 常显（动态调节也受它约束）；浮动值只在动态等级开启时显示。
func RefreshMonsterLevelRange() -> void:
	var _dynamic := monsterDynamicLevelCheck.button_pressed
	if monsterDynamicSpreadRow != null:
		monsterDynamicSpreadRow.visible = _dynamic


## min/max 互斥：min 超过 max 就把 max 顶上去，反之亦然，避免存出空区间。
func OnMonsterLevelRangeChanged(changedMin: bool) -> void:
	var _lo := int(monsterLevelMinSpin.value)
	var _hi := int(monsterLevelMaxSpin.value)
	if _lo <= _hi:
		return
	if changedMin:
		monsterLevelMaxSpin.set_value_no_signal(float(_lo))
	else:
		monsterLevelMinSpin.set_value_no_signal(float(_hi))


func UpdateSliderLabels() -> void:
	waterValue.text = "%d%%" % int(waterSlider.value)
	rockValue.text = "%d%%" % int(rockSlider.value)
	forestValue.text = "%d%%" % int(forestSlider.value)
	seaValue.text = "%d%%" % int(seaSlider.value)


## 种子旁的「生成预览」：换地图种子和世界事件种子，再按新种子重摇未锁定的天气/灾害条。
## 种子只影响预览，不写盘；保存时按当前值直接写，不再换种子。
func OnPreview() -> void:
	var _rng := RandomNumberGenerator.new()
	_rng.randomize()
	seedSpin.value = _rng.randi_range(1, 999999)
	weSeed = _rng.randi_range(1, 999999)
	Generate()


func Generate() -> void:
	if generating:
		return
	SetGenerating(true)
	SetActionStatus("预览生成中…")
	RollWorldRandom()
	var _mapW := sizeXOption.get_selected_id()
	var _mapH := sizeYOption.get_selected_id()
	sizeXValue = _mapW
	sizeYValue = _mapH
	var _seedValue := int(seedSpin.value)
	var _chestPlacements: Array = CollectInteractables().get("chests", [])
	var _options := {
		"width": _mapW,
		"height": _mapH,
		"players": playersOption.get_selected_id(),
		"zoneLandCells": int(zoneLandSpin.value),
		"ridgeMergeGap": int(ridgeMergeSpin.value),
		"seed": _seedValue,
		"water": waterSlider.value / 100.0,
		"rock": rockSlider.value / 100.0,
		"forest": forestSlider.value / 100.0,
		"sea": seaSlider.value / 100.0,
		"contentMode": CurrentContentMode(),
		"fixedMonsters": CollectFixedMonsters(),
		"monsterDensity": monsterDensitySlider.value / 100.0,
		"monsterRoster": CollectMonsterRoster(),
		"monsterDynamicLevel": monsterDynamicLevelCheck.button_pressed,
		"monsterDynamicSpread": int(monsterDynamicSpreadSpin.value),
		"mapLevelCap": int(mapLevelCapSpin.value),
		"monsterLevelMin": int(monsterLevelMinSpin.value),
		"monsterLevelMax": int(monsterLevelMaxSpin.value),
		"minePerZone": int(minePerZoneSpin.value),
		"mineSpacing": int(mineSpacingSpin.value),
		"groups": groups,
		"chestPlacements": _chestPlacements,
	}
	var _job: Variant = GEN.CreateJob(_options)
	var _started := Time.get_ticks_msec()
	infoLabel.text = "预览生成中，完成后自动更新。"
	while not bool(_job.Done):
		var _deadline := Time.get_ticks_usec() + GEN_SLICE_US
		while not bool(_job.Done) and Time.get_ticks_usec() < _deadline:
			_job.Step()
		var _progressText := "预览生成 %d%% · %s · %.1fs" % [
			int(float(_job.Progress) * 100.0), str(_job.Status),
			float(Time.get_ticks_msec() - _started) / 1000.0,
		]
		statusLabel.text = _progressText
		SetActionStatus(_progressText)
		await get_tree().process_frame
	map = _job.Map
	if map.is_empty():
		statusLabel.text = "预览生成失败：没有返回地图"
		infoLabel.text = "只影响预览，不写盘；请重试。"
		SetActionStatus("预览生成失败：没有返回地图")
		SetGenerating(false)
		return
	var _id := "map_%d" % _seedValue
	map["id"] = _id
	map[ConstDefine.FIELD_WORLD_EVENTS] = CollectWorldEvents()
	map["clock"] = CollectClock()
	map[ConstDefine.FIELD_TUNING] = CollectTuning()
	map[ConstDefine.FIELD_INTERACTABLES] = CollectInteractables()
	# 新生成的图也带上当前模板的组，预览/保存口径一致。
	map["groups"] = groups
	map["enemyExpEnabled"] = enemyExpCheck.button_pressed
	map["monsterDynamicLevel"] = monsterDynamicLevelCheck.button_pressed
	map["monsterDynamicSpread"] = int(monsterDynamicSpreadSpin.value)
	map["mapLevelCap"] = int(mapLevelCapSpin.value)
	map["monsterLevelMin"] = int(monsterLevelMinSpin.value)
	map["monsterLevelMax"] = int(monsterLevelMaxSpin.value)
	preview.SetMap(map)
	var _stats := GEN.Summary(map)
	statusLabel.text = "预览已生成 %d×%d · %d 区 · %d 物件 · 道路 %d 格 · 水域 %d 格" % [
		int(_stats["width"]), int(_stats["height"]), int(_stats["zones"]),
		int(_stats["objects"]), int(_stats["roads"]), int(_stats["water"]),
	]
	zoneCountLabel.text = ZoneCountText(int(_stats["zones"]))
	infoLabel.text = "点下面地图里的格子查看地形和物件；点「保存」才会写入 MapData。"
	statusLabel.text += " · 仅预览，不写盘"
	SetActionStatus("预览已生成 %d×%d · %d 区 · %d 物件 · 种子 %d（不写盘）" % [
		int(_stats["width"]), int(_stats["height"]), int(_stats["zones"]),
		int(_stats["objects"]), _seedValue,
	])
	SetGenerating(false)


func SetGenerating(on: bool) -> void:
	generating = on
	saveButton.disabled = on
	sizeXOption.disabled = on
	sizeYOption.disabled = on
	sizeLock.disabled = on
	randomSeedButton.disabled = on
	seedSpin.editable = not on


## 按钮下方那行反馈：生成进度、生成/保存的成败与图名。老面板实例里没有这个节点，判空防炸。
func SetActionStatus(text: String) -> void:
	if actionStatus != null:
		actionStatus.text = text


## 参数是常量：保存时按面板当前值全部写盘，不要求先点生成。
## 只有预览图（tiles/objects/zones）还是上次生成的那张，尺寸改了它不跟着变。
func ApplyParamsToMap() -> void:
	var _mapW := sizeXOption.get_selected_id()
	var _mapH := sizeYOption.get_selected_id()
	map["width"] = _mapW
	map["height"] = _mapH
	map["players"] = playersOption.get_selected_id()
	map["seed"] = int(seedSpin.value)
	# options 是共享字典：只改本面板负责的键，保留 growth_enabled 等其它键，避免保存时丢字段。
	var _options: Dictionary = map.get("options", {}) as Dictionary
	_options["water"] = waterSlider.value / 100.0
	_options["rock"] = rockSlider.value / 100.0
	_options["forest"] = forestSlider.value / 100.0
	_options["sea"] = seaSlider.value / 100.0
	_options["zoneLandCells"] = int(zoneLandSpin.value)
	_options["ridgeMergeGap"] = int(ridgeMergeSpin.value)
	_options["showWeatherDebug"] = debugPanelCheck.button_pressed
	map["options"] = _options
	map["enemyExpEnabled"] = enemyExpCheck.button_pressed
	map["monsterDynamicLevel"] = monsterDynamicLevelCheck.button_pressed
	map["monsterDynamicSpread"] = int(monsterDynamicSpreadSpin.value)
	map["mapLevelCap"] = int(mapLevelCapSpin.value)
	map["monsterLevelMin"] = int(monsterLevelMinSpin.value)
	map["monsterLevelMax"] = int(monsterLevelMaxSpin.value)
	# 怪物三档与必刷怪清单也属于「参数」，跟着宽高/种子一起按面板当前值写盘。
	map["contentMode"] = CurrentContentMode()
	map["fixedMonsters"] = CollectFixedMonsters()
	map["monsterDensity"] = monsterDensitySlider.value / 100.0
	map["monsterRoster"] = CollectMonsterRoster()
	# 默认刷新频率（天）也是参数；0 = 不补，运行时按这个口径消费。
	map["monsterRespawnDays"] = int(monsterRespawnSpin.value)
	map["monsterBase"] = int(monsterBaseSpin.value)
	# 矿洞数量与间距：跟怪物基数一样，属于模板级参数，存盘时按面板当前值写。
	map["minePerZone"] = int(minePerZoneSpin.value)
	map["mineSpacing"] = int(mineSpacingSpin.value)
	# 遭遇战斗回合上限：0 = 不限；世界遭遇请求会把它当 max_rounds 发给战斗。
	map["monsterBattleRounds"] = int(monsterBattleRoundSpin.value)
	# 组随模板存：这张图自己的组写进同一个 JSON；其它工具/探针读 generate 结果时也带这一键。
	map["groups"] = groups
	# 挖掘：只写启用的类型与固定/密度口径；类型内容本身在数据编辑器维护。
	map["dig"] = CollectDig()


func Save() -> void:
	# 参数是常量：直接按面板当前值写模板，不需要先生成（地形由运行时按参数重新随机生成）。
	# 种子只在「生成预览」时换；保存不再改种子，按当前值直接写盘。
	ApplyParamsToMap()
	map[ConstDefine.FIELD_WORLD_EVENTS] = CollectWorldEvents()
	map["clock"] = CollectClock()
	map[ConstDefine.FIELD_TUNING] = CollectTuning()
	map[ConstDefine.FIELD_INTERACTABLES] = CollectInteractables()
	var _id := "map_%d" % int(seedSpin.value)
	var _path := WORLD_MAP_PATH
	var _name := CleanName(saveNameEdit.text)
	if not _name.is_empty():
		_id = _name
		_path = SAVE_DIR.path_join(_name + ".json")
	PersistCurrent(_id, _path)


func OnRandomSaveName() -> void:
	var _rng := RandomNumberGenerator.new()
	_rng.randomize()
	saveNameEdit.text = "world_%d" % _rng.randi_range(1000, 9999)


## 文件名只留小写字母、数字、下划线和连字符。
func CleanName(raw: String) -> String:
	var _text := raw.strip_edges().to_lower()
	var _result := ""
	for _i in range(_text.length()):
		var _code := _text.unicode_at(_i)
		var _ch := String.chr(_code)
		if (_code >= 97 and _code <= 122) or (_code >= 48 and _code <= 57) or _ch == "_" or _ch == "-":
			_result += _ch
		elif _ch == " ":
			_result += "_"
	return _result


## 保存只写参数模板：tiles/objects/starts/zones/counts 是生成器产物，运行时一个都不读，
## 进游戏按参数 + 当次随机种子重新生成，所以不写进模板。
func TemplateDoc() -> Dictionary:
	var _doc := map.duplicate(true)
	for _key in GENERATED_ONLY_KEYS:
		_doc.erase(_key)
	return _doc


func PersistCurrent(id: String, path: String) -> bool:
	map["id"] = id
	var _doc := TemplateDoc()
	_doc["id"] = id
	if not GEN.SaveMap(_doc, path):
		statusLabel.text = "保存失败：" + path
		SetActionStatus("保存失败：" + path)
		return false
	var _index := {"id": id, "path": path, "savedAt": Time.get_unix_time_from_system()}
	var _indexFile := FileAccess.open(INDEX_PATH, FileAccess.WRITE)
	if _indexFile == null:
		var _openError := FileAccess.get_open_error()
		statusLabel.text = "保存失败：地图文件已写，但当前地图索引写入失败（错误码 %d）" % _openError
		SetActionStatus("保存失败：无法写入 current.json（错误码 %d）" % _openError)
		return false
	_indexFile.store_string(JSON.stringify(_index, "	"))
	_indexFile.flush()
	var _writeError := _indexFile.get_error()
	_indexFile.close()
	if _writeError != OK:
		statusLabel.text = "保存失败：地图文件已写，但当前地图索引写入失败（错误码 %d）" % _writeError
		SetActionStatus("保存失败：写入 current.json 失败（错误码 %d）" % _writeError)
		return false
	indexMtime = FileAccess.get_modified_time(INDEX_PATH)
	statusLabel.text = "已保存 " + path + "（参数模板，不含地形；预览仍是上次那张，点「生成预览」才刷新）"
	SetActionStatus("保存成功「%s」%d×%d · 参数模板（不含地形）→ %s" % [
		id, int(_doc.get("width", 0)), int(_doc.get("height", 0)), path,
	])
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()
	return true


func OnCellSelected(cell: Vector2i) -> void:
	if map.is_empty():
		return
	var _tiles: Array = map.get("tiles", [])
	if cell.y < 0 or cell.y >= _tiles.size():
		return
	var _row: Array = _tiles[cell.y]
	if cell.x < 0 or cell.x >= _row.size():
		return
	var _terrain := int(_row[cell.x])
	var _text := "(%d, %d) · %s" % [cell.x + 1, cell.y + 1, GEN.TerrainName(_terrain)]
	for _obj in map.get("objects", []):
		if _obj is Dictionary and int((_obj as Dictionary).get("x", -1)) == cell.x and int((_obj as Dictionary).get("y", -1)) == cell.y:
			_text += " · " + GEN.ObjectName(_obj as Dictionary)
			break
	infoLabel.text = _text


# ------------------------------------------------------------------ 昼夜时长

## 白天/夜晚各多少现实分钟，跟着这张图存；游戏每次进入按这两个值开表。
func CollectClock() -> Dictionary:
	return {
		ConstDefine.FIELD_DAY_MINUTES: OneDecimal(dayMinutesSpin.value),
		ConstDefine.FIELD_NIGHT_MINUTES: OneDecimal(nightMinutesSpin.value),
	}


func ApplyClock(data: Dictionary) -> void:
	dayMinutesSpin.value = float(data.get(ConstDefine.FIELD_DAY_MINUTES, ClockModelDefine.DEFAULT_DAY_MINUTES))
	nightMinutesSpin.value = float(data.get(ConstDefine.FIELD_NIGHT_MINUTES, ClockModelDefine.DEFAULT_NIGHT_MINUTES))


## 手感参数：角色移速 / 行走视野半径 / 移动揭雾间隔 / 两档风速倍率，跟着地图存进 tuning 段。
## 鸟速倍率 11-03 搬到 world_events.bird（鸟的参数归鸟那一段），这里不再写也不再读。
func CollectTuning() -> Dictionary:
	return {
		ConstDefine.FIELD_HERO_SPEED: OneDecimal(heroSpeedSpin.value),
		ConstDefine.FIELD_REVEAL_RADIUS: int(round(revealRadiusSpin.value)),
		ConstDefine.FIELD_REVEAL_STEP: int(round(revealStepSpin.value)),
		ConstDefine.FIELD_WIND_SPEED_LIGHT: OneDecimal(windLightSpin.value),
		ConstDefine.FIELD_WIND_SPEED_MODERATE: OneDecimal(windModerateSpin.value),
	}


func ApplyTuning(data: Dictionary) -> void:
	heroSpeedSpin.value = float(data.get(ConstDefine.FIELD_HERO_SPEED, 300.0))
	revealRadiusSpin.value = float(data.get(ConstDefine.FIELD_REVEAL_RADIUS, 6))
	revealStepSpin.value = float(data.get(ConstDefine.FIELD_REVEAL_STEP, 3))
	windLightSpin.value = float(data.get(ConstDefine.FIELD_WIND_SPEED_LIGHT, 1.5))
	windModerateSpin.value = float(data.get(ConstDefine.FIELD_WIND_SPEED_MODERATE, 3.0))


func TwoDecimals(value: float) -> float:
	return snappedf(value, 0.01)


## 只留一位小数，顺带保证写进 JSON 的是干净的 4.6 而不是 4.6000000000000005。
func OneDecimal(value: float) -> float:
	return snappedf(value, 0.1)


# ------------------------------------------------------------------ 世界事件

func CollectWorldEvents() -> Dictionary:
	return {
		"mode": CurrentWorldMode(),
		"seed": weSeed,
		"randomParams": CollectRandomParams(),
		"disaster": {"pool": CollectPool(), "timeline": CollectTimeline()},
		"rain": CollectRain(),
		"weatherSets": CollectWeatherSets(),
		"gameEvents": CollectGameEvents(),
		"fog": CollectFog(),
		"bird": CollectBird(),
	}


# ------------------------------------------------------------------ 雾

## 雾浓度区间（面板两个百分数 → 存盘 0~1 两个分数）：填反了对调，
## 因为排班摇的是 [小, 大]，反着会摇出负浓度。
## 这两个数是定值，进游戏不再重摇；每片雾各自在区间里摇一个浓度。
func CollectFog() -> Dictionary:
	var _lo := minf(fogDensityMin.value, fogDensityMax.value)
	var _hi := maxf(fogDensityMin.value, fogDensityMax.value)
	return {
		ConstDefine.FIELD_FOG_DENSITY_MIN: snappedf(_lo / 100.0, 0.01),
		ConstDefine.FIELD_FOG_DENSITY_MAX: snappedf(_hi / 100.0, 0.01),
	}


## 回读：旧图没有 fog 这一段就什么都不动，控件保持面板自带的这组显示值，
## 进游戏也按这组跑（排班件缺段时用同一组默认）。
func ApplyFog(data: Dictionary) -> void:
	if data.is_empty():
		return
	var _lo := clampf(float(data.get(ConstDefine.FIELD_FOG_DENSITY_MIN, 0.5)), 0.0, 1.0)
	var _hi := clampf(float(data.get(ConstDefine.FIELD_FOG_DENSITY_MAX, 0.8)), 0.0, 1.0)
	fogDensityMin.value = _lo * 100.0
	fogDensityMax.value = _hi * 100.0


# ------------------------------------------------------------------ 飞鸟

## 鸟这一段全是面板填的定值：三条区间（一波几只 / 波内每只隔几秒 / 波与波之间等几秒）
## + 同屏上限 + 鸟速倍率 + 夜晚雨天两个闸 + 十条轨迹勾选 + 追鸟四档。
## 区间两个数填反了，写盘时对调：鸟件抽的是 [小, 大]，反着会摇出负数时长。
## 勾掉的轨迹存 id 不存序号，以后加一种不会打乱已经存过的地图。
## 自定义飞行轨迹区块：标题 + 折叠 + 列表 + 加/删/编辑。
## 设置在飞鸟折叠组里面，收起飞鸟时一起收起；这一节自己也能折。
func BuildBirdTracksSection() -> Array:
	var _box: VBoxContainer = $Layout/Scroll/Box
	var _header := HBoxContainer.new()
	_header.name = "BirdTracksHeader"
	_header.add_theme_constant_override("separation", 6)
	_box.add_child(_header)
	var _title := Label.new()
	_title.text = "自定义飞行轨迹"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(_title)
	var _toggle := Button.new()
	_toggle.custom_minimum_size = Vector2(32, 0)
	_toggle.text = "−"
	_toggle.tooltip_text = "收起 / 展开自定义轨迹"
	_header.add_child(_toggle)

	var _content := VBoxContainer.new()
	_content.name = "BirdTracksBlock"
	_content.add_theme_constant_override("separation", 4)
	_box.add_child(_content)
	var _hint := Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_font_size_override("font_size", 11)
	_hint.text = "不画就按默认进场线飞。画了就是附加轨迹：每次刷鸟在「默认 + 这里的每条」之间随机。" \
		+ "点开编辑后，白框是当前屏幕，起点放白框外鸟才会从画面外飞进来。"
	_content.add_child(_hint)
	trackList = ItemList.new()
	trackList.custom_minimum_size = Vector2(0, 96)
	trackList.item_selected.connect(func(_index: int) -> void: pass)
	_content.add_child(trackList)
	var _buttons := HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 6)
	_content.add_child(_buttons)
	var _addButton := Button.new()
	_addButton.text = "添加轨迹…"
	_addButton.pressed.connect(OnAddTrack)
	_buttons.add_child(_addButton)
	var _editButton := Button.new()
	_editButton.text = "编辑选中…"
	_editButton.pressed.connect(OnEditTrack)
	_buttons.add_child(_editButton)
	var _delButton := Button.new()
	_delButton.text = "删除选中"
	_delButton.pressed.connect(OnDeleteTrack)
	_buttons.add_child(_delButton)

	# 挪到飞鸟段的末尾（BirdChaseRow 后面），别跑到怪物段去。
	var _anchorIndex := _box.get_children().find($Layout/Scroll/Box/BirdChaseRow)
	if _anchorIndex >= 0:
		_box.move_child(_header, _anchorIndex + 1)
		_box.move_child(_content, _anchorIndex + 2)

	WireCollapseGroup(_toggle, [_content])
	RefreshTrackList()
	return [_header, _content]


func RefreshTrackList() -> void:
	if trackList == null:
		return
	trackList.clear()
	for _i in range(birdTracks.size()):
		var _track: Dictionary = birdTracks[_i]
		var _mode := "曲线" if str(_track.get("mode", "polyline")) == "curve" else "折线"
		var _points: Array = _track.get("points", []) if _track.get("points", []) is Array else []
		trackList.add_item("轨迹 %d · %s · %d 个点" % [_i + 1, _mode, _points.size()])


func TrackWindowNode() -> Window:
	if trackWindow == null:
		trackWindow = load("res://Addons/RandomMapEditor/BirdTrackWindow.gd").new()
		trackWindow.TrackSaved.connect(OnTrackSaved)
		add_child(trackWindow)
	return trackWindow


func OnAddTrack() -> void:
	trackEditIndex = -1
	TrackWindowNode().OpenWith({})


func OnEditTrack() -> void:
	if trackList == null:
		return
	var _selected := trackList.get_selected_items()
	if _selected.is_empty():
		return
	trackEditIndex = int(_selected[0])
	TrackWindowNode().OpenWith(birdTracks[trackEditIndex])


func OnDeleteTrack() -> void:
	if trackList == null:
		return
	var _selected := trackList.get_selected_items()
	if _selected.is_empty():
		return
	birdTracks.remove_at(int(_selected[0]))
	RefreshTrackList()


func OnTrackSaved(track: Dictionary) -> void:
	if trackEditIndex >= 0 and trackEditIndex < birdTracks.size():
		birdTracks[trackEditIndex] = track
	else:
		birdTracks.append(track)
	RefreshTrackList()


func CollectBird() -> Dictionary:
	var _shapes: Array = []
	for _id in ADVENTURE_MODEL_DEFINE.BIRD_SHAPE_NAMES.keys():
		var _check = birdShapeChecks.get(_id, null)
		if _check is CheckBox and (_check as CheckBox).button_pressed:
			_shapes.append(_id)
	var _waveLo := mini(int(birdWaveMin.value), int(birdWaveMax.value))
	var _waveHi := maxi(int(birdWaveMin.value), int(birdWaveMax.value))
	var _gapLo := OneDecimal(minf(birdGapMin.value, birdGapMax.value))
	var _gapHi := OneDecimal(maxf(birdGapMin.value, birdGapMax.value))
	var _restLo := mini(int(birdRestMin.value), int(birdRestMax.value))
	var _restHi := maxi(int(birdRestMin.value), int(birdRestMax.value))
	return {
		ConstDefine.FIELD_BIRD_WAVE_MIN: _waveLo,
		ConstDefine.FIELD_BIRD_WAVE_MAX: _waveHi,
		ConstDefine.FIELD_BIRD_GAP_MIN: _gapLo,
		ConstDefine.FIELD_BIRD_GAP_MAX: _gapHi,
		ConstDefine.FIELD_BIRD_REST_MIN: _restLo,
		ConstDefine.FIELD_BIRD_REST_MAX: _restHi,
		ConstDefine.FIELD_BIRD_MAX_ACTIVE: int(birdActiveSpin.value),
		ConstDefine.FIELD_BIRD_SPEED: TwoDecimals(birdSpeedSpin.value),
		ConstDefine.FIELD_BIRD_NIGHT_SPAWN: birdNightCheck.button_pressed,
		ConstDefine.FIELD_BIRD_RAIN_SPAWN: birdRainCheck.button_pressed,
		ConstDefine.FIELD_BIRD_SHAPES: _shapes,
		ConstDefine.FIELD_BIRD_CHASE: ChaseId(),
		ConstDefine.FIELD_BIRD_TRACKS: birdTracks.duplicate(true),
	}


## 面板上的中文项挂的是稳定 id，存盘与鸟件读的都是这个 id。
func ChaseId() -> String:
	if birdChaseOption.selected < 0:
		return FirstChaseId()
	return str(birdChaseOption.get_item_metadata(birdChaseOption.selected))


func FirstChaseId() -> String:
	return str(ADVENTURE_MODEL_DEFINE.BIRD_CHASE_NAMES.keys()[0])


## 回读：地图里没有 bird 这一段（改动之前存的图）就什么都不动，
## 控件保持面板自带的这组显示值，进游戏也按这组跑——不会刷不出鸟。
func ApplyBird(data: Dictionary) -> void:
	if data.is_empty():
		return
	birdWaveMin.value = float(int(data.get(ConstDefine.FIELD_BIRD_WAVE_MIN, 1)))
	birdWaveMax.value = float(int(data.get(ConstDefine.FIELD_BIRD_WAVE_MAX, 3)))
	birdGapMin.value = float(data.get(ConstDefine.FIELD_BIRD_GAP_MIN, 0.0))
	birdGapMax.value = float(data.get(ConstDefine.FIELD_BIRD_GAP_MAX, 0.0))
	birdRestMin.value = float(int(data.get(ConstDefine.FIELD_BIRD_REST_MIN, 15)))
	birdRestMax.value = float(int(data.get(ConstDefine.FIELD_BIRD_REST_MAX, 60)))
	birdActiveSpin.value = float(int(data.get(ConstDefine.FIELD_BIRD_MAX_ACTIVE, 3)))
	birdSpeedSpin.value = float(data.get(ConstDefine.FIELD_BIRD_SPEED, 1.0))
	birdNightCheck.button_pressed = bool(data.get(ConstDefine.FIELD_BIRD_NIGHT_SPAWN, false))
	birdRainCheck.button_pressed = bool(data.get(ConstDefine.FIELD_BIRD_RAIN_SPAWN, true))
	var _shapes: Array = data.get(ConstDefine.FIELD_BIRD_SHAPES, [])
	for _id in birdShapeChecks.keys():
		var _check = birdShapeChecks[_id]
		if _check is CheckBox:
			(_check as CheckBox).button_pressed = _shapes.has(str(_id))
	SelectOptionMeta(birdChaseOption,
		str(data.get(ConstDefine.FIELD_BIRD_CHASE, FirstChaseId())))
	birdTracks = []
	var _tracks: Variant = data.get(ConstDefine.FIELD_BIRD_TRACKS, [])
	if _tracks is Array:
		for _rawTrack in _tracks:
			if _rawTrack is Dictionary and (_rawTrack as Dictionary).get("points", []) is Array:
				if ((_rawTrack as Dictionary).get("points") as Array).size() >= 2:
					birdTracks.append((_rawTrack as Dictionary).duplicate(true))
	RefreshTrackList()


## 随机模式：每个勾选的天气/天灾各一根条——左半段是频率（最小 5 天），右半段是持续/范围。
## 同一个种子摇出来的值永远一样，方便复现。
func RollWorldRandom() -> void:
	var _rng := RandomNumberGenerator.new()
	_rng.seed = weSeed
	for _id in weatherRows.keys():
		var _row: Dictionary = weatherRows[_id]
		if not (_row["lock"] as CheckBox).button_pressed:
			(_row["freq"] as HSlider).value = _rng.randi_range(5, 30)
		if not (_row["spanLock"] as CheckBox).button_pressed:
			(_row["span"] as HSlider).value = _rng.randi_range(1, 24)
		if _row.get("radius") != null and not (_row["radiusLock"] as CheckBox).button_pressed:
			(_row["radius"] as HSlider).value = _rng.randi_range(41, 100)
	for _id in disasterRows.keys():
		var _row: Dictionary = disasterRows[_id]
		if not (_row["lock"] as CheckBox).button_pressed:
			(_row["freq"] as HSlider).value = _rng.randi_range(5, 30)
		if not (_row["spanLock"] as CheckBox).button_pressed:
			(_row["span"] as HSlider).value = _rng.randi_range(1, 6)
	# 雷击几率 1%~25%：天灾，摇出来也该是低概率。
	if not rainThunderLock.button_pressed:
		rainThunderChance.value = _rng.randi_range(1, 25)
		UpdateThunderLabel()


## 每种天气/天灾一行：名字 + 频率条 + 持续/范围条；没勾选的那种整行收起。
func BuildRandomRows() -> void:
	for _index in range(WEATHER_IDS.size()):
		var _id: String = str(WEATHER_IDS[_index])
		# 雾的持续那根条按现实分钟读（11-04 用户口径：雾的时间不跟昼夜长短挂钩），
		# 其余几档照旧是游戏小时。
		var _spanSuffix := "分" if _id == "fog" else "时"
		var _row := MakeParamRow(WEATHER_NAMES[_index], "频", "续", "分", _spanSuffix, true)
		weatherParamList.add_child(_row["box"])
		weatherRows[_id] = _row
		var _check = rWeatherChecks.get(_id, null)
		if _check is CheckBox:
			var _box: Control = _row["box"]
			_box.visible = (_check as CheckBox).button_pressed
			(_check as CheckBox).toggled.connect(func(on: bool) -> void:
				if is_instance_valid(_box):
					_box.visible = on
				RefreshRainBlock())
	for _kind in DISASTER_KINDS:
		var _id := str(_kind["id"])
		var _row := MakeParamRow(str(_kind["name"]), "频", "围", "分", "格")
		disasterParamList.add_child(_row["box"])
		disasterRows[_id] = _row
		var _check = rDisasterChecks.get(_id, null)
		if _check is CheckBox:
			var _box: Control = _row["box"]
			_box.visible = (_check as CheckBox).button_pressed
			(_check as CheckBox).toggled.connect(func(on: bool) -> void:
				if is_instance_valid(_box):
					_box.visible = on)


func MakeParamRow(title: String, freqCaption: String, spanCaption: String,
		freqSuffix: String, spanSuffix: String, withRadius: bool = false) -> Dictionary:
	var _box := HBoxContainer.new()
	_box.add_theme_constant_override("separation", 3)
	var _lock := CheckBox.new()
	_lock.text = "固"
	_lock.tooltip_text = "固定：随机重摇时锁住频率"
	_box.add_child(_lock)
	var _nameLabel := TinyLabel(title)
	_nameLabel.custom_minimum_size = Vector2(42, 0)
	_box.add_child(_nameLabel)
	_box.add_child(TinyLabel(freqCaption))
	var _freq := HSlider.new()
	# 面板上直接用现实分钟：5～30 分钟。写盘时存分钟，运行时换算成游戏小时。
	_freq.min_value = 5
	_freq.max_value = 30
	_freq.step = 1
	_freq.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_freq.custom_minimum_size = Vector2(56, 0)
	_box.add_child(_freq)
	var _freqValue := TinyLabel("")
	_freqValue.custom_minimum_size = Vector2(40, 0)
	_freqValue.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_box.add_child(_freqValue)
	_box.add_child(TinyLabel(spanCaption))
	var _spanLock := CheckBox.new()
	_spanLock.text = "固"
	_spanLock.tooltip_text = "固定：随机重摇时锁住持续/范围"
	_box.add_child(_spanLock)
	var _span := HSlider.new()
	_span.min_value = 1
	# 天灾那根"围"是格数，1~6 格就够；天气的"续"是 1~24（游戏小时，雾按现实分钟）。
	_span.max_value = 6 if spanSuffix == "格" else 24
	_span.step = 1
	_span.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_span.custom_minimum_size = Vector2(56, 0)
	_box.add_child(_span)
	var _spanValue := TinyLabel("")
	_spanValue.custom_minimum_size = Vector2(40, 0)
	_spanValue.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_box.add_child(_spanValue)
	_freq.value_changed.connect(func(_value: float) -> void:
		_freqValue.text = "%d%s" % [int(_freq.value), freqSuffix])
	_span.value_changed.connect(func(_value: float) -> void:
		_spanValue.text = "%d%s" % [int(_span.value), spanSuffix])
	var _radius: HSlider = null
	var _radiusLock: CheckBox = null
	var _radiusValue: Label = null
	if withRadius:
		_box.add_child(TinyLabel("围"))
		_radiusLock = CheckBox.new()
		_radiusLock.text = "固"
		_radiusLock.tooltip_text = "固定：随机重摇时锁住范围"
		_box.add_child(_radiusLock)
		_radius = HSlider.new()
		# 最小覆盖 2 个 1920×1080 屏：两屏拼起来 3840×1080，外接圆半径 ≈1995 屏幕像素，
		# 换成世界像素再折成格子约 41 格；只能更大。
		_radius.min_value = 41
		_radius.max_value = 100
		_radius.step = 1
		_radius.value = 45
		_radius.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_radius.custom_minimum_size = Vector2(56, 0)
		_box.add_child(_radius)
		_radiusValue = TinyLabel("")
		_radiusValue.custom_minimum_size = Vector2(40, 0)
		_radiusValue.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_box.add_child(_radiusValue)
		_radius.value_changed.connect(func(_value: float) -> void:
			_radiusValue.text = "%d格" % int(_radius.value))
	return {
		"box": _box, "freq": _freq, "span": _span, "lock": _lock, "spanLock": _spanLock,
		"freqValue": _freqValue, "spanValue": _spanValue,
		"radius": _radius, "radiusLock": _radiusLock, "radiusValue": _radiusValue,
	}


func CollectRandomParams() -> Dictionary:
	var _weatherPool: Array = []
	var _weather: Dictionary = {}
	for _id in WEATHER_IDS:
		var _check = rWeatherChecks.get(_id, null)
		if not (_check is CheckBox) or not (_check as CheckBox).button_pressed:
			continue
		_weatherPool.append(_id)
		var _row: Dictionary = weatherRows.get(_id, {})
		if _row.is_empty():
			continue
		# 只有被「固」锁住的才是定死的数据，没锁的进游戏按种子重摇，不落盘。
		var _entry: Dictionary = {}
		if (_row["lock"] as CheckBox).button_pressed:
			_entry["intervalMinutes"] = int((_row["freq"] as HSlider).value)
		if (_row["spanLock"] as CheckBox).button_pressed:
			_entry["durationHours"] = int((_row["span"] as HSlider).value)
		if _row.get("radius") != null and (_row["radiusLock"] as CheckBox).button_pressed:
			_entry["radius"] = int((_row["radius"] as HSlider).value)
		_weather[_id] = _entry
	# 雷击只有一根条：每次闪电按这个几率决定劈不劈；锁住才写盘，否则进游戏按种子重摇。
	var _thunder: Dictionary = {}
	if rainThunderLock.button_pressed:
		_thunder["chance"] = snappedf(rainThunderChance.value / 100.0, 0.01)
	var _disasterPool: Array = []
	var _disaster: Dictionary = {}
	for _kind in DISASTER_KINDS:
		var _id := str(_kind["id"])
		var _check = rDisasterChecks.get(_id, null)
		if not (_check is CheckBox) or not (_check as CheckBox).button_pressed:
			continue
		_disasterPool.append(_id)
		var _row: Dictionary = disasterRows.get(_id, {})
		if _row.is_empty():
			continue
		var _entry: Dictionary = {}
		if (_row["lock"] as CheckBox).button_pressed:
			_entry["intervalMinutes"] = int((_row["freq"] as HSlider).value)
		if (_row["spanLock"] as CheckBox).button_pressed:
			_entry["radius"] = int((_row["span"] as HSlider).value)
		_disaster[_id] = _entry
	return {
		"weatherPool": _weatherPool, "weather": _weather, "thunder": _thunder,
		"disasterPool": _disasterPool, "disaster": _disaster,
	}


func ApplyRandomParams(params: Dictionary) -> void:
	if params.is_empty():
		return
	var _weatherPool: Array = params.get("weatherPool", [])
	for _id in rWeatherChecks.keys():
		var _check = rWeatherChecks[_id]
		if _check is CheckBox:
			(_check as CheckBox).button_pressed = _weatherPool.has(_id)
	var _weather: Dictionary = params.get("weather", {})
	for _id in _weather.keys():
		var _row: Dictionary = weatherRows.get(_id, {})
		if _row.is_empty():
			continue
		var _entry: Dictionary = _weather[_id]
		# 存档里有的才是锁死的；没有的保持种子摇出来的值。
		if _entry.has("intervalMinutes"):
			(_row["freq"] as HSlider).value = int(_entry["intervalMinutes"])
			(_row["lock"] as CheckBox).button_pressed = true
		elif _entry.has("intervalHours"):
			(_row["freq"] as HSlider).value = int(round(float(_entry["intervalHours"]) * 15.0 / 60.0))
			(_row["lock"] as CheckBox).button_pressed = true
		elif _entry.has("intervalDays"):
			(_row["freq"] as HSlider).value = mini(30, int(_entry["intervalDays"]) * 6)
			(_row["lock"] as CheckBox).button_pressed = true
		if _entry.has("durationHours"):
			(_row["span"] as HSlider).value = int(_entry["durationHours"])
			(_row["spanLock"] as CheckBox).button_pressed = true
		if _row.get("radius") != null and _entry.has("radius"):
			(_row["radius"] as HSlider).value = int(_entry["radius"])
			(_row["radiusLock"] as CheckBox).button_pressed = true
	var _disasterPool: Array = params.get("disasterPool", [])
	for _id in rDisasterChecks.keys():
		var _check = rDisasterChecks[_id]
		if _check is CheckBox:
			(_check as CheckBox).button_pressed = _disasterPool.has(_id)
	# 雷击几率：存档里有才是锁死的；没有就保持种子摇出来的那个值。
	var _thunder: Dictionary = params.get("thunder", {})
	if _thunder.has("chance"):
		rainThunderChance.value = roundf(clampf(float(_thunder["chance"]), 0.0, 1.0) * 100.0)
		rainThunderLock.button_pressed = true
	else:
		rainThunderLock.button_pressed = false
	UpdateThunderLabel()
	var _disaster: Dictionary = params.get("disaster", {})
	for _id in _disaster.keys():
		var _row: Dictionary = disasterRows.get(_id, {})
		if _row.is_empty():
			continue
		var _entry: Dictionary = _disaster[_id]
		if _entry.has("intervalMinutes"):
			(_row["freq"] as HSlider).value = int(_entry["intervalMinutes"])
			(_row["lock"] as CheckBox).button_pressed = true
		elif _entry.has("intervalHours"):
			(_row["freq"] as HSlider).value = int(round(float(_entry["intervalHours"]) * 15.0 / 60.0))
			(_row["lock"] as CheckBox).button_pressed = true
		elif _entry.has("intervalDays"):
			(_row["freq"] as HSlider).value = mini(30, int(_entry["intervalDays"]) * 6)
			(_row["lock"] as CheckBox).button_pressed = true
		if _entry.has("radius"):
			(_row["span"] as HSlider).value = int(_entry["radius"])
			(_row["spanLock"] as CheckBox).button_pressed = true


func CurrentWorldMode() -> String:
	if weModeOption.selected < 0:
		return "fixed"
	return str(weModeOption.get_item_metadata(weModeOption.selected))


## 随机和完全随机显示每种的参数条；固定模式收起它们露出几张表。
func ApplyWorldMode(mode: String) -> void:
	var _random := mode != "fixed"
	weRandomBlock.visible = _random
	var _blocks: Array = [disasterTitle, disasterPoolRow, timelineTools, timelineList,
		addTimeButton, weatherTitle, weatherList, addWeatherSetButton]
	for _node in _blocks:
		(_node as Control).visible = not _random
	RefreshRainBlock()


func ApplyWorldEvents(data: Dictionary) -> void:
	ClearChildren(timelineList)
	ClearChildren(weatherList)
	ClearChildren(gameEventList)
	var _mode := str(data.get("mode", "fullRandom"))
	SelectOptionMeta(weModeOption, _mode)
	weSeed = int(data.get("seed", 12345))
	ApplyWorldMode(_mode)
	ApplyRandomParams(data.get("randomParams", {}))
	ApplyFog(data.get(ConstDefine.FIELD_FOG, {}))
	ApplyBird(data.get(ConstDefine.FIELD_BIRD, {}))
	if data.is_empty():
		return
	var _disaster: Dictionary = data.get("disaster", {})
	var _pool: Array = _disaster.get("pool", [])
	quakeCheck.button_pressed = _pool.has("quake")
	volcanoCheck.button_pressed = _pool.has("volcano")
	typhoonCheck.button_pressed = _pool.has("typhoon")
	var _rain: Dictionary = data.get("rain", {})
	if _rain.has("lightRain") or _rain.has("moderateRain") or _rain.has("heavyRain"):
		ApplyRainEntry(_rain, "lightRain", rainSmallFlash, rainSmallThunder)
		ApplyRainEntry(_rain, "moderateRain", rainModerateFlash, rainModerateThunder)
		ApplyRainEntry(_rain, "heavyRain", rainHeavyFlash, rainHeavyThunder)
	else:
		# 旧数据：一个闪电名单 + 一个总开关，摊到三档上。
		var _lightning: Array = _rain.get("lightningIn", [])
		var _allow := bool(_rain.get("allowThunder", true))
		rainSmallFlash.button_pressed = _lightning.has("lightRain")
		rainSmallThunder.button_pressed = _lightning.has("lightRain") and _allow
		rainModerateFlash.button_pressed = _lightning.has("moderateRain")
		rainModerateThunder.button_pressed = _lightning.has("moderateRain") and _allow
		rainHeavyFlash.button_pressed = _lightning.has("heavyRain")
		rainHeavyThunder.button_pressed = _lightning.has("heavyRain") and _allow
	for _raw in _disaster.get("timeline", []):
		if _raw is Dictionary:
			AddTimeRow(int((_raw as Dictionary).get("day", 1)),
				(_raw as Dictionary).get("kinds", []))
	for _raw in data.get("weatherSets", []):
		if _raw is Dictionary:
			AddWeatherSet(_raw)
	for _raw in data.get("gameEvents", []):
		if _raw is Dictionary:
			AddGameEvent(_raw)
	RefreshRainBlock()


func CollectPool() -> Array:
	var _pool: Array = []
	if quakeCheck.button_pressed:
		_pool.append("quake")
	if volcanoCheck.button_pressed:
		_pool.append("volcano")
	if typhoonCheck.button_pressed:
		_pool.append("typhoon")
	return _pool


## 每档雨各自决定带不带闪电、带不带雷击，互不影响。
func CollectRain() -> Dictionary:
	return {
		"lightRain": {
			"lightning": rainSmallFlash.button_pressed,
			"thunder": rainSmallThunder.button_pressed,
		},
		"moderateRain": {
			"lightning": rainModerateFlash.button_pressed,
			"thunder": rainModerateThunder.button_pressed,
		},
		"heavyRain": {
			"lightning": rainHeavyFlash.button_pressed,
			"thunder": rainHeavyThunder.button_pressed,
		},
	}


func ApplyRainEntry(rain: Dictionary, id: String, flash: CheckBox, thunder: CheckBox) -> void:
	var _entry: Dictionary = rain.get(id, {})
	flash.button_pressed = bool(_entry.get("lightning", false))
	thunder.button_pressed = bool(_entry.get("thunder", false))


## 雨的参数栏只在"确实会下雨"的时候才露出来；不用雨就没有雷击这回事。
func RainInUse() -> bool:
	if CurrentWorldMode() != "fixed":
		for _id in RAIN_IDS:
			var _check = rWeatherChecks.get(_id, null)
			if _check is CheckBox and (_check as CheckBox).button_pressed:
				return true
		return false
	for _child in weatherList.get_children():
		for _entry in _child.get_meta("members", []):
			var _node = _entry["node"]
			if RAIN_IDS.has(str(_entry["id"])) and _node is CheckBox \
					and (_node as CheckBox).button_pressed:
				return true
	return false


func RefreshRainBlock() -> void:
	rainBlock.visible = RainInUse()


## 雷击几率条上的读数：百分比整数，跟滑条同步。
func UpdateThunderLabel() -> void:
	rainThunderValue.text = "%d%%" % int(rainThunderChance.value)


func ClearChildren(node: Node) -> void:
	for _child in node.get_children():
		node.remove_child(_child)
		_child.queue_free()


# ---------------------------------------------------------------- 天灾时刻

func AddTimeRow(day: int = 0, kinds: Array = []) -> Control:
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	timelineList.add_child(_row)
	var _daySpin := SpinBox.new()
	_daySpin.min_value = 1
	_daySpin.max_value = 9999
	_daySpin.custom_minimum_size = Vector2(66, 0)
	_daySpin.value = maxi(1, day)
	_row.add_child(_daySpin)
	_row.set_meta("day", _daySpin)
	var _boxes: Array = []
	for _kind in DISASTER_KINDS:
		var _check := CheckBox.new()
		_check.text = str(_kind["name"]).substr(0, 1)
		_check.tooltip_text = str(_kind["name"])
		_check.button_pressed = kinds.has(str(_kind["id"]))
		_row.add_child(_check)
		_boxes.append({"id": str(_kind["id"]), "node": _check})
	_row.set_meta("kinds", _boxes)
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_row):
			timelineList.remove_child(_row)
			_row.queue_free())
	_row.add_child(_remove)
	return _row


func CollectTimeline() -> Array:
	var _out: Array = []
	for _child in timelineList.get_children():
		if not (_child is HBoxContainer):
			continue
		var _row := _child as HBoxContainer
		var _dayNode = _row.get_meta("day", null)
		if not (_dayNode is SpinBox):
			continue
		var _kinds: Array = []
		for _entry in _row.get_meta("kinds", []):
			var _check = _entry["node"]
			if is_instance_valid(_check) and _check.button_pressed:
				_kinds.append(str(_entry["id"]))
		_out.append({"day": int((_dayNode as SpinBox).value), "kinds": _kinds})
	_out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["day"]) < int(b["day"]))
	return _out


func RandomTimeline() -> void:
	ClearChildren(timelineList)
	var _lo := int(timelineRangeMin.value)
	var _hi := int(timelineRangeMax.value)
	if _hi < _lo:
		_hi = _lo
	var _rng := RandomNumberGenerator.new()
	_rng.randomize()
	var _days: Array = []
	for _i in range(int(timelineCount.value)):
		_days.append(_rng.randi_range(_lo, _hi))
	_days.sort()
	for _day in _days:
		AddTimeRow(int(_day), [])


# ---------------------------------------------------------------- 天气集合

func AddWeatherSet(data: Dictionary = {}) -> void:
	var _panel := NewCard()
	weatherList.add_child(_panel)
	var _box: VBoxContainer = _panel.get_meta("box")
	var _nameRow := HBoxContainer.new()
	_box.add_child(_nameRow)
	var _nameEdit := LineEdit.new()
	_nameEdit.text = str(data.get("name", "新集合"))
	_nameEdit.placeholder_text = "集合名"
	_nameEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nameRow.add_child(_nameEdit)
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_panel):
			weatherList.remove_child(_panel)
			_panel.queue_free()
			RefreshRainBlock())
	_nameRow.add_child(_remove)

	var _modeRow := HBoxContainer.new()
	_modeRow.add_theme_constant_override("separation", 3)
	_box.add_child(_modeRow)
	_modeRow.add_child(TinyLabel("触发"))
	var _modeOption := OptionButton.new()
	_modeOption.add_item("时间轴", 0)
	_modeOption.set_item_metadata(0, "timeline")
	_modeOption.add_item("重复", 1)
	_modeOption.set_item_metadata(1, "repeat")
	SelectOptionMeta(_modeOption, str(data.get("mode", "timeline")))
	_modeRow.add_child(_modeOption)

	var _params := HBoxContainer.new()
	_params.add_theme_constant_override("separation", 3)
	_box.add_child(_params)
	var _dur := SpinWithLabel(_params, "持续", int(data.get("durationHours", 6)), 1, 72, 1)
	_params.add_child(TinyLabel("时"))
	var _radius := SpinWithLabel(_params, "范围", int(data.get("radius", 45)), 41, 100, 1)
	_params.add_child(TinyLabel("格"))

	var _timelineBlock := VBoxContainer.new()
	_timelineBlock.add_theme_constant_override("separation", 2)
	_box.add_child(_timelineBlock)
	_timelineBlock.add_child(TinyLabel("时间轴（游戏天）"))
	var _timelineBox := VBoxContainer.new()
	_timelineBox.add_theme_constant_override("separation", 2)
	_timelineBlock.add_child(_timelineBox)
	var _addDay := Button.new()
	_addDay.text = "+ 时刻"
	_addDay.pressed.connect(AddWeatherDay.bind(_timelineBox, 1))
	_timelineBlock.add_child(_addDay)

	var _repeatBlock := HBoxContainer.new()
	_repeatBlock.add_theme_constant_override("separation", 3)
	_box.add_child(_repeatBlock)
	var _repeatSpin := SpinWithLabel(_repeatBlock, "每", int(data.get("repeatDays", 12)), 1, 999, 1)
	_repeatBlock.add_child(TinyLabel("天"))

	var _members: Array = []
	var _chosen: Array = data.get("members", [])
	for _rowIndex in range(2):
		var _line := HBoxContainer.new()
		_line.add_theme_constant_override("separation", 2)
		_box.add_child(_line)
		for _column in range(4):
			var _index := _rowIndex * 4 + _column
			if _index >= WEATHER_IDS.size():
				break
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
	for _rawDay in data.get("timeline", []):
		AddWeatherDay(_timelineBox, int(_rawDay))
	ApplyWeatherMode(_modeOption, _timelineBlock, _repeatBlock)
	_modeOption.item_selected.connect(func(_index: int) -> void:
		ApplyWeatherMode(_modeOption, _timelineBlock, _repeatBlock))
	RefreshRainBlock()


func ApplyWeatherMode(modeOption: OptionButton, timelineBlock: Control,
		repeatBlock: Control) -> void:
	var _mode := "timeline"
	if modeOption.selected >= 0:
		_mode = str(modeOption.get_item_metadata(modeOption.selected))
	timelineBlock.visible = _mode != "repeat"
	repeatBlock.visible = _mode == "repeat"


func AddWeatherDay(box: VBoxContainer, day: int) -> void:
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	box.add_child(_row)
	var _spin := SpinBox.new()
	_spin.min_value = 1
	_spin.max_value = 9999
	_spin.value = maxi(1, day)
	_spin.custom_minimum_size = Vector2(66, 0)
	_row.add_child(_spin)
	_row.set_meta("day", _spin)
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_row):
			box.remove_child(_row)
			_row.queue_free())
	_row.add_child(_remove)


func CollectWeatherDays(timelineBox) -> Array:
	var _days: Array = []
	if not (timelineBox is VBoxContainer):
		return _days
	for _row in (timelineBox as VBoxContainer).get_children():
		var _spin = _row.get_meta("day", null)
		if _spin is SpinBox:
			_days.append(int((_spin as SpinBox).value))
	_days.sort()
	return _days


func CollectWeatherSets() -> Array:
	var _out: Array = []
	for _child in weatherList.get_children():
		if not (_child is PanelContainer):
			continue
		var _panel := _child as PanelContainer
		var _members: Array = []
		for _entry in _panel.get_meta("members", []):
			var _check = _entry["node"]
			if is_instance_valid(_check) and _check.button_pressed:
				_members.append(str(_entry["id"]))
		var _modeNode = _panel.get_meta("mode", null)
		var _mode := "timeline"
		if _modeNode is OptionButton and (_modeNode as OptionButton).selected >= 0:
			_mode = str((_modeNode as OptionButton).get_item_metadata(
				(_modeNode as OptionButton).selected))
		_out.append({
			"name": LineText(_panel.get_meta("name", null)),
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
	var _panel := NewCard()
	gameEventList.add_child(_panel)
	var _box: VBoxContainer = _panel.get_meta("box")
	var _nameRow := HBoxContainer.new()
	_box.add_child(_nameRow)
	var _nameEdit := LineEdit.new()
	_nameEdit.text = str(data.get("name", "新事件"))
	_nameEdit.placeholder_text = "事件名"
	_nameEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nameRow.add_child(_nameEdit)
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_panel):
			gameEventList.remove_child(_panel)
			_panel.queue_free())
	_nameRow.add_child(_remove)

	var _params := HBoxContainer.new()
	_params.add_theme_constant_override("separation", 3)
	_box.add_child(_params)
	var _days := SpinWithLabel(_params, "时限", int(data.get("days", 6)), 1, 999, 1)
	_params.add_child(TinyLabel("天"))
	var _condition := OptionButton.new()
	for _kind in CONDITION_KINDS:
		_condition.add_item(str(_kind["name"]))
		_condition.set_item_metadata(_condition.item_count - 1, str(_kind["id"]))
	SelectOptionMeta(_condition, str(data.get("condition", "none")))
	_params.add_child(_condition)

	var _paramEdit := LineEdit.new()
	_paramEdit.placeholder_text = "条件参数（如 12,30 或敌人 id）"
	_paramEdit.text = str(data.get("conditionParam", ""))
	_box.add_child(_paramEdit)

	var _graphRow := HBoxContainer.new()
	_box.add_child(_graphRow)
	_graphRow.add_child(TinyLabel("事件图"))
	var _graphOption := OptionButton.new()
	_graphOption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for _tag in DialogueTags():
		_graphOption.add_item(_tag)
	SelectText(_graphOption, str(data.get("graph", "")))
	_graphRow.add_child(_graphOption)

	_panel.set_meta("name", _nameEdit)
	_panel.set_meta("days", _days)
	_panel.set_meta("condition", _condition)
	_panel.set_meta("param", _paramEdit)
	_panel.set_meta("graph", _graphOption)


func CollectGameEvents() -> Array:
	var _out: Array = []
	for _child in gameEventList.get_children():
		if not (_child is PanelContainer):
			continue
		var _panel := _child as PanelContainer
		var _condition = _panel.get_meta("condition", null)
		var _graph = _panel.get_meta("graph", null)
		var _param = _panel.get_meta("param", null)
		var _conditionId := "none"
		if _condition is OptionButton and (_condition as OptionButton).selected >= 0:
			_conditionId = str((_condition as OptionButton).get_item_metadata(
				(_condition as OptionButton).selected))
		var _graphText := ""
		if _graph is OptionButton and (_graph as OptionButton).selected >= 0:
			_graphText = str((_graph as OptionButton).get_item_text((_graph as OptionButton).selected))
		_out.append({
			"name": LineText(_panel.get_meta("name", null)),
			"days": int(SpinValue(_panel.get_meta("days", null))),
			"condition": _conditionId,
			"conditionParam": str((_param as LineEdit).text) if _param is LineEdit else "",
			"graph": _graphText,
		})
	return _out


# ---------------------------------------------------------------- 交互参数

## 交互参数三块：建筑 / 宝箱 / 事件盒。只写地图 JSON，具体运行逻辑另接。
## 采集产出不在这里配：统一由数据编辑器的草药/伐木/「资源」表决定。
func CollectInteractables() -> Dictionary:
	return {
		"buildings": CollectBuildingRows(),
		"chests": CollectChestRows(),
		"eventBoxes": CollectEventBoxRows(),
	}


func ApplyInteractables(data: Dictionary) -> void:
	ClearChildren(buildingList)
	ClearChildren(chestList)
	ClearChildren(eventBoxList)
	for _raw in data.get("buildings", []):
		if _raw is Dictionary:
			AddBuildingRow(_raw)
	for _raw in data.get("chests", []):
		if _raw is Dictionary:
			AddChestRow(_raw)
	for _raw in data.get("eventBoxes", []):
		if _raw is Dictionary:
			AddEventBoxRow(_raw)


## 建筑交互行：建筑下拉 + ×；「进入」下面是场景清单（可多条）：
## 每条 = 场景模式（固定/随机）+ 场景下拉 + 锁 + ×。锁的具体逻辑后面补，先只记录数据。
func AddBuildingRow(data: Dictionary = {}) -> void:
	var _panel := NewCard()
	buildingList.add_child(_panel)
	var _box: VBoxContainer = _panel.get_meta("box")
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	_box.add_child(_row)
	var _building := OptionButton.new()
	_building.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_building.tooltip_text = "来自数据编辑器的建筑表。"
	FillOption(_building, BuildingRows(), str(data.get("buildingId", "")))
	_row.add_child(_building)
	AddRemoveButton(_row, _panel, buildingList)
	var _selectedId := SelectedOptionId(_building)
	var _defaults := BuildingDefault(_selectedId)
	var _sceneLine := HBoxContainer.new()
	_sceneLine.add_theme_constant_override("separation", 4)
	_box.add_child(_sceneLine)
	_sceneLine.add_child(TinyLabel("进入"))
	var _scenesBox := VBoxContainer.new()
	_scenesBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scenesBox.add_theme_constant_override("separation", 3)
	_sceneLine.add_child(_scenesBox)
	var _addScene := Button.new()
	_addScene.text = "+ 场景"
	_addScene.tooltip_text = "加一条进入场景；多条时具体进哪条由后续逻辑决定。"
	_sceneLine.add_child(_addScene)
	# 回填：优先读 scenes 数组；旧数据只有单条 scene_mode/scene_id，按一条显示。
	var _entries: Array = []
	var _rawScenes: Variant = data.get("scenes", [])
	if _rawScenes is Array:
		for _raw in _rawScenes:
			if _raw is Dictionary:
				_entries.append(_raw)
	if _entries.is_empty():
		var _modeId := str(data.get("sceneMode", ""))
		if _modeId.is_empty():
			_modeId = str(_defaults.get("sceneMode", "fixed"))
		var _sceneId := str(data.get("sceneId", ""))
		if _sceneId.is_empty():
			_sceneId = str(_defaults.get("sceneId", ""))
		_entries.append({"mode": _modeId, "sceneId": _sceneId, "locked": false})
	for _raw in _entries:
		AddSceneRow(_scenesBox, _raw)
	_addScene.pressed.connect(func() -> void:
		AddSceneRow(_scenesBox, {
			"mode": str(_defaults.get("sceneMode", "fixed")),
			"sceneId": str(_defaults.get("sceneId", "")),
			"locked": false,
		}))
	_panel.set_meta("building", _building)
	_panel.set_meta("scenesBox", _scenesBox)


## 「进入」场景的一条：模式 + 场景/地图 + 锁 + 删除。模式切换时场景下拉重新扫目录。
func AddSceneRow(parent: VBoxContainer, data: Dictionary) -> void:
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	parent.add_child(_row)
	var _mode := OptionButton.new()
	_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var _modeId := str(data.get("mode", data.get("sceneMode", "fixed")))
	FillOption(_mode, SCENE_MODES, _modeId, true)
	_row.add_child(_mode)
	var _scene := OptionButton.new()
	_scene.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scene.tooltip_text = "固定场景扫描 Assets/Resources/Scene/Room/ 下的 tscn；随机场景扫描 Assets/Resources/MapData/ 下的地图。"
	FillScenePicker(_scene, _modeId, str(data.get("sceneId", "")))
	_row.add_child(_scene)
	var _lock := CheckBox.new()
	_lock.text = "锁"
	_lock.tooltip_text = "锁的具体逻辑后面补；先只记录数据。"
	_lock.set_pressed_no_signal(bool(data.get("locked", false)))
	_row.add_child(_lock)
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_row):
			parent.remove_child(_row)
			_row.queue_free())
	_row.add_child(_remove)
	_mode.item_selected.connect(func(_index: int) -> void:
		FillScenePicker(_scene, SelectedOptionId(_mode), SelectedOptionId(_scene)))
	_row.set_meta("mode", _mode)
	_row.set_meta("scene", _scene)
	_row.set_meta("lock", _lock)


## 宝箱交互行：宝箱下拉（基础数据与默认奖励都来自数据编辑器）+ ×；数量；可选「奖励」清单。
## 奖励清单空 = 读宝箱表里的奖励规则；加了条目 = 覆盖奖励（名称/图标等基础数据仍从宝箱表取）。
func AddChestRow(data: Dictionary = {}) -> void:
	var _panel := NewCard()
	chestList.add_child(_panel)
	var _box: VBoxContainer = _panel.get_meta("box")
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	_box.add_child(_row)
	var _chest := OptionButton.new()
	_chest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chest.tooltip_text = "来自数据编辑器的宝箱表；奖励规则也在宝箱表里。"
	FillOption(_chest, ChestRows(), str(data.get("chestId", "")))
	_row.add_child(_chest)
	AddRemoveButton(_row, _panel, chestList)
	var _row2 := HBoxContainer.new()
	_row2.add_theme_constant_override("separation", 4)
	_box.add_child(_row2)
	var _count := SpinWithLabel(_row2, "数量", int(data.get("count", 1)), 0, 999, 1)
	_count.tooltip_text = "这张图里这种宝箱出现几个；0 = 不出现。"
	var _row3 := HBoxContainer.new()
	_row3.add_theme_constant_override("separation", 4)
	_box.add_child(_row3)
	var _rewardLabel := TinyLabel("奖励")
	_rewardLabel.tooltip_text = "不添加 = 读宝箱表的奖励；加了条目就覆盖奖励（宝箱基础数据仍从宝箱表取）。"
	_row3.add_child(_rewardLabel)
	var _rewardsBox := VBoxContainer.new()
	_rewardsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rewardsBox.add_theme_constant_override("separation", 3)
	_row3.add_child(_rewardsBox)
	var _addReward := Button.new()
	_addReward.text = "+ 奖励"
	_addReward.tooltip_text = "加一条奖励物品；有奖励条目时不再读宝箱表的奖励规则。"
	_row3.add_child(_addReward)
	var _rawRewards: Variant = data.get("rewards", [])
	if _rawRewards is Array:
		for _raw in _rawRewards:
			if _raw is Dictionary:
				AddChestRewardRow(_rewardsBox, _raw)
	_addReward.pressed.connect(func() -> void: AddChestRewardRow(_rewardsBox, {}))
	_panel.set_meta("chest", _chest)
	_panel.set_meta("count", _count)
	_panel.set_meta("rewardsBox", _rewardsBox)


## 「奖励」一条：物品下拉（数据编辑器物品表）+ 数量 + 删除。
## 存盘口径和采集奖励一致：{"Type":"item","Id":物品id,"Value":数量}，运行时直接复用发奖器。
func AddChestRewardRow(parent: VBoxContainer, data: Dictionary) -> void:
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	parent.add_child(_row)
	var _item := OptionButton.new()
	_item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_item.tooltip_text = "奖励物品，来自数据编辑器的物品表。"
	FillOption(_item, ItemRows(), str(data.get("Id", data.get("item", ""))))
	_row.add_child(_item)
	var _num := SpinBox.new()
	_num.min_value = 1
	_num.max_value = 999
	_num.value = maxi(1, int(data.get("Value", data.get("count", 1))))
	_num.custom_minimum_size = Vector2(56, 0)
	_row.add_child(_num)
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_row):
			parent.remove_child(_row)
			_row.queue_free())
	_row.add_child(_remove)
	_row.set_meta("item", _item)
	_row.set_meta("num", _num)


func CollectChestRows() -> Array:
	var _out: Array = []
	for _child in chestList.get_children():
		if not (_child is PanelContainer):
			continue
		var _panel := _child as PanelContainer
		var _chest := SelectedOptionId(_panel.get_meta("chest", null))
		if _chest.is_empty():
			continue
		var _rewards: Array = []
		var _rewardsBox: Variant = _panel.get_meta("rewardsBox", null)
		if _rewardsBox is VBoxContainer:
			for _raw in (_rewardsBox as VBoxContainer).get_children():
				if not (_raw is HBoxContainer) or not (_raw as HBoxContainer).has_meta("item"):
					continue
				var _rewardRow := _raw as HBoxContainer
				var _itemId := SelectedOptionId(_rewardRow.get_meta("item", null))
				if _itemId.is_empty():
					continue
				_rewards.append({
					"Type": "item",
					"Id": _itemId,
					"Value": maxi(1, int(SpinValue(_rewardRow.get_meta("num", null)))),
				})
		var _entry := {
			"chestId": _chest,
			"count": int(SpinValue(_panel.get_meta("count", null))),
		}
		# 奖励空着不写键：运行时读宝箱表的奖励规则（不覆盖）。
		if not _rewards.is_empty():
			_entry["rewards"] = _rewards
		_out.append(_entry)
	return _out


## 建筑行采集：scenes 数组（模式/场景/锁）+ 首条兼容旧字段 scene_mode/scene_id（运行时先认这两个）。
func CollectBuildingRows() -> Array:
	var _out: Array = []
	for _child in buildingList.get_children():
		if not (_child is PanelContainer):
			continue
		var _panel := _child as PanelContainer
		var _building := SelectedOptionId(_panel.get_meta("building", null))
		if _building.is_empty():
			continue
		var _scenes: Array = []
		var _scenesBox: Variant = _panel.get_meta("scenesBox", null)
		if _scenesBox is VBoxContainer:
			for _raw in (_scenesBox as VBoxContainer).get_children():
				if not (_raw is HBoxContainer) or not (_raw as HBoxContainer).has_meta("mode"):
					continue
				var _row := _raw as HBoxContainer
				var _lock := _row.get_meta("lock", null)
				_scenes.append({
					"mode": SelectedOptionId(_row.get_meta("mode", null)),
					"sceneId": SelectedOptionId(_row.get_meta("scene", null)),
					"locked": bool((_lock as CheckBox).button_pressed) if _lock is CheckBox else false,
				})
		var _entry := {
			"buildingId": _building,
			"scenes": _scenes,
		}
		if not _scenes.is_empty():
			_entry["sceneMode"] = str((_scenes[0] as Dictionary).get("mode", ""))
			_entry["sceneId"] = str((_scenes[0] as Dictionary).get("sceneId", ""))
		_out.append(_entry)
	return _out


func AddEventBoxRow(data: Dictionary = {}) -> void:
	var _panel := NewCard()
	eventBoxList.add_child(_panel)
	var _box: VBoxContainer = _panel.get_meta("box")
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	_box.add_child(_row)
	var _event := OptionButton.new()
	_event.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_event.tooltip_text = "来自事件编辑器的对话图；接触盒子直接触发。"
	FillOption(_event, DialogueTagRows(), str(data.get("eventId", "")))
	_row.add_child(_event)
	AddRemoveButton(_row, _panel, eventBoxList)
	var _row2 := HBoxContainer.new()
	_row2.add_theme_constant_override("separation", 4)
	_box.add_child(_row2)
	_row2.add_child(TinyLabel("布置"))
	var _mode := OptionButton.new()
	_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	FillOption(_mode, EVENT_BOX_MODES, str(data.get("placement", "random")), true)
	_row2.add_child(_mode)
	var _count := SpinWithLabel(_row2, "数量", int(data.get("count", 1)), 1, 99, 1)
	_count.tooltip_text = "随机生成=按数量随机落点；固定布置=必出这么多，位置仍随机。接触即触发。"
	_panel.set_meta("event", _event)
	_panel.set_meta("mode", _mode)
	_panel.set_meta("count", _count)


## 固定场景扫 Room 文件夹；随机场景扫 MapData 文件夹。每次切换模式都重新扫，
## 新加的房间 tscn / 新保存的地图会直接出现在下拉里。
func FillScenePicker(picker: OptionButton, modeId: String, selectedId: String) -> void:
	FillOption(picker, SceneRows(modeId), selectedId)
	if picker.selected < 0 and picker.item_count > 0:
		picker.select(0)


func SceneRows(modeId: String) -> Array:
	if modeId == "random":
		return MapFileRows()
	return RoomFileRows()


func RoomFileRows() -> Array:
	var _rows: Array = []
	var _dir := DirAccess.open(ROOM_DIR)
	if _dir == null:
		return _rows
	for _file in _dir.get_files():
		if _file.get_extension().to_lower() != "tscn":
			continue
		_rows.append({
			"id": ROOM_DIR.path_join(_file),
			"name": _file.get_basename(),
		})
	_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("name", "")) < str(b.get("name", "")))
	return _rows


func MapFileRows() -> Array:
	var _rows: Array = []
	var _dir := DirAccess.open(SAVE_DIR)
	if _dir == null:
		return _rows
	for _file in _dir.get_files():
		if _file.get_extension().to_lower() != "json" or _file == "current.json":
			continue
		var _path := SAVE_DIR.path_join(_file)
		var _display := _file.get_basename()
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if _parsed is Dictionary:
			var _mapName := str((_parsed as Dictionary).get("name", ""))
			var _mapId := str((_parsed as Dictionary).get("id", ""))
			if not _mapName.is_empty():
				_display = _mapName
			elif not _mapId.is_empty():
				_display = _mapId
		_rows.append({"id": _path, "name": _display})
	_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("name", "")) < str(b.get("name", "")))
	return _rows


func CollectEventBoxRows() -> Array:
	var _out: Array = []
	for _child in eventBoxList.get_children():
		if not (_child is PanelContainer):
			continue
		var _panel := _child as PanelContainer
		var _event := SelectedOptionId(_panel.get_meta("event", null))
		if _event.is_empty():
			continue
		_out.append({
			"eventId": _event,
			"placement": SelectedOptionId(_panel.get_meta("mode", null)),
			"count": int(SpinValue(_panel.get_meta("count", null))),
		})
	return _out


## 数据编辑器新表只读一次：建筑表、宝箱表、物品表。
func BuildingRows() -> Array:
	if buildingsLoaded:
		return buildings
	buildingsLoaded = true
	buildings = JsonRows(BUILDINGS_PATH)
	if buildings.is_empty():
		var _keys: Array = ADVENTURE_MODEL_DEFINE.CITY_BUILDINGS.duplicate()
		_keys.append("shrine")
		for _key in _keys:
			buildings.append({
				"id": _key,
				"name": str(ADVENTURE_MODEL_DEFINE.CITY_BUILDING_NAMES.get(_key, _key)),
				"variant": _key,
				"sceneMode": "fixed",
				"sceneId": "",
			})
		buildings.append({
			"id": "town",
			"name": "城堡",
			"variant": "town",
			"sceneMode": "fixed",
			"sceneId": "",
		})
	return buildings


func ChestRows() -> Array:
	if chestsLoaded:
		return chests
	chestsLoaded = true
	chests = JsonRows(CHESTS_PATH)
	if chests.is_empty():
		chests = [
			{"id": "goldChest", "name": "黄金宝箱"},
			{"id": "randomChest", "name": "随机宝箱"},
		]
	return chests


func ItemRows() -> Array:
	if itemsLoaded:
		return items
	itemsLoaded = true
	items = JsonRows(ITEMS_PATH)
	return items


## 挖掘类型：读数据编辑器的挖掘表，只取启用需要的 tag/名称。加载失败返回空表，面板显示提示。
func DigTypeRows() -> Array:
	if digTypesLoaded:
		return digTypes
	digTypesLoaded = true
	digTypes = JsonRows(DIG_TYPES_PATH)
	return digTypes


func JsonRows(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (_parsed is Array):
		return []
	var _rows: Array = []
	for _raw in _parsed:
		if _raw is Dictionary:
			var _key := str((_raw as Dictionary).get("tag", (_raw as Dictionary).get("id", "")))
			if not _key.is_empty():
				_rows.append(_raw)
	return _rows


func DialogueTagRows() -> Array:
	var _rows: Array = []
	for _tag in DialogueTags():
		_rows.append({"id": str(_tag), "name": str(_tag)})
	return _rows


## rows 是“数据行”时按 tag → 名称 → id 取键；是常量选项表（SCENE_MODES 等）时直接用 id。
func FillOption(option: OptionButton, rows: Array, selectedId: String, idIsKey: bool = false) -> void:
	option.clear()
	for _raw in rows:
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		var _id := str(_row.get("id", "")).strip_edges() if idIsKey else RowIdentity(_row)
		if _id.is_empty():
			_id = RowIdentity(_row)
		option.add_item(str(_row.get("name", _id)))
		option.set_item_metadata(option.item_count - 1, _id)
	SelectOptionMeta(option, selectedId)
	if option.selected < 0 and option.item_count > 0:
		option.select(0)


## 数据行的身份键：tag；tag 为空就取名称（保存时 tag 会被补成名称）。
## 不再拼 id：id 只是行号，拼进来等于把引用绑在行序上。
## 只有常量选项行（SCENE_MODES 这类，既无 tag 也无 name）才用 id，见 _option_row_key。
func RowIdentity(row: Dictionary) -> String:
	var _tagText := str(row.get("tag", "")).strip_edges()
	if not _tagText.is_empty():
		return _tagText
	return str(row.get("name", "")).strip_edges()


## 下拉选项的键：数据行用 tag/名称；常量选项行（只有 id）才用 id。
func OptionRowKey(row: Dictionary) -> String:
	var _key := RowIdentity(row)
	if not _key.is_empty():
		return _key
	return str(row.get("id", "")).strip_edges()


func SelectedOptionId(option: Variant) -> String:
	if option is OptionButton and (option as OptionButton).selected >= 0:
		return str((option as OptionButton).get_item_metadata((option as OptionButton).selected))
	return ""


func BuildingDefault(buildingId: String) -> Dictionary:
	for _raw in BuildingRows():
		if _raw is Dictionary and RowIdentity(_raw as Dictionary) == buildingId:
			return _raw as Dictionary
	var _rows := BuildingRows()
	if _rows.is_empty():
		return {}
	return _rows[0] as Dictionary


func AddRemoveButton(row: HBoxContainer, panel: PanelContainer, list: VBoxContainer) -> void:
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(panel):
			list.remove_child(panel)
			panel.queue_free())
	row.add_child(_remove)


# ---------------------------------------------------------------- 怪物生成模式

## 三档下拉：random / partial / fixed，item metadata 存的是稳定 id，写盘直接用它。
## 清单区块随档位显示/隐藏，但切换只改可见性，已经填好的行不清空。
func SetupContentModeUi() -> void:
	monsterModeOption.clear()
	for _mode in CONTENT_MODES:
		var _index := monsterModeOption.item_count
		monsterModeOption.add_item(str(_mode["name"]), _index)
		monsterModeOption.set_item_metadata(_index, str(_mode["id"]))
	SelectOptionMeta(monsterModeOption, "random")
	monsterModeOption.item_selected.connect(func(_index: int) -> void:
		ApplyContentMode(CurrentContentMode()))
	addFixedMonsterButton.pressed.connect(AddFixedMonsterRow.bind({}))
	addMonsterRosterButton.pressed.connect(AddRosterRow.bind({}))
	ApplyContentMode(CurrentContentMode())


func CurrentContentMode() -> String:
	if monsterModeOption.selected < 0:
		return "random"
	return str(monsterModeOption.get_item_metadata(monsterModeOption.selected))


## 随机档只按公式摇，两份清单都用不上，所以随机档把两个清单区块一起收起；
## 部分随机/固定档才露出来。隐藏不清空已填的行，切回原档还在。
func ApplyContentMode(mode: String) -> void:
	monsterRosterBlock.visible = mode != "random"
	fixedMonsterBlock.visible = mode != "random"


## 回读：旧地图没有 content_mode / fixed_monsters / monster_density / monster_roster
## 就按 random + 空清单 + 密度 1.0 + 允许怪不限，面板保持默认显示。
func ApplyContentModeData(data: Dictionary) -> void:
	SelectOptionMeta(monsterModeOption, str(data.get("contentMode", "random")))
	ApplyContentMode(CurrentContentMode())
	ClearChildren(fixedMonsterList)
	for _raw in data.get("fixedMonsters", []):
		if _raw is Dictionary:
			AddFixedMonsterRow(_raw)
	var _density := clampf(float(data.get("monsterDensity", 1.0)), 0.0, 4.0)
	monsterDensitySlider.value = _density * 100.0
	UpdateDensityLabel()
	# 默认刷新频率：旧模板没有这个键 = 不补（0）。
	monsterRespawnSpin.set_value_no_signal(float(maxi(0, int(data.get("monsterRespawnDays", 0)))))
	# 单区基数：旧模板没有这个键 = 2（与公式原口径一致）。
	monsterBaseSpin.set_value_no_signal(float(maxi(0, int(data.get("monsterBase", 2)))))
	# 遭遇回合上限：旧模板没有这个键 = 不限（0）。
	monsterBattleRoundSpin.set_value_no_signal(float(maxi(0, int(data.get("monsterBattleRounds", 0)))))
	ApplyRosterData(data.get("monsterRoster", []))


## 一支必刷怪 = 敌人下拉（显示 name、metadata 存 id）+ 等级区间 + 数量区间 + 删除按钮。
## 等级和数量都是生成时在 [min,max] 里摇的区间，不是固定整数。
func AddFixedMonsterRow(data: Dictionary = {}) -> Control:
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 3)
	fixedMonsterList.add_child(_row)
	var _enemy := EnemyDropdown(str(data.get("enemyId", "")))
	_row.add_child(_enemy)
	_row.add_child(TinyLabel("级"))
	var _levelMin := RangeSpin(data, "level", "min", "level")
	var _levelMax := RangeSpin(data, "level", "max", "level")
	_row.add_child(_levelMin)
	_row.add_child(TinyLabel("~"))
	_row.add_child(_levelMax)
	_row.add_child(TinyLabel("只"))
	var _countMin := RangeSpin(data, "count", "min", "count")
	var _countMax := RangeSpin(data, "count", "max", "count")
	_row.add_child(_countMin)
	_row.add_child(TinyLabel("~"))
	_row.add_child(_countMax)
	# 行级刷新频率（天）：留 0 = 跟随模板默认频率。
	var _respawn := RespawnSpin(maxi(0, int(data.get("respawnDays", 0))))
	_row.add_child(_respawn)
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_row):
			fixedMonsterList.remove_child(_row)
			_row.queue_free())
	_row.add_child(_remove)
	_row.set_meta("enemy", _enemy)
	_row.set_meta("levelMin", _levelMin)
	_row.set_meta("levelMax", _levelMax)
	_row.set_meta("countMin", _countMin)
	_row.set_meta("countMax", _countMax)
	_row.set_meta("respawn", _respawn)
	return _row


## 允许怪清单一行 = 敌人下拉 + 等级区间 + 数量区间 + 删除；清单为空 = 不限。
## 和游戏事件一样靠下面的「+ 允许怪」按钮逐条加，不再铺一遍全怪让勾选。
func AddRosterRow(data: Dictionary = {}) -> Control:
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 3)
	monsterRosterList.add_child(_row)
	var _enemy := EnemyDropdown(str(data.get("enemyId", "")))
	_row.add_child(_enemy)
	_row.add_child(TinyLabel("级"))
	var _levelMin := RangeSpin(data, "level", "min", "level")
	var _levelMax := RangeSpin(data, "level", "max", "level")
	_row.add_child(_levelMin)
	_row.add_child(TinyLabel("~"))
	_row.add_child(_levelMax)
	_row.add_child(TinyLabel("只"))
	var _countMin := RangeSpin(data, "count", "min", "count")
	var _countMax := RangeSpin(data, "count", "max", "count")
	_row.add_child(_countMin)
	_row.add_child(TinyLabel("~"))
	_row.add_child(_countMax)
	# 行级刷新频率（天）：留 0 = 跟随模板默认频率。
	var _respawn := RespawnSpin(maxi(0, int(data.get("respawnDays", 0))))
	_row.add_child(_respawn)
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_row):
			monsterRosterList.remove_child(_row)
			_row.queue_free())
	_row.add_child(_remove)
	_row.set_meta("enemy", _enemy)
	_row.set_meta("levelMin", _levelMin)
	_row.set_meta("levelMax", _levelMax)
	_row.set_meta("countMin", _countMin)
	_row.set_meta("countMax", _countMax)
	_row.set_meta("respawn", _respawn)
	return _row


## 敌人下拉：显示名、metadata 存 id；表里没有的 id 也留一行，免得保存时被悄悄换成第一只。
func EnemyDropdown(wantedId: String) -> OptionButton:
	var _enemy := OptionButton.new()
	_enemy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for _entry in EnemyList():
		var _index := _enemy.item_count
		_enemy.add_item(str(_entry["name"]), _index)
		_enemy.set_item_metadata(_index, str(_entry["id"]))
	SelectOptionMeta(_enemy, wantedId)
	# OptionButton 加第一项时会自动选中 0，所以不能只看 selected < 0，要核对 metadata。
	var _found := (_enemy.selected >= 0
		and str(_enemy.get_item_metadata(_enemy.selected)) == wantedId)
	if not _found:
		var _placeholder := wantedId if not wantedId.is_empty() else "（未选）"
		_enemy.add_item(_placeholder, _enemy.item_count)
		_enemy.set_item_metadata(_enemy.item_count - 1, wantedId)
		_enemy.select(_enemy.item_count - 1)
	return _enemy


## 区间的一头（field=level/count，part=min/max）；旧存档只有单值字段时两端都退回那个值。
func RangeSpin(data: Dictionary, field: String, part: String, legacyKey: String) -> SpinBox:
	var _legacy := maxi(1, int(data.get(legacyKey, 1)))
	var _value := int(data.get(field + part.capitalize(), _legacy))
	if part == "max":
		_value = maxi(_value, int(data.get(field + "Min", _legacy)))
	var _spin := SpinBox.new()
	_spin.min_value = 1
	_spin.max_value = 99
	_spin.step = 1
	_spin.value = clampi(_value, 1, 99)
	_spin.custom_minimum_size = Vector2(52, 0)
	return _spin


## 行级刷新频率（天）：0 = 跟随模板默认；模板默认也是 0 时 = 不补。
func RespawnSpin(valueDays: int) -> SpinBox:
	var _spin := SpinBox.new()
	_spin.min_value = 0
	_spin.max_value = 365
	_spin.step = 1
	_spin.value = float(maxi(0, valueDays))
	_spin.suffix = "天"
	_spin.custom_minimum_size = Vector2(72, 0)
	_spin.tooltip_text = "刷新频率（天）：死亡后隔几天补回；0 = 跟随模板默认频率"
	return _spin


## 行上的刷新频率：行没带这个控件（不会发生）或值 0 都算跟默认。
func RowRespawnDays(row: HBoxContainer) -> int:
	var _spin = row.get_meta("respawn", null)
	if not (_spin is SpinBox):
		return 0
	return maxi(0, int((_spin as SpinBox).value))


## 回读：清单里有谁就逐条加回来；旧存档只有 level 的按 min=max=level 处理。
func ApplyRosterData(raw: Variant) -> void:
	ClearChildren(monsterRosterList)
	if raw is Array:
		for _entry in raw:
			if _entry is Dictionary:
				AddRosterRow(_entry)


func UpdateDensityLabel() -> void:
	monsterDensityValue.text = "%d%%" % int(round(monsterDensitySlider.value))


# ---------------------------------------------------------------- 挖掘（类型来自数据编辑器，这里只配数量口径）

## 每种挖掘类型一行：启用勾选 + 固定/密度下拉 + 数值框。
## 固定 = 本图精确数量；密度 = 每多少格陆地一个，和公式怪同一套区缩放。
func BuildDigRows(data: Dictionary) -> void:
	ClearChildren(digList)
	var _types := DigTypeRows()
	if _types.is_empty():
		var _empty := Label.new()
		_empty.text = "没有挖掘类型；先在数据编辑器「挖掘」表里配置。"
		_empty.add_theme_font_size_override("font_size", 11)
		digList.add_child(_empty)
		return
	var _saved: Dictionary = {}
	var _rawSaved: Variant = data.get("dig", {})
	if _rawSaved is Dictionary:
		_saved = _rawSaved
	elif _rawSaved is Array:
		# 兼容早期直接存数组的模板：当成固定数量列表。
		for _raw in _rawSaved:
			if _raw is Dictionary:
				var _row: Dictionary = _raw
				_saved[str(_row.get("type", ""))] = _row
	for _raw in _types:
		if not (_raw is Dictionary):
			continue
		var _typeRow: Dictionary = _raw
		# 类型键与编辑器/运行时同口径：tag → 名称 → id（tag 为空时取名字，不取行号）。
		var _typeId := RowIdentity(_typeRow)
		if _typeId.is_empty():
			continue
		var _entry: Variant = _saved.get(_typeId, null)
		var _entryRow: Dictionary = _entry if _entry is Dictionary else {}
		AddDigRow(_typeId, str(_typeRow.get("name", _typeId)), _entryRow)


func AddDigRow(typeId: String, displayName: String, data: Dictionary) -> Control:
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	digList.add_child(_row)
	var _check := CheckBox.new()
	_check.text = displayName
	_check.button_pressed = data.has("mode")
	_check.tooltip_text = "勾选 = 这张图允许出现这种挖掘点"
	_row.add_child(_check)
	var _mode := OptionButton.new()
	_mode.add_item("固定", 0)
	_mode.set_item_metadata(0, "fixed")
	_mode.add_item("密度", 1)
	_mode.set_item_metadata(1, "density")
	SelectOptionMeta(_mode, str(data.get("mode", "density")))
	_row.add_child(_mode)
	var _value := SpinBox.new()
	_value.min_value = 0
	_value.max_value = 9999
	_value.step = 1
	_value.rounded = true
	_value.custom_minimum_size = Vector2(76, 0)
	var _modeId := str(data.get("mode", "density"))
	var _rawCount: Variant = data.get("count", data.get("density", 1))
	_value.value = maxf(0.0, float(_rawCount))
	ApplyDigValueHint(_value, str(_mode.get_item_metadata(maxi(_mode.selected, 0))))
	_value.tooltip_text = "勾选后这张图才出这种挖掘点"
	_row.add_child(_value)
	# 一行字把当前值换算成“本图大约几处”，避免把密度 1 误读成全图只有 1 个。
	var _estimate := Label.new()
	_estimate.add_theme_font_size_override("font_size", 11)
	_estimate.modulate = Color(1, 1, 1, 0.72)
	_row.add_child(_estimate)
	var _refreshEstimate := func() -> void:
		_estimate.text = DigEstimateText(str(_mode.get_item_metadata(maxi(_mode.selected, 0))), int(roundf(_value.value)))
	_value.value_changed.connect(func(_v: float) -> void: _refreshEstimate.call())
	_refreshEstimate.call()
	_check.toggled.connect(func(on: bool) -> void:
		_mode.disabled = not on
		_value.editable = on
		if not on:
			_row.set_meta("disabledByUser", true)
		else:
			_row.set_meta("disabledByUser", false)
	)
	_mode.item_selected.connect(func(index: int) -> void:
		ApplyDigValueHint(_value, str(_mode.get_item_metadata(index)))
		_refreshEstimate.call())
	_mode.disabled = not _check.button_pressed
	_value.editable = _check.button_pressed
	_row.set_meta("typeId", typeId)
	_row.set_meta("check", _check)
	_row.set_meta("mode", _mode)
	_row.set_meta("value", _value)
	return _row


func ApplyDigValueHint(value: SpinBox, modeId: String) -> void:
	if modeId == "fixed":
		value.suffix = "处"
	else:
		value.suffix = "处/区"


## 把当前数量口径换算成人能读的一句话：固定直接报总数，密度按当前区域数估算。
func DigEstimateText(modeId: String, amount: int) -> String:
	if amount <= 0:
		return "本图不出"
	if modeId == "fixed":
		return "全图 %d 处" % amount
	var _zones := maxi(1, (map.get("zones", []) as Array).size())
	return "约 %d 处（%d 区 × 每区 %d 处）" % [amount * _zones, _zones, amount]


## 只收勾选的行；固定写 count，密度写 density。没勾的类型不落盘。
func CollectDig() -> Dictionary:
	var _out: Dictionary = {}
	for _child in digList.get_children():
		if not (_child is HBoxContainer):
			continue
		var _row := _child as HBoxContainer
		var _check = _row.get_meta("check", null)
		if not (_check is CheckBox) or not (_check as CheckBox).button_pressed:
			continue
		var _typeId := str(_row.get_meta("typeId", ""))
		if _typeId.is_empty():
			continue
		var _modeOption = _row.get_meta("mode", null)
		var _valueSpin = _row.get_meta("value", null)
		var _mode := "density"
		if _modeOption is OptionButton and (_modeOption as OptionButton).selected >= 0:
			_mode = str((_modeOption as OptionButton).get_item_metadata((_modeOption as OptionButton).selected))
		var _amount := 0
		if _valueSpin is SpinBox:
			_amount = maxi(0, int(roundf((_valueSpin as SpinBox).value)))
		_out[_typeId] = {"mode": _mode, "count": _amount}
	return _out


## 回读：模板里存的 dig 字典逐类型回填；旧模板没有就全部默认不勾。
func ApplyDigData(data: Dictionary) -> void:
	BuildDigRows(data)


## 只收选了怪的行；敌人 id 为空的行跳过，重复的 id 只留第一条。
func CollectMonsterRoster() -> Array:
	var _out: Array = []
	var _seen: Dictionary = {}
	for _child in monsterRosterList.get_children():
		if not (_child is HBoxContainer):
			continue
		var _row := _child as HBoxContainer
		var _enemyId := RowEnemyId(_row)
		if _enemyId.is_empty() or _seen.has(_enemyId):
			continue
		_seen[_enemyId] = true
		var _level := RowRange(_row, "level")
		var _count := RowRange(_row, "count")
		var _entry := {
			"enemyId": _enemyId,
			"levelMin": _level.x,
			"levelMax": _level.y,
			"countMin": _count.x,
			"countMax": _count.y,
		}
		# 行级刷新频率：>0 才写键；0/缺键 = 跟随模板默认。
		var _respawn := RowRespawnDays(_row)
		if _respawn > 0:
			_entry["respawnDays"] = _respawn
		_out.append(_entry)
	return _out


## 必刷怪：同样的敌人/等级/数量区间。
func CollectFixedMonsters() -> Array:
	var _out: Array = []
	for _child in fixedMonsterList.get_children():
		if not (_child is HBoxContainer):
			continue
		var _row := _child as HBoxContainer
		var _enemyId := RowEnemyId(_row)
		if _enemyId.is_empty():
			continue
		var _level := RowRange(_row, "level")
		var _count := RowRange(_row, "count")
		var _entry := {
			"enemyId": _enemyId,
			"levelMin": _level.x,
			"levelMax": _level.y,
			"countMin": _count.x,
			"countMax": _count.y,
		}
		# 行级刷新频率：>0 才写键；0/缺键 = 跟随模板默认。
		var _respawn := RowRespawnDays(_row)
		if _respawn > 0:
			_entry["respawnDays"] = _respawn
		_out.append(_entry)
	return _out


func RowEnemyId(row: HBoxContainer) -> String:
	var _enemy = row.get_meta("enemy", null)
	if not (_enemy is OptionButton):
		return ""
	var _option := _enemy as OptionButton
	if _option.selected < 0:
		return ""
	return str(_option.get_item_metadata(_option.selected))


## 两端填反了也按 min<=max 收。
func RowRange(row: HBoxContainer, field: String) -> Vector2i:
	var _first := clampi(int(SpinValue(row.get_meta(field + "Min", null))), 1, 99)
	var _second := clampi(int(SpinValue(row.get_meta(field + "Max", null))), 1, 99)
	return Vector2i(mini(_first, _second), maxi(_first, _second))


## 敌人表（2026-11-28 起一行一支队伍）：下拉列队伍名，metadata 存队伍 tag；
## 生成器按队伍解析队长（世界立绘/战斗身份都来自队长）。
func EnemyList() -> Array:
	if enemiesLoaded:
		return enemies
	enemiesLoaded = true
	if not FileAccess.file_exists(ENEMIES_PATH):
		return enemies
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ENEMIES_PATH))
	if not (_parsed is Array):
		return enemies
	var _seen := {}
	for _raw in _parsed:
		if not (_raw is Dictionary):
			continue
		var _entry := _raw as Dictionary
		# 队伍身份：tag → 名称 → id。tag 默认留空，按名称识别（队伍名唯一时即成键）。
		var _id := str(_entry.get("tag", "")).strip_edges()
		if _id.is_empty():
			_id = str(_entry.get("name", "")).strip_edges()
		if _id.is_empty():
			_id = str(_entry.get("id", "")).strip_edges()
		if _id.is_empty() or _seen.has(_id):
			continue
		_seen[_id] = true
		var _teamName := str(_entry.get("name", "")).strip_edges()
		enemies.append({"id": _id, "name": _teamName if not _teamName.is_empty() else _id})
	return enemies


# ---------------------------------------------------------------- 组（整体刷出的小群落）

## 组块接线：折叠（默认收起遮挡）+ 按钮信号 + 组回填；组由 _load_current 从当前模板的 groups 键读入。
func WireGroupBlock() -> void:
	WireCollapse(groupToggle, groupBody, false)
	addGroupElementButton.pressed.connect(AddGroupElementMember)
	groupNewButton.pressed.connect(OnGroupNew)
	groupDeleteButton.pressed.connect(OnGroupDelete)
	groupSelect.item_selected.connect(func(_index: int) -> void:
		LoadGroupIntoEditor(SelectedGroupId()))
	groupNameEdit.text_changed.connect(func(_text: String) -> void: SyncGroupMeta())
	# 固定位置：开关控制 X/Y 输入框显隐，勾上即写入组定义（改动即时落盘）。
	groupFixCheck.toggled.connect(OnGroupFixToggled)
	groupFixX.value_changed.connect(func(_value: float) -> void: SyncGroupFix())
	groupFixY.value_changed.connect(func(_value: float) -> void: SyncGroupFix())
	# 组 = 盒子：成员的格位是生成时在框内随机掷的，编辑器里钉坐标没有意义；
	# 预演画布已删——占地和随机语义一行字说清（文案见 _refresh_group_box）。
	var _battleRow := HBoxContainer.new()
	_battleRow.add_theme_constant_override("separation", 6)
	_battleRow.add_child(TinyLabel("本场出战"))
	groupBattleMin = SpinBox.new()
	groupBattleMin.min_value = 1
	groupBattleMin.max_value = 99
	groupBattleMin.step = 1
	groupBattleMin.custom_minimum_size = Vector2(70, 0)
	groupBattleMin.value_changed.connect(func(_value: float) -> void: SyncGroupBattleSize())
	_battleRow.add_child(groupBattleMin)
	_battleRow.add_child(TinyLabel("~"))
	groupBattleMax = SpinBox.new()
	groupBattleMax.min_value = 1
	groupBattleMax.max_value = 99
	groupBattleMax.step = 1
	groupBattleMax.custom_minimum_size = Vector2(70, 0)
	groupBattleMax.value_changed.connect(func(_value: float) -> void: SyncGroupBattleSize())
	_battleRow.add_child(groupBattleMax)
	_battleRow.add_child(TinyLabel("只"))
	groupBody.add_child(_battleRow)
	groupBody.move_child(_battleRow, groupElementList.get_index())
	groupBattleRow = _battleRow
	# 精英队（敌方英雄）：勾上后从数据编辑器「精英」表选一支固定精英队，
	# 成员、队长、交战模式都按精英数据行来；不再在组里手填队伍 ID/队长。
	var _eliteRow := HBoxContainer.new()
	_eliteRow.add_theme_constant_override("separation", 6)
	groupEliteCheck = CheckBox.new()
	groupEliteCheck.text = "精英队（敌方英雄）"
	groupEliteCheck.tooltip_text = "勾上后从数据编辑器「精英」页选一支精英队，按它的队长/队员/交战刷出。"
	groupEliteCheck.toggled.connect(OnGroupEliteToggled)
	_eliteRow.add_child(groupEliteCheck)
	groupBody.add_child(_eliteRow)
	groupBody.move_child(_eliteRow, groupElementList.get_index())
	groupEliteRow = HBoxContainer.new()
	groupEliteRow.add_theme_constant_override("separation", 6)
	groupEliteRow.add_child(TinyLabel("精英"))
	groupElitePicker = ELITE_PICKER.new()
	groupElitePicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	groupElitePicker.custom_minimum_size = Vector2(240, 0)
	groupElitePicker.tooltip_text = "从数据编辑器「精英」页选择；可输入 id / tag / 名称筛选"
	groupElitePicker.Picked.connect(func(_key: String) -> void: OnGroupElitePicked())
	groupEliteRow.add_child(groupElitePicker)
	groupBody.add_child(groupEliteRow)
	groupBody.move_child(groupEliteRow, groupElementList.get_index() + 1)
	groupShapes = GEN.INTERACT_SHAPES.LoadShapes()
	groupCapacity = TinyLabel("")
	groupCapacity.modulate = Color(1, 1, 1, 0.7)
	groupBody.add_child(groupCapacity)
	groupBody.move_child(groupCapacity, groupElementList.get_index())
	ApplyGroups(map.get("groups", []))


## "+ 加元素"：往成员清单追加一个默认建筑成员，对象留空 = 任意（生成时随机挑），
## 想定死就在行的对象下拉里选具体对象。
func AddGroupElementMember() -> void:
	var _def := GroupDef(editingGroupId)
	if _def.is_empty():
		return
	GroupElementsArray().append({"kind": "building", "variant": ""})
	RefreshGroupElementRows()
	RefreshGroupSelect()


# —— 组（随地图模板） ——

## 从当前地图模板回填组；keep 里的组还在就继续选中它。
func ApplyGroups(raw: Variant) -> void:
	var _keep := editingGroupId
	groups = raw if raw is Array else []
	if GroupDef(_keep).is_empty():
		_keep = str((groups[0] as Dictionary).get("id", "")) \
			if not groups.is_empty() and groups[0] is Dictionary else ""
	editingGroupId = _keep
	RefreshGroupSelect()
	if _keep.is_empty():
		ClearGroupEditor()
	else:
		LoadGroupIntoEditor(_keep)


## 组改动只留在内存里，随地图「保存」一起写盘；点「生成预览」时已按内存里的组重算。
func MarkGroupsDirty() -> void:
	statusLabel.text = "组已修改：点「保存」随地图写盘（%d 组）" % groups.size()


func GroupDef(groupId: String) -> Dictionary:
	for _raw in groups:
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == groupId:
			return _raw
	return {}


func RefreshGroupSelect() -> void:
	groupSelect.clear()
	var _selectIndex := -1
	for _i in range(groups.size()):
		var _def: Dictionary = groups[_i]
		var _id := str(_def.get("id", ""))
		var _index := groupSelect.item_count
		groupSelect.add_item("%s（%s）" % [str(_def.get("name", _id)), _id], _index)
		groupSelect.set_item_metadata(_index, _id)
		if _id == editingGroupId:
			_selectIndex = _index
	if _selectIndex >= 0:
		groupSelect.select(_selectIndex)


func SelectedGroupId() -> String:
	if groupSelect.selected < 0:
		return ""
	return str(groupSelect.get_item_metadata(groupSelect.selected))


func OnGroupNew() -> void:
	var _base := "grp_%d" % (Time.get_ticks_msec() % 1000000)
	var _id := _base
	var _suffix := 1
	while not GroupDef(_id).is_empty():
		_suffix += 1
		_id = "%s_%d" % [_base, _suffix]
	groups.append({
		"id": _id,
		"name": "新组",
		"elements": [],
		"battleCountMin": 1,
		"battleCountMax": 1,
	})
	editingGroupId = _id
	RefreshGroupSelect()
	LoadGroupIntoEditor(_id)
	MarkGroupsDirty()


func OnGroupDelete() -> void:
	var _id := SelectedGroupId()
	if _id.is_empty():
		return
	for _i in range(groups.size()):
		if str((groups[_i] as Dictionary).get("id", "")) == _id:
			groups.remove_at(_i)
			break
	if editingGroupId == _id:
		editingGroupId = str((groups[0] as Dictionary).get("id", "")) if not groups.is_empty() else ""
	RefreshGroupSelect()
	if not editingGroupId.is_empty():
		LoadGroupIntoEditor(editingGroupId)
	else:
		ClearGroupEditor()
	MarkGroupsDirty()


func ClearGroupEditor() -> void:
	groupNameEdit.text = ""
	groupFixCheck.set_pressed_no_signal(false)
	groupFixX.set_value_no_signal(0.0)
	groupFixY.set_value_no_signal(0.0)
	groupFixX.visible = false
	groupFixY.visible = false
	groupBattleMin.set_value_no_signal(1)
	groupBattleMax.set_value_no_signal(1)
	groupEliteBinding = true
	if groupEliteCheck != null:
		groupEliteCheck.set_pressed_no_signal(false)
	if groupElitePicker != null:
		groupElitePicker.Setup(EliteCandidates(), "")
	groupEliteBinding = false
	UpdateGroupEliteUi()
	RefreshGroupElementRows()


# —— 组编辑器装载/同步 ——

## 选中组 → 下面的名字/固定位置/元素行/占地一行字全按它填；程序化赋值不回写，不会转圈同步。
## 必须把 _editing_group_id 同步成这个组：元素行/占地文案/加元素/逐项编辑都从它取组，
## 不同步的话下拉切到第二个组后，名字变了但元素清单永远读第一个组（用户 11-14 复报：
## 组里明明有成员，面板成员 0、行也不显示——不是硬编码，是这里 id 没跟着换）。
func LoadGroupIntoEditor(groupId: String) -> void:
	var _def := GroupDef(groupId)
	if _def.is_empty():
		return
	# 数据编辑器的「精英」页可能刚改过：每次切组重读精英/角色表，避免用旧缓存。
	elitesLoaded = false
	elites.clear()
	heroesLoaded = false
	heroesRows.clear()
	editingGroupId = groupId
	groupNameEdit.text = str(_def.get("name", ""))
	# 旧数据里的 dx/dy/fixed/width/height 全废弃（盒子语义：尺寸按成员自动算，
	# 格位生成时在框内随机掷），装载时剥掉；元素级 x/y 是新的局部坐标语义，保留。
	var _elements: Variant = _def.get("elements", [])
	if _elements is Array:
		for _raw in _elements:
			if _raw is Dictionary:
				(_raw as Dictionary).erase("dx")
				(_raw as Dictionary).erase("dy")
				(_raw as Dictionary).erase("fixed")
	_def.erase("width")
	_def.erase("height")
	var _fixed := bool(_def.get("fixed", false))
	groupFixCheck.set_pressed_no_signal(_fixed)
	groupFixX.set_value_no_signal(float(maxi(0, int(_def.get("x", 0)))))
	groupFixY.set_value_no_signal(float(maxi(0, int(_def.get("y", 0)))))
	groupFixX.visible = _fixed
	groupFixY.visible = _fixed
	var _monsterCount := 0
	for _raw in _elements:
		if _raw is Dictionary and str((_raw as Dictionary).get("kind", "building")) == "monster":
			_monsterCount += 1
	var _battleMin := clampi(int(_def.get("battleCountMin", 1)), 1, maxi(1, _monsterCount))
	var _battleMax := clampi(int(_def.get("battleCountMax", _battleMin)), _battleMin, maxi(_battleMin, _monsterCount))
	groupBattleMin.set_value_no_signal(_battleMin)
	groupBattleMax.set_value_no_signal(_battleMax)
	# 精英队：旧数据没有组级标记时，按怪物成员的 world_ai 反推；
	# 选中哪支精英由 elite_id（没有就按成员 team_id / 队长反推）。
	# 旧的组级 engage_mode / team_id 已废弃，装载时剥掉（交战现在归精英数据页）。
	_def.erase("engageMode")
	_def.erase("teamId")
	var _monsters := GroupMonsterElements(_def)
	var _elite := bool(_def.get("eliteTeam", false))
	if not _elite:
		for _raw in _monsters:
			if str((_raw["element"] as Dictionary).get("worldAi", "")) == "enemyHeroBt":
				_elite = true
				break
	groupEliteBinding = true
	if groupEliteCheck != null:
		groupEliteCheck.set_pressed_no_signal(_elite)
	if groupElitePicker != null and not _elite:
		groupElitePicker.Setup(EliteCandidates(), "")
	groupEliteBinding = false
	if _elite:
		EnsureEliteSelection(_def)
		if not EliteRow(str(_def.get("eliteId", ""))).is_empty():
			# 打开地图编辑器时按精英数据刷新成员：数据页改了成员，这里自动跟到最新。
			ResolveEliteTeam(_def)
	UpdateGroupEliteUi()
	RefreshGroupElementRows()
	RefreshGroupBox()


func SyncGroupMeta() -> void:
	var _def := GroupDef(editingGroupId)
	if _def.is_empty():
		return
	_def["name"] = groupNameEdit.text
	RefreshGroupSelect()


## 固定位置开关：勾上写出默认点并显示 X/Y；取消即抹掉 x/y（组回到随机挑空地）。
func OnGroupFixToggled(pressed: bool) -> void:
	var _def := GroupDef(editingGroupId)
	if _def.is_empty():
		return
	_def["fixed"] = pressed
	groupFixX.visible = pressed
	groupFixY.visible = pressed
	if pressed and not _def.has("x"):
		_def["x"] = int(groupFixX.value)
		_def["y"] = int(groupFixY.value)
	if not pressed:
		_def.erase("x")
		_def.erase("y")


func SyncGroupFix() -> void:
	var _def := GroupDef(editingGroupId)
	if _def.is_empty() or not bool(_def.get("fixed", false)):
		return
	_def["x"] = int(groupFixX.value)
	_def["y"] = int(groupFixY.value)


func SyncGroupBattleSize() -> void:
	var _def := GroupDef(editingGroupId)
	if _def.is_empty() or groupBattleMin == null or groupBattleMax == null:
		return
	var _minCount := clampi(int(groupBattleMin.value), 1, 99)
	var _maxCount := clampi(int(groupBattleMax.value), _minCount, 99)
	groupBattleMin.set_value_no_signal(_minCount)
	groupBattleMax.set_value_no_signal(_maxCount)
	_def["battleCountMin"] = _minCount
	_def["battleCountMax"] = _maxCount
	MarkGroupsDirty()
	RefreshGroupBox()


## 交战模式：存组定义（面板回读用），并同步到组内所有怪物成员（物件元字段走同一份）。
## 组内怪物成员：[{index, element}]，index 是 elements 数组下标。
func GroupMonsterElements(def: Dictionary) -> Array:
	var _out: Array = []
	var _elements: Variant = def.get("elements", [])
	if not (_elements is Array):
		return _out
	for _i in range((_elements as Array).size()):
		var _raw: Variant = (_elements as Array)[_i]
		if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) == "monster":
			_out.append({"index": _i, "element": _raw})
	return _out


## 精英表（数据编辑器「精英」页保存的 elites.json）：一行一支固定精英队。
func EliteList() -> Array:
	if elitesLoaded:
		return elites
	elitesLoaded = true
	if not FileAccess.file_exists(ELITES_PATH):
		return elites
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ELITES_PATH))
	if not (_parsed is Array):
		return elites
	for _raw in _parsed:
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		var _key := str(_row.get("tag", "")).strip_edges()
		if _key.is_empty():
			_key = str(_row.get("name", "")).strip_edges()
		if _key.is_empty():
			continue
		elites.append({
			"id": _row.get("id", ""),
			"tag": str(_row.get("tag", "")),
			"name": str(_row.get("name", "")),
			"key": _key,
			"row": _row,
		})
	return elites


func EliteCandidates() -> Array:
	var _out: Array = []
	for _raw in EliteList():
		var _entry: Dictionary = _raw
		_out.append({
			"key": str(_entry["key"]),
			"id": _entry.get("id", ""),
			"tag": str(_entry.get("tag", "")),
			"label": str(_entry.get("name", _entry["key"])),
			"row": _entry.get("row", {}),
		})
	return _out


func EliteRow(key: String) -> Dictionary:
	for _raw in EliteList():
		if str((_raw as Dictionary).get("key", "")) == key:
			var _row: Variant = (_raw as Dictionary).get("row", {})
			return _row as Dictionary if _row is Dictionary else {}
	return {}


## 角色表：精英成员的等级从这里取，保证和角色数据一致。
func HeroRows() -> Array:
	if heroesLoaded:
		return heroesRows
	heroesLoaded = true
	if FileAccess.file_exists(HEROES_PATH):
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(HEROES_PATH))
		if _parsed is Array:
			heroesRows = _parsed
	return heroesRows


func HeroRow(tag: String) -> Dictionary:
	for _raw in HeroRows():
		if _raw is Dictionary:
			var _row: Dictionary = _raw
			for _key in ["tag", "name", "id"]:
				if str(_row.get(_key, "")) == tag:
					return _row
	return {}


## 精英队开关：勾上从精英数据表选队并展开成员；关掉清掉精英成员。
func OnGroupEliteToggled(pressed: bool) -> void:
	if groupEliteBinding:
		return
	var _def := GroupDef(editingGroupId)
	if _def.is_empty():
		return
	_def["eliteTeam"] = pressed
	if pressed:
		EnsureEliteSelection(_def)
		if EliteRow(str(_def.get("eliteId", ""))).is_empty():
			# 没有精英数据时不要把原来的怪物成员清掉：提示去数据编辑器建队，勾选退回。
			statusLabel.text = "还没有精英数据：先在数据编辑器「精英」页建一支精英队。"
			groupEliteBinding = true
			if groupEliteCheck != null:
				groupEliteCheck.set_pressed_no_signal(false)
			groupEliteBinding = false
			_def["eliteTeam"] = false
			UpdateGroupEliteUi()
			return
		ResolveEliteTeam(_def)
	else:
		_def.erase("eliteId")
		ClearEliteMembers(_def)
	FinishGroupEliteChange()


func OnGroupElitePicked() -> void:
	var _def := GroupDef(editingGroupId)
	if _def.is_empty() or groupElitePicker == null:
		return
	_def["eliteId"] = str(groupElitePicker.GetCurrent())
	if EliteRow(str(_def["eliteId"])).is_empty():
		ClearEliteMembers(_def)
	else:
		ResolveEliteTeam(_def)
	FinishGroupEliteChange()


## 选中的精英：组定义里的 elite_id 优先；旧数据按成员 team_id / 队长反推；再退回第一支。
func EnsureEliteSelection(def: Dictionary) -> void:
	var _wanted := str(def.get("eliteId", "")).strip_edges()
	if _wanted.is_empty():
		var _monsters := GroupMonsterElements(def)
		for _raw in _monsters:
			var _teamId := str((_raw["element"] as Dictionary).get("teamId", "")).strip_edges()
			if not _teamId.is_empty() and not EliteRow(_teamId).is_empty():
				_wanted = _teamId
				break
		if _wanted.is_empty():
			for _raw in _monsters:
				if not bool((_raw["element"] as Dictionary).get("teamLeader", false)):
					continue
				var _leaderTag := str((_raw["element"] as Dictionary).get("enemy", "")).strip_edges()
				for _entry in EliteList():
					var _eliteRow: Dictionary = (_entry as Dictionary).get("row", {})
					if str(_eliteRow.get("leader", "")) == _leaderTag:
						_wanted = str((_entry as Dictionary).get("key", ""))
						break
				break
	if _wanted.is_empty() and not EliteList().is_empty():
		_wanted = str((EliteList()[0] as Dictionary).get("key", ""))
	def["eliteId"] = _wanted
	if groupElitePicker != null:
		groupElitePicker.Setup(EliteCandidates(), _wanted)


## 按精英数据行展开组内怪物成员：队长 + 队员；队伍字段/交战/刷新天数一并写入。
func ResolveEliteTeam(def: Dictionary) -> void:
	var _eliteKey := str(def.get("eliteId", "")).strip_edges()
	var _row := EliteRow(_eliteKey)
	if _row.is_empty():
		return
	var _leaderTag := str(_row.get("leader", "")).strip_edges()
	if _leaderTag.is_empty():
		return
	var _members: Array = []
	var _rawMembers: Variant = _row.get("members", [])
	if _rawMembers is Array:
		for _raw in (_rawMembers as Array):
			var _tag := str(_raw).strip_edges()
			if not _tag.is_empty() and _tag != _leaderTag:
				_members.append(_tag)
	var _engageMode := str(_row.get("engageMode", "passive")).strip_edges()
	if _engageMode != "active":
		_engageMode = "passive"
	var _respawn := maxi(0, int(_row.get("respawnDays", 0)))
	var _kept: Array = []
	for _raw in GroupElementsArray():
		if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) != "monster":
			_kept.append(_raw)
	var _leaderLevel := maxi(1, int(HeroRow(_leaderTag).get("level", 1)))
	_kept.append(EliteMemberElement(_leaderTag, _leaderLevel, _eliteKey, _engageMode, _respawn, true))
	for _tag in _members:
		var _level := maxi(1, int(HeroRow(str(_tag)).get("level", 1)))
		_kept.append(EliteMemberElement(str(_tag), _level, _eliteKey, _engageMode, _respawn, false))
	var _elements: Array = GroupElementsArray()
	_elements.clear()
	_elements.append_array(_kept)
	# 出战人数按精英数据：固定 = 全员；随机 = 队长 + [min,max] 名队员。
	var _fixed := str(_row.get("memberMode", "fixed")) != "random"
	var _minCount := _members.size() if _fixed else clampi(int(_row.get("memberMin", 1)), 0, _members.size())
	var _maxCount := _members.size() if _fixed else clampi(int(_row.get("memberMax", _members.size())), _minCount, _members.size())
	def["battleCountMin"] = 1 + _minCount
	def["battleCountMax"] = 1 + _maxCount
	if groupBattleMin != null:
		groupBattleMin.set_value_no_signal(1 + _minCount)
	if groupBattleMax != null:
		groupBattleMax.set_value_no_signal(1 + _maxCount)


func EliteMemberElement(tag: String, level: int, teamId: String,
		engageMode: String, respawn: int, isLeader: bool) -> Dictionary:
	var _element := {
		"kind": "monster",
		"enemy": tag,
		"level": level,
		"worldAi": "enemyHeroBt",
		"teamKind": "elite",
		"teamId": teamId,
		"engageMode": engageMode,
	}
	if isLeader:
		_element["teamLeader"] = true
	if respawn > 0:
		_element["respawnDays"] = respawn
	return _element


func ClearEliteMembers(def: Dictionary) -> void:
	var _kept: Array = []
	for _raw in GroupElementsArray():
		if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) != "monster":
			_kept.append(_raw)
	var _elements: Array = GroupElementsArray()
	_elements.clear()
	_elements.append_array(_kept)
	def["battleCountMin"] = 1
	def["battleCountMax"] = 1
	if groupBattleMin != null:
		groupBattleMin.set_value_no_signal(1)
	if groupBattleMax != null:
		groupBattleMax.set_value_no_signal(1)


func FinishGroupEliteChange() -> void:
	RefreshGroupElementRows()
	UpdateGroupEliteUi()
	MarkGroupsDirty()
	RefreshGroupBox()


func UpdateGroupEliteUi() -> void:
	var _elite := groupEliteCheck != null and groupEliteCheck.button_pressed
	if groupEliteRow != null:
		groupEliteRow.visible = _elite
	if groupBattleRow != null:
		groupBattleRow.visible = not _elite


## 事实源是 def.elements 本体；元素行只是成员清单视图：种类 / 对象 / 定位 / 删除。
## 不勾定位的成员生成时在盒内随机掷；勾了的按组框内局部坐标刚性落位（随组走）。
## 任何结构变化都整列重建并重算盒子（装什么决定多大），行号跟着 elements 下标走。
func RefreshGroupElementRows() -> void:
	for _child in groupElementList.get_children():
		groupElementList.remove_child(_child)
		_child.queue_free()
	RefreshGroupBox()
	var _def := GroupDef(editingGroupId)
	if _def.is_empty():
		return
	var _elite := groupEliteCheck != null and groupEliteCheck.button_pressed
	var _elements: Variant = _def.get("elements", [])
	if not (_elements is Array):
		return
	for _i in range(_elements.size()):
		if not (_elements[_i] is Dictionary):
			continue
		# 精英组成员由精英数据决定，怪物行不在这里手改；建筑/NPC 行照常显示。
		if _elite and str((_elements[_i] as Dictionary).get("kind", "")) == "monster":
			continue
		AddGroupElementRow(_elements[_i] as Dictionary, _i)


## 占地一行字：尺寸按成员自动算（Gen.GroupBoxSize，与生成器同一口径），
## 落位随机、整组必现的语义直接写进文案。
func RefreshGroupBox() -> void:
	var _def := GroupDef(editingGroupId)
	if groupCapacity == null:
		return
	if _def.is_empty():
		groupCapacity.text = ""
		return
	var _box := GEN.GroupBoxSize(_def, groupShapes)
	groupCapacity.text = "成员 %d · 占地 %d×%d（随成员自动；定位成员按组框内局部坐标落位，其余盒内随机）" % [
		GroupElementsArray().size(), _box.x, _box.y]
	var _elite := bool(_def.get("eliteTeam", false))
	if not _elite:
		for _raw in GroupMonsterElements(_def):
			if str((_raw["element"] as Dictionary).get("worldAi", "")) == "enemyHeroBt":
				_elite = true
				break
	if _elite:
		var _row := EliteRow(str(_def.get("eliteId", "")))
		if _row.is_empty():
			groupCapacity.text += "\n精英：未选择（先在数据编辑器「精英」页建队，再回来选）"
		else:
			var _teamName := str(_row.get("name", _row.get("tag", "")))
			var _leaderTag := str(_row.get("leader", "")).strip_edges()
			var _leaderName := str(HeroRow(_leaderTag).get("name", _leaderTag))
			var _memberNames: Array = []
			if _row.get("members") is Array:
				for _rawTag in (_row.get("members") as Array):
					var _tag := str(_rawTag).strip_edges()
					if not _tag.is_empty() and _tag != _leaderTag:
						_memberNames.append(str(HeroRow(_tag).get("name", _tag)))
			var _engageText := "主动（玩家或野怪，取近）" \
				if str(_row.get("engageMode", "passive")) == "active" else "被动（只打野怪/敌队）"
			var _respawn := maxi(0, int(_row.get("respawnDays", 0)))
			var _respawnText := "跟随模板默认" if _respawn <= 0 else "%d 天" % _respawn
			groupCapacity.text += "\n精英：%s（队长 %s；队员 %s）" % [
				_teamName, _leaderName,
				"无" if _memberNames.is_empty() else "、".join(PackedStringArray(_memberNames))]
			groupCapacity.text += "\n出战：%d~%d 人 · 交战：%s · 刷新：%s" % [
				int(_def.get("battleCountMin", 1)),
				int(_def.get("battleCountMax", int(_def.get("battleCountMin", 1)))),
				_engageText, _respawnText]
	else:
		groupCapacity.text += "\n本场怪物出战：%d~%d（生成时随机抽取，队长保留）" % [
			int(_def.get("battleCountMin", 1)),
			int(_def.get("battleCountMax", int(_def.get("battleCountMin", 1))))]
		groupCapacity.text += "\n队伍：普通野怪组"
	# 村庄规则提示（2026-11-24）：≥3 栋主建筑=村庄，盒内不刷野怪、怪物成员不落；<3 栋的野外组可带附加怪。
	groupCapacity.text += "\n≥3 栋主建筑 = 村庄，盒内不刷野怪、怪物成员不刷；3 栋以下的野外组可带附加怪。"
	if GEN.GroupIsSettlement(_def):
		var _monsterMembers := 0
		for _raw in GroupElementsArray():
			if _raw is Dictionary and str((_raw as Dictionary).get("kind", "building")) == "monster":
				_monsterMembers += 1
		if _monsterMembers > 0:
			groupCapacity.text += "\n注意：当前是村庄，%d 个怪物成员不会刷。" % _monsterMembers


func GroupElementsArray() -> Array:
	var _elements: Variant = GroupDef(editingGroupId).get("elements", [])
	return _elements if _elements is Array else []


func SetGroupElementKind(index: int, kind: String) -> void:
	var _elements := GroupElementsArray()
	if index < 0 or index >= _elements.size():
		return
	# 精英组的成员由精英数据决定，不允许在这里手动加普通怪/改种类。
	if kind == "monster" and groupEliteCheck != null and groupEliteCheck.button_pressed:
		statusLabel.text = "精英组成员由「精英」数据决定；要加普通怪请新建普通组。"
		return
	var _element: Dictionary = _elements[index]
	_element["kind"] = kind
	# 键随种类换：建筑用 variant（npc 键 = 附加NPC），NPC 用 npc，怪物用 enemy+level；换种类时清掉旧键。
	# 建筑→NPC/怪 不把旧附加NPC顺成对象：对象重置为「任意」。
	if kind == "npc":
		_element.erase("variant")
		_element.erase("enemy")
		_element.erase("level")
		_element.erase("sceneId")
		_element.erase("npcX")
		_element.erase("npcY")
		_element["npc"] = ""
	elif kind == "monster":
		_element.erase("variant")
		_element.erase("npc")
		_element.erase("ai")
		_element.erase("dialogue")
		_element.erase("sceneId")
		_element.erase("npcX")
		_element.erase("npcY")
		_element["enemy"] = ""
		_element["level"] = maxi(1, int(_element.get("level", 1)))
	else:
		_element.erase("npc")
		_element.erase("ai")
		_element.erase("dialogue")
		_element.erase("enemy")
		_element.erase("level")
		_element["variant"] = str(_element.get("variant", ""))
	# 建筑↔NPC↔怪 占地不同，盒子大小跟着重算（行重建里已含盒子刷新）。
	RefreshGroupElementRows()


func SetGroupElementValue(index: int, value: String) -> void:
	var _elements := GroupElementsArray()
	if index < 0 or index >= _elements.size():
		return
	var _element: Dictionary = _elements[index]
	var _kind := str(_element.get("kind", ""))
	if _kind == "npc":
		_element["npc"] = value
	elif _kind == "monster":
		_element["enemy"] = value
	else:
		_element["variant"] = value


func RemoveGroupElement(index: int) -> void:
	var _elements := GroupElementsArray()
	if index < 0 or index >= _elements.size():
		return
	_elements.remove_at(index)
	RefreshGroupElementRows()
	RefreshGroupSelect()


## 组元素一行 = 种类（建筑/NPC/怪物）+ 对象 + （建筑行）附加NPC + 定位（组框内局部坐标）+ 删除。
## 不勾定位 = 生成时在组框内随机掷格；勾了 = 按局部坐标刚性落位（随组走）。
func AddGroupElementRow(element: Dictionary, index: int) -> Control:
	# 行容器用 VBox：建筑行可能有第二行（附加NPC的定位开关）。
	var _row := VBoxContainer.new()
	_row.add_theme_constant_override("separation", 2)
	groupElementList.add_child(_row)
	var _main := HBoxContainer.new()
	_main.add_theme_constant_override("separation", 3)
	_row.add_child(_main)
	var _kind := OptionButton.new()
	_kind.add_item("建筑", 0)
	_kind.set_item_metadata(0, "building")
	_kind.add_item("NPC", 1)
	_kind.set_item_metadata(1, "npc")
	_kind.add_item("怪物", 2)
	_kind.set_item_metadata(2, "monster")
	_main.add_child(_kind)
	var _value := OptionButton.new()
	_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main.add_child(_value)
	# 建筑行才有附加NPC与房间；NPC 行才有 AI 与事件；怪物行只有敌人与等级。
	var _wantedKind := str(element.get("kind", "building"))
	var _attach: OptionButton = null
	var _room: OptionButton = null
	var _aiOption: OptionButton = null
	var _dlgOption: OptionButton = null
	if _wantedKind == "monster":
		var _levelSpin := SpinBox.new()
		_levelSpin.prefix = "Lv"
		_levelSpin.min_value = 1
		_levelSpin.max_value = 65535
		_levelSpin.custom_minimum_size = Vector2(64, 0)
		_levelSpin.set_value_no_signal(float(maxi(1, int(element.get("level", 1)))))
		_main.add_child(_levelSpin)
		_levelSpin.value_changed.connect(func(v: float) -> void:
			element["level"] = maxi(1, int(v))
			MarkGroupsDirty())
		# 组怪行的刷新频率（天）：0 = 跟随模板默认；0 时抹键，JSON 不留冗余。
		var _respawnSpin := RespawnSpin(maxi(0, int(element.get("respawnDays", 0))))
		_main.add_child(_respawnSpin)
		_respawnSpin.value_changed.connect(func(v: float) -> void:
			if int(v) > 0:
				element["respawnDays"] = int(v)
			else:
				element.erase("respawnDays")
			MarkGroupsDirty())
	if _wantedKind == "building":
		_attach = OptionButton.new()
		_attach.tooltip_text = "附加NPC：不定位贴建筑刷，定位后按组框内固定位置刷"
		_main.add_child(_attach)
		FillGroupAttachOption(_attach)
		SelectGroupOption(_attach, str(element.get("npc", "")))
		_room = OptionButton.new()
		_room.tooltip_text = "进入的房间：不选读建筑数据，选了覆盖"
		_main.add_child(_room)
		FillGroupRoomOption(_room)
		SelectGroupOption(_room, str(element.get("sceneId", "")))
	elif _wantedKind == "npc":
		_aiOption = OptionButton.new()
		_aiOption.tooltip_text = "AI 树：不选读角色数据，选了覆盖"
		_main.add_child(_aiOption)
		FillGroupAiOption(_aiOption)
		SelectGroupOption(_aiOption, str(element.get("ai", "")))
		_dlgOption = OptionButton.new()
		_dlgOption.tooltip_text = "事件（对话表 id）：不选读角色数据，选了覆盖"
		_main.add_child(_dlgOption)
		FillGroupDialogueOption(_dlgOption)
		SelectGroupOption(_dlgOption, str(element.get("dialogue", "")))
	# 成员级定位：勾上 = 组框内局部坐标（x/y），生成时随组刚性落位；不勾 = 盒内随机。
	var _hasLocal := element.has("x") and element.has("y")
	var _fix := CheckBox.new()
	_fix.text = "定位"
	_fix.tooltip_text = "组框内局部坐标（0 基）；不勾 = 生成时盒内随机"
	_main.add_child(_fix)
	var _fixX := TinySpin("X")
	var _fixY := TinySpin("Y")
	_fixX.visible = _hasLocal
	_fixY.visible = _hasLocal
	_main.add_child(_fixX)
	_main.add_child(_fixY)
	_fix.set_pressed_no_signal(_hasLocal)
	_fixX.set_value_no_signal(float(maxi(0, int(element.get("x", 0)))))
	_fixY.set_value_no_signal(float(maxi(0, int(element.get("y", 0)))))
	_fix.toggled.connect(func(pressed: bool) -> void:
		if pressed:
			element["x"] = int(_fixX.value)
			element["y"] = int(_fixY.value)
			_fixX.visible = true
			_fixY.visible = true
		else:
			element.erase("x")
			element.erase("y")
			_fixX.visible = false
			_fixY.visible = false)
	_fixX.value_changed.connect(func(_v: float) -> void:
		if bool(_fix.button_pressed):
			element["x"] = int(_fixX.value))
	_fixY.value_changed.connect(func(_v: float) -> void:
		if bool(_fix.button_pressed):
			element["y"] = int(_fixY.value))
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void: RemoveGroupElement(index))
	_main.add_child(_remove)
	# 建筑第二行：附加NPC的定位（组框内局部坐标）。没定位 = 贴建筑刷；定位 = 固定位置刷。
	if _wantedKind == "building":
		var _sub := HBoxContainer.new()
		_sub.add_theme_constant_override("separation", 3)
		_row.add_child(_sub)
		_sub.add_child(TinyLabel("└附加"))
		var _subFix := CheckBox.new()
		_subFix.text = "定位"
		_subFix.tooltip_text = "附加NPC组框内局部坐标；不勾 = 贴建筑刷"
		_sub.add_child(_subFix)
		var _subX := TinySpin("X")
		var _subY := TinySpin("Y")
		_sub.add_child(_subX)
		_sub.add_child(_subY)
		var _hasAttach := not str(element.get("npc", "")).is_empty()
		var _hasNpcLocal := element.has("npcX") and element.has("npcY")
		_sub.visible = _hasAttach
		_subFix.set_pressed_no_signal(_hasNpcLocal)
		_subX.visible = _hasNpcLocal
		_subY.visible = _hasNpcLocal
		_subX.set_value_no_signal(float(maxi(0, int(element.get("npcX", 0)))))
		_subY.set_value_no_signal(float(maxi(0, int(element.get("npcY", 0)))))
		_subFix.toggled.connect(func(pressed: bool) -> void:
			if pressed:
				element["npcX"] = int(_subX.value)
				element["npcY"] = int(_subY.value)
				_subX.visible = true
				_subY.visible = true
			else:
				element.erase("npcX")
				element.erase("npcY")
				_subX.visible = false
				_subY.visible = false
			MarkGroupsDirty())
		_subX.value_changed.connect(func(_v: float) -> void:
			if bool(_subFix.button_pressed):
				element["npcX"] = int(_subX.value)
				MarkGroupsDirty())
		_subY.value_changed.connect(func(_v: float) -> void:
			if bool(_subFix.button_pressed):
				element["npcY"] = int(_subY.value)
				MarkGroupsDirty())
		_attach.item_selected.connect(func(_i: int) -> void:
			var _npcId := str(_attach.get_item_metadata(_attach.selected))
			SetGroupElementAttach(index, _npcId)
			# 取消附加：定位字段一并抹掉，子行收起。
			_sub.visible = not _npcId.is_empty()
			if _npcId.is_empty():
				element.erase("npcX")
				element.erase("npcY")
				_subFix.set_pressed_no_signal(false)
				_subX.visible = false
				_subY.visible = false
			MarkGroupsDirty())
	if _room != null:
		_room.item_selected.connect(func(_i: int) -> void:
			SetGroupElementScene(index, str(_room.get_item_metadata(_room.selected))))
	if _aiOption != null:
		_aiOption.item_selected.connect(func(_i: int) -> void:
			SetGroupElementAi(index, str(_aiOption.get_item_metadata(_aiOption.selected))))
	if _dlgOption != null:
		_dlgOption.item_selected.connect(func(_i: int) -> void:
			SetGroupElementDialogue(index, str(_dlgOption.get_item_metadata(_dlgOption.selected))))
	_row.set_meta("elementIndex", index)
	_kind.item_selected.connect(func(_i: int) -> void:
		SetGroupElementKind(index, str(_kind.get_item_metadata(_kind.selected))))
	_value.item_selected.connect(func(_i: int) -> void:
		SetGroupElementValue(index, str(_value.get_item_metadata(_value.selected))))
	# 回填：先选种类，再按种类填对象下拉、选回原值。
	SelectGroupOption(_kind, _wantedKind)
	FillGroupValueOption(_value, _wantedKind)
	var _valueKey := str(element.get("npc", ""))
	if _wantedKind == "monster":
		_valueKey = str(element.get("enemy", ""))
	elif _wantedKind != "npc":
		_valueKey = str(element.get("variant", ""))
	SelectGroupOption(_value, _valueKey)
	return _row


## 组元素的对象下拉：首项「任意」= 对象为 null（只定种类，生成时同表随机挑一个）。
## 建筑档 = 场景景物全表（树/建筑/摆件都能进组）；NPC 档 = NPC 表；怪物档 = 敌人表。
func FillGroupValueOption(option: OptionButton, kind: String) -> void:
	option.clear()
	var _any := option.item_count
	option.add_item("（任意·生成时随机挑）", _any)
	option.set_item_metadata(_any, "")
	if kind == "npc":
		for _raw in GEN.LoadNpcs():
			if not (_raw is Dictionary):
				continue
			var _npc: Dictionary = _raw
			var _index := option.item_count
			option.add_item(str(_npc.get("name", _npc.get("id", ""))), _index)
			option.set_item_metadata(_index, str(_npc.get("id", "")))
	elif kind == "monster":
		for _raw in EnemyList():
			var _enemy: Dictionary = _raw
			var _index := option.item_count
			option.add_item("%s（%s）" % [str(_enemy.get("name", "")), str(_enemy.get("id", ""))], _index)
			option.set_item_metadata(_index, str(_enemy.get("id", "")))
	else:
		for _def in ADVENTURE_MODEL_DEFINE.PROPS:
			if not (_def is Dictionary):
				continue
			var _index := option.item_count
			option.add_item("%s（%s）" % [str(_def.get("name", "")), str(_def.get("key", ""))], _index)
			option.set_item_metadata(_index, str(_def.get("key", "")))


## 建筑行的附加NPC下拉：首项（无）= 不附加；其余是 NPC 表。
func FillGroupAttachOption(option: OptionButton) -> void:
	option.clear()
	var _none := option.item_count
	option.add_item("（无附加）", _none)
	option.set_item_metadata(_none, "")
	for _raw in GEN.LoadNpcs():
		if not (_raw is Dictionary):
			continue
		var _npc: Dictionary = _raw
		var _index := option.item_count
		option.add_item(str(_npc.get("name", _npc.get("id", ""))), _index)
		option.set_item_metadata(_index, str(_npc.get("id", "")))


func SetGroupElementAttach(index: int, npcId: String) -> void:
	var _elements := GroupElementsArray()
	if index < 0 or index >= _elements.size():
		return
	var _element: Dictionary = _elements[index]
	if str(_element.get("kind", "")) != "building":
		return
	# 建筑元素的 npc 字段就是附加NPC：空 = 不附加（键也抹掉，数据干净）。
	if npcId.is_empty():
		_element.erase("npc")
	else:
		_element["npc"] = npcId
	RefreshGroupBox()


## NPC 行 AI：空 = 读角色数据（键抹掉）；选了 = 覆盖（生成时抄到物件上）。
func SetGroupElementAi(index: int, aiId: String) -> void:
	var _elements := GroupElementsArray()
	if index < 0 or index >= _elements.size():
		return
	var _element: Dictionary = _elements[index]
	if str(_element.get("kind", "")) != "npc":
		return
	if aiId.is_empty():
		_element.erase("ai")
	else:
		_element["ai"] = aiId


## NPC 行事件（对话）：空 = 读角色数据（键抹掉）；选了 = 覆盖。
func SetGroupElementDialogue(index: int, dialogueId: String) -> void:
	var _elements := GroupElementsArray()
	if index < 0 or index >= _elements.size():
		return
	var _element: Dictionary = _elements[index]
	if str(_element.get("kind", "")) != "npc":
		return
	if dialogueId.is_empty():
		_element.erase("dialogue")
	else:
		_element["dialogue"] = dialogueId


## 建筑行进入房间：空 = 读建筑数据（键抹掉）；选了 = 覆盖。
func SetGroupElementScene(index: int, sceneId: String) -> void:
	var _elements := GroupElementsArray()
	if index < 0 or index >= _elements.size():
		return
	var _element: Dictionary = _elements[index]
	if str(_element.get("kind", "")) == "npc":
		return
	if sceneId.is_empty():
		_element.erase("sceneId")
	else:
		_element["sceneId"] = sceneId


## NPC 行 AI 下拉：首项（读角色数据）= 不附加；其余扫 AI 树目录（AI 编辑器同一份数据）。
func FillGroupAiOption(option: OptionButton) -> void:
	option.clear()
	var _inherit := option.item_count
	option.add_item("（读角色数据）", _inherit)
	option.set_item_metadata(_inherit, "")
	var _dir := DirAccess.open("res://Assets/Config/ai")
	if _dir == null:
		return
	for _file in _dir.get_files():
		if _file.get_extension().to_lower() != "json":
			continue
		var _index := option.item_count
		option.add_item(_file.get_basename(), _index)
		option.set_item_metadata(_index, _file.get_basename())


## NPC 行事件下拉：首项（读角色数据）= 不附加；其余是对话表文件 id。
func FillGroupDialogueOption(option: OptionButton) -> void:
	option.clear()
	var _inherit := option.item_count
	option.add_item("（读角色数据）", _inherit)
	option.set_item_metadata(_inherit, "")
	var _dir := DirAccess.open(DIALOGUE_DIR)
	if _dir == null:
		return
	for _file in _dir.get_files():
		if _file.get_extension().to_lower() != "json":
			continue
		var _index := option.item_count
		option.add_item(_file.get_basename(), _index)
		option.set_item_metadata(_index, _file.get_basename())


## 建筑行房间下拉：首项（读建筑数据）= 不附加；其余是 Room 目录下的房间场景（全路径 id）。
func FillGroupRoomOption(option: OptionButton) -> void:
	option.clear()
	var _inherit := option.item_count
	option.add_item("（读建筑数据）", _inherit)
	option.set_item_metadata(_inherit, "")
	var _dir := DirAccess.open(ROOM_DIR)
	if _dir == null:
		return
	for _file in _dir.get_files():
		if _file.get_extension().to_lower() != "tscn":
			continue
		var _index := option.item_count
		option.add_item(_file.get_basename(), _index)
		option.set_item_metadata(_index, ROOM_DIR.path_join(_file))


func SelectGroupOption(option: OptionButton, wanted: String) -> void:
	for _i in range(option.item_count):
		if str(option.get_item_metadata(_i)) == wanted:
			option.select(_i)
			return


# ---------------------------------------------------------------- 小工具

## 折叠开关：展开显示“−”，收起显示“+”；点一下切一次，不写盘。
func WireCollapse(toggle: Button, body: Control, expanded: bool = true) -> void:
	body.visible = expanded
	toggle.text = "−" if expanded else "+"
	toggle.pressed.connect(func() -> void:
		var _show := not body.visible
		body.visible = _show
		toggle.text = "−" if _show else "+")


## 平铺节点组的折叠：面板里不少模块是 Scroll/Box 的直属子节点，没有共同容器。
## 这里按节点数组一起显隐，标题行留在数组外，所以收起后还能点回来。
func WireCollapseGroup(toggle: Button, nodes: Array) -> void:
	toggle.set_meta("expanded", true)
	toggle.text = "−"
	toggle.pressed.connect(func() -> void:
		var _expanded := not bool(toggle.get_meta("expanded", true))
		toggle.set_meta("expanded", _expanded)
		if _expanded:
			var _saved: Dictionary = toggle.get_meta("saved", {})
			for _raw in nodes:
				if _raw is CanvasItem and is_instance_valid(_raw):
					var _id := (_raw as CanvasItem).get_instance_id()
					(_raw as CanvasItem).visible = bool(_saved.get(_id, true))
			toggle.set_meta("saved", {})
		else:
			var _saved := {}
			for _raw in nodes:
				if _raw is CanvasItem and is_instance_valid(_raw):
					var _item := _raw as CanvasItem
					_saved[_item.get_instance_id()] = _item.visible
					_item.visible = false
			toggle.set_meta("saved", _saved)
		toggle.text = "−" if _expanded else "+")


func NewCard() -> PanelContainer:
	var _panel := PanelContainer.new()
	var _margin := MarginContainer.new()
	_margin.add_theme_constant_override("margin_left", 6)
	_margin.add_theme_constant_override("margin_top", 4)
	_margin.add_theme_constant_override("margin_right", 6)
	_margin.add_theme_constant_override("margin_bottom", 4)
	_panel.add_child(_margin)
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 4)
	_margin.add_child(_box)
	_panel.set_meta("box", _box)
	return _panel


func SpinWithLabel(parent: HBoxContainer, caption: String, value: int,
		minV: int, maxV: int, step: int) -> SpinBox:
	parent.add_child(TinyLabel(caption))
	var _spin := SpinBox.new()
	_spin.min_value = minV
	_spin.max_value = maxV
	_spin.step = step
	_spin.value = value
	_spin.custom_minimum_size = Vector2(56, 0)
	parent.add_child(_spin)
	return _spin


func TinyLabel(text: String) -> Label:
	var _label := Label.new()
	_label.text = text
	return _label


## 行内小数字框（成员局部坐标 X/Y 用）：0..63，和生成器盒子撑大上限（64）对齐。
func TinySpin(prefixText: String) -> SpinBox:
	var _spin := SpinBox.new()
	_spin.prefix = prefixText
	_spin.min_value = 0
	_spin.max_value = 63
	_spin.custom_minimum_size = Vector2(64, 0)
	return _spin


func LineText(node) -> String:
	return str((node as LineEdit).text) if node is LineEdit else ""


func SpinValue(node) -> float:
	return float((node as SpinBox).value) if node is SpinBox else 0.0


func SelectOptionMeta(option: OptionButton, id: String) -> void:
	for _i in range(option.item_count):
		if str(option.get_item_metadata(_i)) == id:
			option.select(_i)
			return


func SelectText(option: OptionButton, text: String) -> void:
	for _i in range(option.item_count):
		if option.get_item_text(_i) == text:
			option.select(_i)
			return


func DialogueTags() -> Array:
	var _tags: Array = []
	var _dir := DirAccess.open(DIALOGUE_DIR)
	if _dir == null:
		return _tags
	for _file in _dir.get_files():
		if _file.get_extension().to_lower() == "json":
			_tags.append(_file.get_basename())
	_tags.sort()
	return _tags


