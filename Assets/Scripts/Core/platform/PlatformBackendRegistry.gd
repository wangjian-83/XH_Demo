# 平台后端注册表 , 平台名到脚本路径 .
extends RefCounted

# 平台名到脚本路径 .
const BACKENDS := {
	"desktop": "res://Assets/Scripts/Core/platform/DesktopPlatformBackend.gd",
	"douyin": "res://Assets/Scripts/Core/platform/DouyinPlatformBackend.gd",
	"wechat": "res://Assets/Scripts/Core/platform/WechatPlatformBackend.gd",
	"android": "res://Assets/Scripts/Core/platform/AndroidPlatformBackend.gd",
	"tiktok": "res://Assets/Scripts/Core/platform/TiktokPlatformBackend.gd",
	"taptap": "res://Assets/Scripts/Core/platform/TaptapPlatformBackend.gd",
}


# 按平台名创建一个后端 .
static func Create(name: String) -> RefCounted:
	# 后端脚本路径 .
	var _path := str(BACKENDS.get(name, ""))
	if _path.is_empty():
		return null
	# 后端脚本资源 .
	var _script := load(_path)
	if _script == null:
		return null
	# 平台后端实例 .
	var _backend: Variant = _script.new()
	return _backend if _backend != null else null


# 平台名是否已登记 .
static func Has(name: String) -> bool:
	return BACKENDS.has(name)
