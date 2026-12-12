class_name MemoryMgr
extends RefCounted

# 记忆分支固定入口；实现块由模块 setup 时挂上，teardown 时摘掉。
# 模块没装载时挂的是空执行块：Instance 永不为 null，调用点拿到的永远是同方法集的对象。
# 记忆是 AI 之上的独立分支：拔掉（不装 / unbind）后 bias 恒 1.0、remember 空转、
# snapshot 空，AI 与整体项目行为完全不变。

const NULL_SERVICE := preload("res://Assets/Scripts/AI/NullMemoryService.gd")

# 当前生效的记忆服务 , 永不为空 .
static var Instance = null
# 是否已挂上真实服务 .
static var live := false


# 静态初始化空执行块 .
static func _static_init() -> void:
	Instance = NULL_SERVICE.new()
	live = false


# 绑定真实记忆服务 .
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
