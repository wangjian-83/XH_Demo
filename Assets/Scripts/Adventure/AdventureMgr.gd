class_name AdventureMgr
extends RefCounted

# adventure 模块固定入口 .
# 常量: 空服务 .
const NULL_SERVICE := preload("res://Assets/Scripts/Adventure/NullAdventureService.gd")

# 实例 .
static var Instance = null
# 运行 .
static var live := false

# 启动时先挂空服务 .
static func _static_init() -> void:
	Instance = NULL_SERVICE.new()
	live = false


# 绑定实现块, 标记已装载 .
static func Bind(service) -> void:
	Instance = service
	live = true


# 解绑实现块, 换回空服务 .
static func Unbind(service) -> void:
	if Instance == service:
		Instance = NULL_SERVICE.new()
		live = false


# is运行 .
static func IsLive() -> bool:
	return live
