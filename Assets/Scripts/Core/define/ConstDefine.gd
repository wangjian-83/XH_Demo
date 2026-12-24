# 全局常量 , 含场景路径，字段键，模块与服务 id，事件 topic，存档上限与界面配色 .
class_name ConstDefine
extends RefCounted




# 启动场景路径 .
const SCENE_BOOT := "res://Assets/Scene/Boot/boot.tscn"

# 登录场景路径 .
const SCENE_LOGIN := "res://Assets/Scene/Login/login.tscn"

# 选角场景路径 .
const SCENE_CHARACTER_SELECT := "res://Assets/Resources/UI/Views/CharacterSelectView.tscn"

# 当前角色的场景选择营地。
const sceneCamp := "res://Assets/Resources/UI/Views/CampView.tscn"

# 世界场景路径 .
const SCENE_WORLD := "res://Assets/Scene/World/WorldView.tscn"



# 选角页切页字段键 .
const FIELD_SELECT_PAGE := "selectPage"

# 选角页值 , 职业选择 .
const SELECT_PAGE_HERO := "hero"

# 选角页值 , 场景选择 .
const SELECT_PAGE_SCENE := "scene"


# 数据模块 id .
const MODULE_DATA := "data"

# 池模块 id .
const MODULE_POOL := "pool"

# 工具模块 id .
const MODULE_UTIL := "util"

# 输入模块 id .
const MODULE_INPUT := "input"

# 时钟模块 id .
const MODULE_CLOCK := "clock"

# 界面模块 id .
const MODULE_UI := "ui"

# AI 模块 id .
const MODULE_AI := "ai"

# 养成模块 id .
const MODULE_META := "meta"

# 战斗模块 id .
const MODULE_BATTLE := "battle"

# 大世界模块 id .
const MODULE_ADVENTURE := "adventure"

# 任务模块 id .
const MODULE_QUEST := "quest"

# 音频模块 id .
const MODULE_AUDIO := "audio"


# 事件总线服务 id .
const SERVICE_EVENTS := &"events"

# 配置库服务 id .
const SERVICE_CONFIG := &"config"

# 存档仓库服务 id .
const SERVICE_SAVES := &"saves"

# 资源网关服务 id .
const SERVICE_ASSETS := &"assets"

# 场景路由服务 id .
const SERVICE_SCENE := &"scene"

# 平台桥服务 id .
const SERVICE_PLATFORM := &"platform"

# 热更新服务 id .
const SERVICE_HOTUPDATE := &"hotupdate"

# 数据服务 id .
const SERVICE_DATA := &"data"

# 池服务 id .
const SERVICE_POOL := &"pool"

# 工具服务 id .
const SERVICE_UTIL := &"util"

# 输入服务 id .
const SERVICE_INPUT := &"input"

# 时钟服务 id .
const SERVICE_CLOCK := &"clock"

# 界面服务 id .
const SERVICE_UI := &"ui"

# AI 服务 id .
const SERVICE_AI := &"ai"

# 养成服务 id .
const SERVICE_META := &"meta"

# 战斗服务 id .
const SERVICE_BATTLE := &"battle"

# 技能服务 id .
const SERVICE_SKILLS := &"skills"

# 大世界服务 id .
const SERVICE_ADVENTURE := &"adventure"

# 任务服务 id .
const SERVICE_QUEST := &"quest"

# 音频服务 id .
const SERVICE_AUDIO := &"audio"

# 制作服务 id .
const SERVICE_CRAFT := &"craft"

# 网络服务 id .
const SERVICE_NET := &"net"

# 社交服务 id .
const SERVICE_SOCIAL := &"social"

# 账号服务 id .
const SERVICE_ACCOUNT := &"account"

# 广告服务 id .
const SERVICE_ADS := &"ads"


# 存档上传体最大字节数 .
const SAVE_BODY_LIMIT := 262144


# 世界事件字段键 .
const FIELD_WORLD_EVENTS := "worldEvents"

# 可交互物字段键 .
const FIELD_INTERACTABLES := "interactables"

# 白天时长字段键 .
const FIELD_DAY_MINUTES := "dayMinutes"

# 夜晚时长字段键 .
const FIELD_NIGHT_MINUTES := "nightMinutes"

# 天黑渐变起点钟点字段键 .
const FIELD_DUSK_HOUR := "duskHour"

# 天亮渐变起点钟点字段键 .
const FIELD_DAWN_HOUR := "dawnHour"



# 调参字段键 .
const FIELD_TUNING := "tuning"

## 地图 tuning 里的角色跑速倍率：1.0 = 按角色速度换算出的基准跑速，单张图可微调。
const FIELD_HERO_SPEED := "heroSpeed"

## 大世界等距格相邻中心距（像素）：TILE 176×88 的斜邻 = √(88²+44²) ≈ 98.39。
const WORLD_CELL_STEP_PX := 98.39
## 战场：每 5 点速度 = 1 格移动范围（速度 20 → 4 格；每 +5 点 +1 格）。
const BATTLE_SPEED_PER_CELL := 5.0
## 速度点 → 大世界像素/秒 = 15。锚点：剑客基准 20 点 = 300 像素/秒 = 100%。
## 即每 +1 点速度 = +15 像素/秒 = 基准的 5%（每 +5 点 = +1 战场格）。
const WORLD_PX_PER_SPEED := 15.0

# 揭示半径字段键 .
const FIELD_REVEAL_RADIUS := "revealRadius"

# 揭示步长字段键 .
const FIELD_REVEAL_STEP := "revealStep"

# 微风速度字段键 .
const FIELD_WIND_SPEED_LIGHT := "windSpeedLight"

