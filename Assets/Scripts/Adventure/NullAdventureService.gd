class_name NullAdventureService
extends RefCounted

# 冒险模块未装载时使用的空服务 , 登录流程照常运行 , 但没有可恢复的跑局 .
# 空服务没有可恢复的跑局快照 .
func HasRunSnapshot() -> bool:
	return false


# 设置待处理地图路径 .
func SetPendingMapPath(_path: String) -> void:
	pass


# 取待处理地图路径 .
func TakePendingMapPath() -> String:
	return ""


# 空服务的制作能力列表为空 .
func CraftCapabilities() -> Array:
	return []


# 空服务不提供制作能力 .
func HasCraftCapability(_capability: String) -> bool:
	return false


# 空服务无法添加制作能力 .
func AddCraftCapability(_capability: String) -> bool:
	return false


# 空服务无法移除制作能力 .
func RemoveCraftCapability(_capability: String) -> bool:
	return false


# 空服务无法清空制作能力 .
func ClearCraftCapabilities() -> bool:
	return false
