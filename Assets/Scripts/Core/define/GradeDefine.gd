# 境界品阶表 , 物品 tier 与角色 rarity 共用的 1~8 档 .
class_name GradeDefine
extends RefCounted

# 品阶枚举 .
enum Grade {
	# 八档品阶 , 数值越大境界越高 .
	MORTAL = 1,
	QI_REFINING = 2,
	FOUNDATION = 3,
	CORE_FORMATION = 4,
	EARTH_IMMORTAL = 5,
	HEAVEN_IMMORTAL = 6,
	GOLDEN_IMMORTAL = 7,
	CREATOR = 8,
}

# 各品阶名称 .
const NAMES := {
	Grade.MORTAL: "普通人",
	# 品阶名称与枚举值一一对应 .
	Grade.QI_REFINING: "炼气",
	Grade.FOUNDATION: "筑基",
	Grade.CORE_FORMATION: "结丹",
	Grade.EARTH_IMMORTAL: "地仙",
	Grade.HEAVEN_IMMORTAL: "天仙",
	Grade.GOLDEN_IMMORTAL: "金仙",
	Grade.CREATOR: "创世",
}

# 各品阶主色 .
const COLORS := {
	Grade.MORTAL: Color("e8e6df"),
	# 每个品阶对应的主题颜色 .
	Grade.QI_REFINING: Color("6cc38d"),
	Grade.FOUNDATION: Color("77a9d8"),
	Grade.CORE_FORMATION: Color("b58cf0"),
	Grade.EARTH_IMMORTAL: Color("e6954a"),
	Grade.HEAVEN_IMMORTAL: Color("d95c52"),
	Grade.GOLDEN_IMMORTAL: Color("e8c77a"),
	Grade.CREATOR: Color("0a0a0c"),
}

# 需要换浅色文字的品阶 .
const TEXT_COLORS := {
	Grade.CREATOR: Color("d8d8de"),
}

# 未登记品阶的默认色 .
const DEFAULT_COLOR := Color("9c9483")


# 取品阶主色 .
static func ColorOf(grade: int) -> Color:
	return COLORS.get(grade, DEFAULT_COLOR)


# 取品阶文字色 , 未登记时跟随主色 .
static func TextColorOf(grade: int) -> Color:
	return TEXT_COLORS.get(grade, ColorOf(grade))


# 取品阶名称 .
static func NameOf(grade: int) -> String:
	return str(NAMES.get(grade, ""))
