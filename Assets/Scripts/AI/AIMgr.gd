class_name AIMgr
extends RefCounted

# ai 模块固定入口；实现块由模块 setup 时挂上，teardown 时摘掉。
# 模块没装载时用空实现：Instance 永远不为 null，调用方拿到的永远是同一套方法的对象。

const NULL_SERVICE := preload("res://Assets/Scripts/AI/NullAIService.gd")

# 当前生效的 AI 服务 , 永不为空 .
static var Instance = null
# 是否已挂上真实服务 .
static var live := false


# 创建空实现。
static func _static_init() -> void:
	Instance = NULL_SERVICE.new()
	live = false


# 绑定真实 AI 服务 .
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
