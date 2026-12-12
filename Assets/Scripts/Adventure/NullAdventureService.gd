class_name NullAdventureService
extends RefCounted

# adventure 模块没装载时的空执行块,登录分流照常走，没有可恢复的跑局 .
# hasrunsnapshot .
func HasRunSnapshot() -> bool:
	return false


# 设置待处理地图路径 .
func SetPendingMapPath(_path: String) -> void:
	pass


# 取待处理地图路径 .
func TakePendingMapPath() -> String:
	return ""


# 制造能力 .
func CraftCapabilities() -> Array:
	return []


# has制造能力 .
func HasCraftCapability(_capability: String) -> bool:
	return false


# add制造能力 .
func AddCraftCapability(_capability: String) -> bool:
	return false


# remove制造能力 .
func RemoveCraftCapability(_capability: String) -> bool:
	return false


# clear制造能力 .
func ClearCraftCapabilities() -> bool:
	return false
