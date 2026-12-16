# 数据变更接口。加钱，扣钱，加减物品都从这里走。
class_name DataAuthority
extends RefCounted

# 公共常量。
const PROTOCOL := preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")


# 增加货币 .
func GrantCurrency(_data: Variant, _key: String, _amount: int) -> void:
	pass


# 扣除货币 , 余额不足返回 false .
func SpendCurrency(_data: Variant, _key: String, _amount: int) -> bool:
	return false


# 发放可堆叠物品 .
func GrantItem(_data: Variant, _defId: String, _qty: int, _targetSlot: int) -> Dictionary:
	return {"ok": false, "error": "notImplemented"}


# 移除可堆叠物品 .
func RemoveItem(_data: Variant, _uid: String, _qty: int) -> bool:
	return false


# 发放独特物品 , 一件一格 .
func GrantInstance(_data: Variant, _instance: Dictionary, _targetSlot: int) -> Dictionary:
	return {"ok": false, "error": "notImplemented"}


# 当前是什么模式（本地还是远端）。
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_LOCAL
