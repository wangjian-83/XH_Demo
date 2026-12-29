extends "res://Assets/Scripts/Craft/RecipeExecutor.gd"

# 产出落点：把附魔写进选中的装备实例。扣料走父类流程，这里改成扣货币成本。


# TODO: 中期升级为意图事务 EnchantAsync（服务端单事务扣费并写附魔）。
func Consume(data, recipe: Dictionary, _picks: Array = []) -> Variant:
	# 附魔货币成本 .
	var _cost: Dictionary = recipe.get("cost", {})
	# 已扣货币记录 .
	var _consumed: Array = []
	# 逐项扣货币 .
	for _key in _cost.keys():
		# 货币键 .
		var _currency := str(_key)
		# 扣除数量 .
		var _qty := int(_cost[_key])
		if _qty <= 0:
			continue
		var _spendRes: Dictionary = await data.SpendCurrencyAsync(_currency, _qty, data.NextRequestId("enchantSpend"))
		if not bool(_spendRes.get("ok", false)):
			await Refund(data, recipe, _consumed, 1.0)
			return null
		_consumed.append({"currency": _currency, "qty": _qty})
	return _consumed


# 附魔失败退回货币 .
func Refund(data, _recipe: Dictionary, consumed: Array, ratio: float) -> void:
	# 逐项退货币 .
	for _done in consumed:
		# 原扣数量 .
		var _qty := int(_done.get("qty", 0))
		# 应退数量 .
		var _refund := int(floor(_qty * clampf(ratio, 0.0, 1.0) + 0.0001))
		if _refund > 0:
			await data.AddCurrencyAsync(str(_done.get("currency", "")), _refund, data.NextRequestId("enchantRefund"))


# 把附魔写进选中的装备实例 .
func Settle(_data, recipe: Dictionary, context: Dictionary = {}) -> Dictionary:
	# 目标装备实例 uid .
	var _equipmentUid := str(context.get("equipmentUid", "")).strip_edges()
	if _equipmentUid.is_empty():
		return {"ok": false, "error": "equipmentMissing", "message": "没有选中附魔目标"}
	if not MetaMgr.IsLive():
		return {"ok": false, "error": "metaUnavailable", "message": "养成模块没装载"}
	return MetaMgr.Instance.ApplyEnchant(_equipmentUid, str(recipe.get("output", "")))