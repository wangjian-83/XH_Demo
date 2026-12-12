class_name QuestMgr
extends RefCounted

## quest 模块固定入口；实现块由模块 setup 时挂上，teardown 时摘掉。
## 模块没装载时挂的是空执行块：Instance 永不为 null，调用点拿到的永远是同方法集的对象。
## 世界（world_view）只经这一条线调用任务系统：attach_hud / detach_hud / toggle_detail / close_detail_if_open。

const NULL_SERVICE := preload("res://Assets/Scripts/Quest/NullQuestService.gd")

static var Instance = null
static var live := false


static func _static_init() -> void:
	Instance = NULL_SERVICE.new()
	live = false


static func Bind(service) -> void:
	Instance = service
	live = true


static func Unbind(service) -> void:
	if Instance == service:
		Instance = NULL_SERVICE.new()
		live = false


static func IsLive() -> bool:
	return live