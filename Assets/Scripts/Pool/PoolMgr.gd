# 池模块入口 , 负责绑定与换回池服务 .
class_name PoolMgr
extends RefCounted

# 空执行块 .
const NULL_SERVICE := preload("res://Assets/Scripts/Pool/NullPoolService.gd")

# 当前生效的池服务 , 永不为空 .
static var Instance = null
# 是否已挂上真实服务 .
static var live := false


# 静态初始化空执行块 .
static func _static_init() -> void:
	Instance = NULL_SERVICE.new()
	live = false


# 绑定真实池服务 .
static func Bind(service) -> void:
	Instance = service
	live = true


# 换回空执行块 .
static func Unbind(service) -> void:
	if Instance == service:
		Instance = NULL_SERVICE.new()
		live = false


# 当前是否挂上真实服务 .
static func IsLive() -> bool:
	return live
