class_name MemoryMgr
extends RefCounted

# 记忆分支固定入口；实现块由模块 setup 时挂上，teardown 时摘掉。
# 模块没装载时用空实现：Instance 永远不为 null，调用方拿到的永远是同一套方法的对象。
# 记忆是 AI 之上的独立分支：拔掉（不装 / unbind）后 bias 恒 1.0，remember 空转，
# snapshot 空，AI 与整体项目行为完全不变。

const NULL_SERVICE := preload("res://Assets/Scripts/AI/NullMemoryService.gd")

# 当前生效的记忆服务 , 永不为空 .
static var Instance = null
# 是否已挂上真实服务 .
static var live := false


# 创建空实现。
static func _static_init() -> void:
	Instance = NULL_SERVICE.new()
	live = false


# 绑定真实记忆服务 .
static func Bind(service) -> void:
	Instance = service
	live = true


# 换回空实现。
static func Unbind(service) -> void:
	if Instance == service:
		Instance = NULL_SERVICE.new()
		live = false


# 当前是否挂上真实服务 .
static func IsLive() -> bool:
	return live
