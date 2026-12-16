class_name BattleModelDefine
extends RefCounted

# 战斗通用常量: 阵营, 棋盘尺寸与状态类别表 .

# 我方阵营 .
const SIDE_BLUE := "blue"
# 敌方阵营 .
const SIDE_RED := "red"

# 棋盘列数 .
const COLS := 12
# 棋盘行数 .
const ROWS := 8

# 行动锁状态 .
const ACTION_LOCKS := ["眩晕", "昏迷", "石化", "冻结"]
# 免疫状态 .
const IMMUNE_IDS := ["冻结"]
# 石化的状态 .
const PETRIFY_IDS := ["石化"]
# 无敌状态 .
const INVINCIBLE_IDS := ["无敌"]
# 沉默状态 .
const MAGIC_LOCK_IDS := ["沉默"]
# 封印状态 .
const ULTIMATE_LOCK_IDS := ["封印"]
# 定身状态 .
const BASIC_LOCK_IDS := ["定身"]
# 麻痹状态 .
const PHYSICAL_LOCK_IDS := ["麻痹"]
# 混乱状态 .
const RANDOM_TARGET_IDS := ["混乱"]
