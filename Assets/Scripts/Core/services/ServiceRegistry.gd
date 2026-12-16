# 服务注册表 , 模块只按 id 取服务 .
class_name ServiceRegistry
extends RefCounted

# 服务登记完成 .
signal ServiceRegistered(id: StringName, service: Variant)
# 服务移除 .
signal ServiceRemoved(id: StringName)

# 服务表 .
var services: Dictionary = {}


# 登记一个服务 .
func Register(id: StringName, service: Variant) -> void:
	if services.has(id):
		push_warning("服务重复注册，后注册覆盖前一个: " + str(id))
	services[id] = service
	ServiceRegistered.emit(id, service)


# 移除一个服务 .
func Unregister(id: StringName) -> void:
	if not services.has(id):
		return
	services.erase(id)
	ServiceRemoved.emit(id)


# 服务是否已登记 .
func Has(id: StringName) -> bool:
	return services.has(id)


# 按 id 取服务 , 不存在返回空 .
func GetService(id: StringName) -> Variant:
	return services.get(id)


# 按 id 取服务 , 不存在时报错 .
func Require(id: StringName) -> Variant:
	if not services.has(id):
		push_error("服务未注册: " + str(id))
		return null
	return services[id]


# 取全部服务 id .
func Ids() -> Array:
	return services.keys()


# 清空全部服务 .
func Clear() -> void:
	# 遍历已登记服务 .
	for _id in services.keys():
		ServiceRemoved.emit(_id)
	services.clear()
