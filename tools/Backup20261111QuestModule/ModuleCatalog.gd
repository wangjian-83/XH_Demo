class_name ModuleCatalog
extends RefCounted

## 插座清单。新增一个功能 = 加一行 + 新建 modules/<id>/Module.gd。
## 依赖不满足时只跳过该模块，不拖垮底座。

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
}


static func GetDefinition(id: String) -> Dictionary:
	return MODULES.get(id, {})


static func AllIds() -> Array:
	return MODULES.keys()


static func IsKnown(id: String) -> bool:
	return MODULES.has(id)


static func IsRequired(id: String) -> bool:
	return bool(GetDefinition(id).get("required", false))
