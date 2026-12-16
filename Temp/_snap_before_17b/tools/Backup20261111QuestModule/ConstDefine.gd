class_name ConstDefine
extends RefCounted

## 全局常量：应用级路由、模块 ID、服务 ID。
## 玩法数值不放这里，归各自模块的 Define 类。

const SCENE_BOOT := "res://Assets/Scene/Boot/boot.tscn"
const SCENE_MAIN := "res://Assets/Scene/Main/main.tscn"
const SCENE_CAMP := "res://Assets/Resources/UI/Main/main.tscn"
const SCENE_WORLD := "res://Assets/Scene/World/WorldView.tscn"

const MODULE_DATA := "data"
const MODULE_POOL := "pool"
const MODULE_UTIL := "util"
const MODULE_INPUT := "input"
const MODULE_CLOCK := "clock"
const MODULE_UI := "ui"
const MODULE_AI := "ai"
const MODULE_META := "meta"
const MODULE_BATTLE := "battle"
const MODULE_ADVENTURE := "adventure"

const SERVICE_EVENTS := &"events"
const SERVICE_CONFIG := &"config"
const SERVICE_SAVES := &"saves"
const SERVICE_ASSETS := &"assets"
const SERVICE_SCENE := &"scene"
const SERVICE_PLATFORM := &"platform"
const SERVICE_HOTUPDATE := &"hotupdate"
const SERVICE_DATA := &"data"
const SERVICE_POOL := &"pool"
const SERVICE_UTIL := &"util"
const SERVICE_INPUT := &"input"
const SERVICE_CLOCK := &"clock"
const SERVICE_UI := &"ui"
const SERVICE_AI := &"ai"
const SERVICE_META := &"meta"
const SERVICE_BATTLE := &"battle"
const SERVICE_SKILLS := &"skills"
const SERVICE_ADVENTURE := &"adventure"

## 跨边界字段名与路径：地图 JSON、存档设置里的裸键，写入方与读取方共用一份。
const FIELD_WORLD_EVENTS := "WorldEvents"
## 交互参数：建筑/资源/宝箱/事件盒，跟地图一起存；由随机地图面板维护。
const FIELD_INTERACTABLES := "interactables"
const FIELD_DAY_MINUTES := "dayMinutes"
const FIELD_NIGHT_MINUTES := "nightMinutes"
## 可调数值（Editor 里改、跟着地图存）：角色移动速度、初始视野半径、两档风速倍率、移动揭雾间隔。
## 鸟速倍率 11-03 从这一段搬进 world_events.bird（鸟的参数归鸟那一段，手感段不再管鸟）。
## 风速 11-03 拆成两档：微风一格、中风一格，微风的上限就是中风的下限。
const FIELD_TUNING := "tuning"
const FIELD_HERO_SPEED := "heroSpeed"
const FIELD_REVEAL_RADIUS := "RevealRadius"
const FIELD_REVEAL_STEP := "revealStep"
const FIELD_WIND_SPEED_LIGHT := "windSpeedLight"
const FIELD_WIND_SPEED_MODERATE := "windSpeedModerate"

## 两档风的种类名：Editor 勾选、排班落的 kind、天气件读的都是这两个名。
const WIND_KIND_LIGHT := "lightWind"
const WIND_KIND_MODERATE := "moderateWind"
const WIND_KINDS := [WIND_KIND_LIGHT, WIND_KIND_MODERATE]
const FIELD_SKILL_CONFIRM := "settings/skillConfirm"
## 移动方式：click = 点地寻路；direct = 摇杆/键盘按方向连续走格。
## 存档里没有这一项时按 click 走，保持旧档进游戏就是原来的手感。
const FIELD_MOVE_MODE := "settings/moveMode"
const MOVE_MODE_CLICK := "click"
const MOVE_MODE_DIRECT := "direct"
const MAP_INDEX_PATH := "res://Assets/Resources/MapData/current.json"

## 雾参数（Editor 里调，存进 world_events 下面的 fog 段）。
## 浓度填的是最小~最大两个数（0~1）：每个雾场落地时在这两数之间摇一个值，摇完不回填面板。
## 同一段里两片雾可以一浓一淡；同一个种子重开这张图，摇出来的还是那两个值。
const FIELD_FOG := "fog"
const FIELD_FOG_DENSITY_MIN := "densityMin"
const FIELD_FOG_DENSITY_MAX := "densityMax"

## 飞鸟参数（Editor 里调，存进 world_events 下面的 bird 段）。
## 三条区间填的都是"面板写死的两个数"，进游戏只在两数之间摇落点，摇完不回填面板。
## 单位一律现实秒，与天气那两根条（现实分钟 / 游戏小时）不同口径。
const FIELD_BIRD := "bird"
const FIELD_BIRD_SPEED := "speed"
const FIELD_BIRD_WAVE_MIN := "waveMin"
const FIELD_BIRD_WAVE_MAX := "waveMax"
const FIELD_BIRD_GAP_MIN := "gapMin"
const FIELD_BIRD_GAP_MAX := "gapMax"
const FIELD_BIRD_REST_MIN := "restMin"
const FIELD_BIRD_REST_MAX := "restMax"
const FIELD_BIRD_MAX_ACTIVE := "maxActive"
const FIELD_BIRD_NIGHT_SPAWN := "nightSpawn"
const FIELD_BIRD_RAIN_SPAWN := "rainSpawn"
const FIELD_BIRD_SHAPES := "shapes"
const FIELD_BIRD_CHASE := "chase"
## 轨迹 id 与追鸟档位这两份词表不在这里：玩法词表归 adventure 模块的 AdventureModelDefine。

## 跨模块共用颜色：自 UI 模块 UIService 收口（线二）：Battle 改引这里，不再引 UI 实现类。
const COLOR_GOLD := Color("e8c77a")
const COLOR_MUTED := Color("9c9483")
## UI 色板全量收口（11）：底色/面板/描边/文字三态按钮与输入框色，UI 与 Battle 共用，防两份漂。
const COLOR_BG := Color("0b0d14")
const COLOR_PANEL := Color("141a26")
const COLOR_PANEL_2 := Color("1b2230")
const COLOR_BORDER := Color("334055")
const COLOR_TEXT := Color("ede6d6")
const COLOR_RED := Color("d95c52")
const COLOR_GREEN := Color("6cc38d")
const COLOR_BLUE := Color("77a9d8")
const COLOR_BUTTON_HOVER := Color("263246")
const COLOR_BUTTON_PRESSED := Color("0f141d")
const COLOR_BUTTON_DISABLED := Color("121722")
const COLOR_BUTTON_DISABLED_BORDER := Color("242b39")
const COLOR_FIELD := Color("0e121a")
const COLOR_FIELD_BORDER := Color("2a3242")


## 统一 ID 文本：Godot JSON 会把 1 读成 1.0；int/float/字符串都归一到 "1"。
## 跨模块共用的纯归一，放底座层，调用点不再碰任何模块实现类。
static func IdText(value: Variant) -> String:
	if value is int:
		return str(value)
	if value is float and is_equal_approx(value, roundf(value)):
		return str(int(value))
	var _text := str(value).strip_edges()
	if _text.is_valid_int():
		return str(int(_text))
	if _text.is_valid_float():
		var _number := float(_text)
		if is_equal_approx(_number, roundf(_number)):
			return str(int(_number))
	return _text
