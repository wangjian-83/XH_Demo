extends RefCounted

## 移动模型词表 -- 四类介质, 每类介质的参数档, 缺省值.
## 数据表(heroes / enemies 的 locomotion 字段)只写要改的部分, 其余全部回落到这里.
## 缺省 speed 为 300 与 WorldView 原来的主角速度相同, 所以不填数据时行为不变.

const MODE_GROUND := "ground"
## 水面介质标识.
const MODE_WATER := "water"
## 空中介质标识.
const MODE_AIR := "air"
## 地下介质标识.
const MODE_UNDERGROUND := "underground"

## 全部内置介质标识按固定顺序排列.
const MODES := [MODE_GROUND, MODE_WATER, MODE_AIR, MODE_UNDERGROUND]
## 介质标识到中文显示名的映射.
const MODE_NAMES := {
	MODE_GROUND: "地面",
	MODE_WATER: "水面",
	MODE_AIR: "空中",
	MODE_UNDERGROUND: "地下",
}

## 步行档标识.
const TIER_WALK := "walk"
## 奔跑档标识.
const TIER_RUN := "run"
## 潜行档标识.
const TIER_SNEAK := "sneak"
## 游泳档标识.
const TIER_SWIM := "swim"
## 飞行档标识.
const TIER_FLY := "fly"
## 遁地档标识.
const TIER_BURROW := "burrow"

## 每类介质默认用哪一档; 数据没写 default 时用它.
const DEFAULT_TIER := {
	MODE_GROUND: TIER_WALK,
	MODE_WATER: TIER_SWIM,
	MODE_AIR: TIER_FLY,
	MODE_UNDERGROUND: TIER_BURROW,
}

## 每类介质允许哪些档. 数据没写这一档时, 回落到这一档自己的缺省参数,
## 而不是回落到介质的默认档 -- 潜行不该因为数据没写就变成走路.
const TIERS_BY_MODE := {
	MODE_GROUND: [TIER_WALK, TIER_RUN, TIER_SNEAK],
	MODE_WATER: [TIER_SWIM],
	MODE_AIR: [TIER_FLY],
	MODE_UNDERGROUND: [TIER_BURROW],
}

## 每档缺省参数 -- speed 为 屏幕像素/秒; pose 为 姿态标签, 视图按它选动画.
## 走/跑/潜行不是三类介质, 是地面介质下的三档, 差别只在这里.
const DEFAULT_TIERS := {
	TIER_WALK: {"speed": 300.0, "pose": "walk"},
	TIER_RUN: {"speed": 460.0, "pose": "run"},
	TIER_SNEAK: {"speed": 150.0, "pose": "sneak"},
	TIER_SWIM: {"speed": 200.0, "pose": "swim"},
	TIER_FLY: {"speed": 420.0, "pose": "fly"},
	TIER_BURROW: {"speed": 220.0, "pose": "burrow"},
}
