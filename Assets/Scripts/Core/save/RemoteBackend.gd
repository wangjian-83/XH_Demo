# 远端存档后端 , 只调网络服务的存档接口 .
class_name RemoteBackend
extends "res://Assets/Scripts/Core/save/SaveBackend.gd"


# 网络服务可用即视为可用 .
func Available() -> bool:
	return ResolveNet() != null


# 拉远端存档 .
func LoadRemote() -> Dictionary:
	# 网络服务 .
	var _net: Variant = ResolveNet()
	if _net == null:
		return {"ok": false, "error": "offline"}
	# 拉档响应 .
	var _resp: Variant = await _net.GetSave()
	if not (_resp is Dictionary):
		return {"ok": false, "error": "badResponse"}
	return _resp as Dictionary


# 上传存档（统一 3 参数签名，不再使用 get_method_list 反射）.
func Upload(rev: int, body: Dictionary, requestId: String = "") -> Dictionary:
	# 网络服务 .
	var _net: Variant = ResolveNet()
	if _net == null:
		return {"ok": false, "error": "offline"}
	# 推档响应 .
	var _resp: Variant = await _net.PutSave(rev, body, requestId)
	if not (_resp is Dictionary):
		return {"ok": false, "error": "badResponse"}
	return _resp as Dictionary


# 取网络服务 .
func ResolveNet() -> Variant:
	if not is_instance_valid(Kernel):
		return null
	# 服务注册表 .
	var _registry: ServiceRegistry = Kernel.Services
	if _registry == null or not _registry.Has(ConstDefine.SERVICE_NET):
		return null
	# 网络服务实例 .
	var _service: Variant = _registry.Require(ConstDefine.SERVICE_NET)
	if _service == null:
		return null
	if not (_service.has_method("GetSave") and _service.has_method("PutSave")):
		return null
	return _service
