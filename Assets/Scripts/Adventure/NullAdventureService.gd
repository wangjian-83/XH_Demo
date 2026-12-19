class_name NullAdventureService
extends RefCounted

# 空服务没有角色跑局。
func runForCharacter(id: String) -> Dictionary:
	return {}


func requestResume(_fromExit := false) -> void:
	pass


func takeResumeRequest() -> bool:
	return false


func takeExitResumeRequest() -> bool:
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
