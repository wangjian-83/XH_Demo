# 模块插座清单 , 新增功能只加一行 .
class_name ModuleCatalog
extends RefCounted

# 模块登记表 , 键为模块 id .
const MODULES := {
	"input": {
		"path": "res://Assets/Scripts/Input/Module.gd",
		"deps": [],
	},
	"data": {
		"path": "res://Assets/Scripts/Data/Module.gd",
		"deps": [],
		"required": true,
	},
	"pool": {
		"path": "res://Assets/Scripts/Pool/Module.gd",
		"deps": [],
	},
	"util": {
		"path": "res://Assets/Scripts/Util/Module.gd",
		"deps": [],
	},
	"clock": {
		"path": "res://Assets/Scripts/Clock/Module.gd",
		"deps": [],
	},
	"ui": {
		"path": "res://Assets/Scripts/UI/Module.gd",
		"deps": ["data", "clock", "meta"],
	},
	"ai": {
		"path": "res://Assets/Scripts/AI/Module.gd",
		"deps": ["data"],
	},
	"meta": {
		"path": "res://Assets/Scripts/Meta/Module.gd",
		"deps": ["data"],
	},
	"battle": {
		"path": "res://Assets/Scripts/Battle/Module.gd",
		"deps": ["data", "pool", "ui", "ai", "meta"],
	},
	"adventure": {
		"path": "res://Assets/Scripts/Adventure/Module.gd",
		"deps": ["data", "meta", "pool", "clock", "ai"],
	},
	"quest": {
		"path": "res://Assets/Scripts/Quest/Module.gd",
		"deps": ["data"],
	},
	"audio": {
		"path": "res://Assets/Scripts/Audio/Module.gd",
		"deps": [],
	},
}


# 取一个模块的定义 , 未登记返回空 .
static func GetDefinition(id: String) -> Dictionary:
	return MODULES.get(id, {})


# 取全部模块 id .
static func AllIds() -> Array:
	return MODULES.keys()


# 判断模块 id 是否已登记 .
static func IsKnown(id: String) -> bool:
	return MODULES.has(id)


# 判断模块是否必需 .
static func IsRequired(id: String) -> bool:
	return bool(GetDefinition(id).get("required", false))
