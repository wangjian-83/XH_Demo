class_name BattleMgr
extends RefCounted

# battle 模块固定入口, 实现块由模块 setup 时挂上, teardown 时摘掉 .
# 模块未装载时挂空执行块, Instance 永不为 null .

# 空执行块脚本 .
const NULL_SERVICE := preload("res://Assets/Scripts/Battle/NullBattleService.gd")

# 当前战斗服务 .
static var Instance = null
# 是否挂上真实服务 .
static var live := false


# 静态初始化空执行块 .
static func _static_init() -> void:
	Instance = NULL_SERVICE.new()
	live = false


# 绑定真实战斗服务 .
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
