class_name AdventureMgr
extends RefCounted

# adventure 模块固定入口 .
# 空服务脚本 , 模块未装载时使用 .
const NULL_SERVICE := preload("res://Assets/Scripts/Adventure/NullAdventureService.gd")

# 当前冒险服务实例 .
static var Instance = null
# 模块是否已经装载并激活 .
static var live := false

# 启动时先挂空服务 .
static func _static_init() -> void:
	Instance = NULL_SERVICE.new()
	live = false


# 绑定真实服务并标记为已装载 .
static func Bind(service) -> void:
	Instance = service
	live = true


# 解绑真实服务并换回空服务 .
static func Unbind(service) -> void:
	if Instance == service:
		Instance = NULL_SERVICE.new()
		live = false


# 当前是否已经挂上真实冒险服务 .
static func IsLive() -> bool:
	return live