# 和风速度字段键 .
const FIELD_WIND_SPEED_MODERATE := "windSpeedModerate"


# 微风类型值 .
const WIND_KIND_LIGHT := "lightWind"

# 和风类型值 .
const WIND_KIND_MODERATE := "moderateWind"

# 全部风类型 .
const WIND_KINDS := [WIND_KIND_LIGHT, WIND_KIND_MODERATE]

# 技能确认设置键 .
const FIELD_SKILL_CONFIRM := "settings/skillConfirm"


# 移动模式设置键 .
const FIELD_MOVE_MODE := "settings/moveMode"

# 点击移动模式值 .
const MOVE_MODE_CLICK := "click"

# 直接移动模式值 .
const MOVE_MODE_DIRECT := "direct"


# 进门触发设置键 .
const FIELD_DOOR_TRIGGER := "settings/doorTrigger"

# 自动进门值 .
const DOOR_TRIGGER_AUTO := "auto"

# 确认进门值 .
const DOOR_TRIGGER_CONFIRM := "confirm"





# 音乐音量设置键 .
const FIELD_AUDIO_MUSIC := "settings/musicVolume"

# 音效音量设置键 .
const FIELD_AUDIO_SFX := "settings/sfxVolume"

# 音乐默认音量 .
const AUDIO_MUSIC_DEFAULT := 0.25

# 音效默认音量 .
const AUDIO_SFX_DEFAULT := 1.0


# 大世界音频域 .
const AUDIO_ZONE_WORLD := "world"

# 战斗音频域 .
const AUDIO_ZONE_BATTLE := "battle"


# 大世界默认音乐 .
const MUSIC_WORLD_DEFAULT := "bgmDaoshu"

# 区域音乐配置键 .
const FIELD_MUSIC_REGIONS := "musicRegions"

# 战斗默认音乐 .
const MUSIC_BATTLE_DEFAULT := "bgmBattle"

# 当前地图索引路径 .
const MAP_INDEX_PATH := "res://Assets/Resources/MapData/current.json"




# 雾配置字段键 .
const FIELD_FOG := "fog"

# 雾最小密度字段键 .
const FIELD_FOG_DENSITY_MIN := "densityMin"

# 雾最大密度字段键 .
const FIELD_FOG_DENSITY_MAX := "densityMax"




# 鸟配置字段键 .
const FIELD_BIRD := "bird"

# 鸟速度字段键 .
const FIELD_BIRD_SPEED := "speed"

# 鸟群规模最小字段键 .
const FIELD_BIRD_WAVE_MIN := "waveMin"

# 鸟群规模最大字段键 .
const FIELD_BIRD_WAVE_MAX := "waveMax"

# 鸟群间隔最小字段键 .
const FIELD_BIRD_GAP_MIN := "gapMin"

# 鸟群间隔最大字段键 .
const FIELD_BIRD_GAP_MAX := "gapMax"

# 鸟休息最短字段键 .
const FIELD_BIRD_REST_MIN := "restMin"

# 鸟休息最长字段键 .
const FIELD_BIRD_REST_MAX := "restMax"

# 鸟最大活跃数字段键 .
const FIELD_BIRD_MAX_ACTIVE := "maxActive"

# 夜间出鸟字段键 .
const FIELD_BIRD_NIGHT_SPAWN := "nightSpawn"

# 雨天出鸟字段键 .
const FIELD_BIRD_RAIN_SPAWN := "rainSpawn"

# 鸟外形字段键 .
const FIELD_BIRD_SHAPES := "shapes"

# 鸟追逐字段键 .
const FIELD_BIRD_CHASE := "chase"



# 鸟音轨字段键 .
const FIELD_BIRD_TRACKS := "tracks"



# 金色主题色 .
const COLOR_GOLD := Color("e8c77a")

# 次要文字色 .
const COLOR_MUTED := Color("9c9483")

# 背景色 .
const COLOR_BG := Color("0b0d14")

# 面板底色 .
const COLOR_PANEL := Color("141a26")

# 次面板底色 .
const COLOR_PANEL_2 := Color("1b2230")

# 边框色 .
const COLOR_BORDER := Color("334055")

# 正文文字色 .
const COLOR_TEXT := Color("ede6d6")

# 红色提示色 .
const COLOR_RED := Color("d95c52")

# 绿色提示色 .
const COLOR_GREEN := Color("6cc38d")

# 蓝色提示色 .
const COLOR_BLUE := Color("77a9d8")

# 按钮悬停底色 .
const COLOR_BUTTON_HOVER := Color("263246")

# 按钮按下底色 .
const COLOR_BUTTON_PRESSED := Color("0f141d")

# 按钮禁用底色 .
const COLOR_BUTTON_DISABLED := Color("121722")

# 按钮禁用边框色 .
const COLOR_BUTTON_DISABLED_BORDER := Color("242b39")

# 输入框底色 .
const COLOR_FIELD := Color("0e121a")

# 输入框边框色 .
const COLOR_FIELD_BORDER := Color("2a3242")



# 把内容 id 统一成字符串 , 整数型浮点去掉小数尾 .
static func IdText(value: Variant) -> String:
	if value is int:
		return str(value)
	if value is float and is_equal_approx(value, roundf(value)):
		return str(int(value))
	# 去空白后的文本 .
	var _text := str(value).strip_edges()
	if _text.is_valid_int():
		return str(int(_text))
	if _text.is_valid_float():
		# 文本转成的数值 .
		var _number := float(_text)
		if is_equal_approx(_number, roundf(_number)):
			return str(int(_number))
	return _text
