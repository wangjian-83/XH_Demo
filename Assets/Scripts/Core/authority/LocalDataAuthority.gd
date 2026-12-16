# 本地数据执行块 , 直接改本机存档 .
class_name LocalDataAuthority
extends "res://Assets/Scripts/Core/authority/DataAuthority.gd"


# 增加货币 .
func GrantCurrency(data: Variant, key: String, amount: int) -> void:
	data.call("ApplyCurrencyDelta", key, amount)


# 扣除货币 , 余额不足返回 false .
func SpendCurrency(data: Variant, key: String, amount: int) -> bool:
	if amount <= 0:
		return true
	if int(data.call("GetCurrency", key)) < amount:
		return false
	data.call("ApplyCurrencyDelta", key, -amount)
	return true


# 发放可堆叠物品 .
func GrantItem(data: Variant, defId: String, qty: int, targetSlot: int) -> Dictionary:
	return data.call("ApplyGrantItem", defId, qty, targetSlot)


# 移除可堆叠物品 .
func RemoveItem(data: Variant, uid: String, qty: int) -> bool:
	return bool(data.call("ApplyRemoveItem", uid, qty))


# 发放独特物品 .
func GrantInstance(data: Variant, instance: Dictionary, targetSlot: int) -> Dictionary:
	return data.call("ApplyGrantInstance", instance, targetSlot)


# 当前是什么模式（本地还是远端）。
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_LOCAL
