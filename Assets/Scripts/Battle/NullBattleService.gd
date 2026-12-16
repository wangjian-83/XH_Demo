class_name NullBattleService
extends RefCounted

# battle 模块未装载时的空实现, 开不了战也不处于战斗中 .
# StartBattle 直接返回不可用结果, 调用方 await 也不会卡住 .

# 战斗结束信号, 空块保留但不发射 .
signal BattleFinished(result: Dictionary)


# 开战, 恒返回不可用 .
func StartBattle(_request: Dictionary) -> Dictionary:
	return {
		"ok": false,
		"victory": false,
		"error": "unavailable",
		"message": "战斗模块未装载",
	}


# 是否战斗中, 恒 false .
func IsActive() -> bool:
	return false


# 取战斗内核, 空块返回 null .
func GetRuntime() -> Variant:
	return null


# 取战前请求, 空块返回空 .
func GetRequest() -> Dictionary:
	return {}


# 取战斗标题, 空块返回空串 .
func GetTitle() -> String:
	return ""


# 结算预览, 空块返回空 .
func PrepareResult() -> Dictionary:
	return {}


# 结算存盘，空实现不做任何事。
func CompleteBattle() -> void:
	pass


# 当前战斗状态, 空块返回空 .
func GetState() -> Dictionary:
	return {}
