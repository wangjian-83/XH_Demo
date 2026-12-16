# 广告后端注册表 , 平台名到广告后端脚本 .
extends RefCounted

# 平台名到广告后端脚本路径 .
const BACKENDS := {
	"mock": "res://Assets/Scripts/Core/platform/MockAdBackend.gd",
	"desktop": "res://Assets/Scripts/Core/platform/MockAdBackend.gd",
	"douyin": "res://Assets/Scripts/Core/platform/DouyinAdBackend.gd",
	"wechat": "res://Assets/Scripts/Core/platform/WechatAdBackend.gd",
	"android": "res://Assets/Scripts/Core/platform/AndroidAdBackend.gd",
}


# 按平台名创建一个广告后端 .
static func Create(name: String) -> RefCounted:
	# 后端脚本路径 .
	var _path := str(BACKENDS.get(name, ""))
	if _path.is_empty():
		return null
	# 后端脚本资源 .
	var _script := load(_path)
	if _script == null:
		return null
	# 广告后端实例 .
	var _backend: Variant = _script.new()
	return _backend if _backend != null else null


# 平台名是否已登记 .
static func Has(name: String) -> bool:
	return BACKENDS.has(name)
