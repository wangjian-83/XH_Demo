class_name UtilMgr
extends RefCounted

# util 模块的固定入口。实现块由模块 setup 时挂上，调用方只认 Instance。
# 模块没装载时挂的是空执行块：Instance 永不为 null，调用点拿到的永远是同方法集的对象。

const NULL_SERVICE := preload("res://Assets/Scripts/Util/NullUtilService.gd")

# 当前生效的工具服务 , 永不为空 .
static var Instance = null
# 是否已挂上真实服务 .
static var live := false


# 静态初始化空执行块 .
static func _static_init() -> void:
	Instance = NULL_SERVICE.new()
	live = false


# 绑定真实工具服务 .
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
