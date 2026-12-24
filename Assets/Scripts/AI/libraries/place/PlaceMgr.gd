class_name PlaceMgr
extends RefCounted

# 地点库门面；实现块由世界侧装配时挂上，销毁时摘掉。
# 没挂上时用空实现：Instance 永远不为 null，调用方拿到的永远是同一套方法的对象。
# 拔出（关开关 / 不装 / unbind）时 Nearest 返回空字典，goto/useObject 退回旧坐标分支。

const NULL_SERVICE := preload("res://Assets/Scripts/AI/libraries/place/NullPlaceService.gd")

# 当前生效的地点服务 , 永不为空 .
static var Instance = null
# 是否已挂上真实服务 .
static var live := false


# 创建空实现。
static func _static_init() -> void:
	Instance = NULL_SERVICE.new()
	live = false


# 绑定真实地点服务 .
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
