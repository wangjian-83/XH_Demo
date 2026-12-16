# 本地战斗执行块 , 包装现有战斗服务 .
class_name LocalBattleAuthority
extends "res://Assets/Scripts/Core/authority/BattleAuthority.gd"

# 被包装的战斗服务 .
var service = null


# 注入战斗服务 .
func Bind(serviceRef) -> void:
	service = serviceRef


# 开始战斗。战斗服务没绑定时返回未实现错误。
func Start(request: Dictionary) -> Dictionary:
	if service == null or not service.has_method("StartBattle"):
		return {"ok": false, "error": "notImplemented"}
	# 开战结果 .
	var _result: Dictionary = service.StartBattle(request)
	state = {"request": request, "result": _result}
	return _result


# 当前是什么模式（本地还是远端）。
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_LOCAL
