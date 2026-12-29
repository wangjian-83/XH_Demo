# 数据变更接口。加钱，扣钱，加减物品都从这里走。
class_name DataAuthority
extends RefCounted

# 公共常量。
const PROTOCOL := preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")


# 内部一次性信号包装：通过 call_deferred 在当前帧末尾兑现（零帧延迟、真协程挂起）。
# 避免玩法额外拖帧，同时让漏写 await 的调用点立刻暴露为协程对象类型错误。
class DeferredYield extends RefCounted:
	signal done
	func Fire() -> void:
		done.emit()


# 统一异步挂起边界（同帧末尾恢复）。
static func YieldAsync() -> void:
	var _yield := DeferredYield.new()
	_yield.call_deferred("Fire")
	await _yield.done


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


# 异步增加货币（真协程） .
func GrantCurrencyAsync(_data: Variant, _key: String, _amount: int, _requestId: String = "") -> Dictionary:
	await YieldAsync()
	return {"ok": false, "error": "notImplemented", "requestId": _requestId, "delta": {}, "state": {}}


# 异步扣除货币（真协程） .
func SpendCurrencyAsync(_data: Variant, _key: String, _amount: int, _requestId: String = "") -> Dictionary:
	await YieldAsync()
	return {"ok": false, "error": "notImplemented", "requestId": _requestId, "delta": {}, "state": {}}


# 异步发放可堆叠物品（真协程） .
func GrantItemAsync(_data: Variant, _defId: String, _qty: int, _targetSlot: int = -1, _requestId: String = "") -> Dictionary:
	await YieldAsync()
	return {"ok": false, "error": "notImplemented", "requestId": _requestId, "delta": {}, "state": {}}


# 异步移除可堆叠物品（真协程） .
func RemoveItemAsync(_data: Variant, _uid: String, _qty: int = 1, _requestId: String = "") -> Dictionary:
	await YieldAsync()
	return {"ok": false, "error": "notImplemented", "requestId": _requestId, "delta": {}, "state": {}}


# 异步发放独特物品（真协程） .
func GrantInstanceAsync(_data: Variant, _instance: Dictionary, _targetSlot: int = -1, _requestId: String = "") -> Dictionary:
	await YieldAsync()
	return {"ok": false, "error": "notImplemented", "requestId": _requestId, "delta": {}, "state": {}}


# 意图事务：购买商品（权威内部完成扣款 → 发货 → 失败回滚） .
# offer: {goodsId?, itemId, qty, price, currency, requireBagFit?}
func PurchaseAsync(_data: Variant, _offer: Dictionary, _requestId: String = "") -> Dictionary:
	await YieldAsync()
	return {"ok": false, "error": "notImplemented", "requestId": _requestId, "delta": {}, "state": {}}


# 意图事务：领取奖励（权威内部按 grants 逐项发奖，失败回滚） .
# grants: [{type: "currency"|"item", key?/id?, amount?/qty?}]
func ClaimRewardAsync(_data: Variant, _sourceType: String, _sourceId: String, _grants: Array, _requestId: String = "") -> Dictionary:
	await YieldAsync()
	return {"ok": false, "error": "notImplemented", "requestId": _requestId, "sourceType": _sourceType, "sourceId": _sourceId, "delta": {}, "state": {}}


# 意图事务：合成（权威内部校验材料/货币 → 扣款与扣料 → 发产物，任一步失败精确回滚） .
# recipe: {recipeId?, costCurrency?, costAmount?, inputs?: [{id, qty}], outputId, outputQty?}
func CraftAsync(_data: Variant, _recipe: Dictionary, _requestId: String = "") -> Dictionary:
	await YieldAsync()
	return {"ok": false, "error": "notImplemented", "requestId": _requestId, "delta": {}, "state": {}}


# 意图事务：按冻结结算包发奖（先校验结算包合法性与摘要，再执行 result.rewardPlan.grants） .
func SettleBattleAsync(_data: Variant, _packet: Dictionary, _requestId: String = "") -> Dictionary:
	await YieldAsync()
	return {"ok": false, "error": "notImplemented", "requestId": _requestId, "delta": {}, "state": {}}


# 当前是什么模式（本地还是远端）。
func AuthorityMode() -> String:
	return PROTOCOL.AUTH_LOCAL
