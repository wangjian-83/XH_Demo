# 模块清单，新增模块在这里加一行。
class_name ModuleCatalog
extends RefCounted

# 模块登记表 , 键为模块 id .
const MODULES := {
	# 输入模块 , 负责按键路由和键位绑定 .
	"input": {
		"path": "res://Assets/Scripts/Input/Module.gd",
		"deps": [],
	},
	# 数据模块 , 负责内容表读取和背包数据 , 必需装载 .
	"data": {
		"path": "res://Assets/Scripts/Data/Module.gd",
		"deps": [],
		"required": true,
	},
	# 节点池模块 .
	"pool": {
		"path": "res://Assets/Scripts/Pool/Module.gd",
		"deps": [],
	},
	# 通用工具模块 .
	"util": {
		"path": "res://Assets/Scripts/Util/Module.gd",
		"deps": [],
	},
	# 时钟模块 , 负责昼夜时间 .
	"clock": {
		"path": "res://Assets/Scripts/Clock/Module.gd",
		"deps": [],
	},
	# 界面模块 , 依赖数据，时钟和养成 .
	"ui": {
		"path": "res://Assets/Scripts/UI/Module.gd",
		"deps": ["data", "clock", "meta"],
	},
	# AI 模块 , 依赖数据模块 .
	"ai": {
		"path": "res://Assets/Scripts/AI/Module.gd",
		"deps": ["data"],
	},
	# 养成模块 , 依赖数据模块 .
	"meta": {
		"path": "res://Assets/Scripts/Meta/Module.gd",
		"deps": ["data"],
	},
	# 战斗模块 , 依赖数据，节点池，界面，AI 和养成 .
	"battle": {
		"path": "res://Assets/Scripts/Battle/Module.gd",
		"deps": ["data", "pool", "ui", "ai", "meta"],
	},
	# 大世界模块 , 依赖数据，养成，节点池，时钟和 AI .
	"adventure": {
		"path": "res://Assets/Scripts/Adventure/Module.gd",
		"deps": ["data", "meta", "pool", "clock", "ai"],
	},
	# 任务模块 , 依赖数据模块 .
	"quest": {
		"path": "res://Assets/Scripts/Quest/Module.gd",
		"deps": ["data"],
	},
	# 音频模块 .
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
