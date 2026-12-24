class_name PersonalityMgr
extends RefCounted

# 性格库门面；实现块由 AI 模块装配时挂上，销毁时摘掉。
# 没挂上时用空实现：Instance 永远不为 null，调用方拿到的永远是同一套方法的对象。
# 拔出（关开关 / 不装 / unbind）时谁都没有性格分，镜像与打分自然落空。

const NULL_SERVICE := preload("res://Assets/Scripts/AI/libraries/personality/NullPersonalityService.gd")

# 当前生效的性格服务 , 永不为空 .
static var Instance = null
# 是否已挂上真实服务 .
static var live := false


# 创建空实现。
static func _static_init() -> void:
	Instance = NULL_SERVICE.new()
	live = false


# 绑定真实性格服务 .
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
