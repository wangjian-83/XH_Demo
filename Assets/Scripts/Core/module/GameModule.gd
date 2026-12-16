# 功能模块基类，统一处理模块初始化，服务登记和销毁。
class_name GameModule
extends Node

# 底座引用 .
var KernelRef: Node
# 模块 id .
var ModuleId: StringName = &""
# 模块依赖 id 列表 .
var Dependencies: Array = []
# 本模块已登记的服务 .
var registeredServices: Dictionary = {}


# 接收底座与模块元信息 .
func Configure(kernelRef: Node, meta: Dictionary) -> void:
	KernelRef = kernelRef
	ModuleId = StringName(meta.get("id", ModuleId))
	Dependencies = meta.get("deps", []).duplicate()


# 模块装载 , 子类覆盖 .
func Setup() -> bool:
	return true


# 模块激活 , 子类覆盖 .
func Activate() -> bool:
	return true


# 模块停用 , 子类覆盖 .
func Deactivate() -> void:
	pass


# 模块卸载 , 默认摘掉它登记过的服务 .
func Teardown() -> void:
	UnregisterServices()


# 登记一个服务 .
func RegisterService(id: StringName, service: Variant) -> void:
	KernelRef.Services.Register(id, service)
	registeredServices[id] = service


# 摘掉本模块登记过的全部服务 .
func UnregisterServices() -> void:
	# 遍历本模块登记的服务 .
	for _id in registeredServices.keys():
		KernelRef.Services.Unregister(_id)
	registeredServices.clear()


# 按 id 取服务 , 不存在时报错 .
func Svc(id: StringName) -> Variant:
	return KernelRef.Services.Require(id)


# 取全局事件总线 .
func Events() -> EventBus:
	return KernelRef.Events


# 取存档仓库 .
func Saves() -> SaveStore:
	return KernelRef.Saves


# 取内容网关 .
func Assets() -> AssetGateway:
	return KernelRef.Assets
