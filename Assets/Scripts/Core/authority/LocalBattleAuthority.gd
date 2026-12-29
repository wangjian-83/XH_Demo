# 本地战斗执行块 , 包装现有战斗服务 .
class_name LocalBattleAuthority
extends "res://Assets/Scripts/Core/authority/BattleAuthority.gd"

#region 变量
# 被包装的战斗服务 .
var service = null

# 本场已记录的战斗动作 .
var actions: Array = []

# 最近一次生成的结算包 .
var lastSettlementPacket: Dictionary = {}
#endregion


#region 函数
# 注入战斗服务 .
func Bind(serviceRef) -> void:
	service = serviceRef


# 开始战斗。战斗服务没绑定时返回未实现错误。
func Start(request: Dictionary) -> Dictionary:
	actions.clear()
	lastSettlementPacket = {}
	if service == null or not service.has_method("StartBattle"):
		return {"ok": false, "error": "notImplemented"}
	# 开战结果 .
	var _result: Dictionary = service.StartBattle(request)
	state = {"request": request, "result": _result}
	return _result


# 异步开始战斗 , 兼容协程战斗服务 .
func StartAsync(request: Dictionary) -> Dictionary:
	actions.clear()
	lastSettlementPacket = {}
	if service == null or not service.has_method("StartBattle"):
		return {"ok": false, "error": "notImplemented"}
	# 开战结果 .
	var _result: Dictionary = await service.StartBattle(request)
	state = {"request": request, "result": _result}
	return _result


# 记录一个战斗动作 , 存深拷贝 .
func RecordAction(action: Dictionary) -> void:
	actions.append(action.duplicate(true))


# 生成结算包并发出结束信号 .
func Settle(payload: Dictionary) -> Dictionary:
	var _seed: int = int(payload.get("seed", 0))
	var _roster: Dictionary = {}
	var _rosterValue: Variant = payload.get("roster", {})
	if _rosterValue is Dictionary:
		_roster = _rosterValue
	var _settleActions: Array = actions
	var _actionsValue: Variant = payload.get("actions", null)
	if payload.has("actions") and _actionsValue is Array:
		_settleActions = _actionsValue
	var _resultData: Dictionary = {}
	var _resultValue: Variant = payload.get("result", {})
	if _resultValue is Dictionary:
		_resultData = _resultValue
	var _packet: Dictionary = BuildSettlementPacket(_seed, _roster, _settleActions, _resultData)
	lastSettlementPacket = _packet
	state["settlement"] = lastSettlementPacket
	Finished.emit(lastSettlementPacket)
	return {"ok": true, "packet": lastSettlementPacket}


# 当前是什么模式（本地还是远端）。
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_LOCAL
#endregion
