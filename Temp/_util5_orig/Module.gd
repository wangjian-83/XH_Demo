extends GameModule

# 工具服务脚本 .
const UTIL_SERVICE := preload("res://Assets/Scripts/Util/UtilService.gd")
# 工具模块入口 .
const UTIL_MGR := preload("res://Assets/Scripts/Util/UtilMgr.gd")

# 工具服务实例 .
var Service


# 装配工具服务并登记 .
func Setup() -> bool:
	Service = UTIL_SERVICE.new()
	RegisterService(ConstDefine.SERVICE_UTIL, Service)
	UTIL_MGR.Bind(Service)
	return true


# 摘掉服务 .
func Teardown() -> void:
	UTIL_MGR.Unbind(Service)
	Service = null
	super.Teardown()
