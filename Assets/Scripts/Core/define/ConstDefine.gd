class_name ConstDefine
extends RefCounted




const SCENE_BOOT := "res://Assets/Scene/Boot/boot.tscn"

const SCENE_LOGIN := "res://Assets/Scene/Login/login.tscn"

const SCENE_CHARACTER_SELECT := "res://Assets/Resources/UI/Views/CharacterSelectView.tscn"

const SCENE_WORLD := "res://Assets/Scene/World/WorldView.tscn"



const FIELD_SELECT_PAGE := "selectPage"

const SELECT_PAGE_HERO := "hero"

const SELECT_PAGE_SCENE := "scene"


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

const MODULE_QUEST := "quest"

const MODULE_AUDIO := "audio"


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

const SERVICE_QUEST := &"quest"

const SERVICE_AUDIO := &"audio"

const SERVICE_CRAFT := &"craft"

const SERVICE_NET := &"net"

const SERVICE_SOCIAL := &"social"

const SERVICE_ACCOUNT := &"account"

const SERVICE_ADS := &"ads"


const SAVE_BODY_LIMIT := 262144


const FIELD_WORLD_EVENTS := "worldEvents"

const FIELD_INTERACTABLES := "interactables"

const FIELD_DAY_MINUTES := "dayMinutes"

const FIELD_NIGHT_MINUTES := "nightMinutes"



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

const FIELD_REVEAL_RADIUS := "revealRadius"

const FIELD_REVEAL_STEP := "revealStep"

const FIELD_WIND_SPEED_LIGHT := "windSpeedLight"

const FIELD_WIND_SPEED_MODERATE := "windSpeedModerate"


const WIND_KIND_LIGHT := "lightWind"

const WIND_KIND_MODERATE := "moderateWind"

const WIND_KINDS := [WIND_KIND_LIGHT, WIND_KIND_MODERATE]

const FIELD_SKILL_CONFIRM := "settings/skillConfirm"


const FIELD_MOVE_MODE := "settings/moveMode"

const MOVE_MODE_CLICK := "click"

const MOVE_MODE_DIRECT := "direct"


const FIELD_DOOR_TRIGGER := "settings/doorTrigger"

const DOOR_TRIGGER_AUTO := "auto"

const DOOR_TRIGGER_CONFIRM := "confirm"





const FIELD_AUDIO_MUSIC := "settings/musicVolume"

const FIELD_AUDIO_SFX := "settings/sfxVolume"

const AUDIO_MUSIC_DEFAULT := 0.25

const AUDIO_SFX_DEFAULT := 1.0


const AUDIO_ZONE_WORLD := "world"

const AUDIO_ZONE_BATTLE := "battle"


const MUSIC_WORLD_DEFAULT := "bgmDaoshu"

const FIELD_MUSIC_REGIONS := "musicRegions"

const MUSIC_BATTLE_DEFAULT := "bgmBattle"

const MAP_INDEX_PATH := "res://Assets/Resources/MapData/current.json"




const FIELD_FOG := "fog"

const FIELD_FOG_DENSITY_MIN := "densityMin"

const FIELD_FOG_DENSITY_MAX := "densityMax"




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



const FIELD_BIRD_TRACKS := "tracks"



const COLOR_GOLD := Color("e8c77a")

const COLOR_MUTED := Color("9c9483")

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
